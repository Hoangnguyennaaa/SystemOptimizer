#import "DuoCornerStatusView.h"
#import "DuoBatteryNetworkRing.h"
#import "DuoGlassView.h"
#import "DuoPadHeaders.h"
#import "DuoPadPrefsManager.h"
#import <QuartzCore/QuartzCore.h>
#import <objc/runtime.h>
#import <dlfcn.h>

static const void *kDuoPadHiddenStatusGlyphKey = &kDuoPadHiddenStatusGlyphKey;

#pragma mark - Helper: Safe Status Bar Walk (Inspired by 34306/DuoBar)

static BOOL DuoPadIsHideableStatusClass(NSString *className) {
    if (!className) return NO;
    if ([className hasPrefix:@"STUIStatusBar"] || [className hasPrefix:@"_UIStatusBar"] || [className hasPrefix:@"UIStatusBar"]) {
        if ([className containsString:@"Battery"] ||
            [className containsString:@"Wifi"] ||
            [className containsString:@"WiFi"] ||
            [className containsString:@"Cellular"] ||
            [className containsString:@"Signal"] ||
            [className containsString:@"AirplaneMode"] ||
            [className containsString:@"Time"] ||
            [className containsString:@"Date"] ||
            [className containsString:@"String"] ||
            [className containsString:@"Pill"] ||
            [className containsString:@"ImageView"] ||
            [className containsString:@"Indicator"]) {
            return YES;
        }
    }
    return NO;
}

static void DuoPadWalkStatusBarView(UIView *view, UIView *rootStatusBar, BOOL shouldHide) {
    if (!view) return;
    for (UIView *sub in view.subviews) {
        NSString *cn = NSStringFromClass([sub class]);
        BOOL isLeaf = (sub.subviews.count == 0);
        BOOL known = DuoPadIsHideableStatusClass(cn);
        BOOL isPrefixMatch = ([cn hasPrefix:@"STUIStatusBar"] || [cn hasPrefix:@"_UIStatusBar"] || [cn hasPrefix:@"_STUIStatusBar"]);

        if (known || (isLeaf && isPrefixMatch && CGRectGetWidth(sub.bounds) > 1.0)) {
            BOOL hiddenByUs = (objc_getAssociatedObject(sub, kDuoPadHiddenStatusGlyphKey) != nil);
            if (shouldHide) {
                if (!sub.hidden) sub.hidden = YES;
                if (sub.alpha > 0.01) sub.alpha = 0.0;
                if (!hiddenByUs) {
                    objc_setAssociatedObject(sub, kDuoPadHiddenStatusGlyphKey, @YES, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
                }
            } else if (hiddenByUs) {
                if (sub.hidden) sub.hidden = NO;
                if (sub.alpha < 0.99) sub.alpha = 1.0;
                objc_setAssociatedObject(sub, kDuoPadHiddenStatusGlyphKey, nil, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
            }
        }
        DuoPadWalkStatusBarView(sub, rootStatusBar, shouldHide);
    }
}

#pragma mark - Passthrough Overlay Window

@interface DuoStatusPassthroughWindow : UIWindow
@property (nonatomic, weak) UIView *interactiveStatusView;
@property (nonatomic, weak) UIView *popoverDismissBackdrop;
@end

@implementation DuoStatusPassthroughWindow

- (UIView *)hitTest:(CGPoint)point withEvent:(UIEvent *)event {
    if (self.hidden || self.alpha < 0.01) {
        return nil;
    }

    if (self.popoverDismissBackdrop && !self.popoverDismissBackdrop.hidden && self.popoverDismissBackdrop.superview) {
        CGPoint backdropPoint = [self convertPoint:point toView:self.popoverDismissBackdrop];
        UIView *hit = [self.popoverDismissBackdrop hitTest:backdropPoint withEvent:event];
        if (hit) {
            return hit;
        }
    }

    if (self.interactiveStatusView && !self.interactiveStatusView.hidden && self.interactiveStatusView.alpha > 0.05) {
        CGPoint localPoint = [self convertPoint:point toView:self.interactiveStatusView];
        if (CGRectContainsPoint(CGRectInset(self.interactiveStatusView.bounds, -6.0, -6.0), localPoint)) {
            UIView *hit = [self.interactiveStatusView hitTest:localPoint withEvent:event];
            if (hit) {
                return hit;
            }
        }
    }

    return nil;
}

@end

#pragma mark - DuoCornerStatusView

@interface DuoCornerStatusView ()
@property (nonatomic, strong, readwrite) UILabel *clockLabel;
@property (nonatomic, strong, readwrite) DuoBatteryNetworkRing *batteryRing;
@property (nonatomic, strong) NSDateFormatter *timeFormatter;
@property (nonatomic, strong) NSTimer *clockTimer;
@end

@implementation DuoCornerStatusView

- (instancetype)initWithFrame:(CGRect)frame {
    self = [super initWithFrame:frame];
    if (self) {
        [self setupUI];
        [self startClockTimer];
    }
    return self;
}

- (void)dealloc {
    [_clockTimer invalidate];
    _clockTimer = nil;
    [[NSNotificationCenter defaultCenter] removeObserver:self];
}

- (void)setupUI {
    self.translatesAutoresizingMaskIntoConstraints = NO;
    self.backgroundColor = [UIColor clearColor];
    self.clipsToBounds = NO;

    _timeFormatter = [[NSDateFormatter alloc] init];
    _timeFormatter.locale = [NSLocale localeWithLocaleIdentifier:@"en_US_POSIX"];
    _timeFormatter.dateFormat = @"HH:mm";

    _clockLabel = [[UILabel alloc] init];
    _clockLabel.translatesAutoresizingMaskIntoConstraints = NO;
    _clockLabel.textAlignment = NSTextAlignmentCenter;
    _clockLabel.textColor = [UIColor whiteColor];
    _clockLabel.font = [self roundedSemiboldFontOfSize:15.0];
    _clockLabel.layer.shadowColor = [UIColor blackColor].CGColor;
    _clockLabel.layer.shadowOpacity = 0.55f;
    _clockLabel.layer.shadowRadius = 3.0f;
    _clockLabel.layer.shadowOffset = CGSizeMake(0.0, 1.0);
    [self addSubview:_clockLabel];

    _batteryRing = [[DuoBatteryNetworkRing alloc] initWithFrame:CGRectMake(0.0, 0.0, 44.0, 44.0)];
    _batteryRing.translatesAutoresizingMaskIntoConstraints = NO;
    [self addSubview:_batteryRing];

    [NSLayoutConstraint activateConstraints:@[
        [_clockLabel.topAnchor constraintEqualToAnchor:self.topAnchor],
        [_clockLabel.centerXAnchor constraintEqualToAnchor:self.centerXAnchor],
        [_clockLabel.leadingAnchor constraintGreaterThanOrEqualToAnchor:self.leadingAnchor],
        [_clockLabel.trailingAnchor constraintLessThanOrEqualToAnchor:self.trailingAnchor],

        [_batteryRing.topAnchor constraintEqualToAnchor:_clockLabel.bottomAnchor constant:4.0],
        [_batteryRing.centerXAnchor constraintEqualToAnchor:self.centerXAnchor],
        [_batteryRing.widthAnchor constraintEqualToConstant:44.0],
        [_batteryRing.heightAnchor constraintEqualToConstant:44.0],
        [_batteryRing.bottomAnchor constraintEqualToAnchor:self.bottomAnchor],

        [self.widthAnchor constraintGreaterThanOrEqualToConstant:48.0]
    ]];

    [self refreshTime];
    [self applyPreferences];
}

- (UIFont *)roundedSemiboldFontOfSize:(CGFloat)size {
    UIFont *base = [UIFont systemFontOfSize:size weight:UIFontWeightSemibold];
    UIFontDescriptor *desc = [base.fontDescriptor fontDescriptorWithDesign:UIFontDescriptorSystemDesignRounded];
    if (desc) {
        return [UIFont fontWithDescriptor:desc size:size];
    }
    return base;
}

- (void)startClockTimer {
    [[NSNotificationCenter defaultCenter] addObserver:self
                                             selector:@selector(refreshTime)
                                                 name:UIApplicationSignificantTimeChangeNotification
                                               object:nil];

    [self scheduleNextMinuteTick];
}

- (void)scheduleNextMinuteTick {
    [_clockTimer invalidate];
    NSTimeInterval now = [NSDate date].timeIntervalSince1970;
    NSTimeInterval delay = 60.0 - fmod(now, 60.0) + 0.05;
    __weak typeof(self) weakSelf = self;
    _clockTimer = [NSTimer scheduledTimerWithTimeInterval:delay repeats:NO block:^(__unused NSTimer *timer) {
        __strong typeof(weakSelf) strongSelf = weakSelf;
        if (!strongSelf) return;
        [strongSelf refreshTime];
        [strongSelf scheduleNextMinuteTick];
    }];
}

- (void)refreshTime {
    _clockLabel.text = [_timeFormatter stringFromDate:[NSDate date]];
}

- (void)applyPreferences {
    [_batteryRing setGlassOpacity:[DuoPadPrefsManager shared].glassOpacity];
    [_batteryRing refreshBatteryAndPowerStateAnimated:NO];
}

- (void)updateClockTint:(UIColor *)tintColor {
    if (!tintColor) return;
    _clockLabel.textColor = tintColor;
}

@end

#pragma mark - DuoCornerStatusManager (Overlay + Popover Card + Status Bar Sync)

@interface DuoCornerStatusManager ()
@property (nonatomic, strong) DuoStatusPassthroughWindow *overlayWindow;
@property (nonatomic, strong) UIViewController *overlayRootVC;
@property (nonatomic, strong, readwrite) DuoCornerStatusView *cornerStatusView;
@property (nonatomic, strong) NSLayoutConstraint *topConstraint;
@property (nonatomic, strong) NSLayoutConstraint *trailingConstraint;

@property (nonatomic, strong) UIView *popoverBackdrop;
@property (nonatomic, strong) DuoGlassView *popoverCard;
@property (nonatomic, strong) UILabel *popoverBatteryLabel;
@property (nonatomic, strong) UILabel *popoverWifiLabel;
@property (nonatomic, strong) UISwitch *lowPowerSwitch;
@property (nonatomic, strong) UIButton *respringButton;

@property (nonatomic, strong) NSHashTable<UIView *> *trackedStatusBars;
@property (nonatomic, strong) NSTimer *contextWatchTimer;
@property (nonatomic, assign) BOOL popoverVisible;
@property (nonatomic, assign) BOOL deferredScheduled;
@property (nonatomic, assign) BOOL isUpdatingVisibility;
@property (nonatomic, assign) BOOL lastShouldHideStock;
@end

@implementation DuoCornerStatusManager

+ (instancetype)shared {
    static DuoCornerStatusManager *instance = nil;
    static dispatch_once_t onceToken;
    dispatch_once(&onceToken, ^{
        instance = [[DuoCornerStatusManager alloc] init];
    });
    return instance;
}

- (instancetype)init {
    self = [super init];
    if (self) {
        _trackedStatusBars = [NSHashTable weakObjectsHashTable];
        [[NSNotificationCenter defaultCenter] addObserver:self
                                                 selector:@selector(handlePreferencesChanged)
                                                     name:DuoPadPreferencesChangedNotification
                                                   object:nil];
    }
    return self;
}

- (void)dealloc {
    [_contextWatchTimer invalidate];
    _contextWatchTimer = nil;
    [[NSNotificationCenter defaultCenter] removeObserver:self];
}

- (UIWindowScene *)activeWindowScene {
    for (UIScene *scene in [UIApplication sharedApplication].connectedScenes) {
        if ([scene isKindOfClass:[UIWindowScene class]] &&
            scene.activationState == UISceneActivationStateForegroundActive) {
            return (UIWindowScene *)scene;
        }
    }
    for (UIScene *scene in [UIApplication sharedApplication].connectedScenes) {
        if ([scene isKindOfClass:[UIWindowScene class]]) {
            return (UIWindowScene *)scene;
        }
    }
    return nil;
}

- (void)scheduleDeferredInstall {
    if (_overlayWindow || _deferredScheduled) return;
    _deferredScheduled = YES;

    __weak typeof(self) weakSelf = self;
    void (^installAfterDelay)(void) = ^{
        dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(1.5 * NSEC_PER_SEC)), dispatch_get_main_queue(), ^{
            [weakSelf ensureInstalled];
        });
    };

    if ([UIApplication sharedApplication].applicationState != UIApplicationStateInactive ||
        [UIApplication sharedApplication].connectedScenes.count > 0) {
        installAfterDelay();
    } else {
        __block id observer = nil;
        observer = [[NSNotificationCenter defaultCenter] addObserverForName:UIApplicationDidFinishLaunchingNotification
                                                                   object:nil
                                                                    queue:[NSOperationQueue mainQueue]
                                                               usingBlock:^(__unused NSNotification *note) {
            if (observer) {
                [[NSNotificationCenter defaultCenter] removeObserver:observer];
                observer = nil;
            }
            installAfterDelay();
        }];
    }
}

- (void)ensureInstalled {
    if (![NSThread isMainThread]) {
        dispatch_async(dispatch_get_main_queue(), ^{
            [self ensureInstalled];
        });
        return;
    }

    if (!_overlayWindow) {
        UIWindowScene *scene = [self activeWindowScene];
        if (!scene) {
            // Wait for active window scene rather than creating an early orphan UIWindow
            dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(0.8 * NSEC_PER_SEC)), dispatch_get_main_queue(), ^{
                [self ensureInstalled];
            });
            return;
        }

        _overlayWindow = [[DuoStatusPassthroughWindow alloc] initWithWindowScene:scene];
        _overlayWindow.windowLevel = UIWindowLevelStatusBar + 50.0;
        _overlayWindow.backgroundColor = [UIColor clearColor];
        _overlayWindow.opaque = NO;

        _overlayRootVC = [[UIViewController alloc] init];
        _overlayRootVC.view.backgroundColor = [UIColor clearColor];
        _overlayWindow.rootViewController = _overlayRootVC;

        _cornerStatusView = [[DuoCornerStatusView alloc] initWithFrame:CGRectZero];
        [_overlayRootVC.view addSubview:_cornerStatusView];

        UILayoutGuide *safe = _overlayRootVC.view.safeAreaLayoutGuide;
        _topConstraint = [_cornerStatusView.topAnchor constraintEqualToAnchor:safe.topAnchor constant:6.0];
        _trailingConstraint = [_cornerStatusView.trailingAnchor constraintEqualToAnchor:_overlayRootVC.view.trailingAnchor constant:-20.0];

        [NSLayoutConstraint activateConstraints:@[_topConstraint, _trailingConstraint]];

        __weak typeof(self) weakSelf = self;
        _cornerStatusView.batteryRing.onTapBlock = ^(__unused DuoBatteryNetworkRing *ring) {
            [weakSelf togglePopoverCard];
        };

        [self setupPopoverCard];

        _overlayWindow.interactiveStatusView = _cornerStatusView;
        _overlayWindow.popoverDismissBackdrop = _popoverBackdrop;
        _overlayWindow.hidden = NO;

        _contextWatchTimer = [NSTimer scheduledTimerWithTimeInterval:1.2 repeats:YES block:^(__unused NSTimer *timer) {
            [weakSelf updateVisibilityAndScaleForContext];
        }];
    } else {
        UIWindowScene *scene = [self activeWindowScene];
        if (scene && _overlayWindow.windowScene != scene) {
            _overlayWindow.windowScene = scene;
        }
        CGRect targetBounds = [UIScreen mainScreen].bounds;
        if (!CGRectEqualToRect(_overlayWindow.frame, targetBounds)) {
            _overlayWindow.frame = targetBounds;
        }
    }

    [self updateVisibilityAndScaleForContext];
}

- (void)setupPopoverCard {
    UIView *container = _overlayRootVC.view;

    _popoverBackdrop = [[UIView alloc] initWithFrame:container.bounds];
    _popoverBackdrop.autoresizingMask = UIViewAutoresizingFlexibleWidth | UIViewAutoresizingFlexibleHeight;
    _popoverBackdrop.backgroundColor = [UIColor clearColor];
    _popoverBackdrop.hidden = YES;

    UITapGestureRecognizer *dismissTap = [[UITapGestureRecognizer alloc] initWithTarget:self action:@selector(dismissPopoverCard)];
    [_popoverBackdrop addGestureRecognizer:dismissTap];
    [container addSubview:_popoverBackdrop];

    _popoverCard = [[DuoGlassView alloc] initWithCornerRadius:22.0];
    _popoverCard.translatesAutoresizingMaskIntoConstraints = NO;
    _popoverCard.glassOpacity = MAX(0.88, [DuoPadPrefsManager shared].glassOpacity);
    [_popoverBackdrop addSubview:_popoverCard];

    // Prevent tapping card from triggering backdrop dismiss
    UITapGestureRecognizer *cardTapBlocker = [[UITapGestureRecognizer alloc] initWithTarget:nil action:nil];
    [_popoverCard addGestureRecognizer:cardTapBlocker];

    UIView *content = _popoverCard.contentView;

    UIStackView *mainStack = [[UIStackView alloc] init];
    mainStack.translatesAutoresizingMaskIntoConstraints = NO;
    mainStack.axis = UILayoutConstraintAxisVertical;
    mainStack.spacing = 10.0;
    [content addSubview:mainStack];

    [NSLayoutConstraint activateConstraints:@[
        [mainStack.topAnchor constraintEqualToAnchor:content.topAnchor constant:14.0],
        [mainStack.leadingAnchor constraintEqualToAnchor:content.leadingAnchor constant:14.0],
        [mainStack.trailingAnchor constraintEqualToAnchor:content.trailingAnchor constant:-14.0],
        [mainStack.bottomAnchor constraintEqualToAnchor:content.bottomAnchor constant:-14.0]
    ]];

    // Battery row
    UIStackView *battRow = [[UIStackView alloc] init];
    battRow.axis = UILayoutConstraintAxisHorizontal;
    battRow.spacing = 8.0;
    battRow.alignment = UIStackViewAlignmentCenter;

    UIImageView *battIcon = [[UIImageView alloc] initWithImage:[UIImage systemImageNamed:@"battery.100.bolt"]];
    battIcon.tintColor = [UIColor colorWithRed:48.0/255.0 green:209.0/255.0 blue:88.0/255.0 alpha:1.0];
    battIcon.contentMode = UIViewContentModeScaleAspectFit;
    [battIcon.widthAnchor constraintEqualToConstant:20.0].active = YES;
    [battIcon.heightAnchor constraintEqualToConstant:20.0].active = YES;

    _popoverBatteryLabel = [[UILabel alloc] init];
    _popoverBatteryLabel.font = [UIFont systemFontOfSize:13.5 weight:UIFontWeightSemibold];
    _popoverBatteryLabel.textColor = [UIColor whiteColor];
    [battRow addArrangedSubview:battIcon];
    [battRow addArrangedSubview:_popoverBatteryLabel];
    [mainStack addArrangedSubview:battRow];

    // Wi-Fi row
    UIStackView *wifiRow = [[UIStackView alloc] init];
    wifiRow.axis = UILayoutConstraintAxisHorizontal;
    wifiRow.spacing = 8.0;
    wifiRow.alignment = UIStackViewAlignmentCenter;

    UIImageView *wifiIcon = [[UIImageView alloc] initWithImage:[UIImage systemImageNamed:@"wifi"]];
    wifiIcon.tintColor = [UIColor colorWithRed:10.0/255.0 green:132.0/255.0 blue:255.0/255.0 alpha:1.0];
    wifiIcon.contentMode = UIViewContentModeScaleAspectFit;
    [wifiIcon.widthAnchor constraintEqualToConstant:20.0].active = YES;
    [wifiIcon.heightAnchor constraintEqualToConstant:20.0].active = YES;

    _popoverWifiLabel = [[UILabel alloc] init];
    _popoverWifiLabel.font = [UIFont systemFontOfSize:13.0 weight:UIFontWeightMedium];
    _popoverWifiLabel.textColor = [UIColor colorWithWhite:1.0 alpha:0.90];
    _popoverWifiLabel.lineBreakMode = NSLineBreakByTruncatingTail;
    [wifiRow addArrangedSubview:wifiIcon];
    [wifiRow addArrangedSubview:_popoverWifiLabel];
    [mainStack addArrangedSubview:wifiRow];

    // Divider
    UIView *divider = [[UIView alloc] init];
    divider.backgroundColor = [UIColor colorWithWhite:1.0 alpha:0.15];
    [divider.heightAnchor constraintEqualToConstant:0.5].active = YES;
    [mainStack addArrangedSubview:divider];

    // Low Power Mode toggle row
    UIStackView *lpmRow = [[UIStackView alloc] init];
    lpmRow.axis = UILayoutConstraintAxisHorizontal;
    lpmRow.spacing = 8.0;
    lpmRow.alignment = UIStackViewAlignmentCenter;

    UILabel *lpmLabel = [[UILabel alloc] init];
    lpmLabel.text = @"Nguồn điện thấp";
    lpmLabel.font = [UIFont systemFontOfSize:13.0 weight:UIFontWeightMedium];
    lpmLabel.textColor = [UIColor whiteColor];

    _lowPowerSwitch = [[UISwitch alloc] init];
    _lowPowerSwitch.onTintColor = [UIColor colorWithRed:255.0/255.0 green:214.0/255.0 blue:10.0/255.0 alpha:1.0];
    _lowPowerSwitch.transform = CGAffineTransformMakeScale(0.82, 0.82);
    [_lowPowerSwitch addTarget:self action:@selector(handleLowPowerSwitchChanged:) forControlEvents:UIControlEventValueChanged];

    [lpmRow addArrangedSubview:lpmLabel];
    [lpmRow addArrangedSubview:_lowPowerSwitch];
    [mainStack addArrangedSubview:lpmRow];

    // Respring button
    _respringButton = [UIButton buttonWithType:UIButtonTypeSystem];
    [_respringButton setTitle:@"Respring SpringBoard" forState:UIControlStateNormal];
    [_respringButton setTitleColor:[UIColor colorWithRed:1.0 green:0.35 blue:0.32 alpha:1.0] forState:UIControlStateNormal];
    _respringButton.titleLabel.font = [UIFont systemFontOfSize:13.0 weight:UIFontWeightSemibold];
    _respringButton.backgroundColor = [UIColor colorWithWhite:1.0 alpha:0.10];
    _respringButton.layer.cornerRadius = 11.0;
    _respringButton.layer.cornerCurve = kCACornerCurveContinuous;
    [_respringButton.heightAnchor constraintEqualToConstant:34.0].active = YES;
    [_respringButton addTarget:self action:@selector(handleRespringTap) forControlEvents:UIControlEventTouchUpInside];
    [mainStack addArrangedSubview:_respringButton];

    [NSLayoutConstraint activateConstraints:@[
        [_popoverCard.topAnchor constraintEqualToAnchor:_cornerStatusView.bottomAnchor constant:10.0],
        [_popoverCard.trailingAnchor constraintEqualToAnchor:container.trailingAnchor constant:-18.0],
        [_popoverCard.widthAnchor constraintEqualToConstant:228.0]
    ]];

    _popoverCard.alpha = 0.0;
    _popoverCard.transform = CGAffineTransformMakeScale(0.88, 0.88);
}

- (void)refreshPopoverCardContents {
    DuoBatteryNetworkRing *ring = _cornerStatusView.batteryRing;
    NSInteger pct = (NSInteger)lround(ring.batteryLevel * 100.0);
    NSString *statusSuffix = ring.charging ? @" (Đang sạc)" : (ring.lowPowerMode ? @" (Tiết kiệm pin)" : @"");
    _popoverBatteryLabel.text = [NSString stringWithFormat:@"Pin: %ld%%%@", (long)pct, statusSuffix];
    _popoverWifiLabel.text = [ring currentNetworkDisplayName];
    _lowPowerSwitch.on = ring.lowPowerMode;
    _popoverCard.glassOpacity = MAX(0.88, [DuoPadPrefsManager shared].glassOpacity);
}

- (void)togglePopoverCard {
    if (_popoverVisible) {
        [self dismissPopoverCard];
    } else {
        [self showPopoverCard];
    }
}

- (void)showPopoverCard {
    [self refreshPopoverCardContents];
    _popoverVisible = YES;
    _popoverBackdrop.hidden = NO;
    _popoverCard.alpha = 0.0;
    _popoverCard.transform = CGAffineTransformTranslate(CGAffineTransformMakeScale(0.86, 0.86), 12.0, -14.0);

    UIViewPropertyAnimator *anim = [[UIViewPropertyAnimator alloc] initWithDuration:0.34 dampingRatio:0.80 animations:^{
        self->_popoverCard.alpha = 1.0;
        self->_popoverCard.transform = CGAffineTransformIdentity;
    }];
    [anim startAnimation];
}

- (void)dismissPopoverCard {
    if (!_popoverVisible) return;
    _popoverVisible = NO;

    UIViewPropertyAnimator *anim = [[UIViewPropertyAnimator alloc] initWithDuration:0.22 curve:UIViewAnimationCurveEaseIn animations:^{
        self->_popoverCard.alpha = 0.0;
        self->_popoverCard.transform = CGAffineTransformTranslate(CGAffineTransformMakeScale(0.90, 0.90), 8.0, -10.0);
    }];
    [anim addCompletion:^(__unused UIViewAnimatingPosition finalPosition) {
        if (!self->_popoverVisible) {
            self->_popoverBackdrop.hidden = YES;
        }
    }];
    [anim startAnimation];
}

- (void)handleLowPowerSwitchChanged:(UISwitch *)sender {
    BOOL enable = sender.isOn;
    static BOOL loadedCoreDuet = NO;
    if (!loadedCoreDuet) {
        loadedCoreDuet = YES;
        dlopen("/System/Library/PrivateFrameworks/CoreDuet.framework/CoreDuet", RTLD_LAZY);
    }

    Class saverClass = NSClassFromString(@"_CDBatterySaver");
    if (saverClass && [saverClass respondsToSelector:@selector(batterySaver)]) {
        @try {
            id saver = [saverClass batterySaver];
            NSInteger targetMode = enable ? 1 : 0;
            if ([saver respondsToSelector:@selector(setPowerMode:fromSource:)]) {
                [saver setPowerMode:targetMode fromSource:@"DuoPad"];
            } else if ([saver respondsToSelector:@selector(setPowerMode:withCompletion:)]) {
                [saver setPowerMode:targetMode withCompletion:nil];
            }
        } @catch (__unused NSException *e) {}
    }

    dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(0.25 * NSEC_PER_SEC)), dispatch_get_main_queue(), ^{
        [self->_cornerStatusView.batteryRing refreshBatteryAndPowerStateAnimated:YES];
        [self refreshPopoverCardContents];
    });
}

- (void)handleRespringTap {
    [self dismissPopoverCard];
    dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(0.18 * NSEC_PER_SEC)), dispatch_get_main_queue(), ^{
        [DuoPadPrefsManager triggerRespring];
    });
}

#pragma mark - Context Visibility & iPadOS 18 Multitasking Dots Avoidance

- (BOOL)isFrontmostAppActive {
    UIApplication *app = [UIApplication sharedApplication];
    if ([app respondsToSelector:@selector(_accessibilityFrontMostApplication)]) {
        @try {
            id frontApp = [(SpringBoard *)app _accessibilityFrontMostApplication];
            return (frontApp != nil);
        } @catch (__unused NSException *e) {}
    }
    return NO;
}

- (void)updateVisibilityAndScaleForContext {
    if (_isUpdatingVisibility || !_overlayWindow || !_cornerStatusView) return;
    _isUpdatingVisibility = YES;

    DuoPadPrefsManager *prefs = [DuoPadPrefsManager shared];
    BOOL active = prefs.enabled && prefs.statusBarEnabled;
    BOOL inApp = [self isFrontmostAppActive];
    BOOL shouldHideStock = active && !(inApp && prefs.statusBarMode == DuoPadStatusBarModeHomeOnly);

    if (!active) {
        if (!_cornerStatusView.hidden) {
            _cornerStatusView.hidden = YES;
        }
        [self dismissPopoverCard];
        if (shouldHideStock != _lastShouldHideStock) {
            _lastShouldHideStock = shouldHideStock;
            [self relayoutTrackedStatusBars];
        }
        _isUpdatingVisibility = NO;
        return;
    }

    if (inApp && prefs.statusBarMode == DuoPadStatusBarModeHomeOnly) {
        [self dismissPopoverCard];
        if (!_cornerStatusView.hidden) {
            [UIView animateWithDuration:0.20 animations:^{
                self->_cornerStatusView.alpha = 0.0;
            } completion:^(BOOL finished) {
                if (finished && [self isFrontmostAppActive] && prefs.statusBarMode == DuoPadStatusBarModeHomeOnly) {
                    self->_cornerStatusView.hidden = YES;
                }
            }];
        }
        if (shouldHideStock != _lastShouldHideStock) {
            _lastShouldHideStock = shouldHideStock;
            [self relayoutTrackedStatusBars];
        }
        _isUpdatingVisibility = NO;
        return;
    }

    if (_cornerStatusView.hidden) {
        _cornerStatusView.hidden = NO;
    }

    // When an app is full-screen on iPadOS 18, shrink & tuck into top-right corner
    // so it stays completely clear of the top-center multitasking "..." button.
    BOOL compact = inApp && (prefs.statusBarMode == DuoPadStatusBarModeSystemWide);
    _cornerStatusView.compactInAppMode = compact;

    CGFloat targetTop = compact ? 4.0 : 6.0;
    CGFloat targetTrailing = compact ? -12.0 : -20.0;
    CGAffineTransform targetTransform = CGAffineTransformIdentity;
    if (compact) {
        CGFloat scale = 0.74;
        CGFloat w = MAX(48.0, CGRectGetWidth(_cornerStatusView.bounds));
        CGFloat h = MAX(66.0, CGRectGetHeight(_cornerStatusView.bounds));
        CGFloat tx = w * (1.0 - scale) * 0.5;
        CGFloat ty = -h * (1.0 - scale) * 0.5;
        targetTransform = CGAffineTransformConcat(CGAffineTransformMakeScale(scale, scale),
                                                  CGAffineTransformMakeTranslation(tx, ty));
    }

    if (fabs(_topConstraint.constant - targetTop) > 0.5 ||
        fabs(_trailingConstraint.constant - targetTrailing) > 0.5 ||
        !CGAffineTransformEqualToTransform(_cornerStatusView.transform, targetTransform) ||
        _cornerStatusView.alpha < 0.99) {
        _topConstraint.constant = targetTop;
        _trailingConstraint.constant = targetTrailing;
        [UIView animateWithDuration:0.26 delay:0 options:UIViewAnimationOptionBeginFromCurrentState | UIViewAnimationOptionCurveEaseInOut animations:^{
            self->_cornerStatusView.alpha = 1.0;
            self->_cornerStatusView.transform = targetTransform;
            [self->_overlayRootVC.view layoutIfNeeded];
        } completion:nil];
    }

    if (shouldHideStock != _lastShouldHideStock) {
        _lastShouldHideStock = shouldHideStock;
        [self relayoutTrackedStatusBars];
    }
    _isUpdatingVisibility = NO;
}

- (void)updateRotationForSize:(CGSize)size {
    if (!_overlayWindow) return;
    _overlayWindow.frame = CGRectMake(0.0, 0.0, size.width, size.height);
    [_overlayRootVC.view setNeedsLayout];
    [_overlayRootVC.view layoutIfNeeded];
    [self updateVisibilityAndScaleForContext];
}

- (void)handlePreferencesChanged {
    [_cornerStatusView applyPreferences];
    [self updateVisibilityAndScaleForContext];
}

#pragma mark - System Status Bar Synchronization

- (void)updateStatusFromData:(id)statusData {
    if (!statusData || !_cornerStatusView) return;

    @try {
        if ([statusData respondsToSelector:@selector(mainBatteryEntry)]) {
            STStatusBarDataBatteryEntry *batt = [statusData mainBatteryEntry];
            if (batt && [batt isEnabled]) {
                [_cornerStatusView.batteryRing applyStatusBarBatteryCapacity:[batt capacity]
                                                                       state:[batt state]
                                                             saverModeActive:[batt saverModeActive]];
            }
        }
        if ([statusData respondsToSelector:@selector(cellularEntry)]) {
            STStatusBarDataIntegerEntry *cell = [statusData cellularEntry];
            if (cell && [cell isEnabled]) {
                [_cornerStatusView.batteryRing setAirplaneModeOverride:NO];
            }
        }
    } @catch (__unused NSException *e) {}
}

- (void)processSystemStatusBar:(UIView *)statusBar
                foregroundView:(UIView *)foregroundView
                          data:(id)statusData {
    if (!statusBar) return;
    [_trackedStatusBars addObject:statusBar];

    if (statusData && _cornerStatusView) {
        [self updateStatusFromData:statusData];
    }

    DuoPadPrefsManager *prefs = [DuoPadPrefsManager shared];
    BOOL inApp = [self isFrontmostAppActive];
    BOOL shouldHideStock = prefs.enabled && prefs.statusBarEnabled &&
                           !(inApp && prefs.statusBarMode == DuoPadStatusBarModeHomeOnly);
    _lastShouldHideStock = shouldHideStock;

    UIView *walkRoot = foregroundView ?: statusBar;
    DuoPadWalkStatusBarView(walkRoot, statusBar, shouldHideStock);
}

- (void)relayoutTrackedStatusBars {
    for (UIView *bar in [_trackedStatusBars allObjects]) {
        if (bar) {
            [bar setNeedsLayout];
        }
    }
}

@end
