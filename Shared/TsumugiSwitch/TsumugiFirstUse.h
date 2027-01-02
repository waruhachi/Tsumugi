#pragma once

#import <Foundation/Foundation.h>
#import <objc/message.h>
#import <objc/runtime.h>
#import <os/lock.h>
#import <pthread.h>
#import <stdatomic.h>

#import "TsumugiClasses.h"
#import "TsumugiReport.h"

// Leaves the process on iOS's framework until something sends a message to one of its classes. Only then does "load" run, which pairs the classes and returns whether that worked. "kept" runs instead of it or after it when the process has to stay on iOS's framework for good.
void TsumugiWaitForFirstUse(NSString *framework, BOOL (^load)(void), void (^kept)(void));

// For functions that take a class without sending it a message: counts as a use when the class is one of the framework's, and returns the class to work on.
Class TsumugiUsedClass(Class class);

// For functions that find a class by name. That isn't a use yet, but the first message to it will be.
Class TsumugiFoundClass(Class class);
