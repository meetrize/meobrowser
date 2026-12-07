#import "BrowserProxyStore.h"
#import "BrowserProxyKeychain.h"

NSNotificationName const MeoBrowserProxyStoreDidChangeNotification =
    @"MeoBrowserProxyStoreDidChangeNotification";

@interface BrowserProxyStore ()
@property (nonatomic, copy, readwrite) NSArray<BrowserProxyProfile *> *profiles;
@property (nonatomic, assign) BOOL loaded;
@end

@implementation BrowserProxyStore

+ (instancetype)sharedStore {
    static BrowserProxyStore *store;
    static dispatch_once_t onceToken;
    dispatch_once(&onceToken, ^{
        store = [[BrowserProxyStore alloc] init];
        [store reload];
    });
    return store;
}

+ (NSString *)directoryPath {
    NSArray<NSString *> *paths = NSSearchPathForDirectoriesInDomains(NSApplicationSupportDirectory, NSUserDomainMask, YES);
    NSString *root = paths.firstObject ?: NSTemporaryDirectory();
    return [[root stringByAppendingPathComponent:@"MeoBrowser"] stringByAppendingPathComponent:@"Proxy"];
}

+ (NSString *)profilesPath {
    return [[self directoryPath] stringByAppendingPathComponent:@"profiles.json"];
}

- (void)reload {
    NSString *dir = [[self class] directoryPath];
    [[NSFileManager defaultManager] createDirectoryAtPath:dir withIntermediateDirectories:YES attributes:nil error:nil];
    NSData *data = [NSData dataWithContentsOfFile:[[self class] profilesPath]];
    if (data.length == 0) {
        self.profiles = [BrowserProxyProfile builtinTemplateProfiles];
        self.defaultProfileID = self.profiles.firstObject.profileID;
        self.activeProfileID = nil;
        self.managedByMeo = NO;
        self.loaded = YES;
        [self save:nil];
        return;
    }
    NSDictionary *root = [NSJSONSerialization JSONObjectWithData:data options:0 error:nil];
    if (![root isKindOfClass:[NSDictionary class]]) {
        self.profiles = @[];
        self.loaded = YES;
        return;
    }
    NSMutableArray<BrowserProxyProfile *> *list = [NSMutableArray array];
    id arr = root[@"profiles"];
    if ([arr isKindOfClass:[NSArray class]]) {
        for (id obj in arr) {
            if ([obj isKindOfClass:[NSDictionary class]]) {
                [list addObject:[BrowserProxyProfile profileWithDictionary:obj]];
            }
        }
    }
    self.profiles = list;
    NSString *active = root[@"activeProfileId"];
    self.activeProfileID = [active isKindOfClass:[NSString class]] ? active : nil;
    NSString *def = root[@"defaultProfileId"];
    if ([def isKindOfClass:[NSString class]] && def.length > 0 && [self profileWithID:def]) {
        self.defaultProfileID = def;
    } else if (self.activeProfileID.length && [self profileWithID:self.activeProfileID]) {
        self.defaultProfileID = self.activeProfileID;
    } else {
        self.defaultProfileID = self.profiles.firstObject.profileID;
    }
    self.managedByMeo = [root[@"managedByMeo"] boolValue];
    self.loaded = YES;
}

- (BOOL)save:(NSError **)error {
    NSMutableArray *dicts = [NSMutableArray array];
    for (BrowserProxyProfile *p in self.profiles) {
        [dicts addObject:[p dictionaryRepresentation]];
    }
    NSDictionary *root = @{
        @"version": @1,
        @"defaultProfileId": self.defaultProfileID ?: [NSNull null],
        @"activeProfileId": self.activeProfileID ?: [NSNull null],
        @"managedByMeo": @(self.managedByMeo),
        @"profiles": dicts,
    };
    NSData *data = [NSJSONSerialization dataWithJSONObject:root options:NSJSONWritingPrettyPrinted error:error];
    if (!data) {
        return NO;
    }
    NSString *dir = [[self class] directoryPath];
    [[NSFileManager defaultManager] createDirectoryAtPath:dir withIntermediateDirectories:YES attributes:nil error:nil];
    BOOL ok = [data writeToFile:[[self class] profilesPath] options:NSDataWritingAtomic error:error];
    if (ok) {
        [[NSNotificationCenter defaultCenter] postNotificationName:MeoBrowserProxyStoreDidChangeNotification object:self];
    }
    return ok;
}

- (void)setDefaultProfileID:(NSString *)defaultProfileID {
    _defaultProfileID = [defaultProfileID copy];
}

- (void)setActiveProfileID:(NSString *)activeProfileID {
    _activeProfileID = [activeProfileID copy];
}

- (void)setManagedByMeo:(BOOL)managedByMeo {
    _managedByMeo = managedByMeo;
}

- (nullable BrowserProxyProfile *)profileWithID:(NSString *)profileID {
    if (profileID.length == 0) {
        return nil;
    }
    for (BrowserProxyProfile *p in self.profiles) {
        if ([p.profileID isEqualToString:profileID]) {
            return p;
        }
    }
    return nil;
}

- (void)upsertProfile:(BrowserProxyProfile *)profile {
    if (!profile) {
        return;
    }
    profile.updatedAt = [NSDate date].timeIntervalSince1970;
    NSMutableArray<BrowserProxyProfile *> *list = [self.profiles mutableCopy] ?: [NSMutableArray array];
    NSUInteger idx = NSNotFound;
    for (NSUInteger i = 0; i < list.count; i++) {
        if ([list[i].profileID isEqualToString:profile.profileID]) {
            idx = i;
            break;
        }
    }
    if (idx == NSNotFound) {
        [list addObject:profile];
    } else {
        list[idx] = profile;
    }
    // 持久化钥匙串密码（若编辑态带了 transient）
    [self persistPasswordsFromProfile:profile];
    self.profiles = list;
    [self save:nil];
}

- (void)persistPasswordsFromProfile:(BrowserProxyProfile *)profile {
    void (^saveKind)(BrowserProxyEndpoint *, NSString *) = ^(BrowserProxyEndpoint *ep, NSString *kind) {
        if (!ep.authEnabled) {
            [BrowserProxyKeychain setPassword:nil forProfileID:profile.profileID kind:kind error:nil];
            return;
        }
        if (ep.passwordTransient != nil) {
            [BrowserProxyKeychain setPassword:ep.passwordTransient forProfileID:profile.profileID kind:kind error:nil];
            ep.passwordTransient = nil;
        }
    };
    saveKind(profile.http, @"http");
    saveKind(profile.https, @"https");
    saveKind(profile.socks, @"socks");
}

- (void)deleteProfileWithID:(NSString *)profileID {
    if (profileID.length == 0) {
        return;
    }
    NSMutableArray<BrowserProxyProfile *> *list = [NSMutableArray array];
    for (BrowserProxyProfile *p in self.profiles) {
        if (![p.profileID isEqualToString:profileID]) {
            [list addObject:p];
        }
    }
    [BrowserProxyKeychain deleteAllPasswordsForProfileID:profileID];
    if ([self.activeProfileID isEqualToString:profileID]) {
        self.activeProfileID = nil;
    }
    if ([self.defaultProfileID isEqualToString:profileID]) {
        self.defaultProfileID = list.firstObject.profileID;
    }
    self.profiles = list;
    [self save:nil];
}

- (void)replaceProfiles:(NSArray<BrowserProxyProfile *> *)profiles {
    self.profiles = [profiles copy] ?: @[];
    [self save:nil];
}

- (BOOL)exportProfilesToURL:(NSURL *)url error:(NSError **)error {
    NSMutableArray *dicts = [NSMutableArray array];
    for (BrowserProxyProfile *p in self.profiles) {
        [dicts addObject:[p dictionaryRepresentation]];
    }
    NSDictionary *root = @{ @"version": @1, @"profiles": dicts };
    NSData *data = [NSJSONSerialization dataWithJSONObject:root options:NSJSONWritingPrettyPrinted error:error];
    if (!data) {
        return NO;
    }
    return [data writeToURL:url options:NSDataWritingAtomic error:error];
}

- (nullable NSArray<BrowserProxyProfile *> *)importProfilesFromURL:(NSURL *)url error:(NSError **)error {
    NSData *data = [NSData dataWithContentsOfURL:url options:0 error:error];
    if (!data) {
        return nil;
    }
    id root = [NSJSONSerialization JSONObjectWithData:data options:0 error:error];
    if (![root isKindOfClass:[NSDictionary class]]) {
        if (error) {
            *error = [NSError errorWithDomain:@"MeoBrowserProxy" code:20
                                     userInfo:@{NSLocalizedDescriptionKey: @"无效的代理档案文件"}];
        }
        return nil;
    }
    NSArray *arr = root[@"profiles"];
    if (![arr isKindOfClass:[NSArray class]]) {
        if (error) {
            *error = [NSError errorWithDomain:@"MeoBrowserProxy" code:21
                                     userInfo:@{NSLocalizedDescriptionKey: @"文件中没有 profiles 列表"}];
        }
        return nil;
    }
    NSMutableArray<BrowserProxyProfile *> *list = [NSMutableArray array];
    for (id obj in arr) {
        if (![obj isKindOfClass:[NSDictionary class]]) {
            continue;
        }
        BrowserProxyProfile *p = [BrowserProxyProfile profileWithDictionary:obj];
        // 导入时换新 id，避免覆盖
        p.profileID = [[NSUUID UUID] UUIDString];
        p.createdAt = [NSDate date].timeIntervalSince1970;
        p.updatedAt = p.createdAt;
        [list addObject:p];
    }
    return list;
}

+ (nullable BrowserProxyProfile *)profileDraftFromClipboardString:(NSString *)text {
    NSString *raw = [text stringByTrimmingCharactersInSet:NSCharacterSet.whitespaceAndNewlineCharacterSet];
    if (raw.length == 0) {
        return nil;
    }
    // socks5://user:pass@host:port 或 http://host:port 或 host:port
    NSRegularExpression *uri = [NSRegularExpression regularExpressionWithPattern:
        @"^(?:(socks5?|https?)://)?(?:([^:@/]+):([^@/]+)@)?([^:/\\s]+):(\\d{2,5})/?$"
                                                                        options:NSRegularExpressionCaseInsensitive
                                                                          error:nil];
    NSTextCheckingResult *m = [uri firstMatchInString:raw options:0 range:NSMakeRange(0, raw.length)];
    if (!m) {
        return nil;
    }
    NSString *scheme = (m.numberOfRanges > 1 && [m rangeAtIndex:1].location != NSNotFound)
        ? [raw substringWithRange:[m rangeAtIndex:1]].lowercaseString : @"";
    NSString *user = (m.numberOfRanges > 2 && [m rangeAtIndex:2].location != NSNotFound)
        ? [raw substringWithRange:[m rangeAtIndex:2]] : nil;
    NSString *pass = (m.numberOfRanges > 3 && [m rangeAtIndex:3].location != NSNotFound)
        ? [raw substringWithRange:[m rangeAtIndex:3]] : nil;
    NSString *host = [raw substringWithRange:[m rangeAtIndex:4]];
    NSInteger port = [[raw substringWithRange:[m rangeAtIndex:5]] integerValue];

    BrowserProxyProfile *p = [BrowserProxyProfile profileWithDictionary:@{}];
    p.name = [NSString stringWithFormat:@"%@:%ld", host, (long)port];
    BOOL socks = [scheme hasPrefix:@"socks"];
    if (socks || scheme.length == 0) {
        // 无 scheme 时：优先当作通用 host:port，默认填 SOCKS + HTTP 同端口草稿，用户可改
        if (socks || ![scheme hasPrefix:@"http"]) {
            p.socks.enabled = YES;
            p.socks.host = host;
            p.socks.port = port;
            if (user.length) {
                p.socks.authEnabled = YES;
                p.socks.username = user;
                p.socks.passwordTransient = pass;
            }
        }
        if (!socks) {
            p.http.enabled = YES;
            p.http.host = host;
            p.http.port = port;
            p.https.enabled = YES;
            p.https.host = host;
            p.https.port = port;
            if (user.length) {
                p.http.authEnabled = YES;
                p.http.username = user;
                p.http.passwordTransient = pass;
                p.https.authEnabled = YES;
                p.https.username = user;
                p.https.passwordTransient = pass;
            }
        }
    } else {
        p.http.enabled = YES;
        p.http.host = host;
        p.http.port = port;
        p.https.enabled = YES;
        p.https.host = host;
        p.https.port = port;
        if (user.length) {
            p.http.authEnabled = YES;
            p.http.username = user;
            p.http.passwordTransient = pass;
            p.https.authEnabled = YES;
            p.https.username = user;
            p.https.passwordTransient = pass;
        }
    }
    return p;
}

@end
