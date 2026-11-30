#import "MeoSkillStore.h"
#import "MeoSkill.h"
#import "MeoSkillSecurityScanner.h"
#import "MeoSkillZIPExtractor.h"
#import "AIPageContextRecipe.h"
#import "AIPageContextBundle.h"

NSNotificationName const MeoSkillStoreDidChangeNotification = @"MeoSkillStoreDidChangeNotification";

@interface MeoSkillStore ()
@property (nonatomic, strong) NSMutableDictionary<NSString *, MeoSkill *> *byId;
@end

@implementation MeoSkillStore

+ (MeoSkillStore *)sharedStore {
    static MeoSkillStore *store;
    static dispatch_once_t once;
    dispatch_once(&once, ^{
        store = [[MeoSkillStore alloc] init];
        [store ensureBundledSkillsInstalled];
        [store reloadFromDisk];
    });
    return store;
}

- (instancetype)init {
    self = [super init];
    if (self) {
        _byId = [NSMutableDictionary dictionary];
    }
    return self;
}

- (NSString *)skillsRoot {
    NSString *base = NSSearchPathForDirectoriesInDomains(NSApplicationSupportDirectory, NSUserDomainMask, YES).firstObject;
    NSString *dir = [base stringByAppendingPathComponent:@"MeoBrowser/AIAssistant/Skills"];
    [[NSFileManager defaultManager] createDirectoryAtPath:dir withIntermediateDirectories:YES attributes:nil error:nil];
    return dir;
}

- (NSString *)packagesDir {
    NSString *dir = [[self skillsRoot] stringByAppendingPathComponent:@"packages"];
    [[NSFileManager defaultManager] createDirectoryAtPath:dir withIntermediateDirectories:YES attributes:nil error:nil];
    return dir;
}

- (NSString *)indexPath {
    return [[self skillsRoot] stringByAppendingPathComponent:@"index.json"];
}

- (NSString *)packagePathForSkillId:(NSString *)skillId {
    return [[self packagesDir] stringByAppendingPathComponent:skillId];
}

- (NSString *)skillMarkdownPathForSkillId:(NSString *)skillId {
    return [[self packagePathForSkillId:skillId] stringByAppendingPathComponent:@"SKILL.md"];
}

#pragma mark - Bundled

- (NSArray<NSDictionary *> *)bundledSkillSpecs {
    // 浏览向内置：绑定现有 Recipe，SKILL.md 仅作说明与市场兼容壳
    return @[
        @{
            @"id": @"summarize-page",
            @"title": @"总结本页",
            @"description": @"用简体中文总结当前网页正文：先给加粗核心，再列要点。浏览时快速抓住文章主旨。",
            @"recipeId": AIPageContextRecipeIDSummarizePage,
            @"autoSend": @YES,
            @"starred": @YES,
            @"autoAttach": @[ AIPageContextLayerMeta, AIPageContextLayerArticle ],
            @"body":
                @"# 总结本页\n\n"
                @"你是网页阅读助手。只依据用户提供的页面引用作答，不要臆造。\n\n"
                @"## 回复结构\n\n"
                @"1. **核心**：1～2 句最重要结论，整段 Markdown 加粗，约 40～80 字。\n"
                @"2. **要点**：空一行后分条列出其余关键事实与结论。\n",
        },
        @{
            @"id": @"ask-page",
            @"title": @"问答本页",
            @"description": @"基于当前网页正文回答问题；先填入提示，可编辑后再发送。",
            @"recipeId": AIPageContextRecipeIDAskPage,
            @"autoSend": @NO,
            @"starred": @YES,
            @"autoAttach": @[ AIPageContextLayerMeta, AIPageContextLayerArticle ],
            @"userPrompt": @"请根据该网页正文回答：",
            @"body":
                @"# 问答本页\n\n"
                @"你是网页问答助手。只使用引用中的页面内容作答；"
                @"若信息不足，明确说明缺什么，不要编造。\n",
        },
        @{
            @"id": @"investment-thesis",
            @"title": @"投研速览",
            @"description": @"对当前页做投资逻辑速览：标的、逻辑、风险与待核实点（非投资建议）。",
            @"recipeId": AIPageContextRecipeIDInvestmentThesis,
            @"autoSend": @YES,
            @"starred": @YES,
            @"autoAttach": @[ AIPageContextLayerMeta, AIPageContextLayerArticle ],
            @"body":
                @"# 投研速览\n\n"
                @"基于页面公开信息整理投资相关要点。文末必须免责："
                @"以上为信息整理与逻辑推演，不构成投资建议。\n",
        },
    ];
}

- (NSString *)skillMarkdownForSpec:(NSDictionary *)spec {
    NSString *sid = spec[@"id"] ?: @"";
    NSString *desc = spec[@"description"] ?: @"";
    NSString *recipeId = spec[@"recipeId"] ?: @"";
    NSArray *attach = [spec[@"autoAttach"] isKindOfClass:[NSArray class]] ? spec[@"autoAttach"] : @[];
    NSString *attachStr = [attach componentsJoinedByString:@","];
    BOOL autoSend = [spec[@"autoSend"] boolValue];
    NSString *userPrompt = [spec[@"userPrompt"] isKindOfClass:[NSString class]] ? spec[@"userPrompt"] : @"";
    NSString *body = spec[@"body"] ?: @"# Skill\n";
    NSMutableString *md = [NSMutableString string];
    [md appendString:@"---\n"];
    [md appendFormat:@"name: %@\n", sid];
    [md appendFormat:@"description: %@\n", desc];
    [md appendString:@"license: MIT\n"];
    [md appendString:@"metadata:\n"];
    [md appendString:@"  meo.version: \"1.0.0\"\n"];
    [md appendString:@"  meo.locale: \"zh-Hans\"\n"];
    [md appendString:@"  meo.source: \"bundled\"\n"];
    if (recipeId.length) [md appendFormat:@"  meo.recipeId: %@\n", recipeId];
    if (attachStr.length) [md appendFormat:@"  meo.autoAttach: %@\n", attachStr];
    [md appendFormat:@"  meo.autoSend: \"%@\"\n", autoSend ? @"true" : @"false"];
    [md appendString:@"  meo.showInSidebar: \"false\"\n"];
    if (userPrompt.length) [md appendFormat:@"  meo.userPrompt: \"%@\"\n", userPrompt];
    [md appendString:@"---\n\n"];
    [md appendString:body];
    if (![body hasSuffix:@"\n"]) [md appendString:@"\n"];
    return md;
}

- (void)ensureBundledSkillsInstalled {
    NSFileManager *fm = NSFileManager.defaultManager;
    for (NSDictionary *spec in [self bundledSkillSpecs]) {
        NSString *sid = spec[@"id"];
        if (sid.length == 0) continue;
        NSString *pkg = [self packagePathForSkillId:sid];
        NSString *mdPath = [self skillMarkdownPathForSkillId:sid];
        if (![fm fileExistsAtPath:mdPath]) {
            [fm createDirectoryAtPath:pkg withIntermediateDirectories:YES attributes:nil error:nil];
            NSString *md = [self skillMarkdownForSpec:spec];
            [md writeToFile:mdPath atomically:YES encoding:NSUTF8StringEncoding error:nil];
        }
    }
    // 合并 index：保证内置项存在
    NSMutableDictionary *index = [[self readIndexFile] mutableCopy] ?: [NSMutableDictionary dictionary];
    NSMutableArray *skills = nil;
    if ([index[@"skills"] isKindOfClass:[NSArray class]]) {
        skills = [index[@"skills"] mutableCopy];
    }
    if (!skills) skills = [NSMutableArray array];
    NSMutableSet *seen = [NSMutableSet set];
    for (id e in skills) {
        if ([e isKindOfClass:[NSDictionary class]] && [e[@"id"] isKindOfClass:[NSString class]]) {
            [seen addObject:e[@"id"]];
        }
    }
    BOOL changed = NO;
    for (NSDictionary *spec in [self bundledSkillSpecs]) {
        NSString *sid = spec[@"id"];
        if ([seen containsObject:sid]) continue;
        MeoSkill *parsed = [self parsePackageSkillId:sid];
        if (!parsed) continue;
        parsed.bundled = YES;
        parsed.starred = [spec[@"starred"] boolValue];
        parsed.packagePath = [self packagePathForSkillId:sid];
        [skills addObject:[parsed indexEntry]];
        changed = YES;
    }
    if (changed || ![[NSFileManager defaultManager] fileExistsAtPath:[self indexPath]]) {
        index[@"skills"] = skills;
        index[@"version"] = @1;
        [self writeIndexFile:index];
    }
}

- (nullable MeoSkill *)parsePackageSkillId:(NSString *)skillId {
    NSString *path = [self skillMarkdownPathForSkillId:skillId];
    NSString *md = [NSString stringWithContentsOfFile:path encoding:NSUTF8StringEncoding error:nil];
    if (!md.length) return nil;
    NSError *err = nil;
    MeoSkill *s = [MeoSkill skillByParsingSKILLMarkdown:md
                                            packagePath:[self packagePathForSkillId:skillId]
                                                  error:&err];
    return s;
}

#pragma mark - Index I/O

- (NSDictionary *)readIndexFile {
    NSData *data = [NSData dataWithContentsOfFile:[self indexPath]];
    if (!data) return @{};
    id obj = [NSJSONSerialization JSONObjectWithData:data options:0 error:nil];
    return [obj isKindOfClass:[NSDictionary class]] ? obj : @{};
}

- (void)writeIndexFile:(NSDictionary *)index {
    NSData *data = [NSJSONSerialization dataWithJSONObject:index options:NSJSONWritingPrettyPrinted error:nil];
    if (data) [data writeToFile:[self indexPath] atomically:YES];
}

- (void)persistIndexFromMemory {
    NSMutableArray *entries = [NSMutableArray array];
    for (MeoSkill *s in [self allSkills]) {
        [entries addObject:[s indexEntry]];
    }
    [self writeIndexFile:@{ @"version": @1, @"skills": entries }];
}

- (void)notify {
    [[NSNotificationCenter defaultCenter] postNotificationName:MeoSkillStoreDidChangeNotification object:self];
}

- (void)reloadFromDisk {
    [self.byId removeAllObjects];
    NSDictionary *index = [self readIndexFile];
    NSArray *entries = [index[@"skills"] isKindOfClass:[NSArray class]] ? index[@"skills"] : @[];
    for (id e in entries) {
        if (![e isKindOfClass:[NSDictionary class]]) continue;
        MeoSkill *s = [MeoSkill skillFromIndexEntry:e];
        if (s.skillId.length == 0) continue;
        if (s.packagePath.length == 0) {
            s.packagePath = [self packagePathForSkillId:s.skillId];
        }
        // 用包内 frontmatter 刷新描述/ recipe（安装后可更新）
        MeoSkill *full = [self parsePackageSkillId:s.skillId];
        if (full) {
            full.starred = s.starred;
            full.enabled = s.enabled;
            full.lastUsedAt = s.lastUsedAt;
            full.bundled = s.bundled || [full.source isEqualToString:@"bundled"];
            full.packagePath = s.packagePath;
            self.byId[full.skillId] = full;
        } else {
            self.byId[s.skillId] = s;
        }
    }
}

#pragma mark - Queries

- (NSComparator)meo_skillComparator {
    return ^NSComparisonResult(MeoSkill *a, MeoSkill *b) {
        if (a.enabled != b.enabled) return a.enabled ? NSOrderedAscending : NSOrderedDescending;
        if (a.starred != b.starred) return a.starred ? NSOrderedAscending : NSOrderedDescending;
        NSDate *da = a.lastUsedAt;
        NSDate *db = b.lastUsedAt;
        if (da && db) {
            NSComparisonResult c = [db compare:da];
            if (c != NSOrderedSame) return c;
        } else if (da && !db) {
            return NSOrderedAscending;
        } else if (!da && db) {
            return NSOrderedDescending;
        }
        return [a.title localizedStandardCompare:b.title];
    };
}

- (NSArray<MeoSkill *> *)allSkills {
    return [self.byId.allValues sortedArrayUsingComparator:[self meo_skillComparator]];
}

- (NSArray<MeoSkill *> *)enabledSkills {
    NSMutableArray *out = [NSMutableArray array];
    for (MeoSkill *s in [self allSkills]) {
        if (s.enabled) [out addObject:s];
    }
    return out;
}

- (NSArray<MeoSkill *> *)starredSkills {
    NSMutableArray *out = [NSMutableArray array];
    for (MeoSkill *s in [self allSkills]) {
        if (s.starred) [out addObject:s];
    }
    return out;
}

- (NSArray<MeoSkill *> *)starredEnabledSkills {
    NSMutableArray *out = [NSMutableArray array];
    for (MeoSkill *s in [self allSkills]) {
        if (s.starred && s.enabled) [out addObject:s];
    }
    return out;
}

- (NSArray<MeoSkill *> *)recentSkillsLimit:(NSUInteger)limit {
    NSArray *all = [[self allSkills] sortedArrayUsingComparator:^NSComparisonResult(MeoSkill *a, MeoSkill *b) {
        NSDate *da = a.lastUsedAt ?: [NSDate dateWithTimeIntervalSince1970:0];
        NSDate *db = b.lastUsedAt ?: [NSDate dateWithTimeIntervalSince1970:0];
        return [db compare:da];
    }];
    if (all.count <= limit) return all;
    return [all subarrayWithRange:NSMakeRange(0, limit)];
}

- (MeoSkill *)skillWithId:(NSString *)skillId {
    if (skillId.length == 0) return nil;
    return self.byId[skillId];
}

- (MeoSkill *)loadFullSkillWithId:(NSString *)skillId {
    MeoSkill *cached = [self skillWithId:skillId];
    MeoSkill *full = [self parsePackageSkillId:skillId];
    if (!full) return cached;
    if (cached) {
        full.starred = cached.starred;
        full.enabled = cached.enabled;
        full.lastUsedAt = cached.lastUsedAt;
        full.bundled = cached.bundled;
    }
    full.packagePath = [self packagePathForSkillId:skillId];
    self.byId[skillId] = full;
    return full;
}

- (void)setStarred:(BOOL)starred forSkillId:(NSString *)skillId {
    MeoSkill *s = [self skillWithId:skillId];
    if (!s || s.starred == starred) return;
    s.starred = starred;
    // 星标即视为希望出现在侧栏快捷行
    if (starred) s.showInSidebar = YES;
    [self persistIndexFromMemory];
    [self notify];
}

- (void)setEnabled:(BOOL)enabled forSkillId:(NSString *)skillId {
    MeoSkill *s = [self skillWithId:skillId];
    if (!s || s.enabled == enabled) return;
    s.enabled = enabled;
    [self persistIndexFromMemory];
    [self notify];
}

- (BOOL)uninstallSkillId:(NSString *)skillId error:(NSError *__autoreleasing *)error {
    MeoSkill *s = [self skillWithId:skillId];
    if (!s) {
        if (error) {
            *error = [NSError errorWithDomain:@"MeoSkillStore" code:1
                                     userInfo:@{ NSLocalizedDescriptionKey: @"技能不存在" }];
        }
        return NO;
    }
    if (s.bundled) {
        // 内置不可删包，改为禁用并取消星标
        s.enabled = NO;
        s.starred = NO;
        [self persistIndexFromMemory];
        [self notify];
        return YES;
    }
    NSString *pkg = s.packagePath.length ? s.packagePath : [self packagePathForSkillId:skillId];
    NSError *rmErr = nil;
    if (pkg.length && [[NSFileManager defaultManager] fileExistsAtPath:pkg]) {
        if (![[NSFileManager defaultManager] removeItemAtPath:pkg error:&rmErr]) {
            if (error) *error = rmErr;
            return NO;
        }
    }
    [self.byId removeObjectForKey:skillId];
    [self persistIndexFromMemory];
    [self notify];
    return YES;
}

- (void)touchLastUsedForSkillId:(NSString *)skillId {
    MeoSkill *s = [self skillWithId:skillId];
    if (!s) return;
    s.lastUsedAt = [NSDate date];
    [self persistIndexFromMemory];
    [self notify];
}

- (BOOL)installPackageAtPath:(NSString *)packagePath
                 preferredId:(NSString *)preferredId
                       error:(NSError *__autoreleasing *)error {
    if (packagePath.length == 0) {
        if (error) {
            *error = [NSError errorWithDomain:@"MeoSkillStore" code:10
                                     userInfo:@{ NSLocalizedDescriptionKey: @"无效包路径" }];
        }
        return NO;
    }
    NSString *mdPath = [packagePath stringByAppendingPathComponent:@"SKILL.md"];
    NSString *md = [NSString stringWithContentsOfFile:mdPath encoding:NSUTF8StringEncoding error:error];
    if (!md.length) {
        if (error && !*error) {
            *error = [NSError errorWithDomain:@"MeoSkillStore" code:11
                                     userInfo:@{ NSLocalizedDescriptionKey: @"缺少 SKILL.md" }];
        }
        return NO;
    }
    MeoSkill *parsed = [MeoSkill skillByParsingSKILLMarkdown:md packagePath:packagePath error:error];
    if (!parsed) return NO;

    NSString *sid = preferredId.length ? preferredId : parsed.skillId;
    if (sid.length == 0) {
        if (error) {
            *error = [NSError errorWithDomain:@"MeoSkillStore" code:12
                                     userInfo:@{ NSLocalizedDescriptionKey: @"技能 id 无效" }];
        }
        return NO;
    }
    // 内置 id 不允许被市场覆盖包文件（可更新元数据以外的同名会被拒绝）
    MeoSkill *existing = [self skillWithId:sid];
    if (existing.bundled) {
        if (error) {
            *error = [NSError errorWithDomain:@"MeoSkillStore" code:13
                                     userInfo:@{ NSLocalizedDescriptionKey: @"不能覆盖内置技能，请换用其它 id" }];
        }
        return NO;
    }

    parsed.skillId = sid;
    NSString *dest = [self packagePathForSkillId:sid];
    NSFileManager *fm = NSFileManager.defaultManager;
    NSError *io = nil;
    if ([fm fileExistsAtPath:dest]) {
        if (![fm removeItemAtPath:dest error:&io]) {
            if (error) *error = io;
            return NO;
        }
    }
    if (![fm copyItemAtPath:packagePath toPath:dest error:&io]) {
        if (error) *error = io;
        return NO;
    }

    BOOL wasStarred = existing.starred;
    BOOL wasEnabled = existing ? existing.enabled : YES;
    NSDate *lastUsed = existing.lastUsedAt;

    parsed.packagePath = dest;
    parsed.bundled = NO;
    parsed.starred = wasStarred;
    parsed.enabled = wasEnabled;
    parsed.lastUsedAt = lastUsed;
    if (!parsed.source.length) parsed.source = @"market";

    self.byId[sid] = parsed;
    [self persistIndexFromMemory];
    [self notify];
    return YES;
}

- (MeoSkill *)importLocalPackageAtURL:(NSURL *)url error:(NSError *__autoreleasing *)error {
    if (!url.isFileURL || url.path.length == 0) {
        if (error) {
            *error = [NSError errorWithDomain:@"MeoSkillStore" code:20
                                     userInfo:@{ NSLocalizedDescriptionKey: @"请选择本地文件或文件夹" }];
        }
        return nil;
    }
    NSFileManager *fm = NSFileManager.defaultManager;
    BOOL isDir = NO;
    if (![fm fileExistsAtPath:url.path isDirectory:&isDir]) {
        if (error) {
            *error = [NSError errorWithDomain:@"MeoSkillStore" code:21
                                     userInfo:@{ NSLocalizedDescriptionKey: @"路径不存在" }];
        }
        return nil;
    }

    NSString *packagePath = nil;
    NSString *cleanupRoot = nil;
    NSString *ext = url.pathExtension.lowercaseString;

    if (!isDir && [ext isEqualToString:@"zip"]) {
        NSString *tmp = [NSTemporaryDirectory() stringByAppendingPathComponent:
                         [NSString stringWithFormat:@"meo-skill-import-%@", NSUUID.UUID.UUIDString]];
        cleanupRoot = tmp;
        NSURL *extracted = [MeoSkillZIPExtractor extractZipAtURL:url
                                                     toDirectory:[NSURL fileURLWithPath:tmp]
                                                           error:error];
        if (!extracted) return nil;
        packagePath = extracted.path;
    } else if (isDir) {
        NSString *md = [url.path stringByAppendingPathComponent:@"SKILL.md"];
        if ([fm fileExistsAtPath:md]) {
            packagePath = url.path;
        } else {
            // 允许选中含唯一子目录的父文件夹
            NSArray *children = [fm contentsOfDirectoryAtPath:url.path error:nil];
            for (NSString *name in children ?: @[]) {
                if ([name hasPrefix:@"."]) continue;
                NSString *child = [url.path stringByAppendingPathComponent:name];
                BOOL childDir = NO;
                if ([fm fileExistsAtPath:child isDirectory:&childDir] && childDir &&
                    [fm fileExistsAtPath:[child stringByAppendingPathComponent:@"SKILL.md"]]) {
                    packagePath = child;
                    break;
                }
            }
        }
    } else if ([url.lastPathComponent.lowercaseString isEqualToString:@"skill.md"] ||
               [ext isEqualToString:@"md"]) {
        // 单文件 SKILL.md → 临时包
        NSString *tmp = [NSTemporaryDirectory() stringByAppendingPathComponent:
                         [NSString stringWithFormat:@"meo-skill-md-%@", NSUUID.UUID.UUIDString]];
        cleanupRoot = tmp;
        [fm createDirectoryAtPath:tmp withIntermediateDirectories:YES attributes:nil error:nil];
        NSError *io = nil;
        if (![fm copyItemAtPath:url.path toPath:[tmp stringByAppendingPathComponent:@"SKILL.md"] error:&io]) {
            if (error) *error = io;
            return nil;
        }
        packagePath = tmp;
    }

    if (!packagePath.length) {
        if (error) {
            *error = [NSError errorWithDomain:@"MeoSkillStore" code:22
                                     userInfo:@{ NSLocalizedDescriptionKey: @"未找到 SKILL.md（请选 ZIP、文件夹或 SKILL.md）" }];
        }
        return nil;
    }

    NSError *scanErr = nil;
    if (![MeoSkillSecurityScanner.sharedScanner scanPackageAtPath:packagePath error:&scanErr]) {
        if (cleanupRoot) [fm removeItemAtPath:cleanupRoot error:nil];
        if (error) *error = scanErr;
        return nil;
    }

    MeoSkill *parsed = [self parseSkillMarkdownAtPackagePath:packagePath];
    NSString *sid = parsed.skillId;
    if (!sid.length) {
        if (cleanupRoot) [fm removeItemAtPath:cleanupRoot error:nil];
        if (error) {
            *error = [NSError errorWithDomain:@"MeoSkillStore" code:23
                                     userInfo:@{ NSLocalizedDescriptionKey: @"无法解析技能 id" }];
        }
        return nil;
    }

    BOOL ok = [self installPackageAtPath:packagePath preferredId:sid error:error];
    if (cleanupRoot) [fm removeItemAtPath:cleanupRoot error:nil];
    if (!ok) return nil;
    return [self skillWithId:sid];
}

- (nullable MeoSkill *)parseSkillMarkdownAtPackagePath:(NSString *)packagePath {
    NSString *mdPath = [packagePath stringByAppendingPathComponent:@"SKILL.md"];
    NSString *md = [NSString stringWithContentsOfFile:mdPath encoding:NSUTF8StringEncoding error:nil];
    if (!md.length) return nil;
    return [MeoSkill skillByParsingSKILLMarkdown:md packagePath:packagePath error:nil];
}

- (NSString *)referencesMarkdownForSkillId:(NSString *)skillId maxChars:(NSUInteger)maxChars {
    if (skillId.length == 0) return @"";
    NSString *pkg = [self packagePathForSkillId:skillId];
    NSString *refDir = [pkg stringByAppendingPathComponent:@"references"];
    NSFileManager *fm = NSFileManager.defaultManager;
    BOOL isDir = NO;
    if (![fm fileExistsAtPath:refDir isDirectory:&isDir] || !isDir) return @"";

    NSArray *names = [[fm contentsOfDirectoryAtPath:refDir error:nil]
                      sortedArrayUsingSelector:@selector(localizedStandardCompare:)];
    NSMutableString *out = [NSMutableString string];
    NSUInteger budget = maxChars > 0 ? maxChars : 8000;
    for (NSString *name in names ?: @[]) {
        if ([name hasPrefix:@"."]) continue;
        NSString *ext = name.pathExtension.lowercaseString;
        if (![@[ @"md", @"txt", @"json", @"yaml", @"yml" ] containsObject:ext] &&
            ![name.lowercaseString isEqualToString:@"readme"]) {
            continue;
        }
        NSString *full = [refDir stringByAppendingPathComponent:name];
        NSString *text = [NSString stringWithContentsOfFile:full encoding:NSUTF8StringEncoding error:nil];
        if (!text.length) continue;
        if (out.length == 0) {
            [out appendString:@"\n\n## Skill references（只读参考）\n"];
        }
        NSString *header = [NSString stringWithFormat:@"\n### %@\n\n", name];
        if (out.length + header.length >= budget) break;
        [out appendString:header];
        NSUInteger remain = budget > out.length ? budget - out.length : 0;
        if (remain == 0) break;
        if (text.length <= remain) {
            [out appendString:text];
            if (![text hasSuffix:@"\n"]) [out appendString:@"\n"];
        } else {
            [out appendString:[text substringToIndex:remain]];
            [out appendString:@"\n…（已截断）\n"];
            break;
        }
    }
    return out;
}

@end
