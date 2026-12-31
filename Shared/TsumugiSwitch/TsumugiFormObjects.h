#pragma once

#import <Foundation/Foundation.h>

#import "TsumugiReport.h"

@protocol TsumugiFormMethods <NSObject>
@optional
- (id)_webProcessPlugInBrowserContextController:(id)controller willBeginInputSessionForElement:(id)element inFrame:(id)frame;
- (id)_webProcessPlugInBrowserContextController:(id)controller willBeginInputSessionForElement:(id)element inFrame:(id)frame userIsInteracting:(BOOL)userIsInteracting;
- (id)_webProcessPlugInBrowserContextController:(id)controller willSubmitForm:(id)form toFrame:(id)frame fromFrame:(id)sourceFrame withValues:(NSDictionary *)values;
- (void)_webView:(id)webView willSubmitFormValues:(NSDictionary *)values userObject:(id)userObject submissionHandler:(void (^)(void))submissionHandler;
@end

// Stands between WebKit and Safari's form code. Packs what the page process hands over and unpacks what the app gets, and passes everything else on.
@interface TsumugiFormDelegate : NSProxy <TsumugiFormMethods>
+ (instancetype)delegateWithTarget:(id)target;
@end

// Adds classes that may come out of a packed object. The page process sends those, so only the app can name them.
void TsumugiAllowFormClasses(NSSet<Class> *classes);

id TsumugiPackFormObject(id object);
id TsumugiUnpackFormObject(id object);
