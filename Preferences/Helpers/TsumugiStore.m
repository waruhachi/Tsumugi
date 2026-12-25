#import "TsumugiStore.h"

static BOOL TsumugiWaitFor(pid_t process) {
	int status = 0;
	while (waitpid(process, &status, 0) < 0)
		if (errno != EINTR) return NO;

	return WIFEXITED(status) && WEXITSTATUS(status) == EXIT_SUCCESS;
}

static BOOL TsumugiSave(NSDictionary<NSString *, id> *settings) {
	NSData *data = [NSPropertyListSerialization dataWithPropertyList:settings format:NSPropertyListBinaryFormat_v1_0 options:0 error:NULL];
	NSString *tool = jbroot(@"/usr/libexec/tsumugi-settings");
	int ends[2];
	if (!data || pipe(ends)) return NO;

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

	BOOL sent = !failure && write(ends[1], data.bytes, data.length) == (ssize_t)data.length;
	close(ends[1]);

	return !failure && TsumugiWaitFor(process) && sent;
}

NSDictionary<NSString *, id> *TsumugiStoredSettings(void) {
	return TsumugiReadSettings(TsumugiSettingsFolder());
}

BOOL TsumugiStore(NSString *key, id value) {
	NSMutableDictionary<NSString *, id> *settings = [TsumugiStoredSettings() mutableCopy];
	settings[key] = value;
	return TsumugiSave(settings);
}

BOOL TsumugiResetStore(void) {
	return TsumugiSave(@{});
}
