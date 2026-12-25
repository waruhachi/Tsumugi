TARGET = iphone:clang:16.5:14.0
ARCHS = arm64 arm64e

include $(THEOS)/makefiles/common.mk

TWEAK_NAME = Tsumugi TsumugiHelper
TOOL_NAME = tsumugi-settings tsumugi-check
BUNDLE_NAME = TsumugiPreferences

Tsumugi_FILES = Sources/Switch/Tsumugi.x Sources/Switch/TsumugiBlocks.x Sources/Switch/TsumugiClasses.m Sources/Switch/TsumugiFirstUse.m Sources/Switch/TsumugiFullScreen.x Sources/Switch/TsumugiImages.m Sources/Switch/TsumugiReport.m Sources/Switch/TsumugiSwitch.x $(wildcard Sources/Settings/*.m)
Tsumugi_CFLAGS = -fobjc-arc

TsumugiHelper_FILES = Sources/Helper/TsumugiHelper.x Sources/Helper/TsumugiFunctions.x Sources/Helper/TsumugiServices.x Sources/Switch/TsumugiBlocks.x Sources/Switch/TsumugiClasses.m Sources/Switch/TsumugiFirstUse.m Sources/Switch/TsumugiImages.m Sources/Switch/TsumugiReport.m Sources/Switch/TsumugiSwitch.x $(wildcard Sources/Settings/*.m)
TsumugiHelper_CFLAGS = -fobjc-arc

# Some of iOS's classes can't be sent any message, not even retain, so ARC must stay out of the files that handle every class.
Sources/Switch/TsumugiBlocks.x_CFLAGS = -fno-objc-arc
Sources/Switch/TsumugiClasses.m_CFLAGS = -fno-objc-arc
Sources/Switch/TsumugiFirstUse.m_CFLAGS = -fno-objc-arc
Sources/Switch/TsumugiSwitch.x_CFLAGS = -fno-objc-arc

# Its replacements return objects the caller owns, which ARC would release.
Sources/Helper/TsumugiServices.x_CFLAGS = -fno-objc-arc

# The only part an app can start as root. It saves the settings and nothing else.
tsumugi-settings_FILES = Sources/SettingsTool/main.m $(wildcard Sources/Settings/*.m)
tsumugi-settings_CFLAGS = -fobjc-arc
tsumugi-settings_CODESIGN_FLAGS = -SSources/SettingsTool/entitlements.plist
tsumugi-settings_INSTALL_PATH = /usr/libexec

# Runs once, when the package is installed.
tsumugi-check_FILES = Sources/CheckTool/main.m $(wildcard Sources/Settings/*.m)
tsumugi-check_CFLAGS = -fobjc-arc
tsumugi-check_CODESIGN_FLAGS = -SSources/CheckTool/entitlements.plist
tsumugi-check_INSTALL_PATH = /usr/libexec

TsumugiPreferences_FILES = $(wildcard Preferences/Controllers/*.m) $(wildcard Preferences/Helpers/*.m) $(wildcard Sources/Settings/*.m)
TsumugiPreferences_CFLAGS = -fobjc-arc
TsumugiPreferences_FRAMEWORKS = UIKit
TsumugiPreferences_PRIVATE_FRAMEWORKS = Preferences
TsumugiPreferences_RESOURCE_DIRS = Preferences/Resources
TsumugiPreferences_INSTALL_PATH = /Library/PreferenceBundles

# iOS 14's Settings app was built before classes were signed this way.
ifeq ($(THEOS_PACKAGE_SCHEME),)
TsumugiPreferences_CFLAGS += -fno-ptrauth-objc-class-ro
endif

include $(THEOS_MAKE_PATH)/tweak.mk
include $(THEOS_MAKE_PATH)/tool.mk
include $(THEOS_MAKE_PATH)/bundle.mk

TSUMUGI_LIBRARIES = $(THEOS_STAGING_DIR)/usr/lib/tsumugi
TSUMUGI_VARIANT = $(if $(FINALPACKAGE),release,debug)

# The converted libraries come from scripts/libraries.sh. WebKit looks for its resources next to them.
after-stage::
	$(ECHO_NOTHING)for set in 14 16; do \
		test -f build/universal/$$set/TsumugiWebKit.dylib && test -f build/support/$$set/$(TSUMUGI_VARIANT)/TsumugiSupport.dylib || { echo "Run scripts/libraries.sh first."; exit 1; }; \
		mkdir -p $(TSUMUGI_LIBRARIES)/$$set || exit 1; \
		cp -c build/universal/$$set/*.dylib $(TSUMUGI_LIBRARIES)/$$set/ || exit 1; \
		cp build/support/$$set/$(TSUMUGI_VARIANT)/TsumugiSupport.dylib $(TSUMUGI_LIBRARIES)/$$set/ || exit 1; \
		cp -R Inputs/resources/WebCore/ Inputs/resources/WebKit/ $(TSUMUGI_LIBRARIES)/$$set/ || exit 1; \
	done$(ECHO_END)
	$(ECHO_NOTHING)chmod 755 $(TSUMUGI_LIBRARIES)/*/*.dylib$(ECHO_END)
	$(ECHO_NOTHING)chmod 4755 $(THEOS_STAGING_DIR)/usr/libexec/tsumugi-settings$(ECHO_END)
