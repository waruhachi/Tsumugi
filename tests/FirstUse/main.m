#import "main.h"

// usage: test FOLDER ORDER MODE   ORDER is when the app's code arrives: "linked" is before the tweak starts, "after" is after it, and with "late" the framework comes along with it.
// "at once" is "late" without giving the main thread a turn first.
// ORDER "loading" checks that a category's +load still runs when something else used the framework before it.
// ORDER "racing" checks that classes from libraries that other threads load during the switch end up on the new framework too. MODE is the number of libraries.
// ORDER "hooked" checks that what tweaks changed in the old framework before this one started also counts for the new one.
// ORDER "pages" only checks that writing to a page of the shared cache leaves it writable for the libraries that share it.
static BOOL loaded;
static _Atomic NSInteger kept;

static BOOL TsumugiCanWrite(vm_address_t address, BOOL nested) {
	vm_size_t size = 0;
	if (!nested) {
		vm_region_basic_info_data_64_t info = {0};
		mach_msg_type_number_t count = VM_REGION_BASIC_INFO_COUNT_64;
		mach_port_t object = MACH_PORT_NULL;
		return !vm_region_64(mach_task_self(), &address, &size, VM_REGION_BASIC_INFO_64, (vm_region_info_t)&info, &count, &object) && (info.protection & VM_PROT_WRITE);
	}

	natural_t depth = 64;
	vm_region_submap_info_data_64_t info = {0};
	mach_msg_type_number_t count = VM_REGION_SUBMAP_INFO_COUNT_64;
	return !vm_region_recurse_64(mach_task_self(), &address, &size, &depth, (vm_region_recurse_info_t)&info, &count) && (info.protection & VM_PROT_WRITE);
}

static int TsumugiCheckPages(void) {
	NSUInteger checked = 0;
	for (uint32_t index = 0; index < _dyld_image_count() && checked < 20; index++) {
		const TsumugiHeader *header = (const TsumugiHeader *)_dyld_get_image_header(index);
		unsigned long size = 0;
		uint8_t *data = (header->flags & MH_DYLIB_IN_CACHE) ? getsegmentdata(header, "__DATA", &size) : NULL;

		for (unsigned long offset = 0; offset < size && checked < 20; offset += vm_page_size) {
			void **slot = (void **)(void *)(data + offset);
			if (TsumugiCanWrite((vm_address_t)slot, NO) || !TsumugiCanWrite((vm_address_t)slot, YES)) continue;

			TsumugiWrite(slot, *slot);
			if (!TsumugiCanWrite((vm_address_t)slot, YES)) {
				printf("FAIL page %p can't be written any more\n", slot);
				return 1;
			}

			printf("ok page %p\n", slot);
			checked++;
		}
	}

	return checked ? 0 : 1;
}

static int TsumugiCheckLoading(NSString *folder) {
	BOOL *didLoad = NULL;
	@try {
		void *image = dlopen([folder.stringByDeletingLastPathComponent stringByAppendingPathComponent:@"Loads"].fileSystemRepresentation, RTLD_NOW);
		didLoad = dlsym(image, "TsumugiDidLoad");
	}
	@catch (NSException *exception) {
		printf("FAIL %s\n", exception.reason.UTF8String);
		return 1;
	}

	BOOL passed = didLoad && *didLoad && loaded;
	printf("%s +load runs after the first use\n", passed ? "ok  " : "FAIL");
	return !passed;
}

// They arrive one after another, so that some do at every point of the switch.
static void TsumugiStartRacers(NSString *folder, NSInteger count, dispatch_group_t group) {
	for (NSInteger index = 0; index < count; index++) dispatch_group_async(group, dispatch_get_global_queue(0, 0), ^{
		NSString *name = [NSString stringWithFormat:@"Racer%ld", index];
		usleep((useconds_t)index * 100);
		dlopen([folder.stringByDeletingLastPathComponent stringByAppendingPathComponent:name].fileSystemRepresentation, RTLD_NOW);
	});
}

static int TsumugiCheckRacers(NSInteger count, dispatch_group_t group) {
	[objc_getClass("WKView") new];
	dispatch_group_wait(group, DISPATCH_TIME_FOREVER);

	NSInteger right = 0;
	for (NSInteger index = 0; index < count; index++) {
		Class racer = NSClassFromString([NSString stringWithFormat:@"TsumugiTestRacer%ld", index]);
		@try {
			if ([[(WKView *)[racer new] edition] isEqual:@"new"]) right++;
		}
		@catch (NSException *exception) {
			printf("FAIL %s\n", exception.reason.UTF8String);
		}
	}

	printf("%s %ld of %ld classes are on the new one\n", right == count ? "ok  " : "FAIL", right, count);
	return right != count;
}

static int TsumugiCheckHook(NSString *name, NSString *expected, NSString * (^call)(void)) {
	NSString *result;
	@try {
		result = call();
	}
	@catch (NSException *exception) {
		result = exception.reason;
	}

	BOOL passed = [result isEqual:expected];
	printf("%s %s: %s\n", passed ? "ok  " : "FAIL", name.UTF8String, result.UTF8String);
	return !passed;
}

static int TsumugiCheckHooks(void) {
	WKHooked *object = [objc_getClass("WKHooked") new];
	int failures = 0;

	failures += TsumugiCheckHook(@"kind", @"tweak new kind", ^{ return [[object class] kind]; });
	failures += TsumugiCheckHook(@"greet", @"tweak new hello you", ^{ return [object greet:@"you"]; });
	failures += TsumugiCheckHook(@"inherited", @"tweak new own", ^{ return object.inherited; });
	failures += TsumugiCheckHook(@"swapped", @"tweak new swapped", ^{ return object.swapped; });
	failures += TsumugiCheckHook(@"chained", @"second first new chained", ^{ return object.chained; });
	failures += TsumugiCheckHook(@"added", @"added to new", ^{ return object.tweakAdded; });

	// These two can't be moved, so the new class keeps its own.
	failures += TsumugiCheckHook(@"captured", @"new captured", ^{ return object.captured; });
	failures += TsumugiCheckHook(@"removed", @"missing", ^{ return [object respondsToSelector:@selector(removed)] ? object.removed : @"missing"; });

	return failures;
}

// The app is told once that it stays on the old framework, and never when it doesn't.
static int TsumugiCheckKept(NSInteger expected) {
	printf("%s told %ld times that the old framework stays\n", kept == expected ? "ok  " : "FAIL", (long)kept);
	return kept != expected;
}

int main(int argc, char **argv) {
	@autoreleasepool {
		NSString *folder = @(argv[1]);
		NSString *order = @(argv[2]);
		NSString *mode = @(argv[3]);
		if ([order isEqual:@"pages"]) return TsumugiCheckPages();

		NSString *framework = [folder stringByAppendingPathComponent:@"WebKit"];
		NSString *app = [folder.stringByDeletingLastPathComponent stringByAppendingPathComponent:@"App"];
		BOOL missing = [mode isEqual:@"missing"];

		if ([@[@"linked", @"racing"] containsObject:order]) dlopen(app.fileSystemRepresentation, RTLD_NOW);
		if ([@[@"after", @"loading"] containsObject:order]) dlopen(framework.fileSystemRepresentation, RTLD_NOW);

		if ([order isEqual:@"hooked"]) {
			for (NSString *name in @[@"Hooks", @"Hooks2"]) dlopen([folder.stringByDeletingLastPathComponent stringByAppendingPathComponent:name].fileSystemRepresentation, RTLD_NOW);
		}

		dispatch_group_t racers = dispatch_group_create();
		TsumugiWaitForFirstUse(framework, ^BOOL {
			loaded = YES;
			if ([order isEqual:@"racing"]) TsumugiStartRacers(folder, mode.integerValue, racers);
			return TsumugiPrepareClasses(missing ? "/nowhere" : folder.fileSystemRepresentation, @[framework]); }, ^{ kept++; });

		if ([order isEqual:@"loading"]) return TsumugiCheckLoading(folder) + TsumugiCheckKept(0);
		if ([order isEqual:@"hooked"]) return TsumugiCheckHooks() + TsumugiCheckKept(0);
		if ([order isEqual:@"racing"]) return TsumugiCheckRacers(mode.integerValue, racers) + TsumugiCheckKept(0);

		void *image = dlopen(app.fileSystemRepresentation, RTLD_NOW);
		int (*runChecks)(NSString *, BOOL, BOOL *, Class (*)(Class)) = (int (*)(NSString *, BOOL, BOOL *, Class (*)(Class)))dlsym(image, "TsumugiRunChecks");
		if (!runChecks) return 1;

		if ([order isEqual:@"late"]) CFRunLoopRunInMode(kCFRunLoopDefaultMode, 0.05, false);
		BOOL old = missing || [order isEqual:@"at once"];
		int failures = TsumugiCheckKept(0);
		failures += runChecks(mode, old, &loaded, TsumugiUsedClass);

		CFRunLoopRunInMode(kCFRunLoopDefaultMode, 0.05, false);
		return failures + TsumugiCheckKept(old ? 1 : 0);
	}
}
