#import "BrowserDownloadItem.h"

@interface BrowserDownloadItem ()
@property (nonatomic, strong, nullable) NSDate *speedSampleDate;
@property (nonatomic, assign) int64_t speedSampleBytes;
@end

@implementation BrowserDownloadItem

- (instancetype)init {
    self = [super init];
    if (self) {
        _itemID = [NSUUID UUID];
        _filename = @"下载中";
        _state = BrowserDownloadStatePending;
        _createdAt = [NSDate date];
        _unread = NO;
        _speedSampleBytes = -1;
    }
    return self;
}

- (void)noteProgressSampleWithCompletedUnitCount:(int64_t)completed {
    NSDate *now = [NSDate date];
    if (self.speedSampleDate && self.speedSampleBytes >= 0) {
        NSTimeInterval dt = [now timeIntervalSinceDate:self.speedSampleDate];
        if (dt >= 0.2) {
            int64_t delta = completed - self.speedSampleBytes;
            if (delta >= 0) {
                double instant = (double)delta / dt;
                if (self.bytesPerSecond > 0) {
                    self.bytesPerSecond = self.bytesPerSecond * 0.65 + instant * 0.35;
                } else {
                    self.bytesPerSecond = instant;
                }
            }
            self.speedSampleDate = now;
            self.speedSampleBytes = completed;
        }
    } else {
        self.speedSampleDate = now;
        self.speedSampleBytes = completed;
    }
}

- (NSString *)statusDescription {
    switch (self.state) {
        case BrowserDownloadStatePending:
            return @"准备中…";
        case BrowserDownloadStateDownloading: {
            NSByteCountFormatter *fmt = [[NSByteCountFormatter alloc] init];
            fmt.countStyle = NSByteCountFormatterCountStyleFile;
            NSMutableString *parts = [NSMutableString string];
            if (self.hasKnownTotalUnitCount && self.totalUnitCount > 0) {
                NSString *done = [fmt stringFromByteCount:self.completedUnitCount];
                NSString *total = [fmt stringFromByteCount:self.totalUnitCount];
                NSInteger pct = (NSInteger)llround(self.progress * 100.0);
                [parts appendFormat:@"%@ / %@ · %ld%%", done, total, (long)pct];
            } else if (self.completedUnitCount > 0) {
                [parts appendFormat:@"已下载 %@", [fmt stringFromByteCount:self.completedUnitCount]];
            } else {
                [parts appendString:@"下载中…"];
            }
            if (self.bytesPerSecond > 1) {
                [parts appendFormat:@" · %@/s", [fmt stringFromByteCount:(long long)llround(self.bytesPerSecond)]];
            }
            return parts;
        }
        case BrowserDownloadStateCompleted:
            return @"完成";
        case BrowserDownloadStateFailed:
            return self.errorMessage.length > 0 ? self.errorMessage : @"失败";
        case BrowserDownloadStateCancelled:
            return @"已取消";
    }
    return @"";
}

@end
