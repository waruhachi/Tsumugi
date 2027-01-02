#import "main.h"

static int TsumugiFailures;

static void TsumugiCheck(BOOL passed, NSString *name) {
	if (!passed) TsumugiFailures++;
	printf("%s  %s\n", passed ? "ok    " : "FAILED", name.UTF8String);
}

static NSDictionary *TsumugiWithRules(NSDictionary *settings, NSDictionary *rules) {
	NSMutableDictionary *all = [settings mutableCopy];
	all[TSUMUGI_SETTING_RULES] = rules;
	return TsumugiCleanSettings(all);
}

static TsumugiPermissions TsumugiCompiler(NSDictionary *settings, NSString *website, BOOL secure) {
	return TsumugiPermissionsFor(settings, website, secure) & TSUMUGI_PERMISSION_COMPILER;
}

static void TsumugiCheckRules(void) {
	NSDictionary *full = @{TSUMUGI_SETTING_COMPILER: TSUMUGI_COMPILER_FULL,
		TSUMUGI_SETTING_WEBASSEMBLY: @YES};
	NSDictionary *off = @{TSUMUGI_SETTING_COMPILER: TSUMUGI_COMPILER_OFF};
	NSDictionary *fullBelow = @{TSUMUGI_SETTING_COMPILER: TSUMUGI_COMPILER_FULL,
		TSUMUGI_SETTING_WEBASSEMBLY: @YES,
		TSUMUGI_SETTING_SUBDOMAINS: @YES};

	NSDictionary *exact = TsumugiWithRules(@{}, @{@"example.com": full, @"open.example.org": fullBelow, @"example.org": off});
	TsumugiCheck(TsumugiCompiler(exact, @"example.com", YES) == 3 && TsumugiCompiler(exact, @"www.example.com", YES) == 3, @"a rule counts for the website and its www name");
	TsumugiCheck(TsumugiCompiler(exact, @"m.example.com", YES) == 0 && TsumugiCompiler(exact, @"www.m.example.com", YES) == 0, @"and for nothing else below it");
	TsumugiCheck(TsumugiCompiler(exact, @"a.b.open.example.org", YES) == 3, @"unless subdomains are included");
	TsumugiCheck((TsumugiStrictestPermissionsBelow(exact, @"example.com", YES) & TSUMUGI_PERMISSION_COMPILER) == 0, @"shared scripts then get what the other names may do");
	TsumugiCheck((TsumugiStrictestPermissions(exact) & TSUMUGI_PERMISSION_COMPILER) == 0, @"the strictest of all rules");

	NSDictionary *mixed = TsumugiWithRules(full, @{@"example.com": @{TSUMUGI_SETTING_COMPILER: TSUMUGI_COMPILER_BASIC},
		@"a.example.com": fullBelow,
		@"b.a.example.com": off});
	TsumugiCheck(TsumugiCompiler(mixed, @"m.example.com", YES) == 1, @"what a rule turns off is off below it too");
	TsumugiCheck(TsumugiCompiler(mixed, @"x.a.example.com", YES) == 3, @"a closer rule that includes subdomains comes first");
	TsumugiCheck(TsumugiCompiler(mixed, @"x.b.a.example.com", YES) == 0, @"and one closer than that can take it away again");
	TsumugiCheck((TsumugiStrictestPermissionsBelow(mixed, @"example.com", YES) & TSUMUGI_PERMISSION_COMPILER) == 0, @"shared scripts see all three");

	NSDictionary *trusted = TsumugiWithRules(@{}, @{@"example.com": fullBelow, @"ads.example.com": off});
	TsumugiCheck(TsumugiCompiler(trusted, @"example.com", YES) == 3, @"a trusted website gets the full JIT");
	TsumugiCheck(TsumugiCompiler(trusted, @"www.example.com", YES) == 3, @"so do the names below it, because the rule includes them");
	TsumugiCheck(TsumugiCompiler(trusted, @"WWW.Example.COM.", YES) == 3, @"capitals and a dot at the end don't matter");
	TsumugiCheck(TsumugiCompiler(trusted, @"example.com", NO) == 0, @"but not without https");
	TsumugiCheck(TsumugiCompiler(trusted, @"ads.example.com", YES) == 0, @"the closest rule wins");
	TsumugiCheck(TsumugiCompiler(trusted, @"x.ads.example.com", YES) == 0, @"also below it");
	TsumugiCheck(TsumugiCompiler(trusted, @"badexample.com", YES) == 0, @"a name that only ends the same gets nothing");
	TsumugiCheck(TsumugiCompiler(trusted, @"example.com.evil.net", YES) == 0, @"neither does one that starts the same");
	TsumugiCheck(TsumugiCompiler(trusted, @"", YES) == 0, @"an empty name gets the general settings");
	TsumugiCheck((TsumugiStrictestPermissionsBelow(trusted, @"example.com", YES) & TSUMUGI_PERMISSION_COMPILER) == 0, @"shared scripts get the strictest setting of the domain");
	TsumugiCheck((TsumugiLoosestPermissions(trusted) & TSUMUGI_PERMISSION_COMPILER) == 3, @"the limit for page processes covers the rules");

	NSDictionary *blocked = TsumugiWithRules(full, @{@"example.com": off,
		@"example.org": @{TSUMUGI_SETTING_WEBASSEMBLY: @NO}});
	TsumugiCheck(TsumugiCompiler(blocked, @"example.com", YES) == 0, @"a rule can turn the JIT off");
	TsumugiCheck(TsumugiCompiler(blocked, @"example.com", NO) == 0, @"without https too");
	TsumugiCheck(TsumugiCompiler(blocked, @"example.net", NO) == 3, @"other websites keep the general settings");
	TsumugiCheck(TsumugiCompiler(blocked, @"example.org", YES) == 2, @"WebAssembly can be off alone");
	TsumugiCheck((TsumugiStrictestPermissionsBelow(blocked, @"example.net", YES) & TSUMUGI_PERMISSION_COMPILER) == 3, @"rules for other domains don't count for shared scripts");

	NSDictionary *drawing = TsumugiWithRules(@{TSUMUGI_SETTING_WEBGL: @NO}, @{@"example.com": @{TSUMUGI_SETTING_WEBGL: @YES, TSUMUGI_SETTING_VOICE_CALLS: @NO}});
	TsumugiCheck(TsumugiPermissionsFor(drawing, @"example.com", YES) == (TSUMUGI_PERMISSION_WEBGL | TSUMUGI_PERMISSION_VIDEO), @"WebGL on and voice calls off");
	TsumugiCheck(TsumugiPermissionsFor(drawing, @"example.com", NO) == TSUMUGI_PERMISSION_VIDEO, @"without https both are off");
	TsumugiCheck(TsumugiPermissionsFor(drawing, @"example.net", YES) == (TSUMUGI_PERMISSION_VOICE | TSUMUGI_PERMISSION_VIDEO), @"elsewhere only WebGL is off");
}

static NSString *const TsumugiChrome = @"Mozilla/5.0 (Linux; Android 10; K) AppleWebKit/537.36 (KHTML, like Gecko) Chrome/160.0.0.0 Mobile Safari/537.36";
static NSString *const TsumugiChromeOnWindows = @"Mozilla/5.0 (Windows NT 10.0; Win64; x64) AppleWebKit/537.36 (KHTML, like Gecko) Chrome/160.0.0.0 Safari/537.36";
static NSString *const TsumugiFirefox = @"Mozilla/5.0 (Android 16; Mobile; rv:162.0) Gecko/162.0 Firefox/162.0";
static NSString *const TsumugiFirefoxOnWindows = @"Mozilla/5.0 (Windows NT 10.0; Win64; x64; rv:162.0) Gecko/20100101 Firefox/162.0";
static NSString *const TsumugiPad = @"Mozilla/5.0 (iPad; CPU OS 17_7_2 like Mac OS X) AppleWebKit/605.1.15 (KHTML, like Gecko) Version/17.8.1 Mobile/15E148 Safari/604.1";
static NSString *const TsumugiPhone = @"Mozilla/5.0 (iPhone; CPU iPhone OS 17_7_2 like Mac OS X) AppleWebKit/605.1.15 (KHTML, like Gecko) Version/17.8.1 Mobile/15E148 Safari/604.1";

static NSDictionary *TsumugiParts(NSString *device, NSString *engine, NSString *browser) {
	return @{TSUMUGI_SETTING_DEVICE: device,
		TSUMUGI_SETTING_ENGINE: engine,
		TSUMUGI_SETTING_BROWSER: browser};
}

static void TsumugiCheckParts(void) {
	NSString *webKit = @"AppleWebKit/537.36 (KHTML, like Gecko)";
	NSDictionary *split = @{
		TsumugiChrome: TsumugiParts(@"Linux; Android 10; K", webKit, @"Chrome/160.0.0.0 Mobile Safari/537.36"),
		TsumugiChromeOnWindows: TsumugiParts(@"Windows NT 10.0; Win64; x64", webKit, @"Chrome/160.0.0.0 Safari/537.36"),
		TsumugiFirefox: TsumugiParts(@"Android 16; Mobile; rv:162.0", @"Gecko/162.0", @"Firefox/162.0"),
		TsumugiFirefoxOnWindows: TsumugiParts(@"Windows NT 10.0; Win64; x64; rv:162.0", @"Gecko/20100101", @"Firefox/162.0"),
		TsumugiPhone: TsumugiParts(@"iPhone; CPU iPhone OS 17_7_2 like Mac OS X", @"AppleWebKit/605.1.15 (KHTML, like Gecko)", @"Version/17.8.1 Mobile/15E148 Safari/604.1"),
		@"Mozilla/5.0 (Linux; U (a); b) AppleWebKit/1 (c (d)) e (f) g": TsumugiParts(@"Linux; U (a); b", @"AppleWebKit/1 (c (d))", @"e (f) g"),
	};
	for (NSString *userAgent in split) {
		TsumugiCheck([TsumugiUserAgentParts(userAgent) isEqual:split[userAgent]], [@"split: " stringByAppendingString:userAgent]);
		TsumugiCheck([TsumugiUserAgentWithParts(split[userAgent]) isEqual:userAgent], @"    and put together again");
	}

	for (NSString *text in @[@"", @"Mozilla/5.0", @"Mozilla/5.0 (", @"Mozilla/5.0 ()", @"Mozilla/5.0 (a)", @"Mozilla/5.0 (a) ", @"Mozilla/5.0 (a) b", @"Mozilla/5.0 (a) b ", @"Mozilla/5.0 (a) b (c)", @"Mozilla/5.0 (a) b (c) ", @"Mozilla/5.0 (a) b (c", @"Mozilla/5.0 (a)b c", @"Mozilla/5.0 (a b c", @"Mozilla/5.0 () b c", @"Mozilla/4.0 (a) b c", @"Mozilla/5.0 (compatible; Googlebot/2.1; +http://www.google.com/bot.html)", @"curl/8.0"])
		TsumugiCheck(!TsumugiUserAgentParts(text), [@"no parts: " stringByAppendingString:text]);

	NSDictionary *versions = @{TsumugiFirefox: @"5.0 (Android 16)", TsumugiFirefoxOnWindows: @"5.0 (Windows)", @"Mozilla/5.0 (X11; Linux x86_64; rv:162.0) Gecko/20100101 Firefox/162.0": @"5.0 (X11)"};
	for (NSString *userAgent in versions)
		TsumugiCheck([TsumugiAppVersionFor(userAgent) isEqual:versions[userAgent]], [NSString stringWithFormat:@"Firefox's short app version: %@", TsumugiAppVersionFor(userAgent)]);
	for (NSString *userAgent in @[TsumugiChrome, TsumugiChromeOnWindows, TsumugiPhone, @"App/1.0"])
		TsumugiCheck(!TsumugiAppVersionFor(userAgent), @"WebKit answers for the others");

	NSDictionary *phone = split[TsumugiPhone];
	for (NSString *key in TsumugiUserAgentKeys()) {
		TsumugiCheck(TsumugiHasUserAgentParts(TsumugiPhone, @{key: phone[key]}), [key stringByAppendingString:@" alone is found in a user agent"]);
		TsumugiCheck(!TsumugiHasUserAgentParts(TsumugiPhone, @{key: [phone[key] substringToIndex:5]}), @"    but not the beginning of it");
	}
	TsumugiCheck(!TsumugiHasUserAgentParts(TsumugiPhone, @{}), @"no parts are never found");
	TsumugiCheck(TsumugiHasUserAgentParts(@"Mozilla/5.0 (a) b", @{TSUMUGI_SETTING_ENGINE: @"b"}), @"the engine can be the end");
}

// The user agent is nil where the user changed no part of it. Otherwise the parts that weren't changed come from an app without a name.
static BOOL TsumugiIsTold(NSDictionary *settings, NSString *website, NSString *userAgent, id platform, id vendor) {
	NSMutableDictionary *parts = [@{TSUMUGI_SETTING_DEVICE: @"iPhone", TSUMUGI_SETTING_ENGINE: @"WebKit/1", TSUMUGI_SETTING_BROWSER: @"Mobile/1"} mutableCopy];
	NSDictionary *chosen = TsumugiChosenUserAgentParts(settings, website);
	[parts addEntriesFromDictionary:chosen];

	NSString *told = chosen.count ? TsumugiUserAgentWithParts(parts) : nil;
	id toldPlatform = TsumugiIdentityFor(settings, website, TSUMUGI_SETTING_PLATFORM) ?: NSNull.null;
	id toldVendor = TsumugiIdentityFor(settings, website, TSUMUGI_SETTING_VENDOR) ?: NSNull.null;
	return (told == userAgent || [told isEqual:userAgent]) && [toldPlatform isEqual:platform] && [toldVendor isEqual:vendor];
}

static void TsumugiCheckIdentity(void) {
	NSNull *own = NSNull.null;
	NSString *site = @"example.com";
	TsumugiCheck(TsumugiIsTold(@{}, site, nil, own, own), @"nothing changed means the device's own texts");
	TsumugiCheck(TsumugiIsTold(TsumugiUserAgentParts(TsumugiChrome), site, TsumugiChrome, @"Linux armv81", @"Google Inc."), @"platform and vendor fit Chrome on Android");
	TsumugiCheck(TsumugiIsTold(TsumugiUserAgentParts(TsumugiChromeOnWindows), site, TsumugiChromeOnWindows, @"Win32", @"Google Inc."), @"and on Windows");
	TsumugiCheck(TsumugiIsTold(TsumugiUserAgentParts(TsumugiFirefox), site, TsumugiFirefox, @"Linux armv81", @""), @"and Firefox on Android");
	TsumugiCheck(TsumugiIsTold(TsumugiUserAgentParts(TsumugiPad), site, TsumugiPad, @"iPad", own), @"and Safari on an iPad, whose vendor stays");
	TsumugiCheck(TsumugiIsTold(@{TSUMUGI_SETTING_PLATFORM: @"Own"}, site, nil, @"Own", own), @"a platform alone changes nothing else");
	TsumugiCheck(TsumugiIsTold(@{TSUMUGI_SETTING_DEVICE: @"iPad; CPU OS 17_7_2 like Mac OS X"}, site, @"Mozilla/5.0 (iPad; CPU OS 17_7_2 like Mac OS X) WebKit/1 Mobile/1", @"iPad", own), @"a device alone leaves the app's name");
	TsumugiCheck(TsumugiIsTold(@{TSUMUGI_SETTING_BROWSER: @"Chrome/1"}, site, @"Mozilla/5.0 (iPhone) WebKit/1 Chrome/1", own, @"Google Inc."), @"a browser alone leaves the device");

	NSDictionary *rules = @{site: TsumugiParts(@"Windows 2", @"Rule/2", @""),
		@"example.org": TsumugiParts(@"", @"", @""),
		@"example.net": @{TSUMUGI_SETTING_VENDOR: @"Vendor"},
		@"part.com": @{TSUMUGI_SETTING_ENGINE: @"Part/3"}};
	NSDictionary *settings = TsumugiWithRules(@{TSUMUGI_SETTING_BROWSER: @"Own/1", TSUMUGI_SETTING_PLATFORM: @"Platform"}, rules);
	TsumugiCheck(TsumugiIsTold(settings, @"other.com", @"Mozilla/5.0 (iPhone) WebKit/1 Own/1", @"Platform", own), @"a platform of the user's own stays with a new browser");
	TsumugiCheck(TsumugiIsTold(settings, site, @"Mozilla/5.0 (Windows 2) Rule/2 Mobile/1", @"Win32", own), @"a rule's user agent leaves out the main page's browser and platform");
	TsumugiCheck(TsumugiIsTold(settings, @"example.org", nil, own, own), @"a rule can ask for the device's own texts");
	TsumugiCheck(TsumugiIsTold(settings, @"example.net", @"Mozilla/5.0 (iPhone) WebKit/1 Own/1", @"Platform", @"Vendor"), @"a rule for the vendor leaves the rest alone");
	TsumugiCheck(TsumugiIsTold(settings, @"part.com", @"Mozilla/5.0 (iPhone) Part/3 Mobile/1", own, own), @"one part in a rule is enough for that");

	NSDictionary *below = TsumugiWithRules(@{}, @{site: @{TSUMUGI_SETTING_DEVICE: @"Rule"},
		@"example.org": @{TSUMUGI_SETTING_DEVICE: @"Below", TSUMUGI_SETTING_SUBDOMAINS: @YES}});
	TsumugiCheck([TsumugiIdentityFor(below, @"www.example.com", TSUMUGI_SETTING_DEVICE) isEqualToString:@"Rule"] && TsumugiIsTold(below, @"m.example.com", nil, own, own), @"a rule's text is for the website and its www name");
	TsumugiCheck([TsumugiIdentityFor(below, @"m.example.org", TSUMUGI_SETTING_DEVICE) isEqualToString:@"Below"], @"or for everything below it");
	TsumugiCheck(TsumugiIsChosenUserAgent(settings, @"Mozilla/5.0 (Windows 2) Rule/2 Mobile/1") && TsumugiIsChosenUserAgent(settings, @"Mozilla/5.0 (iPhone) WebKit/1 Own/1"), @"user agents with the user's parts are found");
	TsumugiCheck(!TsumugiIsChosenUserAgent(settings, @"") && !TsumugiIsChosenUserAgent(settings, @"App/1.0") && !TsumugiIsChosenUserAgent(settings, TsumugiPhone) && !TsumugiIsChosenUserAgent(@{}, TsumugiPhone), @"an app's own aren't");

	TsumugiCheck(!TsumugiIsIdentityText(@"a\r\nCookie: b"), @"line breaks are refused");
	TsumugiCheck(!TsumugiIsIdentityText(@"a\tb") && !TsumugiIsIdentityText(@"a\0b") && !TsumugiIsIdentityText(@"\u202Eabc") && !TsumugiIsIdentityText(@"ü"), @"so are control characters and other letters");
	TsumugiCheck(TsumugiIsIdentityText([@"" stringByPaddingToLength:1024 withString:@"a" startingAtIndex:0]) && !TsumugiIsIdentityText([@"" stringByPaddingToLength:1025 withString:@"a" startingAtIndex:0]), @"and texts over 1024 letters");
	for (NSString *text in @[TsumugiChrome, TsumugiFirefox, TsumugiPad])
		TsumugiCheck(TsumugiIsIdentityText(text), text);
}

static BOOL TsumugiShows(NSDictionary *settings, NSString *website, NSDictionary *standard, NSString *userAgent, NSString *platform, NSString *vendor) {
	NSMutableDictionary *shown = [NSMutableDictionary dictionary];
	for (NSString *key in TsumugiIdentityKeys())
		shown[key] = TsumugiShownIdentity(settings, website, key, standard);

	return [TsumugiUserAgentWithParts(shown) isEqualToString:userAgent] && [shown[TSUMUGI_SETTING_PLATFORM] isEqualToString:platform] && [shown[TSUMUGI_SETTING_VENDOR] isEqualToString:vendor];
}

static void TsumugiCheckFields(void) {
	NSMutableDictionary *standard = [TsumugiUserAgentParts(TsumugiPhone) mutableCopy];
	standard[TSUMUGI_SETTING_PLATFORM] = @"iPhone";
	standard[TSUMUGI_SETTING_VENDOR] = @"Apple Computer, Inc.";
	NSDictionary *empty = @{};
	NSString *site = @"example.com";
	TsumugiCheck(TsumugiShows(empty, nil, standard, TsumugiPhone, @"iPhone", @"Apple Computer, Inc."), @"the fields start with the device's own texts");

	for (NSArray<NSString *> *browser in @[@[TsumugiChrome, @"Linux armv81", @"Google Inc."], @[TsumugiChromeOnWindows, @"Win32", @"Google Inc."], @[TsumugiFirefox, @"Linux armv81", @""]]) {
		NSDictionary *parts = TsumugiUserAgentParts(browser[0]);
		NSDictionary *pasted = TsumugiWithUserAgentParts(empty, nil, parts, standard);
		TsumugiCheck([pasted isEqual:parts] && TsumugiShows(pasted, nil, standard, browser[0], browser[1], browser[2]), [@"pasted, only its parts are stored: " stringByAppendingString:browser[0]]);

		NSDictionary *typed = empty;
		for (NSString *key in TsumugiUserAgentKeys())
			typed = TsumugiWithIdentity(typed, nil, key, parts[key], standard);
		TsumugiCheck([typed isEqual:pasted], @"    typed one after the other, it's the same");

		for (NSString *key in TsumugiUserAgentKeys())
			typed = TsumugiWithIdentity(typed, nil, key, @"", standard);
		TsumugiCheck([typed isEqual:empty], @"    clearing them brings the defaults back");
		TsumugiCheck([TsumugiWithUserAgentParts(pasted, nil, TsumugiUserAgentParts(TsumugiPhone), standard) isEqual:empty], @"    so does pasting the default");
	}

	NSDictionary *pad = TsumugiWithUserAgentParts(empty, nil, TsumugiUserAgentParts(TsumugiPad), standard);
	TsumugiCheck([pad isEqual:@{TSUMUGI_SETTING_DEVICE: @"iPad; CPU OS 17_7_2 like Mac OS X"}], @"parts that are the same as the default aren't stored");

	NSDictionary *chrome = TsumugiWithUserAgentParts(empty, nil, TsumugiUserAgentParts(TsumugiChrome), standard);
	TsumugiCheck([TsumugiWithIdentity(chrome, nil, TSUMUGI_SETTING_VENDOR, @"Google Inc.", standard) isEqual:chrome], @"a text that is there anyway isn't stored");
	NSDictionary *mixed = TsumugiWithIdentity(chrome, nil, TSUMUGI_SETTING_PLATFORM, @"iPhone", standard);
	TsumugiCheck([mixed[TSUMUGI_SETTING_PLATFORM] isEqual:@"iPhone"], @"the device's platform is stored next to another user agent");
	TsumugiCheck(!TsumugiWithIdentity(mixed, nil, TSUMUGI_SETTING_DEVICE, @"", standard)[TSUMUGI_SETTING_PLATFORM], @"and dropped once it is the default again");

	NSDictionary *withRule = TsumugiWithRules(chrome, @{site: @{}});
	NSDictionary *rule = TsumugiWithUserAgentParts(withRule, site, TsumugiUserAgentParts(TsumugiPhone), standard);
	TsumugiCheck([rule[TSUMUGI_SETTING_RULES][site] isEqual:TsumugiParts(@"", @"", @"")] && TsumugiShows(rule, site, standard, TsumugiPhone, @"iPhone", @"Apple Computer, Inc."), @"a rule stores the device's own user agent as empty texts");
	TsumugiCheck([TsumugiWithUserAgentParts(rule, site, TsumugiUserAgentParts(TsumugiChrome), standard) isEqual:withRule], @"and nothing once it is the main page's again");
	TsumugiCheck([TsumugiCleanSettings(rule) isEqual:rule], @"cleaning keeps the empty texts of a rule");

	NSDictionary *windows = TsumugiWithIdentity(withRule, site, TSUMUGI_SETTING_DEVICE, @"Windows NT 10.0; Win64; x64", standard);
	NSString *shown = [TsumugiChrome stringByReplacingOccurrencesOfString:@"Linux; Android 10; K" withString:@"Windows NT 10.0; Win64; x64"];
	TsumugiCheck([windows[TSUMUGI_SETTING_RULES][site] count] == 3 && TsumugiShows(windows, site, standard, shown, @"Win32", @"Google Inc."), @"with one part changed, a rule stores all three");
	NSDictionary *reset = [windows mutableCopy];
	for (NSString *key in TsumugiUserAgentKeys())
		reset = TsumugiWithIdentity(reset, nil, key, @"", standard);
	TsumugiCheck(TsumugiShows(reset, site, standard, shown, @"Win32", @"Google Inc.") && TsumugiShows(reset, nil, standard, TsumugiPhone, @"iPhone", @"Apple Computer, Inc."), @"so it stays whole when the main page changes");
	TsumugiCheck([TsumugiWithIdentity(windows, site, TSUMUGI_SETTING_DEVICE, @"", standard) isEqual:withRule], @"clearing the part follows the main page again");

	NSDictionary *full = TsumugiWithSwitch(TsumugiWithCompiler(TsumugiWithRules(empty, @{site: @{}}), nil, TSUMUGI_COMPILER_FULL), nil, TSUMUGI_SETTING_WEBASSEMBLY, YES);
	TsumugiCheck(TsumugiGeneralPermissions(full) == 31 && [TsumugiShownCompiler(full, site) isEqual:TSUMUGI_COMPILER_FULL] && TsumugiShownSwitch(full, site, TSUMUGI_SETTING_WEBASSEMBLY), @"a rule shows the main page's JIT and WebAssembly");

	NSDictionary *basic = TsumugiWithCompiler(full, site, TSUMUGI_COMPILER_BASIC);
	TsumugiCheck([basic[TSUMUGI_SETTING_RULES][site] isEqual:@{TSUMUGI_SETTING_COMPILER: TSUMUGI_COMPILER_BASIC}] && !TsumugiShownSwitch(basic, site, TSUMUGI_SETTING_WEBASSEMBLY), @"a rule stores another JIT, and WebAssembly is off then");
	TsumugiCheck([TsumugiWithCompiler(basic, site, TSUMUGI_COMPILER_FULL) isEqual:full], @"and nothing once it is the same again");
	TsumugiCheck([TsumugiWithCompiler(full, nil, TSUMUGI_COMPILER_OFF) isEqual:TsumugiWithRules(empty, @{site: @{}})], @"turning the JIT off forgets WebAssembly");
	TsumugiCheck([TsumugiWithCompiler(full, site, TSUMUGI_COMPILER_OFF)[TSUMUGI_SETTING_RULES][site] isEqual:@{TSUMUGI_SETTING_COMPILER: TSUMUGI_COMPILER_OFF}], @"a rule can store Off");

	NSDictionary *silent = TsumugiWithSwitch(full, site, TSUMUGI_SETTING_VOICE_CALLS, NO);
	TsumugiCheck([silent[TSUMUGI_SETTING_RULES][site] isEqual:@{TSUMUGI_SETTING_VOICE_CALLS: @NO}] && [TsumugiWithSwitch(silent, site, TSUMUGI_SETTING_VOICE_CALLS, YES) isEqual:full], @"a rule stores a switch only while it is different");
	TsumugiCheck([TsumugiWithSwitch(empty, nil, TSUMUGI_SETTING_ENABLED, YES) isEqual:empty] && [TsumugiWithSwitch(empty, nil, TSUMUGI_SETTING_ENABLED, NO) isEqual:@{TSUMUGI_SETTING_ENABLED: @NO}], @"Tsumugi is on without a value");
	TsumugiCheck([TsumugiWithSwitch(full, site, TSUMUGI_SETTING_SUBDOMAINS, YES)[TSUMUGI_SETTING_RULES][site] isEqual:@{TSUMUGI_SETTING_SUBDOMAINS: @YES}], @"subdomains are off without a value");
}

static void TsumugiCheckCleaning(void) {
	TsumugiCheck([TsumugiCleanSettings((id) @[]) isEqual:@{}], @"a list instead of settings gives nothing");
	TsumugiCheck([TsumugiCleanSettings(@{TSUMUGI_SETTING_COMPILER: @1,
		TSUMUGI_SETTING_RULES: @"x",
		TSUMUGI_SETTING_DEVICE: @2,
		@"UserAgent": @"Old/1",
		@"Other": @YES}) isEqual:@{}],
		@"wrong types and unknown names are dropped");
	TsumugiCheck([TsumugiCleanSettings(@{TSUMUGI_SETTING_COMPILER: TSUMUGI_COMPILER_OFF}) isEqual:@{}], @"Off is only stored in rules");

	TsumugiCheck([TsumugiCleanSettings(@{TSUMUGI_SETTING_CALLS: @NO,
		@"Compatibility": @YES,
		TSUMUGI_SETTING_RULES: @{@"example.com": @{TSUMUGI_SETTING_CALLS: @YES}}}) isEqual:@{TSUMUGI_SETTING_VOICE_CALLS: @NO,
		TSUMUGI_SETTING_VIDEO_CALLS: @NO,
		TSUMUGI_SETTING_RULES: @{@"example.com": @{TSUMUGI_SETTING_VOICE_CALLS: @YES, TSUMUGI_SETTING_VIDEO_CALLS: @YES}}}],
		@"the one switch for calls from before becomes two");
	TsumugiCheck([TsumugiCleanSettings(@{TSUMUGI_SETTING_ENABLED: @NO,
		TSUMUGI_SETTING_COMPILER: TSUMUGI_COMPILER_FULL,
		TSUMUGI_SETTING_WEBASSEMBLY: @YES}) isEqual:@{TSUMUGI_SETTING_ENABLED: @NO,
		TSUMUGI_SETTING_COMPILER: TSUMUGI_COMPILER_FULL,
		TSUMUGI_SETTING_WEBASSEMBLY: @YES}],
		@"switching Tsumugi off keeps the rest");
	TsumugiCheck([TsumugiCleanSettings(@{TSUMUGI_SETTING_PLATFORM: @"ü",
		TSUMUGI_SETTING_VENDOR: @"",
		TSUMUGI_SETTING_RULES: @{@"example.com": @{TSUMUGI_SETTING_ENABLED: @NO, TSUMUGI_SETTING_VENDOR: @"a\nb"}}}) isEqual:@{TSUMUGI_SETTING_RULES: @{@"example.com": @{}}}],
		@"wrong texts are dropped, and a rule can't switch Tsumugi off");

	TsumugiCheck(!TsumugiSettingIsOn(@{}, TSUMUGI_SETTING_SYSTEM_COMPILER), @"the JIT of iOS's own WebKit is off without a value");
	TsumugiCheck([TsumugiCleanSettings(@{TSUMUGI_SETTING_SYSTEM_COMPILER: @YES,
		TSUMUGI_SETTING_RULES: @{@"example.com": @{TSUMUGI_SETTING_SYSTEM_COMPILER: @YES}}}) isEqual:@{TSUMUGI_SETTING_SYSTEM_COMPILER: @YES,
		TSUMUGI_SETTING_RULES: @{@"example.com": @{}}}],
		@"it is kept on the main page, and a rule can't change it");
	TsumugiCheck([TsumugiWithSwitch(@{TSUMUGI_SETTING_SYSTEM_COMPILER: @YES}, nil, TSUMUGI_SETTING_SYSTEM_COMPILER, NO) isEqual:@{}], @"switching it off again stores nothing");

	NSDictionary *rules = @{@"Example.com": @{},
		@"com": @{},
		@"a..b": @{},
		@"": @{},
		@"a/b.c": @{},
		@"example.com": @{TSUMUGI_SETTING_COMPILER: @"Fast", TSUMUGI_SETTING_RULES: @{}},
		@"localhost": @{},
		@"10.0.0.1": @{TSUMUGI_SETTING_SUBDOMAINS: @YES},
		@"0.0.1": @{},
		@"10.0.0.256": @{},
		@"10.0.0.01": @{},
		@"co.uk": @{},
		@"github.io": @{},
		@"x.org": @"y"};
	TsumugiCheck([TsumugiCleanSettings(@{TSUMUGI_SETTING_RULES: rules}) isEqual:@{TSUMUGI_SETTING_RULES: @{@"example.com": @{}, @"localhost": @{}, @"10.0.0.1": @{TSUMUGI_SETTING_SUBDOMAINS: @YES}}}], @"rules with a wrong or shared name or a wrong value are dropped");
}

static void TsumugiCheckWebsiteNames(void) {
	NSDictionary<NSString *, NSString *> *names = @{
		@"example.com": @"example.com",
		@" https://user:secret@WWW.Example.com:8443/a?b=c#d ": @"example.com",
		@"m.example.com.": @"m.example.com",
		@"www.gov.uk": @"www.gov.uk",
		@"www.co.uk/x": @"www.co.uk",
		@"http://10.0.0.1:8080/": @"10.0.0.1",
		@"localhost:3000": @"localhost",
		@"münchen.example": @"xn--mnchen-3ya.example",
		@"bücher.example/ü": @"xn--bcher-kva.example",
		@"example。com": @"example.com",
	};
	for (NSString *text in names)
		TsumugiCheck([TsumugiWebsiteFromText(text) isEqualToString:names[text]], [NSString stringWithFormat:@"%@ -> %@", text, TsumugiWebsiteFromText(text)]);

	for (NSString *text in @[@"", @"   ", @"example", @"co.uk", @"https://github.io", @"a b.com", @"*.example.com", @"[::1]", @"https://", @"exa\u200Dmple.com", @"300.1.1.1"])
		TsumugiCheck(!TsumugiWebsiteFromText(text), [NSString stringWithFormat:@"refused: %@ -> %@", text, TsumugiWebsiteFromText(text)]);
}

int main(void) {
	@autoreleasepool {
		TsumugiCheckWebsiteNames();
		TsumugiCheckRules();
		TsumugiCheckParts();
		TsumugiCheckIdentity();
		TsumugiCheckFields();
		TsumugiCheckCleaning();
		printf("%d failed\n", TsumugiFailures);
	}

	return TsumugiFailures > 0;
}
