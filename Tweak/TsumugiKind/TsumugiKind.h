#pragma once

#import <Foundation/Foundation.h>

typedef NS_ENUM(NSUInteger, TsumugiKind) {
	TsumugiKindNone,  // Tsumugi does nothing at all in it
	TsumugiKindBrowser,
	TsumugiKindInstalledApp,
	TsumugiKindSystemApp,
	TsumugiKindExtension,
};

TsumugiKind TsumugiFindKind(NSString *identifier, NSString *bundle);
