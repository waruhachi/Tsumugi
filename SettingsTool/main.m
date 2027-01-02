#import "main.h"

enum { TsumugiLongestInput = 1 << 20 };
enum { TsumugiAdminPersona = 99 };
enum { TsumugiOverridePersona = 1 };

// Tells the tool that it was started by itself.
static const char *const TsumugiAgain = "again";

// RootHide's Bootstrap opens a copy of the Settings app from its own folder.
static BOOL TsumugiIsSettingsApp(const char *path) {
	NSString *app = @"/Applications/Preferences.app/Preferences";
	for (NSString *place in @[app, @"/private/var/staged_system_apps/Preferences.app/Preferences", jbroot(app)]) {
		char *resolved = realpath(place.fileSystemRepresentation, NULL);
		BOOL same = !strcmp(path, place.fileSystemRepresentation) || (resolved && !strcmp(path, resolved));
		free(resolved);
		if (same) return YES;
	}

	return NO;
}

// Apps that show the settings pages of tweaks. Only root can put an app in the jailbreak's own folder. A rootful jailbreak shares it with Apple's apps, such as Safari, which don't get an answer.
static BOOL TsumugiIsJailbreakApp(const char *path) {
	char *folder = realpath(jbroot(@"/Applications").fileSystemRepresentation, NULL);
	if (!folder) return NO;

	NSString *app = @(path).stringByDeletingLastPathComponent;
	BOOL inside = [app.stringByDeletingLastPathComponent isEqualToString:@(folder)];
	free(folder);

	NSString *identifier = inside ? [NSBundle bundleWithPath:app].bundleIdentifier : nil;
	return identifier && ![identifier.lowercaseString hasPrefix:@"com.apple."];
}

// This runs as root for whoever starts it, so only these and root itself get an answer. SpringBoard has the module for Control Center.
static BOOL TsumugiIsAllowed(void) {
	if (getuid() == 0) return YES;

	char path[4096] = {0};
	if (proc_pidpath(getppid(), path, sizeof path) <= 0) return NO;

	return !strcmp(path, "/System/Library/CoreServices/SpringBoard.app/SpringBoard") || TsumugiIsSettingsApp(path) || TsumugiIsJailbreakApp(path);
}

// Some jailbreaks don't start this tool as root. It may ask for that itself, so it starts once more and passes its input on.
static int TsumugiStartAsRoot(void) {
	char path[4096] = {0};
	if (proc_pidpath(getpid(), path, sizeof path) <= 0) return TsumugiNotRoot;

	posix_spawnattr_t attributes;
	posix_spawnattr_init(&attributes);
	posix_spawnattr_set_persona_np(&attributes, TsumugiAdminPersona, TsumugiOverridePersona);
	posix_spawnattr_set_persona_uid_np(&attributes, 0);
	posix_spawnattr_set_persona_gid_np(&attributes, 0);

	char *arguments[] = {path, (char *)TsumugiAgain, NULL};
	pid_t process = 0;
	int failure = posix_spawn(&process, path, NULL, &attributes, arguments, NULL);
	posix_spawnattr_destroy(&attributes);
	if (failure) return TsumugiNotRoot;

	int status = 0;
	while (waitpid(process, &status, 0) < 0)
		if (errno != EINTR) return TsumugiNotRoot;

	return WIFEXITED(status) ? WEXITSTATUS(status) : TsumugiNotRoot;
}

static NSDictionary<NSString *, id> *TsumugiReadInput(void) {
	NSMutableData *input = [NSMutableData data];
	uint8_t buffer[4096];
	ssize_t length;
	while ((length = read(STDIN_FILENO, buffer, sizeof buffer)) > 0) {
		[input appendBytes:buffer length:(NSUInteger)length];
		if (input.length > TsumugiLongestInput) return nil;
	}
	if (length < 0) return nil;

	id settings = [NSPropertyListSerialization propertyListWithData:input options:NSPropertyListImmutable format:NULL error:NULL];
	return [settings isKindOfClass:NSDictionary.class] ? TsumugiCleanSettings(settings) : nil;
}

static BOOL TsumugiSave(NSDictionary<NSString *, id> *settings) {
	NSData *data = [NSPropertyListSerialization dataWithPropertyList:settings format:NSPropertyListXMLFormat_v1_0 options:0 error:NULL];
	NSString *path = [TsumugiSettingsFolder() stringByAppendingPathComponent:TSUMUGI_SETTINGS_FILE];
	NSString *pattern = [path stringByAppendingString:@".XXXXXX"];
	char *temporary = strdup(pattern.fileSystemRepresentation);

	int file = data ? mkstemp(temporary) : -1;
	BOOL saved = file >= 0 && write(file, data.bytes, data.length) == (ssize_t)data.length && !fchown(file, 0, 0) && !fchmod(file, 0644);

	// Without this, a forced restart right after the rename can leave an empty file.
	saved = saved && !fsync(file);
	if (file >= 0) close(file);

	saved = saved && !rename(temporary, path.fileSystemRepresentation);
	if (!saved && file >= 0) unlink(temporary);

	free(temporary);
	return saved;
}

// Safari, its in-app sheet and websites on the Home Screen stay open in the background, and an app only picks its WebKit when it starts.
static void TsumugiCloseSafari(void) {
	int room = proc_listallpids(NULL, 0) + 64;
	pid_t *processes = calloc((size_t)room, sizeof(pid_t));
	int count = proc_listallpids(processes, room * (int)sizeof(pid_t));

	for (int index = 0; index < count; index++) {
		char path[4096] = {0};
		if (proc_pidpath(processes[index], path, sizeof path) <= 0) continue;

		if ([@[@"MobileSafari", @"SafariViewService", @"Web", @"WebSheet"] containsObject:@(path).lastPathComponent]) kill(processes[index], SIGKILL);
	}

	free(processes);
}

int main(int argc, char *argv[]) {
	@autoreleasepool {
		if (!TsumugiIsAllowed()) return TsumugiNotAllowed;

		if (geteuid()) return argc == 2 && !strcmp(argv[1], TsumugiAgain) ? TsumugiNotRoot : TsumugiStartAsRoot();

		// The package runs this with "refresh" when it's updated, which leaves out settings that no longer exist.
		BOOL refresh = argc == 2 && !strcmp(argv[1], "refresh");
		NSDictionary<NSString *, id> *stored = TsumugiReadSettings(TsumugiSettingsFolder());
		NSDictionary<NSString *, id> *settings = refresh ? stored : TsumugiReadInput();
		if (!settings) return TsumugiNotUnderstood;

		if (!TsumugiSave(settings)) return TsumugiNotWritten;

		if (TsumugiSettingIsOn(settings, TSUMUGI_SETTING_ENABLED) != TsumugiSettingIsOn(stored, TSUMUGI_SETTING_ENABLED)) TsumugiCloseSafari();

		// Open apps give their pages new processes where something changed.
		notify_post(TSUMUGI_SETTINGS_CHANGED);
		return TsumugiSaved;
	}
}
