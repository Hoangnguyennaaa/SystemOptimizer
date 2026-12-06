ARCHS = arm64 arm64e
TARGET := iphone:clang:latest:16.0
THEOS_PACKAGE_SCHEME = rootless

include $(THEOS)/makefiles/common.mk

BUNDLE_NAME = DuoPadPrefs

DuoPadPrefs_FILES = DuoPadRootListController.m
DuoPadPrefs_FRAMEWORKS = UIKit CoreGraphics
DuoPadPrefs_LDFLAGS = -Wl,-undefined,dynamic_lookup
DuoPadPrefs_INSTALL_PATH = /Library/PreferenceBundles
DuoPadPrefs_CFLAGS = -fobjc-arc -Wno-deprecated-declarations

include $(THEOS_MAKE_PATH)/bundle.mk
