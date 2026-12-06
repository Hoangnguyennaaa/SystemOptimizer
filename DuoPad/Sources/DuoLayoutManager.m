#import "DuoLayoutManager.h"
#import "DuoCornerStatusView.h"
#import "DuoVerticalDock.h"
#import "DuoPadHeaders.h"
#import "DuoPadPrefsManager.h"
#import <objc/runtime.h>

@interface DuoLayoutManager ()
@property (nonatomic, assign) BOOL isEnforcingLayout;
@end

@implementation DuoLayoutManager

+ (instancetype)shared {
    static DuoLayoutManager *instance = nil;
    static dispatch_once_t onceToken;
    dispatch_once(&onceToken, ^{
        instance = [[DuoLayoutManager alloc] init];
    });
    return instance;
}

- (BOOL)isLandscapeSize:(CGSize)size orientation:(NSInteger)orientation {
    if (orientation == 3 || orientation == 4) return YES;
    if (orientation == 1 || orientation == 2) return NO;
    return size.width > size.height;
}

- (DuoGridMetrics)metricsForBounds:(CGRect)bounds orientation:(NSInteger)orientation {
    CGSize size = CGRectIsEmpty(bounds) ? [UIScreen mainScreen].bounds.size : bounds.size;
    DuoPadPrefsManager *prefs = [DuoPadPrefsManager shared];

    BOOL landscape = [self isLandscapeSize:size orientation:orientation];
    BOOL split = landscape && prefs.landscapeSplitEnabled;

    CGFloat dockSideInset = 96.0;
    CGFloat freeSideInset = 24.0;
    CGFloat leftInset = (prefs.dockSide == DuoPadDockSideLeft) ? dockSideInset : freeSideInset;
    CGFloat rightInset = (prefs.dockSide == DuoPadDockSideLeft) ? freeSideInset : dockSideInset;

    // Leave top-right corner room for DuoCornerStatusView and bottom room above UIPageControl
    CGFloat topInset = landscape ? 36.0 : 44.0;
    CGFloat bottomInset = landscape ? 38.0 : 46.0;

    DuoGridMetrics metrics;
    metrics.isLandscape = landscape;
    metrics.isSplitLandscape = split;
    metrics.columns = split ? 8 : 6;
    metrics.rows = split ? 6 : 7;
    metrics.insets = UIEdgeInsetsMake(topInset, leftInset, bottomInset, rightInset);
    metrics.centerGutter = split ? 32.0 : 0.0;
    return metrics;
}

- (UIEdgeInsets)layoutInsetsForIconListView:(UIView *)listView
                                orientation:(NSInteger)orientation
                             originalInsets:(UIEdgeInsets)originalInsets {
    if (![DuoPadPrefsManager shared].enabled) {
        return originalInsets;
    }

    if ([listView respondsToSelector:@selector(isDock)] && [(SBIconListView *)listView isDock]) {
        return originalInsets;
    }

    NSString *loc = nil;
    if ([listView respondsToSelector:@selector(iconLocation)]) {
        @try { loc = [(SBIconListView *)listView iconLocation]; } @catch (__unused NSException *e) {}
    }
    if (!loc || ![loc isEqualToString:@"SBIconLocationRoot"]) {
        return originalInsets;
    }

    CGRect refBounds = listView.superview ? listView.superview.bounds : [UIScreen mainScreen].bounds;
    DuoGridMetrics m = [self metricsForBounds:refBounds orientation:orientation];
    return m.insets;
}

- (NSUInteger)columnsForOrientation:(NSInteger)orientation {
    DuoGridMetrics m = [self metricsForBounds:[UIScreen mainScreen].bounds orientation:orientation];
    return m.columns;
}

- (NSUInteger)rowsForOrientation:(NSInteger)orientation {
    DuoGridMetrics m = [self metricsForBounds:[UIScreen mainScreen].bounds orientation:orientation];
    return m.rows;
}

- (BOOL)isWidgetIconView:(UIView *)iconView standardWidth:(CGFloat)stdWidth {
    if ([iconView respondsToSelector:@selector(icon)]) {
        @try {
            SBIcon *icon = [(SBIconView *)iconView icon];
            if (icon && [icon respondsToSelector:@selector(isWidgetIcon)] && [icon isWidgetIcon]) {
                return YES;
            }
            if (icon && [icon respondsToSelector:@selector(gridSizeClass)]) {
                NSString *sizeClass = [icon gridSizeClass];
                if (sizeClass && ![sizeClass isEqualToString:@"SBHIconGridSizeClassDefault"] &&
                    ![sizeClass isEqualToString:@"default"]) {
                    return YES;
                }
            }
        } @catch (__unused NSException *e) {}
    }
    return CGRectGetWidth(iconView.bounds) > (stdWidth * 1.45);
}

- (void)enforceColumnAlignedLayoutOnListView:(UIView *)listView {
    if (!listView || _isEnforcingLayout || ![DuoPadPrefsManager shared].enabled) return;

    if ([listView respondsToSelector:@selector(isDock)] && [(SBIconListView *)listView isDock]) {
        return;
    }

    NSString *loc = nil;
    if ([listView respondsToSelector:@selector(iconLocation)]) {
        @try { loc = [(SBIconListView *)listView iconLocation]; } @catch (__unused NSException *e) {}
    }
    if (!loc || ![loc isEqualToString:@"SBIconLocationRoot"]) {
        return;
    }

    CGRect bounds = listView.bounds;
    if (CGRectGetWidth(bounds) < 200.0 || CGRectGetHeight(bounds) < 200.0) {
        return;
    }

    Class iconViewClass = objc_getClass("SBIconView");
    if (!iconViewClass) return;

    _isEnforcingLayout = YES;

    NSMutableArray<UIView *> *subviews = [NSMutableArray array];
    for (UIView *sub in listView.subviews) {
        if ([sub isKindOfClass:iconViewClass] && !sub.hidden) {
            BOOL isDragging = NO;
            if ([sub respondsToSelector:@selector(isDragging)]) {
                @try { isDragging = [(SBIconView *)sub isDragging]; } @catch (__unused NSException *e) {}
            }
            if (!isDragging) {
                [subviews addObject:sub];
            }
        }
    }
    if (subviews.count == 0) {
        _isEnforcingLayout = NO;
        return;
    }

    // Sort by native grid position (top-to-bottom, left-to-right) so column assignment matches SpringBoard model
    [subviews sortUsingComparator:^NSComparisonResult(UIView *a, UIView *b) {
        CGFloat dy = CGRectGetMinY(a.frame) - CGRectGetMinY(b.frame);
        if (fabs(dy) > 18.0) {
            return (dy < 0) ? NSOrderedAscending : NSOrderedDescending;
        }
        return (CGRectGetMinX(a.frame) < CGRectGetMinX(b.frame)) ? NSOrderedAscending : NSOrderedDescending;
    }];

    DuoGridMetrics m = [self metricsForBounds:bounds orientation:0];
    CGFloat contentW = CGRectGetWidth(bounds) - m.insets.left - m.insets.right;
    CGFloat contentH = CGRectGetHeight(bounds) - m.insets.top - m.insets.bottom;
    if (contentW <= 0.0 || contentH <= 0.0) {
        _isEnforcingLayout = NO;
        return;
    }

    // Determine standard icon width for widget detection (supports Large Icons on iPadOS 18)
    CGFloat minItemW = CGFLOAT_MAX;
    for (UIView *v in subviews) {
        CGFloat w = CGRectGetWidth(v.bounds);
        if (w > 20.0 && w < minItemW) {
            minItemW = w;
        }
    }
    if (minItemW == CGFLOAT_MAX) minItemW = 68.0;

    if (m.isSplitLandscape) {
        [self layoutDualPageSplitWithViews:subviews
                                   metrics:m
                                   originX:m.insets.left
                                   originY:m.insets.top
                                  contentW:contentW
                                  contentH:contentH
                             standardWidth:minItemW];
    } else {
        [self layoutPortraitSixColumnWithViews:subviews
                                       metrics:m
                                       originX:m.insets.left
                                       originY:m.insets.top
                                      contentW:contentW
                                      contentH:contentH
                                 standardWidth:minItemW];
    }
    _isEnforcingLayout = NO;
}

#pragma mark - Portrait 3:4 (6-Column Aligned Grid)

- (void)layoutPortraitSixColumnWithViews:(NSArray<UIView *> *)views
                                 metrics:(DuoGridMetrics)m
                                 originX:(CGFloat)originX
                                 originY:(CGFloat)originY
                                contentW:(CGFloat)contentW
                                contentH:(CGFloat)contentH
                           standardWidth:(CGFloat)stdWidth {
    const NSUInteger cols = 6;
    const NSUInteger rows = 7;

    CGFloat colGap = 16.0;
    CGFloat cellW = floor((contentW - colGap * (cols - 1)) / (CGFloat)cols);
    CGFloat rowH = floor(contentH / (CGFloat)rows);

    NSMutableArray<UIView *> *widgets = [NSMutableArray array];
    NSMutableArray<UIView *> *icons = [NSMutableArray array];
    for (UIView *v in views) {
        if ([self isWidgetIconView:v standardWidth:stdWidth]) {
            [widgets addObject:v];
        } else {
            [icons addObject:v];
        }
    }

    // Track occupancy for rows 0..1 when widgets are present in columns 0..3
    BOOL occupied[7][6] = {{NO}};
    NSUInteger wIdx = 0;

    // Place up to 2 square widgets in columns 0-1 and 2-3 (rows 0-1)
    for (NSUInteger slot = 0; slot < 2 && wIdx < widgets.count; slot++) {
        UIView *widget = widgets[wIdx++];
        NSUInteger startCol = slot * 2;
        CGFloat wx = originX + startCol * (cellW + colGap);
        CGFloat wy = originY;
        CGFloat ww = cellW * 2.0 + colGap;

        CGPoint targetCenter = CGPointMake(round(wx + ww * 0.5), round(wy + (rowH * 2.0) * 0.5));
        if (fabs(widget.center.x - targetCenter.x) > 0.5 || fabs(widget.center.y - targetCenter.y) > 0.5) {
            widget.center = targetCenter;
        }

        occupied[0][startCol] = YES;
        occupied[0][startCol + 1] = YES;
        occupied[1][startCol] = YES;
        occupied[1][startCol + 1] = YES;
    }

    // Place remaining widgets (if user has 3+ widgets) on row 2+ in 2x2 spans
    NSUInteger extraRow = 2;
    NSUInteger extraCol = 0;
    while (wIdx < widgets.count && extraRow + 1 < rows) {
        UIView *widget = widgets[wIdx++];
        CGFloat wx = originX + extraCol * (cellW + colGap);
        CGFloat wy = originY + extraRow * rowH;
        CGFloat ww = cellW * 2.0 + colGap;
        CGPoint targetCenter = CGPointMake(round(wx + ww * 0.5), round(wy + rowH));
        if (fabs(widget.center.x - targetCenter.x) > 0.5 || fabs(widget.center.y - targetCenter.y) > 0.5) {
            widget.center = targetCenter;
        }
        occupied[extraRow][extraCol] = YES;
        occupied[extraRow][extraCol + 1] = YES;
        occupied[extraRow + 1][extraCol] = YES;
        occupied[extraRow + 1][extraCol + 1] = YES;
        extraCol += 2;
        if (extraCol + 1 >= cols) {
            extraCol = 0;
            extraRow += 2;
        }
    }

    // Fill standard icons into remaining slots (cols 4-5 in rows 0-1 form exact 2x2 aligned with cols 5 & 6 below)
    NSUInteger r = 0, c = 0;
    for (UIView *icon in icons) {
        while (r < rows && occupied[r][c]) {
            c++;
            if (c >= cols) {
                c = 0;
                r++;
            }
        }
        if (r >= rows) break;

        occupied[r][c] = YES;
        CGPoint targetCenter = CGPointMake(round(originX + c * (cellW + colGap) + cellW * 0.5),
                                           round(originY + r * rowH + rowH * 0.5));
        // Center only (preserve layer.transform for Cylinder Reborn compatibility)
        if (fabs(icon.center.x - targetCenter.x) > 0.5 || fabs(icon.center.y - targetCenter.y) > 0.5) {
            icon.center = targetCenter;
        }

        c++;
        if (c >= cols) {
            c = 0;
            r++;
        }
    }
}

#pragma mark - Landscape 4:3 (Dual-Page Split: Left 2 Widgets + 4x4, Right 4x5)

- (void)layoutDualPageSplitWithViews:(NSArray<UIView *> *)views
                             metrics:(DuoGridMetrics)m
                             originX:(CGFloat)originX
                             originY:(CGFloat)originY
                            contentW:(CGFloat)contentW
                            contentH:(CGFloat)contentH
                       standardWidth:(CGFloat)stdWidth {
    CGFloat halfW = floor((contentW - m.centerGutter) * 0.5);
    CGFloat leftPageX = originX;
    CGFloat rightPageX = originX + halfW + m.centerGutter;

    const NSUInteger halfCols = 4;
    CGFloat colGap = 12.0;
    CGFloat cellW = floor((halfW - colGap * (halfCols - 1)) / (CGFloat)halfCols);

    NSMutableArray<UIView *> *widgets = [NSMutableArray array];
    NSMutableArray<UIView *> *icons = [NSMutableArray array];
    for (UIView *v in views) {
        if ([self isWidgetIconView:v standardWidth:stdWidth]) {
            [widgets addObject:v];
        } else {
            [icons addObject:v];
        }
    }

    // Left half: top 2 square widgets + 4x4 grid below (total 6 row units)
    CGFloat leftRowH = floor(contentH / 6.0);
    CGFloat widgetBandH = leftRowH * 2.0;

    for (NSUInteger i = 0; i < 2 && i < widgets.count; i++) {
        UIView *widget = widgets[i];
        CGFloat wx = leftPageX + (i * 2) * (cellW + colGap);
        CGFloat ww = cellW * 2.0 + colGap;
        CGPoint targetCenter = CGPointMake(round(wx + ww * 0.5), round(originY + widgetBandH * 0.5));
        if (fabs(widget.center.x - targetCenter.x) > 0.5 || fabs(widget.center.y - targetCenter.y) > 0.5) {
            widget.center = targetCenter;
        }
    }

    // Right half starts level with top of left widgets: 4 cols x 5 rows
    CGFloat rightRowH = floor(contentH / 5.0);

    NSUInteger idx = 0;
    // Left 4x4 (16 icons)
    CGFloat leftGridOriginY = (widgets.count > 0) ? (originY + widgetBandH) : originY;
    NSUInteger leftIconRows = (widgets.count > 0) ? 4 : 6;
    for (NSUInteger r = 0; r < leftIconRows && idx < icons.count; r++) {
        for (NSUInteger c = 0; c < halfCols && idx < icons.count; c++) {
            UIView *icon = icons[idx++];
            CGPoint targetCenter = CGPointMake(round(leftPageX + c * (cellW + colGap) + cellW * 0.5),
                                               round(leftGridOriginY + r * leftRowH + leftRowH * 0.5));
            if (fabs(icon.center.x - targetCenter.x) > 0.5 || fabs(icon.center.y - targetCenter.y) > 0.5) {
                icon.center = targetCenter;
            }
        }
    }

    // Right 4x5 (20 icons)
    for (NSUInteger r = 0; r < 5 && idx < icons.count; r++) {
        for (NSUInteger c = 0; c < halfCols && idx < icons.count; c++) {
            UIView *icon = icons[idx++];
            CGPoint targetCenter = CGPointMake(round(rightPageX + c * (cellW + colGap) + cellW * 0.5),
                                               round(originY + r * rightRowH + rightRowH * 0.5));
            if (fabs(icon.center.x - targetCenter.x) > 0.5 || fabs(icon.center.y - targetCenter.y) > 0.5) {
                icon.center = targetCenter;
            }
        }
    }
}

#pragma mark - Rotation Animation

- (void)animateRotationForRootFolderView:(UIView *)rootFolderView
                                  toSize:(CGSize)size
                             coordinator:(id<UIViewControllerTransitionCoordinator>)coordinator {
    void (^applyLayoutChanges)(void) = ^{
        [[DuoCornerStatusManager shared] updateRotationForSize:size];
        [[DuoVerticalDockManager shared] applyPreferencesToActiveViews];

        if (rootFolderView) {
            if ([rootFolderView respondsToSelector:@selector(layoutDockView)]) {
                @try { [(SBRootFolderView *)rootFolderView layoutDockView]; } @catch (__unused NSException *e) {}
            }
            if ([rootFolderView respondsToSelector:@selector(currentIconListView)]) {
                @try {
                    UIView *list = [(SBRootFolderView *)rootFolderView currentIconListView];
                    if (list) {
                        [self enforceColumnAlignedLayoutOnListView:list];
                    }
                } @catch (__unused NSException *e) {}
            }
            [rootFolderView layoutIfNeeded];
        }
    };

    if (coordinator) {
        [coordinator animateAlongsideTransition:^(__unused id<UIViewControllerTransitionCoordinatorContext> ctx) {
            UIViewPropertyAnimator *animator = [[UIViewPropertyAnimator alloc] initWithDuration:0.42 dampingRatio:0.86 animations:applyLayoutChanges];
            [animator startAnimation];
        } completion:^(__unused id<UIViewControllerTransitionCoordinatorContext> ctx) {
            applyLayoutChanges();
        }];
    } else {
        UIViewPropertyAnimator *animator = [[UIViewPropertyAnimator alloc] initWithDuration:0.42 dampingRatio:0.86 animations:applyLayoutChanges];
        [animator startAnimation];
    }
}

@end
