#import "BrowserNetworkPreferences.h"

NSNotificationName const BrowserNetworkPreferencesDidChangeNotification =
    @"BrowserNetworkPreferencesDidChangeNotification";

static NSString * const kPreserveKey = @"MeoBrowserNetworkPreserveHistoryOnNavigation";
static NSString * const kXHRKey = @"MeoBrowserNetworkCaptureXHRBodies";
static NSString * const kMaskKey = @"MeoBrowserNetworkMaskSensitiveHeaders";
static NSString * const kFrontKey = @"MeoBrowserNetworkPanelKeepFront";
static NSString * const kSlowKey = @"MeoBrowserNetworkSlowRequestThresholdMs";
static NSString * const kWidthKey = @"MeoBrowserNetworkSidebarWidth";
static NSString * const kFrameKey = @"MeoBrowserNetworkWindowFrame";
static NSString * const kListCompactKey = @"MeoBrowserNetworkListCompactMode";
static NSString * const kListPaneWidthKey = @"MeoBrowserNetworkListPaneWidth";
static NSString * const kListPaneHeightKey = @"MeoBrowserNetworkListPaneHeight";

@implementation BrowserNetworkPreferences

+ (BrowserNetworkPreferences *)sharedPreferences {
    static BrowserNetworkPreferences *prefs;
    static dispatch_once_t once;
    dispatch_once(&once, ^{
        prefs = [[BrowserNetworkPreferences alloc] init];
    });
    return prefs;
}

- (instancetype)init {
    self = [super init];
    if (self) {
        NSUserDefaults *d = NSUserDefaults.standardUserDefaults;
        _preserveHistoryOnNavigation = [d boolForKey:kPreserveKey];
        // 未显式设置时默认开启：XHR/Fetch 正文必须在请求当下截获，不能靠事后重放。
        id xhr = [d objectForKey:kXHRKey];
        _captureXHRBodies = (xhr == nil) ? YES : [d boolForKey:kXHRKey];
        id mask = [d objectForKey:kMaskKey];
        _maskSensitiveHeaders = (mask == nil) ? YES : [d boolForKey:kMaskKey];
        _panelKeepFront = [d boolForKey:kFrontKey];
        double slow = [d doubleForKey:kSlowKey];
        _slowRequestThresholdMs = (slow > 0) ? slow : 200.0;
        double w = [d doubleForKey:kWidthKey];
        _sidebarWidth = (w >= 280) ? w : 380.0;
        _windowFrameString = [[d stringForKey:kFrameKey] copy] ?: @"";
        id compact = [d objectForKey:kListCompactKey];
        _listCompactMode = (compact == nil) ? YES : [d boolForKey:kListCompactKey];
        double lw = [d doubleForKey:kListPaneWidthKey];
        _listPaneWidth = (lw >= 140) ? lw : 200.0;
        double lh = [d doubleForKey:kListPaneHeightKey];
        _listPaneHeight = (lh >= 100) ? lh : 160.0;
    }
    return self;
}

- (void)notify {
    [[NSNotificationCenter defaultCenter] postNotificationName:BrowserNetworkPreferencesDidChangeNotification
                                                        object:self];
}

- (void)setPreserveHistoryOnNavigation:(BOOL)preserveHistoryOnNavigation {
    if (_preserveHistoryOnNavigation == preserveHistoryOnNavigation) return;
    _preserveHistoryOnNavigation = preserveHistoryOnNavigation;
    [NSUserDefaults.standardUserDefaults setBool:preserveHistoryOnNavigation forKey:kPreserveKey];
    [self notify];
}

- (void)setCaptureXHRBodies:(BOOL)captureXHRBodies {
    if (_captureXHRBodies == captureXHRBodies) return;
    _captureXHRBodies = captureXHRBodies;
    [NSUserDefaults.standardUserDefaults setBool:captureXHRBodies forKey:kXHRKey];
    [self notify];
}

- (void)setMaskSensitiveHeaders:(BOOL)maskSensitiveHeaders {
    if (_maskSensitiveHeaders == maskSensitiveHeaders) return;
    _maskSensitiveHeaders = maskSensitiveHeaders;
    [NSUserDefaults.standardUserDefaults setBool:maskSensitiveHeaders forKey:kMaskKey];
    [self notify];
}

- (void)setPanelKeepFront:(BOOL)panelKeepFront {
    if (_panelKeepFront == panelKeepFront) return;
    _panelKeepFront = panelKeepFront;
    [NSUserDefaults.standardUserDefaults setBool:panelKeepFront forKey:kFrontKey];
    [self notify];
}

- (void)setSlowRequestThresholdMs:(NSTimeInterval)slowRequestThresholdMs {
    if (fabs(_slowRequestThresholdMs - slowRequestThresholdMs) < 0.01) return;
    _slowRequestThresholdMs = slowRequestThresholdMs;
    [NSUserDefaults.standardUserDefaults setDouble:slowRequestThresholdMs forKey:kSlowKey];
    [self notify];
}

- (void)setSidebarWidth:(CGFloat)sidebarWidth {
    CGFloat clamped = MAX(280.0, MIN(560.0, sidebarWidth));
    if (fabs(_sidebarWidth - clamped) < 0.5) return;
    _sidebarWidth = clamped;
    [NSUserDefaults.standardUserDefaults setDouble:clamped forKey:kWidthKey];
}

- (void)setWindowFrameString:(NSString *)windowFrameString {
    NSString *v = windowFrameString ?: @"";
    if ([_windowFrameString isEqualToString:v]) return;
    _windowFrameString = [v copy];
    [NSUserDefaults.standardUserDefaults setObject:v forKey:kFrameKey];
}

- (void)setListCompactMode:(BOOL)listCompactMode {
    if (_listCompactMode == listCompactMode) return;
    _listCompactMode = listCompactMode;
    [NSUserDefaults.standardUserDefaults setBool:listCompactMode forKey:kListCompactKey];
    [self notify];
}

- (void)setListPaneWidth:(CGFloat)listPaneWidth {
    CGFloat clamped = MAX(140.0, MIN(520.0, listPaneWidth));
    if (fabs(_listPaneWidth - clamped) < 0.5) return;
    _listPaneWidth = clamped;
    [NSUserDefaults.standardUserDefaults setDouble:clamped forKey:kListPaneWidthKey];
}

- (void)setListPaneHeight:(CGFloat)listPaneHeight {
    CGFloat clamped = MAX(100.0, MIN(600.0, listPaneHeight));
    if (fabs(_listPaneHeight - clamped) < 0.5) return;
    _listPaneHeight = clamped;
    [NSUserDefaults.standardUserDefaults setDouble:clamped forKey:kListPaneHeightKey];
}

@end
