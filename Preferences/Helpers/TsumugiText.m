#import "TsumugiText.h"

NSString *TsumugiText(NSString *key) {
	NSBundle *bundle = [NSBundle bundleWithPath:jbroot(@"/Library/PreferenceBundles/TsumugiPreferences.bundle")];
	return [bundle localizedStringForKey:key value:nil table:nil];
}

NSString *TsumugiFailureText(TsumugiAnswer answer) {
	if (answer == TsumugiNotAllowed) return TsumugiText(@"failure.not_allowed");

	return [NSString stringWithFormat:TsumugiText(@"failure.message"), answer];
}
