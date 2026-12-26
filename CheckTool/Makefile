# Runs once, when the package is installed.
TOOL_NAME = tsumugi-check

$(TOOL_NAME)_FILES = main.m $(wildcard $(abspath ../Shared/TsumugiSettings)/*.m)
$(TOOL_NAME)_CFLAGS = -fobjc-arc
$(TOOL_NAME)_INSTALL_PATH = /usr/libexec
$(TOOL_NAME)_CODESIGN_FLAGS = -Sentitlements.plist

include $(THEOS)/makefiles/common.mk
include $(THEOS_MAKE_PATH)/tool.mk
