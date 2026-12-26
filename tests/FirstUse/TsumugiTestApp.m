#import "TsumugiTestApp.h"

static int failures;

static void TsumugiCheck(NSString *what, BOOL passed) {
	printf("%s %s\n", passed ? "ok  " : "FAIL", what.UTF8String);
	if (!passed) failures++;
}

@interface TsumugiTestView : WKView
@property (nonatomic) long marker;
@property (nonatomic, copy) NSString *note;
@end

@implementation TsumugiTestView

- (instancetype)init {
	if ((self = [super init])) {
		_marker = 0x1234;
		_note = @"kept";
	}
	return self;
}

- (NSString *)describe {
	return [@"app " stringByAppendingString:[super describe]];
}

@end

@interface TsumugiTestChildView : TsumugiTestView
@property (nonatomic) long extra;
@end

@implementation TsumugiTestChildView
@end

@interface WKView (App)
- (NSString *)category;
@end

@implementation WKView (App)

- (NSString *)category {
	return [@"category " stringByAppendingString:self.describe];
}

@end

@interface WKView (AddedLater)
+ (NSString *)lateForClass;
- (NSString *)late;
@end

static BOOL TsumugiLoadLate(void) {
	Dl_info info;
	dladdr((const void *)TsumugiLoadLate, &info);
	return dlopen([[@(info.dli_fname) stringByDeletingLastPathComponent] stringByAppendingPathComponent:@"Late"].fileSystemRepresentation, RTLD_NOW) != NULL;
}

static BOOL TsumugiIsNew(id object) {
	return [[object edition] isEqual:@"new"];
}

int TsumugiRunChecks(NSString *mode, BOOL old, BOOL *loadedFlag, Class (*usedClass)(Class)) {
	@autoreleasepool {
		Class cached = objc_getClass("WKView");
		Class swiftLike = objc_getClass("WKThing");
		// Lays the app's class out before anything is loaded, as listing or looking up classes does.
		if ([mode isEqual:@"laid out"]) class_respondsToSelector(objc_getClass("TsumugiTestChildView"), @selector(self));
		if ([mode isEqual:@"runtime"]) {
			TsumugiCheck(@"looking up doesn't load", !*loadedFlag);
			Method method = class_getInstanceMethod(usedClass(cached), @selector(describe));
			TsumugiCheck(@"changing a method loads", *loadedFlag && [NSStringFromClass(usedClass(cached)) isEqual:@"WKView"] && usedClass(cached) != cached && method);
		}
		TsumugiCheck(@"nothing loaded at launch", !*loadedFlag || [mode isEqual:@"runtime"]);

		WKThing *first = nil;
		if ([mode isEqual:@"shared"]) first = [WKThing shared];
		else if ([mode isEqual:@"thread"]) {
			__block WKThing *made;
			dispatch_group_t group = dispatch_group_create();
			__block _Atomic int right = 0;
			for (int index = 0; index < 32; index++) dispatch_group_async(group, dispatch_get_global_queue(0, 0), ^{
				WKThing *object = index % 2 ? [WKView new] : [TsumugiTestView new];
				if (TsumugiIsNew(object)) right++;
				if (!index) made = object;
			});
			dispatch_group_wait(group, DISPATCH_TIME_FOREVER);
			TsumugiCheck(@"every thread got the new one", right == 32);
			first = made ?: [WKView new];
		} else
			first = [mode isEqual:@"cached"] ? [cached new] : [mode isEqual:@"plain"] ? [WKThing new]
																					  : [TsumugiTestView new];

		TsumugiCheck(old ? @"stays on the old one" : @"loaded on first use", old || *loadedFlag);
		TsumugiCheck([NSString stringWithFormat:@"first object is %@", [first edition]], old ? [[first edition] isEqual:@"old"] : TsumugiIsNew(first));

		TsumugiTestView *view = [TsumugiTestView new];
		TsumugiTestChildView *child = [TsumugiTestChildView new];
		child.extra = 99;
		NSString *expected = old ? @"app old ready" : @"app new ready";
		TsumugiCheck([@"subclass: " stringByAppendingString:view.describe], [view.describe isEqual:expected]);
		TsumugiCheck(@"subclass keeps its own values", view.marker == 0x1234 && [view.note isEqual:@"kept"] && child.marker == 0x1234 && child.extra == 99 && [child.note isEqual:@"kept"]);
		TsumugiCheck(@"subclass has room", class_getInstanceSize(TsumugiTestView.class) >= class_getInstanceSize(class_getSuperclass(TsumugiTestView.class)) + 16);
		TsumugiCheck([@"category: " stringByAppendingString:view.category], [view.category hasSuffix:expected]);
		TsumugiCheck(@"kind", [view isKindOfClass:WKView.class] && [view isKindOfClass:cached] && [view isKindOfClass:swiftLike] && ![view isKindOfClass:NSString.class] && [[WKView new] isKindOfClass:cached] && ![[WKThing new] isKindOfClass:WKView.class]);

		if (!old) {
			TsumugiCheck(@"cached class makes new objects", TsumugiIsNew([cached new]) && TsumugiIsNew([[swiftLike alloc] init]) && TsumugiIsNew([swiftLike shared]));
			TsumugiCheck(@"cached class answers as the new one", [cached instancesRespondToSelector:@selector(describe)] && [swiftLike respondsToSelector:@selector(added)] && [[swiftLike added] isEqual:@"new"]);
			TsumugiCheck(@"references are switched", WKView.class != cached && [WKThing.edition isEqual:@"new"]);

			TsumugiCheck(@"later library loads", TsumugiLoadLate());
			@try {
				TsumugiCheck(@"its methods are added", [view.late isEqual:@"late app new ready"] && [[WKView lateForClass] isEqual:@"WKView"] && [[TsumugiTestView lateForClass] isEqual:@"TsumugiTestView"]);
				TsumugiCheck(@"classes still answer", [TsumugiTestView class] == objc_getClass("TsumugiTestView") && [WKView class] != cached && [TsumugiTestView respondsToSelector:@selector(lateForClass)] && [TsumugiTestView isSubclassOfClass:[WKView class]]);
				TsumugiCheck(@"classes still make objects", TsumugiIsNew([TsumugiTestView new]) && TsumugiIsNew([[TsumugiTestChildView alloc] init]) && TsumugiIsNew([cached new]));
			}
			@catch (NSException *exception) {
				TsumugiCheck(exception.reason, NO);
			}
		}
	}
	return failures;
}
