#pragma once

#import <CoreGraphics/CoreGraphics.h>
#import <CoreText/CoreText.h>
#import <CoreVideo/CoreVideo.h>
#import <Foundation/Foundation.h>
#import <QuartzCore/QuartzCore.h>
#import <Security/Security.h>
#import <UIKit/UIKit.h>
#import <bsm/audit.h>
#import <dlfcn.h>
#import <mach-o/dyld_images.h>
#import <mach/mach.h>
#import <objc/runtime.h>
#import <xpc/xpc.h>

typedef struct {
	uint64_t count;
	uint64_t object;
} TsumugiSwiftString;

extern TsumugiSwiftString TsumugiBridgeString(NSString *string) __asm__("_$sSS10FoundationE36_unconditionallyBridgeFromObjectiveCySSSo8NSStringCSgFZ");

@interface TsumugiEventAttribution : NSObject
@end

extern const CFStringRef TsumugiBaseLayerFrameRate;
extern CFStringRef TsumugiExtendedDisplayP3;
extern CFStringRef TsumugiExtendedBT2020;

extern CFArrayRef FPFontCreateFontsFromData(CFDataRef data);
extern CFDataRef FPFontCopySFNTData(const void *font);
extern CFArrayRef TsumugiFontsFromData(CFDataRef data);
extern kern_return_t TsumugiPortReferences(ipc_space_t task, mach_port_name_t name, mach_port_right_t right, mach_port_urefs_t *count);
extern kern_return_t TsumugiCreateIdentityToken(task_t task, mach_port_t *token);
