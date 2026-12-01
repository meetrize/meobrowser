#import "BrowserScraperAPIRunner.h"
#import "BrowserScraperValueTransform.h"

@interface BrowserScraperAPIRunner ()
@property (nonatomic, strong, nullable) BrowserScraperRecipe *recipe;
@property (nonatomic, weak, nullable) WKWebView *webView;
@property (nonatomic, assign, readwrite) BOOL running;
@property (nonatomic, assign, readwrite) BOOL trialMode;
@property (nonatomic, assign) BOOL cancelled;
@property (nonatomic, assign) NSInteger pageIndex;
@property (nonatomic, assign) NSInteger maxPages;
@property (nonatomic, strong) NSMutableArray<NSDictionary *> *mutableRows;
@property (nonatomic, strong) NSMutableArray<NSDictionary *> *mutableRawRows;
@property (nonatomic, strong) NSMutableSet<NSString *> *seenKeys;
@end

@implementation BrowserScraperAPIRunner

- (instancetype)init {
    self = [super init];
    if (self) {
        _mutableRows = [NSMutableArray array];
        _mutableRawRows = [NSMutableArray array];
        _seenKeys = [NSMutableSet set];
    }
    return self;
}

- (NSArray<NSDictionary *> *)previewRows {
    return [self.mutableRows copy];
}

- (NSArray<NSDictionary *> *)previewRawRows {
    return [self.mutableRawRows copy];
}

- (void)log:(NSString *)line {
    if ([self.delegate respondsToSelector:@selector(scraperAPIRunner:didLog:)]) {
        [self.delegate scraperAPIRunner:self didLog:line ?: @""];
    }
}

- (void)cancel {
    self.cancelled = YES;
    self.running = NO;
}

- (void)startWithRecipe:(BrowserScraperRecipe *)recipe
                webView:(WKWebView *)webView
              trialMode:(BOOL)trialMode {
    if (self.running) {
        [self log:@"已有接口任务在运行"];
        return;
    }
    if (!recipe || recipe.mode != BrowserScraperModeAPI) {
        [self finishWithError:[NSError errorWithDomain:@"BrowserScraperAPI" code:1
                                              userInfo:@{ NSLocalizedDescriptionKey: @"非 JSON 接口模式" }]];
        return;
    }
    if (!webView) {
        [self finishWithError:[NSError errorWithDomain:@"BrowserScraperAPI" code:2
                                              userInfo:@{ NSLocalizedDescriptionKey: @"无可用 WebView（请先打开同站标签页）" }]];
        return;
    }
    BrowserScraperAPIConfig *api = recipe.api ?: [BrowserScraperAPIConfig defaultConfig];
    if (api.requestURLTemplate.length == 0) {
        [self finishWithError:[NSError errorWithDomain:@"BrowserScraperAPI" code:3
                                              userInfo:@{ NSLocalizedDescriptionKey: @"未配置请求 URL 模板" }]];
        return;
    }

    self.recipe = [recipe copy];
    // API 模式强制复用资料，避免 ephemeral 丢 Cookie
    self.recipe.session = BrowserScraperSessionReuseProfile;
    self.webView = webView;
    self.trialMode = trialMode;
    self.cancelled = NO;
    self.running = YES;
    self.pageIndex = 0;
    [self.mutableRows removeAllObjects];
    [self.mutableRawRows removeAllObjects];
    [self.seenKeys removeAllObjects];

    NSInteger pages = MAX(1, recipe.pagination.maxPages);
    if (trialMode) pages = MIN(pages, 10);
    self.maxPages = pages;

    [self log:[NSString stringWithFormat:@"接口模式：最多 %ld 页 · pageSize=%ld · itemsPath=%@",
               (long)self.maxPages, (long)MAX(1, api.pageSize), api.itemsPath.length ? api.itemsPath : @"(根数组)"]];
    [self fetchNextPage];
}

- (void)fetchNextPage {
    if (self.cancelled) {
        [self finishWithError:[NSError errorWithDomain:@"BrowserScraperAPI" code:20
                                              userInfo:@{ NSLocalizedDescriptionKey: @"已取消" }]];
        return;
    }
    if (self.pageIndex >= self.maxPages) {
        [self finishWithError:nil];
        return;
    }
    if (self.recipe.pagination.maxRows > 0 && (NSInteger)self.mutableRows.count >= self.recipe.pagination.maxRows) {
        [self finishWithError:nil];
        return;
    }

    BrowserScraperAPIConfig *api = self.recipe.api;
    NSString *url = [api URLStringForPageIndex:self.pageIndex];
    [self log:[NSString stringWithFormat:@"请求第 %ld 页：%@", (long)(self.pageIndex + 1), url]];

    __weak typeof(self) weakSelf = self;
    [[self class] fetchURLString:url
                         webView:self.webView
                      completion:^(NSInteger status, NSString *body, NSError *error) {
        __strong typeof(weakSelf) strongSelf = weakSelf;
        if (!strongSelf || strongSelf.cancelled) return;
        if (error) {
            [strongSelf finishWithError:error];
            return;
        }
        if (status < 200 || status >= 300) {
            NSString *hint = body.length > 180 ? [[body substringToIndex:180] stringByAppendingString:@"…"] : (body ?: @"");
            [strongSelf finishWithError:[NSError errorWithDomain:@"BrowserScraperAPI" code:status
                                                       userInfo:@{ NSLocalizedDescriptionKey:
                [NSString stringWithFormat:@"HTTP %ld：%@", (long)status, hint] }]];
            return;
        }
        NSError *parseErr = nil;
        NSArray<NSDictionary *> *rawPage = [[strongSelf class] rawRowsFromJSONBody:body
                                                                           recipe:strongSelf.recipe
                                                                            error:&parseErr];
        if (parseErr) {
            [strongSelf finishWithError:parseErr];
            return;
        }
        if (rawPage.count == 0) {
            [strongSelf log:@"本页无数据，结束翻页"];
            [strongSelf finishWithError:nil];
            return;
        }
        BrowserScraperTransformContext *txCtx = [BrowserScraperTransformContext defaultContext];
        txCtx.baseURL = [[strongSelf class] absolutizeBaseURLForRecipe:strongSelf.recipe];
        NSMutableArray *accepted = [NSMutableArray array];
        NSMutableArray *acceptedRaw = [NSMutableArray array];
        for (NSDictionary *rawRow in rawPage) {
            if (strongSelf.recipe.pagination.maxRows > 0 &&
                (NSInteger)strongSelf.mutableRows.count + (NSInteger)accepted.count >= strongSelf.recipe.pagination.maxRows) {
                break;
            }
            NSDictionary *row = [BrowserScraperValueTransform normalizeRow:rawRow
                                                                   fields:strongSelf.recipe.fields
                                                                  context:txCtx];
            NSString *key = [strongSelf dedupeKeyForRow:row];
            if (key.length && [strongSelf.seenKeys containsObject:key]) continue;
            if (key.length) [strongSelf.seenKeys addObject:key];
            if (strongSelf.recipe.dropEmptyRows && ![strongSelf rowHasContent:row]) continue;
            [accepted addObject:row];
            [acceptedRaw addObject:rawRow];
        }
        if (accepted.count) {
            [strongSelf.mutableRows addObjectsFromArray:accepted];
            [strongSelf.mutableRawRows addObjectsFromArray:acceptedRaw];
            if ([strongSelf.delegate respondsToSelector:@selector(scraperAPIRunner:didAppendRows:totalRows:page:)]) {
                [strongSelf.delegate scraperAPIRunner:strongSelf
                                        didAppendRows:accepted
                                            totalRows:(NSInteger)strongSelf.mutableRows.count
                                                 page:strongSelf.pageIndex + 1];
            }
            [strongSelf log:[NSString stringWithFormat:@"第 %ld 页 +%lu 行（合计 %lu）",
                             (long)(strongSelf.pageIndex + 1),
                             (unsigned long)accepted.count,
                             (unsigned long)strongSelf.mutableRows.count]];
        } else {
            [strongSelf log:@"本页全部被去重/空行过滤"];
        }

        strongSelf.pageIndex += 1;
        NSInteger delayMs = MAX(0, strongSelf.recipe.pagination.pageDelayMs);
        if (strongSelf.pageIndex >= strongSelf.maxPages) {
            [strongSelf finishWithError:nil];
            return;
        }
        dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(delayMs * NSEC_PER_MSEC)),
                       dispatch_get_main_queue(), ^{
            [strongSelf fetchNextPage];
        });
    }];
}

- (BOOL)rowHasContent:(NSDictionary *)row {
    for (id v in row.allValues) {
        if ([v isKindOfClass:[NSString class]] && [(NSString *)v length] > 0) return YES;
        if ([v isKindOfClass:[NSNumber class]]) return YES;
    }
    return NO;
}

- (NSString *)dedupeKeyForRow:(NSDictionary *)row {
    NSArray *ids = self.recipe.dedupeKeyFieldIds;
    if (ids.count == 0) return @"";
    NSMutableArray *parts = [NSMutableArray array];
    NSDictionary *nameById = @{};
    NSMutableDictionary *map = [NSMutableDictionary dictionary];
    for (BrowserScraperField *f in self.recipe.fields) {
        if (f.fieldID.length) map[f.fieldID] = f.name.length ? f.name : f.fieldID;
    }
    nameById = map;
    for (NSString *fid in ids) {
        NSString *col = nameById[fid] ?: fid;
        id v = row[col];
        [parts addObject:[v isKindOfClass:[NSString class]] ? v : (v ? [v description] : @"")];
    }
    return [parts componentsJoinedByString:[NSString stringWithFormat:@"%C", (unichar)0x1f]];
}

- (void)finishWithError:(NSError *)error {
    self.running = NO;
    NSArray *rows = [self.mutableRows copy];
    if (!error) {
        [self log:self.trialMode ? @"试运行完成" : @"完成"];
    } else if (error.code != 20) {
        [self log:error.localizedDescription ?: @"失败"];
    }
    if ([self.delegate respondsToSelector:@selector(scraperAPIRunner:didFinishWithRows:error:)]) {
        NSError *outErr = (error && error.code == 20) ? nil : error;
        [self.delegate scraperAPIRunner:self didFinishWithRows:rows error:outErr];
    }
    self.trialMode = NO;
}

#pragma mark - Shared fetch / parse

+ (void)probeFirstPageWithRecipe:(BrowserScraperRecipe *)recipe
                         webView:(WKWebView *)webView
                      completion:(void (^)(NSInteger, NSString *, NSArray<NSDictionary *> *, NSError *))completion {
    BrowserScraperAPIConfig *api = recipe.api ?: [BrowserScraperAPIConfig defaultConfig];
    NSString *url = [api URLStringForPageIndex:0];
    if (url.length == 0) {
        if (completion) {
            completion(0, nil, nil, [NSError errorWithDomain:@"BrowserScraperAPI" code:3
                                                    userInfo:@{ NSLocalizedDescriptionKey: @"未配置请求 URL 模板" }]);
        }
        return;
    }
    [self fetchURLString:url webView:webView completion:^(NSInteger status, NSString *body, NSError *error) {
        if (error) {
            if (completion) completion(status, nil, nil, error);
            return;
        }
        NSString *preview = body;
        if (preview.length > 800) preview = [[preview substringToIndex:800] stringByAppendingString:@"…"];
        NSError *parseErr = nil;
        NSArray *rows = nil;
        if (status >= 200 && status < 300) {
            // 返回「原文行」（已做相对→绝对 URL）；侧栏自行跑 transforms，避免预览与处理步骤脱节。
            rows = [self rawRowsFromJSONBody:body recipe:recipe error:&parseErr];
        }
        if (completion) completion(status, preview, rows, parseErr);
    }];
}

+ (void)fetchURLString:(NSString *)urlString
               webView:(WKWebView *)webView
            completion:(void (^)(NSInteger status, NSString *_Nullable body, NSError *_Nullable error))completion {
    if (!webView || urlString.length == 0) {
        if (completion) {
            completion(0, nil, [NSError errorWithDomain:@"BrowserScraperAPI" code:2
                                               userInfo:@{ NSLocalizedDescriptionKey: @"WebView 或 URL 无效" }]);
        }
        return;
    }

    // evaluateJavaScript 不会 await Promise，会报 unsupported type。
    // callAsyncJavaScript 支持顶层 await，并把返回值桥接回 ObjC。
    NSString *js =
        @"try {"
         "  const r = await fetch(url, {"
         "    credentials: 'include',"
         "    headers: { 'Accept': 'application/json,text/plain,*/*' },"
         "    redirect: 'follow'"
         "  });"
         "  const t = await r.text();"
         "  return { status: r.status, body: t };"
         "} catch (e) {"
         "  return { status: 0, error: String((e && e.message) || e) };"
         "}";

    void (^finishFromResult)(id) = ^(id result) {
        NSDictionary *obj = nil;
        if ([result isKindOfClass:[NSDictionary class]]) {
            obj = (NSDictionary *)result;
        } else if ([result isKindOfClass:[NSString class]]) {
            NSData *data = [(NSString *)result dataUsingEncoding:NSUTF8StringEncoding];
            id parsed = data.length ? [NSJSONSerialization JSONObjectWithData:data options:0 error:nil] : nil;
            if ([parsed isKindOfClass:[NSDictionary class]]) obj = parsed;
        }
        if (!obj) {
            if (completion) {
                completion(0, nil, [NSError errorWithDomain:@"BrowserScraperAPI" code:5
                                                   userInfo:@{ NSLocalizedDescriptionKey: @"无法解析 fetch 结果" }]);
            }
            return;
        }
        NSString *errMsg = [obj[@"error"] isKindOfClass:[NSString class]] ? obj[@"error"] : nil;
        if (errMsg.length) {
            if (completion) {
                completion(0, nil, [NSError errorWithDomain:@"BrowserScraperAPI" code:6
                                                   userInfo:@{ NSLocalizedDescriptionKey: errMsg }]);
            }
            return;
        }
        NSInteger status = [obj[@"status"] integerValue];
        NSString *body = [obj[@"body"] isKindOfClass:[NSString class]] ? obj[@"body"] : @"";
        if ([body.lowercaseString containsString:@"captcha-delivery"] ||
            [body.lowercaseString containsString:@"geo.captcha"]) {
            if (completion) {
                completion(status, body, [NSError errorWithDomain:@"BrowserScraperAPI" code:401
                                                       userInfo:@{ NSLocalizedDescriptionKey:
                    @"疑似验证码页：请先在同站标签页通过挑战后再试" }]);
            }
            return;
        }
        if (completion) completion(status, body, nil);
    };

    if (@available(macOS 11.0, *)) {
        [webView callAsyncJavaScript:js
                           arguments:@{ @"url": urlString }
                             inFrame:nil
                      inContentWorld:WKContentWorld.pageWorld
                   completionHandler:^(id result, NSError *error) {
            if (error) {
                if (completion) completion(0, nil, error);
                return;
            }
            finishFromResult(result);
        }];
        return;
    }

    // 旧系统回退：用 completion 消息通道不可用时，仍尝试 Promise.then 字符串化
    // （多数旧 WebKit 仍会失败；仅保底）
    NSString *escaped = [[urlString dataUsingEncoding:NSUTF8StringEncoding] base64EncodedStringWithOptions:0];
    NSString *legacyJS = [NSString stringWithFormat:
        @"(async function(){"
         "try{var u=atob('%@');"
         "var r=await fetch(u,{credentials:'include',headers:{'Accept':'application/json,text/plain,*/*'},redirect:'follow'});"
         "var t=await r.text();"
         "return JSON.stringify({status:r.status,body:t});"
         "}catch(e){return JSON.stringify({status:0,error:String(e&&e.message||e)});}"
         "})()",
        escaped];
    [webView evaluateJavaScript:legacyJS completionHandler:^(id result, NSError *error) {
        if (error) {
            if (completion) completion(0, nil, error);
            return;
        }
        finishFromResult(result);
    }];
}

+ (id)valueAtPath:(NSString *)path inObject:(id)root {
    if (!path.length) return root;
    id cur = root;
    for (NSString *part in [path componentsSeparatedByString:@"."]) {
        if (part.length == 0) continue;
        if ([cur isKindOfClass:[NSDictionary class]]) {
            cur = cur[part];
        } else if ([cur isKindOfClass:[NSArray class]]) {
            NSInteger idx = part.integerValue;
            NSArray *arr = (NSArray *)cur;
            if (idx < 0 || idx >= (NSInteger)arr.count) return nil;
            cur = arr[idx];
        } else {
            return nil;
        }
        if (cur == nil || cur == [NSNull null]) return nil;
    }
    return cur;
}

+ (NSString *)stringFromJSONValue:(id)v {
    if (v == nil || v == [NSNull null]) return @"";
    if ([v isKindOfClass:[NSString class]]) return v;
    if ([v isKindOfClass:[NSNumber class]]) return [(NSNumber *)v stringValue];
    if ([v isKindOfClass:[NSDictionary class]] || [v isKindOfClass:[NSArray class]]) {
        NSData *d = [NSJSONSerialization dataWithJSONObject:v options:0 error:nil];
        return d ? [[NSString alloc] initWithData:d encoding:NSUTF8StringEncoding] : @"";
    }
    return [v description] ?: @"";
}

+ (NSString *)absolutizeBaseURLForRecipe:(BrowserScraperRecipe *)recipe {
    NSString *hostBase = nil;
    NSString *host = recipe.match.hosts.firstObject;
    if ([host isKindOfClass:[NSString class]] && host.length > 0 && [host containsString:@"."]) {
        hostBase = [NSString stringWithFormat:@"https://%@/", host];
    }
    NSString *base = [BrowserScraperValueTransform firstHTTPBaseURLAmong:@[
        recipe.startURL ?: @"",
        hostBase ?: @""
    ]];
    return base.length ? base : @"https://www.reuters.com/";
}

/// 相对路径 / 协议相对 → 绝对 URL（对齐 DOM 模式 absoluteURLs）。
+ (NSString *)absolutizeURLString:(NSString *)value
                              base:(NSString *)base
                     absoluteURLs:(BOOL)absoluteURLs
                            field:(BrowserScraperField *)field {
    if (!absoluteURLs || value.length == 0) return value ?: @"";
    NSString *trim = [value stringByTrimmingCharactersInSet:NSCharacterSet.whitespaceAndNewlineCharacterSet];
    if (trim.length == 0) return @"";
    if ([BrowserScraperValueTransform isHTTPOrHTTPSURLString:trim] ||
        [trim hasPrefix:@"data:"] || [trim hasPrefix:@"mailto:"] || [trim hasPrefix:@"javascript:"]) {
        return trim;
    }
    BOOL looksRelative = [trim hasPrefix:@"/"] || [trim hasPrefix:@"./"] || [trim hasPrefix:@"../"] ||
                         [trim hasPrefix:@"//"];
    BOOL looksNonHTTPAbsolute = NO;
    NSURL *probe = [NSURL URLWithString:trim];
    if (probe.scheme.length) {
        NSString *scheme = probe.scheme.lowercaseString;
        if (![scheme isEqualToString:@"http"] && ![scheme isEqualToString:@"https"]) {
            looksNonHTTPAbsolute = YES;
        }
    }
    BOOL hrefLike = (field.kind == BrowserScraperFieldKindHref || field.kind == BrowserScraperFieldKindSrc);
    NSString *col = field.name.length ? field.name : field.fieldID;
    BOOL nameLike = [col containsString:@"链接"] || [col.lowercaseString containsString:@"url"] ||
                    [col.lowercaseString containsString:@"link"] || [col.lowercaseString containsString:@"href"];
    if (!looksRelative && !looksNonHTTPAbsolute && !hrefLike && !nameLike) return trim;
    return [BrowserScraperValueTransform absoluteURLString:trim relativeToBase:base];
}

+ (NSArray<NSDictionary *> *)rawRowsFromJSONBody:(NSString *)body
                                          recipe:(BrowserScraperRecipe *)recipe
                                           error:(NSError *__autoreleasing *)error {
    NSData *data = [body dataUsingEncoding:NSUTF8StringEncoding];
    if (!data.length) {
        if (error) {
            *error = [NSError errorWithDomain:@"BrowserScraperAPI" code:7
                                     userInfo:@{ NSLocalizedDescriptionKey: @"响应体为空" }];
        }
        return nil;
    }
    id root = [NSJSONSerialization JSONObjectWithData:data options:0 error:nil];
    if (!root) {
        if (error) {
            *error = [NSError errorWithDomain:@"BrowserScraperAPI" code:8
                                     userInfo:@{ NSLocalizedDescriptionKey: @"响应不是合法 JSON" }];
        }
        return nil;
    }

    BrowserScraperAPIConfig *api = recipe.api ?: [BrowserScraperAPIConfig defaultConfig];
    id items = api.itemsPath.length ? [self valueAtPath:api.itemsPath inObject:root] : root;
    if (![items isKindOfClass:[NSArray class]]) {
        if ([items isKindOfClass:[NSDictionary class]]) {
            items = @[ items ];
        } else {
            if (error) {
                *error = [NSError errorWithDomain:@"BrowserScraperAPI" code:9
                                         userInfo:@{ NSLocalizedDescriptionKey:
                    [NSString stringWithFormat:@"itemsPath「%@」未指向数组", api.itemsPath ?: @""] }];
            }
            return nil;
        }
    }

    NSArray *fields = recipe.fields.count ? recipe.fields : @[];
    if (fields.count == 0) {
        BrowserScraperField *t = [BrowserScraperField fieldWithDictionary:@{
            @"id": @"title", @"name": @"标题", @"kind": @"text", @"path": @"title", @"enabled": @YES
        }];
        BrowserScraperField *u = [BrowserScraperField fieldWithDictionary:@{
            @"id": @"url", @"name": @"链接", @"kind": @"href", @"path": @"canonical_url", @"enabled": @YES
        }];
        fields = @[ t, u ];
    }

    NSString *base = [self absolutizeBaseURLForRecipe:recipe];
    BOOL absOn = recipe.absoluteURLs;
    NSMutableArray *rows = [NSMutableArray array];
    for (id item in (NSArray *)items) {
        if (![item isKindOfClass:[NSDictionary class]] && ![item isKindOfClass:[NSArray class]] &&
            ![item isKindOfClass:[NSString class]] && ![item isKindOfClass:[NSNumber class]]) {
            continue;
        }
        NSMutableDictionary *raw = [NSMutableDictionary dictionary];
        for (BrowserScraperField *f in fields) {
            if (!f.enabled) continue;
            NSString *col = f.name.length ? f.name : (f.fieldID ?: @"field");
            id val = nil;
            if ([item isKindOfClass:[NSDictionary class]] || [item isKindOfClass:[NSArray class]]) {
                val = f.path.length ? [self valueAtPath:f.path inObject:item] : item;
            } else {
                val = item;
            }
            if ((val == nil || val == [NSNull null]) && [item isKindOfClass:[NSDictionary class]]) {
                if ([f.path isEqualToString:@"canonical_url"] || [col containsString:@"链接"] ||
                    [col.lowercaseString containsString:@"url"] || [col.lowercaseString containsString:@"link"]) {
                    val = [self valueAtPath:@"canonical_url" inObject:item]
                        ?: [self valueAtPath:@"website_url" inObject:item]
                        ?: [self valueAtPath:@"link.href" inObject:item]
                        ?: [self valueAtPath:@"url" inObject:item];
                }
                if ((val == nil || val == [NSNull null]) &&
                    ([f.path isEqualToString:@"title"] || [col containsString:@"标题"] ||
                     [col.lowercaseString isEqualToString:@"title"])) {
                    val = [self valueAtPath:@"title" inObject:item]
                        ?: [self valueAtPath:@"headline" inObject:item]
                        ?: [self valueAtPath:@"basic.headline" inObject:item];
                }
            }
            NSString *text = [self stringFromJSONValue:val];
            raw[col] = [self absolutizeURLString:text base:base absoluteURLs:absOn field:f];
        }
        [rows addObject:raw];
    }
    return rows;
}

+ (NSArray<NSDictionary *> *)rowsFromJSONBody:(NSString *)body
                                       recipe:(BrowserScraperRecipe *)recipe
                                        error:(NSError *__autoreleasing *)error {
    NSArray *raw = [self rawRowsFromJSONBody:body recipe:recipe error:error];
    if (!raw) return nil;
    BrowserScraperTransformContext *ctx = [BrowserScraperTransformContext defaultContext];
    ctx.baseURL = [self absolutizeBaseURLForRecipe:recipe];
    NSMutableArray *rows = [NSMutableArray arrayWithCapacity:raw.count];
    for (NSDictionary *r in raw) {
        [rows addObject:[BrowserScraperValueTransform normalizeRow:r fields:recipe.fields context:ctx] ?: r];
    }
    return rows;
}

@end
