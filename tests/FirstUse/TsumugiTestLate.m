#import "TsumugiTestLate.h"

// Loaded after the switch, like the accessibility libraries that add methods to WebKit's classes.
@interface WKView (Late)
@end

@implementation WKView (Late)

+ (NSString *)lateForClass {
	return NSStringFromClass([self class]);
}

- (NSString *)late {
	return [@"late " stringByAppendingString:self.describe];
}

@end
