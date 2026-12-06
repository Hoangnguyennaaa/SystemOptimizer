ARCHS = arm64 arm64e
TARGET := iphone:clang:latest:16.0
INSTALL_TARGET_PROCESSES = SpringBoard
THEOS_PACKAGE_SCHEME = rootless

include $(THEOS)/makefiles/common.mk

TWEAK_NAME = DuoPad

DuoPad_FILES = Tweak.xm \
	Sources/DuoPadPrefsManager.m \
	Sources/DuoGlassView.m \
	Sources/DuoBatteryNetworkRing.m \
	Sources/DuoCornerStatusView.m \
	Sources/DuoVerticalDock.m \
	Sources/DuoLayoutManager.m

DuoPad_CFLAGS = -fobjc-arc -ISources -Wno-deprecated-declarations
DuoPad_OBJCCFLAGS = -fobjc-arc -ISources -Wno-deprecated-declarations
DuoPad_FRAMEWORKS = UIKit Foundation CoreGraphics QuartzCore Network SystemConfiguration
DuoPad_LDFLAGS = -Wl,-undefined,dynamic_lookup

include $(THEOS_MAKE_PATH)/tweak.mk

SUBPROJECTS += DuoPadPrefs
include $(THEOS_MAKE_PATH)/aggregate.mk
