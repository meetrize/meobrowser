#import "MeoSkillMarketCatalog.h"
#import "MeoSkillGitHubCuratedProvider.h"
#import "MeoSkillBaseHTTPProvider.h"
#import "MeoSkillMarketItem.h"
#import "MeoSkillSecurityScanner.h"
#import "MeoSkillStore.h"
#import "MeoSkill.h"
#import "BrowserAIAssistantPreferences.h"

NSNotificationName const MeoSkillMarketCatalogDidChangeNotification = @"MeoSkillMarketCatalogDidChangeNotification";

@interface MeoSkillMarketCatalog ()
@property (nonatomic, strong) MeoSkillBaseHTTPProvider *skillBaseProvider;
@property (nonatomic, strong, nullable) id prefsObserver;
@end

@implementation MeoSkillMarketCatalog

+ (MeoSkillMarketCatalog *)sharedCatalog {
    static MeoSkillMarketCatalog *c;
    static dispatch_once_t once;
    dispatch_once(&once, ^{
        c = [[MeoSkillMarketCatalog alloc] init];
    });
    return c;
}

- (instancetype)init {
    self = [super init];
    if (self) {
        BrowserAIAssistantPreferences *prefs = BrowserAIAssistantPreferences.sharedPreferences;
        _networkEnabled = prefs.skillsMarketNetworkEnabled;
        _skillBaseProvider = [[MeoSkillBaseHTTPProvider alloc] initWithBaseURL:prefs.skillsMarketSkillBaseURL
                                                                   accessToken:prefs.skillsMarketSkillBaseToken];
        _skillBaseProvider.allowNetwork = _networkEnabled;
        MeoSkillGitHubCuratedProvider.sharedProvider.allowNetwork = _networkEnabled;

        __weak typeof(self) weakSelf = self;
        _prefsObserver = [NSNotificationCenter.defaultCenter
            addObserverForName:BrowserAIAssistantPreferencesDidChangeNotification
                        object:nil
                         queue:NSOperationQueue.mainQueue
                    usingBlock:^(__unused NSNotification *n) {
            [weakSelf syncFromPreferences];
        }];
    }
    return self;
}

- (void)dealloc {
    if (self.prefsObserver) {
        [NSNotificationCenter.defaultCenter removeObserver:self.prefsObserver];
    }
}

- (void)syncFromPreferences {
    BrowserAIAssistantPreferences *prefs = BrowserAIAssistantPreferences.sharedPreferences;
    BOOL net = prefs.skillsMarketNetworkEnabled;
    _networkEnabled = net;
    MeoSkillGitHubCuratedProvider.sharedProvider.allowNetwork = net;
    self.skillBaseProvider.baseURL = prefs.skillsMarketSkillBaseURL;
    self.skillBaseProvider.accessToken = prefs.skillsMarketSkillBaseToken;
    self.skillBaseProvider.allowNetwork = net;
    [[NSNotificationCenter defaultCenter] postNotificationName:MeoSkillMarketCatalogDidChangeNotification object:self];
}

- (BOOL)usingSkillBase {
    BrowserAIAssistantPreferences *prefs = BrowserAIAssistantPreferences.sharedPreferences;
    return [prefs.skillsMarketSourceId isEqualToString:@"skillbase"]
        && prefs.skillsMarketSkillBaseURL.length > 0;
}

- (id<MeoSkillMarketProvider>)activeProvider {
    if ([self usingSkillBase]) return self.skillBaseProvider;
    return MeoSkillGitHubCuratedProvider.sharedProvider;
}

- (NSString *)activeSourceDisplayName {
    return self.activeProvider.displayName;
}

- (void)setNetworkEnabled:(BOOL)networkEnabled {
    if (_networkEnabled == networkEnabled) return;
    _networkEnabled = networkEnabled;
    MeoSkillGitHubCuratedProvider.sharedProvider.allowNetwork = networkEnabled;
    self.skillBaseProvider.allowNetwork = networkEnabled;
    BrowserAIAssistantPreferences.sharedPreferences.skillsMarketNetworkEnabled = networkEnabled;
    [[NSNotificationCenter defaultCenter] postNotificationName:MeoSkillMarketCatalogDidChangeNotification object:self];
}

- (void)search:(NSString *)query
         limit:(NSUInteger)limit
    completion:(void (^)(NSArray<MeoSkillMarketItem *> *, NSError *))completion {
    [self.activeProvider search:query ?: @"" limit:limit completion:completion];
}

- (void)refreshActiveSourceWithCompletion:(void (^)(NSError *))completion {
    [self syncFromPreferences];
    id<MeoSkillMarketProvider> provider = self.activeProvider;
    if ([provider isKindOfClass:[MeoSkillGitHubCuratedProvider class]]) {
        [(MeoSkillGitHubCuratedProvider *)provider refreshFromRemoteIfNeededWithCompletion:^(NSError *error) {
            [[NSNotificationCenter defaultCenter] postNotificationName:MeoSkillMarketCatalogDidChangeNotification object:self];
            if (completion) completion(error);
        }];
        return;
    }
    // Skill Base：拉一次空搜索刷新缓存
    [provider search:@"" limit:50 completion:^(__unused NSArray *items, NSError *error) {
        [[NSNotificationCenter defaultCenter] postNotificationName:MeoSkillMarketCatalogDidChangeNotification object:self];
        if (completion) completion(error);
    }];
}

- (NSComparisonResult)compareVersion:(NSString *)a to:(NSString *)b {
    if (a.length == 0 && b.length == 0) return NSOrderedSame;
    if (a.length == 0) return NSOrderedAscending;
    if (b.length == 0) return NSOrderedDescending;
    // Skill Base 版本可能是 v20260324.221016，优先字符串不等即视为可能有更新时用字典序弱比较
    NSString *na = [a hasPrefix:@"v"] || [a hasPrefix:@"V"] ? [a substringFromIndex:1] : a;
    NSString *nb = [b hasPrefix:@"v"] || [b hasPrefix:@"V"] ? [b substringFromIndex:1] : b;
    NSArray *pa = [na componentsSeparatedByString:@"."];
    NSArray *pb = [nb componentsSeparatedByString:@"."];
    NSUInteger n = MAX(pa.count, pb.count);
    for (NSUInteger i = 0; i < n; i++) {
        NSString *sa = i < pa.count ? pa[i] : @"0";
        NSString *sb = i < pb.count ? pb[i] : @"0";
        NSInteger va = sa.integerValue;
        NSInteger vb = sb.integerValue;
        if (va == 0 && vb == 0 && (![sa isEqualToString:@"0"] || ![sb isEqualToString:@"0"])) {
            NSComparisonResult c = [sa compare:sb options:NSNumericSearch];
            if (c != NSOrderedSame) return c;
            continue;
        }
        if (va < vb) return NSOrderedAscending;
        if (va > vb) return NSOrderedDescending;
    }
    return NSOrderedSame;
}

- (MeoSkillMarketItem *)marketItemForSkillId:(NSString *)skillId {
    if ([self usingSkillBase]) {
        return [self.skillBaseProvider cachedItemWithId:skillId];
    }
    for (MeoSkillMarketItem *item in MeoSkillGitHubCuratedProvider.sharedProvider.allCachedItems) {
        if ([item.skillId isEqualToString:skillId]) return item;
    }
    return nil;
}

- (BOOL)hasUpdateForSkillId:(NSString *)skillId {
    if (skillId.length == 0) return NO;
    MeoSkill *local = [MeoSkillStore.sharedStore skillWithId:skillId];
    if (!local) return NO;
    MeoSkillMarketItem *market = [self marketItemForSkillId:skillId];
    if (!market.version.length || !local.version.length) return NO;
    return [self compareVersion:local.version to:market.version] == NSOrderedAscending;
}

- (void)installSkillId:(NSString *)skillId
              progress:(void (^)(double, NSString *))progress
            completion:(void (^)(BOOL, NSError *))completion {
    if (skillId.length == 0) {
        if (completion) {
            completion(NO, [NSError errorWithDomain:@"MeoSkillMarket" code:1
                                           userInfo:@{ NSLocalizedDescriptionKey: @"无效技能 id" }]);
        }
        return;
    }
    if (progress) progress(0.1, @"准备下载…");
    __weak typeof(self) weakSelf = self;
    [self.activeProvider downloadSkill:skillId completion:^(NSURL *packageRoot, NSError *error) {
        __strong typeof(weakSelf) self = weakSelf;
        if (!self) return;
        if (error || !packageRoot.path.length) {
            if (completion) completion(NO, error);
            return;
        }
        if (progress) progress(0.45, @"安全扫描…");
        NSError *scanErr = nil;
        if (![MeoSkillSecurityScanner.sharedScanner scanPackageAtPath:packageRoot.path error:&scanErr]) {
            [[NSFileManager defaultManager] removeItemAtURL:packageRoot error:nil];
            if (completion) completion(NO, scanErr);
            return;
        }
        if (progress) progress(0.75, @"写入本地库…");
        NSError *installErr = nil;
        BOOL ok = [MeoSkillStore.sharedStore installPackageAtPath:packageRoot.path
                                                       preferredId:skillId
                                                             error:&installErr];
        NSString *cleanup = packageRoot.path;
        while (cleanup.length) {
            NSString *leaf = cleanup.lastPathComponent;
            if ([leaf hasPrefix:@"meo-skb-"] || [leaf hasPrefix:@"meo-skill-"]) break;
            NSString *up = cleanup.stringByDeletingLastPathComponent;
            if ([up isEqualToString:cleanup] || up.length == 0) {
                cleanup = packageRoot.path;
                break;
            }
            cleanup = up;
        }
        [[NSFileManager defaultManager] removeItemAtPath:cleanup error:nil];
        if (ok && progress) progress(1.0, @"完成");
        if (completion) completion(ok, installErr);
    }];
}

@end
