#import "main.h"

// usage: test FOLDER ORDER MODE   ORDER is when the app's code arrives: "linked" is before the tweak starts, "after" is after it, and with "late" the framework comes along with it.
// "at once" is "late" without giving the main thread a turn first.
// ORDER "loading" checks that a category's +load still runs when something else used the framework before it.
// ORDER "pages" only checks that writing to a page of the shared cache leaves it writable for the libraries that share it.
static BOOL loaded;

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

int main(int argc, char **argv) {
	@autoreleasepool {
		NSString *folder = @(argv[1]);
		NSString *order = @(argv[2]);
		NSString *mode = @(argv[3]);
		if ([order isEqual:@"pages"]) return TsumugiCheckPages();

		NSString *framework = [folder stringByAppendingPathComponent:@"WebKit"];
		NSString *app = [folder.stringByDeletingLastPathComponent stringByAppendingPathComponent:@"App"];
		BOOL missing = [mode isEqual:@"missing"];

		if ([order isEqual:@"linked"]) dlopen(app.fileSystemRepresentation, RTLD_NOW);
		if ([@[@"after", @"loading"] containsObject:order]) dlopen(framework.fileSystemRepresentation, RTLD_NOW);

		TsumugiWaitForFirstUse(framework, ^BOOL {
			loaded = YES;
			return TsumugiPrepareClasses(missing ? "/nowhere" : folder.fileSystemRepresentation, @[framework]);
		});

		if ([order isEqual:@"loading"]) return TsumugiCheckLoading(folder);

		void *image = dlopen(app.fileSystemRepresentation, RTLD_NOW);
		int (*runChecks)(NSString *, BOOL, BOOL *, Class (*)(Class)) = (int (*)(NSString *, BOOL, BOOL *, Class (*)(Class)))dlsym(image, "TsumugiRunChecks");
		if (!runChecks) return 1;

		if ([order isEqual:@"late"]) CFRunLoopRunInMode(kCFRunLoopDefaultMode, 0.05, false);
		return runChecks(mode, missing || [order isEqual:@"at once"], &loaded, TsumugiUsedClass);
	}
}
