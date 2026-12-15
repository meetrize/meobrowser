#import <Foundation/Foundation.h>

NS_ASSUME_NONNULL_BEGIN

@class WKDownload;

typedef NS_ENUM(NSInteger, BrowserDownloadState) {
    BrowserDownloadStatePending = 0,
    BrowserDownloadStateDownloading,
    BrowserDownloadStateCompleted,
    BrowserDownloadStateFailed,
    BrowserDownloadStateCancelled,
};

@interface BrowserDownloadItem : NSObject

@property (nonatomic, strong, readonly) NSUUID *itemID;
@property (nonatomic, copy) NSString *filename;
/// `<a download>` / 调用方指定的文件名；落盘时优先于 URL 末段。
@property (nonatomic, copy, nullable) NSString *preferredFilename;
/// YES 时按媒体启发式校验（豆包等）；普通附件 / zip 必须为 NO。
@property (nonatomic, assign) BOOL requiresMediaContent;
@property (nonatomic, copy, nullable) NSString *sourceHost;
@property (nonatomic, strong, nullable) NSURL *sourceURL;
@property (nonatomic, strong, nullable) NSURL *destinationURL;
@property (nonatomic, assign) BrowserDownloadState state;
@property (nonatomic, assign) double progress; // 0...1；未知总长时可用 indeterminate
@property (nonatomic, assign) BOOL hasKnownTotalUnitCount;
@property (nonatomic, assign) int64_t completedUnitCount;
@property (nonatomic, assign) int64_t totalUnitCount;
/// 估算下载速度（字节/秒）；非进行中为 0。
@property (nonatomic, assign) double bytesPerSecond;
@property (nonatomic, copy, nullable) NSString *errorMessage;
@property (nonatomic, strong, nullable) NSDate *createdAt;
@property (nonatomic, strong, nullable) NSDate *finishedAt;
@property (nonatomic, weak, nullable) WKDownload *download;
@property (nonatomic, assign) BOOL unread;

- (NSString *)statusDescription;
/// 根据最新已下载字节更新 `bytesPerSecond`（带平滑）。
- (void)noteProgressSampleWithCompletedUnitCount:(int64_t)completed;

@end

NS_ASSUME_NONNULL_END
