#import <Foundation/Foundation.h>

@class MeoTask;
@class MeoTaskRun;

NS_ASSUME_NONNULL_BEGIN

FOUNDATION_EXPORT NSNotificationName const MeoTaskInAppNotifyNotification;
FOUNDATION_EXPORT NSString * const MeoTaskInAppNotifyTitleKey;
FOUNDATION_EXPORT NSString * const MeoTaskInAppNotifyBodyKey;
FOUNDATION_EXPORT NSString * const MeoTaskInAppNotifyTaskIdKey;

@interface MeoTaskNotifier : NSObject

@property (class, readonly, strong) MeoTaskNotifier *sharedNotifier;

- (void)requestMacOSAuthorizationIfNeeded;

- (void)notifyTask:(MeoTask *)task
               run:(MeoTaskRun *)run
           success:(BOOL)success;

/// 测试渠道：向已启用渠道各发一条样例（Companion 需已连接）。
- (void)sendTestNotificationWithCompletion:(void (^ _Nullable)(NSString *status))completion;

/// 提醒类双写：为 once 任务登记系统通知闹钟（App 未跑也能响）。
- (void)syncSystemAlarmForTask:(MeoTask *)task;
- (void)cancelSystemAlarmForTaskId:(NSString *)taskId;

@end

NS_ASSUME_NONNULL_END
