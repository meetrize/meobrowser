#import <Foundation/Foundation.h>
#import "BrowserNetworkEntry.h"

NS_ASSUME_NONNULL_BEGIN

FOUNDATION_EXPORT NSNotificationName const BrowserNetworkSessionDidChangeNotification;

typedef NS_ENUM(NSInteger, BrowserNetworkFilterType) {
    BrowserNetworkFilterTypeAll = 0,
    BrowserNetworkFilterTypeDocument,
    BrowserNetworkFilterTypeStylesheet,
    BrowserNetworkFilterTypeImage,
    BrowserNetworkFilterTypeFont,
    BrowserNetworkFilterTypeScript,
    BrowserNetworkFilterTypeXHR,
    BrowserNetworkFilterTypeOther,
};

@interface BrowserNetworkSession : NSObject

@property (nonatomic, copy, readonly) NSUUID *tabID;
@property (nonatomic, assign) BOOL recording;
@property (nonatomic, assign) BOOL paused;
@property (nonatomic, assign) NSInteger pageLoadID;
@property (nonatomic, copy, nullable) NSString *documentHost;
@property (nonatomic, strong, readonly) NSMutableArray<BrowserNetworkEntry *> *entries;
@property (nonatomic, strong, nullable) BrowserNetworkEntry *selectedEntry;
@property (nonatomic, assign) BrowserNetworkFilterType filterType;
@property (nonatomic, copy) NSString *filterQuery;
@property (nonatomic, assign) BOOL filterFailuresOnly;
@property (nonatomic, assign) BOOL filterThirdPartyOnly;
@property (nonatomic, assign) BOOL filterSlowOnly;
@property (nonatomic, assign) BOOL filterCachedOnly;     // 来自缓存
@property (nonatomic, assign) BOOL filterRedirectsOnly;  // 3xx
@property (nonatomic, assign) BOOL filterMutatingOnly;   // POST/PUT/PATCH/DELETE
@property (nonatomic, assign) NSInteger detailSegment; // 0摘要 1标头 2预览

- (instancetype)initWithTabID:(NSUUID *)tabID;

- (void)beginPageLoadClearingIfNeeded;
- (void)clear;
- (void)upsertEntry:(BrowserNetworkEntry *)entry;
/// 丢弃无有效 URL 的幽灵行（ResourceLoad 空壳等）。
- (void)removeEntry:(BrowserNetworkEntry *)entry;
/// 为已有条目登记额外 loadKey（例如 Timing 的 name+startTime），便于缓冲重放命中同一行而不覆盖其它同 URL 请求。
- (void)registerAliasKey:(NSString *)key forEntry:(BrowserNetworkEntry *)entry;
- (nullable BrowserNetworkEntry *)entryWithResourceLoadKey:(NSString *)key;
/// 最近一次同 URL 条目（仅便于展示；禁止当作「唯一请求」去覆盖历史）。
- (nullable BrowserNetworkEntry *)entryMatchingURL:(NSString *)urlString;
/// 同 URL（可选 method）且 startTime 接近的最近一条，用于 Timing/ResourceLoad 双源补全；找不到则返回 nil。
- (nullable BrowserNetworkEntry *)entryMatchingURL:(NSString *)urlString
                                           method:(nullable NSString *)method
                                    nearStartTime:(NSTimeInterval)startTime
                                        tolerance:(NSTimeInterval)toleranceSeconds;
- (NSArray<BrowserNetworkEntry *> *)filteredEntries;
- (NSDictionary<NSNumber *, NSNumber *> *)countsByType; // type -> count

@end

NS_ASSUME_NONNULL_END
