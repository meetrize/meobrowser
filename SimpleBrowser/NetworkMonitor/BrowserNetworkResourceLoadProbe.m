#import "BrowserNetworkResourceLoadProbe.h"
#import "BrowserNetworkSession.h"
#import "BrowserNetworkEntry.h"
#import <objc/message.h>
#import <objc/runtime.h>
#import <QuartzCore/QuartzCore.h>

#ifndef MEO_ENABLE_PRIVATE_RESOURCE_LOAD
#define MEO_ENABLE_PRIVATE_RESOURCE_LOAD 0
#endif

@interface BrowserNetworkResourceLoadProbe ()
@property (nonatomic, assign) BOOL attached;
@end

@implementation BrowserNetworkResourceLoadProbe

+ (BOOL)isSupported {
#if MEO_ENABLE_PRIVATE_RESOURCE_LOAD
    return YES;
#else
    return NO;
#endif
}

- (void)attachToWebView:(WKWebView *)webView session:(BrowserNetworkSession *)session {
    [self detach];
    self.webView = webView;
    self.session = session;
#if MEO_ENABLE_PRIVATE_RESOURCE_LOAD
    if (!webView) return;
    SEL setSel = NSSelectorFromString(@"_setResourceLoadDelegate:");
    if (![webView respondsToSelector:setSel]
        && class_getInstanceMethod(object_getClass(webView), setSel) == NULL) {
        return;
    }
    @try {
        void (*msg)(id, SEL, id) = (void (*)(id, SEL, id))objc_msgSend;
        msg(webView, setSel, self);
        self.attached = YES;
    } @catch (__unused NSException *ex) {
        self.attached = NO;
    }
#else
    (void)webView;
    (void)session;
#endif
}

- (void)detach {
#if MEO_ENABLE_PRIVATE_RESOURCE_LOAD
    WKWebView *wv = self.webView;
    if (wv && self.attached) {
        SEL setSel = NSSelectorFromString(@"_setResourceLoadDelegate:");
        if ([wv respondsToSelector:setSel]
            || class_getInstanceMethod(object_getClass(wv), setSel) != NULL) {
            @try {
                void (*msg)(id, SEL, id) = (void (*)(id, SEL, id))objc_msgSend;
                msg(wv, setSel, nil);
            } @catch (__unused NSException *ex) {
            }
        }
    }
#endif
    self.attached = NO;
    self.webView = nil;
    self.session = nil;
}

#if MEO_ENABLE_PRIVATE_RESOURCE_LOAD

- (NSString *)loadKeyFromInfo:(id)info {
    if (!info) return nil;
    @try {
        id rid = [info valueForKey:@"resourceLoadID"];
        if (rid) return [NSString stringWithFormat:@"%@", rid];
    } @catch (__unused NSException *ex) {
    }
    return [NSString stringWithFormat:@"%p", info];
}

- (BrowserNetworkEntry *)entryForInfo:(id)info create:(BOOL)create {
    BrowserNetworkSession *session = self.session;
    if (!session || session.paused || !session.recording) return nil;
    NSString *key = [self loadKeyFromInfo:info];
    BrowserNetworkEntry *e = [session entryWithResourceLoadKey:key];
    if (!e && create) {
        e = [[BrowserNetworkEntry alloc] init];
        e.resourceLoadKey = key;
        e.startTime = CACurrentMediaTime();
    }
    return e;
}

/// 尽量从 request / response / error 拼出可用 URL；WebKit 偶发 complete 时 request 尚未带上。
- (NSString *)bestURLStringFromRequest:(NSURLRequest *)request
                              response:(NSURLResponse *)response
                                 error:(NSError *)error {
    NSString *fromReq = request.URL.absoluteString;
    if (fromReq.length) return fromReq;
    NSString *fromResp = response.URL.absoluteString;
    if (fromResp.length) return fromResp;
    id failURL = error.userInfo[NSURLErrorFailingURLErrorKey];
    if ([failURL isKindOfClass:[NSURL class]]) {
        NSString *s = [(NSURL *)failURL absoluteString];
        if (s.length) return s;
    }
#pragma clang diagnostic push
#pragma clang diagnostic ignored "-Wdeprecated-declarations"
    // 旧错误偶发只有字符串 key；新系统优先走上面的 NSURLErrorFailingURLErrorKey。
    id failStr = error.userInfo[NSURLErrorFailingURLStringErrorKey];
#pragma clang diagnostic pop
    if ([failStr isKindOfClass:[NSString class]] && [(NSString *)failStr length] > 0) {
        return (NSString *)failStr;
    }
    return nil;
}

- (void)applyURLString:(NSString *)urlString toEntry:(BrowserNetworkEntry *)e {
    if (urlString.length == 0 || !e) return;
    if (e.urlString.length == 0) {
        e.urlString = urlString;
    }
}

- (NSDictionary<NSString *, NSString *> *)stringHeadersFromRequest:(NSURLRequest *)request {
    NSMutableDictionary *d = [NSMutableDictionary dictionary];
    [request.allHTTPHeaderFields enumerateKeysAndObjectsUsingBlock:^(NSString *key, NSString *obj, BOOL *stop) {
        (void)stop;
        if (key && obj) d[key] = obj;
    }];
    return d;
}

- (NSDictionary<NSString *, NSString *> *)stringHeadersFromResponse:(NSURLResponse *)response {
    if (![response isKindOfClass:[NSHTTPURLResponse class]]) return @{};
    NSHTTPURLResponse *http = (NSHTTPURLResponse *)response;
    NSMutableDictionary *d = [NSMutableDictionary dictionary];
    [http.allHeaderFields enumerateKeysAndObjectsUsingBlock:^(id key, id obj, BOOL *stop) {
        (void)stop;
        if ([key isKindOfClass:[NSString class]] && [obj isKindOfClass:[NSString class]]) {
            d[(NSString *)key] = (NSString *)obj;
        } else if (key && obj) {
            d[[key description]] = [obj description];
        }
    }];
    return d;
}

- (void)webView:(WKWebView *)webView resourceLoad:(id)loadInfo didSendRequest:(NSURLRequest *)request {
    (void)webView;
    NSString *url = [self bestURLStringFromRequest:request response:nil error:nil];
    // 无 URL 的探测请求不建行（WebKit 内部/取消的 speculative load 常见）。
    if (url.length == 0) return;
    BrowserNetworkEntry *e = [self entryForInfo:loadInfo create:YES];
    if (!e) return;
    if (e.snapshotLocked) {
        // 已封存快照：忽略迟到回调，避免改写历史行。
        return;
    }
    e.urlString = url;
    e.method = request.HTTPMethod.length ? request.HTTPMethod : @"GET";
    e.requestHeaders = [self stringHeadersFromRequest:request];
    [self.session upsertEntry:e];
}

- (void)webView:(WKWebView *)webView
   resourceLoad:(id)loadInfo
didPerformHTTPRedirection:(NSURLResponse *)response
     newRequest:(NSURLRequest *)request {
    (void)webView;
    BrowserNetworkEntry *e = [self entryForInfo:loadInfo create:YES];
    if (!e) return;
    if (e.snapshotLocked) return;
    NSString *url = [self bestURLStringFromRequest:request response:response error:nil];
    [self applyURLString:url toEntry:e];
    if (e.urlString.length == 0) return;
    e.method = request.HTTPMethod.length ? request.HTTPMethod : e.method;
    e.requestHeaders = [self stringHeadersFromRequest:request];
    [self.session upsertEntry:e];
}

- (void)webView:(WKWebView *)webView resourceLoad:(id)loadInfo didReceiveChallenge:(NSURLAuthenticationChallenge *)challenge {
    (void)webView;
    (void)loadInfo;
    (void)challenge;
}

- (void)webView:(WKWebView *)webView resourceLoad:(id)loadInfo didReceiveResponse:(NSURLResponse *)response {
    (void)webView;
    BrowserNetworkEntry *e = [self entryForInfo:loadInfo create:YES];
    if (!e) return;
    if (e.snapshotLocked) return;
    NSString *url = [self bestURLStringFromRequest:nil response:response error:nil];
    [self applyURLString:url toEntry:e];
    if (e.urlString.length == 0) return;
    e.mimeType = response.MIMEType;
    e.encodedBodySize = response.expectedContentLength >= 0 ? response.expectedContentLength : e.encodedBodySize;
    if ([response isKindOfClass:[NSHTTPURLResponse class]]) {
        NSHTTPURLResponse *http = (NSHTTPURLResponse *)response;
        e.statusCode = http.statusCode;
        e.responseHeaders = [self stringHeadersFromResponse:response];
    }
    e.resourceType = BrowserNetworkResourceTypeFromInitiator(nil, e.mimeType, e.urlString);
    [self.session upsertEntry:e];
}

- (void)webView:(WKWebView *)webView
   resourceLoad:(id)loadInfo
didCompleteWithError:(NSError *)error
       response:(NSURLResponse *)response {
    (void)webView;
    // create:NO：若从未 send/response 过，不要为「无 URL 的 complete」凭空建幽灵行。
    BrowserNetworkEntry *e = [self entryForInfo:loadInfo create:NO];
    BOOL created = NO;
    if (!e) {
        NSString *url = [self bestURLStringFromRequest:nil response:response error:error];
        if (url.length == 0) return;
        e = [self entryForInfo:loadInfo create:YES];
        created = YES;
        if (!e) return;
        e.urlString = url;
    }
    if (e.snapshotLocked) return;
    NSString *url = [self bestURLStringFromRequest:nil response:response error:error];
    [self applyURLString:url toEntry:e];
    if (e.urlString.length == 0) {
        // 仍无 URL：丢掉空壳，避免列表出现「— / 无效 URL」
        if (!created && [self.session.entries containsObject:e]) {
            [self.session removeEntry:e];
        }
        return;
    }
    if (response) {
        e.mimeType = response.MIMEType ?: e.mimeType;
        if ([response isKindOfClass:[NSHTTPURLResponse class]]) {
            e.statusCode = ((NSHTTPURLResponse *)response).statusCode;
            e.responseHeaders = [self stringHeadersFromResponse:response];
        }
    }
    if (error && error.code != 0) {
        // NSURLErrorCancelled often expected
        if (error.code != NSURLErrorCancelled) {
            e.failed = YES;
            e.errorMessage = error.localizedDescription;
        } else if (created && e.statusCode <= 0) {
            // 纯取消且无响应的新建行不留
            return;
        }
    }
    if (e.startTime > 0) {
        e.durationMs = (CACurrentMediaTime() - e.startTime) * 1000.0;
    }
    e.resourceType = BrowserNetworkResourceTypeFromInitiator(nil, e.mimeType, e.urlString);
    [e lockSnapshot];
    [self.session upsertEntry:e];
}

#endif

@end
