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

// This runs as root for whoever starts it, so only the Settings app and root itself get an answer.
static BOOL TsumugiIsAllowed(void) {
	if (getuid() == 0) return YES;

	char path[4096] = {0};
	return proc_pidpath(getppid(), path, sizeof path) > 0 && TsumugiIsSettingsApp(path);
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
	if (file >= 0) close(file);

	saved = saved && !rename(temporary, path.fileSystemRepresentation);
	if (!saved && file >= 0) unlink(temporary);

	free(temporary);
	return saved;
}

int main(int argc, char *argv[]) {
	@autoreleasepool {
		if (!TsumugiIsAllowed()) return TsumugiNotAllowed;

		if (geteuid()) return argc == 2 && !strcmp(argv[1], TsumugiAgain) ? TsumugiNotRoot : TsumugiStartAsRoot();

		// The package runs this with "refresh" when it's updated, which leaves out settings that no longer exist.
		BOOL refresh = argc == 2 && !strcmp(argv[1], "refresh");
		NSDictionary<NSString *, id> *settings = refresh ? TsumugiReadSettings(TsumugiSettingsFolder()) : TsumugiReadInput();
		if (!settings) return TsumugiNotUnderstood;

		return TsumugiSave(settings) ? TsumugiSaved : TsumugiNotWritten;
	}
}
