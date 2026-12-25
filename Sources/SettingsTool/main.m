#import "main.h"

enum { TsumugiLongestInput = 1 << 20 };

// This runs as root for whoever starts it, so only the Settings app and root itself get an answer.
static BOOL TsumugiIsAllowed(void) {
	if (getuid() == 0) return YES;

	char path[4096] = {0};
	if (proc_pidpath(getppid(), path, sizeof path) <= 0) return NO;

	return !strcmp(path, "/Applications/Preferences.app/Preferences") || !strcmp(path, "/private/var/staged_system_apps/Preferences.app/Preferences");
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
		if (!TsumugiIsAllowed()) return EXIT_FAILURE;

		NSDictionary<NSString *, id> *settings = TsumugiReadInput();
		return settings && TsumugiSave(settings) ? EXIT_SUCCESS : EXIT_FAILURE;
	}
}
