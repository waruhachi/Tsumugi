#pragma once

#import <Foundation/Foundation.h>

// Stands in for the jailbreak's folder while the tool is tested on a Mac.
static inline NSString *jbroot(NSString *path) {
	return [@TSUMUGI_TEST_ROOT stringByAppendingString:path];
}
