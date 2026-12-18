#import <Foundation/Foundation.h>
#import <AppKit/AppKit.h>

NS_ASSUME_NONNULL_BEGIN

FOUNDATION_EXPORT NSNotificationName const BrowserNetworkPreferencesDidChangeNotification;

@interface BrowserNetworkPreferences : NSObject

@property (class, readonly, strong) BrowserNetworkPreferences *sharedPreferences;

/// 导航时是否保留历史请求。默认 NO（对齐 DevTools：跳转/刷新清空，只留当前页）。
@property (nonatomic, assign) BOOL preserveHistoryOnNavigation;
@property (nonatomic, assign) BOOL captureXHRBodies; // default YES：在请求当下截获 XHR/Fetch 正文
@property (nonatomic, assign) BOOL maskSensitiveHeaders; // default YES
@property (nonatomic, assign) BOOL panelKeepFront; // default NO
@property (nonatomic, assign) NSTimeInterval slowRequestThresholdMs; // default 200
@property (nonatomic, assign) CGFloat sidebarWidth; // default 380
@property (nonatomic, copy) NSString *windowFrameString; // NSStringFromRect
/// 资源列表精简模式（单行）。默认 YES。
@property (nonatomic, assign) BOOL listCompactMode;
/// 资源列表按时间倒序（最新在上）。默认 YES。按耗时排序时忽略本项。
@property (nonatomic, assign) BOOL listNewestFirst;
/// 资源列表按耗时排序（点击表头「耗时」）。默认 NO（按时间）。
@property (nonatomic, assign) BOOL listSortByDuration;
/// 按耗时排序时：YES=短→长，NO=长→短。默认 NO。
@property (nonatomic, assign) BOOL listDurationAscending;
/// 弹出窗口中左侧资源列表宽度。默认 200；拖分栏后记住。
@property (nonatomic, assign) CGFloat listPaneWidth;
/// 侧栏上下分割时列表区高度。默认 160；拖分栏后记住。
@property (nonatomic, assign) CGFloat listPaneHeight;
/// URL 排除关键词（子串模糊匹配，大小写不敏感）。命中则不出现在资源列表。
@property (nonatomic, copy) NSArray<NSString *> *urlExcludePatterns;

- (BOOL)urlStringIsExcluded:(nullable NSString *)urlString;
- (void)addURLExcludePattern:(NSString *)pattern;
- (void)removeURLExcludePattern:(NSString *)pattern;

@end

NS_ASSUME_NONNULL_END
