#import <UIKit/UIKit.h>

@class DuoBatteryNetworkRing;

@interface DuoCornerStatusView : UIView

@property (nonatomic, strong, readonly) UILabel *clockLabel;
@property (nonatomic, strong, readonly) DuoBatteryNetworkRing *batteryRing;
@property (nonatomic, assign) BOOL compactInAppMode;

- (void)refreshTime;
- (void)applyPreferences;
- (void)updateClockTint:(UIColor *)tintColor;

@end

@interface DuoCornerStatusManager : NSObject

+ (instancetype)shared;

@property (nonatomic, strong, readonly) DuoCornerStatusView *cornerStatusView;
@property (nonatomic, assign) BOOL airplaneModeActive;

- (void)scheduleDeferredInstall;
- (void)ensureInstalled;
- (void)updateVisibilityAndScaleForContext;
- (void)updateStatusFromData:(id)statusData;
- (void)processSystemStatusBar:(UIView *)statusBar
                foregroundView:(UIView *)foregroundView
                          data:(id)statusData;
- (void)updateRotationForSize:(CGSize)size;

@end
