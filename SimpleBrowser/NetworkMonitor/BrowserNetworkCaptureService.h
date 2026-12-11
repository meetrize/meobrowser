#import <Foundation/Foundation.h>
#import <WebKit/WebKit.h>

@class BrowserNetworkSession;

NS_ASSUME_NONNULL_BEGIN

@interface BrowserNetworkCaptureService : NSObject

@property (nonatomic, weak, readonly, nullable) WKWebView *webView;
@property (nonatomic, weak, readonly, nullable) BrowserNetworkSession *session;
@property (nonatomic, assign, readonly, getter=isActive) BOOL active;

- (void)startForWebView:(WKWebView *)webView session:(BrowserNetworkSession *)session;
- (void)stop;
- (void)pause;
- (void)resume;
- (void)noteDocumentURL:(nullable NSURL *)url;
/// 主文档开始导航（provisional）：按偏好清空或保留历史。
- (void)noteNavigationStarted;
/// 主文档 commit 后：重装 Timing/XHR 探针（不清空列表）。
- (void)refreshProbesAfterNavigation;
/// SPA / History API 导致的 URL 变化（无 provisional/commit）。
- (void)noteWebViewURLChanged:(nullable NSURL *)url;
/// 仅按偏好重装 XHR 钩子，不清空记录。
- (void)reinstallOptionalHooks;

@end

NS_ASSUME_NONNULL_END
