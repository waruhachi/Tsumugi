#pragma once

#import <Foundation/Foundation.h>
#import <xpc/xpc.h>

#define TSUMUGI_EXPORT __attribute__((visibility("default")))

// iOS has a program of its own for the notifications of websites. From iOS 16.4 to 17.3 it only knows an older format than this WebKit uses, so the messages to it and its answers are translated.
@interface TsumugiNotificationMessage : NSObject
@property (nonatomic, readonly) uint64_t olderType;
@property (nonatomic, readonly) NSData *olderContent;

// nil if it isn't one of the messages that WebKit sends.
- (instancetype)initWithContent:(NSData *)content;

// The answer as WebKit expects it. If there is none, it is an error for the website, or nil where WebKit has no room for one.
- (NSData *)answerWithOlderContent:(NSData *)content;
@end

// WebKit's own calls go to these.
TSUMUGI_EXPORT void TsumugiSendMessage(xpc_connection_t connection, xpc_object_t message);
TSUMUGI_EXPORT void TsumugiSendMessageWithReply(xpc_connection_t connection, xpc_object_t message, dispatch_queue_t queue, xpc_handler_t handler);
