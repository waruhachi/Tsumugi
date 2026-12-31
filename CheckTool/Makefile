# Both run once, when the package is installed. The second one starts the first.
TOOL_NAME = tsumugi-check tsumugi-check-start

tsumugi-check_FILES = main.m
tsumugi-check_CFLAGS = -fobjc-arc
tsumugi-check_INSTALL_PATH = /usr/libexec
tsumugi-check_CODESIGN_FLAGS = -Sentitlements.plist

tsumugi-check-start_FILES = Start/main.m
tsumugi-check-start_CFLAGS = -fobjc-arc
tsumugi-check-start_INSTALL_PATH = /usr/libexec
tsumugi-check-start_CODESIGN_FLAGS = -SStart/entitlements.plist

include $(THEOS)/makefiles/common.mk
include $(THEOS_MAKE_PATH)/tool.mk
