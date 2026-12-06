#import "DuoVerticalDock.h"
#import "DuoGlassView.h"
#import "DuoPadHeaders.h"
#import "DuoPadPrefsManager.h"
#import <QuartzCore/QuartzCore.h>
#import <objc/runtime.h>

static const NSInteger kDuoGlassDockTag = 0xD00D0CC;
static const NSInteger kDuoSearchButtonTag = 0xD005EA2;

static const void *kDuoSearchLeadingConstraintKey = &kDuoSearchLeadingConstraintKey;
static const void *kDuoSearchTrailingConstraintKey = &kDuoSearchTrailingConstraintKey;
static const void *kDuoSearchBottomConstraintKey = &kDuoSearchBottomConstraintKey;

#pragma mark - DuoSearchButton

@interface DuoSearchButton ()
@property (nonatomic, strong, readwrite) DuoGlassView *glassBackground;
@property (nonatomic, strong, readwrite) UIImageView *iconImageView;
@end

@implementation DuoSearchButton

- (instancetype)initWithFrame:(CGRect)frame {
    CGRect initial = CGRectIsEmpty(frame) ? CGRectMake(0.0, 0.0, 46.0, 46.0) : frame;
    self = [super initWithFrame:initial];
    if (self) {
        self.translatesAutoresizingMaskIntoConstraints = NO;
        self.tag = kDuoSearchButtonTag;
        self.backgroundColor = [UIColor clearColor];
        self.clipsToBounds = NO;

        _glassBackground = [[DuoGlassView alloc] initWithCornerRadius:23.0];
        _glassBackground.frame = self.bounds;
        _glassBackground.autoresizingMask = UIViewAutoresizingFlexibleWidth | UIViewAutoresizingFlexibleHeight;
        _glassBackground.userInteractionEnabled = NO;
        [self addSubview:_glassBackground];

        UIImageSymbolConfiguration *cfg = [UIImageSymbolConfiguration configurationWithPointSize:18.0 weight:UIImageSymbolWeightMedium];
        UIImage *searchImg = [UIImage systemImageNamed:@"magnifyingglass" withConfiguration:cfg];

        _iconImageView = [[UIImageView alloc] initWithImage:[searchImg imageWithRenderingMode:UIImageRenderingModeAlwaysTemplate]];
        _iconImageView.translatesAutoresizingMaskIntoConstraints = NO;
        _iconImageView.contentMode = UIViewContentModeScaleAspectFit;
        _iconImageView.tintColor = [UIColor colorWithWhite:1.0 alpha:0.95];
        _iconImageView.userInteractionEnabled = NO;
        _iconImageView.layer.shadowColor = [UIColor blackColor].CGColor;
        _iconImageView.layer.shadowOpacity = 0.30f;
        _iconImageView.layer.shadowRadius = 2.0f;
        _iconImageView.layer.shadowOffset = CGSizeMake(0.0, 1.0);
        [_glassBackground.contentView addSubview:_iconImageView];

        [NSLayoutConstraint activateConstraints:@[
            [_iconImageView.centerXAnchor constraintEqualToAnchor:_glassBackground.contentView.centerXAnchor],
            [_iconImageView.centerYAnchor constraintEqualToAnchor:_glassBackground.contentView.centerYAnchor],
            [_iconImageView.widthAnchor constraintEqualToConstant:20.0],
            [_iconImageView.heightAnchor constraintEqualToConstant:20.0]
        ]];

        [self addTarget:self action:@selector(onTouchDown) forControlEvents:UIControlEventTouchDown];
        [self addTarget:self action:@selector(onTouchUp) forControlEvents:UIControlEventTouchUpInside | UIControlEventTouchUpOutside | UIControlEventTouchCancel];
        [self addTarget:self action:@selector(onTap) forControlEvents:UIControlEventTouchUpInside];

        [self syncWithPreferences];
    }
    return self;
}

- (CGSize)intrinsicContentSize {
    return CGSizeMake(46.0, 46.0);
}

- (void)layoutSubviews {
    [super layoutSubviews];
    _glassBackground.frame = self.bounds;
    _glassBackground.cornerRadius = MIN(CGRectGetWidth(self.bounds), CGRectGetHeight(self.bounds)) * 0.5;
}

- (void)syncWithPreferences {
    DuoPadPrefsManager *prefs = [DuoPadPrefsManager shared];
    _glassBackground.glassOpacity = prefs.glassOpacity;
    BOOL shouldHide = !(prefs.enabled && prefs.showSearchButton);
    if (self.hidden != shouldHide) {
        self.hidden = shouldHide;
    }
}

- (void)onTouchDown {
    [UIView animateWithDuration:0.12 delay:0 options:UIViewAnimationOptionAllowUserInteraction | UIViewAnimationOptionCurveEaseOut animations:^{
        self.transform = CGAffineTransformMakeScale(0.88, 0.88);
    } completion:nil];
}

- (void)onTouchUp {
    [UIView animateWithDuration:0.32 delay:0 usingSpringWithDamping:0.55 initialSpringVelocity:0.65 options:UIViewAnimationOptionAllowUserInteraction animations:^{
        self.transform = CGAffineTransformIdentity;
    } completion:nil];
}

- (void)onTap {
    UIImpactFeedbackGenerator *haptic = [[UIImpactFeedbackGenerator alloc] initWithStyle:UIImpactFeedbackStyleMedium];
    [haptic impactOccurred];
    [[DuoVerticalDockManager shared] triggerSpotlightSearch];
}

@end

#pragma mark - DuoVerticalDockManager

@interface DuoVerticalDockManager ()
@property (nonatomic, weak) UIView *activeRootFolderView;
@property (nonatomic, weak) UIView *activeDockView;
@property (nonatomic, assign, readwrite) BOOL isApplyingDock;
@end

@implementation DuoVerticalDockManager

+ (instancetype)shared {
    static DuoVerticalDockManager *instance = nil;
    static dispatch_once_t onceToken;
    dispatch_once(&onceToken, ^{
        instance = [[DuoVerticalDockManager alloc] init];
    });
    return instance;
}

- (instancetype)init {
    self = [super init];
    if (self) {
        [[NSNotificationCenter defaultCenter] addObserver:self
                                                 selector:@selector(applyPreferencesToActiveViews)
                                                     name:DuoPadPreferencesChangedNotification
                                                   object:nil];
    }
    return self;
}

- (void)dealloc {
    [[NSNotificationCenter defaultCenter] removeObserver:self];
}

- (CGRect)verticalDockFrameForContainerBounds:(CGRect)containerBounds {
    if (CGRectIsEmpty(containerBounds)) {
        containerBounds = [UIScreen mainScreen].bounds;
    }

    DuoPadPrefsManager *prefs = [DuoPadPrefsManager shared];
    CGFloat dockWidth = 68.0;
    CGFloat edgeMargin = 18.0;
    NSInteger maxIcons = prefs.dockIconCount; // 4 or 5
    CGFloat targetHeight = (maxIcons >= 5) ? 326.0 : 268.0;

    // Reserve space at top for DuoCornerStatusView (~92pt) and bottom for Search Button (~86pt)
    CGFloat maxAllowedHeight = MAX(200.0, CGRectGetHeight(containerBounds) - 186.0);
    CGFloat dockHeight = MIN(targetHeight, maxAllowedHeight);

    CGFloat x = (prefs.dockSide == DuoPadDockSideLeft)
        ? edgeMargin
        : (CGRectGetWidth(containerBounds) - dockWidth - edgeMargin);
    CGFloat y = round((CGRectGetHeight(containerBounds) - dockHeight) * 0.5);

    // Clamp so dock never collides with top corner status or bottom search button
    CGFloat minY = 90.0;
    CGFloat maxY = CGRectGetHeight(containerBounds) - dockHeight - 86.0;
    if (maxY >= minY) {
        y = MAX(minY, MIN(maxY, y));
    }

    return CGRectMake(x, y, dockWidth, dockHeight);
}

- (DuoGlassView *)ensureGlassBackgroundInDock:(UIView *)dockView cornerRadius:(CGFloat)radius {
    DuoGlassView *glass = (DuoGlassView *)[dockView viewWithTag:kDuoGlassDockTag];
    if (!glass) {
        glass = [[DuoGlassView alloc] initWithCornerRadius:radius];
        glass.tag = kDuoGlassDockTag;
        glass.userInteractionEnabled = NO;
        [dockView insertSubview:glass atIndex:0];
    }
    if (!CGRectEqualToRect(glass.frame, dockView.bounds)) {
        glass.frame = dockView.bounds;
    }
    glass.cornerRadius = radius;
    glass.glassOpacity = [DuoPadPrefsManager shared].glassOpacity;
    if (dockView.subviews.firstObject != glass) {
        [dockView sendSubviewToBack:glass];
    }
    return glass;
}

- (void)layoutIconsVerticallyInDockListView:(UIView *)iconListView {
    if (!iconListView || ![DuoPadPrefsManager shared].enabled) return;
    CGSize dockSize = iconListView.bounds.size;
    if (dockSize.width < 30.0 || dockSize.height < 100.0) return;
    [self layoutIconsVerticallyInListView:iconListView dockSize:dockSize];
}

- (void)layoutIconsVerticallyInListView:(UIView *)iconListView dockSize:(CGSize)dockSize {
    if (!iconListView) return;

    Class iconViewClass = objc_getClass("SBIconView");
    if (!iconViewClass) return;

    NSMutableArray<UIView *> *icons = [NSMutableArray array];
    for (UIView *sub in iconListView.subviews) {
        if ([sub isKindOfClass:iconViewClass]) {
            [icons addObject:sub];
        }
    }
    if (icons.count == 0) return;

    NSInteger maxVisible = [DuoPadPrefsManager shared].dockIconCount;
    NSUInteger visibleCount = MIN(icons.count, (NSUInteger)maxVisible);

    CGFloat paddingY = 14.0;
    CGFloat availableH = MAX(100.0, dockSize.height - paddingY * 2.0);
    CGFloat slotH = availableH / (CGFloat)visibleCount;
    CGFloat iconSide = MIN(dockSize.width - 16.0, MIN(52.0, slotH - 6.0));
    if (iconSide < 36.0) iconSide = 36.0;

    BOOL hideLabels = [DuoPadPrefsManager shared].hideDockLabels;

    for (NSUInteger i = 0; i < icons.count; i++) {
        UIView *iconView = icons[i];
        BOOL isDragging = NO;
        if ([iconView respondsToSelector:@selector(isDragging)]) {
            @try {
                isDragging = [(SBIconView *)iconView isDragging];
            } @catch (__unused NSException *e) {}
        }
        if (isDragging) continue;

        BOOL shouldHide = (i >= (NSUInteger)maxVisible);
        if (iconView.hidden != shouldHide) {
            iconView.hidden = shouldHide;
        }
        if (shouldHide) continue;

        CGFloat ix = round((dockSize.width - iconSide) * 0.5);
        CGFloat iy = round(paddingY + ((CGFloat)i * slotH) + (slotH - iconSide) * 0.5);

        CGSize currentSize = iconView.bounds.size;
        if (currentSize.width > 1.0 && currentSize.height > 1.0) {
            CGFloat scale = MIN(iconSide / currentSize.width, iconSide / currentSize.height);
            if (scale > 0.4 && scale < 1.25) {
                CGPoint targetCenter = CGPointMake(round(dockSize.width * 0.5), round(iy + iconSide * 0.5));
                CGAffineTransform targetTransform = CGAffineTransformMakeScale(scale, scale);
                if (fabs(iconView.center.x - targetCenter.x) > 0.5 || fabs(iconView.center.y - targetCenter.y) > 0.5) {
                    iconView.center = targetCenter;
                }
                if (!CGAffineTransformEqualToTransform(iconView.transform, targetTransform)) {
                    iconView.transform = targetTransform;
                }
            } else {
                CGRect targetFrame = CGRectMake(ix, iy, iconSide, iconSide);
                if (!CGAffineTransformIsIdentity(iconView.transform)) {
                    iconView.transform = CGAffineTransformIdentity;
                }
                if (!CGRectEqualToRect(iconView.frame, targetFrame)) {
                    iconView.frame = targetFrame;
                }
            }
        } else {
            CGRect targetFrame = CGRectMake(ix, iy, iconSide, iconSide);
            if (!CGRectEqualToRect(iconView.frame, targetFrame)) {
                iconView.frame = targetFrame;
            }
        }

        if ([iconView respondsToSelector:@selector(setLabelHidden:)]) {
            @try {
                SBIconView *sbIcon = (SBIconView *)iconView;
                if (![sbIcon respondsToSelector:@selector(isLabelHidden)] || sbIcon.isLabelHidden != hideLabels) {
                    [sbIcon setLabelHidden:hideLabels];
                }
            } @catch (__unused NSException *e) {}
        }
    }
}

- (void)hideStockBackgroundViewsInDock:(UIView *)dockView {
    for (UIView *sub in dockView.subviews) {
        if (sub.tag == kDuoGlassDockTag) continue;
        NSString *cn = NSStringFromClass([sub class]);
        if ([cn containsString:@"Background"] ||
            [cn containsString:@"Platter"] ||
            [cn containsString:@"Material"] ||
            [cn containsString:@"Divider"] ||
            [cn containsString:@"Backdrop"]) {
            if (!sub.hidden) sub.hidden = YES;
            if (sub.alpha > 0.01) sub.alpha = 0.0;
        }
    }
}

- (void)applyVerticalDockToClassicDockView:(UIView *)dockView {
    if (!dockView || _isApplyingDock) return;
    if (!dockView.superview ||
        CGRectGetWidth(dockView.superview.bounds) < 300.0 ||
        CGRectGetHeight(dockView.superview.bounds) < 300.0) {
        return;
    }

    _isApplyingDock = YES;
    _activeDockView = dockView;

    if (![DuoPadPrefsManager shared].enabled) {
        [self restoreOriginalDockIfNeeded:dockView];
        _isApplyingDock = NO;
        return;
    }

    CGRect targetFrame = [self verticalDockFrameForContainerBounds:dockView.superview.bounds];
    if (fabs(CGRectGetMinX(dockView.frame) - CGRectGetMinX(targetFrame)) > 0.5 ||
        fabs(CGRectGetMinY(dockView.frame) - CGRectGetMinY(targetFrame)) > 0.5 ||
        fabs(CGRectGetWidth(dockView.frame) - CGRectGetWidth(targetFrame)) > 0.5 ||
        fabs(CGRectGetHeight(dockView.frame) - CGRectGetHeight(targetFrame)) > 0.5) {
        dockView.frame = targetFrame;
    }

    if (fabs(dockView.layer.cornerRadius - 34.0) > 0.1) {
        dockView.layer.cornerRadius = 34.0;
        dockView.layer.cornerCurve = kCACornerCurveContinuous;
    }
    if (dockView.clipsToBounds) dockView.clipsToBounds = NO;

    if ([dockView respondsToSelector:@selector(backgroundView)]) {
        @try {
            UIView *bg = [(SBDockView *)dockView backgroundView];
            if (bg) {
                if (!bg.hidden) bg.hidden = YES;
                if (bg.alpha > 0.01) bg.alpha = 0.0;
            }
        } @catch (__unused NSException *e) {}
    }

    [self hideStockBackgroundViewsInDock:dockView];
    [self ensureGlassBackgroundInDock:dockView cornerRadius:34.0];

    UIView *iconListView = nil;
    if ([dockView respondsToSelector:@selector(dockIconListView)]) {
        @try { iconListView = [(SBDockView *)dockView dockIconListView]; } @catch (__unused NSException *e) {}
    }
    if (!iconListView && [dockView respondsToSelector:@selector(dockListView)]) {
        @try { iconListView = [(SBDockView *)dockView dockListView]; } @catch (__unused NSException *e) {}
    }
    if (!iconListView) {
        Class iconListClass = objc_getClass("SBIconListView");
        for (UIView *sub in dockView.subviews) {
            if (iconListClass && [sub isKindOfClass:iconListClass]) {
                iconListView = sub;
                break;
            }
        }
    }

    if (iconListView) {
        if (!CGRectEqualToRect(iconListView.frame, dockView.bounds)) {
            iconListView.frame = dockView.bounds;
        }
        if (!iconListView.clipsToBounds) iconListView.clipsToBounds = YES;
        [self layoutIconsVerticallyInListView:iconListView dockSize:targetFrame.size];
    }

    _isApplyingDock = NO;
}

- (void)applyVerticalDockToFloatingDockView:(UIView *)floatingDockView {
    if (!floatingDockView || _isApplyingDock) return;
    if (!floatingDockView.superview ||
        CGRectGetWidth(floatingDockView.superview.bounds) < 300.0 ||
        CGRectGetHeight(floatingDockView.superview.bounds) < 300.0) {
        return;
    }

    _isApplyingDock = YES;
    _activeDockView = floatingDockView;

    if (![DuoPadPrefsManager shared].enabled) {
        [self restoreOriginalDockIfNeeded:floatingDockView];
        _isApplyingDock = NO;
        return;
    }

    CGRect targetFrame = [self verticalDockFrameForContainerBounds:floatingDockView.superview.bounds];
    if (fabs(CGRectGetMinX(floatingDockView.frame) - CGRectGetMinX(targetFrame)) > 0.5 ||
        fabs(CGRectGetMinY(floatingDockView.frame) - CGRectGetMinY(targetFrame)) > 0.5 ||
        fabs(CGRectGetWidth(floatingDockView.frame) - CGRectGetWidth(targetFrame)) > 0.5 ||
        fabs(CGRectGetHeight(floatingDockView.frame) - CGRectGetHeight(targetFrame)) > 0.5) {
        floatingDockView.frame = targetFrame;
    }

    if (fabs(floatingDockView.layer.cornerRadius - 34.0) > 0.1) {
        floatingDockView.layer.cornerRadius = 34.0;
        floatingDockView.layer.cornerCurve = kCACornerCurveContinuous;
    }
    if (floatingDockView.clipsToBounds) floatingDockView.clipsToBounds = NO;

    @try {
        SBFloatingDockView *fdv = (SBFloatingDockView *)floatingDockView;
        if ([fdv respondsToSelector:@selector(mainPlatterView)] && fdv.mainPlatterView) {
            if (!fdv.mainPlatterView.hidden) fdv.mainPlatterView.hidden = YES;
            if (fdv.mainPlatterView.alpha > 0.01) fdv.mainPlatterView.alpha = 0.0;
        }
        if ([fdv respondsToSelector:@selector(dividerView)] && fdv.dividerView) {
            if (!fdv.dividerView.hidden) fdv.dividerView.hidden = YES;
        }
        if ([fdv respondsToSelector:@selector(recentIconListView)] && fdv.recentIconListView) {
            if (!fdv.recentIconListView.hidden) fdv.recentIconListView.hidden = YES;
        }
    } @catch (__unused NSException *e) {}

    [self hideStockBackgroundViewsInDock:floatingDockView];
    [self ensureGlassBackgroundInDock:floatingDockView cornerRadius:34.0];

    UIView *userList = nil;
    @try {
        if ([floatingDockView respondsToSelector:@selector(userIconListView)]) {
            userList = [(SBFloatingDockView *)floatingDockView userIconListView];
        }
    } @catch (__unused NSException *e) {}

    if (!userList) {
        Class iconListClass = objc_getClass("SBIconListView");
        for (UIView *sub in floatingDockView.subviews) {
            if (iconListClass && [sub isKindOfClass:iconListClass] && !sub.hidden) {
                userList = sub;
                break;
            }
        }
    }

    if (userList) {
        if (userList.hidden) userList.hidden = NO;
        if (!CGRectEqualToRect(userList.frame, floatingDockView.bounds)) {
            userList.frame = floatingDockView.bounds;
        }
        [self layoutIconsVerticallyInListView:userList dockSize:targetFrame.size];
    }

    _isApplyingDock = NO;
}

- (void)restoreOriginalDockIfNeeded:(UIView *)dockView {
    if (!dockView) return;
    UIView *glass = [dockView viewWithTag:kDuoGlassDockTag];
    if (glass) {
        [glass removeFromSuperview];
    }
    for (UIView *sub in dockView.subviews) {
        sub.hidden = NO;
        sub.alpha = 1.0;
    }
}

#pragma mark - Standalone Spotlight Search Button

- (void)updateSearchButtonInRootFolderView:(UIView *)rootFolderView {
    if (!rootFolderView) return;
    _activeRootFolderView = rootFolderView;

    DuoPadPrefsManager *prefs = [DuoPadPrefsManager shared];

    // Ensure singleton button on rootFolderView
    NSMutableArray<DuoSearchButton *> *found = [NSMutableArray array];
    for (UIView *sub in rootFolderView.subviews) {
        if (sub.tag == kDuoSearchButtonTag && [sub isKindOfClass:[DuoSearchButton class]]) {
            [found addObject:(DuoSearchButton *)sub];
        }
    }

    DuoSearchButton *button = found.firstObject;
    for (NSUInteger i = 1; i < found.count; i++) {
        [found[i] removeFromSuperview];
    }

    if (!prefs.enabled || !prefs.showSearchButton) {
        if (button && !button.hidden) {
            button.hidden = YES;
        }
        return;
    }

    if (!button) {
        button = [[DuoSearchButton alloc] initWithFrame:CGRectMake(0.0, 0.0, 46.0, 46.0)];
        [rootFolderView addSubview:button];

        NSLayoutConstraint *leading = [button.leadingAnchor constraintEqualToAnchor:rootFolderView.leadingAnchor constant:29.0];
        NSLayoutConstraint *trailing = [button.trailingAnchor constraintEqualToAnchor:rootFolderView.trailingAnchor constant:-29.0];
        NSLayoutConstraint *bottom = [button.bottomAnchor constraintEqualToAnchor:rootFolderView.bottomAnchor constant:-24.0];

        [NSLayoutConstraint activateConstraints:@[
            [button.widthAnchor constraintEqualToConstant:46.0],
            [button.heightAnchor constraintEqualToConstant:46.0],
            bottom
        ]];

        objc_setAssociatedObject(button, kDuoSearchLeadingConstraintKey, leading, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
        objc_setAssociatedObject(button, kDuoSearchTrailingConstraintKey, trailing, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
        objc_setAssociatedObject(button, kDuoSearchBottomConstraintKey, bottom, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
    }

    NSLayoutConstraint *leading = objc_getAssociatedObject(button, kDuoSearchLeadingConstraintKey);
    NSLayoutConstraint *trailing = objc_getAssociatedObject(button, kDuoSearchTrailingConstraintKey);
    NSLayoutConstraint *bottom = objc_getAssociatedObject(button, kDuoSearchBottomConstraintKey);

    BOOL isLeft = (prefs.dockSide == DuoPadDockSideLeft);
    if (leading.active != isLeft) leading.active = isLeft;
    if (trailing.active != !isLeft) trailing.active = !isLeft;
    if (fabs(bottom.constant - (-24.0)) > 0.5) bottom.constant = -24.0;

    [button syncWithPreferences];
    if (rootFolderView.subviews.lastObject != button) {
        [rootFolderView bringSubviewToFront:button];
    }
}

- (void)triggerSpotlightSearch {
    dispatch_async(dispatch_get_main_queue(), ^{
        @try {
            Class iconControllerClass = objc_getClass("SBIconController");
            if (!iconControllerClass || ![iconControllerClass respondsToSelector:@selector(sharedInstance)]) {
                return;
            }
            id controller = [iconControllerClass sharedInstance];
            if (!controller) return;

            if ([controller respondsToSelector:@selector(presentSpotlightFromSource:animated:completion:)]) {
                [(SBIconController *)controller presentSpotlightFromSource:0 animated:YES completion:nil];
                return;
            }

            if ([controller respondsToSelector:@selector(iconManager)]) {
                id manager = [(SBIconController *)controller iconManager];
                if (manager && [manager respondsToSelector:@selector(presentSpotlightFromSource:animated:completion:)]) {
                    [(SBHIconManager *)manager presentSpotlightFromSource:0 animated:YES completion:nil];
                    return;
                }
                if (manager && [manager respondsToSelector:@selector(toggleSpotlight)]) {
                    [(SBHIconManager *)manager toggleSpotlight];
                    return;
                }
            }

            SEL toggleSel = NSSelectorFromString(@"_toggleSearch");
            if ([controller respondsToSelector:toggleSel]) {
                ((void (*)(id, SEL))[controller methodForSelector:toggleSel])(controller, toggleSel);
            }
        } @catch (__unused NSException *e) {}
    });
}

- (void)applyPreferencesToActiveViews {
    if (_activeDockView) {
        NSString *cn = NSStringFromClass([_activeDockView class]);
        if ([cn containsString:@"FloatingDock"]) {
            [self applyVerticalDockToFloatingDockView:_activeDockView];
        } else {
            [self applyVerticalDockToClassicDockView:_activeDockView];
        }
    }
    if (_activeRootFolderView) {
        [self updateSearchButtonInRootFolderView:_activeRootFolderView];
        [_activeRootFolderView setNeedsLayout];
    }
}

@end
