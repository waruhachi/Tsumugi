#pragma once

#import <Foundation/Foundation.h>
#import <objc/message.h>
#import <objc/runtime.h>

#import "TsumugiImages.h"
#import "TsumugiReport.h"

struct TsumugiClass {
	void *isa;
	void *superclass;
	void *buckets;
	void *prebuiltCache;
	uintptr_t bits;
};

struct TsumugiCategory {
	const char *name;
	void *target;
};

BOOL TsumugiIsRealized(struct TsumugiClass *class);
BOOL TsumugiIsInitialized(Class class);
void TsumugiSetSuperclass(struct TsumugiClass *class, void *superclass);

BOOL TsumugiPrepareClasses(const char *directory, NSArray<NSString *> *frameworks);
Class TsumugiCurrentClass(Class class);
void TsumugiPairClass(Class class, Class replacement);

void TsumugiSwitchLoadedImages(void (^found)(void));
