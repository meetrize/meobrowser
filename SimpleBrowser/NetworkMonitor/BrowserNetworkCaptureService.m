#import "BrowserNetworkCaptureService.h"
#import "BrowserNetworkSession.h"
#import "BrowserNetworkEntry.h"
#import "BrowserNetworkPreferences.h"
#import "BrowserNetworkResourceLoadProbe.h"
#import "BrowserRiskHostPolicy.h"
#import "LoginAssistScriptMessageProxy.h"
#import <QuartzCore/QuartzCore.h>

static NSString * const kTimingHandler = @"meoNetworkTiming";
static NSString * const kXHRHandler = @"meoNetworkXHR";

@interface BrowserNetworkCaptureService () <WKScriptMessageHandler>
@property (nonatomic, weak, nullable) WKWebView *webView;
@property (nonatomic, weak, nullable) BrowserNetworkSession *session;
@property (nonatomic, strong) BrowserNetworkResourceLoadProbe *resourceProbe;
@property (nonatomic, strong, nullable) LoginAssistScriptMessageProxy *timingProxy;
@property (nonatomic, strong, nullable) LoginAssistScriptMessageProxy *xhrProxy;
@property (nonatomic, assign) BOOL timingInstalled;
@property (nonatomic, assign) BOOL xhrInstalled;
@property (nonatomic, assign) BOOL xhrUserScriptInstalled;
@property (nonatomic, assign) BOOL active;
@property (nonatomic, assign) BOOL observingWebViewURL;
@property (nonatomic, assign) BOOL suppressSPAURLHandling; // 整页导航期间忽略 URL KVO，避免重复清空
@property (nonatomic, copy, nullable) NSString *lastObservedURLString;
@property (nonatomic, strong, nullable) NSTimer *flushTimer;
@property (nonatomic, strong) NSMutableArray<NSDictionary *> *pendingTiming;
@property (nonatomic, strong) NSMutableArray<NSDictionary *> *pendingXHR;
@end

@implementation BrowserNetworkCaptureService

- (instancetype)init {
    self = [super init];
    if (self) {
        _resourceProbe = [[BrowserNetworkResourceLoadProbe alloc] init];
        _pendingTiming = [NSMutableArray array];
        _pendingXHR = [NSMutableArray array];
    }
    return self;
}

- (void)dealloc {
    [self stop];
}

- (void)startForWebView:(WKWebView *)webView session:(BrowserNetworkSession *)session {
    if (!webView || !session) return;
    // 同 WebView + Session 已在录制：勿 stop，但仍要确保探针/钩子在线（打开监视器后点 SPA 路由依赖此路径）。
    if (self.active && self.webView == webView && self.session == session) {
        session.recording = YES;
        session.paused = NO;
        [self noteDocumentURL:webView.URL];
        self.lastObservedURLString = webView.URL.absoluteString;
        [self.resourceProbe attachToWebView:webView session:session];
        [self installTimingProbe];
        [self installXHRProbeIfNeeded];
        [self beginObservingWebViewURLIfNeeded];
        return;
    }
    [self stop];
    self.webView = webView;
    self.session = session;
    session.recording = YES;
    session.paused = NO;
    self.active = YES;
    [self noteDocumentURL:webView.URL];
    self.lastObservedURLString = webView.URL.absoluteString;
    [self.resourceProbe attachToWebView:webView session:session];
    [self installTimingProbe];
    [self installXHRProbeIfNeeded];
    [self beginObservingWebViewURLIfNeeded];
    [self scheduleFlush];
}

- (void)noteDocumentURL:(NSURL *)url {
    self.session.documentHost = url.host;
}

- (void)stop {
    [self.flushTimer invalidate];
    self.flushTimer = nil;
    [self flushPending];
    [self endObservingWebViewURL];
    [self uninstallTimingProbe];
    [self uninstallXHRProbe];
    [self.resourceProbe detach];
    if (self.session) {
        self.session.recording = NO;
        self.session.paused = NO;
    }
    self.webView = nil;
    self.session = nil;
    self.active = NO;
    self.lastObservedURLString = nil;
    self.suppressSPAURLHandling = NO;
}

- (void)pause {
    if (!self.session) return;
    self.session.paused = YES;
}

- (void)resume {
    if (!self.session) return;
    self.session.paused = NO;
    [self installXHRProbeIfNeeded];
}

- (void)noteNavigationStarted {
    if (!self.active || !self.session) return;
    // 整页导航：忽略随后的 URL KVO，避免与 SPA 逻辑打架。
    self.suppressSPAURLHandling = YES;
    // 对齐 DevTools：新导航一开始就换世代；未「保留历史」则清空列表。
    [self.session beginPageLoadClearingIfNeeded];
}

- (void)refreshProbesAfterNavigation {
    if (!self.active || !self.webView || !self.session) return;
    [self noteDocumentURL:self.webView.URL];
    self.lastObservedURLString = self.webView.URL.absoluteString;
    // 导航后私有 ResourceLoad delegate 可能被冲掉，必须重挂。
    [self.resourceProbe attachToWebView:self.webView session:self.session];
    // 不清空列表（已在 provisional start 处理）；也不拆 XHR message handler。
    [self uninstallTimingProbeQuiet];
    WKWebView *wv = self.webView;
    BrowserNetworkSession *session = self.session;
    __weak typeof(self) weakSelf = self;
    dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(0.12 * NSEC_PER_SEC)),
                   dispatch_get_main_queue(), ^{
        __strong typeof(weakSelf) strongSelf = weakSelf;
        if (!strongSelf || !strongSelf.active) return;
        if (strongSelf.webView != wv || strongSelf.session != session) return;
        if (!session.recording || session.paused) return;
        [strongSelf installTimingProbe];
        [strongSelf installXHRProbeIfNeeded];
        [strongSelf pullExistingTimingEntries];
        strongSelf.suppressSPAURLHandling = NO;
    });
}

#pragma mark - SPA / URL KVO

- (void)beginObservingWebViewURLIfNeeded {
    WKWebView *wv = self.webView;
    if (!wv || self.observingWebViewURL) return;
    [wv addObserver:self forKeyPath:@"URL" options:NSKeyValueObservingOptionNew context:NULL];
    self.observingWebViewURL = YES;
}

- (void)endObservingWebViewURL {
    WKWebView *wv = self.webView;
    if (!wv || !self.observingWebViewURL) {
        self.observingWebViewURL = NO;
        return;
    }
    @try {
        [wv removeObserver:self forKeyPath:@"URL"];
    } @catch (__unused NSException *ex) {
    }
    self.observingWebViewURL = NO;
}

- (void)observeValueForKeyPath:(NSString *)keyPath
                      ofObject:(id)object
                        change:(NSDictionary<NSKeyValueChangeKey,id> *)change
                       context:(void *)context {
    (void)change;
    (void)context;
    if (![keyPath isEqualToString:@"URL"] || object != self.webView) {
        [super observeValueForKeyPath:keyPath ofObject:object change:change context:context];
        return;
    }
    [self noteWebViewURLChanged:self.webView.URL];
}

- (void)noteWebViewURLChanged:(NSURL *)url {
    if (!self.active || !self.session || self.session.paused || !self.session.recording) return;
    NSString *next = url.absoluteString ?: @"";
    if (next.length == 0) return;
    if ([next isEqualToString:self.lastObservedURLString ?: @""]) return;

    NSString *prev = self.lastObservedURLString;
    self.lastObservedURLString = next;
    [self noteDocumentURL:url];

    if (self.suppressSPAURLHandling) {
        // 整页导航的 URL 变化已由 provisional/commit 处理。
        return;
    }

    // SPA：无 provisional。仅 path/query 变化时当作软路由。
    NSURL *prevURL = prev.length ? [NSURL URLWithString:prev] : nil;
    NSString *prevHost = prevURL.host.lowercaseString ?: @"";
    NSString *nextHost = url.host.lowercaseString ?: @"";
    NSString *prevPath = prevURL.path ?: @"";
    NSString *nextPath = url.path ?: @"";
    NSString *prevQuery = prevURL.query ?: @"";
    NSString *nextQuery = url.query ?: @"";
    BOOL sameHost = (prevHost.length == 0) || [prevHost isEqualToString:nextHost];
    BOOL pathChanged = ![prevPath isEqualToString:nextPath] || ![prevQuery isEqualToString:nextQuery];
    if (!sameHost || !pathChanged) {
        return;
    }

    // 软路由换世代；未「保留历史」则清空。保留历史时仍递增 pageLoadID，避免同 URL 占位/补全串台。
    // 注意：部分站点先 XHR 再 pushState，清空可能丢掉已完成的接口；稍后 Performance/钩子会补一批。
    [self.session beginPageLoadClearingIfNeeded];

    // 记一条软路由「文档」占位，方便在列表里看到 quotes 路径（每次软路由独立一行）。
    BrowserNetworkEntry *doc = [[BrowserNetworkEntry alloc] init];
    doc.urlString = next;
    doc.method = @"GET";
    doc.resourceType = BrowserNetworkResourceTypeDocument;
    doc.statusCode = 200;
    doc.mimeType = @"text/html";
    doc.fromCache = YES;
    doc.startTime = CACurrentMediaTime();
    doc.durationMs = 0;
    // 独立 key：避免与真文档导航 / 同 URL 历史行合并。
    doc.resourceLoadKey = [NSString stringWithFormat:@"spa-doc|%@|%.6f|%@",
                           next, doc.startTime, doc.entryID];
    [self.session upsertEntry:doc];

    [self.resourceProbe attachToWebView:self.webView session:self.session];
    [self installTimingProbe];
    [self installXHRProbeIfNeeded];
    [self pullExistingTimingEntries];
    __weak typeof(self) weakSelf = self;
    // 软路由常「先 XHR 再 pushState」：清空后用 Performance buffer 补回；并再等一波后续请求。
    dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(0.2 * NSEC_PER_SEC)),
                   dispatch_get_main_queue(), ^{
        [weakSelf pullExistingTimingEntries];
        [weakSelf installXHRProbeIfNeeded];
    });
    dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(0.6 * NSEC_PER_SEC)),
                   dispatch_get_main_queue(), ^{
        [weakSelf pullExistingTimingEntries];
    });
}

- (void)reinstallOptionalHooks {
    if (!self.active || !self.webView || !self.session) return;
    [self uninstallXHRProbe];
    if (self.session.recording && !self.session.paused) {
        [self installXHRProbeIfNeeded];
    }
}

#pragma mark - Timing

- (NSString *)timingInstallJavaScript {
    return [NSString stringWithFormat:
     @"(function(){try{"
     @"if(window.__meoNetTiming){return 'exists';}"
     @"function send(e){try{window.webkit.messageHandlers.%@.postMessage({"
     @"name:String(e.name||''),initiatorType:String(e.initiatorType||''),"
     @"duration:Number(e.duration||0),transferSize:Number(e.transferSize||0),"
     @"encodedBodySize:Number(e.encodedBodySize||0),startTime:Number(e.startTime||0)"
     @"});}catch(ex){}}"
     @"var obs=new PerformanceObserver(function(list){list.getEntries().forEach(send);});"
     @"try{obs.observe({type:'resource',buffered:true});}catch(e1){try{obs.observe({entryTypes:['resource']});}catch(e2){}}"
     @"try{obs.observe({type:'navigation',buffered:true});}catch(e3){}"
     @"try{performance.getEntriesByType('resource').forEach(send);"
     @"var n=performance.getEntriesByType('navigation')[0];if(n)send({name:location.href,initiatorType:'navigation',duration:n.duration,transferSize:n.transferSize||0,encodedBodySize:n.encodedBodySize||0,startTime:n.startTime||0});"
     @"}catch(e4){}"
     @"window.__meoNetTiming={obs:obs,stop:function(){try{obs.disconnect();}catch(e){} try{delete window.__meoNetTiming;}catch(e){}}};"
     @"return 'ok';}catch(e){return String(e);}})();", kTimingHandler];
}

- (void)installTimingProbe {
    WKWebView *wv = self.webView;
    if (!wv || self.timingInstalled) return;
    WKUserContentController *cc = wv.configuration.userContentController;
    LoginAssistScriptMessageProxy *proxy = [[LoginAssistScriptMessageProxy alloc] init];
    proxy.target = self;
    self.timingProxy = proxy;
    @try {
        [cc removeScriptMessageHandlerForName:kTimingHandler];
    } @catch (__unused NSException *ex) {
    }
    [cc addScriptMessageHandler:proxy name:kTimingHandler];
    self.timingInstalled = YES;
    [wv evaluateJavaScript:[self timingInstallJavaScript] completionHandler:nil];
}

- (void)uninstallTimingProbeQuiet {
    WKWebView *wv = self.webView;
    if (wv && self.timingInstalled) {
        @try {
            [wv.configuration.userContentController removeScriptMessageHandlerForName:kTimingHandler];
        } @catch (__unused NSException *ex) {
        }
    }
    self.timingProxy.target = nil;
    self.timingProxy = nil;
    self.timingInstalled = NO;
}

- (void)uninstallTimingProbe {
    WKWebView *wv = self.webView;
    if (wv && self.timingInstalled) {
        // stop() 仅在非导航关键路径调用；失败可忽略。
        [wv evaluateJavaScript:@"(function(){try{if(window.__meoNetTiming&&window.__meoNetTiming.stop)window.__meoNetTiming.stop();}catch(e){} return 1;})();"
             completionHandler:nil];
    }
    [self uninstallTimingProbeQuiet];
}

- (void)pullExistingTimingEntries {
    [self.webView evaluateJavaScript:[self timingInstallJavaScript] completionHandler:nil];
}

#pragma mark - XHR hook（请求当下截获正文，不是事后重放）

/// 在 document-start / 运行时安装：拦截 fetch / XHR，把真实响应体 post 回原生。
- (NSString *)xhrInstallJavaScript {
    NSString *suppress = [BrowserRiskHostPolicy javaScriptShouldSuppressPageAutomationFunctionNamed:@"__meoNetRisk"];
    return [NSString stringWithFormat:
     @"/*__meoNetXHR_v1*/(function(){try{"
     @"%@;"
     @"if(typeof __meoNetRisk==='function' && __meoNetRisk()){return 'risk';}"
     @"function post(o){try{"
     @"  var h=window.webkit&&window.webkit.messageHandlers&&window.webkit.messageHandlers.%@;"
     @"  if(!h) return; h.postMessage(o);"
     @"}catch(e){}}"
     @"function takeBody(res){try{return res.clone().text().then(function(t){return t||'';}).catch(function(){return '';});}catch(e){return Promise.resolve('');}}"
     @"function wrapFetch(){var of=window.fetch; if(!of) return;"
     @"  if(of.__meoNet) return;"
     @"  window.__meoNetOrigFetch=of;"
     @"  var wrapped=function(){var args=arguments; var input=args[0]; var init=args[1]||{};"
     @"  var method='GET'; var url='';"
     @"  try{"
     @"    if(typeof input==='string'){url=input;}"
     @"    else if(input&&typeof input.url==='string'){url=input.url;}"
     @"    method=(init.method||(input&&input.method)||'GET')+'';"
     @"  }catch(e){}"
     @"  var t0=performance.now();"
     @"  return of.apply(this,args).then(function(res){"
     @"    takeBody(res).then(function(txt){"
     @"      post({kind:'fetch',method:String(method),url:String(url),status:res.status|0,"
     @"        mime:(res.headers&&res.headers.get('content-type'))||'',body:String(txt||'').slice(0,512000),"
     @"        duration:performance.now()-t0});"
     @"    });"
     @"    return res;"
     @"  });};"
     @"  wrapped.__meoNet=1; window.fetch=wrapped;}"
     @"function wrapXHR(){var X=window.XMLHttpRequest; if(!X) return;"
     @"  if(X.__meoNet) return;"
     @"  var open=X.prototype.open, send=X.prototype.send;"
     @"  window.__meoNetOrigXHROpen=open; window.__meoNetOrigXHRSend=send;"
     @"  X.prototype.open=function(m,u){this.__meoM=m; this.__meoU=u; return open.apply(this,arguments);};"
     @"  X.prototype.send=function(){var xhr=this; var t0=performance.now();"
     @"  xhr.addEventListener('loadend',function(){try{"
     @"    var body='';"
     @"    var rt=xhr.responseType||'';"
     @"    if(rt===''||rt==='text'){body=String(xhr.responseText||'');}"
     @"    else if(rt==='json'){try{body=JSON.stringify(xhr.response);}catch(e1){body='';}}"
     @"    post({kind:'xhr',method:String(xhr.__meoM||'GET'),url:String(xhr.__meoU||''),status:xhr.status|0,"
     @"      mime:xhr.getResponseHeader('content-type')||'',body:body.slice(0,512000),duration:performance.now()-t0});"
     @"  }catch(e){}});"
     @"  return send.apply(this,arguments);};"
     @"  X.__meoNet=1;}"
     @"function wrapHistory(){"
     @"  if(window.__meoNetHist) return;"
     @"  function emit(){try{post({kind:'spa',url:String(location.href||'')});}catch(e){}}"
     @"  var _ps=history.pushState, _rs=history.replaceState;"
     @"  history.pushState=function(){var r=_ps.apply(this,arguments); emit(); return r;};"
     @"  history.replaceState=function(){var r=_rs.apply(this,arguments); emit(); return r;};"
     @"  window.addEventListener('popstate', emit);"
     @"  window.__meoNetHist=1;}"
     @"wrapFetch(); wrapXHR(); wrapHistory();"
     @"window.__meoNetXHR={v:1,stop:function(){try{"
     @"  if(window.__meoNetOrigFetch){window.fetch=window.__meoNetOrigFetch; delete window.__meoNetOrigFetch;}"
     @"  var X=window.XMLHttpRequest;"
     @"  if(X&&window.__meoNetOrigXHROpen){X.prototype.open=window.__meoNetOrigXHROpen; delete window.__meoNetOrigXHROpen;}"
     @"  if(X&&window.__meoNetOrigXHRSend){X.prototype.send=window.__meoNetOrigXHRSend; delete window.__meoNetOrigXHRSend;}"
     @"  if(X) delete X.__meoNet;"
     @"  delete window.__meoNetXHR;"
     @"}catch(e){}}};"
     @"return 'ok';}catch(e){return String(e);}})();", suppress, kXHRHandler];
}

- (void)ensureXHRUserScriptInstalledInController:(WKUserContentController *)cc {
    if (self.xhrUserScriptInstalled || !cc) return;
    for (WKUserScript *existing in cc.userScripts) {
        if ([existing.source containsString:@"__meoNetXHR_v1"]) {
            self.xhrUserScriptInstalled = YES;
            return;
        }
    }
    WKUserScript *script = [[WKUserScript alloc] initWithSource:[self xhrInstallJavaScript]
                                                  injectionTime:WKUserScriptInjectionTimeAtDocumentStart
                                               forMainFrameOnly:NO];
    [cc addUserScript:script];
    self.xhrUserScriptInstalled = YES;
}

- (void)installXHRProbeIfNeeded {
    if (![BrowserNetworkPreferences sharedPreferences].captureXHRBodies) {
        [self uninstallXHRProbe];
        return;
    }
    WKWebView *wv = self.webView;
    if (!wv || !self.session.recording || self.session.paused) return;
    if ([BrowserRiskHostPolicy URLShouldSuppressPageAutomation:wv.URL]) {
        [self uninstallXHRProbe];
        return;
    }

    WKUserContentController *cc = wv.configuration.userContentController;
    if (!self.xhrInstalled) {
        LoginAssistScriptMessageProxy *proxy = [[LoginAssistScriptMessageProxy alloc] init];
        proxy.target = self;
        self.xhrProxy = proxy;
        @try {
            [cc removeScriptMessageHandlerForName:kXHRHandler];
        } @catch (__unused NSException *ex) {
        }
        [cc addScriptMessageHandler:proxy name:kXHRHandler];
        self.xhrInstalled = YES;
    } else {
        self.xhrProxy.target = self;
    }

    // document-start：下一导航起即可截获；当前文档再 evaluate 补装一次。
    [self ensureXHRUserScriptInstalledInController:cc];
    [wv evaluateJavaScript:[self xhrInstallJavaScript] completionHandler:nil];
}

- (void)uninstallXHRProbeQuiet {
    WKWebView *wv = self.webView;
    if (wv && self.xhrInstalled) {
        @try {
            [wv.configuration.userContentController removeScriptMessageHandlerForName:kXHRHandler];
        } @catch (__unused NSException *ex) {
        }
    }
    self.xhrProxy.target = nil;
    self.xhrProxy = nil;
    self.xhrInstalled = NO;
}

- (void)uninstallXHRProbe {
    WKWebView *wv = self.webView;
    if (wv && self.xhrInstalled) {
        [wv evaluateJavaScript:@"(function(){try{if(window.__meoNetXHR&&window.__meoNetXHR.stop)window.__meoNetXHR.stop();}catch(e){} return 1;})();"
             completionHandler:nil];
    }
    [self uninstallXHRProbeQuiet];
}

#pragma mark - Flush

- (void)scheduleFlush {
    [self.flushTimer invalidate];
    __weak typeof(self) weakSelf = self;
    self.flushTimer = [NSTimer scheduledTimerWithTimeInterval:0.1 repeats:YES block:^(__unused NSTimer *timer) {
        [weakSelf flushPending];
    }];
}

- (void)flushPending {
    if (self.pendingTiming.count == 0 && self.pendingXHR.count == 0) return;
    BrowserNetworkSession *session = self.session;
    if (!session || session.paused || !session.recording) {
        [self.pendingTiming removeAllObjects];
        [self.pendingXHR removeAllObjects];
        return;
    }
    NSArray *timing = [self.pendingTiming copy];
    NSArray *xhr = [self.pendingXHR copy];
    [self.pendingTiming removeAllObjects];
    [self.pendingXHR removeAllObjects];

    for (NSDictionary *d in timing) {
        NSString *name = [d[@"name"] description] ?: @"";
        if (name.length == 0) continue;
        NSTimeInterval perfStart = [d[@"startTime"] doubleValue];
        // Performance 用 name+startTime 稳定 id：同一次资源只补全；不同次同 URL 各自一行。
        // 软路由后再 pull 缓冲也不会覆盖其它历史行。
        NSString *timingKey = [NSString stringWithFormat:@"timing|%@|%.3f", name, perfStart];
        BrowserNetworkEntry *e = [session entryWithResourceLoadKey:timingKey];
        if (!e) {
            NSTimeInterval wallGuess = CACurrentMediaTime();
            BrowserNetworkEntry *recent =
                [session entryMatchingURL:name method:nil nearStartTime:wallGuess tolerance:2.0];
            // 并入当前世代近期同行（ResourceLoad 空壳 / 刚到的 XHR），禁止并入其它 timing/spa 占位或跨世代历史。
            BOOL canMerge = recent
                && recent.pageLoadID == session.pageLoadID
                && !(recent.resourceLoadKey.length
                     && ([recent.resourceLoadKey hasPrefix:@"spa-doc|"]
                         || [recent.resourceLoadKey hasPrefix:@"timing|"]));
            if (canMerge) {
                e = recent;
                [session registerAliasKey:timingKey forEntry:e];
            } else {
                e = [[BrowserNetworkEntry alloc] init];
                e.urlString = name;
                e.startTime = wallGuess;
                e.resourceLoadKey = timingKey;
            }
        }
        [e mergeFromTimingName:name
                 initiatorType:[d[@"initiatorType"] description]
                    durationMs:[d[@"duration"] doubleValue]
                  transferSize:[d[@"transferSize"] longLongValue]
               encodedBodySize:[d[@"encodedBodySize"] longLongValue]];
        if ([[d[@"initiatorType"] description] isEqualToString:@"navigation"]) {
            e.resourceType = BrowserNetworkResourceTypeDocument;
            e.method = @"GET";
        }
        [session upsertEntry:e];
    }

    for (NSDictionary *d in xhr) {
        NSString *kind = [d[@"kind"] description] ?: @"";
        if ([kind isEqualToString:@"spa"]) {
            NSString *spaURL = [d[@"url"] description] ?: @"";
            if (spaURL.length) {
                dispatch_async(dispatch_get_main_queue(), ^{
                    [self noteWebViewURLChanged:[NSURL URLWithString:spaURL]];
                });
            }
            continue;
        }
        NSString *url = [d[@"url"] description] ?: @"";
        if (url.length == 0) continue;
        // Resolve relative
        if (![url containsString:@"://"] && self.webView.URL) {
            NSURL *abs = [NSURL URLWithString:url relativeToURL:self.webView.URL];
            url = abs.absoluteString ?: url;
        }
        // 每一次 XHR/fetch 默认新行；仅当 Timing 刚建了「同 URL 近几秒」空壳时并入补正文，绝不覆盖更早的同 URL 历史。
        NSString *method = [d[@"method"] description] ?: @"GET";
        NSTimeInterval now = CACurrentMediaTime();
        NSString *xhrKey = [NSString stringWithFormat:@"xhr|%@|%@|%.6f|%@",
                            method, url, now, [[NSUUID UUID] UUIDString]];
        BrowserNetworkEntry *e =
            [session entryMatchingURL:url method:method nearStartTime:now tolerance:2.0];
        BOOL mergeIntoTimingShell = e
            && e.pageLoadID == session.pageLoadID
            && e.resourceLoadKey.length
            && [e.resourceLoadKey hasPrefix:@"timing|"]
            && e.bodySource != BrowserNetworkBodySourceXHRHook;
        if (!mergeIntoTimingShell) {
            e = [[BrowserNetworkEntry alloc] init];
            e.urlString = url;
            e.startTime = now;
            e.resourceLoadKey = xhrKey;
        } else {
            [session registerAliasKey:xhrKey forEntry:e];
        }
        e.method = method;
        e.statusCode = [d[@"status"] integerValue];
        e.mimeType = [d[@"mime"] description];
        e.durationMs = [d[@"duration"] doubleValue];
        e.resourceType = BrowserNetworkResourceTypeXHR;
        NSString *body = [d[@"body"] description];
        if (body.length) {
            e.bodyText = body;
            e.bodyState = body.length >= 512000 ? BrowserNetworkBodyStateTruncated : BrowserNetworkBodyStateReady;
            e.bodySource = BrowserNetworkBodySourceXHRHook;
            e.encodedBodySize = (long long)[body lengthOfBytesUsingEncoding:NSUTF8StringEncoding];
            [e sealBody];
        } else {
            [e lockSnapshot];
        }
        [session upsertEntry:e];
    }
}

- (void)userContentController:(WKUserContentController *)userContentController didReceiveScriptMessage:(WKScriptMessage *)message {
    (void)userContentController;
    if (![message.body isKindOfClass:[NSDictionary class]]) return;
    NSDictionary *body = (NSDictionary *)message.body;
    if ([message.name isEqualToString:kTimingHandler]) {
        [self.pendingTiming addObject:body];
    } else if ([message.name isEqualToString:kXHRHandler]) {
        NSString *kind = [body[@"kind"] description] ?: @"";
        if ([kind isEqualToString:@"spa"]) {
            NSString *spaURL = [body[@"url"] description] ?: @"";
            if (spaURL.length) {
                __weak typeof(self) weakSelf = self;
                dispatch_async(dispatch_get_main_queue(), ^{
                    [weakSelf noteWebViewURLChanged:[NSURL URLWithString:spaURL]];
                });
            }
            return;
        }
        [self.pendingXHR addObject:body];
    }
}

@end
