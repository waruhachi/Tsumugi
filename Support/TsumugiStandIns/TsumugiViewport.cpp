#include "TsumugiViewport.h"

static void *TsumugiViewportFunction(const char *name) {
	void *library = dlopen("@loader_path/TsumugiWebCore.dylib", RTLD_LAZY | RTLD_NOLOAD);
	return library ? dlsym(library, name) : nullptr;
}

// Before iOS 16, Safari on an iPad asks for pages at least 1024 points wide and leaves it to WebKit to skip the ones made for any screen. Newer WebKit only skips them for a width it chose itself, so the wish is passed on as one of those.
bool TsumugiSetViewLayoutSize(void *viewport, const void *size, std::optional<double> &&scale, std::optional<double> &&width) {
	static auto setSize = reinterpret_cast<bool (*)(void *, const void *, std::optional<double> &&, std::optional<double> &&)>(TsumugiViewportFunction("_ZN7WebCore21ViewportConfiguration17setViewLayoutSizeERKNS_9FloatSizeEONSt3__18optionalIdEES7_"));
	static auto setMinimumWidth = reinterpret_cast<bool (*)(void *, double)>(TsumugiViewportFunction("_ZN7WebCore21ViewportConfiguration44setMinimumEffectiveDeviceWidthForShrinkToFitEd"));
	if (!setSize || !setMinimumWidth) return false;

	bool changed = setSize(viewport, size, std::move(scale), std::nullopt);
	if (width) changed |= setMinimumWidth(viewport, *width);

	return changed;
}
