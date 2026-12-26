#pragma once

#import <Foundation/Foundation.h>
#import <UIKit/UIKit.h>
#import <xpc/xpc.h>

// xpc_connection_get_pid, which Apple's headers keep from iOS.
extern pid_t TsumugiConnectionProcess(xpc_connection_t connection) __asm("_xpc_connection_get_pid");

@interface RBSTarget : NSObject
+ (instancetype)targetWithPid:(pid_t)process environmentIdentifier:(NSString *)environment;
@end

@interface _UIVisibilityPropagationView : UIView
- (void)setVisibilityTarget:(RBSTarget *)target;
- (void)setVisibilityPropagationEnabled:(BOOL)enabled;
@end

// Tells iOS that a helper process belongs to what is on screen for as long as this view is. iOS holds back processes it takes for background ones, and their videos don't play.
UIView *TsumugiCreateVisibilityView(pid_t process, NSString *environment);

// Does the same for the process behind a connection while it's added to a view.
@interface TsumugiVisibilityInteraction : NSObject <UIInteraction>
- (instancetype)initWithConnection:(xpc_connection_t)connection;
@end
