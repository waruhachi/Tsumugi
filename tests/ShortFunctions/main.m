#import "main.h"

enum {
	TsumugiRoom = 1 << 20,
	TsumugiReturn = 0xD65F03C0,
	TsumugiBefore = 0x12345678,
};

static int TsumugiFailures;
static uint32_t *TsumugiCode;

static void TsumugiCheck(BOOL passed, NSString *name) {
	if (!passed) TsumugiFailures++;
	printf("%s  %s\n", passed ? "ok    " : "FAILED", name.UTF8String);
}

static int64_t TsumugiRun(const uint32_t *function, int64_t argument) {
	return ((int64_t (*)(int64_t))function)(argument);
}

// Writes the function and a copy of it far away from it. The rest of the memory is breakpoints, so a copy that leaves its own code stops the test.
static size_t TsumugiCopy(const uint32_t *function, size_t length, uint32_t **copied) {
	uint32_t *from = TsumugiCode + 1024 + 7, *to = TsumugiCode + 150 * 1024 + 3;
	uint32_t copy[TsumugiLongestPatch];

	mprotect(TsumugiCode, TsumugiRoom, PROT_READ | PROT_WRITE);
	memset(TsumugiCode, 0, TsumugiRoom);
	memcpy(from, function, length * sizeof *function);

	// Returns its argument plus 7, one page after the function.
	from[1024] = 0x91001C00;
	from[1025] = TsumugiReturn;
	from[-1024] = TsumugiBefore;

	size_t count = TsumugiCopyShortFunction(from, to, copy);
	memcpy(to, copy, count * sizeof *copy);

	// The first instruction is where the branch to the hook goes.
	from[0] = 0;
	mprotect(TsumugiCode, TsumugiRoom, PROT_READ | PROT_EXEC);
	sys_icache_invalidate(TsumugiCode, TsumugiRoom);

	*copied = to;
	return count;
}

static void TsumugiCheckCopies(void) {
	uint32_t *copy;

	// cbz x0, 3rd; b elsewhere; ret, which is objc_lookUpClass from iOS 14 to 17
	const uint32_t lookUp[] = {0xB4000040, 0x14000000 | 1023, TsumugiReturn};
	TsumugiCheck(TsumugiCopy(lookUp, 3, &copy) == 3, @"a function with a skipped branch is copied whole");
	TsumugiCheck(TsumugiRun(copy, 0) == 0 && TsumugiRun(copy, 5) == 12, @"and both ways through it work");

	// adrp x8, next page; ldr w0, [x8, #0x1c]; ret, which is FigServer_IsServerProcess on iOS 14 and 15
	const uint32_t server[] = {0xB0000008, 0xB9401D00, TsumugiReturn};
	TsumugiCheck(TsumugiCopy(server, 3, &copy) == 3 && (uint32_t)TsumugiRun(copy, 0) == 0x91001C00, @"a value on another page is still found");

	const uint32_t before[] = {0xF0FFFFE8, 0xB9401D00, TsumugiReturn};
	TsumugiCheck(TsumugiCopy(before, 3, &copy) == 3 && (uint32_t)TsumugiRun(copy, 0) == TsumugiBefore, @"and on a page before it");

	// adrp x8, next page; ldr w8, [x8, #0x1c]; cmp w8, #0; cset w0, ne; ret, the same on iOS 16
	const uint32_t longer[] = {0xB0000008, 0xB9401D08, 0x7100011F, 0x1A9F07E0, TsumugiReturn};
	TsumugiCheck(TsumugiCopy(longer, 5, &copy) == 5 && TsumugiRun(copy, 0) == 1, @"five instructions still fit");

	const uint32_t branch[] = {0x14000000 | 1024};
	TsumugiCheck(TsumugiCopy(branch, 1, &copy) == 1 && TsumugiRun(copy, 5) == 12, @"another tweak's branch leads to the same place");
}

static void TsumugiCheckRefused(void) {
	uint32_t *copy;
	const uint32_t add = 0x91000400;

	const uint32_t tooLong[] = {add, add, add, add, add, TsumugiReturn};
	TsumugiCheck(!TsumugiCopy(tooLong, 6, &copy), @"a longer function isn't copied");

	const uint32_t skipsTooFar[] = {0xB40000A0, TsumugiReturn, add, add, add, TsumugiReturn};
	TsumugiCheck(!TsumugiCopy(skipsTooFar, 6, &copy), @"nor one that goes on after the copy");

	const uint32_t repeats[] = {0xD1000400, 0xB5FFFFE0, TsumugiReturn};
	TsumugiCheck(!TsumugiCopy(repeats, 3, &copy), @"nor one that goes back to its start");

	const uint32_t inPlace[] = {0x94000100, 0x54000040, 0x36000040, 0x37000040, 0x10000040, 0x58000040, 0x18000040, 0x1C000040, 0x98000040};
	BOOL refused = YES;
	for (size_t index = 0; index < sizeof inPlace / sizeof *inPlace; index++) {
		const uint32_t function[] = {inPlace[index], add, TsumugiReturn};
		refused &= !TsumugiCopy(function, 3, &copy);
	}
	TsumugiCheck(refused, @"nor one with code that only works in its place");
}

static void TsumugiCheckBranches(void) {
	const uint32_t *start = (const uint32_t *)0x180000000;
	uint32_t branch = 0;

	TsumugiCheck(TsumugiMakeBranch(start, start + 1, &branch) && branch == 0x14000001, @"a branch forwards");
	TsumugiCheck(TsumugiMakeBranch(start, start - 1, &branch) && branch == 0x17FFFFFF, @"and backwards");
	TsumugiCheck(TsumugiMakeBranch(start, start + 0x1FFFFFF, &branch) && !TsumugiMakeBranch(start, start + 0x2000000, &branch), @"up to 128 MB away");
	TsumugiCheck(TsumugiMakeBranch(start, start - 0x2000000, &branch) && !TsumugiMakeBranch(start, start - 0x2000001, &branch), @"in both directions");
}

int main(void) {
	@autoreleasepool {
		TsumugiCode = mmap(NULL, TsumugiRoom, PROT_READ | PROT_WRITE, MAP_PRIVATE | MAP_ANON, -1, 0);
		if (TsumugiCode == MAP_FAILED) return 2;

		TsumugiCheckCopies();
		TsumugiCheckRefused();
		TsumugiCheckBranches();

		printf("%d failed\n", TsumugiFailures);
		return TsumugiFailures != 0;
	}
}
