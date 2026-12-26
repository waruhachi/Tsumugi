# scripts/libraries.sh builds what's here and converts WebKit. This only puts the results in the package.
TSUMUGI_LIBRARIES = $(THEOS_STAGING_DIR)/usr/lib/tsumugi
TSUMUGI_VARIANT = $(if $(FINALPACKAGE),release,debug)

include $(THEOS)/makefiles/common.mk
include $(THEOS_MAKE_PATH)/null.mk

# WebKit looks for its resources next to the libraries.
internal-stage::
	$(ECHO_NOTHING)for set in 14 16; do \
		test -f ../build/universal/$$set/TsumugiWebKit.dylib && test -f ../build/support/$$set/$(TSUMUGI_VARIANT)/TsumugiSupport.dylib || { echo "Run scripts/libraries.sh first."; exit 1; }; \
		mkdir -p $(TSUMUGI_LIBRARIES)/$$set || exit 1; \
		cp -c ../build/universal/$$set/*.dylib $(TSUMUGI_LIBRARIES)/$$set/ || exit 1; \
		cp ../build/support/$$set/$(TSUMUGI_VARIANT)/TsumugiSupport.dylib $(TSUMUGI_LIBRARIES)/$$set/ || exit 1; \
		cp -R ../Inputs/resources/WebCore/ ../Inputs/resources/WebKit/ $(TSUMUGI_LIBRARIES)/$$set/ || exit 1; \
	done$(ECHO_END)
	$(ECHO_NOTHING)chmod 755 $(TSUMUGI_LIBRARIES)/*/*.dylib$(ECHO_END)
