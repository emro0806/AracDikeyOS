TARGET := iphone:clang:9.3:9.0
ARCHS := armv7
INSTALL_TARGET_PROCESSES := AracDikeyOS

include $(THEOS)/makefiles/common.mk

APPLICATION_NAME := AracDikeyOS
AracDikeyOS_FILES := main.m AppDelegate.m DashboardViewController.m
AracDikeyOS_FRAMEWORKS := UIKit Foundation CoreGraphics CoreLocation MediaPlayer QuartzCore
AracDikeyOS_CFLAGS := -fobjc-arc

include $(THEOS_MAKE_PATH)/application.mk
