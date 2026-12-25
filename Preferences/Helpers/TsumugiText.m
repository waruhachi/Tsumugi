#import "TsumugiText.h"

@interface TsumugiTextBundle : NSObject
@end

@implementation TsumugiTextBundle
@end

NSString *TsumugiText(NSString *key) {
	return [[NSBundle bundleForClass:TsumugiTextBundle.class] localizedStringForKey:key value:nil table:nil];
}
