#import "DuoPadPrefsManager.h"
#import <UIKit/UIKit.h>
#import <spawn.h>
#import <unistd.h>

NSString * const DuoPadPreferencesChangedNotification = @"DuoPadPreferencesChangedNotification";

static void DuoPadPrefsChangedCallback(CFNotificationCenterRef center,
                                       void *observer,
                                       CFStringRef name,
                                       const void *object,
                                       CFDictionaryRef userInfo) {
    DuoPadPrefsManager *mgr = [DuoPadPrefsManager shared];
    [mgr reloadPreferences];
    dispatch_async(dispatch_get_main_queue(), ^{
        [[NSNotificationCenter defaultCenter] postNotificationName:DuoPadPreferencesChangedNotification object:mgr];
    });
}

static void DuoPadRespringCallback(CFNotificationCenterRef center,
                                   void *observer,
                                   CFStringRef name,
                                   const void *object,
                                   CFDictionaryRef userInfo) {
    dispatch_async(dispatch_get_main_queue(), ^{
        [DuoPadPrefsManager triggerRespring];
    });
}

static void DuoPadResetCallback(CFNotificationCenterRef center,
                                void *observer,
                                CFStringRef name,
                                const void *object,
                                CFDictionaryRef userInfo) {
    DuoPadPrefsManager *mgr = [DuoPadPrefsManager shared];
    [mgr resetToDefaults];
    dispatch_async(dispatch_get_main_queue(), ^{
        [[NSNotificationCenter defaultCenter] postNotificationName:DuoPadPreferencesChangedNotification object:mgr];
    });
}

@implementation DuoPadPrefsManager

+ (instancetype)shared {
    static DuoPadPrefsManager *instance = nil;
    static dispatch_once_t onceToken;
    dispatch_once(&onceToken, ^{
        instance = [[DuoPadPrefsManager alloc] init];
    });
    return instance;
}

- (instancetype)init {
    self = [super init];
    if (self) {
        [self reloadPreferences];
        CFNotificationCenterRef darwin = CFNotificationCenterGetDarwinNotifyCenter();
        CFNotificationCenterAddObserver(darwin,
                                        (__bridge const void *)self,
                                        DuoPadPrefsChangedCallback,
                                        CFSTR(kDuoPadDarwinPrefsChanged),
                                        NULL,
                                        CFNotificationSuspensionBehaviorDeliverImmediately);
        CFNotificationCenterAddObserver(darwin,
                                        (__bridge const void *)self,
                                        DuoPadRespringCallback,
                                        CFSTR(kDuoPadDarwinRespring),
                                        NULL,
                                        CFNotificationSuspensionBehaviorDeliverImmediately);
        CFNotificationCenterAddObserver(darwin,
                                        (__bridge const void *)self,
                                        DuoPadResetCallback,
                                        CFSTR(kDuoPadDarwinReset),
                                        NULL,
                                        CFNotificationSuspensionBehaviorDeliverImmediately);
    }
    return self;
}

- (id)readValueForKey:(NSString *)key defaultValue:(id)defaultValue fallbackDict:(NSDictionary *)dict {
    CFStringRef appID = (__bridge CFStringRef)kDuoPadSuiteName;
    CFPropertyListRef value = CFPreferencesCopyAppValue((__bridge CFStringRef)key, appID);
    if (value) {
        return (__bridge_transfer id)value;
    }

    if (dict && dict[key] != nil) {
        return dict[key];
    }
    return defaultValue;
}

- (void)reloadPreferences {
    CFPreferencesAppSynchronize((__bridge CFStringRef)kDuoPadSuiteName);
    NSDictionary *dict = [NSDictionary dictionaryWithContentsOfFile:kDuoPadPrefsRootlessPath];
    if (!dict) {
        dict = [NSDictionary dictionaryWithContentsOfFile:kDuoPadPrefsRootfulPath];
    }

    _enabled = [[self readValueForKey:@"enabled" defaultValue:@YES fallbackDict:dict] boolValue];
    _statusBarEnabled = [[self readValueForKey:@"statusBarEnabled" defaultValue:@YES fallbackDict:dict] boolValue];

    NSInteger sbMode = [[self readValueForKey:@"statusBarMode" defaultValue:@(DuoPadStatusBarModeHomeOnly) fallbackDict:dict] integerValue];
    _statusBarMode = (sbMode == DuoPadStatusBarModeSystemWide) ? DuoPadStatusBarModeSystemWide : DuoPadStatusBarModeHomeOnly;

    _landscapeSplitEnabled = [[self readValueForKey:@"landscapeSplitEnabled" defaultValue:@YES fallbackDict:dict] boolValue];

    NSInteger side = [[self readValueForKey:@"dockSide" defaultValue:@(DuoPadDockSideRight) fallbackDict:dict] integerValue];
    _dockSide = (side == DuoPadDockSideLeft) ? DuoPadDockSideLeft : DuoPadDockSideRight;

    NSInteger iconCount = [[self readValueForKey:@"dockIconCount" defaultValue:@4 fallbackDict:dict] integerValue];
    if (iconCount < 4) iconCount = 4;
    if (iconCount > 5) iconCount = 5;
    _dockIconCount = iconCount;

    CGFloat opacity = (CGFloat)[[self readValueForKey:@"glassOpacity" defaultValue:@(0.85) fallbackDict:dict] doubleValue];
    if (opacity < 0.25) opacity = 0.25;
    if (opacity > 1.00) opacity = 1.00;
    _glassOpacity = opacity;

    _showSearchButton = [[self readValueForKey:@"showSearchButton" defaultValue:@YES fallbackDict:dict] boolValue];
    _hideDockLabels = [[self readValueForKey:@"hideDockLabels" defaultValue:@YES fallbackDict:dict] boolValue];
}

- (void)resetToDefaults {
    CFStringRef appID = (__bridge CFStringRef)kDuoPadSuiteName;
    NSArray<NSString *> *keys = @[
        @"enabled", @"statusBarEnabled", @"statusBarMode",
        @"landscapeSplitEnabled", @"dockSide", @"dockIconCount",
        @"glassOpacity", @"showSearchButton", @"hideDockLabels"
    ];
    for (NSString *key in keys) {
        CFPreferencesSetAppValue((__bridge CFStringRef)key, NULL, appID);
    }
    CFPreferencesAppSynchronize(appID);
    [[NSFileManager defaultManager] removeItemAtPath:kDuoPadPrefsRootlessPath error:nil];
    [[NSFileManager defaultManager] removeItemAtPath:kDuoPadPrefsRootfulPath error:nil];
    [self reloadPreferences];
}

+ (void)triggerRespring {
    pid_t pid = 0;
    const char *rootlessSbreload[] = { "/var/jb/usr/bin/sbreload", NULL };
    if (access("/var/jb/usr/bin/sbreload", X_OK) == 0) {
        if (posix_spawn(&pid, "/var/jb/usr/bin/sbreload", NULL, NULL, (char *const *)rootlessSbreload, NULL) == 0) {
            return;
        }
    }

    const char *systemSbreload[] = { "/usr/bin/sbreload", NULL };
    if (access("/usr/bin/sbreload", X_OK) == 0) {
        if (posix_spawn(&pid, "/usr/bin/sbreload", NULL, NULL, (char *const *)systemSbreload, NULL) == 0) {
            return;
        }
    }

    const char *rootlessKillall[] = { "/var/jb/usr/bin/killall", "-9", "SpringBoard", NULL };
    if (access("/var/jb/usr/bin/killall", X_OK) == 0) {
        posix_spawn(&pid, "/var/jb/usr/bin/killall", NULL, NULL, (char *const *)rootlessKillall, NULL);
        return;
    }

    const char *systemKillall[] = { "/usr/bin/killall", "-9", "SpringBoard", NULL };
    posix_spawn(&pid, "/usr/bin/killall", NULL, NULL, (char *const *)systemKillall, NULL);
}

@end
