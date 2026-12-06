#import <UIKit/UIKit.h>

@class DuoGlassView;

@interface DuoSearchButton : UIControl

@property (nonatomic, strong, readonly) DuoGlassView *glassBackground;
@property (nonatomic, strong, readonly) UIImageView *iconImageView;

- (void)syncWithPreferences;

@end

@interface DuoVerticalDockManager : NSObject

+ (instancetype)shared;

- (CGRect)verticalDockFrameForContainerBounds:(CGRect)containerBounds;
- (void)applyVerticalDockToClassicDockView:(UIView *)dockView;
- (void)applyVerticalDockToFloatingDockView:(UIView *)floatingDockView;
- (void)restoreOriginalDockIfNeeded:(UIView *)dockView;
- (void)updateSearchButtonInRootFolderView:(UIView *)rootFolderView;
- (void)triggerSpotlightSearch;
- (void)applyPreferencesToActiveViews;

@end
