#pragma once

#import <Foundation/Foundation.h>

#if DEBUG
extern char *sandbox_extension_issue_file(const char *extensionClass, const char *path, uint32_t flags);

void TsumugiReportPrepare(void);
void TsumugiReport(NSString *format, ...) NS_FORMAT_FUNCTION(1, 2);
NSString *TsumugiReportCaller(void);
#else
	#define TsumugiReportPrepare()
	#define TsumugiReport(...)
#endif
