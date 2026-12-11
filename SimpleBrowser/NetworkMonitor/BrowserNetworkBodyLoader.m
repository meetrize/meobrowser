#import "BrowserNetworkBodyLoader.h"
#import <WebKit/WebKit.h>

// 硬上限：内存中最多保留这么多字符/字节；更大的在 JS/网络层就截断，避免 IPC 与主线程崩卡。
static const NSUInteger kMaxAutoBytes = 512 * 1024;
static const NSUInteger kMaxStoreChars = 256 * 1024;

@interface BrowserNetworkBodyLoader ()
@property (nonatomic, assign) NSUInteger generation;
@end

@implementation BrowserNetworkBodyLoader

- (void)cancel {
    self.generation += 1;
}

- (void)finishEntry:(BrowserNetworkEntry *)entry
               text:(nullable NSString *)text
               data:(nullable NSData *)data
             source:(BrowserNetworkBodySource)source
              error:(nullable NSString *)error
         generation:(NSUInteger)gen
         completion:(BrowserNetworkBodyLoaderCompletion)completion {
    if (gen != self.generation) return;
    if (error) {
        entry.bodyState = BrowserNetworkBodyStateFailed;
        entry.bodyError = error;
        if (completion) completion(entry);
        return;
    }

    NSString *resolvedText = text;
    NSData *resolvedData = data;
    if (resolvedData.length && (!resolvedText.length) && (entry.isTextLike || entry.isHTMLLike || entry.isJSONLike
                                                         || entry.resourceType == BrowserNetworkResourceTypeScript
                                                         || entry.resourceType == BrowserNetworkResourceTypeStylesheet
                                                         || entry.resourceType == BrowserNetworkResourceTypeXHR)) {
        resolvedText = [[NSString alloc] initWithData:resolvedData encoding:NSUTF8StringEncoding];
        if (!resolvedText) {
            resolvedText = [[NSString alloc] initWithData:resolvedData encoding:NSISOLatin1StringEncoding];
        }
    }

    BOOL hasPayload = (resolvedText.length > 0) || (resolvedData.length > 0);
    if (!hasPayload) {
        if (!entry.bodySealed) {
            entry.bodyState = BrowserNetworkBodyStateFailed;
            entry.bodyError = @"响应体为空";
            entry.bodyText = nil;
            entry.bodyData = nil;
        }
        if (completion) completion(entry);
        return;
    }

    NSUInteger originalChars = resolvedText.length;
    if (originalChars == 0 && resolvedData.length) {
        originalChars = resolvedData.length; // 二进制大致按字节计
    }
    if (entry.bodyOriginalCharCount < originalChars) {
        entry.bodyOriginalCharCount = originalChars;
    }

    BOOL truncated = NO;
    if (resolvedText.length > kMaxStoreChars) {
        entry.bodyText = [resolvedText substringToIndex:kMaxStoreChars];
        entry.bodyData = [entry.bodyText dataUsingEncoding:NSUTF8StringEncoding];
        truncated = YES;
    } else if (resolvedData.length > kMaxAutoBytes) {
        entry.bodyData = [resolvedData subdataWithRange:NSMakeRange(0, kMaxAutoBytes)];
        truncated = YES;
        if (entry.isTextLike || entry.isHTMLLike || entry.resourceType == BrowserNetworkResourceTypeScript
            || entry.resourceType == BrowserNetworkResourceTypeStylesheet
            || entry.resourceType == BrowserNetworkResourceTypeXHR) {
            NSString *t = [[NSString alloc] initWithData:entry.bodyData encoding:NSUTF8StringEncoding];
            if (!t) t = [[NSString alloc] initWithData:entry.bodyData encoding:NSISOLatin1StringEncoding];
            if (t.length > kMaxStoreChars) {
                entry.bodyText = [t substringToIndex:kMaxStoreChars];
            } else {
                entry.bodyText = t;
            }
        }
    } else {
        entry.bodyText = resolvedText;
        entry.bodyData = resolvedData;
    }
    entry.bodyState = truncated ? BrowserNetworkBodyStateTruncated : BrowserNetworkBodyStateReady;
    entry.bodySource = source;
    entry.bodyError = nil;
    entry.bodyPreviewExpanded = NO;
    // 正文一旦就绪即封存：后续自动加载/合并不得覆盖这一次请求快照。
    [entry sealBody];
    if (completion) completion(entry);
}

- (BOOL)shouldFetchAsBinary:(BrowserNetworkEntry *)entry {
    if (entry.isImageLike) return YES;
    if (entry.resourceType == BrowserNetworkResourceTypeFont) return YES;
    if (entry.resourceType == BrowserNetworkResourceTypeMedia) return YES;
    // XHR / 脚本 / 样式 / 文档一律按文本取，避免未知 MIME 误走二进制。
    if (entry.resourceType == BrowserNetworkResourceTypeXHR
        || entry.resourceType == BrowserNetworkResourceTypeScript
        || entry.resourceType == BrowserNetworkResourceTypeStylesheet
        || entry.resourceType == BrowserNetworkResourceTypeDocument) {
        return NO;
    }
    return !(entry.isTextLike || entry.isJSONLike || entry.isHTMLLike);
}

- (NSString *)absoluteURLString:(NSString *)urlString relativeToWebView:(WKWebView *)webView {
    if (urlString.length == 0) return @"";
    NSURL *absolute = [NSURL URLWithString:urlString];
    if (absolute.scheme.length > 0) return absolute.absoluteString ?: urlString;
    NSURL *base = webView.URL;
    if (!base) return urlString;
    NSURL *resolved = [NSURL URLWithString:urlString relativeToURL:base];
    return resolved.absoluteString ?: urlString;
}

- (BOOL)entry:(BrowserNetworkEntry *)entry looksLikeCurrentDocumentInWebView:(WKWebView *)webView {
    if (!webView.URL || entry.urlString.length == 0) return NO;
    if (!(entry.isHTMLLike || entry.resourceType == BrowserNetworkResourceTypeDocument)) return NO;
    NSURL *page = webView.URL;
    NSURL *entryURL = [NSURL URLWithString:entry.urlString];
    if (!page.host.length || !entryURL.host.length) return NO;
    if (![page.host.lowercaseString isEqualToString:entryURL.host.lowercaseString]) return NO;
    NSString *p1 = page.path ?: @"/";
    NSString *p2 = entryURL.path ?: @"/";
    if ([p1 hasSuffix:@"/"] && p1.length > 1) p1 = [p1 substringToIndex:p1.length - 1];
    if ([p2 hasSuffix:@"/"] && p2.length > 1) p2 = [p2 substringToIndex:p2.length - 1];
    if (p1.length == 0) p1 = @"/";
    if (p2.length == 0) p2 = @"/";
    return [p1 isEqualToString:p2];
}

- (void)loadBodyForEntry:(BrowserNetworkEntry *)entry
               inWebView:(WKWebView *)webView
             bypassCache:(BOOL)bypassCache
              completion:(BrowserNetworkBodyLoaderCompletion)completion {
    [self cancel];
    NSUInteger gen = self.generation;
    if (!entry) {
        if (completion) completion(entry);
        return;
    }
    // 已封存或已有可用正文且非强制重取：直接展示，绝不二次请求覆盖快照。
    if (!bypassCache && (entry.bodySealed
                         || ((entry.bodyText.length > 0 || entry.bodyData.length > 0)
                             && (entry.bodyState == BrowserNetworkBodyStateReady
                                 || entry.bodyState == BrowserNetworkBodyStateTruncated)))) {
        if (!entry.bodySealed
            && (entry.bodyState == BrowserNetworkBodyStateReady
                || entry.bodyState == BrowserNetworkBodyStateTruncated)) {
            [entry sealBody];
        }
        if (completion) completion(entry);
        return;
    }

    BOOL isXHR = (entry.resourceType == BrowserNetworkResourceTypeXHR);
    // XHR/Fetch：正文只能来自请求当下的钩子。事后用 GET 重放会丢 method/body/鉴权头 → 常见 HTTP 400。
    if (isXHR && !bypassCache) {
        if (!entry.bodySealed) {
            entry.bodyState = BrowserNetworkBodyStateFailed;
            entry.bodyError = @"未在请求发生时捕获到正文。请确认已开启「捕获 XHR/Fetch 正文」后刷新页面。";
        }
        if (completion) completion(entry);
        return;
    }

    if (bypassCache) {
        [entry unsealBodyForExplicitRefetch];
    }

    entry.bodyState = BrowserNetworkBodyStateLoading;
    entry.bodyError = nil;
    if (completion) completion(entry);

    NSString *url = [self absoluteURLString:entry.urlString ?: @"" relativeToWebView:webView];
    entry.urlString = url.length ? url : entry.urlString;

    BOOL isDocument = entry.isHTMLLike || entry.resourceType == BrowserNetworkResourceTypeDocument;
    BOOL sameDocument = [self entry:entry looksLikeCurrentDocumentInWebView:webView];

    // 当前页文档：优先 DOM 快照（稳定、不依赖 CORS / 缓存）。
    if (isDocument && sameDocument && webView && !bypassCache) {
        [self snapshotDOMInWebView:webView generation:gen entry:entry completion:completion fallback:^{
            [self fetchWithFallbacksForEntry:entry
                                  urlString:url
                                    webView:webView
                                bypassCache:bypassCache
                                 generation:gen
                                 completion:completion];
        }];
        return;
    }

    // 用户显式「重新获取」XHR：只走页内 fetch（带 cookie），禁止原生裸 GET。
    if (isXHR && bypassCache) {
        BOOL wantBinary = [self shouldFetchAsBinary:entry];
        [self fetchURL:url inWebView:webView bypassCache:YES asBinary:wantBinary completion:^(NSString *text, NSData *data, NSString *error) {
            if (gen != self.generation) return;
            if (!error && (text.length || data.length)) {
                [self finishEntry:entry text:text data:data
                           source:BrowserNetworkBodySourceNetworkRefetch
                            error:nil generation:gen completion:completion];
                return;
            }
            [self finishEntry:entry text:nil data:nil source:BrowserNetworkBodySourceNone
                        error:(error.length ? error : @"重放失败（XHR 通常无法事后重取，请刷新页面以在请求当下捕获）")
                   generation:gen completion:completion];
        }];
        return;
    }

    [self fetchWithFallbacksForEntry:entry
                           urlString:url
                             webView:webView
                         bypassCache:bypassCache
                          generation:gen
                          completion:completion];
}

- (void)snapshotDOMInWebView:(WKWebView *)webView
                  generation:(NSUInteger)gen
                       entry:(BrowserNetworkEntry *)entry
                  completion:(BrowserNetworkBodyLoaderCompletion)completion
                    fallback:(void (^)(void))fallback {
    // 在页面进程内截断再回传，避免数 MB outerHTML 卡死主线程 / IPC。
    NSString *js = [NSString stringWithFormat:
     @"(function(){try{"
      "var h=document.documentElement?document.documentElement.outerHTML:'';"
      "var total=h.length|0; var max=%lu;"
      "if(total>max){return {ok:1,text:h.slice(0,max),total:total,truncated:1};}"
      "return {ok:1,text:h,total:total,truncated:0};"
      "}catch(e){return {ok:0,error:String(e&&e.message||e)};}})();",
     (unsigned long)kMaxStoreChars];
    [webView evaluateJavaScript:js completionHandler:^(id result, NSError *jsError) {
        if (gen != self.generation) return;
        NSString *html = nil;
        NSUInteger total = 0;
        if ([result isKindOfClass:[NSDictionary class]]) {
            NSDictionary *d = (NSDictionary *)result;
            if (![d[@"ok"] boolValue]) {
                if (fallback) fallback();
                else {
                    [self finishEntry:entry text:nil data:nil source:BrowserNetworkBodySourceNone
                                error:([d[@"error"] description] ?: @"未能取得文档正文")
                           generation:gen completion:completion];
                }
                return;
            }
            html = [d[@"text"] isKindOfClass:[NSString class]] ? d[@"text"] : [d[@"text"] description];
            total = [d[@"total"] unsignedIntegerValue];
        } else if ([result isKindOfClass:[NSString class]]) {
            html = (NSString *)result;
            total = html.length;
        }
        if (html.length) {
            if (total > entry.bodyOriginalCharCount) entry.bodyOriginalCharCount = total;
            [self finishEntry:entry text:html data:[html dataUsingEncoding:NSUTF8StringEncoding]
                       source:BrowserNetworkBodySourceDOMSnapshot error:nil generation:gen completion:completion];
            return;
        }
        if (fallback) fallback();
        else {
            [self finishEntry:entry text:nil data:nil source:BrowserNetworkBodySourceNone
                        error:(jsError.localizedDescription ?: @"未能取得文档正文")
                   generation:gen completion:completion];
        }
    }];
}

- (BOOL)URLString:(NSString *)urlString isCrossOriginRelativeToWebView:(WKWebView *)webView {
    NSURL *u = [NSURL URLWithString:urlString ?: @""];
    NSURL *page = webView.URL;
    if (!u.host.length || !page.host.length) return NO;
    return ![u.host.lowercaseString isEqualToString:page.host.lowercaseString];
}

- (void)fetchWithFallbacksForEntry:(BrowserNetworkEntry *)entry
                         urlString:(NSString *)url
                           webView:(WKWebView *)webView
                       bypassCache:(BOOL)bypassCache
                        generation:(NSUInteger)gen
                        completion:(BrowserNetworkBodyLoaderCompletion)completion {
    BOOL wantBinary = [self shouldFetchAsBinary:entry];
    BOOL isDocument = entry.isHTMLLike || entry.resourceType == BrowserNetworkResourceTypeDocument;
    // 跨域脚本/样式/图片：页内 fetch 常因 CORS 报 Load failed，优先原生拉取。
    BOOL preferNative = [self URLString:url isCrossOriginRelativeToWebView:webView]
        && (entry.resourceType == BrowserNetworkResourceTypeScript
            || entry.resourceType == BrowserNetworkResourceTypeStylesheet
            || entry.resourceType == BrowserNetworkResourceTypeImage
            || entry.resourceType == BrowserNetworkResourceTypeFont
            || entry.resourceType == BrowserNetworkResourceTypeMedia);

    void (^finishSuccess)(NSString *, NSData *, BrowserNetworkBodySource) = ^(NSString *text, NSData *data, BrowserNetworkBodySource source) {
        [self finishEntry:entry text:text data:data source:source error:nil generation:gen completion:completion];
    };
    void (^finishFail)(NSString *) = ^(NSString *msg) {
        if (isDocument && webView) {
            [self snapshotDOMInWebView:webView generation:gen entry:entry completion:completion fallback:^{
                [self finishEntry:entry text:nil data:nil source:BrowserNetworkBodySourceNone
                            error:msg generation:gen completion:completion];
            }];
            return;
        }
        [self finishEntry:entry text:nil data:nil source:BrowserNetworkBodySourceNone
                    error:msg generation:gen completion:completion];
    };

    void (^tryNative)(NSString *, void (^)(void)) = ^(NSString *priorError, void (^onFail)(void)) {
        [self nativeFetchURL:url
                     webView:webView
                    asBinary:wantBinary
                 bypassCache:bypassCache
                  completion:^(NSString *nText, NSData *nData, NSString *nError) {
            if (gen != self.generation) return;
            if (!nError && (nText.length || nData.length)) {
                finishSuccess(nText, nData, BrowserNetworkBodySourceNetworkRefetch);
                return;
            }
            if (onFail) onFail();
            else finishFail(nError.length ? nError : (priorError.length ? priorError : @"未能取得正文"));
        }];
    };

    void (^tryPage)(void (^)(NSString *)) = ^(void (^onFail)(NSString *)) {
        [self fetchURL:url inWebView:webView bypassCache:bypassCache asBinary:wantBinary completion:^(NSString *text, NSData *data, NSString *error) {
            if (gen != self.generation) return;
            if (!error && (text.length || data.length)) {
                finishSuccess(text, data, bypassCache ? BrowserNetworkBodySourceNetworkRefetch : BrowserNetworkBodySourceCacheFetch);
                return;
            }
            if (onFail) onFail(error ?: @"Load failed");
            else finishFail(error.length ? error : @"未能取得正文");
        }];
    };

    if (preferNative) {
        tryNative(nil, ^{
            tryPage(^(NSString *pageErr) {
                finishFail(pageErr);
            });
        });
    } else {
        tryPage(^(NSString *pageErr) {
            tryNative(pageErr, nil);
        });
    }
}

- (void)finishFetchResult:(id)result
                 asBinary:(BOOL)asBinary
               completion:(void (^)(NSString *_Nullable text, NSData *_Nullable data, NSString *_Nullable error))completion {
    NSDictionary *d = nil;
    if ([result isKindOfClass:[NSDictionary class]]) {
        d = (NSDictionary *)result;
    } else if ([result isKindOfClass:[NSString class]]) {
        NSData *jsonData = [(NSString *)result dataUsingEncoding:NSUTF8StringEncoding];
        id parsed = jsonData.length ? [NSJSONSerialization JSONObjectWithData:jsonData options:0 error:nil] : nil;
        if ([parsed isKindOfClass:[NSDictionary class]]) {
            d = parsed;
        }
    }
    if (!d) {
        completion(nil, nil, @"无法解析响应");
        return;
    }
    if (![d[@"ok"] boolValue]) {
        completion(nil, nil, [d[@"error"] description] ?: @"获取失败");
        return;
    }
    if (asBinary) {
        NSString *b64 = [d[@"b64"] description];
        NSData *data = b64.length ? [[NSData alloc] initWithBase64EncodedString:b64 options:0] : nil;
        completion(nil, data, data ? nil : @"解码失败");
        return;
    }
    NSString *text = [d[@"text"] isKindOfClass:[NSString class]] ? d[@"text"] : [d[@"text"] description];
    if (!text) text = @"";
    // total 仅作提示；真正写入 entry 在外层 finishEntry 前由调用方合并。
    completion(text, [text dataUsingEncoding:NSUTF8StringEncoding], nil);
}

/// 页内 fetch：不设 mode:'cors'（默认即可）；force-cache 失败自动改 default / no-store。
- (void)fetchURL:(NSString *)urlString
       inWebView:(WKWebView *)webView
     bypassCache:(BOOL)bypassCache
        asBinary:(BOOL)asBinary
      completion:(void (^)(NSString *_Nullable text, NSData *_Nullable data, NSString *_Nullable error))completion {
    if (urlString.length == 0 || !webView) {
        completion(nil, nil, @"无可用网页上下文");
        return;
    }

    // evaluateJavaScript 不会 await Promise；与 Scraper/Download 一致用 callAsyncJavaScript。
    NSString *readBody = asBinary
        ? @"const buf = await r.arrayBuffer();"
           "const bytes = new Uint8Array(buf);"
           "const chunk = bytes.length > 524288 ? bytes.subarray(0, 524288) : bytes;"
           "let bin = '';"
           "const step = 0x8000;"
           "for (let i = 0; i < chunk.length; i += step) {"
           "  bin += String.fromCharCode.apply(null, chunk.subarray(i, Math.min(i + step, chunk.length)));"
           "}"
           "return { ok: true, b64: btoa(bin), len: bytes.length, mime: r.headers.get('content-type') || '', status: r.status };"
        : [NSString stringWithFormat:
           @"const t = await r.text();"
            "const max = %lu;"
            "const total = t.length;"
            "return { ok: true, text: total > max ? t.slice(0, max) : t, total: total, truncated: total > max,"
            " mime: r.headers.get('content-type') || '', status: r.status };",
           (unsigned long)kMaxStoreChars];

    NSString *js = [NSString stringWithFormat:
     @"async function meoNetFetchOnce(cacheMode) {"
      "  const r = await fetch(url, { credentials: 'include', cache: cacheMode, redirect: 'follow' });"
      "  if (r.type === 'opaque') return { ok: false, error: 'opaque' };"
      "  %@"
      "}"
      "try {"
      "  const modes = %@;"
      "  let lastErr = 'Load failed';"
      "  for (const mode of modes) {"
      "    try {"
      "      const out = await meoNetFetchOnce(mode);"
      "      if (out && out.ok) return out;"
      "      lastErr = (out && out.error) ? String(out.error) : lastErr;"
      "    } catch (e) {"
      "      lastErr = String((e && e.message) || e);"
      "    }"
      "  }"
      "  return { ok: false, error: lastErr };"
      "} catch (e) {"
      "  return { ok: false, error: String((e && e.message) || e) };"
      "}",
     readBody,
     bypassCache ? @"['no-store']" : @"['force-cache','default','no-store']"];

    if (@available(macOS 11.0, *)) {
        [webView callAsyncJavaScript:js
                           arguments:@{ @"url": urlString }
                             inFrame:nil
                      inContentWorld:WKContentWorld.pageWorld
                   completionHandler:^(id result, NSError *error) {
            if (error) {
                completion(nil, nil, error.localizedDescription);
                return;
            }
            [self finishFetchResult:result asBinary:asBinary completion:completion];
        }];
        return;
    }

    NSString *escaped = [[urlString stringByReplacingOccurrencesOfString:@"\\" withString:@"\\\\"]
                         stringByReplacingOccurrencesOfString:@"'" withString:@"\\'"];
    NSString *legacyJS = [NSString stringWithFormat:
        @"(function(){var u='%@'; return fetch(u,{credentials:'include',cache:'%@',redirect:'follow'})"
         ".then(function(r){ if(r.type==='opaque') return JSON.stringify({ok:false,error:'opaque'});"
         " return r.text().then(function(t){ return JSON.stringify({ok:true,text:t,mime:r.headers.get('content-type')||'',status:r.status}); }); })"
         ".catch(function(e){ return JSON.stringify({ok:false,error:String(e&&e.message||e)}); }); })()",
        escaped, bypassCache ? @"no-store" : @"default"];
    [webView evaluateJavaScript:legacyJS completionHandler:^(id result, NSError *error) {
        if (error) {
            completion(nil, nil, error.localizedDescription);
            return;
        }
        [self finishFetchResult:result asBinary:NO completion:completion];
    }];
}

- (BOOL)cookie:(NSHTTPCookie *)cookie matchesURL:(NSURL *)url {
    if (!cookie || !url.host.length) return NO;
    NSString *host = url.host.lowercaseString;
    NSString *domain = cookie.domain.lowercaseString ?: @"";
    if ([domain hasPrefix:@"."]) {
        NSString *suffix = [domain substringFromIndex:1];
        if (![host isEqualToString:suffix] && ![host hasSuffix:[@"." stringByAppendingString:suffix]]) {
            return NO;
        }
    } else if (![host isEqualToString:domain] && ![host hasSuffix:[@"." stringByAppendingString:domain]]) {
        return NO;
    }
    NSString *path = cookie.path.length ? cookie.path : @"/";
    NSString *urlPath = url.path.length ? url.path : @"/";
    if (![urlPath hasPrefix:path] && ![path isEqualToString:@"/"]) {
        return NO;
    }
    if (cookie.isSecure && ![url.scheme.lowercaseString isEqualToString:@"https"]) {
        return NO;
    }
    return YES;
}

- (void)nativeFetchURL:(NSString *)urlString
               webView:(nullable WKWebView *)webView
              asBinary:(BOOL)asBinary
           bypassCache:(BOOL)bypassCache
            completion:(void (^)(NSString *_Nullable text, NSData *_Nullable data, NSString *_Nullable error))completion {
    NSURL *url = [NSURL URLWithString:urlString];
    if (!url.scheme.length) {
        completion(nil, nil, @"无效 URL");
        return;
    }

    void (^startRequest)(NSArray<NSHTTPCookie *> *) = ^(NSArray<NSHTTPCookie *> *cookies) {
        NSMutableURLRequest *req = [NSMutableURLRequest requestWithURL:url];
        req.HTTPMethod = @"GET";
        req.cachePolicy = bypassCache ? NSURLRequestReloadIgnoringLocalCacheData : NSURLRequestReturnCacheDataElseLoad;
        req.timeoutInterval = 20;
        if (cookies.count > 0) {
            NSDictionary *fields = [NSHTTPCookie requestHeaderFieldsWithCookies:cookies];
            [fields enumerateKeysAndObjectsUsingBlock:^(NSString *key, NSString *value, BOOL *stop) {
                (void)stop;
                [req setValue:value forHTTPHeaderField:key];
            }];
        }
        NSString *ua = webView.customUserAgent;
        if (ua.length == 0) {
            // 同步取 UA 可能为空；缺省用通用 WebKit UA 即可。
            ua = @"Mozilla/5.0 (Macintosh; Intel Mac OS X) AppleWebKit/605.1.15 (KHTML, like Gecko) Version/17.0 Safari/605.1.15";
        }
        [req setValue:ua forHTTPHeaderField:@"User-Agent"];
        [req setValue:@"*/*" forHTTPHeaderField:@"Accept"];

        NSURLSessionDataTask *task = [[NSURLSession sharedSession] dataTaskWithRequest:req
                                                                     completionHandler:^(NSData *data, NSURLResponse *response, NSError *error) {
            dispatch_async(dispatch_get_main_queue(), ^{
                if (error) {
                    completion(nil, nil, error.localizedDescription ?: @"网络错误");
                    return;
                }
                NSHTTPURLResponse *http = [response isKindOfClass:[NSHTTPURLResponse class]] ? (NSHTTPURLResponse *)response : nil;
                if (http && http.statusCode >= 400) {
                    completion(nil, nil, [NSString stringWithFormat:@"HTTP %ld", (long)http.statusCode]);
                    return;
                }
                if (!data.length) {
                    completion(@"", data, nil);
                    return;
                }
                if (asBinary) {
                    NSData *trimmed = data.length > kMaxAutoBytes ? [data subdataWithRange:NSMakeRange(0, kMaxAutoBytes)] : data;
                    completion(nil, trimmed, nil);
                    return;
                }
                NSString *text = [[NSString alloc] initWithData:data encoding:NSUTF8StringEncoding];
                if (!text) {
                    text = [[NSString alloc] initWithData:data encoding:NSISOLatin1StringEncoding];
                }
                if (!text) {
                    completion(nil, data, nil);
                    return;
                }
                // 保留原文长度信息由 finishEntry 记录；这里先截断避免超大 NSString 回主线程。
                if (text.length > kMaxStoreChars) {
                    text = [text substringToIndex:kMaxStoreChars];
                }
                completion(text, [text dataUsingEncoding:NSUTF8StringEncoding], nil);
            });
        }];
        [task resume];
    };

    if (webView) {
        [webView.configuration.websiteDataStore.httpCookieStore getAllCookies:^(NSArray<NSHTTPCookie *> *allCookies) {
            NSMutableArray<NSHTTPCookie *> *matched = [NSMutableArray array];
            for (NSHTTPCookie *c in allCookies) {
                if ([self cookie:c matchesURL:url]) {
                    [matched addObject:c];
                }
            }
            startRequest(matched);
        }];
    } else {
        startRequest(@[]);
    }
}

@end
