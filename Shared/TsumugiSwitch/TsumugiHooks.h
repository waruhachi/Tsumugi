#pragma once

#import <Foundation/Foundation.h>
#import <objc/message.h>
#import <objc/runtime.h>

#import "TsumugiImages.h"
#import "TsumugiReport.h"

extern const TsumugiHeader __dso_handle;

// Whether this is our own code or passes the message on. Apple's classes do that after the first use, and copying it would make ours pass their messages to themselves.
BOOL TsumugiIsForwarder(const void *code);

// Whether a tweak put its own code in place of the one the framework has for this method.
BOOL TsumugiIsReplaced(Method method, const TsumugiHeader *framework);

// Tweaks that start before this one have changed the framework's classes, which nothing uses after the switch. This makes the same changes to ours, and leads what the tweaks keep as the originals to our methods.
// "classes" has the framework's classes and metaclasses that were laid out as keys and ours as values.
void TsumugiMoveHooks(CFDictionaryRef classes, const TsumugiHeader *framework);
