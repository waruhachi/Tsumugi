#import "TsumugiTestLibrary.h"

// Built twice: as the old framework, and with NEW as the later one, whose classes are bigger.
#ifdef NEW
	#define EDITION @"new"
#else
	#define EDITION @"old"
#endif

@implementation WKThing {
	char _state[64];
#ifdef NEW
	char _more[700];
#endif
}

+ (instancetype)shared {
	static WKThing *shared;
	static dispatch_once_t once;
	dispatch_once(&once, ^{
		shared = [self new];
	});
	return shared;
}

+ (NSString *)edition {
	return EDITION;
}

- (instancetype)init {
	if ((self = [super init])) {
		memset(_state, 0xAA, sizeof _state);
#ifdef NEW
		memset(_more, 0xBB, sizeof _more);
#endif
	}
	return self;
}

- (NSString *)edition {
	return EDITION;
}

#ifdef NEW
+ (NSString *)added {
	return EDITION;
}
#endif

@end

@implementation WKView

static BOOL initialized;

+ (void)initialize {
	if (self == WKView.class) initialized = YES;
}

- (NSString *)describe {
	return [NSString stringWithFormat:@"%@ %@", EDITION, initialized ? @"ready" : @"NOT INITIALIZED"];
}

@end
