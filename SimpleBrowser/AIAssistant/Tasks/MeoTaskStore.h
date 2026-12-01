#import <Foundation/Foundation.h>

@class MeoTask;
@class MeoTaskRun;

NS_ASSUME_NONNULL_BEGIN

FOUNDATION_EXPORT NSNotificationName const MeoTaskStoreDidChangeNotification;
FOUNDATION_EXPORT NSNotificationName const MeoTaskRunsDidChangeNotification;

@interface MeoTaskStore : NSObject

@property (class, readonly, strong) MeoTaskStore *sharedStore;

- (NSArray<MeoTask *> *)allTasks;
- (NSArray<MeoTask *> *)enabledTasksSortedByNextRun;
- (nullable MeoTask *)taskWithId:(NSString *)taskId;
/// scraper.run 且 payload.recipeId 匹配的任务（按更新时间新→旧）
- (NSArray<MeoTask *> *)scraperTasksForRecipeId:(NSString *)recipeId;
/// 最近 N 次运行的成功/失败计数（用于面板摘要）
- (NSDictionary *)runStatsLimitedToRecent:(NSUInteger)limit;

- (BOOL)saveTask:(MeoTask *)task error:(NSError *_Nullable *_Nullable)error;
- (BOOL)deleteTaskId:(NSString *)taskId error:(NSError *_Nullable *_Nullable)error;
- (void)setEnabled:(BOOL)enabled forTaskId:(NSString *)taskId;
- (void)refreshNextRunForTaskId:(NSString *)taskId after:(NSDate *)date;

- (void)appendRun:(MeoTaskRun *)run;
- (NSArray<MeoTaskRun *> *)recentRunsLimit:(NSUInteger)limit;
- (NSArray<MeoTaskRun *> *)runsForTaskId:(NSString *)taskId limit:(NSUInteger)limit;

/// 渠道默认（macos + inapp；companion 需用户显式勾选）
@property (nonatomic, copy) NSArray<NSString *> *defaultSuccessChannelIds;
@property (nonatomic, copy) NSArray<NSString *> *defaultFailureChannelIds;
@property (nonatomic, assign) BOOL channelMacOSEnabled;
@property (nonatomic, assign) BOOL channelInAppEnabled;
@property (nonatomic, assign) BOOL channelCompanionEnabled;

- (void)reloadFromDisk;

@end

NS_ASSUME_NONNULL_END
