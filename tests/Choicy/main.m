#import "main.h"

static NSString *const TsumugiPages = @"com.apple.WebKit.WebContent";

static int TsumugiFailures;

static void TsumugiCheck(BOOL passed, NSString *name) {
	if (!passed) TsumugiFailures++;
	printf("%s  %s\n", passed ? "ok    " : "FAILED", name.UTF8String);
}

static BOOL TsumugiDeniedWith(NSDictionary *settings) {
	NSString *file = jbroot(@"/var/mobile/Library/Preferences/com.opa334.choicyprefs.plist");
	[NSFileManager.defaultManager removeItemAtPath:file error:nil];
	if (settings && ![settings writeToFile:file atomically:YES]) abort();

	return TsumugiIsDeniedByChoicy();
}

static BOOL TsumugiDeniedFor(NSString *process, NSDictionary *own, NSArray *everywhere) {
	return TsumugiDeniedWith(@{@"daemonSettings": @{process: own},
		@"globalDeniedTweaks": everywhere});
}

static NSDictionary *TsumugiCustom(NSNumber *mode, NSString *key, NSArray *names) {
	return @{@"customTweakConfigurationEnabled": @YES,
		@"allowDenyMode": mode,
		key: names};
}

int main(void) {
	@autoreleasepool {
		NSArray *helper = @[@"Other", @"TsumugiHelper"], *other = @[@"Other", @"Tsumugi"];

		TsumugiCheck(!TsumugiDeniedWith(nil), @"no settings file");
		TsumugiCheck(!TsumugiDeniedWith(@{}), @"empty settings");

		TsumugiCheck(TsumugiDeniedWith(@{@"globalDeniedTweaks": helper}), @"denied everywhere");
		TsumugiCheck(!TsumugiDeniedWith(@{@"globalDeniedTweaks": other}), @"another tweak denied everywhere");
		TsumugiCheck(!TsumugiDeniedWith(@{@"appSettings": @{@"com.apple.mobilesafari": @{@"tweakInjectionDisabled": @YES}}}), @"tweaks off in an app");

		for (NSString *process in @[TsumugiPages, @"com.apple.WebKit.Networking", @"com.apple.WebKit.GPU"])
			TsumugiCheck(TsumugiDeniedFor(process, @{@"tweakInjectionDisabled": @YES}, @[]), [@"tweaks off in " stringByAppendingString:process]);
		TsumugiCheck(!TsumugiDeniedFor(@"backboardd", @{@"tweakInjectionDisabled": @YES}, @[]), @"tweaks off in another process");

		TsumugiCheck(TsumugiDeniedFor(TsumugiPages, TsumugiCustom(@2, @"deniedTweaks", helper), @[]), @"on the process's list of denied tweaks");
		TsumugiCheck(!TsumugiDeniedFor(TsumugiPages, TsumugiCustom(@2, @"deniedTweaks", other), @[]), @"not on that list");
		TsumugiCheck(TsumugiDeniedFor(TsumugiPages, TsumugiCustom(@1, @"allowedTweaks", other), @[]), @"missing from the process's list of allowed tweaks");
		TsumugiCheck(TsumugiDeniedFor(TsumugiPages, TsumugiCustom(@1, @"allowedTweaks", @[]), @[]), @"that list is empty");
		TsumugiCheck(!TsumugiDeniedFor(TsumugiPages, TsumugiCustom(@1, @"allowedTweaks", helper), @[]), @"on that list");
		TsumugiCheck(!TsumugiDeniedFor(TsumugiPages, @{@"customTweakConfigurationEnabled": @YES}, @[]), @"a list that was never made");

		NSMutableDictionary *list = [TsumugiCustom(@1, @"allowedTweaks", other) mutableCopy];
		list[@"allowDenyMode"] = nil;
		TsumugiCheck(TsumugiDeniedFor(TsumugiPages, list, @[]), @"a list without a mode allows only what is on it");
		list[@"customTweakConfigurationEnabled"] = @NO;
		TsumugiCheck(!TsumugiDeniedFor(TsumugiPages, list, @[]), @"a list that is switched off");

		TsumugiCheck(TsumugiDeniedFor(TsumugiPages, TsumugiCustom(@1, @"allowedTweaks", helper), helper), @"denied everywhere counts before the process's list");
		TsumugiCheck(TsumugiDeniedFor(TsumugiPages, @{@"overwriteGlobalTweakConfiguration": @YES}, helper), @"ignoring it in one process leaves the others");

		NSMutableDictionary *all = [NSMutableDictionary dictionary];
		for (NSString *process in @[TsumugiPages, @"com.apple.WebKit.Networking", @"com.apple.WebKit.GPU"])
			all[process] = @{@"overwriteGlobalTweakConfiguration": @YES};
		TsumugiCheck(!TsumugiDeniedWith(@{@"daemonSettings": all, @"globalDeniedTweaks": helper}), @"ignoring it in all of them doesn't");

		TsumugiCheck(!TsumugiDeniedWith(@{@"daemonSettings": @[TsumugiPages]}), @"processes of the wrong kind");
		TsumugiCheck(!TsumugiDeniedWith(@{@"globalDeniedTweaks": @"TsumugiHelper"}), @"tweaks of the wrong kind");
		TsumugiCheck(!TsumugiDeniedFor(TsumugiPages, @{@"tweakInjectionDisabled": @"1"}, @[]), @"a switch of the wrong kind");

		[NSFileManager.defaultManager removeItemAtPath:jbroot(@"/Library/MobileSubstrate/DynamicLibraries/   Choicy.dylib") error:nil];
		TsumugiCheck(!TsumugiDeniedWith(@{@"globalDeniedTweaks": helper}), @"settings of a Choicy that is gone");
	}

	return TsumugiFailures ? EXIT_FAILURE : EXIT_SUCCESS;
}
