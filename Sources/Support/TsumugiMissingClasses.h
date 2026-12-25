#pragma once

#import <Foundation/Foundation.h>
#import <dlfcn.h>
#import <objc/runtime.h>

#import "TsumugiLayers.h"
#import "TsumugiReplacements.h"

TSUMUGI_EXPORT Class TsumugiFindClass(const char *name);
TSUMUGI_EXPORT Class TsumugiLookUpClass(const char *name);

@interface TsumugiCredentialAgent : NSObject
@end

@interface TsumugiShippingMethods : NSObject
@property (nonatomic, copy, readonly) NSArray *methods;
@property (nonatomic, strong, readonly) id defaultMethod;
- (instancetype)initWithMethods:(NSArray *)methods defaultMethod:(id)defaultMethod;
@end
