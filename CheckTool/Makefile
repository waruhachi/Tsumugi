# Both run once, when the package is installed. The second one starts the first.
# The first has the name of WebKit's own process, because a jailbreak can allow tweaks there by name.
TOOL_NAME = com.apple.WebKit.GPU tsumugi-check-start

com.apple.WebKit.GPU_FILES = main.m
com.apple.WebKit.GPU_CFLAGS = -fobjc-arc
com.apple.WebKit.GPU_INSTALL_PATH = /usr/libexec/tsumugi
com.apple.WebKit.GPU_CODESIGN_FLAGS = -Sentitlements.plist -Itsumugi-check

tsumugi-check-start_FILES = Start/main.m
tsumugi-check-start_CFLAGS = -fobjc-arc
tsumugi-check-start_INSTALL_PATH = /usr/libexec
tsumugi-check-start_CODESIGN_FLAGS = -SStart/entitlements.plist

include $(THEOS)/makefiles/common.mk
include $(THEOS_MAKE_PATH)/tool.mk
