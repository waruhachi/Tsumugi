#import <Foundation/Foundation.h>
#import <dlfcn.h>
#import <objc/runtime.h>
#import <pthread.h>
#import <sys/stat.h>

#import "TsumugiClasses.h"

// usage: test FOLDER plain|switch   Stands in for an app that reads its own standard error through a pipe, as WhatsApp does for its log.
// The reader needs the runtime's lock for every piece it reads, and the runtime writes a line per class that both libraries have while it holds that lock.
// "plain" opens the new library the way any code would. It is expected to hang, which shows that this test can tell.
// "switch" goes through TsumugiPrepareClasses, which has to get through and leave standard error as it was.
enum { TsumugiHung = 3, TsumugiPatience = 5 };

static void *TsumugiGiveUp(void *context) {
	sleep(TsumugiPatience);
	_exit(TsumugiHung);
}

static void *TsumugiReadErrors(void *context) {
	int input = (int)(intptr_t)context;
	char buffer[4096], name[64];
	unsigned long piece = 0;

	// A name the runtime has never seen, so it can't answer without its lock.
	while (read(input, buffer, sizeof buffer) > 0) {
		snprintf(name, sizeof name, "TsumugiTestMissing%lu", piece++);
		objc_getClass(name);
	}

	return NULL;
}

static ino_t TsumugiErrorsFile(void) {
	struct stat info;
	return fstat(STDERR_FILENO, &info) ? 0 : info.st_ino;
}

int main(int argc, char **argv) {
	@autoreleasepool {
		if (argc != 3) return 2;

		NSString *folder = @(argv[1]);
		NSString *framework = [folder stringByAppendingPathComponent:@"WebKit"];
		if (!dlopen(framework.fileSystemRepresentation, RTLD_NOW)) return 2;

		int ends[2];
		pthread_t reader, timer;
		if (pipe(ends) || dup2(ends[1], STDERR_FILENO) < 0) return 2;
		pthread_create(&reader, NULL, TsumugiReadErrors, (void *)(intptr_t)ends[0]);
		pthread_create(&timer, NULL, TsumugiGiveUp, NULL);
		ino_t before = TsumugiErrorsFile();

		BOOL done;
		if (!strcmp(argv[2], "plain")) done = dlopen([folder stringByAppendingPathComponent:@"TsumugiWebKit.dylib"].fileSystemRepresentation, RTLD_NOW) != NULL;
		else done = TsumugiPrepareClasses(folder.fileSystemRepresentation, @[framework]);

		BOOL same = before && TsumugiErrorsFile() == before;
		printf("%s loaded\n%s standard error is the app's pipe again\n", done ? "ok" : "FAIL", same ? "ok" : "FAIL");
		return done && same ? 0 : 1;
	}
}
