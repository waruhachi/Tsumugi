#import "TsumugiImages.h"

void *TsumugiStrip(void *pointer) {
	return ptrauth_strip(pointer, ptrauth_key_process_independent_data);
}

// Libraries in the shared cache share pages. An untouched page looks read-only from outside the cache's own map, so the
// nested entry is the one to ask, and a page made writable stays that way for the next library that loads.
BOOL TsumugiWrite(void **slot, void *value) {
	vm_address_t address = (vm_address_t)slot;
	vm_size_t size = 0;
	natural_t depth = 64;
	vm_region_submap_info_data_64_t info = {0};
	mach_msg_type_number_t count = VM_REGION_SUBMAP_INFO_COUNT_64;
	if (vm_region_recurse_64(mach_task_self(), &address, &size, &depth, (vm_region_recurse_info_t)&info, &count)) return NO;

	if (!(info.protection & VM_PROT_WRITE)) {
		vm_address_t page = trunc_page((vm_address_t)slot);
		if (vm_protect(mach_task_self(), page, vm_page_size, FALSE, VM_PROT_READ | VM_PROT_WRITE | VM_PROT_COPY)) return NO;
	}

	*slot = value;
	return YES;
}

const TsumugiHeader *TsumugiFindImage(const char *path) {
	for (uint32_t index = 0; index < _dyld_image_count(); index++) {
		const char *name = _dyld_get_image_name(index);
		if (name && !strcmp(name, path)) return (const TsumugiHeader *)_dyld_get_image_header(index);
	}

	return NULL;
}

void **TsumugiSection(const TsumugiHeader *header, const char *section, unsigned long *count) {
	static const char *const segments[] = {"__DATA", "__DATA_CONST", "__DATA_DIRTY", "__AUTH", "__AUTH_CONST"};

	for (NSUInteger index = 0; index < sizeof segments / sizeof *segments; index++) {
		unsigned long size = 0;
		void **words = (void **)(void *)getsectiondata(header, segments[index], section, &size);
		if (!words) continue;

		*count = size / sizeof(void *);
		return words;
	}

	*count = 0;
	return NULL;
}

BOOL TsumugiIsLinked(const TsumugiHeader *header, NSArray<NSString *> *libraries) {
	const char *names[4] = {0};
	NSUInteger wanted = MIN(libraries.count, sizeof names / sizeof *names);
	for (NSUInteger index = 0; index < wanted; index++) names[index] = libraries[index].UTF8String;

	const struct load_command *command = (const struct load_command *)(header + 1);
	for (uint32_t index = 0; index < header->ncmds; index++) {
		if (command->cmd == LC_LOAD_DYLIB || command->cmd == LC_LOAD_WEAK_DYLIB || command->cmd == LC_REEXPORT_DYLIB) {
			const struct dylib_command *library = (const struct dylib_command *)command;
			const char *name = (const char *)library + library->dylib.name.offset;
			for (NSUInteger other = 0; other < wanted; other++)
				if (!strcmp(name, names[other])) return YES;
		}

		command = (const struct load_command *)((const char *)command + command->cmdsize);
	}

	return NO;
}

static const struct load_command *TsumugiCommand(const TsumugiHeader *header, uint32_t type, const char *segment) {
	const struct load_command *command = (const struct load_command *)(header + 1);
	for (uint32_t index = 0; index < header->ncmds; index++) {
		BOOL named = !segment || !strcmp(((const struct segment_command_64 *)command)->segname, segment);
		if (command->cmd == type && named) return command;

		command = (const struct load_command *)((const char *)command + command->cmdsize);
	}

	return NULL;
}

BOOL TsumugiContains(const TsumugiHeader *header, const void *address) {
	const struct segment_command_64 *text = (const void *)TsumugiCommand(header, LC_SEGMENT_64, SEG_TEXT);
	if (!text) return NO;

	uintptr_t place = (uintptr_t)address - ((uintptr_t)header - text->vmaddr);
	const struct load_command *command = (const struct load_command *)(header + 1);
	for (uint32_t index = 0; index < header->ncmds; index++) {
		const struct segment_command_64 *segment = (const struct segment_command_64 *)command;
		if (command->cmd == LC_SEGMENT_64 && place >= segment->vmaddr && place - segment->vmaddr < segment->vmsize) return YES;

		command = (const struct load_command *)((const char *)command + command->cmdsize);
	}

	return NO;
}

// Libraries the jailbreak inserts can come before it in dyld's list.
const TsumugiHeader *TsumugiExecutable(void) {
	for (uint32_t index = 0; index < _dyld_image_count(); index++) {
		const TsumugiHeader *header = (const TsumugiHeader *)_dyld_get_image_header(index);
		if (header && header->filetype == MH_EXECUTE) return header;
	}

	return NULL;
}

static BOOL TsumugiRebindSection(const struct section_64 *section, uintptr_t slide, const uint32_t *indirect, const struct nlist_64 *symbols, const char *names, const char *symbol, void *replacement) {
	uint32_t type = section->flags & SECTION_TYPE;
	if (type != S_LAZY_SYMBOL_POINTERS && type != S_NON_LAZY_SYMBOL_POINTERS) return NO;

	void **slots = (void **)(section->addr + slide);
	BOOL authenticated = !strncmp(section->sectname, "__auth", 6);
	BOOL found = NO;

	for (uint64_t index = 0; index < section->size / sizeof(void *); index++) {
		uint32_t number = indirect[section->reserved1 + index];
		if (number & (INDIRECT_SYMBOL_ABS | INDIRECT_SYMBOL_LOCAL) || strcmp(names + symbols[number].n_un.n_strx, symbol)) continue;

		void *value = authenticated ? ptrauth_sign_unauthenticated(replacement, ptrauth_key_function_pointer, &slots[index]) : replacement;
		if (!TsumugiWrite(&slots[index], value)) return NO;

		found = YES;
	}

	return found;
}

BOOL TsumugiRebind(const TsumugiHeader *header, const char *symbol, void *replacement) {
	const struct segment_command_64 *text = (const void *)TsumugiCommand(header, LC_SEGMENT_64, SEG_TEXT);
	const struct segment_command_64 *linkedit = (const void *)TsumugiCommand(header, LC_SEGMENT_64, SEG_LINKEDIT);
	const struct symtab_command *table = (const void *)TsumugiCommand(header, LC_SYMTAB, NULL);
	const struct dysymtab_command *dynamic = (const void *)TsumugiCommand(header, LC_DYSYMTAB, NULL);
	if (!text || !linkedit || !table || !dynamic) return NO;

	uintptr_t slide = (uintptr_t)header - text->vmaddr;
	const char *file = (const char *)(linkedit->vmaddr + slide - linkedit->fileoff);
	const struct nlist_64 *symbols = (const struct nlist_64 *)(file + table->symoff);
	const uint32_t *indirect = (const uint32_t *)(file + dynamic->indirectsymoff);
	void *stripped = ptrauth_strip(replacement, ptrauth_key_function_pointer);
	BOOL found = NO;

	const struct load_command *command = (const struct load_command *)(header + 1);
	for (uint32_t index = 0; index < header->ncmds; index++) {
		const struct segment_command_64 *segment = (const struct segment_command_64 *)command;
		const struct section_64 *sections = (const struct section_64 *)(segment + 1);
		for (uint32_t section = 0; command->cmd == LC_SEGMENT_64 && section < segment->nsects; section++)
			found |= TsumugiRebindSection(&sections[section], slide, indirect, symbols, file + table->stroff, symbol, stripped);

		command = (const struct load_command *)((const char *)command + command->cmdsize);
	}

	return found;
}
