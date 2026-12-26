BUNDLE_NAME = TsumugiPreferences

$(BUNDLE_NAME)_FILES = $(wildcard Controllers/*.m) $(wildcard Helpers/*.m) $(wildcard $(abspath ../Shared/TsumugiSettings)/*.m)
$(BUNDLE_NAME)_CFLAGS = -fobjc-arc

# iOS 14's Settings app was built before classes were signed this way.
ifeq ($(THEOS_PACKAGE_SCHEME),)
$(BUNDLE_NAME)_CFLAGS += -fno-ptrauth-objc-class-ro
endif

$(BUNDLE_NAME)_FRAMEWORKS = UIKit
$(BUNDLE_NAME)_PRIVATE_FRAMEWORKS = Preferences
$(BUNDLE_NAME)_INSTALL_PATH = /Library/PreferenceBundles

include $(THEOS)/makefiles/common.mk
include $(THEOS_MAKE_PATH)/bundle.mk
