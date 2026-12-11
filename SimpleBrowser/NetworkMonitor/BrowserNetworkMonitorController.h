#import <Cocoa/Cocoa.h>
#import <WebKit/WebKit.h>

@class BrowserNetworkMonitorController;
@class BrowserTab;

NS_ASSUME_NONNULL_BEGIN

@protocol BrowserNetworkMonitorControllerDelegate <NSObject>
- (void)networkMonitorDidRequestClose:(BrowserNetworkMonitorController *)controller;
- (void)networkMonitor:(BrowserNetworkMonitorController *)controller didChangeWidth:(CGFloat)width;
- (nullable WKWebView *)networkMonitorCurrentWebView:(BrowserNetworkMonitorController *)controller;
- (nullable BrowserTab *)networkMonitorCurrentTab:(BrowserNetworkMonitorController *)controller;
- (void)networkMonitorDidRequestOpenWebInspector:(BrowserNetworkMonitorController *)controller;
- (void)networkMonitorDidRequestToggleDOMInspector:(BrowserNetworkMonitorController *)controller;
- (BOOL)networkMonitorDOMInspectorIsActive:(BrowserNetworkMonitorController *)controller;
@optional
- (void)networkMonitorVisibilityDidChange:(BrowserNetworkMonitorController *)controller;
@end

@interface BrowserNetworkMonitorController : NSObject

@property (nonatomic, strong, readonly) NSView *view;
@property (nonatomic, weak, nullable) id<BrowserNetworkMonitorControllerDelegate> delegate;
@property (nonatomic, assign, readonly) BOOL visible;
@property (nonatomic, assign, readonly) BOOL poppedOut;
@property (nonatomic, assign, readonly) BOOL isPresented; // visible in sidebar or popped out

- (void)setVisible:(BOOL)visible animated:(BOOL)animated;
- (void)togglePopOut;
- (void)attachToTab:(nullable BrowserTab *)tab webView:(nullable WKWebView *)webView;
/// 主文档开始导航（点击跳转 / 地址栏 / 刷新的 provisional）。
- (void)notifyMainDocumentNavigationStartedForWebView:(WKWebView *)webView;
- (void)notifyMainDocumentCommittedForWebView:(WKWebView *)webView;
/// SPA History API / URL KVO（无整页导航时）。
- (void)notifyWebViewURLChanged:(WKWebView *)webView;
- (void)stopCaptureIfNeeded;

@end

NS_ASSUME_NONNULL_END
