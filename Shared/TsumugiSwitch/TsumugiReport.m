#import "TsumugiReport.h"

#if DEBUG
static FILE *TsumugiReportFile;
static CFAbsoluteTime TsumugiReportStart;

// Lets the helpers write their reports next to the app's.
void TsumugiReportPrepare(void) {
	NSString *directory = [NSTemporaryDirectory() stringByAppendingPathComponent:@"tsumugi"];
	[NSFileManager.defaultManager createDirectoryAtPath:directory withIntermediateDirectories:YES attributes:nil error:nil];

	char *token = sandbox_extension_issue_file("com.apple.app-sandbox.read-write", directory.fileSystemRepresentation, 0);
	setenv("TSUMUGI_REPORT", [NSString stringWithFormat:@"%@|%s", directory, token ?: ""].UTF8String, 1);
	TsumugiReportFile = fopen([directory stringByAppendingPathComponent:@"switch.txt"].fileSystemRepresentation, "w");
	if (TsumugiReportFile) setvbuf(TsumugiReportFile, NULL, _IOLBF, 0);

	free(token);
}

void TsumugiReport(NSString *format, ...) {
	if (!TsumugiReportStart) TsumugiReportStart = CFAbsoluteTimeGetCurrent();

	va_list arguments;
	va_start(arguments, format);
	NSString *line = [[NSString alloc] initWithFormat:format arguments:arguments];
	va_end(arguments);

	fprintf(TsumugiReportFile ?: stderr, "%.0f ms %s\n", (CFAbsoluteTimeGetCurrent() - TsumugiReportStart) * 1000, line.UTF8String);
}

NSString *TsumugiReportCaller(void) {
	NSArray<NSString *> *frames = NSThread.callStackSymbols;
	return [@"\n" stringByAppendingString:[[frames subarrayWithRange:NSMakeRange(0, MIN(frames.count, 24u))] componentsJoinedByString:@"\n"]];
}
#endif
