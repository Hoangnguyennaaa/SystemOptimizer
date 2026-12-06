#import "DuoPadRootListController.h"
#import <spawn.h>
#import <notify.h>
#import <unistd.h>

#define kDuoPadPrefsDomain        @"com.hoangnguyen.duopad"
#define kDuoPadPrefsRootlessPath  @"/var/jb/var/mobile/Library/Preferences/com.hoangnguyen.duopad.plist"
#define kDuoPadPrefsRootfulPath   @"/var/mobile/Library/Preferences/com.hoangnguyen.duopad.plist"
#define kDuoPadPrefsChangedNotif  "com.hoangnguyen.duopad/prefsChanged"
#define kDuoPadRespringNotif      "com.hoangnguyen.duopad/respring"
#define kDuoPadResetNotif         "com.hoangnguyen.duopad/reset"

@implementation DuoPadRootListController

- (NSArray *)specifiers {
    if (!_specifiers) {
        _specifiers = [self loadSpecifiersFromPlistName:@"Root" target:self];
    }
    return _specifiers;
}

- (void)viewDidLoad {
    [super viewDidLoad];
    self.title = @"DuoPad";

    UIBarButtonItem *respringItem = [[UIBarButtonItem alloc] initWithTitle:@"Respring"
                                                                     style:UIBarButtonItemStyleDone
                                                                    target:self
                                                                    action:@selector(respringPrompt:)];
    respringItem.tintColor = [UIColor systemRedColor];
    self.navigationItem.rightBarButtonItem = respringItem;
}

- (id)readPreferenceValue:(PSSpecifier *)specifier {
    NSString *key = [specifier propertyForKey:@"key"];
    if (!key) {
        return [specifier propertyForKey:@"default"];
    }

    CFStringRef appID = (__bridge CFStringRef)kDuoPadPrefsDomain;
    CFPreferencesAppSynchronize(appID);
    CFPropertyListRef val = CFPreferencesCopyAppValue((__bridge CFStringRef)key, appID);
    if (val) {
        return (__bridge_transfer id)val;
    }

    NSDictionary *dict = [NSDictionary dictionaryWithContentsOfFile:kDuoPadPrefsRootlessPath];
    if (!dict) {
        dict = [NSDictionary dictionaryWithContentsOfFile:kDuoPadPrefsRootfulPath];
    }
    if (dict && dict[key] != nil) {
        return dict[key];
    }
    return [specifier propertyForKey:@"default"];
}

- (void)setPreferenceValue:(id)value specifier:(PSSpecifier *)specifier {
    NSString *key = [specifier propertyForKey:@"key"];
    if (!key || !value) return;

    CFStringRef appID = (__bridge CFStringRef)kDuoPadPrefsDomain;
    CFPreferencesSetAppValue((__bridge CFStringRef)key, (__bridge CFPropertyListRef)value, appID);
    CFPreferencesAppSynchronize(appID);

    NSString *dir = [kDuoPadPrefsRootlessPath stringByDeletingLastPathComponent];
    if (![[NSFileManager defaultManager] fileExistsAtPath:dir]) {
        [[NSFileManager defaultManager] createDirectoryAtPath:dir
                                  withIntermediateDirectories:YES
                                                   attributes:nil
                                                        error:nil];
    }

    NSMutableDictionary *settings = [NSMutableDictionary dictionaryWithContentsOfFile:kDuoPadPrefsRootlessPath] ?: [NSMutableDictionary dictionary];
    settings[key] = value;
    [settings writeToFile:kDuoPadPrefsRootlessPath atomically:YES];

    if ([[NSFileManager defaultManager] fileExistsAtPath:kDuoPadPrefsRootfulPath]) {
        [settings writeToFile:kDuoPadPrefsRootfulPath atomically:YES];
    }

    CFNotificationCenterPostNotification(CFNotificationCenterGetDarwinNotifyCenter(),
                                         CFSTR(kDuoPadPrefsChangedNotif),
                                         NULL,
                                         NULL,
                                         YES);
    notify_post(kDuoPadPrefsChangedNotif);
}

- (void)performRespring {
    CFNotificationCenterPostNotification(CFNotificationCenterGetDarwinNotifyCenter(),
                                         CFSTR(kDuoPadRespringNotif),
                                         NULL,
                                         NULL,
                                         YES);
    notify_post(kDuoPadRespringNotif);

    pid_t pid = 0;
    const char *argsRootless[] = { "/var/jb/usr/bin/sbreload", NULL };
    if (access("/var/jb/usr/bin/sbreload", X_OK) == 0) {
        posix_spawn(&pid, "/var/jb/usr/bin/sbreload", NULL, NULL, (char *const *)argsRootless, NULL);
        return;
    }

    const char *argsSys[] = { "/usr/bin/sbreload", NULL };
    if (access("/usr/bin/sbreload", X_OK) == 0) {
        posix_spawn(&pid, "/usr/bin/sbreload", NULL, NULL, (char *const *)argsSys, NULL);
        return;
    }

    const char *argsKill[] = { "/var/jb/usr/bin/killall", "-9", "SpringBoard", NULL };
    if (access("/var/jb/usr/bin/killall", X_OK) == 0) {
        posix_spawn(&pid, "/var/jb/usr/bin/killall", NULL, NULL, (char *const *)argsKill, NULL);
    }
}

- (void)respringPrompt:(id)sender {
    UIAlertController *alert = [UIAlertController alertControllerWithTitle:@"DuoPad"
                                                                   message:@"Khởi động lại SpringBoard (Respring) để áp dụng toàn bộ thay đổi bố cục?"
                                                            preferredStyle:UIAlertControllerStyleActionSheet];

    UIAlertAction *respringAction = [UIAlertAction actionWithTitle:@"Respring ngay"
                                                             style:UIAlertActionStyleDestructive
                                                           handler:^(__unused UIAlertAction *action) {
        [self performRespring];
    }];
    UIAlertAction *cancelAction = [UIAlertAction actionWithTitle:@"Huỷ"
                                                           style:UIAlertActionStyleCancel
                                                         handler:nil];

    [alert addAction:respringAction];
    [alert addAction:cancelAction];

    UIPopoverPresentationController *popover = alert.popoverPresentationController;
    if (popover) {
        if ([sender isKindOfClass:[UIBarButtonItem class]]) {
            popover.barButtonItem = (UIBarButtonItem *)sender;
        } else if ([sender isKindOfClass:[UIView class]]) {
            popover.sourceView = (UIView *)sender;
            popover.sourceRect = ((UIView *)sender).bounds;
        } else {
            popover.sourceView = self.view;
            popover.sourceRect = CGRectMake(CGRectGetMidX(self.view.bounds), CGRectGetMidY(self.view.bounds), 1.0, 1.0);
        }
    }

    [self presentViewController:alert animated:YES completion:nil];
}

- (void)resetToDefaults:(id)sender {
    UIAlertController *alert = [UIAlertController alertControllerWithTitle:@"Khôi phục mặc định"
                                                                   message:@"Đặt lại toàn bộ thiết lập DuoPad về mặc định?"
                                                            preferredStyle:UIAlertControllerStyleAlert];

    UIAlertAction *okAction = [UIAlertAction actionWithTitle:@"Đặt lại"
                                                       style:UIAlertActionStyleDestructive
                                                     handler:^(__unused UIAlertAction *action) {
        CFStringRef appID = (__bridge CFStringRef)kDuoPadPrefsDomain;
        NSArray<NSString *> *keys = @[
            @"enabled", @"statusBarEnabled", @"statusBarMode",
            @"landscapeSplitEnabled", @"dockSide", @"dockIconCount",
            @"glassOpacity", @"showSearchButton", @"hideDockLabels"
        ];
        for (NSString *k in keys) {
            CFPreferencesSetAppValue((__bridge CFStringRef)k, NULL, appID);
        }
        CFPreferencesAppSynchronize(appID);

        [[NSFileManager defaultManager] removeItemAtPath:kDuoPadPrefsRootlessPath error:nil];
        [[NSFileManager defaultManager] removeItemAtPath:kDuoPadPrefsRootfulPath error:nil];

        CFNotificationCenterPostNotification(CFNotificationCenterGetDarwinNotifyCenter(),
                                             CFSTR(kDuoPadPrefsChangedNotif),
                                             NULL,
                                             NULL,
                                             YES);
        notify_post(kDuoPadResetNotif);
        [self reloadSpecifiers];
    }];

    UIAlertAction *cancelAction = [UIAlertAction actionWithTitle:@"Huỷ"
                                                           style:UIAlertActionStyleCancel
                                                         handler:nil];

    [alert addAction:okAction];
    [alert addAction:cancelAction];
    [self presentViewController:alert animated:YES completion:nil];
}

@end
