export ARCHS = arm64 arm64e
export TARGET = iphone:clang:16.5:14.0

INSTALL_TARGET_PROCESSES = MobileSafari SafariViewService Preferences

SUBPROJECTS += Tweak Helper Support Preferences SettingsTool CheckTool

include $(THEOS)/makefiles/common.mk
include $(THEOS_MAKE_PATH)/aggregate.mk

# Crowdin exports a language with nothing translated yet as an empty file,
# which plutil can't convert. Leave it out until it has strings.
before-package::
	$(ECHO_NOTHING)find "$(THEOS_STAGING_DIR)" -name '*.strings' -size 0 -delete$(ECHO_END)
	$(ECHO_NOTHING)find "$(THEOS_STAGING_DIR)" -name '*.lproj' -type d -empty -delete$(ECHO_END)
