#import <dlfcn.h>
#import <objc/runtime.h>

#import "Library.h"

static int failures;

static void Check(NSString *what, BOOL passed) {
	printf("%s %s\n", passed ? "ok  " : "FAIL", what.UTF8String);
	if (!passed) failures++;
}

@interface AppView : WKView
@property (nonatomic) long marker;
@property (nonatomic, copy) NSString *note;
@end

@implementation AppView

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

@interface AppChildView : AppView
@property (nonatomic) long extra;
@end

@implementation AppChildView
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

static BOOL LoadLate(void) {
	Dl_info info;
	dladdr((const void *)LoadLate, &info);
	return dlopen([[@(info.dli_fname) stringByDeletingLastPathComponent] stringByAppendingPathComponent:@"Late"].fileSystemRepresentation, RTLD_NOW) != NULL;
}

static BOOL IsNew(id object) {
	return [[object edition] isEqual:@"new"];
}

int RunChecks(NSString *mode, BOOL old, BOOL *loadedFlag, Class (*usedClass)(Class)) {
	@autoreleasepool {
		Class cached = objc_getClass("WKView");
		Class swiftLike = objc_getClass("WKThing");
		// Lays the app's class out before anything is loaded, as listing or looking up classes does.
		if ([mode isEqual:@"laid out"]) class_respondsToSelector(objc_getClass("AppChildView"), @selector(self));
		if ([mode isEqual:@"runtime"]) {
			Check(@"looking up doesn't load", !*loadedFlag);
			Method method = class_getInstanceMethod(usedClass(cached), @selector(describe));
			Check(@"changing a method loads", *loadedFlag && [NSStringFromClass(usedClass(cached)) isEqual:@"WKView"] && usedClass(cached) != cached && method);
		}
		Check(@"nothing loaded at launch", !*loadedFlag || [mode isEqual:@"runtime"]);

		WKThing *first = nil;
		if ([mode isEqual:@"shared"]) first = [WKThing shared];
		else if ([mode isEqual:@"thread"]) {
			__block WKThing *made;
			dispatch_group_t group = dispatch_group_create();
			__block _Atomic int right = 0;
			for (int index = 0; index < 32; index++) dispatch_group_async(group, dispatch_get_global_queue(0, 0), ^{
				WKThing *object = index % 2 ? [WKView new] : [AppView new];
				if (IsNew(object)) right++;
				if (!index) made = object;
			});
			dispatch_group_wait(group, DISPATCH_TIME_FOREVER);
			Check(@"every thread got the new one", right == 32);
			first = made ?: [WKView new];
		} else
			first = [mode isEqual:@"cached"] ? [cached new] : [mode isEqual:@"plain"] ? [WKThing new]
																					  : [AppView new];

		Check(old ? @"stays on the old one" : @"loaded on first use", old || *loadedFlag);
		Check([NSString stringWithFormat:@"first object is %@", [first edition]], old ? [[first edition] isEqual:@"old"] : IsNew(first));

		AppView *view = [AppView new];
		AppChildView *child = [AppChildView new];
		child.extra = 99;
		NSString *expected = old ? @"app old ready" : @"app new ready";
		Check([@"subclass: " stringByAppendingString:view.describe], [view.describe isEqual:expected]);
		Check(@"subclass keeps its own values", view.marker == 0x1234 && [view.note isEqual:@"kept"] && child.marker == 0x1234 && child.extra == 99 && [child.note isEqual:@"kept"]);
		Check(@"subclass has room", class_getInstanceSize(AppView.class) >= class_getInstanceSize(class_getSuperclass(AppView.class)) + 16);
		Check([@"category: " stringByAppendingString:view.category], [view.category hasSuffix:expected]);
		Check(@"kind", [view isKindOfClass:WKView.class] && [view isKindOfClass:cached] && [view isKindOfClass:swiftLike] && ![view isKindOfClass:NSString.class] && [[WKView new] isKindOfClass:cached] && ![[WKThing new] isKindOfClass:WKView.class]);

		if (!old) {
			Check(@"cached class makes new objects", IsNew([cached new]) && IsNew([[swiftLike alloc] init]) && IsNew([swiftLike shared]));
			Check(@"cached class answers as the new one", [cached instancesRespondToSelector:@selector(describe)] && [swiftLike respondsToSelector:@selector(added)] && [[swiftLike added] isEqual:@"new"]);
			Check(@"references are switched", WKView.class != cached && [WKThing.edition isEqual:@"new"]);

			Check(@"later library loads", LoadLate());
			@try {
				Check(@"its methods are added", [view.late isEqual:@"late app new ready"] && [[WKView lateForClass] isEqual:@"WKView"] && [[AppView lateForClass] isEqual:@"AppView"]);
				Check(@"classes still answer", [AppView class] == objc_getClass("AppView") && [WKView class] != cached && [AppView respondsToSelector:@selector(lateForClass)] && [AppView isSubclassOfClass:[WKView class]]);
				Check(@"classes still make objects", IsNew([AppView new]) && IsNew([[AppChildView alloc] init]) && IsNew([cached new]));
			}
			@catch (NSException *exception) {
				Check(exception.reason, NO);
			}
		}
	}
	return failures;
}
