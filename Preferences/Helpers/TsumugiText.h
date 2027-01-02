#pragma once

#import <Foundation/Foundation.h>
#import <roothide.h>

#import "../../Shared/TsumugiSettings/TsumugiSettings.h"

// Text from en.lproj or a translation of it. The module for Control Center uses the same ones.
NSString *TsumugiText(NSString *key);

// Why saving failed.
NSString *TsumugiFailureText(TsumugiAnswer answer);
