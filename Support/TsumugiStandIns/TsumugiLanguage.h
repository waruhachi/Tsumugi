#pragma once

#import <CoreFoundation/CoreFoundation.h>
#import <stdbool.h>
#import <stdlib.h>
#import <string.h>

typedef int UErrorCode;
typedef double UDate;
typedef struct UBreakIterator UBreakIterator;
typedef struct UCalendar UCalendar;
typedef struct UDateIntervalFormat UDateIntervalFormat;
typedef struct UFormattedDateInterval UFormattedDateInterval;
typedef struct UFormattedList UFormattedList;
typedef struct UFormattedNumber UFormattedNumber;
typedef struct UFormattedValue UFormattedValue;
typedef struct UListFormatter UListFormatter;
typedef struct UNumberFormatter UNumberFormatter;
typedef struct UPluralRules UPluralRules;

enum { TsumugiMemoryError = 7 };

enum { TsumugiFormerLatterMask = 0x0C,
	TsumugiLatter = 0x0C };

enum { TsumugiZoneOffset = 15,
	TsumugiSavingOffset = 16 };

typedef struct {
	UNumberFormatter *number;
	UListFormatter *list;
} UNumberRangeFormatter;

typedef struct {
	UFormattedNumber *first;
	UFormattedNumber *second;
	UFormattedList *text;
} UFormattedNumberRange;

extern int32_t uloc_canonicalize(const char *locale, char *result, int32_t capacity, UErrorCode *status);
extern UBreakIterator *ubrk_safeClone(const UBreakIterator *iterator, void *buffer, int32_t *size, UErrorCode *status);

extern UDate ucal_getMillis(const UCalendar *calendar, UErrorCode *status);
extern void ucal_setMillis(UCalendar *calendar, UDate time, UErrorCode *status);
extern int32_t ucal_get(const UCalendar *calendar, int field, UErrorCode *status);
extern void udtitvfmt_formatToResult(const UDateIntervalFormat *formatter, UDate from, UDate to, UFormattedDateInterval *result, UErrorCode *status);

extern UNumberFormatter *unumf_openForSkeletonAndLocale(const UniChar *skeleton, int32_t length, const char *locale, UErrorCode *status);
extern void unumf_formatDouble(const UNumberFormatter *formatter, double value, UFormattedNumber *result, UErrorCode *status);
extern void unumf_formatDecimal(const UNumberFormatter *formatter, const char *value, int32_t length, UFormattedNumber *result, UErrorCode *status);
extern UFormattedNumber *unumf_openResult(UErrorCode *status);
extern int32_t unumf_resultToString(const UFormattedNumber *result, UniChar *buffer, int32_t capacity, UErrorCode *status);
extern void unumf_closeResult(UFormattedNumber *result);
extern void unumf_close(UNumberFormatter *formatter);

extern UListFormatter *ulistfmt_open(const char *locale, UErrorCode *status);
extern UFormattedList *ulistfmt_openResult(UErrorCode *status);
extern void ulistfmt_formatStringsToResult(const UListFormatter *formatter, const UniChar *const strings[], const int32_t *lengths, int32_t count, UFormattedList *result, UErrorCode *status);
extern const UFormattedValue *ulistfmt_resultAsValue(const UFormattedList *result, UErrorCode *status);
extern void ulistfmt_closeResult(UFormattedList *result);
extern void ulistfmt_close(UListFormatter *formatter);

extern int32_t uplrules_selectFormatted(const UPluralRules *rules, const UFormattedNumber *number, UniChar *keyword, int32_t capacity, UErrorCode *status);
