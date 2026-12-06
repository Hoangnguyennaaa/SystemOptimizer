#import <Foundation/Foundation.h>
#import <CoreGraphics/CoreGraphics.h>

FOUNDATION_EXTERN NSString * const DuoPadPreferencesChangedNotification;

#define kDuoPadSuiteName @"com.hoangnguyen.duopad"
#define kDuoPadPrefsRootlessPath @"/var/jb/var/mobile/Library/Preferences/com.hoangnguyen.duopad.plist"
#define kDuoPadPrefsRootfulPath  @"/var/mobile/Library/Preferences/com.hoangnguyen.duopad.plist"
#define kDuoPadDarwinPrefsChanged "com.hoangnguyen.duopad/prefsChanged"
#define kDuoPadDarwinRespring     "com.hoangnguyen.duopad/respring"
#define kDuoPadDarwinReset        "com.hoangnguyen.duopad/reset"

typedef NS_ENUM(NSInteger, DuoPadStatusBarMode) {
    DuoPadStatusBarModeHomeOnly = 0,
    DuoPadStatusBarModeSystemWide = 1
};

typedef NS_ENUM(NSInteger, DuoPadDockSide) {
    DuoPadDockSideLeft = 0,
    DuoPadDockSideRight = 1
};

@interface DuoPadPrefsManager : NSObject

+ (instancetype)shared;

@property (nonatomic, assign, readonly) BOOL enabled;
@property (nonatomic, assign, readonly) BOOL statusBarEnabled;
@property (nonatomic, assign, readonly) DuoPadStatusBarMode statusBarMode;
@property (nonatomic, assign, readonly) BOOL landscapeSplitEnabled;
@property (nonatomic, assign, readonly) DuoPadDockSide dockSide;
@property (nonatomic, assign, readonly) NSInteger dockIconCount; // 4 or 5
@property (nonatomic, assign, readonly) CGFloat glassOpacity;     // 0.25 .. 1.00
@property (nonatomic, assign, readonly) BOOL showSearchButton;
@property (nonatomic, assign, readonly) BOOL hideDockLabels;

- (void)reloadPreferences;
- (void)resetToDefaults;
+ (void)triggerRespring;

@end
