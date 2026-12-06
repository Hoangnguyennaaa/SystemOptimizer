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
            [[DuoCornerStatusManager shared].cornerStatusView updateClockTint:color];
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
        [[DuoCornerStatusManager shared].cornerStatusView.batteryRing setAirplaneModeOverride:YES];
        return nil;
    }
    return %orig;
}

- (NSString *)systemImageNameForUpdate:(id)update {
    DuoPadPrefsManager *prefs = [DuoPadPrefsManager shared];
    if (prefs.enabled && prefs.statusBarEnabled) {
        [[DuoCornerStatusManager shared].cornerStatusView.batteryRing setAirplaneModeOverride:YES];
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

%group ModernWrapperStatusBar
%hook UIStatusBar_Modern

- (void)layoutSubviews {
    %orig;
    @try {
        UIView *inner = [self respondsToSelector:@selector(statusBar)] ? self.statusBar : nil;
        [[DuoCornerStatusManager shared] processSystemStatusBar:self foregroundView:inner data:nil];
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
    if ([DuoPadPrefsManager shared].enabled && self.superview) {
        frame = [[DuoVerticalDockManager shared] verticalDockFrameForContainerBounds:self.superview.bounds];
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
    if ([DuoPadPrefsManager shared].enabled && self.superview) {
        frame = [[DuoVerticalDockManager shared] verticalDockFrameForContainerBounds:self.superview.bounds];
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
    if ([DuoPadPrefsManager shared].enabled) {
        return [[DuoVerticalDockManager shared] verticalDockFrameForContainerBounds:self.bounds];
    }
    return %orig;
}

- (void)layoutSubviews {
    %orig;
    @try {
        [[DuoCornerStatusManager shared] ensureInstalled];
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
                    pc.center = CGPointMake(round(CGRectGetWidth(self.bounds) * 0.5),
                                            round(CGRectGetHeight(self.bounds) - 22.0));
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
    [[DuoCornerStatusManager shared] ensureInstalled];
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

- (NSUInteger)iconColumnsForCurrentOrientation {
    if ([DuoPadPrefsManager shared].enabled &&
        (!([self respondsToSelector:@selector(isDock)] && self.isDock))) {
        NSString *loc = [self respondsToSelector:@selector(iconLocation)] ? self.iconLocation : nil;
        if (!loc || [loc containsString:@"Root"]) {
            CGSize s = self.bounds.size;
            NSInteger orientation = (s.width > s.height) ? 3 : 1;
            return [[DuoLayoutManager shared] columnsForOrientation:orientation];
        }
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
            UIView *superDock = self.superview;
            if (superDock) {
                NSString *cn = NSStringFromClass([superDock class]);
                if ([cn containsString:@"FloatingDock"]) {
                    [[DuoVerticalDockManager shared] applyVerticalDockToFloatingDockView:superDock];
                } else if ([cn containsString:@"Dock"]) {
                    [[DuoVerticalDockManager shared] applyVerticalDockToClassicDockView:superDock];
                }
            }
            return;
        }

        [[DuoLayoutManager shared] enforceColumnAlignedLayoutOnListView:self];
    } @catch (__unused NSException *e) {}
}

%end
%end

%group GridConfigGroup
%hook SBIconListGridLayoutConfiguration

- (NSUInteger)numberOfPortraitColumns {
    if ([DuoPadPrefsManager shared].enabled) {
        return 6;
    }
    return %orig;
}

- (NSUInteger)numberOfPortraitRows {
    if ([DuoPadPrefsManager shared].enabled) {
        return 7;
    }
    return %orig;
}

- (NSUInteger)numberOfLandscapeColumns {
    if ([DuoPadPrefsManager shared].enabled) {
        return [DuoPadPrefsManager shared].landscapeSplitEnabled ? 8 : 6;
    }
    return %orig;
}

- (NSUInteger)numberOfLandscapeRows {
    if ([DuoPadPrefsManager shared].enabled) {
        return [DuoPadPrefsManager shared].landscapeSplitEnabled ? 6 : 6;
    }
    return %orig;
}

- (UIEdgeInsets)portraitLayoutInsets {
    UIEdgeInsets orig = %orig;
    if (![DuoPadPrefsManager shared].enabled) return orig;
    return [[DuoLayoutManager shared] metricsForBounds:CGRectMake(0, 0, 810, 1080) orientation:1].insets;
}

- (UIEdgeInsets)landscapeLayoutInsets {
    UIEdgeInsets orig = %orig;
    if (![DuoPadPrefsManager shared].enabled) return orig;
    return [[DuoLayoutManager shared] metricsForBounds:CGRectMake(0, 0, 1080, 810) orientation:3].insets;
}

%end
%end

%group IconModelGroup
%hook SBHIconModel

- (NSUInteger)maxColumnCountForListInRootFolderWithInterfaceOrientation:(NSInteger)orientation {
    if ([DuoPadPrefsManager shared].enabled) {
        return [[DuoLayoutManager shared] columnsForOrientation:orientation];
    }
    return %orig;
}

- (NSUInteger)maxRowCountForListInRootFolderWithInterfaceOrientation:(NSInteger)orientation {
    if ([DuoPadPrefsManager shared].enabled) {
        return [[DuoLayoutManager shared] rowsForOrientation:orientation];
    }
    return %orig;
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

        if (objc_getClass("STUIStatusBar")) {
            %init(ModernStatusBar);
        }
        if (objc_getClass("STUIStatusBarIndicatorAirplaneModeItem")) {
            %init(AirplaneStatusBar);
        }
        if (objc_getClass("_UIStatusBar")) {
            %init(LegacyUIStatusBar);
        }
        if (objc_getClass("UIStatusBar_Modern")) {
            %init(ModernWrapperStatusBar);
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
        if (objc_getClass("SBIconListGridLayoutConfiguration")) {
            %init(GridConfigGroup);
        }
        if (objc_getClass("SBHIconModel")) {
            %init(IconModelGroup);
        }
    }
}
