#import "TsumugiLanguage.h"

#pragma clang diagnostic push
#pragma clang diagnostic ignored "-Wmissing-prototypes"

int32_t ualoc_canonicalForm(const char *locale, char *result, int32_t capacity, UErrorCode *status) {
	return uloc_canonicalize(locale, result, capacity, status);
}

UBreakIterator *ubrk_clone(const UBreakIterator *iterator, UErrorCode *status) {
	return ubrk_safeClone(iterator, NULL, NULL, status);
}

static int32_t TsumugiOffset(UCalendar *calendar, UDate time, int32_t *rawOffset, int32_t *savingOffset, UErrorCode *status) {
	ucal_setMillis(calendar, time, status);
	*rawOffset = ucal_get(calendar, TsumugiZoneOffset, status);
	*savingOffset = ucal_get(calendar, TsumugiSavingOffset, status);
	return *rawOffset + *savingOffset;
}

// When the clocks change, a local time can happen twice or not at all. The options then say which side's offset counts.
void ucal_getTimeZoneOffsetFromLocal(UCalendar *calendar, int nonExistingTime, int duplicatedTime, int32_t *rawOffset, int32_t *savingOffset, UErrorCode *status) {
	const UDate day = 86400000;
	UDate local = ucal_getMillis(calendar, status);
	int32_t before = TsumugiOffset(calendar, local - day, rawOffset, savingOffset, status);
	int32_t after = TsumugiOffset(calendar, local + day, rawOffset, savingOffset, status);
	bool beforeFits = TsumugiOffset(calendar, local - before, rawOffset, savingOffset, status) == before;
	bool afterFits = TsumugiOffset(calendar, local - after, rawOffset, savingOffset, status) == after;

	int option = beforeFits ? duplicatedTime : nonExistingTime;
	bool former = beforeFits == afterFits ? (option & TsumugiFormerLatterMask) != TsumugiLatter : beforeFits;
	TsumugiOffset(calendar, former ? local - day : local + day, rawOffset, savingOffset, status);
	ucal_setMillis(calendar, local, status);
}

void udtitvfmt_formatCalendarToResult(const UDateIntervalFormat *formatter, UCalendar *from, UCalendar *to, UFormattedDateInterval *result, UErrorCode *status) {
	UDate start = ucal_getMillis(from, status);
	udtitvfmt_formatToResult(formatter, start, ucal_getMillis(to, status), result, status);
}

UNumberRangeFormatter *unumrf_openForSkeletonWithCollapseAndIdentityFallback(const UniChar *skeleton, int32_t length, int collapse, int identityFallback, const char *locale, void *parseError, UErrorCode *status) {
	if (*status > 0) return NULL;

	UNumberRangeFormatter *formatter = calloc(1, sizeof(UNumberRangeFormatter));
	formatter->number = unumf_openForSkeletonAndLocale(skeleton, length, locale, status);
	formatter->list = ulistfmt_open(locale, status);
	return formatter;
}

UFormattedNumberRange *unumrf_openResult(UErrorCode *status) {
	if (*status > 0) return NULL;

	UFormattedNumberRange *result = calloc(1, sizeof(UFormattedNumberRange));
	result->first = unumf_openResult(status);
	result->second = unumf_openResult(status);
	result->text = ulistfmt_openResult(status);
	return result;
}

static UniChar *TsumugiCopyText(const UFormattedNumber *number, int32_t *length, UErrorCode *status) {
	UErrorCode measured = 0;
	*length = unumf_resultToString(number, NULL, 0, &measured);

	UniChar *text = malloc((*length + 1) * sizeof(UniChar));
	unumf_resultToString(number, text, *length + 1, status);
	return text;
}

// iOS 14 can only format one number at a time, so the two are joined with a dash, and equal ones are marked as approximate.
static void TsumugiJoinRange(const UNumberRangeFormatter *formatter, UFormattedNumberRange *result, UErrorCode *status) {
	if (*status > 0) return;

	int32_t firstLength, secondLength, length = 0;
	UniChar *first = TsumugiCopyText(result->first, &firstLength, status);
	UniChar *second = TsumugiCopyText(result->second, &secondLength, status);
	UniChar *text = malloc((firstLength + secondLength + 3) * sizeof(UniChar));

	if (firstLength == secondLength && !memcmp(first, second, firstLength * sizeof(UniChar))) {
		text[length++] = '~';
	} else {
		CFCharacterSetRef digits = CFCharacterSetGetPredefined(kCFCharacterSetDecimalDigit);
		bool plain = firstLength && secondLength && CFCharacterSetIsCharacterMember(digits, first[firstLength - 1]) && CFCharacterSetIsCharacterMember(digits, second[0]);

		memcpy(text, first, firstLength * sizeof(UniChar));
		length = firstLength;
		if (!plain) text[length++] = ' ';
		text[length++] = 0x2013;
		if (!plain) text[length++] = ' ';
	}

	memcpy(text + length, second, secondLength * sizeof(UniChar));
	length += secondLength;

	const UniChar *strings[] = {text};
	ulistfmt_formatStringsToResult(formatter->list, strings, &length, 1, result->text, status);

	free(first);
	free(second);
	free(text);
}

void unumrf_formatDoubleRange(const UNumberRangeFormatter *formatter, double first, double second, UFormattedNumberRange *result, UErrorCode *status) {
	unumf_formatDouble(formatter->number, first, result->first, status);
	unumf_formatDouble(formatter->number, second, result->second, status);
	TsumugiJoinRange(formatter, result, status);
}

void unumrf_formatDecimalRange(const UNumberRangeFormatter *formatter, const char *first, int32_t firstLength, const char *second, int32_t secondLength, UFormattedNumberRange *result, UErrorCode *status) {
	unumf_formatDecimal(formatter->number, first, firstLength, result->first, status);
	unumf_formatDecimal(formatter->number, second, secondLength, result->second, status);
	TsumugiJoinRange(formatter, result, status);
}

const UFormattedValue *unumrf_resultAsValue(const UFormattedNumberRange *result, UErrorCode *status) {
	return ulistfmt_resultAsValue(result->text, status);
}

int32_t uplrules_selectForRange(const UPluralRules *rules, const UFormattedNumberRange *range, UniChar *keyword, int32_t capacity, UErrorCode *status) {
	return uplrules_selectFormatted(rules, range->second, keyword, capacity, status);
}

void unumrf_closeResult(UFormattedNumberRange *result) {
	if (!result) return;

	unumf_closeResult(result->first);
	unumf_closeResult(result->second);
	ulistfmt_closeResult(result->text);
	free(result);
}

void unumrf_close(UNumberRangeFormatter *formatter) {
	if (!formatter) return;

	unumf_close(formatter->number);
	ulistfmt_close(formatter->list);
	free(formatter);
}

#pragma clang diagnostic pop
