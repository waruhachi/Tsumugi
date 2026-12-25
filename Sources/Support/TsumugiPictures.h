#pragma once

#import <Foundation/Foundation.h>
#import <ImageIO/ImageIO.h>
#import <VideoToolbox/VideoToolbox.h>
#import <dlfcn.h>
#import <objc/runtime.h>
#import <stdatomic.h>

#import "TsumugiLibraries.h"
#import "TsumugiPreferences.h"

@protocol TsumugiCallFormat
- (NSString *)name;
@end

TSUMUGI_EXPORT CGImageRef TsumugiCreateImage(CGImageSourceRef source, size_t index, CFDictionaryRef options) CF_RETURNS_RETAINED;
TSUMUGI_EXPORT CGImageRef TsumugiCreateThumbnail(CGImageSourceRef source, size_t index, CFDictionaryRef options) CF_RETURNS_RETAINED;
TSUMUGI_EXPORT OSStatus TsumugiCreateDecoder(CFAllocatorRef allocator, CMVideoFormatDescriptionRef format, CFDictionaryRef decoder, CFDictionaryRef attributes, const VTDecompressionOutputCallbackRecord *callback, VTDecompressionSessionRef *session);
TSUMUGI_EXPORT OSStatus TsumugiCreateEncoder(CFAllocatorRef allocator, int32_t width, int32_t height, CMVideoCodecType codec, CFDictionaryRef encoder, CFDictionaryRef attributes, CFAllocatorRef dataAllocator, VTCompressionOutputCallback callback, void *context, VTCompressionSessionRef *session);
