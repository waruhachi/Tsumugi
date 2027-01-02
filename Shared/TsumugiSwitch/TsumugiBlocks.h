#pragma once

#import <Block.h>
#import <Foundation/Foundation.h>
#import <objc/runtime.h>
#import <ptrauth.h>

struct TsumugiBlockCallbacks {
	size_t size;
	void (*retain)(const void *object);
	void (*release)(const void *object);
	void (*destruct)(const void *block);
};

extern void _Block_use_RR2(const struct TsumugiBlockCallbacks *callbacks);

extern id objc_retain(id object);
extern void objc_release(id object);
extern void objc_copyWeak(id *destination, id *source);
extern void objc_destroyWeak(id *slot);

// Blocks in newer libraries describe what they hold instead of bringing functions that keep and free it. iOS 14 ignores the description and frees everything too early. Call this before any of our libraries is loaded.
void TsumugiSupportNewBlocks(void);
