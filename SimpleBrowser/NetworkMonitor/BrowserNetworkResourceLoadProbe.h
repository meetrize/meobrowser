#import <Foundation/Foundation.h>
#import <WebKit/WebKit.h>

@class BrowserNetworkSession;

NS_ASSUME_NONNULL_BEGIN

/// 可选私有 `_WKResourceLoadDelegate` 封装；不可用时 no-op。
@interface BrowserNetworkResourceLoadProbe : NSObject

@property (nonatomic, weak, nullable) BrowserNetworkSession *session;
@property (nonatomic, weak, nullable) WKWebView *webView;

+ (BOOL)isSupported;

- (void)attachToWebView:(WKWebView *)webView session:(BrowserNetworkSession *)session;
- (void)detach;

@end

NS_ASSUME_NONNULL_END
