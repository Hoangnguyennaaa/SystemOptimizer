#import "DuoGlassView.h"
#import <QuartzCore/QuartzCore.h>

@interface DuoGlassView () {
    CGRect _lastLayoutBounds;
    CGFloat _lastAppliedCornerRadius;
    CGFloat _lastAppliedBorderWidth;
    BOOL _lastAppliedShadow;
}
@property (nonatomic, strong) UIView *clipContainer;
@property (nonatomic, strong) UIVisualEffectView *blurView;
@property (nonatomic, strong) UIView *specularTintView;
@property (nonatomic, strong) CAGradientLayer *borderGradientLayer;
@property (nonatomic, strong) CAShapeLayer *borderMaskLayer;
@end

@implementation DuoGlassView

- (instancetype)initWithFrame:(CGRect)frame {
    self = [super initWithFrame:frame];
    if (self) {
        [self commonInitWithCornerRadius:24.0];
    }
    return self;
}

- (instancetype)initWithCornerRadius:(CGFloat)cornerRadius {
    self = [super initWithFrame:CGRectZero];
    if (self) {
        [self commonInitWithCornerRadius:cornerRadius];
    }
    return self;
}

- (void)commonInitWithCornerRadius:(CGFloat)cornerRadius {
    _cornerRadius = cornerRadius;
    _glassOpacity = 0.85;
    _borderWidth = 1.0;
    _showsShadow = YES;
    _lastLayoutBounds = CGRectNull;
    _lastAppliedCornerRadius = -1.0;
    _lastAppliedBorderWidth = -1.0;
    _lastAppliedShadow = NO;

    self.backgroundColor = [UIColor clearColor];
    self.clipsToBounds = NO;

    _clipContainer = [[UIView alloc] initWithFrame:self.bounds];
    _clipContainer.autoresizingMask = UIViewAutoresizingFlexibleWidth | UIViewAutoresizingFlexibleHeight;
    _clipContainer.clipsToBounds = YES;
    _clipContainer.layer.cornerRadius = _cornerRadius;
    _clipContainer.layer.cornerCurve = kCACornerCurveContinuous;
    [self addSubview:_clipContainer];

    UIBlurEffect *blur = [UIBlurEffect effectWithStyle:UIBlurEffectStyleSystemUltraThinMaterialDark];
    _blurView = [[UIVisualEffectView alloc] initWithEffect:blur];
    _blurView.frame = _clipContainer.bounds;
    _blurView.autoresizingMask = UIViewAutoresizingFlexibleWidth | UIViewAutoresizingFlexibleHeight;
    [_clipContainer addSubview:_blurView];

    _specularTintView = [[UIView alloc] initWithFrame:_clipContainer.bounds];
    _specularTintView.autoresizingMask = UIViewAutoresizingFlexibleWidth | UIViewAutoresizingFlexibleHeight;
    _specularTintView.backgroundColor = [UIColor colorWithWhite:1.0 alpha:0.06];
    _specularTintView.userInteractionEnabled = NO;
    [_clipContainer addSubview:_specularTintView];

    _borderGradientLayer = [CAGradientLayer layer];
    _borderGradientLayer.startPoint = CGPointMake(0.0, 0.0);
    _borderGradientLayer.endPoint = CGPointMake(1.0, 1.0);
    _borderGradientLayer.colors = @[
        (__bridge id)[UIColor colorWithWhite:1.0 alpha:0.55].CGColor,
        (__bridge id)[UIColor colorWithWhite:1.0 alpha:0.12].CGColor,
        (__bridge id)[UIColor colorWithWhite:1.0 alpha:0.35].CGColor
    ];
    _borderGradientLayer.locations = @[@0.0, @0.48, @1.0];

    _borderMaskLayer = [CAShapeLayer layer];
    _borderMaskLayer.fillColor = [UIColor clearColor].CGColor;
    _borderMaskLayer.strokeColor = [UIColor whiteColor].CGColor;
    _borderMaskLayer.lineWidth = _borderWidth;
    _borderGradientLayer.mask = _borderMaskLayer;

    [_clipContainer.layer addSublayer:_borderGradientLayer];

    [self updateAppearance];
}

- (UIView *)contentView {
    return _blurView.contentView;
}

- (void)setCornerRadius:(CGFloat)cornerRadius {
    if (fabs(_cornerRadius - cornerRadius) < 0.01) return;
    _cornerRadius = cornerRadius;
    _clipContainer.layer.cornerRadius = cornerRadius;
    [self setNeedsLayout];
}

- (void)setGlassOpacity:(CGFloat)glassOpacity {
    CGFloat clamped = MAX(0.10, MIN(1.0, glassOpacity));
    if (fabs(_glassOpacity - clamped) < 0.005) return;
    _glassOpacity = clamped;
    [self updateAppearance];
}

- (void)setBorderWidth:(CGFloat)borderWidth {
    CGFloat clamped = MAX(0.0, borderWidth);
    if (fabs(_borderWidth - clamped) < 0.01) return;
    _borderWidth = clamped;
    _borderMaskLayer.lineWidth = _borderWidth;
    [self setNeedsLayout];
}

- (void)setShowsShadow:(BOOL)showsShadow {
    if (_showsShadow == showsShadow) return;
    _showsShadow = showsShadow;
    [self updateAppearance];
}

- (void)updateAppearance {
    _blurView.alpha = _glassOpacity;
    _specularTintView.alpha = _glassOpacity;
    _borderGradientLayer.opacity = (float)MAX(0.35, _glassOpacity);

    if (_showsShadow) {
        self.layer.shadowColor = [UIColor blackColor].CGColor;
        self.layer.shadowOpacity = 0.28f;
        self.layer.shadowRadius = 14.0f;
        self.layer.shadowOffset = CGSizeMake(0.0, 6.0);
    } else {
        self.layer.shadowOpacity = 0.0f;
        self.layer.shadowRadius = 0.0f;
        self.layer.shadowPath = NULL;
    }
}

- (void)layoutSubviews {
    [super layoutSubviews];

    CGRect bounds = self.bounds;
    if (CGRectIsEmpty(bounds)) {
        return;
    }

    if (CGRectEqualToRect(bounds, _lastLayoutBounds) &&
        fabs(_cornerRadius - _lastAppliedCornerRadius) < 0.01 &&
        fabs(_borderWidth - _lastAppliedBorderWidth) < 0.01 &&
        _showsShadow == _lastAppliedShadow) {
        return;
    }

    _lastLayoutBounds = bounds;
    _lastAppliedCornerRadius = _cornerRadius;
    _lastAppliedBorderWidth = _borderWidth;
    _lastAppliedShadow = _showsShadow;

    _clipContainer.frame = bounds;
    _clipContainer.layer.cornerRadius = _cornerRadius;

    [CATransaction begin];
    [CATransaction setDisableActions:YES];
    _borderGradientLayer.frame = bounds;
    CGFloat inset = _borderWidth * 0.5;
    CGRect strokeRect = CGRectInset(bounds, inset, inset);
    CGFloat adjustedRadius = MAX(0.0, _cornerRadius - inset);
    UIBezierPath *ringPath = [UIBezierPath bezierPathWithRoundedRect:strokeRect cornerRadius:adjustedRadius];
    _borderMaskLayer.frame = bounds;
    _borderMaskLayer.path = ringPath.CGPath;
    [CATransaction commit];

    if (_showsShadow) {
        UIBezierPath *shadowPath = [UIBezierPath bezierPathWithRoundedRect:bounds cornerRadius:_cornerRadius];
        self.layer.shadowPath = shadowPath.CGPath;
    } else {
        self.layer.shadowPath = NULL;
    }
}

@end
