#pragma once

#import <Foundation/Foundation.h>
#import <QuartzCore/QuartzCore.h>
#import <mach/mach.h>
#import <xpc/xpc.h>

@interface CAContext : NSObject
@property (nonatomic, readonly) uint32_t contextId;
@property (nonatomic, strong) CALayer *layer;
+ (instancetype)remoteContextWithOptions:(NSDictionary *)options;
- (void)setFencePort:(mach_port_t)port;
- (void)invalidate;
@end

// Stand-ins for the BrowserEngineKit classes that hand a video's layer to another process. They arrived in iOS 17.4.
@interface TsumugiLayerHandle : NSObject
+ (instancetype)handleWithXPCRepresentation:(xpc_object_t)representation error:(NSError **)error;
- (xpc_object_t)createXPCRepresentation NS_RETURNS_RETAINED;
@end

@interface TsumugiLayerHierarchy : NSObject
@property (nonatomic, strong) CALayer *layer;
@property (nonatomic, readonly) TsumugiLayerHandle *handle;
+ (instancetype)layerHierarchyWithOptions:(NSDictionary *)options error:(NSError **)error;
- (void)setFencePort:(mach_port_t)port;
- (void)invalidate;
@end

@interface TsumugiLayerCoordinator : NSObject
+ (instancetype)coordinatorWithXPCRepresentation:(xpc_object_t)representation error:(NSError **)error;
- (void)addLayerHierarchy:(TsumugiLayerHierarchy *)hierarchy;
- (void)commit;
@end
