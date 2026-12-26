# The only part an app can start as root. It saves the settings and nothing else.
TOOL_NAME = tsumugi-settings

$(TOOL_NAME)_FILES = main.m $(wildcard $(abspath ../Shared/TsumugiSettings)/*.m)
$(TOOL_NAME)_CFLAGS = -fobjc-arc
$(TOOL_NAME)_INSTALL_PATH = /usr/libexec
$(TOOL_NAME)_CODESIGN_FLAGS = -Sentitlements.plist

include $(THEOS)/makefiles/common.mk
include $(THEOS_MAKE_PATH)/tool.mk

internal-stage::
	$(ECHO_NOTHING)chmod 4755 "$(THEOS_STAGING_DIR)/usr/libexec/$(TOOL_NAME)"$(ECHO_END)
