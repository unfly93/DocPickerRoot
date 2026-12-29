THEOS_PACKAGE_SCHEME = roothide
TARGET := iphone:clang:latest:15.0
ARCHS = arm64 arm64e
INSTALL_TARGET_PROCESSES = Files

include $(THEOS)/makefiles/common.mk

TWEAK_NAME = DocPickerRoot

DocPickerRoot_FILES = Tweak.x
DocPickerRoot_CFLAGS = -fobjc-arc -Wno-deprecated-declarations
DocPickerRoot_FRAMEWORKS = UIKit Foundation

include $(THEOS_MAKE_PATH)/tweak.mk
