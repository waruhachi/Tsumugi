#import "TsumugiStore.h"

static TsumugiAnswer TsumugiWaitFor(pid_t process) {
	int status = 0;
	while (waitpid(process, &status, 0) < 0)
		if (errno != EINTR) return TsumugiNotStarted;

	return WIFEXITED(status) ? WEXITSTATUS(status) : TsumugiNotStarted;
}

static TsumugiAnswer TsumugiSave(NSDictionary<NSString *, id> *settings) {
	NSData *data = [NSPropertyListSerialization dataWithPropertyList:settings format:NSPropertyListBinaryFormat_v1_0 options:0 error:NULL];
	NSString *tool = jbroot(@"/usr/libexec/tsumugi-settings");
	int ends[2];
	if (!data || pipe(ends)) return TsumugiNotStarted;

	fcntl(ends[1], F_SETFD, FD_CLOEXEC);
	fcntl(ends[1], F_SETNOSIGPIPE, 1);

	posix_spawn_file_actions_t actions;
	posix_spawn_file_actions_init(&actions);
	posix_spawn_file_actions_adddup2(&actions, ends[0], STDIN_FILENO);
	posix_spawn_file_actions_addclose(&actions, ends[0]);

	char *arguments[] = {(char *)tool.fileSystemRepresentation, NULL};
	pid_t process = 0;
	int failure = posix_spawn(&process, arguments[0], &actions, NULL, arguments, NULL);
	posix_spawn_file_actions_destroy(&actions);
	close(ends[0]);

	if (!failure) write(ends[1], data.bytes, data.length);
	close(ends[1]);

	TsumugiAnswer answer = failure ? TsumugiNotStarted : TsumugiWaitFor(process);

	// Another tweak in the Settings app can take the tool's answer first, so the file itself decides.
	if ([TsumugiStoredSettings() isEqualToDictionary:TsumugiCleanSettings(settings)]) return TsumugiSaved;

	return answer ? answer : TsumugiNotWritten;
}

NSDictionary<NSString *, id> *TsumugiStoredSettings(void) {
	return TsumugiReadSettings(TsumugiSettingsFolder());
}

TsumugiAnswer TsumugiStore(NSString *key, id value) {
	NSMutableDictionary<NSString *, id> *settings = [TsumugiStoredSettings() mutableCopy];
	settings[key] = value;
	return TsumugiSave(settings);
}

TsumugiAnswer TsumugiResetStore(void) {
	return TsumugiSave(@{});
}
