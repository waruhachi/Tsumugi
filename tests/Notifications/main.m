#import "main.h"

static int TsumugiFailures;

static void TsumugiCheck(BOOL passed, NSString *name) {
	if (!passed) TsumugiFailures++;
	printf("%s  %s\n", passed ? "ok    " : "FAILED", name.UTF8String);
}

// Writes the same parts in either format. Each part is a number with its size in bytes, a text or data.
@interface TsumugiTestContent : NSObject
@property (nonatomic, readonly) NSMutableData *data;
- (instancetype)initWithMessage:(uint16_t)message;
- (TsumugiTestContent *)number:(uint64_t)number size:(NSUInteger)size;
- (TsumugiTestContent *)text:(NSString *)text;
- (TsumugiTestContent *)bytes:(NSString *)text;
@end

@implementation TsumugiTestContent {
	BOOL _isNewer;
}

- (instancetype)init {
	if ((self = [super init])) _data = [NSMutableData data];
	return self;
}

- (instancetype)initWithMessage:(uint16_t)message {
	if (!(self = [self init])) return nil;

	_isNewer = YES;
	return [[[self number:0 size:1] number:message size:2] number:0 size:8];
}

- (void)align:(NSUInteger)size {
	while (_isNewer && _data.length % size) [_data increaseLengthBy:1];
}

- (TsumugiTestContent *)number:(uint64_t)number size:(NSUInteger)size {
	[self align:size];
	[_data appendBytes:&number length:size];
	return self;
}

- (TsumugiTestContent *)text:(NSString *)text {
	if (!text) return [self number:UINT32_MAX size:4];

	BOOL isNarrow = [text canBeConvertedToEncoding:NSISOLatin1StringEncoding];
	[[self number:text.length size:4] number:isNarrow size:1];
	[self align:isNarrow ? 1 : 2];
	[_data appendData:[text dataUsingEncoding:isNarrow ? NSISOLatin1StringEncoding : NSUTF16LittleEndianStringEncoding]];
	return self;
}

- (TsumugiTestContent *)bytes:(NSString *)text {
	[self number:text.length size:8];
	[_data appendData:[text dataUsingEncoding:NSASCIIStringEncoding]];
	return self;
}

@end

static TsumugiTestContent *TsumugiOlder(void) {
	return [TsumugiTestContent new];
}

static TsumugiTestContent *TsumugiNewer(uint16_t message) {
	return [[TsumugiTestContent alloc] initWithMessage:message];
}

static TsumugiNotificationMessage *TsumugiMessage(TsumugiTestContent *content) {
	return [[TsumugiNotificationMessage alloc] initWithContent:content.data];
}

static void TsumugiCheckMessage(NSString *name, TsumugiTestContent *newer, uint64_t type, TsumugiTestContent *older) {
	TsumugiNotificationMessage *message = TsumugiMessage(newer);
	TsumugiCheck(message.olderType == type && [message.olderContent isEqualToData:older.data], name);
}

static void TsumugiCheckAnswer(NSString *name, TsumugiTestContent *message, TsumugiTestContent *older, TsumugiTestContent *newer) {
	TsumugiCheck([[TsumugiMessage(message) answerWithOlderContent:older.data] isEqualToData:newer.data], name);
}

static TsumugiTestContent *TsumugiAddSubscription(TsumugiTestContent *content, BOOL expires) {
	[[content number:0x123456789A size:8] text:@"https://web.push.apple.com/abc"];
	[content number:expires size:1];
	if (expires) [content number:1767225600000 size:8];
	return [[[content bytes:@"server key"] bytes:@"client key, longer"] bytes:@"secret"];
}

static void TsumugiCheckMessages(void) {
	NSString *page = @"https://example.com/app/", *website = @"https://example.com";

	TsumugiCheckMessage(@"subscribe", [[TsumugiNewer(628) text:page] bytes:@"a public key"], 10, [[TsumugiOlder() text:page] bytes:@"a public key"]);
	TsumugiCheckMessage(@"subscribe on a website with other letters", [[TsumugiNewer(628) text:@"https://例え.jp/"] bytes:@""], 10, [[TsumugiOlder() text:@"https://例え.jp/"] bytes:@""]);
	TsumugiCheckMessage(@"unsubscribe", [[[TsumugiNewer(629) text:page] number:1 size:1] number:77 size:8], 11, [[[TsumugiOlder() text:page] number:1 size:1] number:77 size:8]);
	TsumugiCheckMessage(@"unsubscribe without a number", [[TsumugiNewer(629) text:page] number:0 size:1], 11, [[TsumugiOlder() text:page] number:0 size:1]);
	TsumugiCheckMessage(@"ask for a subscription", [TsumugiNewer(618) text:page], 12, [TsumugiOlder() text:page]);
	TsumugiCheckMessage(@"ask for the permission", [TsumugiNewer(617) text:page], 13, [TsumugiOlder() text:page]);
	TsumugiCheckMessage(@"ask for messages", TsumugiNewer(616), 9, TsumugiOlder());
	TsumugiCheckMessage(@"turn a website off", [[TsumugiNewer(627) text:website] number:0 size:1], 18, [[TsumugiOlder() text:website] number:0 size:1]);
	TsumugiCheckMessage(@"forget a website", [TsumugiNewer(615) text:website], 3, [TsumugiOlder() text:website]);
	TsumugiCheckMessage(@"remove everything", TsumugiNewer(623), 15, TsumugiOlder());
	TsumugiCheckMessage(@"debug mode", [TsumugiNewer(625) number:1 size:1], 5, [TsumugiOlder() number:1 size:1]);

	TsumugiCheckMessage(@"remove a website", [[[[TsumugiNewer(624) number:0 size:1] text:@"https"] text:@"example.com"] number:0 size:1], 16, [[[TsumugiOlder() text:@"https"] text:@"example.com"] number:0 size:1]);
	TsumugiCheckMessage(@"count for a website with a port", [[[[[TsumugiNewer(620) number:0 size:1] text:@"https"] text:@"example.com"] number:1 size:1] number:8443 size:2], 14, [[[[TsumugiOlder() text:@"https"] text:@"example.com"] number:1 size:1] number:8443 size:2]);

	TsumugiTestContent *newer = [[[[TsumugiNewer(630) number:0 size:1] number:1 size:1] bytes:@"12345678901234567890123456789012"] text:@""];
	TsumugiTestContent *older = [[[[TsumugiOlder() number:0 size:1] number:1 size:1] bytes:@"12345678901234567890123456789012"] text:@""];
	TsumugiCheckMessage(@"configuration", [newer number:0 size:1], 6, [older number:0 size:1]);

	newer = [[[[[TsumugiNewer(630) number:0 size:1] number:0 size:1] text:nil] number:1 size:1] number:1234 size:8];
	older = [[[[[TsumugiOlder() number:0 size:1] number:0 size:1] text:nil] number:1 size:1] number:1234 size:8];
	TsumugiCheckMessage(@"configuration with a data store", [newer number:5678 size:8], 6, [older number:5678 size:8]);
}

static void TsumugiCheckAnswers(void) {
	TsumugiTestContent *subscribe = [[TsumugiNewer(628) text:@"https://example.com/"] bytes:@"key"];
	TsumugiTestContent *ask = [TsumugiNewer(618) text:@"https://example.com/"];
	TsumugiTestContent *unsubscribe = [[TsumugiNewer(629) text:@"https://example.com/"] number:0 size:1];

	TsumugiCheckAnswer(@"subscribed", subscribe, TsumugiAddSubscription([TsumugiOlder() number:1 size:1], NO), TsumugiAddSubscription([TsumugiNewer(2922) number:1 size:1], NO));
	TsumugiCheckAnswer(@"subscribed for some time", subscribe, TsumugiAddSubscription([TsumugiOlder() number:1 size:1], YES), TsumugiAddSubscription([TsumugiNewer(2922) number:1 size:1], YES));
	TsumugiCheckAnswer(@"refused", subscribe, [[[TsumugiOlder() number:0 size:1] number:16 size:1] text:@"Push is off"], [[[TsumugiNewer(2922) number:0 size:1] number:16 size:1] text:@"Push is off"]);
	TsumugiCheckAnswer(@"has a subscription", ask, TsumugiAddSubscription([[TsumugiOlder() number:1 size:1] number:1 size:1], NO), TsumugiAddSubscription([[TsumugiNewer(2913) number:1 size:1] number:1 size:1], NO));
	TsumugiCheckAnswer(@"has none", ask, [[TsumugiOlder() number:1 size:1] number:0 size:1], [[TsumugiNewer(2913) number:1 size:1] number:0 size:1]);
	TsumugiCheckAnswer(@"unsubscribed", unsubscribe, [[TsumugiOlder() number:1 size:1] number:1 size:1], [[TsumugiNewer(2923) number:1 size:1] number:1 size:1]);
	TsumugiCheckAnswer(@"permission", [TsumugiNewer(617) text:@"https://example.com/"], [[TsumugiOlder() number:1 size:1] number:2 size:1], [[TsumugiNewer(2912) number:1 size:1] number:2 size:1]);
	TsumugiCheckAnswer(@"turned off", [[TsumugiNewer(627) text:@"https://example.com"] number:0 size:1], TsumugiOlder(), TsumugiNewer(2921));
	TsumugiCheckAnswer(@"forgotten", [TsumugiNewer(615) text:@"https://example.com"], [TsumugiOlder() text:@""], [TsumugiNewer(2910) text:@""]);
	TsumugiCheckAnswer(@"all removed", TsumugiNewer(623), [TsumugiOlder() number:3 size:4], [TsumugiNewer(2918) number:3 size:4]);

	TsumugiTestContent *older = [[[[TsumugiOlder() number:3 size:8] number:1 size:1] bytes:@"hello"] text:@"https://example.com/a"];
	older = [[[[older text:@"partition"] number:0 size:1] text:@"https://example.com/bc"] text:nil];
	older = [[[[older number:1 size:1] bytes:@""] text:@"https://example.com/例"] text:@""];
	TsumugiTestContent *newer = [[[[[TsumugiNewer(2911) number:3 size:8] number:1 size:1] bytes:@"hello"] text:@"partition"] text:@"https://example.com/a"];
	newer = [[[[[newer number:0 size:1] number:0 size:1] text:nil] text:@"https://example.com/bc"] number:0 size:1];
	newer = [[[[[newer number:1 size:1] bytes:@""] text:@""] text:@"https://example.com/例"] number:0 size:1];
	TsumugiCheckAnswer(@"messages from servers", TsumugiNewer(616), older, newer);

	TsumugiCheck([TsumugiMessage(subscribe) answerWithOlderContent:nil].length > 32, @"no answer is an error for the website");
	TsumugiCheck([[TsumugiMessage(subscribe) answerWithOlderContent:[@"?" dataUsingEncoding:NSUTF8StringEncoding]] isEqualToData:[TsumugiMessage(subscribe) answerWithOlderContent:nil]], @"and so is an answer that isn't one");
	TsumugiCheckAnswer(@"which WebKit can read", subscribe, [TsumugiOlder() number:9 size:8], [[[TsumugiNewer(2922) number:0 size:1] number:16 size:1] text:@"Notifications aren't available"]);
	TsumugiCheck(![TsumugiMessage(TsumugiNewer(616)) answerWithOlderContent:nil], @"except where there is no room for one");
}

// None of these may crash or be taken for something else.
static void TsumugiCheckDamaged(void) {
	TsumugiCheck(!TsumugiMessage(TsumugiNewer(614)) && !TsumugiMessage(TsumugiNewer(631)) && !TsumugiMessage(TsumugiNewer(619)), @"other messages are left alone");
	TsumugiCheck(!TsumugiMessage(TsumugiOlder()) && !TsumugiMessage([TsumugiNewer(616) number:0 size:1]), @"and so are those with another length");
	TsumugiCheck(!TsumugiMessage([[TsumugiNewer(628) text:@"a"] number:UINT64_MAX size:8]), @"data that is longer than the message is refused");

	TsumugiTestContent *subscribe = [[TsumugiNewer(628) text:@"https://example.com/"] bytes:@"key"];
	NSData *whole = TsumugiAddSubscription([TsumugiOlder() number:1 size:1], YES).data;
	NSData *failed = [TsumugiMessage(subscribe) answerWithOlderContent:nil];
	BOOL allRefused = YES;
	for (NSUInteger length = 0; length < whole.length; length++)
		allRefused &= [[TsumugiMessage(subscribe) answerWithOlderContent:[whole subdataWithRange:NSMakeRange(0, length)]] isEqualToData:failed];
	TsumugiCheck(allRefused, @"an answer that is cut off is refused at every length");

	srandom(7);
	for (int round = 0; round < 200000; round++) {
		NSMutableData *content = round % 2 ? subscribe.data.mutableCopy : whole.mutableCopy;
		for (int change = 0; change < 3; change++) ((uint8_t *)content.mutableBytes)[random() % content.length] = random();
		if (round % 2) [[[TsumugiNotificationMessage alloc] initWithContent:content] olderContent];
		else [TsumugiMessage(round % 4 ? subscribe : TsumugiNewer(616)) answerWithOlderContent:content];
	}
	TsumugiCheck(YES, @"200000 damaged messages did no harm");
}

int main(void) {
	@autoreleasepool {
		TsumugiCheckMessages();
		TsumugiCheckAnswers();
		TsumugiCheckDamaged();
	}

	printf("%d failed\n", TsumugiFailures);
	return TsumugiFailures > 0;
}
