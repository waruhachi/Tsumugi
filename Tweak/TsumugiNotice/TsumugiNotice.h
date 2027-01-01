#pragma once

#import <Foundation/Foundation.h>
#import <UIKit/UIKit.h>
#import <roothide.h>
#import <sys/stat.h>

#import "../../Shared/TsumugiSettings/TsumugiFolder.h"

// Tells the user in Safari why Tsumugi's WebKit isn't running, once for every install and reason.
void TsumugiShowNotice(TsumugiProblem problem);
