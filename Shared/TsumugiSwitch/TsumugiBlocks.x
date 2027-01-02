#import "TsumugiBlocks.h"

enum {
	TsumugiBlockHasFunctions = 1 << 25,
	TsumugiBlockHasSmallDescriptor = 1 << 22,
	TsumugiBlockHasLayout = (int)(3u << 30),
	TsumugiBlockVariable = 8,
};

typedef enum {
	TsumugiDescribedByLayout = 1,
	TsumugiDescribedInline = 2,
	TsumugiDescribedOutside = 3,
} TsumugiDescription;

typedef enum {
	TsumugiCaptureEnd,
	TsumugiCaptureBytes,
	TsumugiCaptureWords,
	TsumugiCaptureStrong,
	TsumugiCaptureBlock,
	TsumugiCaptureVariable,
	TsumugiCaptureWeak,
} TsumugiCapture;

typedef struct {
	uintptr_t description;
	uintptr_t size;
	const void *more[];
} TsumugiBlockDescriptor;

typedef struct {
	void *isa;
	volatile int flags;
	int reserved;
	void *invoke;
	const TsumugiBlockDescriptor *descriptor;
	void *captures[];
} TsumugiBlock;

typedef void (*TsumugiCaptureHandler)(TsumugiCapture capture, void **slot, void **source);

static void TsumugiKeepCapture(TsumugiCapture capture, void **slot, void **source) {
	switch (capture) {
		case TsumugiCaptureStrong: objc_retain((id)*source); break;
		case TsumugiCaptureBlock: *slot = _Block_copy(*source); break;
		case TsumugiCaptureVariable: _Block_object_assign(slot, *source, TsumugiBlockVariable); break;
		case TsumugiCaptureWeak: objc_copyWeak((id *)slot, (id *)source); break;
		default: break;
	}
}

static void TsumugiFreeCapture(TsumugiCapture capture, void **slot, void **source) {
	switch (capture) {
		case TsumugiCaptureStrong: objc_release((id)*slot); break;
		case TsumugiCaptureBlock: _Block_release(*slot); break;
		case TsumugiCaptureVariable: _Block_object_dispose(*slot, TsumugiBlockVariable); break;
		case TsumugiCaptureWeak: objc_destroyWeak((id *)slot); break;
		default: break;
	}
}

// Four bits hold the number of each kind, in the order given.
static void TsumugiEachCounted(uintptr_t counts, const TsumugiCapture *kinds, const int *shifts, size_t length, void **slot, void **source, TsumugiCaptureHandler handler) {
	for (size_t index = 0; index < length; index++) {
		for (uintptr_t count = counts >> shifts[index] & 0xF; count; count--) handler(kinds[index], slot++, source++);
	}
}

// Every byte holds a kind and one less than its number, and a zero ends the list.
static void TsumugiEachListed(const uint8_t *list, const TsumugiCapture *kinds, size_t length, char *slot, char *source, TsumugiCaptureHandler handler) {
	for (; *list; list++) {
		size_t index = *list >> 4;
		size_t count = (*list & 0xF) + 1;
		TsumugiCapture kind = index < length ? kinds[index] : TsumugiCaptureEnd;
		if (kind == TsumugiCaptureEnd) return;

		size_t step = kind == TsumugiCaptureBytes ? 1 : sizeof(void *);
		for (; count; count--, slot += step, source += step) {
			if (kind >= TsumugiCaptureStrong) handler(kind, (void **)slot, (void **)source);
		}
	}
}

static void TsumugiEachCapture(TsumugiBlock *block, TsumugiBlock *original, TsumugiCaptureHandler handler) {
	static const TsumugiCapture inlineKinds[] = {TsumugiCaptureStrong, TsumugiCaptureBlock, TsumugiCaptureVariable, TsumugiCaptureWeak};
	static const int inlineShifts[] = {8, 12, 16, 20};
	static const TsumugiCapture outsideKinds[] = {TsumugiCaptureEnd, TsumugiCaptureBytes, TsumugiCaptureWords, TsumugiCaptureStrong, TsumugiCaptureBlock, TsumugiCaptureVariable, TsumugiCaptureWeak};
	static const TsumugiCapture shortLayoutKinds[] = {TsumugiCaptureStrong, TsumugiCaptureVariable, TsumugiCaptureWeak};
	static const int shortLayoutShifts[] = {8, 4, 0};
	static const TsumugiCapture layoutKinds[] = {TsumugiCaptureEnd, TsumugiCaptureBytes, TsumugiCaptureWords, TsumugiCaptureStrong, TsumugiCaptureVariable, TsumugiCaptureWeak, TsumugiCaptureWords};

	int flags = block->flags;
	const TsumugiBlockDescriptor *descriptor = ptrauth_strip(block->descriptor, ptrauth_key_process_independent_data);
	if (flags & TsumugiBlockHasSmallDescriptor || !descriptor->description) return;

	uintptr_t before = ((const uintptr_t *)descriptor)[-1];
	void **slot = block->captures;
	void **source = original->captures;

	switch ((TsumugiDescription)(descriptor->description >> 14 & 3)) {
		case TsumugiDescribedInline: {
			TsumugiEachCounted(before, inlineKinds, inlineShifts, 4, slot, source, handler);
			break;
		}

		case TsumugiDescribedOutside: {
			TsumugiEachListed((const uint8_t *)before + 1, outsideKinds, 7, (char *)slot, (char *)source, handler);
			break;
		}

		case TsumugiDescribedByLayout: {
			if ((flags & TsumugiBlockHasLayout) != TsumugiBlockHasLayout) return;

			uintptr_t layout = (uintptr_t)descriptor->more[flags & TsumugiBlockHasFunctions ? 3 : 1];
			if (layout < 0x1000) TsumugiEachCounted(layout, shortLayoutKinds, shortLayoutShifts, 3, slot, source, handler);
			else TsumugiEachListed((const uint8_t *)layout, layoutKinds, 7, (char *)slot, (char *)source, handler);
			break;
		}
	}
}

static void TsumugiDestructBlock(const void *block) {
	TsumugiEachCapture((TsumugiBlock *)block, (TsumugiBlock *)block, TsumugiFreeCapture);
	objc_destructInstance((id)block);
}

%group TsumugiBlocks

%hookf(void *, _Block_copy, const void *block) {
	void *copy = %orig;

	// A block that already lives on the heap comes back as it is, with one more owner.
	if (copy && copy != block) TsumugiEachCapture(copy, (TsumugiBlock *)block, TsumugiKeepCapture);
	return copy;
}

%end

void TsumugiSupportNewBlocks(void) {
	if (@available(iOS 16, *)) return;

	%init(TsumugiBlocks);

	// The first two are what iOS sets itself.
	static const struct TsumugiBlockCallbacks callbacks = {
		.size = sizeof callbacks,
		.retain = (void (*)(const void *))objc_retain,
		.release = (void (*)(const void *))objc_release,
		.destruct = TsumugiDestructBlock,
	};
	_Block_use_RR2(&callbacks);
}
