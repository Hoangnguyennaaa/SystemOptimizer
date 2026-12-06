#import <UIKit/UIKit.h>

typedef NS_ENUM(NSInteger, DuoNetworkIconState) {
    DuoNetworkIconStateDisconnected = 0,
    DuoNetworkIconStateWiFi,
    DuoNetworkIconStateCellular,
    DuoNetworkIconStateAirplane
};

@interface DuoBatteryNetworkRing : UIControl

@property (nonatomic, assign, readonly) CGFloat batteryLevel;          // 0.0 .. 1.0
@property (nonatomic, assign, readonly) BOOL charging;
@property (nonatomic, assign, readonly) BOOL lowPowerMode;
@property (nonatomic, assign, readonly) DuoNetworkIconState networkState;
@property (nonatomic, copy) void (^onTapBlock)(DuoBatteryNetworkRing *ring);

- (void)refreshBatteryAndPowerStateAnimated:(BOOL)animated;
- (void)applyStatusBarBatteryCapacity:(NSInteger)capacity
                                state:(NSInteger)state
                        saverModeActive:(BOOL)saverMode;
- (void)setAirplaneModeOverride:(BOOL)airplaneMode;
- (void)setGlassOpacity:(CGFloat)opacity;
- (NSString *)currentNetworkDisplayName;

@end
