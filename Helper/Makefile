TWEAK_NAME = TsumugiHelper

# Absolute, so arm64 and arm64e don't share the shared files' objects.
TSUMUGI_SWITCH = $(abspath ../Shared/TsumugiSwitch)

$(TWEAK_NAME)_FILES = $(TWEAK_NAME).x $(wildcard TsumugiDecoding/*.x) $(wildcard TsumugiFunctions/*.x) $(wildcard TsumugiServices/*.x) $(wildcard $(TSUMUGI_SWITCH)/*.x) $(wildcard $(TSUMUGI_SWITCH)/*.m) $(wildcard $(abspath ../Shared/TsumugiSettings)/*.m)
$(TWEAK_NAME)_CFLAGS = -fobjc-arc

# Its replacements return objects the caller owns, which ARC would release.
TsumugiServices/TsumugiServices.x_CFLAGS = -fno-objc-arc

include ../Shared/TsumugiSwitch/Flags.mk
include $(THEOS)/makefiles/common.mk
include $(THEOS_MAKE_PATH)/tweak.mk
