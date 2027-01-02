# The module for Control Center. CCSupport loads it into SpringBoard.
BUNDLE_NAME = TsumugiControlCenter

# Absolute, so arm64 and arm64e don't share the shared files' objects.
TSUMUGI_HELPERS = $(abspath ../Preferences/Helpers)

$(BUNDLE_NAME)_FILES = $(wildcard *.m) $(TSUMUGI_HELPERS)/TsumugiStore.m $(TSUMUGI_HELPERS)/TsumugiText.m $(TSUMUGI_HELPERS)/TsumugiValues.m $(wildcard $(abspath ../Shared/TsumugiSettings)/*.m)
$(BUNDLE_NAME)_CFLAGS = -fobjc-arc

# iOS 14's SpringBoard was built before classes were signed this way.
ifeq ($(THEOS_PACKAGE_SCHEME),)
$(BUNDLE_NAME)_CFLAGS += -fno-ptrauth-objc-class-ro
endif

$(BUNDLE_NAME)_FRAMEWORKS = CFNetwork UIKit
$(BUNDLE_NAME)_PRIVATE_FRAMEWORKS = ControlCenterUIKit
$(BUNDLE_NAME)_INSTALL_PATH = /Library/ControlCenter/Bundles

include $(THEOS)/makefiles/common.mk
include $(THEOS_MAKE_PATH)/bundle.mk
