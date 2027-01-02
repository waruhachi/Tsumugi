#import "TsumugiNotifications.h"

enum {
	TsumugiOlderVersion = 2,
	TsumugiNewerVersion = 3,

	// One flag, the number of the message and one for its receiver.
	TsumugiHeaderLength = 16,
	TsumugiLongestContent = 1 << 24,
	TsumugiAbortError = 16,
};

static const char *const TsumugiVersionKey = "protocol version";
static const char *const TsumugiTypeKey = "message type";
static const char *const TsumugiContentKey = "encoded message";

// WebKit numbers its messages by their names, so these are in the same order. The answers follow later in the same way.
enum {
	TsumugiFirstMessage = 615,
	TsumugiFirstAnswer = 2910,

	TsumugiDeleteRegistration = 0,
	TsumugiGetPendingMessages,
	TsumugiGetPermissionState,
	TsumugiGetSubscription,
	TsumugiGetTopicsForTesting,
	TsumugiIncrementSilentCount,
	TsumugiInjectEncryptedMessageForTesting,
	TsumugiInjectMessageForTesting,
	TsumugiRemoveAllSubscriptions,
	TsumugiRemoveSubscriptionsForWebsite,
	TsumugiSetDebugMode,
	TsumugiSetTokenForTesting,
	TsumugiSetEnabledForWebsite,
	TsumugiSubscribe,
	TsumugiUnsubscribe,
	TsumugiUpdateConfiguration,
	TsumugiMessageCount,
};

// What a message and its answer hold, one letter for each part:
// 1, 2, 4 and 8 are numbers of that many bytes, s is a text, d is data, ? is a part that can be missing, * is a list and | is either the next part or an error.
// w is the address of a website, which the newer format marks as such. m is a message from a website's server, whose parts are in another order.
typedef struct {
	uint8_t olderType;
	const char *content;
	const char *answer;
} TsumugiMessageKind;

static const TsumugiMessageKind TsumugiMessageKinds[TsumugiMessageCount] = {
	[TsumugiDeleteRegistration] = {3, "s", "s"},
	[TsumugiGetPendingMessages] = {9, "", "*m"},
	[TsumugiGetPermissionState] = {13, "s", "|1"},
	[TsumugiGetSubscription] = {12, "s", "|?(8s?8ddd)"},
	[TsumugiIncrementSilentCount] = {14, "w", "4"},
	[TsumugiRemoveAllSubscriptions] = {15, "", "4"},
	[TsumugiRemoveSubscriptionsForWebsite] = {16, "w", "4"},
	[TsumugiSetDebugMode] = {5, "1", NULL},
	[TsumugiSetEnabledForWebsite] = {18, "s1", ""},
	[TsumugiSubscribe] = {10, "sd", "|(8s?8ddd)"},
	[TsumugiUnsubscribe] = {11, "s?8", "|1"},
	[TsumugiUpdateConfiguration] = {6, "1?ds?(88)", NULL},
};

// The newer format puts every number at a multiple of its size, the older one leaves no space between them.
typedef struct {
	const uint8_t *bytes;
	size_t length, position;
	BOOL isNewer;
	CFMutableDataRef output;
} TsumugiTranslation;

static size_t TsumugiSpace(size_t position, size_t size) {
	return (size - position % size) % size;
}

static const uint8_t *TsumugiTake(TsumugiTranslation *translation, size_t size, size_t count) {
	size_t space = translation->isNewer ? TsumugiSpace(translation->position, size) : 0;
	size_t left = translation->length - translation->position;
	if (left < space || (left - space) / size < count) return NULL;

	const uint8_t *taken = translation->bytes + translation->position + space;
	translation->position += space + size * count;
	return taken;
}

static void TsumugiPut(TsumugiTranslation *translation, const void *bytes, size_t size, size_t count) {
	if (!translation->output) return;

	if (!translation->isNewer) CFDataIncreaseLength(translation->output, TsumugiSpace(CFDataGetLength(translation->output), size));
	CFDataAppendBytes(translation->output, bytes, size * count);
}

static BOOL TsumugiCopyNumber(TsumugiTranslation *translation, size_t size, uint64_t *number) {
	const uint8_t *bytes = TsumugiTake(translation, size, 1);
	if (!bytes) return NO;

	TsumugiPut(translation, bytes, size, 1);
	*number = 0;
	memcpy(number, bytes, size);
	return YES;
}

static BOOL TsumugiCopyArray(TsumugiTranslation *translation, size_t size, uint64_t count) {
	const uint8_t *bytes = TsumugiTake(translation, size, count);
	if (!bytes) return NO;

	TsumugiPut(translation, bytes, size, count);
	return YES;
}

static BOOL TsumugiCopyText(TsumugiTranslation *translation) {
	uint64_t length, isNarrow;
	if (!TsumugiCopyNumber(translation, 4, &length)) return NO;
	if (length == UINT32_MAX) return YES;

	return TsumugiCopyNumber(translation, 1, &isNarrow) && TsumugiCopyArray(translation, isNarrow ? 1 : 2, length);
}

static const char *TsumugiEndOfPart(const char *parts) {
	if (*parts == '?' || *parts == '*' || *parts == '|') return TsumugiEndOfPart(parts + 1);
	return *parts == '(' ? strchr(parts, ')') + 1 : parts + 1;
}

static BOOL TsumugiCopyParts(TsumugiTranslation *translation, const char *parts, const char *end);

static BOOL TsumugiCopyAll(TsumugiTranslation *translation, const char *parts) {
	return TsumugiCopyParts(translation, parts, parts + strlen(parts));
}

static BOOL TsumugiCopyWebsite(TsumugiTranslation *translation) {
	// Only 0 is an address that has a name.
	const uint8_t *kind = TsumugiTake(translation, 1, 1);
	return kind && *kind == 0 && TsumugiCopyAll(translation, "ss?2");
}

static BOOL TsumugiCopyServerMessage(TsumugiTranslation *translation) {
	if (!TsumugiCopyAll(translation, "?d")) return NO;

	// The address is the next part in the older format and the last but one in the newer format.
	TsumugiTranslation address = *translation;
	translation->output = NULL;
	BOOL hasAddress = TsumugiCopyText(translation);
	translation->output = address.output;
	if (!hasAddress || !TsumugiCopyText(translation) || !TsumugiCopyText(&address)) return NO;

	// Only the newer format can hold a finished notification.
	const uint8_t hasNotification = 0;
	TsumugiPut(translation, &hasNotification, 1, 1);
	return YES;
}

static BOOL TsumugiCopyPart(TsumugiTranslation *translation, const char *part, const char *end) {
	uint64_t number;

	switch (*part) {
		case '1':
		case '2':
		case '4':
		case '8':
			return TsumugiCopyNumber(translation, *part - '0', &number);
		case 's':
			return TsumugiCopyText(translation);
		case 'd':
			return TsumugiCopyNumber(translation, 8, &number) && TsumugiCopyArray(translation, 1, number);
		case 'w':
			return TsumugiCopyWebsite(translation);
		case 'm':
			return TsumugiCopyServerMessage(translation);
		case '(':
			return TsumugiCopyParts(translation, part + 1, end - 1);
		case '?':
			return TsumugiCopyNumber(translation, 1, &number) && (!number || TsumugiCopyPart(translation, part + 1, end));
		case '|':
			if (!TsumugiCopyNumber(translation, 1, &number)) return NO;
			return number ? TsumugiCopyPart(translation, part + 1, end) : TsumugiCopyNumber(translation, 1, &number) && TsumugiCopyText(translation);
		case '*':
			if (!TsumugiCopyNumber(translation, 8, &number)) return NO;
			while (number--)
				if (!TsumugiCopyPart(translation, part + 1, end)) return NO;
			return YES;
	}

	return NO;
}

static BOOL TsumugiCopyParts(TsumugiTranslation *translation, const char *parts, const char *end) {
	while (parts < end) {
		const char *next = TsumugiEndOfPart(parts);
		if (!TsumugiCopyPart(translation, parts, next)) return NO;
		parts = next;
	}

	return YES;
}

static BOOL TsumugiTranslate(NSData *content, size_t start, BOOL isNewer, const char *parts, NSMutableData *output) {
	TsumugiTranslation translation = {content.bytes, content.length, start, isNewer, (__bridge CFMutableDataRef)output};
	return content.length <= TsumugiLongestContent && TsumugiCopyAll(&translation, parts) && translation.position == translation.length;
}

@implementation TsumugiNotificationMessage {
	NSUInteger _index;
}

- (instancetype)initWithContent:(NSData *)content {
	if (!(self = [super init]) || content.length < TsumugiHeaderLength) return nil;

	uint16_t name;
	[content getBytes:&name range:NSMakeRange(2, sizeof name)];
	if (name < TsumugiFirstMessage || name >= TsumugiFirstMessage + TsumugiMessageCount) return nil;

	_index = name - TsumugiFirstMessage;
	const TsumugiMessageKind *kind = &TsumugiMessageKinds[_index];
	NSMutableData *translated = [NSMutableData data];
	if (!kind->content || !TsumugiTranslate(content, TsumugiHeaderLength, YES, kind->content, translated)) return nil;

	_olderType = kind->olderType;
	_olderContent = translated;
	return self;
}

- (NSMutableData *)startOfAnswer {
	// Setting the debug mode has no answer.
	uint16_t name = TsumugiFirstAnswer + _index - (_index > TsumugiSetDebugMode);

	NSMutableData *start = [NSMutableData dataWithLength:TsumugiHeaderLength];
	[start replaceBytesInRange:NSMakeRange(2, sizeof name) withBytes:&name];
	return start;
}

- (NSData *)answerWithOlderContent:(NSData *)content {
	const char *parts = TsumugiMessageKinds[_index].answer;
	NSMutableData *answer = [self startOfAnswer];
	if (!parts) return nil;
	if (content && TsumugiTranslate(content, 0, NO, parts, answer)) return answer;
	if (*parts != '|') return nil;

	// Without this, WebKit gives the website a subscription that holds nothing.
	static const char text[] = "Notifications aren't available";
	const uint32_t length = sizeof text - 1;
	const uint8_t start[] = {0, TsumugiAbortError, 0, 0}, isNarrow = 1;
	answer = [self startOfAnswer];
	[answer appendBytes:start length:sizeof start];
	[answer appendBytes:&length length:sizeof length];
	[answer appendBytes:&isNarrow length:sizeof isNarrow];
	[answer appendBytes:text length:length];
	return answer;
}

@end

static NSData *TsumugiContent(xpc_object_t dictionary, uint64_t version) {
	if (xpc_get_type(dictionary) != XPC_TYPE_DICTIONARY || xpc_dictionary_get_uint64(dictionary, TsumugiVersionKey) != version) return nil;

	size_t length = 0;
	const void *bytes = xpc_dictionary_get_data(dictionary, TsumugiContentKey, &length);
	return bytes ? [NSData dataWithBytes:bytes length:length] : nil;
}

static xpc_object_t TsumugiDictionary(NSData *content, uint64_t version) {
	xpc_object_t dictionary = xpc_dictionary_create(NULL, NULL, 0);
	xpc_dictionary_set_uint64(dictionary, TsumugiVersionKey, version);
	xpc_dictionary_set_data(dictionary, TsumugiContentKey, content.bytes, content.length);
	return dictionary;
}

static TsumugiNotificationMessage *TsumugiOlderMessage(xpc_object_t message, xpc_object_t *translated) {
	if (@available(iOS 17.4, *)) return nil;

	NSData *content = TsumugiContent(message, TsumugiNewerVersion);
	TsumugiNotificationMessage *older = content ? [[TsumugiNotificationMessage alloc] initWithContent:content] : nil;
	if (!older) return nil;

	*translated = TsumugiDictionary(older.olderContent, TsumugiOlderVersion);
	xpc_dictionary_set_uint64(*translated, TsumugiTypeKey, older.olderType);
	return older;
}

void TsumugiSendMessage(xpc_connection_t connection, xpc_object_t message) {
	xpc_object_t translated;
	xpc_connection_send_message(connection, TsumugiOlderMessage(message, &translated) ? translated : message);
}

void TsumugiSendMessageWithReply(xpc_connection_t connection, xpc_object_t message, dispatch_queue_t queue, xpc_handler_t handler) {
	xpc_object_t translated;
	TsumugiNotificationMessage *older = TsumugiOlderMessage(message, &translated);
	if (!older) {
		xpc_connection_send_message_with_reply(connection, message, queue, handler);
		return;
	}

	xpc_connection_send_message_with_reply(connection, translated, queue, ^(xpc_object_t reply) {
		NSData *answer = [older answerWithOlderContent:TsumugiContent(reply, TsumugiOlderVersion)];
		handler(answer ? TsumugiDictionary(answer, TsumugiNewerVersion) : reply);
	});
}
