#import "main.h"

// The installer is root, and WebKit's processes are not. RootHide also loads a library of its own into its programs when they are root, and ends them because the check's sandbox refuses it.
int main(int argc, char *argv[]) {
	char path[PATH_MAX], folder[PATH_MAX];
	uint32_t size = sizeof(path);
	if (_NSGetExecutablePath(path, &size) || !dirname_r(path, folder)) return EXIT_FAILURE;

	strlcat(folder, "/tsumugi/com.apple.WebKit.GPU", sizeof(folder));
	char *arguments[] = {folder, NULL};
	if (!setgid(TSUMUGI_MOBILE) && !setuid(TSUMUGI_MOBILE)) execv(folder, arguments);

	perror("the check couldn't be started");
	return EXIT_FAILURE;
}
