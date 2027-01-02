#pragma once

#import <Foundation/Foundation.h>

// In instructions. No hooking library changes more than this at the start of a function.
enum { TsumugiLongestPatch = 5 };

// One branch reaches 128 MB.
BOOL TsumugiMakeBranch(const uint32_t *from, const uint32_t *to, uint32_t *branch);

// Makes a copy of a function that still works once it is at "to", and returns its length in instructions. That is 0 for a function longer than the longest patch, or one with code that only works in its own place.
size_t TsumugiCopyShortFunction(const uint32_t *from, const uint32_t *to, uint32_t copy[TsumugiLongestPatch]);
