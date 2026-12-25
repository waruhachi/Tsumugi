#import "TsumugiAppsListController.h"

static NSString *const TsumugiSafari = @"com.apple.mobilesafari";
static NSString *const TsumugiSafariSheet = @"com.apple.SafariViewService";

@implementation TsumugiAppsListController

- (void)viewDidLoad {
	[super viewDidLoad];
	self.title = TsumugiText(@"apps.title");
}

- (PSSpecifier *)appWithIdentifier:(NSString *)identifier name:(NSString *)name icon:(NSString *)icon {
	PSSpecifier *specifier = [PSSpecifier preferenceSpecifierNamed:name target:self set:@selector(setApp:specifier:) get:@selector(readApp:) detail:nil cell:PSSwitchCell edit:nil];
	specifier.identifier = identifier;
	[specifier setProperty:@YES forKey:@"enabled"];

	UIImage *image = [UIImage respondsToSelector:@selector(_applicationIconImageForBundleIdentifier:format:scale:)] ? [UIImage _applicationIconImageForBundleIdentifier:icon format:0 scale:UIScreen.mainScreen.scale] : nil;
	if (image) [specifier setProperty:image forKey:@"iconImage"];

	return specifier;
}

// The tweak only loads in apps from the App Store and ones installed like them.
- (NSArray<LSApplicationProxy *> *)installedApps {
	NSPredicate *installed = [NSPredicate predicateWithBlock:^BOOL(LSApplicationProxy *app, NSDictionary *bindings) {
		return app.localizedName.length && [app.bundleURL.path containsString:@"/containers/Bundle/Application/"];
	}];
	NSArray<LSApplicationProxy *> *apps = [[[objc_getClass("LSApplicationWorkspace") defaultWorkspace] allInstalledApplications] filteredArrayUsingPredicate:installed];

	return [apps sortedArrayUsingComparator:^NSComparisonResult(LSApplicationProxy *first, LSApplicationProxy *second) {
		return [first.localizedName localizedStandardCompare:second.localizedName];
	}];
}

- (NSArray *)specifiers {
	if (_specifiers) return _specifiers;

	NSMutableArray *specifiers = [NSMutableArray arrayWithObject:[self groupWithTitle:nil footer:nil]];
	[specifiers addObject:[self appWithIdentifier:TsumugiSafari name:@"Safari" icon:TsumugiSafari]];
	[specifiers addObject:[self appWithIdentifier:TsumugiSafariSheet name:TsumugiText(@"apps.safari_sheet") icon:TsumugiSafari]];

	[specifiers addObject:[self groupWithTitle:nil footer:nil]];
	for (LSApplicationProxy *app in [self installedApps]) [specifiers addObject:[self appWithIdentifier:app.applicationIdentifier name:app.localizedName icon:app.applicationIdentifier]];

	_specifiers = specifiers;
	return _specifiers;
}

- (NSNumber *)readApp:(PSSpecifier *)specifier {
	return @(![TsumugiStoredSettings()[TSUMUGI_SETTING_DISABLED_APPS] containsObject:specifier.identifier]);
}

- (void)setApp:(NSNumber *)value specifier:(PSSpecifier *)specifier {
	NSMutableOrderedSet<NSString *> *disabled = [NSMutableOrderedSet orderedSetWithArray:TsumugiStoredSettings()[TSUMUGI_SETTING_DISABLED_APPS] ?: @[]];
	if (value.boolValue) [disabled removeObject:specifier.identifier];
	else
		[disabled addObject:specifier.identifier];

	[self store:disabled.count ? disabled.array : nil forKey:TSUMUGI_SETTING_DISABLED_APPS];
}

@end
