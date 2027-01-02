#import "TsumugiTestHooks.h"

// A tweak that changes the framework's classes before Tsumugi starts. Built twice: with SECOND it's another tweak that only hooks a method the first one already has.
static void TsumugiHook(Class class, SEL selector, IMP hook, IMP *original) {
	Method method = class_getInstanceMethod(class, selector);
	IMP old = class_replaceMethod(class, selector, hook, method_getTypeEncoding(method));
	*original = old ?: class_getMethodImplementation(class_getSuperclass(class), selector);
}

static NSString *(*TsumugiOldChained)(id, SEL);

static NSString *TsumugiChained(id self, SEL selector) {
#ifdef SECOND
	return [@"second " stringByAppendingString:TsumugiOldChained(self, selector)];
#else
	return [@"first " stringByAppendingString:TsumugiOldChained(self, selector)];
#endif
}

#ifndef SECOND

@implementation WKHooked (Hooks)

- (NSString *)tweakSwapped {
	return [@"tweak " stringByAppendingString:self.tweakSwapped];
}

@end

static NSString *(*TsumugiOldKind)(id, SEL);
static NSString *(*TsumugiOldGreet)(id, SEL, NSString *);
static NSString *(*TsumugiOldInherited)(id, SEL);
static NSString *(*TsumugiOldRemoved)(id, SEL);

static NSString *TsumugiKind(id self, SEL selector) {
	return [@"tweak " stringByAppendingString:TsumugiOldKind(self, selector)];
}

static NSString *TsumugiGreet(id self, SEL selector, NSString *name) {
	return [@"tweak " stringByAppendingString:TsumugiOldGreet(self, selector, name)];
}

static NSString *TsumugiInherited(id self, SEL selector) {
	return [@"tweak " stringByAppendingString:TsumugiOldInherited(self, selector)];
}

static NSString *TsumugiRemoved(id self, SEL selector) {
	return [@"tweak " stringByAppendingString:TsumugiOldRemoved(self, selector)];
}

static NSString *TsumugiAdded(id self, SEL selector) {
	return [@"added to " stringByAppendingString:[WKHooked edition]];
}

#endif

__attribute__((constructor)) static void TsumugiHooksStart(void) {
	Class class = objc_getClass("WKHooked");
	TsumugiHook(class, @selector(chained), (IMP)TsumugiChained, (IMP *)&TsumugiOldChained);

#ifndef SECOND
	TsumugiHook(object_getClass(class), @selector(kind), (IMP)TsumugiKind, (IMP *)&TsumugiOldKind);
	TsumugiHook(class, @selector(greet:), (IMP)TsumugiGreet, (IMP *)&TsumugiOldGreet);
	TsumugiHook(class, @selector(inherited), (IMP)TsumugiInherited, (IMP *)&TsumugiOldInherited);
	TsumugiHook(class, @selector(removed), (IMP)TsumugiRemoved, (IMP *)&TsumugiOldRemoved);
	class_addMethod(class, @selector(tweakAdded), (IMP)TsumugiAdded, "@@:");
	method_exchangeImplementations(class_getInstanceMethod(class, @selector(swapped)), class_getInstanceMethod(class, @selector(tweakSwapped)));

	// Only the block knows the original here.
	Method captured = class_getInstanceMethod(class, @selector(captured));
	NSString *(*original)(id, SEL) = (NSString * (*)(id, SEL)) method_getImplementation(captured);
	method_setImplementation(captured, imp_implementationWithBlock(^NSString *(id object) {
		return [@"tweak " stringByAppendingString:original(object, @selector(captured))];
	}));
#endif
}
