#import <Foundation/Foundation.h>
#import <WebKit/WebKit.h>
#import "BrowserNetworkEntry.h"

NS_ASSUME_NONNULL_BEGIN

typedef void (^BrowserNetworkBodyLoaderCompletion)(BrowserNetworkEntry *entry);

@interface BrowserNetworkBodyLoader : NSObject

- (void)loadBodyForEntry:(BrowserNetworkEntry *)entry
               inWebView:(nullable WKWebView *)webView
            bypassCache:(BOOL)bypassCache
              completion:(BrowserNetworkBodyLoaderCompletion)completion;

- (void)cancel;

@end

NS_ASSUME_NONNULL_END
