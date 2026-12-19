THEOS_PACKAGE_SCHEME = rootless
TARGET := iphone:clang:latest:15.0
ARCHS := arm64 arm64e

include $(THEOS)/makefiles/common.mk

TWEAK_NAME = MessengerVoiceVI

MessengerVoiceVI_FILES = $(wildcard src/*.m)
MessengerVoiceVI_FRAMEWORKS = UIKit Foundation AVFoundation Speech AudioToolbox QuartzCore
MessengerVoiceVI_CFLAGS = -fobjc-arc -Wall -Wno-deprecated-declarations
MessengerVoiceVI_LDFLAGS = -Wl,-dead_strip

include $(THEOS_MAKE_PATH)/tweak.mk

.PHONY: trollfools
trollfools: stage
	@mkdir -p packages
	@DYLIB_SRC="$(THEOS_STAGING_DIR)/var/jb/Library/MobileSubstrate/DynamicLibraries/$(TWEAK_NAME).dylib"; \
	if [ ! -f "$$DYLIB_SRC" ]; then DYLIB_SRC="$(THEOS_OBJ_DIR)/$(TWEAK_NAME).dylib"; fi; \
	cp "$$DYLIB_SRC" "packages/$(TWEAK_NAME)_TrollFools.dylib"
	@if command -v ldid >/dev/null 2>&1; then ldid -S "packages/$(TWEAK_NAME)_TrollFools.dylib"; fi
	@echo "[+] TrollFools dylib ready: packages/$(TWEAK_NAME)_TrollFools.dylib"
