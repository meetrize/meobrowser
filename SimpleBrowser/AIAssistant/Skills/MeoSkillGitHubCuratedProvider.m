#import "MeoSkillGitHubCuratedProvider.h"
#import "MeoSkillMarketItem.h"

@interface MeoSkillGitHubCuratedProvider ()
@property (nonatomic, copy) NSString *cachedDisplayName;
@property (nonatomic, copy, nullable) NSString *remoteIndexURL;
@property (nonatomic, strong) NSMutableDictionary<NSString *, MeoSkillMarketItem *> *byId;
@end

@implementation MeoSkillGitHubCuratedProvider

+ (instancetype)sharedProvider {
    static MeoSkillGitHubCuratedProvider *p;
    static dispatch_once_t once;
    dispatch_once(&once, ^{
        p = [[MeoSkillGitHubCuratedProvider alloc] init];
        p.allowNetwork = YES;
        [p reloadBundledIndex];
        [p loadDiskCacheIfAny];
    });
    return p;
}

- (instancetype)init {
    self = [super init];
    if (self) {
        _byId = [NSMutableDictionary dictionary];
        _cachedDisplayName = @"Meo 精选";
    }
    return self;
}

- (NSString *)providerId { return @"github-curated"; }
- (NSString *)displayName { return self.cachedDisplayName ?: @"Meo 精选"; }

- (NSString *)marketCacheDir {
    NSString *base = NSSearchPathForDirectoriesInDomains(NSApplicationSupportDirectory, NSUserDomainMask, YES).firstObject;
    NSString *dir = [base stringByAppendingPathComponent:@"MeoBrowser/AIAssistant/Skills/market-cache"];
    [[NSFileManager defaultManager] createDirectoryAtPath:dir withIntermediateDirectories:YES attributes:nil error:nil];
    return dir;
}

- (NSString *)cachedIndexPath {
    return [[self marketCacheDir] stringByAppendingPathComponent:@"curated-index.json"];
}

- (void)applyIndexDictionary:(NSDictionary *)root {
    if (![root isKindOfClass:[NSDictionary class]]) return;
    NSString *name = root[@"displayName"];
    if ([name isKindOfClass:[NSString class]] && name.length) self.cachedDisplayName = name;
    NSString *remote = root[@"remoteIndexURL"];
    if ([remote isKindOfClass:[NSString class]]) self.remoteIndexURL = remote;
    else self.remoteIndexURL = nil;

    NSArray *skills = root[@"skills"];
    if (![skills isKindOfClass:[NSArray class]]) return;
    NSMutableDictionary *next = [NSMutableDictionary dictionary];
    for (id raw in skills) {
        if (![raw isKindOfClass:[NSDictionary class]]) continue;
        MeoSkillMarketItem *item = [MeoSkillMarketItem itemFromDictionary:raw];
        if (!item) continue;
        next[item.skillId] = item;
    }
    if (next.count) self.byId = next;
}

- (void)reloadBundledIndex {
    NSString *path = [[NSBundle mainBundle] pathForResource:@"meo-skills-curated" ofType:@"json"];
    if (!path.length) {
        // 开发态：相对源码 Resources
        path = [[[NSBundle mainBundle] resourcePath]
                stringByAppendingPathComponent:@"AIAssistant/Skills/meo-skills-curated.json"];
    }
    // Makefile 将放到 Resources/AIAssistant/meo-skills-curated.json
    if (![[NSFileManager defaultManager] fileExistsAtPath:path ?: @""]) {
        path = [[[NSBundle mainBundle] resourcePath]
                stringByAppendingPathComponent:@"AIAssistant/meo-skills-curated.json"];
    }
    NSData *data = path.length ? [NSData dataWithContentsOfFile:path] : nil;
    if (!data) return;
    id obj = [NSJSONSerialization JSONObjectWithData:data options:0 error:nil];
    if ([obj isKindOfClass:[NSDictionary class]]) [self applyIndexDictionary:obj];
}

- (void)loadDiskCacheIfAny {
    NSData *data = [NSData dataWithContentsOfFile:[self cachedIndexPath]];
    if (!data) return;
    id obj = [NSJSONSerialization JSONObjectWithData:data options:0 error:nil];
    if ([obj isKindOfClass:[NSDictionary class]]) [self applyIndexDictionary:obj];
}

- (void)persistCacheDictionary:(NSDictionary *)root {
    NSData *data = [NSJSONSerialization dataWithJSONObject:root options:NSJSONWritingPrettyPrinted error:nil];
    if (data) [data writeToFile:[self cachedIndexPath] atomically:YES];
}

- (NSArray<MeoSkillMarketItem *> *)allCachedItems {
    return [self.byId.allValues sortedArrayUsingComparator:^NSComparisonResult(MeoSkillMarketItem *a, MeoSkillMarketItem *b) {
        return [a.title localizedStandardCompare:b.title];
    }];
}

- (void)search:(NSString *)query
         limit:(NSUInteger)limit
    completion:(void (^)(NSArray<MeoSkillMarketItem *> *, NSError *))completion {
    NSArray *all = [self allCachedItems];
    NSMutableArray *out = [NSMutableArray array];
    for (MeoSkillMarketItem *item in all) {
        if (![item matchesQuery:query ?: @""]) continue;
        [out addObject:item];
        if (limit > 0 && out.count >= limit) break;
    }
    if (completion) completion(out, nil);
}

- (void)fetchDetail:(NSString *)skillId
         completion:(void (^)(MeoSkillMarketItem *, NSError *))completion {
    MeoSkillMarketItem *item = skillId.length ? self.byId[skillId] : nil;
    if (!item) {
        NSError *err = [NSError errorWithDomain:@"MeoSkillMarket" code:404
                                       userInfo:@{ NSLocalizedDescriptionKey: @"市场中未找到该技能" }];
        if (completion) completion(nil, err);
        return;
    }
    if (completion) completion(item, nil);
}

- (void)downloadSkill:(NSString *)skillId
           completion:(void (^)(NSURL *, NSError *))completion {
    MeoSkillMarketItem *item = skillId.length ? self.byId[skillId] : nil;
    if (!item) {
        NSError *err = [NSError errorWithDomain:@"MeoSkillMarket" code:404
                                       userInfo:@{ NSLocalizedDescriptionKey: @"市场中未找到该技能" }];
        if (completion) completion(nil, err);
        return;
    }

    void (^finishWithMarkdown)(NSString *, NSError *) = ^(NSString *md, NSError *err) {
        if (err || md.length == 0) {
            if (completion) {
                completion(nil, err ?: [NSError errorWithDomain:@"MeoSkillMarket" code:2
                                                       userInfo:@{ NSLocalizedDescriptionKey: @"无法获取 SKILL.md" }]);
            }
            return;
        }
        NSString *tmp = [NSTemporaryDirectory() stringByAppendingPathComponent:
                         [NSString stringWithFormat:@"meo-skill-%@-%@", skillId, NSUUID.UUID.UUIDString]];
        NSError *io = nil;
        if (![[NSFileManager defaultManager] createDirectoryAtPath:tmp withIntermediateDirectories:YES attributes:nil error:&io]) {
            if (completion) completion(nil, io);
            return;
        }
        NSString *mdPath = [tmp stringByAppendingPathComponent:@"SKILL.md"];
        if (![md writeToFile:mdPath atomically:YES encoding:NSUTF8StringEncoding error:&io]) {
            if (completion) completion(nil, io);
            return;
        }
        if (completion) completion([NSURL fileURLWithPath:tmp], nil);
    };

    if (self.allowNetwork && item.downloadURL.length) {
        NSURL *url = [NSURL URLWithString:item.downloadURL];
        if (!url) {
            finishWithMarkdown(item.skillMarkdown, nil);
            return;
        }
        NSURLSessionDataTask *task = [[NSURLSession sharedSession] dataTaskWithURL:url
                                                                 completionHandler:^(NSData *data, NSURLResponse *resp, NSError *error) {
            dispatch_async(dispatch_get_main_queue(), ^{
                if (error || data.length == 0) {
                    // 回退内嵌
                    if (item.skillMarkdown.length) {
                        finishWithMarkdown(item.skillMarkdown, nil);
                    } else {
                        finishWithMarkdown(nil, error ?: [NSError errorWithDomain:@"MeoSkillMarket" code:3
                                                                         userInfo:@{ NSLocalizedDescriptionKey: @"下载失败且无离线副本" }]);
                    }
                    return;
                }
                NSString *md = [[NSString alloc] initWithData:data encoding:NSUTF8StringEncoding];
                finishWithMarkdown(md, nil);
            });
        }];
        [task resume];
        return;
    }

    if (item.skillMarkdown.length) {
        finishWithMarkdown(item.skillMarkdown, nil);
        return;
    }
    NSError *err = [NSError errorWithDomain:@"MeoSkillMarket" code:4
                                   userInfo:@{ NSLocalizedDescriptionKey: self.allowNetwork
            ? @"该技能无下载地址与离线副本"
            : @"已关闭联网市场，且该技能无离线副本" }];
    if (completion) completion(nil, err);
}

- (void)refreshFromRemoteIfNeededWithCompletion:(void (^)(NSError *))completion {
    if (!self.allowNetwork || self.remoteIndexURL.length == 0) {
        if (completion) completion(nil);
        return;
    }
    NSURL *url = [NSURL URLWithString:self.remoteIndexURL];
    if (!url) {
        if (completion) completion([NSError errorWithDomain:@"MeoSkillMarket" code:5
                                                   userInfo:@{ NSLocalizedDescriptionKey: @"远程索引 URL 无效" }]);
        return;
    }
    NSURLSessionDataTask *task = [[NSURLSession sharedSession] dataTaskWithURL:url
                                                             completionHandler:^(NSData *data, NSURLResponse *resp, NSError *error) {
        dispatch_async(dispatch_get_main_queue(), ^{
            if (error || data.length == 0) {
                if (completion) completion(error ?: [NSError errorWithDomain:@"MeoSkillMarket" code:6
                                                                    userInfo:@{ NSLocalizedDescriptionKey: @"刷新精选索引失败" }]);
                return;
            }
            id obj = [NSJSONSerialization JSONObjectWithData:data options:0 error:nil];
            if (![obj isKindOfClass:[NSDictionary class]]) {
                if (completion) completion([NSError errorWithDomain:@"MeoSkillMarket" code:7
                                                           userInfo:@{ NSLocalizedDescriptionKey: @"远程索引格式无效" }]);
                return;
            }
            [self applyIndexDictionary:obj];
            [self persistCacheDictionary:obj];
            if (completion) completion(nil);
        });
    }];
    [task resume];
}

@end
