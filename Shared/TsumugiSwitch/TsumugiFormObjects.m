#import "TsumugiFormObjects.h"

static NSString *const TsumugiFormObjectKey = @"TsumugiFormObject";

static NSSet<Class> *TsumugiFormClasses;

void TsumugiAllowFormClasses(NSSet<Class> *classes) {
	if (!classes.count) return;

	@synchronized(TsumugiFormDelegate.class) {
		TsumugiFormClasses = TsumugiFormClasses ? [TsumugiFormClasses setByAddingObjectsFromSet:classes] : [classes copy];
	}
}

id TsumugiPackFormObject(id object) {
	if (!object) return nil;

	@try {
		NSData *data = [NSKeyedArchiver archivedDataWithRootObject:object requiringSecureCoding:YES error:nil];
		return data ? @{TsumugiFormObjectKey: data} : nil;
	}
	@catch (NSException *exception) {
		TsumugiReport(@"form object not packed: %@", exception.reason);
		return nil;
	}
}

id TsumugiUnpackFormObject(id object) {
	NSData *data = [object isKindOfClass:NSDictionary.class] ? object[TsumugiFormObjectKey] : nil;
	if (![data isKindOfClass:NSData.class]) return nil;

	NSMutableSet<Class> *classes = [NSMutableSet setWithObjects:NSArray.class, NSDictionary.class, NSNumber.class, NSString.class, nil];
	@synchronized(TsumugiFormDelegate.class) {
		if (TsumugiFormClasses) [classes unionSet:TsumugiFormClasses];
	}

	@try {
		return [NSKeyedUnarchiver unarchivedObjectOfClasses:classes fromData:data error:nil];
	}
	@catch (NSException *exception) {
		TsumugiReport(@"form object not unpacked: %@", exception.reason);
		return nil;
	}
}

@implementation TsumugiFormDelegate {
	__weak id<TsumugiFormMethods> _target;
}

+ (instancetype)delegateWithTarget:(id)target {
	if (!target) return nil;

	TsumugiFormDelegate *delegate = [self alloc];
	delegate->_target = target;

	return delegate;
}

- (id)_webProcessPlugInBrowserContextController:(id)controller willBeginInputSessionForElement:(id)element inFrame:(id)frame {
	return TsumugiPackFormObject([_target _webProcessPlugInBrowserContextController:controller willBeginInputSessionForElement:element inFrame:frame]);
}

- (id)_webProcessPlugInBrowserContextController:(id)controller willBeginInputSessionForElement:(id)element inFrame:(id)frame userIsInteracting:(BOOL)userIsInteracting {
	return TsumugiPackFormObject([_target _webProcessPlugInBrowserContextController:controller willBeginInputSessionForElement:element inFrame:frame userIsInteracting:userIsInteracting]);
}

- (id)_webProcessPlugInBrowserContextController:(id)controller willSubmitForm:(id)form toFrame:(id)frame fromFrame:(id)sourceFrame withValues:(NSDictionary *)values {
	return TsumugiPackFormObject([_target _webProcessPlugInBrowserContextController:controller willSubmitForm:form toFrame:frame fromFrame:sourceFrame withValues:values]);
}

- (void)_webView:(id)webView willSubmitFormValues:(NSDictionary *)values userObject:(id)userObject submissionHandler:(void (^)(void))submissionHandler {
	[_target _webView:webView willSubmitFormValues:values userObject:TsumugiUnpackFormObject(userObject) submissionHandler:submissionHandler];
}

- (BOOL)respondsToSelector:(SEL)selector {
	return [_target respondsToSelector:selector];
}

- (id)forwardingTargetForSelector:(SEL)selector {
	return _target;
}

// Only reached once the target is gone. The call then does nothing, like one to a weak delegate.
- (NSMethodSignature *)methodSignatureForSelector:(SEL)selector {
	return [NSMethodSignature signatureWithObjCTypes:"@@:"];
}

- (void)forwardInvocation:(NSInvocation *)invocation {
	[invocation invokeWithTarget:_target];
}

@end
