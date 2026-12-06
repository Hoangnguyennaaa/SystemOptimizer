#import <UIKit/UIKit.h>

@class DuoGlassView;

@interface DuoSearchButton : UIControl

@property (nonatomic, strong, readonly) DuoGlassView *glassBackground;
@property (nonatomic, strong, readonly) UIImageView *iconImageView;

- (void)syncWithPreferences;

@end

@interface DuoVerticalDockManager : NSObject

+ (instancetype)shared;

@property (nonatomic, assign, readonly) BOOL isApplyingDock;

- (CGRect)verticalDockFrameForContainerBounds:(CGRect)containerBounds;
- (void)applyVerticalDockToClassicDockView:(UIView *)dockView;
- (void)applyVerticalDockToFloatingDockView:(UIView *)floatingDockView;
- (void)layoutIconsVerticallyInDockListView:(UIView *)iconListView;
- (void)restoreOriginalDockIfNeeded:(UIView *)dockView;
- (void)updateSearchButtonInRootFolderView:(UIView *)rootFolderView;
- (void)triggerSpotlightSearch;
- (void)applyPreferencesToActiveViews;

@end
