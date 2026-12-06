#import <UIKit/UIKit.h>

@interface DuoGlassView : UIView

@property (nonatomic, assign) CGFloat cornerRadius;
@property (nonatomic, assign) CGFloat glassOpacity;
@property (nonatomic, assign) CGFloat borderWidth;
@property (nonatomic, assign) BOOL showsShadow;
@property (nonatomic, strong, readonly) UIView *contentView;

- (instancetype)initWithCornerRadius:(CGFloat)cornerRadius;
- (void)updateAppearance;

@end
