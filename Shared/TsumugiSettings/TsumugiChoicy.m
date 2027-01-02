#import "TsumugiChoicy.h"

// The values of allowDenyMode.
static const NSInteger TsumugiChoicyAllowsListed = 1;
static const NSInteger TsumugiChoicyDeniesListed = 2;

// The processes that have to run Tsumugi's WebKit too. Until iOS 16, its pages do without the one for graphics.
static NSArray<NSString *> *TsumugiChoicyProcesses(void) {
	NSArray<NSString *> *processes = @[@"com.apple.WebKit.WebContent", @"com.apple.WebKit.Networking"];
	if (@available(iOS 17, *)) return [processes arrayByAddingObject:@"com.apple.WebKit.GPU"];

	return processes;
}

static id TsumugiChoicyValue(NSDictionary *settings, NSString *key, Class kind) {
	id value = settings[key];
	return [value isKindOfClass:kind] ? value : nil;
}

static BOOL TsumugiChoicySwitch(NSDictionary *settings, NSString *key) {
	return [TsumugiChoicyValue(settings, key, NSNumber.class) boolValue];
}

static BOOL TsumugiChoicyLists(NSArray *names) {
	return [names containsObject:@"TsumugiHelper"];
}

// Decides like Choicy does when the process starts.
static BOOL TsumugiChoicyDenies(NSDictionary *settings, NSString *process) {
	NSDictionary *own = TsumugiChoicyValue(TsumugiChoicyValue(settings, @"daemonSettings", NSDictionary.class), process, NSDictionary.class);
	if (TsumugiChoicySwitch(own, @"tweakInjectionDisabled")) return YES;

	NSArray *deniedEverywhere = TsumugiChoicyValue(settings, @"globalDeniedTweaks", NSArray.class);
	if (TsumugiChoicyLists(deniedEverywhere) && !TsumugiChoicySwitch(own, @"overwriteGlobalTweakConfiguration")) return YES;

	if (!TsumugiChoicySwitch(own, @"customTweakConfigurationEnabled")) return NO;

	NSNumber *mode = TsumugiChoicyValue(own, @"allowDenyMode", NSNumber.class) ?: @(TsumugiChoicyAllowsListed);
	if (mode.integerValue == TsumugiChoicyDeniesListed) return TsumugiChoicyLists(TsumugiChoicyValue(own, @"deniedTweaks", NSArray.class));

	// Without a list, Choicy allows everything.
	NSArray *allowed = TsumugiChoicyValue(own, @"allowedTweaks", NSArray.class);
	return mode.integerValue == TsumugiChoicyAllowsListed && allowed && !TsumugiChoicyLists(allowed);
}

BOOL TsumugiIsDeniedByChoicy(void) {
	// The settings stay behind when Choicy is removed. Its name starts with spaces so that it loads first.
	if (access(jbroot(@"/Library/MobileSubstrate/DynamicLibraries/   Choicy.dylib").fileSystemRepresentation, F_OK)) return NO;

	NSDictionary *settings = [NSDictionary dictionaryWithContentsOfFile:jbroot(@"/var/mobile/Library/Preferences/com.opa334.choicyprefs.plist")];
	for (NSString *process in TsumugiChoicyProcesses())
		if (TsumugiChoicyDenies(settings, process)) return YES;

	return NO;
}
