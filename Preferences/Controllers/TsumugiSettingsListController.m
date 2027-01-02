#import "TsumugiSettingsListController.h"

@implementation TsumugiSettingsListController

- (NSString *)website {
	return [self.specifier propertyForKey:@"website"];
}

- (NSArray<PSSpecifier *> *)securityRows {
	return @[
		[self groupWithTitle:TsumugiText(@"security.title") footer:TsumugiText(@"security.footer")],
		[self compilerRow],
		[self switchWithTitle:TsumugiText(@"security.webassembly") key:TSUMUGI_SETTING_WEBASSEMBLY],
	];
}

- (NSArray<PSSpecifier *> *)websiteRows {
	return @[
		[self groupWithTitle:TsumugiText(@"features.title") footer:TsumugiText(@"features.footer")],
		[self switchWithTitle:TsumugiText(@"features.webgl") key:TSUMUGI_SETTING_WEBGL],
		[self switchWithTitle:TsumugiText(@"features.voice") key:TSUMUGI_SETTING_VOICE_CALLS],
		[self switchWithTitle:TsumugiText(@"features.video") key:TSUMUGI_SETTING_VIDEO_CALLS],
		[self groupWithTitle:TsumugiText(@"agent.title") footer:nil],
		[self fieldWithTitle:TsumugiText(@"agent.device") key:TSUMUGI_SETTING_DEVICE],
		[self fieldWithTitle:TsumugiText(@"agent.engine") key:TSUMUGI_SETTING_ENGINE],
		[self fieldWithTitle:TsumugiText(@"agent.browser") key:TSUMUGI_SETTING_BROWSER],
		[self fieldWithTitle:TsumugiText(@"agent.platform") key:TSUMUGI_SETTING_PLATFORM],
		[self fieldWithTitle:TsumugiText(@"agent.vendor") key:TSUMUGI_SETTING_VENDOR],
	];
}

- (BOOL)isAvailable:(PSSpecifier *)specifier {
	if (TsumugiFindProblem() || !TsumugiSettingIsOn(self.settings, TSUMUGI_SETTING_ENABLED)) return NO;
	if (![specifier.identifier isEqualToString:TSUMUGI_SETTING_WEBASSEMBLY]) return YES;

	return [TsumugiShownCompiler(self.settings, self.website) isEqualToString:TSUMUGI_COMPILER_FULL];
}

- (PSSpecifier *)switchWithTitle:(NSString *)title key:(NSString *)key {
	PSSpecifier *specifier = [self rowWithTitle:title type:PSSwitchCell set:@selector(setSwitch:specifier:) get:@selector(readSwitch:)];
	specifier.identifier = key;
	return specifier;
}

- (NSNumber *)readSwitch:(PSSpecifier *)specifier {
	return @(TsumugiShownSwitch(self.settings, self.website, specifier.identifier));
}

- (void)setSwitch:(NSNumber *)value specifier:(PSSpecifier *)specifier {
	[self store:TsumugiWithSwitch(TsumugiStoredSettings(), self.website, specifier.identifier, value.boolValue)];
}

- (PSSpecifier *)compilerRow {
	PSSpecifier *specifier = [self rowWithTitle:TsumugiText(@"jit.title") type:PSStaticTextCell set:@selector(setCompiler:specifier:) get:@selector(readCompiler:)];
	specifier.identifier = TSUMUGI_SETTING_COMPILER;
	[specifier setProperty:TsumugiChoiceCell.class forKey:@"cellClass"];
	[specifier setProperty:self.compilers forKey:@"values"];
	[specifier setProperty:@[TsumugiText(@"jit.off"), TsumugiText(@"jit.basic"), TsumugiText(@"jit.full")] forKey:@"titles"];
	return specifier;
}

- (NSArray<NSString *> *)compilers {
	return @[TSUMUGI_COMPILER_OFF, TSUMUGI_COMPILER_BASIC, TSUMUGI_COMPILER_FULL];
}

- (NSString *)readCompiler:(PSSpecifier *)specifier {
	return TsumugiShownCompiler(self.settings, self.website);
}

- (void)setCompiler:(NSString *)compiler specifier:(PSSpecifier *)specifier {
	void (^store)(void) = ^{
		[self store:TsumugiWithCompiler(TsumugiStoredSettings(), self.website, compiler)];
	};

	if ([compiler isEqualToString:TSUMUGI_COMPILER_OFF]) {
		store();
		return;
	}

	BOOL full = [compiler isEqualToString:TSUMUGI_COMPILER_FULL];
	NSString *message = !full ? @"jit.basic_message" : self.website ? @"rules.full_message"
																	: @"jit.full_message";
	[self askWithTitle:TsumugiText(full ? @"jit.full_title" : @"jit.basic_title") message:TsumugiText(message) action:TsumugiText(@"jit.action") then:store];
}

- (PSSpecifier *)fieldWithTitle:(NSString *)title key:(NSString *)key {
	PSSpecifier *specifier = [self rowWithTitle:title type:PSStaticTextCell set:NULL get:@selector(readField:)];
	specifier.identifier = key;
	[specifier setProperty:TsumugiTextCell.class forKey:@"cellClass"];
	return specifier;
}

- (NSString *)readField:(PSSpecifier *)specifier {
	return TsumugiShownIdentity(self.settings, self.website, specifier.identifier, TsumugiStandardIdentity());
}

- (void)textViewDidChange:(UITextView *)field {
	[self.table performBatchUpdates:nil completion:nil];
}

- (NSString *)trimmedText:(NSString *)text {
	return [text stringByTrimmingCharactersInSet:NSCharacterSet.whitespaceAndNewlineCharacterSet];
}

- (BOOL)isPartOfUserAgent:(PSSpecifier *)specifier {
	return [TsumugiUserAgentKeys() containsObject:specifier.identifier];
}

- (BOOL)textView:(UITextView *)field shouldChangeTextInRange:(NSRange)range replacementText:(NSString *)text {
	NSString *pasted = [self trimmedText:text];
	BOOL complete = [self isPartOfUserAgent:TsumugiSpecifierOfField(field)] && TsumugiUserAgentParts(pasted);
	if (!complete && ![text isEqualToString:@"\n"]) return YES;

	// A complete user agent fills three fields, wherever it was put in this one.
	if (complete) field.text = pasted;
	[field resignFirstResponder];
	return NO;
}

- (void)textViewDidEndEditing:(UITextView *)field {
	PSSpecifier *specifier = TsumugiSpecifierOfField(field);
	NSString *text = [self trimmedText:field.text];
	if (!TsumugiIsIdentityText(text)) {
		[self refuseText:@"agent.wrong_message"];
		return;
	}

	// One that doesn't fit may have been pasted into the middle of the text that was there.
	BOOL complete = [self isPartOfUserAgent:specifier] && [text containsString:@"Mozilla/"];
	NSDictionary<NSString *, NSString *> *parts = complete ? TsumugiUserAgentParts(text) : nil;
	if (complete && !parts) {
		[self refuseText:@"agent.wrong_form"];
		return;
	}

	NSDictionary<NSString *, NSString *> *standard = TsumugiStandardIdentity();
	if (parts) [self store:TsumugiWithUserAgentParts(TsumugiStoredSettings(), self.website, parts, standard)];
	else if ([text isEqualToString:[self readField:specifier]])
		[self refresh];
	else
		[self store:TsumugiWithIdentity(TsumugiStoredSettings(), self.website, specifier.identifier, text, standard)];
}

- (void)refuseText:(NSString *)reason {
	[self showTitle:TsumugiText(@"agent.wrong_title") message:TsumugiText(reason)];
	[self refresh];
}

- (CGFloat)tableView:(UITableView *)tableView heightForRowAtIndexPath:(NSIndexPath *)indexPath {
	PSSpecifier *specifier = [self specifierAtIndex:[self indexForIndexPath:indexPath]];
	NSArray<Class> *sizedByContent = @[TsumugiChoiceCell.class, TsumugiTextCell.class];
	Class cell = [specifier propertyForKey:@"cellClass"];
	if (cell && [sizedByContent containsObject:cell]) return UITableViewAutomaticDimension;

	return [super tableView:tableView heightForRowAtIndexPath:indexPath];
}

@end
