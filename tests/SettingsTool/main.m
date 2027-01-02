#import "main.h"

// Plays an app that saves: starts the tool and ends with its answer.
int main(int argc, char *argv[]) {
	pid_t process = 0;
	char *arguments[] = {argv[1], NULL};
	if (argc != 2 || posix_spawn(&process, argv[1], NULL, NULL, arguments, NULL)) return 100;

	int status = 0;
	waitpid(process, &status, 0);
	return WIFEXITED(status) ? WEXITSTATUS(status) : 101;
}
