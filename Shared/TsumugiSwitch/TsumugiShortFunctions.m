#import "TsumugiShortFunctions.h"

BOOL TsumugiMakeBranch(const uint32_t *from, const uint32_t *to, uint32_t *branch) {
	int64_t distance = ((intptr_t)to - (intptr_t)from) / 4;
	if (distance >= 0x2000000 || distance < -0x2000000) return NO;

	*branch = 0x14000000 | ((uint32_t)distance & 0x3FFFFFF);
	return YES;
}

// An adrp counts from the 4 KB page it is on.
static BOOL TsumugiMovePage(const uint32_t *from, const uint32_t *to, uint32_t *code) {
	int64_t pages = (int64_t)((int32_t)(*code << 8) >> 13) * 4 + (*code >> 29 & 3);
	pages += ((intptr_t)from >> 12) - ((intptr_t)to >> 12);
	if (pages >= 0x100000 || pages < -0x100000) return NO;

	*code = (*code & 0x9F00001F) | ((uint32_t)pages & 3) << 29 | ((uint32_t)(pages >> 2) & 0x7FFFF) << 5;
	return YES;
}

// bl, b.cond, tbz, tbnz, adr and loads next to the code. No short function that Tsumugi hooks has them.
static BOOL TsumugiOnlyWorksInPlace(uint32_t code) {
	return code >> 26 == 0x25 || code >> 24 == 0x54 || (code & 0x7E000000) == 0x36000000 || (code & 0x9F000000) == 0x10000000 || (code & 0x3B000000) == 0x18000000;
}

size_t TsumugiCopyShortFunction(const uint32_t *from, const uint32_t *to, uint32_t copy[TsumugiLongestPatch]) {
	int64_t furthest = 0;

	for (int64_t index = 0; index < TsumugiLongestPatch; index++) {
		uint32_t code = from[index];
		if (TsumugiOnlyWorksInPlace(code)) return 0;

		BOOL page = (code & 0x9F000000) == 0x90000000;
		if (page && !TsumugiMovePage(from + index, to + index, &code)) return 0;

		BOOL skips = (code & 0x7E000000) == 0x34000000;
		if (skips) {
			int64_t destination = index + ((int32_t)(code << 8) >> 13);
			if (destination <= index || destination >= TsumugiLongestPatch) return 0;
			furthest = MAX(furthest, destination);
		}

		BOOL branches = code >> 26 == 0x05;
		if (branches) {
			int64_t destination = index + ((int32_t)(code << 6) >> 6);
			if (destination >= 0 && destination < TsumugiLongestPatch) return 0;
			if (!TsumugiMakeBranch(to + index, from + destination, &code)) return 0;
		}

		copy[index] = code;

		// Every kind of br and ret, but not blr.
		BOOL leaves = branches || (code & 0xFE200000) == 0xD6000000;
		if (leaves && index >= furthest) return (size_t)index + 1;
	}

	return 0;
}
