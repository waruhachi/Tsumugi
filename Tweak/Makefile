TWEAK_NAME = Tsumugi

# Absolute, so arm64 and arm64e don't share the shared files' objects.
TSUMUGI_SWITCH = $(abspath ../Shared/TsumugiSwitch)

$(TWEAK_NAME)_FILES = $(TWEAK_NAME).x $(wildcard TsumugiFullScreen/*.x) $(wildcard $(TSUMUGI_SWITCH)/*.x) $(wildcard $(TSUMUGI_SWITCH)/*.m) $(wildcard $(abspath ../Shared/TsumugiSettings)/*.m)
$(TWEAK_NAME)_CFLAGS = -fobjc-arc

include ../Shared/TsumugiSwitch/Flags.mk
include $(THEOS)/makefiles/common.mk
include $(THEOS_MAKE_PATH)/tweak.mk
