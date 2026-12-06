#import "Sources/DuoPadHeaders.h"
#import "Sources/DuoPadPrefsManager.h"
#import "Sources/DuoBatteryNetworkRing.h"
#import "Sources/DuoCornerStatusView.h"
#import "Sources/DuoVerticalDock.h"
#import "Sources/DuoLayoutManager.h"
#import <objc/runtime.h>

#pragma mark - Status Bar Groups (iPadOS 16 - 18.6.2, inspired by 34306/DuoBar)

%group ModernStatusBar
%hook STUIStatusBar

- (void)layoutSubviews {
    %orig;
    @try {
        UIView *fg = [self respondsToSelector:@selector(foregroundView)] ? self.foregroundView : nil;
        id data = nil;
        if ([self respondsToSelector:@selector(currentData)]) {
            data = self.currentData;
        }
        if (!data && [self respondsToSelector:@selector(currentAggregatedData)]) {
            data = self.currentAggregatedData;
        }
        [[DuoCornerStatusManager shared] processSystemStatusBar:self foregroundView:fg data:data];
    } @catch (__unused NSException *e) {}
}

- (void)setForegroundColor:(UIColor *)color {
    %orig;
    @try {
        if (color && [DuoPadPrefsManager shared].enabled && [DuoPadPrefsManager shared].statusBarEnabled) {
            DuoCornerStatusView *statusView = [DuoCornerStatusManager shared].cornerStatusView;
            if (statusView) {
                [statusView updateClockTint:color];
            }
        }
    } @catch (__unused NSException *e) {}
}

%end
%end

%group AirplaneStatusBar
%hook STUIStatusBarIndicatorAirplaneModeItem

- (id)imageForUpdate:(id)update {
    DuoPadPrefsManager *prefs = [DuoPadPrefsManager shared];
    if (prefs.enabled && prefs.statusBarEnabled) {
        DuoCornerStatusView *statusView = [DuoCornerStatusManager shared].cornerStatusView;
        if (statusView) {
            [statusView.batteryRing setAirplaneModeOverride:YES];
        }
        return nil;
    }
    return %orig;
}

- (NSString *)systemImageNameForUpdate:(id)update {
    DuoPadPrefsManager *prefs = [DuoPadPrefsManager shared];
    if (prefs.enabled && prefs.statusBarEnabled) {
        DuoCornerStatusView *statusView = [DuoCornerStatusManager shared].cornerStatusView;
        if (statusView) {
            [statusView.batteryRing setAirplaneModeOverride:YES];
        }
        return nil;
    }
    return %orig;
}

%end
%end

%group LegacyUIStatusBar
%hook _UIStatusBar

- (void)layoutSubviews {
    %orig;
    @try {
        UIView *fg = [self respondsToSelector:@selector(foregroundView)] ? self.foregroundView : nil;
        id data = nil;
        if ([self respondsToSelector:@selector(currentData)]) {
            data = self.currentData;
        }
        if (!data && [self respondsToSelector:@selector(currentAggregatedData)]) {
            data = self.currentAggregatedData;
        }
        [[DuoCornerStatusManager shared] processSystemStatusBar:self foregroundView:fg data:data];
    } @catch (__unused NSException *e) {}
}

%end
%end

#pragma mark - Dock Groups (Classic SBDockView & iPadOS SBFloatingDockView)

%group ClassicDockGroup
%hook SBDockView

- (void)layoutSubviews {
    %orig;
    @try {
        [[DuoVerticalDockManager shared] applyVerticalDockToClassicDockView:self];
    } @catch (__unused NSException *e) {}
}

- (void)setFrame:(CGRect)frame {
    DuoVerticalDockManager *dockMgr = [DuoVerticalDockManager shared];
    if ([DuoPadPrefsManager shared].enabled &&
        !dockMgr.isApplyingDock &&
        self.window != nil &&
        self.superview != nil &&
        CGRectGetWidth(self.superview.bounds) >= 300.0 &&
        CGRectGetHeight(self.superview.bounds) >= 300.0) {
        frame = [dockMgr verticalDockFrameForContainerBounds:self.superview.bounds];
    }
    %orig(frame);
}

%end
%end

%group FloatingDockGroup
%hook SBFloatingDockView

- (void)layoutSubviews {
    %orig;
    @try {
        [[DuoVerticalDockManager shared] applyVerticalDockToFloatingDockView:self];
    } @catch (__unused NSException *e) {}
}

- (void)setFrame:(CGRect)frame {
    DuoVerticalDockManager *dockMgr = [DuoVerticalDockManager shared];
    if ([DuoPadPrefsManager shared].enabled &&
        !dockMgr.isApplyingDock &&
        self.window != nil &&
        self.superview != nil &&
        CGRectGetWidth(self.superview.bounds) >= 300.0 &&
        CGRectGetHeight(self.superview.bounds) >= 300.0) {
        frame = [dockMgr verticalDockFrameForContainerBounds:self.superview.bounds];
    }
    %orig(frame);
}

%end

%hook SBFloatingDockViewController

- (void)viewDidLayoutSubviews {
    %orig;
    @try {
        if ([self respondsToSelector:@selector(dockView)] && self.dockView) {
            [[DuoVerticalDockManager shared] applyVerticalDockToFloatingDockView:self.dockView];
        }
    } @catch (__unused NSException *e) {}
}

%end
%end

#pragma mark - Home Screen Layout & Rotation Hooks

%group RootFolderGroup
%hook SBRootFolderView

- (CGRect)_frameForDockView {
    if ([DuoPadPrefsManager shared].enabled &&
        CGRectGetWidth(self.bounds) >= 300.0 &&
        CGRectGetHeight(self.bounds) >= 300.0) {
        return [[DuoVerticalDockManager shared] verticalDockFrameForContainerBounds:self.bounds];
    }
    return %orig;
}

- (void)layoutSubviews {
    %orig;
    @try {
        [[DuoCornerStatusManager shared] scheduleDeferredInstall];
        [[DuoVerticalDockManager shared] updateSearchButtonInRootFolderView:self];

        if ([DuoPadPrefsManager shared].enabled) {
            if ([self respondsToSelector:@selector(dockView)] && self.dockView) {
                [[DuoVerticalDockManager shared] applyVerticalDockToClassicDockView:self.dockView];
            }
            if ([self respondsToSelector:@selector(pageControl)] && self.pageControl) {
                UIView *pc = self.pageControl;
                CGFloat pcW = CGRectGetWidth(pc.bounds);
                CGFloat pcH = CGRectGetHeight(pc.bounds);
                if (pcW > 0.0 && pcH > 0.0) {
                    CGPoint targetCenter = CGPointMake(round(CGRectGetWidth(self.bounds) * 0.5),
                                                       round(CGRectGetHeight(self.bounds) - 22.0));
                    if (fabs(pc.center.x - targetCenter.x) > 0.5 || fabs(pc.center.y - targetCenter.y) > 0.5) {
                        pc.center = targetCenter;
                    }
                }
            }
        }
    } @catch (__unused NSException *e) {}
}

%end
%end

%group RootFolderControllerGroup
%hook SBRootFolderController

- (void)viewWillTransitionToSize:(CGSize)size
       withTransitionCoordinator:(id<UIViewControllerTransitionCoordinator>)coordinator {
    %orig;
    @try {
        if ([DuoPadPrefsManager shared].enabled) {
            UIView *rfv = [self respondsToSelector:@selector(rootFolderView)] ? self.rootFolderView : self.view;
            [[DuoLayoutManager shared] animateRotationForRootFolderView:rfv toSize:size coordinator:coordinator];
        }
    } @catch (__unused NSException *e) {}
}

%end
%end

%group IconControllerGroup
%hook SBIconController

- (void)viewDidAppear:(BOOL)animated {
    %orig;
    [[DuoCornerStatusManager shared] scheduleDeferredInstall];
}

- (void)viewWillTransitionToSize:(CGSize)size
       withTransitionCoordinator:(id<UIViewControllerTransitionCoordinator>)coordinator {
    %orig;
    @try {
        if ([DuoPadPrefsManager shared].enabled) {
            UIView *rfv = [self respondsToSelector:@selector(_rootFolderView)] ? self._rootFolderView : nil;
            [[DuoLayoutManager shared] animateRotationForRootFolderView:rfv toSize:size coordinator:coordinator];
        }
    } @catch (__unused NSException *e) {}
}

%end
%end

%group IconListGroup
%hook SBIconListView

- (NSUInteger)maximumIconCount {
    if ([DuoPadPrefsManager shared].enabled &&
        [self respondsToSelector:@selector(isDock)] && self.isDock) {
        return (NSUInteger)[DuoPadPrefsManager shared].dockIconCount;
    }
    return %orig;
}

- (UIEdgeInsets)layoutInsetsForOrientation:(NSInteger)orientation {
    UIEdgeInsets orig = %orig;
    return [[DuoLayoutManager shared] layoutInsetsForIconListView:self
                                                      orientation:orientation
                                                   originalInsets:orig];
}

- (void)layoutSubviews {
    %orig;
    @try {
        if (![DuoPadPrefsManager shared].enabled) return;

        if ([self respondsToSelector:@selector(isDock)] && self.isDock) {
            [[DuoVerticalDockManager shared] layoutIconsVerticallyInDockListView:self];
            return;
        }

        [[DuoLayoutManager shared] enforceColumnAlignedLayoutOnListView:self];
    } @catch (__unused NSException *e) {}
}

%end
%end

#pragma mark - Live Preference Relayout Observer

static void DuoPadSetupLiveRelayoutObserver(void) {
    [[NSNotificationCenter defaultCenter] addObserverForName:DuoPadPreferencesChangedNotification
                                                      object:nil
                                                       queue:[NSOperationQueue mainQueue]
                                                  usingBlock:^(__unused NSNotification *note) {
        @try {
            Class iconCtrlClass = objc_getClass("SBIconController");
            if (iconCtrlClass && [iconCtrlClass respondsToSelector:@selector(sharedInstance)]) {
                id iconCtrl = [iconCtrlClass sharedInstance];
                if (iconCtrl && [iconCtrl respondsToSelector:@selector(relayout)]) {
                    [UIView animateWithDuration:0.32 animations:^{
                        [iconCtrl relayout];
                    }];
                }
            }
        } @catch (__unused NSException *e) {}
    }];
}

#pragma mark - Constructor (Safe Runtime Class Checks for iPadOS 18.6.2)

%ctor {
    @autoreleasepool {
        [DuoPadPrefsManager shared];
        DuoPadSetupLiveRelayoutObserver();
        [[DuoCornerStatusManager shared] scheduleDeferredInstall];

        // Hook only ONE status bar class (STUIStatusBar on iOS 16-18, fallback _UIStatusBar)
        if (objc_getClass("STUIStatusBar")) {
            %init(ModernStatusBar);
        } else if (objc_getClass("_UIStatusBar")) {
            %init(LegacyUIStatusBar);
        }

        if (objc_getClass("STUIStatusBarIndicatorAirplaneModeItem")) {
            %init(AirplaneStatusBar);
        }
        if (objc_getClass("SBDockView")) {
            %init(ClassicDockGroup);
        }
        if (objc_getClass("SBFloatingDockView")) {
            %init(FloatingDockGroup);
        }
        if (objc_getClass("SBRootFolderView")) {
            %init(RootFolderGroup);
        }
        if (objc_getClass("SBRootFolderController")) {
            %init(RootFolderControllerGroup);
        }
        if (objc_getClass("SBIconController")) {
            %init(IconControllerGroup);
        }
        if (objc_getClass("SBIconListView")) {
            %init(IconListGroup);
        }
    }
}
