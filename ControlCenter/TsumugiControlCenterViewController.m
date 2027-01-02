#import "TsumugiControlCenterViewController.h"

typedef NSDictionary<NSString *, id> * (^TsumugiControlCenterChange)(NSDictionary<NSString *, id> *settings);

static NSString *const TsumugiControlCenterOpenRow = @"open";
static NSString *const TsumugiControlCenterBackRow = @"back";

@implementation TsumugiControlCenterViewController {
	int _notification;
	BOOL _showsCompilers;
	NSUInteger _page;
}

- (instancetype)initWithNibName:(NSString *)name bundle:(NSBundle *)bundle {
	if ((self = [super initWithNibName:name bundle:bundle])) {
		__weak typeof(self) weakSelf = self;
		notify_register_dispatch(TSUMUGI_SETTINGS_CHANGED, &_notification, dispatch_get_main_queue(), ^(int token) {
			[weakSelf refresh];
		});
	}

	return self;
}

- (void)dealloc {
	notify_cancel(_notification);
}

- (void)viewDidLoad {
	[super viewDidLoad];

	NSBundle *bundle = [NSBundle bundleForClass:self.class];
	self.glyphImage = [UIImage imageNamed:@"Glyph" inBundle:bundle compatibleWithTraitCollection:nil];
	self.selectedGlyphColor = UIColor.systemBlueColor;

	// Otherwise only the rows with a checkmark line up.
	[self setUseIndentedLayout:YES];
	[self turnToCompilers:NO];
	[self refresh];
}

// Nobody tells the button when Choicy's settings change.
- (void)viewWillAppear:(BOOL)animated {
	[super viewWillAppear:animated];
	[self refresh];
}

// While Tsumugi is off, the other settings don't count, so the list stays closed.
- (BOOL)shouldBeginTransitionToExpandedContentModule {
	return self.selected;
}

// The list loses its items when it closes, and always opens on its first page. While it's closed, VoiceOver reads the title as the module's name.
- (void)willTransitionToExpandedContentMode:(BOOL)expanded {
	[self turnToCompilers:NO];
	if (expanded) [self refresh];

	[super willTransitionToExpandedContentMode:expanded];
}

- (void)refresh {
	NSDictionary<NSString *, id> *settings = TsumugiStoredSettings();
	BOOL on = TsumugiIsNeeded() && !TsumugiFindProblem() && TsumugiSettingIsOn(settings, TSUMUGI_SETTING_ENABLED);

	self.selected = on;

	NSArray<CCUIMenuModuleItem *> *items = _showsCompilers ? [self compilerItemsFor:settings] : [self itemsFor:settings];
	[self setMenuItems:on ? items : @[]];
}

- (void)turnToCompilers:(BOOL)compilers {
	_showsCompilers = compilers;
	_page++;

	self.title = compilers ? TsumugiText(@"jit.title") : @"Tsumugi";
}

// The list removes old rows once its animation ends, even if the same rows are back by then. So each page names its rows differently.
- (CCUIMenuModuleItem *)itemNamed:(NSString *)name title:(NSString *)title handler:(dispatch_block_t)handler {
	return [[CCUIMenuModuleItem alloc] initWithTitle:title identifier:[NSString stringWithFormat:@"%@ %lu", name, (unsigned long)_page] handler:^BOOL {
		handler();
		return NO;
	}];
}

- (NSArray<CCUIMenuModuleItem *> *)itemsFor:(NSDictionary<NSString *, id> *)settings {
	NSMutableArray<CCUIMenuModuleItem *> *items = [NSMutableArray array];
	BOOL full = [TsumugiShownCompiler(settings, nil) isEqualToString:TSUMUGI_COMPILER_FULL];

	[items addObject:[self itemWithPage:YES title:[NSString stringWithFormat:TsumugiText(@"module.jit"), [self titleForCompiler:TsumugiShownCompiler(settings, nil)]]]];
	if (full) [items addObject:[self itemWithSwitch:TSUMUGI_SETTING_WEBASSEMBLY title:TsumugiText(@"security.webassembly") settings:settings]];
	[items addObject:[self itemWithSwitch:TSUMUGI_SETTING_WEBGL title:TsumugiText(@"features.webgl") settings:settings]];
	[items addObject:[self itemWithSwitch:TSUMUGI_SETTING_VOICE_CALLS title:TsumugiText(@"features.voice") settings:settings]];
	[items addObject:[self itemWithSwitch:TSUMUGI_SETTING_VIDEO_CALLS title:TsumugiText(@"features.video") settings:settings]];

	return items;
}

- (NSArray<CCUIMenuModuleItem *> *)compilerItemsFor:(NSDictionary<NSString *, id> *)settings {
	NSMutableArray<CCUIMenuModuleItem *> *items = [NSMutableArray arrayWithObject:[self itemWithPage:NO title:TsumugiText(@"module.back")]];
	for (NSString *compiler in @[TSUMUGI_COMPILER_OFF, TSUMUGI_COMPILER_BASIC, TSUMUGI_COMPILER_FULL])
		[items addObject:[self itemWithCompiler:compiler settings:settings]];

	return items;
}

- (NSString *)titleForCompiler:(NSString *)compiler {
	if ([compiler isEqualToString:TSUMUGI_COMPILER_FULL]) return TsumugiText(@"jit.full");

	return TsumugiText([compiler isEqualToString:TSUMUGI_COMPILER_BASIC] ? @"jit.basic" : @"jit.off");
}

- (CCUIMenuModuleItem *)itemWithPage:(BOOL)compilers title:(NSString *)title {
	__weak typeof(self) weakSelf = self;
	return [self itemNamed:compilers ? TsumugiControlCenterOpenRow : TsumugiControlCenterBackRow title:title handler:^{
		[weakSelf turnToCompilers:compilers];
		[weakSelf refresh];
	}];
}

- (CCUIMenuModuleItem *)itemWithCompiler:(NSString *)compiler settings:(NSDictionary<NSString *, id> *)settings {
	__weak typeof(self) weakSelf = self;
	CCUIMenuModuleItem *item = [self itemNamed:compiler title:[self titleForCompiler:compiler] handler:^{
		[weakSelf chooseCompiler:compiler];
	}];
	item.selected = [TsumugiShownCompiler(settings, nil) isEqualToString:compiler];

	return item;
}

- (CCUIMenuModuleItem *)itemWithSwitch:(NSString *)key title:(NSString *)title settings:(NSDictionary<NSString *, id> *)settings {
	BOOL on = TsumugiShownSwitch(settings, nil, key);
	__weak typeof(self) weakSelf = self;
	CCUIMenuModuleItem *item = [self itemNamed:key title:title handler:^{
		[weakSelf setSwitch:key on:!on];
	}];
	item.selected = on;

	return item;
}

- (UIImage *)leadingImageForMenuItem:(CCUIMenuModuleItem *)item {
	return [item.identifier hasPrefix:TsumugiControlCenterBackRow] ? [self arrowNamed:@"chevron.backward"] : [super leadingImageForMenuItem:item];
}

- (UIImage *)trailingImageForMenuItem:(CCUIMenuModuleItem *)item {
	return [item.identifier hasPrefix:TsumugiControlCenterOpenRow] ? [self arrowNamed:@"chevron.forward"] : [super trailingImageForMenuItem:item];
}

- (UIImage *)arrowNamed:(NSString *)name {
	UIImageSymbolConfiguration *size = [UIImageSymbolConfiguration configurationWithTextStyle:UIFontTextStyleBody scale:UIImageSymbolScaleSmall];
	return [UIImage systemImageNamed:name withConfiguration:[size configurationByApplyingConfiguration:[UIImageSymbolConfiguration configurationWithWeight:UIImageSymbolWeightSemibold]]];
}

- (void)buttonTapped:(id)button forEvent:(UIEvent *)event {
	TsumugiProblem problem = TsumugiFindProblem();
	if (TsumugiIsNeeded() && !problem) {
		[self setSwitch:TSUMUGI_SETTING_ENABLED on:!self.selected];
		return;
	}

	[self authenticateThen:^{
		NSString *title = problem == TsumugiProblemLimited ? @"notice.limited_title" : @"notice.title";
		[self showTitle:TsumugiText(title) message:[self textForProblem:problem]];
	}];
}

- (NSString *)textForProblem:(TsumugiProblem)problem {
	switch (problem) {
		case TsumugiProblemBlocked: return TsumugiText(@"notice.blocked");
		case TsumugiProblemLimited: return TsumugiText(@"notice.limited");
		case TsumugiProblemMissing: return TsumugiText(@"notice.missing");
		case TsumugiProblemChoicy: return TsumugiText(@"notice.choicy");
		default: return TsumugiText(@"enable.not_needed");
	}
}

- (void)setSwitch:(NSString *)key on:(BOOL)on {
	[self authenticateThen:^{
		[self store:^(NSDictionary<NSString *, id> *settings) {
			return TsumugiWithSwitch(settings, nil, key, on);
		}];
	}];
}

- (void)chooseCompiler:(NSString *)compiler {
	dispatch_block_t store = ^{
		[self turnToCompilers:NO];
		[self store:^(NSDictionary<NSString *, id> *settings) {
			return TsumugiWithCompiler(settings, nil, compiler);
		}];
	};

	if ([compiler isEqualToString:TsumugiShownCompiler(TsumugiStoredSettings(), nil)]) {
		[self turnToCompilers:NO];
		[self refresh];
		return;
	}

	[self authenticateThen:^{
		if ([compiler isEqualToString:TSUMUGI_COMPILER_OFF]) {
			store();
			return;
		}

		BOOL full = [compiler isEqualToString:TSUMUGI_COMPILER_FULL];
		UIAlertController *alert = [UIAlertController alertControllerWithTitle:TsumugiText(full ? @"jit.full_title" : @"jit.basic_title") message:TsumugiText(full ? @"jit.full_message" : @"jit.basic_message") preferredStyle:UIAlertControllerStyleAlert];
		[alert addAction:[UIAlertAction actionWithTitle:TsumugiText(@"common.cancel") style:UIAlertActionStyleCancel handler:nil]];
		[alert addAction:[UIAlertAction actionWithTitle:TsumugiText(@"jit.action") style:UIAlertActionStyleDestructive handler:^(UIAlertAction *chosen) {
			store();
		}]];

		[self presentViewController:alert animated:YES completion:nil];
	}];
}

// Control Center also opens on a locked device, where nobody should change how safe it is without the passcode.
- (void)authenticateThen:(dispatch_block_t)then {
	[self.contentModuleContext requestAuthenticationWithCompletionHandler:^(BOOL allowed) {
		if (allowed) dispatch_async(dispatch_get_main_queue(), then);
	}];
}

// Saving waits for a tool, which would hold up the whole Home Screen.
- (void)store:(TsumugiControlCenterChange)change {
	static dispatch_queue_t queue;
	static dispatch_once_t once;
	dispatch_once(&once, ^{
		queue = dispatch_queue_create("moe.waru.tsumugi.controlcenter", DISPATCH_QUEUE_SERIAL);
	});

	dispatch_async(queue, ^{
		TsumugiAnswer answer = TsumugiStoreSettings(change(TsumugiStoredSettings()));

		dispatch_async(dispatch_get_main_queue(), ^{
			[self refresh];
			if (answer) [self showTitle:TsumugiText(@"failure.title") message:TsumugiFailureText(answer)];
		});
	});
}

- (void)showTitle:(NSString *)title message:(NSString *)message {
	UIAlertController *alert = [UIAlertController alertControllerWithTitle:title message:message preferredStyle:UIAlertControllerStyleAlert];
	[alert addAction:[UIAlertAction actionWithTitle:TsumugiText(@"common.ok") style:UIAlertActionStyleDefault handler:nil]];

	[self presentViewController:alert animated:YES completion:nil];
}

@end
