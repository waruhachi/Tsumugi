#import "TsumugiTestLoads.h"

BOOL TsumugiDidLoad;

@interface WKView (Loads)
@end

@implementation WKView (Loads)

+ (void)load {
	TsumugiDidLoad = [[self loadsForClass] isEqual:@"new"];
}

+ (NSString *)loadsForClass {
	return self.edition;
}

@end
