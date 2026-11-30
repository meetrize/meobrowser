#import "BrowserAIAssistantPreferences.h"
#import "AIBridgeRegistry.h"

NSNotificationName const BrowserAIAssistantPreferencesDidChangeNotification =
    @"BrowserAIAssistantPreferencesDidChangeNotification";

static NSString * const kWidthKey = @"AIAssistant.sidebarWidth";
static NSString * const kCollapsedKey = @"AIAssistant.sidebarCollapsed";
static NSString * const kModelKey = @"AIAssistant.lastModelId";
static NSString * const kProviderKey = @"AIAssistant.lastProviderId";
static NSString * const kAutoConnectKey = @"AIAssistant.autoConnect";
static NSString * const kPageContextAutoRecaptureKey = @"AIAssistant.pageContextAutoRecapture";
static NSString * const kPrivacyKey = @"AIAssistant.pageContextPrivacyMode";
static NSString * const kSkillsMarketNetworkKey = @"AIAssistant.skillsMarketNetworkEnabled";
static NSString * const kSkillsMarketSourceKey = @"AIAssistant.skillsMarketSourceId";
static NSString * const kSkillsMarketSkillBaseURLKey = @"AIAssistant.skillsMarketSkillBaseURL";
static NSString * const kSkillsMarketSkillBaseTokenKey = @"AIAssistant.skillsMarketSkillBaseToken";
static const CGFloat kDefaultWidth = 380.0;
static const CGFloat kMinWidth = 300.0;
/// 仅作持久化硬顶；运行时侧栏还会按窗口宽度 80% 再裁
static const CGFloat kMaxWidth = 4000.0;

@implementation BrowserAIAssistantPreferences

+ (BrowserAIAssistantPreferences *)sharedPreferences {
    static BrowserAIAssistantPreferences *prefs;
    static dispatch_once_t once;
    dispatch_once(&once, ^{
        prefs = [[BrowserAIAssistantPreferences alloc] init];
    });
    return prefs;
}

- (instancetype)init {
    self = [super init];
    if (self) {
        NSUserDefaults *ud = NSUserDefaults.standardUserDefaults;
        CGFloat w = [ud doubleForKey:kWidthKey];
        if (w < kMinWidth || w > kMaxWidth) {
            w = kDefaultWidth;
        }
        _sidebarWidth = w;
        _sidebarCollapsed = [ud boolForKey:kCollapsedKey];
        NSString *model = [ud stringForKey:kModelKey];
        _lastModelId = model.length ? model : @"bridge__deepseek";
        NSString *pid = [ud stringForKey:kProviderKey];
        if (pid.length == 0) {
            pid = [AIBridgeRegistry providerIdFromModelId:_lastModelId] ?: @"deepseek";
        }
        _lastProviderId = pid;
        if ([ud objectForKey:kAutoConnectKey] == nil) {
            _autoConnect = YES;
        } else {
            _autoConnect = [ud boolForKey:kAutoConnectKey];
        }
        _pageContextAutoRecapture = [ud boolForKey:kPageContextAutoRecaptureKey];
        NSString *priv = [ud stringForKey:kPrivacyKey];
        if (![priv isEqualToString:@"strict"] && ![priv isEqualToString:@"developer"]) {
            priv = @"standard";
        }
        _pageContextPrivacyMode = priv;
        if ([ud objectForKey:kSkillsMarketNetworkKey] == nil) {
            _skillsMarketNetworkEnabled = YES;
        } else {
            _skillsMarketNetworkEnabled = [ud boolForKey:kSkillsMarketNetworkKey];
        }
        NSString *src = [ud stringForKey:kSkillsMarketSourceKey];
        if (![src isEqualToString:@"skillbase"]) src = @"curated";
        _skillsMarketSourceId = src;
        _skillsMarketSkillBaseURL = [ud stringForKey:kSkillsMarketSkillBaseURLKey] ?: @"";
        _skillsMarketSkillBaseToken = [ud stringForKey:kSkillsMarketSkillBaseTokenKey] ?: @"";
    }
    return self;
}

- (void)setSkillsMarketNetworkEnabled:(BOOL)skillsMarketNetworkEnabled {
    if (_skillsMarketNetworkEnabled == skillsMarketNetworkEnabled) return;
    _skillsMarketNetworkEnabled = skillsMarketNetworkEnabled;
    [NSUserDefaults.standardUserDefaults setBool:skillsMarketNetworkEnabled forKey:kSkillsMarketNetworkKey];
    [self notify];
}

- (void)setSkillsMarketSourceId:(NSString *)skillsMarketSourceId {
    NSString *s = [skillsMarketSourceId isEqualToString:@"skillbase"] ? @"skillbase" : @"curated";
    if ([_skillsMarketSourceId isEqualToString:s]) return;
    _skillsMarketSourceId = [s copy];
    [NSUserDefaults.standardUserDefaults setObject:_skillsMarketSourceId forKey:kSkillsMarketSourceKey];
    [self notify];
}

- (void)setSkillsMarketSkillBaseURL:(NSString *)skillsMarketSkillBaseURL {
    NSString *u = skillsMarketSkillBaseURL ?: @"";
    if ([_skillsMarketSkillBaseURL isEqualToString:u]) return;
    _skillsMarketSkillBaseURL = [u copy];
    [NSUserDefaults.standardUserDefaults setObject:_skillsMarketSkillBaseURL forKey:kSkillsMarketSkillBaseURLKey];
    [self notify];
}

- (void)setSkillsMarketSkillBaseToken:(NSString *)skillsMarketSkillBaseToken {
    NSString *t = skillsMarketSkillBaseToken ?: @"";
    if ([_skillsMarketSkillBaseToken isEqualToString:t]) return;
    _skillsMarketSkillBaseToken = [t copy];
    [NSUserDefaults.standardUserDefaults setObject:_skillsMarketSkillBaseToken forKey:kSkillsMarketSkillBaseTokenKey];
    [self notify];
}

- (void)setAutoConnect:(BOOL)autoConnect {
    if (_autoConnect == autoConnect) return;
    _autoConnect = autoConnect;
    [NSUserDefaults.standardUserDefaults setBool:autoConnect forKey:kAutoConnectKey];
    [self notify];
}

- (void)setPageContextAutoRecapture:(BOOL)pageContextAutoRecapture {
    if (_pageContextAutoRecapture == pageContextAutoRecapture) return;
    _pageContextAutoRecapture = pageContextAutoRecapture;
    [NSUserDefaults.standardUserDefaults setBool:pageContextAutoRecapture forKey:kPageContextAutoRecaptureKey];
    [self notify];
}

- (void)setPageContextPrivacyMode:(NSString *)pageContextPrivacyMode {
    NSString *p = pageContextPrivacyMode.lowercaseString ?: @"standard";
    if (![p isEqualToString:@"strict"] && ![p isEqualToString:@"developer"]) {
        p = @"standard";
    }
    if ([_pageContextPrivacyMode isEqualToString:p]) return;
    _pageContextPrivacyMode = [p copy];
    [NSUserDefaults.standardUserDefaults setObject:_pageContextPrivacyMode forKey:kPrivacyKey];
    [self notify];
}

- (BOOL)pageContextAllowsHTML {
    return ![self.pageContextPrivacyMode isEqualToString:@"strict"];
}

- (BOOL)pageContextAllowsScriptResources {
    return [self.pageContextPrivacyMode isEqualToString:@"developer"];
}

- (void)notify {
    [[NSNotificationCenter defaultCenter] postNotificationName:BrowserAIAssistantPreferencesDidChangeNotification
                                                        object:self];
}

- (void)setSidebarWidth:(CGFloat)sidebarWidth {
    CGFloat w = sidebarWidth;
    if (w < kMinWidth) w = kMinWidth;
    if (w > kMaxWidth) w = kMaxWidth;
    if (fabs(_sidebarWidth - w) < 0.5) {
        return;
    }
    _sidebarWidth = w;
    [NSUserDefaults.standardUserDefaults setDouble:w forKey:kWidthKey];
    [self notify];
}

- (void)setSidebarCollapsed:(BOOL)sidebarCollapsed {
    if (_sidebarCollapsed == sidebarCollapsed) return;
    _sidebarCollapsed = sidebarCollapsed;
    [NSUserDefaults.standardUserDefaults setBool:sidebarCollapsed forKey:kCollapsedKey];
    [self notify];
}

- (void)setLastModelId:(NSString *)lastModelId {
    NSString *m = lastModelId.length ? lastModelId : @"bridge__deepseek";
    if ([_lastModelId isEqualToString:m]) {
        return;
    }
    _lastModelId = [m copy];
    [NSUserDefaults.standardUserDefaults setObject:_lastModelId forKey:kModelKey];
    NSString *pid = [AIBridgeRegistry providerIdFromModelId:m];
    if (pid.length) {
        _lastProviderId = pid;
        [NSUserDefaults.standardUserDefaults setObject:pid forKey:kProviderKey];
    }
    [self notify];
}

- (void)setLastProviderId:(NSString *)lastProviderId {
    NSString *p = lastProviderId.length ? lastProviderId : @"deepseek";
    if ([_lastProviderId isEqualToString:p]) {
        return;
    }
    _lastProviderId = [p copy];
    [NSUserDefaults.standardUserDefaults setObject:_lastProviderId forKey:kProviderKey];
    [self notify];
}

@end
