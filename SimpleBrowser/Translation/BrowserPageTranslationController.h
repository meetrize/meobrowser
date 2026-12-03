#import <Cocoa/Cocoa.h>
#import <WebKit/WebKit.h>
#import "BrowserTranslationPipeline.h"

NS_ASSUME_NONNULL_BEGIN

@class BrowserTab;

typedef NS_ENUM(NSInteger, BrowserPageTranslationUIState) {
    BrowserPageTranslationUIStateIdle = 0,
    BrowserPageTranslationUIStateTranslating,
    BrowserPageTranslationUIStateTranslated,
};

/// 地址栏网页翻译：替换 / 双语对照 / 即指即译；优先软链 Safari（仅替换）；否则页内管道。
@interface BrowserPageTranslationController : NSObject

@property (nonatomic, weak, nullable) NSWindow *hostWindow;
/// 状态变化时回调（主线程），用于刷新地址栏按钮外观。
@property (nonatomic, copy, nullable) void (^uiStateDidChangeHandler)(void);

- (BOOL)isAvailable;

/// 构建与地址栏相同的整页翻译菜单（供按钮弹出或右键子菜单复用）。
- (NSMenu *)menuForWebView:(nullable WKWebView *)webView
                       tab:(nullable BrowserTab *)tab;

/// 弹出翻译菜单（锚定在按钮下）。
- (void)showMenuFromButton:(NSButton *)button
                 forWebView:(nullable WKWebView *)webView
                        tab:(nullable BrowserTab *)tab;

/// 主文档 commit 后通知，便于 Safari 引擎做语言检测。
- (void)webViewDidCommitNavigation:(WKWebView *)webView URL:(nullable NSURL *)url;

/// 主文档加载完成后通知；「再次翻译」在 reload 后在此启动；并按「默认翻译」偏好自动开译。
- (void)webViewDidFinishNavigation:(WKWebView *)webView
                               URL:(nullable NSURL *)url
                               tab:(nullable BrowserTab *)tab;

/// 标签关闭或 WebView 销毁时清理上下文。
- (void)invalidateForWebView:(WKWebView *)webView;

/// 主动按当前偏好模式翻译（默认替换→简体中文）。用于勾选「默认翻译」后立即生效。
- (void)translateWebView:(nullable WKWebView *)webView
                     tab:(nullable BrowserTab *)tab
      localeIdentifier:(NSString *)localeID
                  mode:(BrowserTranslationPresentationMode)mode;

/// 当前页是否处于「已翻译」态。
- (BOOL)isShowingTranslationForWebView:(nullable WKWebView *)webView;

/// 当前页是否正在翻译。
- (BOOL)isTranslatingWebView:(nullable WKWebView *)webView;

/// 综合 UI 状态（优先 translating）。
- (BrowserPageTranslationUIState)uiStateForWebView:(nullable WKWebView *)webView;

/// 当前页呈现模式（未翻译时返回 Replace）。
- (BrowserTranslationPresentationMode)presentationModeForWebView:(nullable WKWebView *)webView;

@end

NS_ASSUME_NONNULL_END
