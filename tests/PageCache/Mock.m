#import <Foundation/Foundation.h>
#include <stdbool.h>
@interface WKPreferences : NSObject {
	@public
	BOOL enabled;
}
@end
@implementation WKPreferences
@end
void WKPreferencesSetPageCacheEnabled(id prefs, bool enabled) { ((WKPreferences *)prefs)->enabled = enabled; }
bool WKPreferencesGetPageCacheEnabled(id prefs) { return ((WKPreferences *)prefs)->enabled; }
