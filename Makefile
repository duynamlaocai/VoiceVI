THEOS_PACKAGE_SCHEME = roothide
TARGET := iphone:clang:latest:15.0
ARCHS := arm64 arm64e

include $(THEOS)/makefiles/common.mk

TWEAK_NAME = VoiceVI

VoiceVI_FILES = $(wildcard src/*.m)
VoiceVI_FRAMEWORKS = UIKit Foundation AVFoundation Speech AudioToolbox QuartzCore Security
VoiceVI_LIBRARIES = sqlite3 z
VoiceVI_CFLAGS = -fobjc-arc -Wall -Wno-deprecated-declarations -Ivendor
VoiceVI_LDFLAGS = vendor/libtinyasr.a -Wl,-dead_strip

include $(THEOS_MAKE_PATH)/tweak.mk
