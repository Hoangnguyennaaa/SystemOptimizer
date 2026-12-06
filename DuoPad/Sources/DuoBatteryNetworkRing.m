#import "DuoBatteryNetworkRing.h"
#import "DuoPadHeaders.h"
#import "DuoPadPrefsManager.h"
#import <Network/Network.h>
#import <SystemConfiguration/CaptiveNetwork.h>
#import <QuartzCore/QuartzCore.h>
#import <objc/runtime.h>
#import <dlfcn.h>

typedef CFTypeRef (*DuoIOPSCopyPowerSourcesInfoFn)(void);
typedef CFArrayRef (*DuoIOPSCopyPowerSourcesListFn)(CFTypeRef blob);
typedef CFDictionaryRef (*DuoIOPSGetPowerSourceDescriptionFn)(CFTypeRef blob, CFTypeRef ps);
typedef CFRunLoopSourceRef (*DuoIOPSNotificationCreateRunLoopSourceFn)(void (*callback)(void *), void *context);

static DuoIOPSCopyPowerSourcesInfoFn pIOPSCopyPowerSourcesInfo = NULL;
static DuoIOPSCopyPowerSourcesListFn pIOPSCopyPowerSourcesList = NULL;
static DuoIOPSGetPowerSourceDescriptionFn pIOPSGetPowerSourceDescription = NULL;
static DuoIOPSNotificationCreateRunLoopSourceFn pIOPSNotificationCreateRunLoopSource = NULL;

static void DuoLoadIOKitSymbols(void) {
    static dispatch_once_t onceToken;
    dispatch_once(&onceToken, ^{
        void *handle = dlopen("/System/Library/Frameworks/IOKit.framework/IOKit", RTLD_LAZY);
        if (handle) {
            pIOPSCopyPowerSourcesInfo = (DuoIOPSCopyPowerSourcesInfoFn)dlsym(handle, "IOPSCopyPowerSourcesInfo");
            pIOPSCopyPowerSourcesList = (DuoIOPSCopyPowerSourcesListFn)dlsym(handle, "IOPSCopyPowerSourcesList");
            pIOPSGetPowerSourceDescription = (DuoIOPSGetPowerSourceDescriptionFn)dlsym(handle, "IOPSGetPowerSourceDescription");
            pIOPSNotificationCreateRunLoopSource = (DuoIOPSNotificationCreateRunLoopSourceFn)dlsym(handle, "IOPSNotificationCreateRunLoopSource");
        }
    });
}

static void DuoBatteryIOKitCallback(void *context) {
    DuoBatteryNetworkRing *ring = (__bridge DuoBatteryNetworkRing *)context;
    if (!ring) return;
    dispatch_async(dispatch_get_main_queue(), ^{
        [ring refreshBatteryAndPowerStateAnimated:YES];
    });
}

@interface DuoBatteryNetworkRing () {
    nw_path_monitor_t _pathMonitor;
    dispatch_queue_t _monitorQueue;
    CFRunLoopSourceRef _ioPowerSource;
    NSTimer *_pollTimer;
    BOOL _hasStatusBarDataBattery;
    BOOL _airplaneOverride;
    BOOL _lastPathSatisfied;
    BOOL _lastPathWiFi;
    BOOL _lastPathCellular;
}

@property (nonatomic, strong) UIVisualEffectView *glassCircleView;
@property (nonatomic, strong) CAShapeLayer *trackLayer;
@property (nonatomic, strong) CAShapeLayer *progressLayer;
@property (nonatomic, strong) UIImageView *networkIconView;

@property (nonatomic, assign, readwrite) CGFloat batteryLevel;
@property (nonatomic, assign, readwrite) BOOL charging;
@property (nonatomic, assign, readwrite) BOOL lowPowerMode;
@property (nonatomic, assign, readwrite) DuoNetworkIconState networkState;

@end

@implementation DuoBatteryNetworkRing

- (instancetype)initWithFrame:(CGRect)frame {
    CGRect initial = CGRectIsEmpty(frame) ? CGRectMake(0.0, 0.0, 44.0, 44.0) : frame;
    self = [super initWithFrame:initial];
    if (self) {
        _batteryLevel = 1.0;
        _charging = NO;
        _lowPowerMode = [NSProcessInfo processInfo].lowPowerModeEnabled;
        _networkState = DuoNetworkIconStateWiFi;
        _lastPathSatisfied = YES;
        _lastPathWiFi = YES;

        [self setupSubviewsAndLayers];
        [self startBatteryMonitoring];
        [self startNetworkMonitoring];

        [self addTarget:self action:@selector(handleTouchDown) forControlEvents:UIControlEventTouchDown];
        [self addTarget:self action:@selector(handleTouchUp) forControlEvents:UIControlEventTouchUpInside | UIControlEventTouchUpOutside | UIControlEventTouchCancel];
        [self addTarget:self action:@selector(handleTap) forControlEvents:UIControlEventTouchUpInside];
    }
    return self;
}

- (void)dealloc {
    [_pollTimer invalidate];
    _pollTimer = nil;

    if (_ioPowerSource) {
        CFRunLoopRemoveSource(CFRunLoopGetMain(), _ioPowerSource, kCFRunLoopDefaultMode);
        CFRelease(_ioPowerSource);
        _ioPowerSource = NULL;
    }

    if (_pathMonitor) {
        nw_path_monitor_cancel(_pathMonitor);
        _pathMonitor = nil;
    }

    [[NSNotificationCenter defaultCenter] removeObserver:self];
}

- (CGSize)intrinsicContentSize {
    return CGSizeMake(44.0, 44.0);
}

- (void)setupSubviewsAndLayers {
    self.backgroundColor = [UIColor clearColor];
    self.clipsToBounds = NO;

    UIBlurEffect *blur = [UIBlurEffect effectWithStyle:UIBlurEffectStyleSystemUltraThinMaterialDark];
    _glassCircleView = [[UIVisualEffectView alloc] initWithEffect:blur];
    _glassCircleView.frame = CGRectMake(4.0, 4.0, 36.0, 36.0);
    _glassCircleView.layer.cornerRadius = 18.0;
    _glassCircleView.layer.cornerCurve = kCACornerCurveContinuous;
    _glassCircleView.clipsToBounds = YES;
    _glassCircleView.userInteractionEnabled = NO;
    _glassCircleView.alpha = [DuoPadPrefsManager shared].glassOpacity;
    [self addSubview:_glassCircleView];

    UIView *subtleBorder = [[UIView alloc] initWithFrame:_glassCircleView.bounds];
    subtleBorder.autoresizingMask = UIViewAutoresizingFlexibleWidth | UIViewAutoresizingFlexibleHeight;
    subtleBorder.backgroundColor = [UIColor colorWithWhite:1.0 alpha:0.06];
    subtleBorder.layer.cornerRadius = 18.0;
    subtleBorder.layer.borderWidth = 0.5;
    subtleBorder.layer.borderColor = [UIColor colorWithWhite:1.0 alpha:0.22].CGColor;
    subtleBorder.userInteractionEnabled = NO;
    [_glassCircleView.contentView addSubview:subtleBorder];

    _trackLayer = [CAShapeLayer layer];
    _trackLayer.fillColor = [UIColor clearColor].CGColor;
    _trackLayer.strokeColor = [UIColor colorWithWhite:1.0 alpha:0.25].CGColor;
    _trackLayer.lineWidth = 3.5;
    _trackLayer.lineCap = kCALineCapRound;
    [self.layer addSublayer:_trackLayer];

    _progressLayer = [CAShapeLayer layer];
    _progressLayer.fillColor = [UIColor clearColor].CGColor;
    _progressLayer.strokeColor = [UIColor colorWithWhite:1.0 alpha:0.92].CGColor;
    _progressLayer.lineWidth = 3.5;
    _progressLayer.lineCap = kCALineCapRound;
    _progressLayer.strokeStart = 0.0;
    _progressLayer.strokeEnd = 1.0;
    [self.layer addSublayer:_progressLayer];

    _networkIconView = [[UIImageView alloc] initWithFrame:CGRectMake(0.0, 0.0, 16.0, 16.0)];
    _networkIconView.contentMode = UIViewContentModeScaleAspectFit;
    _networkIconView.tintColor = [UIColor whiteColor];
    _networkIconView.userInteractionEnabled = NO;
    _networkIconView.layer.shadowColor = [UIColor blackColor].CGColor;
    _networkIconView.layer.shadowOpacity = 0.35f;
    _networkIconView.layer.shadowRadius = 2.0f;
    _networkIconView.layer.shadowOffset = CGSizeMake(0.0, 1.0);
    [self addSubview:_networkIconView];

    [self updateRingGeometry];
    [self updateRingVisualsAnimated:NO];
    [self updateNetworkIcon];
}

- (void)layoutSubviews {
    [super layoutSubviews];

    CGFloat w = CGRectGetWidth(self.bounds);
    CGFloat h = CGRectGetHeight(self.bounds);
    if (w <= 0.0 || h <= 0.0) return;

    CGFloat circleSize = MIN(36.0, MIN(w, h) - 8.0);
    if (circleSize < 24.0) circleSize = MIN(w, h);
    _glassCircleView.frame = CGRectMake((w - circleSize) * 0.5, (h - circleSize) * 0.5, circleSize, circleSize);
    _glassCircleView.layer.cornerRadius = circleSize * 0.5;

    CGFloat iconSize = round(circleSize * 0.45);
    _networkIconView.frame = CGRectMake((w - iconSize) * 0.5, (h - iconSize) * 0.5, iconSize, iconSize);

    [self updateRingGeometry];
}

- (void)updateRingGeometry {
    CGFloat w = CGRectGetWidth(self.bounds);
    CGFloat h = CGRectGetHeight(self.bounds);
    if (w <= 0.0 || h <= 0.0) return;

    CGPoint center = CGPointMake(w * 0.5, h * 0.5);
    CGFloat radius = (MIN(w, h) - 3.5) * 0.5 - 0.75;
    if (radius < 10.0) radius = 10.0;

    UIBezierPath *arcPath = [UIBezierPath bezierPathWithArcCenter:center
                                                            radius:radius
                                                        startAngle:-M_PI_2
                                                          endAngle:(-M_PI_2 + 2.0 * M_PI)
                                                         clockwise:YES];
    _trackLayer.frame = self.bounds;
    _trackLayer.path = arcPath.CGPath;
    _progressLayer.frame = self.bounds;
    _progressLayer.path = arcPath.CGPath;
}

#pragma mark - Battery & Power State

- (void)startBatteryMonitoring {
    DuoLoadIOKitSymbols();

    if (pIOPSNotificationCreateRunLoopSource) {
        _ioPowerSource = pIOPSNotificationCreateRunLoopSource(DuoBatteryIOKitCallback, (__bridge void *)self);
        if (_ioPowerSource) {
            CFRunLoopAddSource(CFRunLoopGetMain(), _ioPowerSource, kCFRunLoopDefaultMode);
        }
    }

    NSNotificationCenter *nc = [NSNotificationCenter defaultCenter];
    [nc addObserver:self
           selector:@selector(handlePowerStateNotification:)
               name:NSProcessInfoPowerStateDidChangeNotification
             object:nil];
    [nc addObserver:self
           selector:@selector(handlePowerStateNotification:)
               name:UIDeviceBatteryLevelDidChangeNotification
             object:nil];
    [nc addObserver:self
           selector:@selector(handlePowerStateNotification:)
               name:UIDeviceBatteryStateDidChangeNotification
             object:nil];

    __weak typeof(self) weakSelf = self;
    _pollTimer = [NSTimer scheduledTimerWithTimeInterval:15.0 repeats:YES block:^(__unused NSTimer *timer) {
        [weakSelf refreshBatteryAndPowerStateAnimated:YES];
    }];

    [self refreshBatteryAndPowerStateAnimated:NO];
}

- (void)handlePowerStateNotification:(__unused NSNotification *)note {
    dispatch_async(dispatch_get_main_queue(), ^{
        [self refreshBatteryAndPowerStateAnimated:YES];
    });
}

- (BOOL)readBatteryFromIOKitLevel:(CGFloat *)outLevel charging:(BOOL *)outCharging {
    DuoLoadIOKitSymbols();
    if (!pIOPSCopyPowerSourcesInfo || !pIOPSCopyPowerSourcesList || !pIOPSGetPowerSourceDescription) {
        return NO;
    }

    BOOL found = NO;
    CFTypeRef blob = pIOPSCopyPowerSourcesInfo();
    if (blob) {
        CFArrayRef list = pIOPSCopyPowerSourcesList(blob);
        if (list) {
            CFIndex count = CFArrayGetCount(list);
            for (CFIndex i = 0; i < count; i++) {
                CFDictionaryRef desc = pIOPSGetPowerSourceDescription(blob, CFArrayGetValueAtIndex(list, i));
                if (!desc) continue;

                int currentCap = 100;
                int maxCap = 100;
                CFNumberRef curNum = (CFNumberRef)CFDictionaryGetValue(desc, CFSTR("Current Capacity"));
                CFNumberRef maxNum = (CFNumberRef)CFDictionaryGetValue(desc, CFSTR("Max Capacity"));
                if (curNum && CFGetTypeID(curNum) == CFNumberGetTypeID()) {
                    CFNumberGetValue(curNum, kCFNumberIntType, &currentCap);
                }
                if (maxNum && CFGetTypeID(maxNum) == CFNumberGetTypeID()) {
                    CFNumberGetValue(maxNum, kCFNumberIntType, &maxCap);
                }

                if (maxCap > 0) {
                    *outLevel = MAX(0.0, MIN(1.0, (CGFloat)currentCap / (CGFloat)maxCap));
                }

                CFBooleanRef isChg = (CFBooleanRef)CFDictionaryGetValue(desc, CFSTR("Is Charging"));
                CFStringRef powerState = (CFStringRef)CFDictionaryGetValue(desc, CFSTR("Power Source State"));
                BOOL onAC = (powerState && CFGetTypeID(powerState) == CFStringGetTypeID() &&
                             CFEqual(powerState, CFSTR("AC Power")));
                *outCharging = onAC || (isChg && CFGetTypeID(isChg) == CFBooleanGetTypeID() && CFBooleanGetValue(isChg));
                found = YES;
                break;
            }
            CFRelease(list);
        }
        CFRelease(blob);
    }
    return found;
}

- (void)refreshBatteryAndPowerStateAnimated:(BOOL)animated {
    CGFloat lvl = _batteryLevel;
    BOOL isCharging = _charging;

    BOOL ioOK = [self readBatteryFromIOKitLevel:&lvl charging:&isCharging];
    if (!ioOK) {
        UIDevice *device = [UIDevice currentDevice];
        if (device.isBatteryMonitoringEnabled && device.batteryLevel >= 0.0f) {
            lvl = device.batteryLevel;
            UIDeviceBatteryState state = device.batteryState;
            isCharging = (state == UIDeviceBatteryStateCharging || state == UIDeviceBatteryStateFull);
        }
    }

    _batteryLevel = MAX(0.0, MIN(1.0, lvl));
    _charging = isCharging;
    _lowPowerMode = [NSProcessInfo processInfo].lowPowerModeEnabled;

    [self updateRingVisualsAnimated:animated];
}

- (void)applyStatusBarBatteryCapacity:(NSInteger)capacity
                                state:(NSInteger)state
                        saverModeActive:(BOOL)saverMode {
    if (capacity >= 0 && capacity <= 100) {
        _hasStatusBarDataBattery = YES;
        _batteryLevel = (CGFloat)capacity / 100.0;
    }
    // STStatusBarDataBatteryEntry.state: 0 = unplugged, >0 = charging/full
    if (!_charging && state > 0) {
        _charging = YES;
    } else if (_hasStatusBarDataBattery && state == 0) {
        // Re-check IOKit before clearing charging
        CGFloat lvl = _batteryLevel;
        BOOL ioChg = NO;
        if ([self readBatteryFromIOKitLevel:&lvl charging:&ioChg]) {
            _charging = ioChg;
            _batteryLevel = lvl;
        }
    }
    _lowPowerMode = saverMode || [NSProcessInfo processInfo].lowPowerModeEnabled;
    [self updateRingVisualsAnimated:YES];
}

- (UIColor *)resolvedProgressColor {
    if (_charging) {
        // #30D158 - Emerald Green
        return [UIColor colorWithRed:48.0 / 255.0 green:209.0 / 255.0 blue:88.0 / 255.0 alpha:1.0];
    }
    if (_lowPowerMode) {
        // #FFD60A - Amber Yellow
        return [UIColor colorWithRed:255.0 / 255.0 green:214.0 / 255.0 blue:10.0 / 255.0 alpha:1.0];
    }
    if (_batteryLevel < 0.20) {
        // #FF453A - Coral Red
        return [UIColor colorWithRed:255.0 / 255.0 green:69.0 / 255.0 blue:58.0 / 255.0 alpha:1.0];
    }
    return [UIColor colorWithWhite:1.0 alpha:0.92];
}

- (void)updateRingVisualsAnimated:(BOOL)animated {
    CGFloat targetEnd = MAX(0.02, MIN(1.0, _batteryLevel));
    UIColor *targetColor = [self resolvedProgressColor];

    if (animated) {
        CABasicAnimation *strokeAnim = [CABasicAnimation animationWithKeyPath:@"strokeEnd"];
        strokeAnim.fromValue = @(_progressLayer.presentationLayer ? _progressLayer.presentationLayer.strokeEnd : _progressLayer.strokeEnd);
        strokeAnim.toValue = @(targetEnd);
        strokeAnim.duration = 0.35;
        strokeAnim.timingFunction = [CAMediaTimingFunction functionWithName:kCAMediaTimingFunctionEaseInEaseOut];
        [_progressLayer addAnimation:strokeAnim forKey:@"duopad.strokeEnd"];
    }

    [CATransaction begin];
    [CATransaction setDisableActions:YES];
    _progressLayer.strokeEnd = targetEnd;
    _progressLayer.strokeColor = targetColor.CGColor;
    if (_charging) {
        _progressLayer.shadowColor = targetColor.CGColor;
        _progressLayer.shadowRadius = 4.5f;
        _progressLayer.shadowOpacity = 0.75f;
        _progressLayer.shadowOffset = CGSizeZero;
    } else {
        _progressLayer.shadowOpacity = 0.0f;
        _progressLayer.shadowRadius = 0.0f;
    }
    [CATransaction commit];
}

#pragma mark - Network Monitoring (NWPathMonitor)

- (BOOL)isSystemAirplaneModeEnabled {
    if (_airplaneOverride) return YES;

    static BOOL attemptedLoad = NO;
    if (!attemptedLoad) {
        attemptedLoad = YES;
        dlopen("/System/Library/PrivateFrameworks/AppSupport.framework/AppSupport", RTLD_LAZY);
    }

    Class radiosClass = NSClassFromString(@"RadiosPreferences");
    if (radiosClass) {
        @try {
            id radios = [[radiosClass alloc] init];
            if ([radios respondsToSelector:@selector(airplaneMode)]) {
                BOOL enabled = [[radios valueForKey:@"airplaneMode"] boolValue];
                return enabled;
            }
        } @catch (__unused NSException *e) {}
    }
    return NO;
}

- (void)startNetworkMonitoring {
    _monitorQueue = dispatch_queue_create("com.hoangnguyen.duopad.nwmonitor", DISPATCH_QUEUE_SERIAL);
    _pathMonitor = nw_path_monitor_create();
    if (!_pathMonitor) return;

    __weak typeof(self) weakSelf = self;
    nw_path_monitor_set_update_handler(_pathMonitor, ^(nw_path_t path) {
        BOOL satisfied = (nw_path_get_status(path) == nw_path_status_satisfied);
        BOOL usesWiFi = nw_path_uses_interface_type(path, nw_interface_type_wifi);
        BOOL usesCellular = nw_path_uses_interface_type(path, nw_interface_type_cellular);

        dispatch_async(dispatch_get_main_queue(), ^{
            __strong typeof(weakSelf) strongSelf = weakSelf;
            if (!strongSelf) return;
            strongSelf->_lastPathSatisfied = satisfied;
            strongSelf->_lastPathWiFi = usesWiFi;
            strongSelf->_lastPathCellular = usesCellular;
            [strongSelf recalculateNetworkState];
        });
    });

    nw_path_monitor_set_queue(_pathMonitor, _monitorQueue);
    nw_path_monitor_start(_pathMonitor);
}

- (void)setAirplaneModeOverride:(BOOL)airplaneMode {
    _airplaneOverride = airplaneMode;
    [self recalculateNetworkState];
}

- (void)recalculateNetworkState {
    BOOL airplane = [self isSystemAirplaneModeEnabled];
    DuoNetworkIconState newState = DuoNetworkIconStateDisconnected;

    if (airplane) {
        newState = DuoNetworkIconStateAirplane;
    } else if (_lastPathSatisfied) {
        if (_lastPathWiFi) {
            newState = DuoNetworkIconStateWiFi;
        } else if (_lastPathCellular) {
            newState = DuoNetworkIconStateCellular;
        } else {
            newState = DuoNetworkIconStateWiFi;
        }
    } else {
        newState = DuoNetworkIconStateDisconnected;
    }

    if (newState != _networkState) {
        _networkState = newState;
        [self updateNetworkIcon];
    }
}

- (void)updateNetworkIcon {
    NSString *symbolName = @"wifi.slash";
    UIColor *tint = [UIColor whiteColor];

    switch (_networkState) {
        case DuoNetworkIconStateWiFi:
            symbolName = @"wifi";
            tint = [UIColor whiteColor];
            break;
        case DuoNetworkIconStateCellular:
            symbolName = @"cellularbars";
            tint = [UIColor whiteColor];
            break;
        case DuoNetworkIconStateAirplane:
            symbolName = @"airplane";
            tint = [UIColor colorWithRed:1.0 green:0.62 blue:0.15 alpha:1.0];
            break;
        case DuoNetworkIconStateDisconnected:
        default:
            symbolName = @"wifi.slash";
            tint = [UIColor colorWithWhite:1.0 alpha:0.68];
            break;
    }

    UIImageSymbolConfiguration *config = [UIImageSymbolConfiguration configurationWithPointSize:13.5 weight:UIImageSymbolWeightSemibold];
    UIImage *img = [UIImage systemImageNamed:symbolName withConfiguration:config];
    _networkIconView.image = [img imageWithRenderingMode:UIImageRenderingModeAlwaysTemplate];
    _networkIconView.tintColor = tint;
}

- (void)setGlassOpacity:(CGFloat)opacity {
    _glassCircleView.alpha = MAX(0.20, MIN(1.0, opacity));
}

- (NSString *)currentNetworkDisplayName {
    if ([self isSystemAirplaneModeEnabled]) {
        return @"Chế độ máy bay";
    }
    if (_networkState == DuoNetworkIconStateCellular) {
        return @"Mạng di động (LTE/5G)";
    }
    if (_networkState == DuoNetworkIconStateDisconnected) {
        return @"Không có kết nối";
    }

    Class wifiMgrClass = objc_getClass("SBWiFiManager");
    if (wifiMgrClass && [wifiMgrClass respondsToSelector:@selector(sharedInstance)]) {
        @try {
            id mgr = [wifiMgrClass sharedInstance];
            if ([mgr respondsToSelector:@selector(currentNetworkName)]) {
                NSString *ssid = [mgr currentNetworkName];
                if (ssid.length > 0) {
                    return ssid;
                }
            }
        } @catch (__unused NSException *e) {}
    }

    @try {
        CFArrayRef interfaces = CNCopySupportedInterfaces();
        if (interfaces) {
            CFIndex count = CFArrayGetCount(interfaces);
            for (CFIndex i = 0; i < count; i++) {
                CFStringRef ifName = (CFStringRef)CFArrayGetValueAtIndex(interfaces, i);
                CFDictionaryRef info = CNCopyCurrentNetworkInfo(ifName);
                if (info) {
                    NSString *ssid = [(__bridge NSDictionary *)info objectForKey:(__bridge NSString *)kCNNetworkInfoKeySSID];
                    CFRelease(info);
                    if (ssid.length > 0) {
                        CFRelease(interfaces);
                        return ssid;
                    }
                }
            }
            CFRelease(interfaces);
        }
    } @catch (__unused NSException *e) {}

    return @"Wi-Fi đã kết nối";
}

#pragma mark - Touch Feedback

- (void)handleTouchDown {
    [UIView animateWithDuration:0.12 delay:0 options:UIViewAnimationOptionAllowUserInteraction | UIViewAnimationOptionCurveEaseOut animations:^{
        self.transform = CGAffineTransformMakeScale(0.90, 0.90);
    } completion:nil];
}

- (void)handleTouchUp {
    [UIView animateWithDuration:0.30 delay:0 usingSpringWithDamping:0.60 initialSpringVelocity:0.6 options:UIViewAnimationOptionAllowUserInteraction animations:^{
        self.transform = CGAffineTransformIdentity;
    } completion:nil];
}

- (void)handleTap {
    UIImpactFeedbackGenerator *haptic = [[UIImpactFeedbackGenerator alloc] initWithStyle:UIImpactFeedbackStyleLight];
    [haptic impactOccurred];
    if (self.onTapBlock) {
        self.onTapBlock(self);
    }
}

@end
