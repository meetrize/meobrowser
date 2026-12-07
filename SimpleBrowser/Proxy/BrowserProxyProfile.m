#import "BrowserProxyProfile.h"

@implementation BrowserProxyEndpoint

+ (instancetype)disabledEndpoint {
    BrowserProxyEndpoint *e = [[BrowserProxyEndpoint alloc] init];
    e.enabled = NO;
    e.host = @"";
    e.port = 0;
    e.authEnabled = NO;
    e.username = @"";
    return e;
}

+ (instancetype)endpointWithDictionary:(NSDictionary *)dict {
    BrowserProxyEndpoint *e = [self disabledEndpoint];
    if (![dict isKindOfClass:[NSDictionary class]]) {
        return e;
    }
    e.enabled = [dict[@"enabled"] boolValue];
    e.host = [dict[@"host"] isKindOfClass:[NSString class]] ? dict[@"host"] : @"";
    e.port = [dict[@"port"] integerValue];
    e.authEnabled = [dict[@"auth"] boolValue];
    e.username = [dict[@"username"] isKindOfClass:[NSString class]] ? dict[@"username"] : @"";
    return e;
}

- (NSDictionary *)dictionaryRepresentation {
    return @{
        @"enabled": @(self.enabled),
        @"host": self.host ?: @"",
        @"port": @(self.port),
        @"auth": @(self.authEnabled),
        @"username": self.username ?: @"",
    };
}

- (id)copyWithZone:(NSZone *)zone {
    BrowserProxyEndpoint *c = [[BrowserProxyEndpoint allocWithZone:zone] init];
    c.enabled = self.enabled;
    c.host = self.host;
    c.port = self.port;
    c.authEnabled = self.authEnabled;
    c.username = self.username;
    c.passwordTransient = self.passwordTransient;
    return c;
}

@end

@implementation BrowserProxyProfile

+ (NSArray<NSString *> *)defaultBypassList {
    return @[
        @"localhost",
        @"127.0.0.1",
        @"*.local",
        @"10.0.0.0/8",
        @"172.16.0.0/12",
        @"192.168.0.0/16",
    ];
}

+ (instancetype)blankProfileNamed:(NSString *)name {
    BrowserProxyProfile *p = [[BrowserProxyProfile alloc] init];
    p.profileID = [[NSUUID UUID] UUIDString];
    p.name = name.length ? name : @"未命名代理";
    p.mode = BrowserProxyProfileModeManual;
    p.http = [BrowserProxyEndpoint disabledEndpoint];
    p.https = [BrowserProxyEndpoint disabledEndpoint];
    p.socks = [BrowserProxyEndpoint disabledEndpoint];
    p.bypass = [self defaultBypassList];
    p.syncHTTPToHTTPS = YES;
    NSTimeInterval now = [NSDate date].timeIntervalSince1970;
    p.createdAt = now;
    p.updatedAt = now;
    return p;
}

+ (NSArray<BrowserProxyProfile *> *)builtinTemplateProfiles {
    BrowserProxyProfile *http7890 = [self blankProfileNamed:@"本机 HTTP 7890"];
    http7890.http.enabled = YES;
    http7890.http.host = @"127.0.0.1";
    http7890.http.port = 7890;
    http7890.https.enabled = YES;
    http7890.https.host = @"127.0.0.1";
    http7890.https.port = 7890;

    BrowserProxyProfile *socks7890 = [self blankProfileNamed:@"本机 SOCKS 7890"];
    socks7890.socks.enabled = YES;
    socks7890.socks.host = @"127.0.0.1";
    socks7890.socks.port = 7890;

    BrowserProxyProfile *charles = [self blankProfileNamed:@"Charles 8888"];
    charles.http.enabled = YES;
    charles.http.host = @"127.0.0.1";
    charles.http.port = 8888;
    charles.https.enabled = YES;
    charles.https.host = @"127.0.0.1";
    charles.https.port = 8888;

    return @[http7890, socks7890, charles];
}

+ (instancetype)profileWithDictionary:(NSDictionary *)dict {
    BrowserProxyProfile *p = [self blankProfileNamed:@"代理"];
    if (![dict isKindOfClass:[NSDictionary class]]) {
        return p;
    }
    NSString *pid = dict[@"id"];
    if ([pid isKindOfClass:[NSString class]] && pid.length > 0) {
        p.profileID = pid;
    }
    NSString *name = dict[@"name"];
    if ([name isKindOfClass:[NSString class]] && name.length > 0) {
        p.name = name;
    }
    NSString *mode = dict[@"mode"];
    if ([mode isKindOfClass:[NSString class]] && [mode isEqualToString:@"pac"]) {
        p.mode = BrowserProxyProfileModePACURL;
    } else {
        p.mode = BrowserProxyProfileModeManual;
    }
    p.http = [BrowserProxyEndpoint endpointWithDictionary:dict[@"http"]];
    p.https = [BrowserProxyEndpoint endpointWithDictionary:dict[@"https"]];
    p.socks = [BrowserProxyEndpoint endpointWithDictionary:dict[@"socks"]];
    if ([dict[@"pacURL"] isKindOfClass:[NSString class]]) {
        p.pacURL = dict[@"pacURL"];
    }
    if ([dict[@"bypass"] isKindOfClass:[NSArray class]]) {
        NSMutableArray<NSString *> *items = [NSMutableArray array];
        for (id obj in dict[@"bypass"]) {
            if ([obj isKindOfClass:[NSString class]] && [(NSString *)obj length] > 0) {
                [items addObject:obj];
            }
        }
        p.bypass = items;
    }
    if (dict[@"syncHTTPToHTTPS"] != nil) {
        p.syncHTTPToHTTPS = [dict[@"syncHTTPToHTTPS"] boolValue];
    }
    p.createdAt = [dict[@"createdAt"] doubleValue];
    p.updatedAt = [dict[@"updatedAt"] doubleValue];
    return p;
}

- (NSDictionary *)dictionaryRepresentation {
    NSString *mode = (self.mode == BrowserProxyProfileModePACURL) ? @"pac" : @"manual";
    return @{
        @"id": self.profileID ?: @"",
        @"name": self.name ?: @"",
        @"mode": mode,
        @"http": [self.http dictionaryRepresentation],
        @"https": [self.https dictionaryRepresentation],
        @"socks": [self.socks dictionaryRepresentation],
        @"pacURL": self.pacURL ?: [NSNull null],
        @"bypass": self.bypass ?: @[],
        @"syncHTTPToHTTPS": @(self.syncHTTPToHTTPS),
        @"createdAt": @(self.createdAt),
        @"updatedAt": @(self.updatedAt),
    };
}

- (nullable NSString *)summaryLine {
    if (self.mode == BrowserProxyProfileModePACURL) {
        return self.pacURL.length ? [NSString stringWithFormat:@"PAC · %@", self.pacURL] : @"PAC（未填 URL）";
    }
    NSMutableArray<NSString *> *parts = [NSMutableArray array];
    if (self.socks.enabled && self.socks.host.length && self.socks.port > 0) {
        [parts addObject:[NSString stringWithFormat:@"SOCKS %@:%ld", self.socks.host, (long)self.socks.port]];
    }
    if (self.http.enabled && self.http.host.length && self.http.port > 0) {
        [parts addObject:[NSString stringWithFormat:@"HTTP %@:%ld", self.http.host, (long)self.http.port]];
    }
    if (!self.syncHTTPToHTTPS && self.https.enabled && self.https.host.length && self.https.port > 0) {
        [parts addObject:[NSString stringWithFormat:@"HTTPS %@:%ld", self.https.host, (long)self.https.port]];
    }
    return parts.count ? [parts componentsJoinedByString:@" · "] : @"未配置主机";
}

- (BOOL)isValid:(NSError **)error {
    if (self.name.length == 0) {
        if (error) {
            *error = [NSError errorWithDomain:@"MeoBrowserProxy" code:1
                                     userInfo:@{NSLocalizedDescriptionKey: @"请填写档案名称"}];
        }
        return NO;
    }
    if (self.mode == BrowserProxyProfileModePACURL) {
        if (self.pacURL.length == 0) {
            if (error) {
                *error = [NSError errorWithDomain:@"MeoBrowserProxy" code:2
                                         userInfo:@{NSLocalizedDescriptionKey: @"请填写 PAC URL"}];
            }
            return NO;
        }
        return YES;
    }
    BOOL any = (self.http.enabled && self.http.host.length && self.http.port > 0)
        || (self.https.enabled && self.https.host.length && self.https.port > 0)
        || (self.socks.enabled && self.socks.host.length && self.socks.port > 0);
    if (!any) {
        if (error) {
            *error = [NSError errorWithDomain:@"MeoBrowserProxy" code:3
                                     userInfo:@{NSLocalizedDescriptionKey: @"请至少启用并填写一组代理（HTTP / HTTPS / SOCKS）"}];
        }
        return NO;
    }
    return YES;
}

- (id)copyWithZone:(NSZone *)zone {
    BrowserProxyProfile *c = [[BrowserProxyProfile allocWithZone:zone] init];
    c.profileID = self.profileID;
    c.name = self.name;
    c.mode = self.mode;
    c.http = [self.http copy];
    c.https = [self.https copy];
    c.socks = [self.socks copy];
    c.pacURL = self.pacURL;
    c.bypass = [self.bypass copy];
    c.syncHTTPToHTTPS = self.syncHTTPToHTTPS;
    c.createdAt = self.createdAt;
    c.updatedAt = self.updatedAt;
    return c;
}

@end
