#import <UIKit/UIKit.h>

#pragma mark - Status Bar Private Interfaces (iPadOS 16 - 18.6.2)

@interface STStatusBarDataEntry : NSObject
@property (nonatomic, readonly, getter=isEnabled) BOOL enabled;
@end

@interface STStatusBarDataIntegerEntry : STStatusBarDataEntry
@property (nonatomic, readonly) NSInteger displayValue;
@end

@interface STStatusBarDataBatteryEntry : STStatusBarDataEntry
@property (nonatomic, readonly) NSInteger capacity;
@property (nonatomic, readonly) NSInteger state;
@property (nonatomic, readonly) BOOL saverModeActive;
@end

@interface STStatusBarData : NSObject
@property (nonatomic, readonly) STStatusBarDataBatteryEntry *mainBatteryEntry;
@property (nonatomic, readonly) STStatusBarDataIntegerEntry *wifiEntry;
@property (nonatomic, readonly) STStatusBarDataIntegerEntry *cellularEntry;
@end

@interface STUIStatusBar : UIView
@property (nonatomic, retain) UIView *foregroundView;
@property (nonatomic, retain) UIColor *foregroundColor;
@property (nonatomic, readonly) STStatusBarData *currentData;
@property (nonatomic, readonly) STStatusBarData *currentAggregatedData;
- (void)setForegroundColor:(UIColor *)color;
@end

@interface _UIStatusBar : UIView
@property (nonatomic, retain) UIView *foregroundView;
@property (nonatomic, retain) UIColor *foregroundColor;
@property (nonatomic, readonly) id currentData;
@property (nonatomic, readonly) id currentAggregatedData;
@end

@interface UIStatusBar_Modern : UIView
@property (nonatomic, readonly) _UIStatusBar *statusBar;
@end

@interface STUIStatusBarIndicatorAirplaneModeItem : NSObject
- (id)imageForUpdate:(id)update;
- (NSString *)systemImageNameForUpdate:(id)update;
@end

#pragma mark - SpringBoard Home Screen, Dock & Icons

@interface SBIcon : NSObject
- (NSString *)applicationBundleID;
- (NSString *)leafIdentifier;
- (BOOL)isWidgetIcon;
- (BOOL)isFolderIcon;
- (NSString *)gridSizeClass;
@end

@interface SBIconView : UIView
@property (nonatomic, strong) SBIcon *icon;
@property (nonatomic, copy) NSString *location;
@property (nonatomic, assign, getter=isLabelHidden) BOOL labelHidden;
@property (nonatomic, assign) CGFloat iconContentScale;
@property (nonatomic, assign, getter=isDragging) BOOL dragging;
- (void)setLabelHidden:(BOOL)hidden;
- (id)effectiveIconImageView;
@end

@interface SBIconListGridLayoutConfiguration : NSObject
@property (nonatomic, assign) NSUInteger numberOfPortraitColumns;
@property (nonatomic, assign) NSUInteger numberOfPortraitRows;
@property (nonatomic, assign) NSUInteger numberOfLandscapeColumns;
@property (nonatomic, assign) NSUInteger numberOfLandscapeRows;
@property (nonatomic, assign) UIEdgeInsets portraitLayoutInsets;
@property (nonatomic, assign) UIEdgeInsets landscapeLayoutInsets;
@end

@interface SBIconListModel : NSObject
@property (nonatomic, assign) NSUInteger maxNumberOfIcons;
- (NSArray *)icons;
@end

@interface SBIconListView : UIView
@property (nonatomic, copy) NSString *iconLocation;
@property (nonatomic, assign, getter=isDock) BOOL dock;
@property (nonatomic, readonly) SBIconListModel *model;
@property (nonatomic, readonly) NSArray<SBIconView *> *icons;
- (NSUInteger)maximumIconCount;
- (NSUInteger)iconColumnsForCurrentOrientation;
- (NSUInteger)iconRowsForCurrentOrientation;
- (UIEdgeInsets)layoutInsetsForOrientation:(NSInteger)orientation;
- (void)layoutIconsNow;
@end

@interface SBDockIconListView : SBIconListView
@end

@interface SBDockView : UIView
@property (nonatomic, readonly) SBIconListView *dockListView;
@property (nonatomic, strong) UIView *backgroundView;
- (SBIconListView *)dockIconListView;
- (void)setBackgroundAlpha:(CGFloat)alpha;
@end

@interface SBFloatingDockView : UIView
@property (nonatomic, strong) UIView *mainPlatterView;
@property (nonatomic, strong) UIView *dividerView;
@property (nonatomic, strong) SBIconListView *userIconListView;
@property (nonatomic, strong) SBIconListView *recentIconListView;
@property (nonatomic, assign) CGFloat maximumDockContinuousCornerRadius;
- (void)layoutUserIcons;
@end

@interface SBFloatingDockViewController : UIViewController
@property (nonatomic, readonly) SBFloatingDockView *dockView;
@end

@interface SBRootFolderView : UIView
@property (nonatomic, readonly) SBDockView *dockView;
@property (nonatomic, readonly) SBIconListView *currentIconListView;
@property (nonatomic, readonly) UIView *pageControl;
- (CGRect)_frameForDockView;
- (void)layoutDockView;
@end

@interface SBRootFolderController : UIViewController
@property (nonatomic, readonly) SBRootFolderView *rootFolderView;
@end

@interface SBHIconModel : NSObject
- (NSUInteger)maxColumnCountForListInRootFolderWithInterfaceOrientation:(NSInteger)orientation;
- (NSUInteger)maxRowCountForListInRootFolderWithInterfaceOrientation:(NSInteger)orientation;
@end

@interface SBHIconManager : NSObject
- (void)presentSpotlightFromSource:(NSUInteger)source animated:(BOOL)animated completion:(void (^)(void))completion;
- (void)toggleSpotlight;
@end

@interface SBIconController : UIViewController
+ (instancetype)sharedInstance;
@property (nonatomic, readonly) SBRootFolderController *_rootFolderController;
@property (nonatomic, readonly) SBRootFolderView *_rootFolderView;
@property (nonatomic, readonly) SBHIconManager *iconManager;
@property (nonatomic, readonly) SBFloatingDockViewController *floatingDockViewController;
- (void)relayout;
- (void)presentSpotlightFromSource:(NSUInteger)source animated:(BOOL)animated completion:(void (^)(void))completion;
@end

@interface SBApplication : NSObject
- (NSString *)bundleIdentifier;
- (NSString *)displayName;
@end

@interface SpringBoard : UIApplication
- (SBApplication *)_accessibilityFrontMostApplication;
@end

#pragma mark - System Services (Wi-Fi & Low Power Mode)

@interface SBWiFiManager : NSObject
+ (instancetype)sharedInstance;
- (NSString *)currentNetworkName;
- (BOOL)isPowered;
- (BOOL)isAssociated;
@end

@interface _CDBatterySaver : NSObject
+ (instancetype)batterySaver;
- (NSInteger)getPowerMode;
- (BOOL)setPowerMode:(NSInteger)mode fromSource:(NSString *)source;
- (void)setPowerMode:(NSInteger)mode withCompletion:(void (^)(BOOL success, NSError *error))completion;
@end
