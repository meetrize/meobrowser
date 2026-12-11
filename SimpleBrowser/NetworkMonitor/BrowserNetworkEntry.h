#import <Foundation/Foundation.h>
#import <AppKit/AppKit.h>

NS_ASSUME_NONNULL_BEGIN

typedef NS_ENUM(NSInteger, BrowserNetworkResourceType) {
    BrowserNetworkResourceTypeDocument = 0,
    BrowserNetworkResourceTypeStylesheet,
    BrowserNetworkResourceTypeImage,
    BrowserNetworkResourceTypeFont,
    BrowserNetworkResourceTypeScript,
    BrowserNetworkResourceTypeXHR,
    BrowserNetworkResourceTypeMedia,
    BrowserNetworkResourceTypeOther,
};

typedef NS_ENUM(NSInteger, BrowserNetworkBodyState) {
    BrowserNetworkBodyStateNone = 0,
    BrowserNetworkBodyStateLoading,
    BrowserNetworkBodyStateReady,
    BrowserNetworkBodyStateTruncated,
    BrowserNetworkBodyStateFailed,
};

typedef NS_ENUM(NSInteger, BrowserNetworkBodySource) {
    BrowserNetworkBodySourceNone = 0,
    BrowserNetworkBodySourceNetworkRefetch,
    BrowserNetworkBodySourceCacheFetch,
    BrowserNetworkBodySourceDOMSnapshot,
    BrowserNetworkBodySourceXHRHook,
};

FOUNDATION_EXPORT NSString *BrowserNetworkResourceTypeDisplayName(BrowserNetworkResourceType type);
FOUNDATION_EXPORT BrowserNetworkResourceType BrowserNetworkResourceTypeFromInitiator(NSString *_Nullable initiator, NSString *_Nullable mime, NSString *_Nullable urlString);

@interface BrowserNetworkEntry : NSObject

@property (nonatomic, copy) NSString *entryID;
@property (nonatomic, assign) NSInteger pageLoadID;
@property (nonatomic, copy, nullable) NSString *urlString;
@property (nonatomic, copy, nullable) NSString *method;
@property (nonatomic, assign) BrowserNetworkResourceType resourceType;
@property (nonatomic, assign) NSInteger statusCode;
@property (nonatomic, copy, nullable) NSString *mimeType;
@property (nonatomic, copy, nullable) NSString *statusText;
@property (nonatomic, copy, nullable) NSDictionary<NSString *, NSString *> *requestHeaders;
@property (nonatomic, copy, nullable) NSDictionary<NSString *, NSString *> *responseHeaders;
@property (nonatomic, assign) NSTimeInterval startTime; // absolute CFAbsoluteTime-ish via CACurrentMediaTime
@property (nonatomic, assign) NSTimeInterval durationMs;
@property (nonatomic, assign) long long transferSize;
@property (nonatomic, assign) long long encodedBodySize;
@property (nonatomic, assign) BOOL failed;
@property (nonatomic, copy, nullable) NSString *errorMessage;
@property (nonatomic, assign) BOOL fromCache;
@property (nonatomic, copy, nullable) NSString *resourceLoadKey;

@property (nonatomic, assign) BrowserNetworkBodyState bodyState;
@property (nonatomic, assign) BrowserNetworkBodySource bodySource;
@property (nonatomic, copy, nullable) NSString *bodyText;
@property (nonatomic, strong, nullable) NSData *bodyData;
@property (nonatomic, copy, nullable) NSString *bodyError;
/// 截断前原文/快照字符数（用于「已显示 N / 共 M」与显示全部）。
@property (nonatomic, assign) NSUInteger bodyOriginalCharCount;
/// 用户显式展开完整已存正文（默认只预览前缀，避免大 HTML 卡死主线程）。
@property (nonatomic, assign) BOOL bodyPreviewExpanded;

/// 请求生命周期结束后锁定元数据：禁止后续同 URL 回填/重定向改写本行（新请求应新建条目）。
@property (nonatomic, assign) BOOL snapshotLocked;
/// 正文一旦 Ready/Truncated 即封存：禁止自动再取/合并覆盖；仅用户「重新获取」可解封。
@property (nonatomic, assign) BOOL bodySealed;

- (void)lockSnapshot;
- (void)sealBody;
- (void)unsealBodyForExplicitRefetch;

@property (nonatomic, readonly) NSString *shortName;
/// 列表详细模式第二行：完整 path（含 query）。
@property (nonatomic, readonly) NSString *pathForList;
/// 不含主机的相对路径（如 `/assets/a/b.png`），供精简列表主标题。
@property (nonatomic, readonly) NSString *relativePathForList;
@property (nonatomic, readonly) NSString *host;
/// 方法单字母：GET→G、POST→P、PUT→U、DELETE→D…
@property (nonatomic, readonly) NSString *methodLetter;
@property (nonatomic, readonly) NSString *displayStatus;
@property (nonatomic, readonly) NSString *displaySize;
@property (nonatomic, readonly) NSString *displayDuration;
/// 列表用墙钟时分秒（如 `15:42:08`），由 `startTime`（CACurrentMediaTime）换算。
@property (nonatomic, readonly) NSString *clockTimeHM;
/// 方法方块背景色：按状态码区分（2xx 绿、4xx 橙、5xx 红、无状态灰等）。
@property (nonatomic, readonly, strong) NSColor *methodBadgeColor;
@property (nonatomic, readonly, getter=isTextLike) BOOL textLike;
@property (nonatomic, readonly, getter=isImageLike) BOOL imageLike;
@property (nonatomic, readonly, getter=isHTMLLike) BOOL HTMLLike;
@property (nonatomic, readonly, getter=isJSONLike) BOOL JSONLike;

- (void)mergeFromTimingName:(NSString *)name
              initiatorType:(nullable NSString *)initiator
                 durationMs:(NSTimeInterval)durationMs
               transferSize:(long long)transferSize
           encodedBodySize:(long long)encodedBodySize;

@end

NS_ASSUME_NONNULL_END
