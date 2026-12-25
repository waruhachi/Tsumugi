#import "TsumugiAccessibility.h"

// iOS 14 has no settings per app, so each question gets the setting for the whole device and there is nothing to set.
#define TSUMUGI_SETTING(getter, setter, systemGetter) \
	int getter(CFStringRef application); \
	int getter(CFStringRef application) { \
		return systemGetter() ? 1 : 0; \
	} \
	void setter(int value, CFStringRef application); \
	void setter(int value, CFStringRef application) { \
	}

TSUMUGI_SETTING(_AXDarkenSystemColorsApp, _AXSSetDarkenSystemColorsApp, _AXDarkenSystemColors)
TSUMUGI_SETTING(_AXSEnhanceTextLegibilityEnabledApp, _AXSSetEnhanceTextLegibilityEnabledApp, _AXSEnhanceTextLegibilityEnabled)
TSUMUGI_SETTING(_AXSIncreaseButtonLegibilityApp, _AXSSetIncreaseButtonLegibilityApp, _AXSIncreaseButtonLegibility)
TSUMUGI_SETTING(_AXSInvertColorsEnabledApp, _AXSInvertColorsSetEnabledApp, _AXSInvertColorsEnabled)
TSUMUGI_SETTING(_AXSReduceMotionEnabledApp, _AXSSetReduceMotionEnabledApp, _AXSReduceMotionEnabled)
