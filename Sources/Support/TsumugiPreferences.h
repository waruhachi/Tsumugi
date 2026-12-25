#pragma once

#import <Foundation/Foundation.h>
#import <dlfcn.h>
#import <mach-o/dyld.h>
#import <mach-o/getsect.h>
#import <objc/runtime.h>

#import "TsumugiLibraries.h"

@protocol TsumugiPreferences
+ (NSArray *)_internalDebugFeatures;
+ (NSArray *)_experimentalFeatures;
- (void)_setWebGLEnabled:(BOOL)enabled;
- (void)_setPeerConnectionEnabled:(BOOL)enabled;
- (void)_setEnabled:(BOOL)enabled forInternalDebugFeature:(id)feature;
- (void)_setEnabled:(BOOL)enabled forExperimentalFeature:(id)feature;
@end

@protocol TsumugiFeature
- (NSString *)key;
@end

// iOS 17 keeps the web process away from the screen and the graphics hardware, so pages can't be drawn without a GPU process there. Before that, the web process does its work.
BOOL TsumugiUsesGPUProcess(void);

Class TsumugiOwnClass(const char *name);
Class TsumugiImageClass(const char *library, const char *name);
void TsumugiPreparePreferences(void);
