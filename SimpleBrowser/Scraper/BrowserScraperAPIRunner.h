#import <WebKit/WebKit.h>
#import "BrowserScraperModels.h"

NS_ASSUME_NONNULL_BEGIN

@class BrowserScraperAPIRunner;

@protocol BrowserScraperAPIRunnerDelegate <NSObject>
@optional
- (void)scraperAPIRunner:(BrowserScraperAPIRunner *)runner didAppendRows:(NSArray<NSDictionary *> *)rows totalRows:(NSInteger)totalRows page:(NSInteger)page;
- (void)scraperAPIRunner:(BrowserScraperAPIRunner *)runner didLog:(NSString *)line;
- (void)scraperAPIRunner:(BrowserScraperAPIRunner *)runner
didFinishWithRows:(NSArray<NSDictionary *> *)rows
                   error:(NSError *_Nullable)error;
@end

/// 在 WKWebView 页面上下文中 fetch JSON API，按 api.itemsPath + fields.path 映射成行。
@interface BrowserScraperAPIRunner : NSObject

@property (nonatomic, weak, nullable) id<BrowserScraperAPIRunnerDelegate> delegate;
@property (nonatomic, assign, readonly) BOOL running;
@property (nonatomic, assign, readonly) BOOL trialMode;
/// 已应用字段处理后的行（导出 / Feed 用）。
@property (nonatomic, copy, readonly) NSArray<NSDictionary *> *previewRows;
/// 抽取原文（含绝对 URL 补全，未跑 transforms）；侧栏改处理步骤时可重算预览。
@property (nonatomic, copy, readonly) NSArray<NSDictionary *> *previewRawRows;

/// trialMode=YES 时最多 min(maxPages, 10) 页，不写 sink（由调用方决定导出）。
- (void)startWithRecipe:(BrowserScraperRecipe *)recipe
                webView:(WKWebView *)webView
              trialMode:(BOOL)trialMode;

- (void)cancel;

/// 仅请求第一页并返回原始 JSON 摘要（供侧栏「试请求」）；不推进分页。
+ (void)probeFirstPageWithRecipe:(BrowserScraperRecipe *)recipe
                         webView:(WKWebView *)webView
                      completion:(void (^)(NSInteger status, NSString *_Nullable bodyPreview, NSArray<NSDictionary *> *_Nullable sampleRows, NSError *_Nullable error))completion;

@end

NS_ASSUME_NONNULL_END
