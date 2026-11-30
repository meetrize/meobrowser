#import "MeoSkillBaseHTTPProvider.h"
#import "MeoSkillMarketItem.h"
#import "MeoSkillZIPExtractor.h"

@interface MeoSkillBaseHTTPProvider ()
@property (nonatomic, strong) NSMutableDictionary<NSString *, MeoSkillMarketItem *> *cache;
@end

@implementation MeoSkillBaseHTTPProvider

- (instancetype)initWithBaseURL:(NSString *)baseURL accessToken:(NSString *)token {
    self = [super init];
    if (self) {
        _baseURL = [self.class normalizedBaseURL:baseURL];
        _accessToken = [token copy];
        _allowNetwork = YES;
        _cache = [NSMutableDictionary dictionary];
    }
    return self;
}

- (instancetype)init {
    return [self initWithBaseURL:@"" accessToken:nil];
}

+ (NSString *)normalizedBaseURL:(NSString *)raw {
    NSString *s = [raw stringByTrimmingCharactersInSet:NSCharacterSet.whitespaceAndNewlineCharacterSet];
    while ([s hasSuffix:@"/"]) {
        s = [s substringToIndex:s.length - 1];
    }
    return s ?: @"";
}

- (void)setBaseURL:(NSString *)baseURL {
    _baseURL = [self.class normalizedBaseURL:baseURL];
}

- (NSString *)providerId { return @"skill-base"; }
- (NSString *)displayName {
    if (self.baseURL.length == 0) return @"Skill Base（未配置）";
    NSURL *u = [NSURL URLWithString:self.baseURL];
    NSString *host = u.host.length ? u.host : self.baseURL;
    return [NSString stringWithFormat:@"Skill Base · %@", host];
}

- (MeoSkillMarketItem *)cachedItemWithId:(NSString *)skillId {
    if (!skillId.length) return nil;
    return self.cache[skillId];
}

- (NSURLRequest *)requestForPath:(NSString *)path query:(NSDictionary<NSString *, NSString *> *)query {
    NSString *base = self.baseURL;
    if (base.length == 0) return nil;
    NSString *urlStr = [base stringByAppendingString:path];
    if (query.count) {
        NSURLComponents *comp = [NSURLComponents componentsWithString:urlStr];
        NSMutableArray *items = [NSMutableArray array];
        [query enumerateKeysAndObjectsUsingBlock:^(NSString *key, NSString *val, BOOL *stop) {
            (void)stop;
            [items addObject:[NSURLQueryItem queryItemWithName:key value:val]];
        }];
        comp.queryItems = items;
        urlStr = comp.URL.absoluteString ?: urlStr;
    }
    NSURL *url = [NSURL URLWithString:urlStr];
    if (!url) return nil;
    NSMutableURLRequest *req = [NSMutableURLRequest requestWithURL:url];
    req.HTTPMethod = @"GET";
    req.timeoutInterval = 30;
    [req setValue:@"application/json" forHTTPHeaderField:@"Accept"];
    if (self.accessToken.length) {
        [req setValue:[NSString stringWithFormat:@"Bearer %@", self.accessToken]
   forHTTPHeaderField:@"Authorization"];
    }
    return req;
}

- (NSError *)offlineError {
    return [NSError errorWithDomain:@"MeoSkillBase" code:1
                           userInfo:@{ NSLocalizedDescriptionKey: @"已关闭联网市场，无法访问 Skill Base" }];
}

- (NSError *)configError {
    return [NSError errorWithDomain:@"MeoSkillBase" code:2
                           userInfo:@{ NSLocalizedDescriptionKey: @"请先在设置中填写 Skill Base 地址" }];
}

- (MeoSkillMarketItem *)itemFromAPIDict:(NSDictionary *)dict {
    if (![dict isKindOfClass:[NSDictionary class]]) return nil;
    NSString *sid = dict[@"id"] ?: dict[@"skill_id"] ?: dict[@"name"];
    if (![sid isKindOfClass:[NSString class]] || sid.length == 0) return nil;
    MeoSkillMarketItem *item = [[MeoSkillMarketItem alloc] init];
    item.skillId = sid;
    NSString *name = dict[@"name"] ?: dict[@"title"];
    item.title = [name isKindOfClass:[NSString class]] && name.length ? name : sid;
    NSString *desc = dict[@"description"];
    item.skillDescription = [desc isKindOfClass:[NSString class]] ? desc : @"";
    NSString *ver = dict[@"latest_version"] ?: dict[@"version"];
    item.version = [ver isKindOfClass:[NSString class]] ? ver : nil;
    item.sourceLabel = @"skill-base";
    id owner = dict[@"owner"];
    if ([owner isKindOfClass:[NSDictionary class]] && [owner[@"username"] isKindOfClass:[NSString class]]) {
        item.author = owner[@"username"];
    }
    NSString *enc = [sid stringByAddingPercentEncodingWithAllowedCharacters:NSCharacterSet.URLPathAllowedCharacterSet];
    NSString *verPath = item.version.length ? item.version : @"latest";
    NSString *verEnc = [verPath stringByAddingPercentEncodingWithAllowedCharacters:NSCharacterSet.URLPathAllowedCharacterSet];
    item.downloadURL = [NSString stringWithFormat:@"%@/api/v1/skills/%@/versions/%@/download",
                        self.baseURL, enc ?: sid, verEnc ?: @"latest"];
    self.cache[sid] = item;
    return item;
}

- (void)search:(NSString *)query
         limit:(NSUInteger)limit
    completion:(void (^)(NSArray<MeoSkillMarketItem *> *, NSError *))completion {
    if (!self.allowNetwork) {
        if (completion) completion(nil, [self offlineError]);
        return;
    }
    if (self.baseURL.length == 0) {
        if (completion) completion(nil, [self configError]);
        return;
    }
    NSMutableDictionary *q = [NSMutableDictionary dictionary];
    if (query.length) q[@"q"] = query;
    NSURLRequest *req = [self requestForPath:@"/api/v1/skills" query:q];
    if (!req) {
        if (completion) completion(nil, [self configError]);
        return;
    }
    [[[NSURLSession sharedSession] dataTaskWithRequest:req
                                     completionHandler:^(NSData *data, NSURLResponse *resp, NSError *error) {
        dispatch_async(dispatch_get_main_queue(), ^{
            if (error) {
                if (completion) completion(nil, error);
                return;
            }
            NSHTTPURLResponse *http = (NSHTTPURLResponse *)resp;
            if ([http isKindOfClass:[NSHTTPURLResponse class]] && http.statusCode >= 400) {
                NSString *msg = [NSString stringWithFormat:@"Skill Base 返回 HTTP %ld", (long)http.statusCode];
                if (completion) {
                    completion(nil, [NSError errorWithDomain:@"MeoSkillBase" code:http.statusCode
                                                    userInfo:@{ NSLocalizedDescriptionKey: msg }]);
                }
                return;
            }
            id obj = data.length ? [NSJSONSerialization JSONObjectWithData:data options:0 error:nil] : nil;
            NSArray *rawList = nil;
            if ([obj isKindOfClass:[NSDictionary class]] && [obj[@"skills"] isKindOfClass:[NSArray class]]) {
                rawList = obj[@"skills"];
            } else if ([obj isKindOfClass:[NSArray class]]) {
                rawList = obj;
            }
            NSMutableArray *out = [NSMutableArray array];
            for (id raw in rawList ?: @[]) {
                MeoSkillMarketItem *item = [self itemFromAPIDict:raw];
                if (item) [out addObject:item];
                if (limit > 0 && out.count >= limit) break;
            }
            if (completion) completion(out, nil);
        });
    }] resume];
}

- (void)fetchDetail:(NSString *)skillId
         completion:(void (^)(MeoSkillMarketItem *, NSError *))completion {
    if (!self.allowNetwork) {
        if (completion) completion(nil, [self offlineError]);
        return;
    }
    if (self.baseURL.length == 0 || skillId.length == 0) {
        if (completion) completion(nil, [self configError]);
        return;
    }
    MeoSkillMarketItem *cached = self.cache[skillId];
    if (cached) {
        if (completion) completion(cached, nil);
        return;
    }
    NSString *enc = [skillId stringByAddingPercentEncodingWithAllowedCharacters:NSCharacterSet.URLPathAllowedCharacterSet];
    NSString *path = [NSString stringWithFormat:@"/api/v1/skills/%@", enc ?: skillId];
    NSURLRequest *req = [self requestForPath:path query:nil];
    [[[NSURLSession sharedSession] dataTaskWithRequest:req
                                     completionHandler:^(NSData *data, NSURLResponse *resp, NSError *error) {
        dispatch_async(dispatch_get_main_queue(), ^{
            if (error) {
                if (completion) completion(nil, error);
                return;
            }
            id obj = data.length ? [NSJSONSerialization JSONObjectWithData:data options:0 error:nil] : nil;
            MeoSkillMarketItem *item = [obj isKindOfClass:[NSDictionary class]] ? [self itemFromAPIDict:obj] : nil;
            if (!item) {
                if (completion) {
                    completion(nil, [NSError errorWithDomain:@"MeoSkillBase" code:404
                                                    userInfo:@{ NSLocalizedDescriptionKey: @"技能不存在" }]);
                }
                return;
            }
            if (completion) completion(item, nil);
        });
    }] resume];
}

- (void)downloadSkill:(NSString *)skillId
           completion:(void (^)(NSURL *, NSError *))completion {
    if (!self.allowNetwork) {
        if (completion) completion(nil, [self offlineError]);
        return;
    }
    if (self.baseURL.length == 0 || skillId.length == 0) {
        if (completion) completion(nil, [self configError]);
        return;
    }

    void (^downloadVersion)(NSString *) = ^(NSString *version) {
        NSString *enc = [skillId stringByAddingPercentEncodingWithAllowedCharacters:NSCharacterSet.URLPathAllowedCharacterSet];
        NSString *verEnc = [version stringByAddingPercentEncodingWithAllowedCharacters:NSCharacterSet.URLPathAllowedCharacterSet];
        NSString *path = [NSString stringWithFormat:@"/api/v1/skills/%@/versions/%@/download",
                          enc ?: skillId, verEnc ?: @"latest"];
        NSURLRequest *req = [self requestForPath:path query:nil];
        if (!req) {
            if (completion) completion(nil, [self configError]);
            return;
        }
        NSMutableURLRequest *mreq = [req mutableCopy];
        [mreq setValue:@"application/zip" forHTTPHeaderField:@"Accept"];
        [[[NSURLSession sharedSession] dataTaskWithRequest:mreq
                                         completionHandler:^(NSData *data, NSURLResponse *resp, NSError *error) {
            dispatch_async(dispatch_get_main_queue(), ^{
                if (error || data.length == 0) {
                    if (completion) {
                        completion(nil, error ?: [NSError errorWithDomain:@"MeoSkillBase" code:3
                                                                 userInfo:@{ NSLocalizedDescriptionKey: @"下载 ZIP 失败" }]);
                    }
                    return;
                }
                NSHTTPURLResponse *http = (NSHTTPURLResponse *)resp;
                if ([http isKindOfClass:[NSHTTPURLResponse class]] && http.statusCode >= 400) {
                    if (completion) {
                        completion(nil, [NSError errorWithDomain:@"MeoSkillBase" code:http.statusCode
                                                        userInfo:@{ NSLocalizedDescriptionKey:
                            [NSString stringWithFormat:@"下载失败 HTTP %ld", (long)http.statusCode] }]);
                    }
                    return;
                }
                NSString *tmpRoot = [NSTemporaryDirectory() stringByAppendingPathComponent:
                                     [NSString stringWithFormat:@"meo-skb-%@-%@", skillId, NSUUID.UUID.UUIDString]];
                NSString *zipPath = [tmpRoot stringByAppendingPathComponent:@"skill.zip"];
                NSString *extractDir = [tmpRoot stringByAppendingPathComponent:@"extract"];
                NSError *io = nil;
                [[NSFileManager defaultManager] createDirectoryAtPath:tmpRoot withIntermediateDirectories:YES attributes:nil error:&io];
                if (io || ![data writeToFile:zipPath options:NSDataWritingAtomic error:&io]) {
                    if (completion) completion(nil, io);
                    return;
                }
                NSURL *pkg = [MeoSkillZIPExtractor extractZipAtURL:[NSURL fileURLWithPath:zipPath]
                                                       toDirectory:[NSURL fileURLWithPath:extractDir]
                                                             error:&io];
                if (!pkg) {
                    [[NSFileManager defaultManager] removeItemAtPath:tmpRoot error:nil];
                    if (completion) completion(nil, io);
                    return;
                }
                if (completion) completion(pkg, nil);
            });
        }] resume];
    };

    MeoSkillMarketItem *cached = self.cache[skillId];
    if (cached.version.length) {
        downloadVersion(cached.version);
        return;
    }
    [self fetchDetail:skillId completion:^(MeoSkillMarketItem *item, NSError *error) {
        if (error) {
            // 仍尝试 latest
            downloadVersion(@"latest");
            return;
        }
        downloadVersion(item.version.length ? item.version : @"latest");
    }];
}

@end
