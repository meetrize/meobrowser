#import "MeoTaskNotifier.h"
#import "MeoTask.h"
#import "MeoTaskRun.h"
#import "MeoTaskStore.h"
#import "CompanionChannel.h"
#import <UserNotifications/UserNotifications.h>

NSNotificationName const MeoTaskInAppNotifyNotification = @"MeoTaskInAppNotifyNotification";
NSString * const MeoTaskInAppNotifyTitleKey = @"title";
NSString * const MeoTaskInAppNotifyBodyKey = @"body";
NSString * const MeoTaskInAppNotifyTaskIdKey = @"taskId";

@implementation MeoTaskNotifier

+ (MeoTaskNotifier *)sharedNotifier {
    static MeoTaskNotifier *n;
    static dispatch_once_t once;
    dispatch_once(&once, ^{
        n = [[MeoTaskNotifier alloc] init];
    });
    return n;
}

- (NSString *)alarmIdentifierForTaskId:(NSString *)taskId {
    return [NSString stringWithFormat:@"meo.task.alarm.%@", taskId ?: @"x"];
}

- (void)requestMacOSAuthorizationIfNeeded {
    UNUserNotificationCenter *center = UNUserNotificationCenter.currentNotificationCenter;
    [center getNotificationSettingsWithCompletionHandler:^(UNNotificationSettings *settings) {
        if (settings.authorizationStatus == UNAuthorizationStatusNotDetermined) {
            [center requestAuthorizationWithOptions:(UNAuthorizationOptionAlert | UNAuthorizationOptionSound)
                                  completionHandler:^(__unused BOOL granted, __unused NSError *error) {}];
        }
    }];
}

- (NSString *)render:(NSString *)tmpl task:(MeoTask *)task run:(MeoTaskRun *)run success:(BOOL)success {
    NSString *s = tmpl.length ? tmpl : (success ? @"{{title}}" : @"{{title}} 失败");
    s = [s stringByReplacingOccurrencesOfString:@"{{title}}" withString:task.title ?: @""];
    s = [s stringByReplacingOccurrencesOfString:@"{{type}}" withString:task.type ?: @""];
    s = [s stringByReplacingOccurrencesOfString:@"{{status}}" withString:success ? @"成功" : @"失败"];
    s = [s stringByReplacingOccurrencesOfString:@"{{result.summary}}" withString:run.summary ?: @""];
    s = [s stringByReplacingOccurrencesOfString:@"{{error}}" withString:run.errorMessage ?: @""];
    return s;
}

- (void)notifyTask:(MeoTask *)task run:(MeoTaskRun *)run success:(BOOL)success {
    if (!task) return;
    if (success && !task.notifyOnSuccess) return;
    if (!success && !task.notifyOnFailure) return;

    // 应用内已跑提醒：取消双写闹钟，避免重复响
    if ([task.type isEqualToString:MeoTaskTypeReminder]) {
        [self cancelSystemAlarmForTaskId:task.taskId];
    }

    MeoTaskStore *store = MeoTaskStore.sharedStore;
    NSArray *channels = task.channelIds.count
        ? task.channelIds
        : (success ? store.defaultSuccessChannelIds : store.defaultFailureChannelIds);

    NSString *title = [self render:task.notifyTitleTemplate ?: @"{{title}}" task:task run:run success:success];
    NSString *bodyDefault = success
        ? (run.summary.length ? @"{{result.summary}}" : @"任务已完成")
        : (run.errorMessage.length ? @"{{error}}" : @"任务失败");
    NSString *body = [self render:task.notifyBodyTemplate ?: bodyDefault task:task run:run success:success];

    for (NSString *cid in channels) {
        if (![cid isKindOfClass:[NSString class]]) continue;
        if ([cid isEqualToString:@"macos"] && store.channelMacOSEnabled) {
            [self deliverMacOSTitle:title body:body taskId:task.taskId];
        } else if ([cid isEqualToString:@"inapp"] && store.channelInAppEnabled) {
            [self deliverInAppTitle:title body:body taskId:task.taskId];
        } else if ([cid isEqualToString:@"companion"] && store.channelCompanionEnabled) {
            [self deliverCompanionTitle:title body:body taskId:task.taskId];
        }
    }
}

- (void)deliverInAppTitle:(NSString *)title body:(NSString *)body taskId:(NSString *)taskId {
    NSDictionary *info = @{
        MeoTaskInAppNotifyTitleKey: title ?: @"",
        MeoTaskInAppNotifyBodyKey: body ?: @"",
        MeoTaskInAppNotifyTaskIdKey: taskId ?: @"",
    };
    dispatch_async(dispatch_get_main_queue(), ^{
        [[NSNotificationCenter defaultCenter] postNotificationName:MeoTaskInAppNotifyNotification
                                                            object:self
                                                          userInfo:info];
    });
}

- (void)deliverMacOSTitle:(NSString *)title body:(NSString *)body taskId:(NSString *)taskId {
    [self requestMacOSAuthorizationIfNeeded];
    UNMutableNotificationContent *content = [[UNMutableNotificationContent alloc] init];
    content.title = title.length ? title : @"计划任务";
    content.body = body.length ? body : @"";
    content.sound = [UNNotificationSound defaultSound];
    if (taskId.length) content.userInfo = @{ @"taskId": taskId, @"meoKind": @"task.result" };

    NSString *ident = [NSString stringWithFormat:@"meo.task.%@.%@", taskId ?: @"x", NSUUID.UUID.UUIDString];
    UNNotificationRequest *req = [UNNotificationRequest requestWithIdentifier:ident
                                                                      content:content
                                                                      trigger:nil];
    [UNUserNotificationCenter.currentNotificationCenter addNotificationRequest:req
                                                         withCompletionHandler:^(__unused NSError *error) {}];
}

- (void)deliverCompanionTitle:(NSString *)title body:(NSString *)body taskId:(NSString *)taskId {
    // 失败不重试轰炸：单次尝试
    [CompanionChannel.sharedChannel sendMacNotificationTitle:title body:body taskId:taskId];
}

- (void)sendTestNotificationWithCompletion:(void (^)(NSString *))completion {
    MeoTaskStore *store = MeoTaskStore.sharedStore;
    NSMutableArray *parts = [NSMutableArray array];
    NSString *title = @"计划任务测试";
    NSString *body = @"这是一条渠道测试通知";

    if (store.channelMacOSEnabled) {
        [self deliverMacOSTitle:title body:body taskId:@"test"];
        [parts addObject:@"macos✓"];
    } else {
        [parts addObject:@"macos关闭"];
    }
    if (store.channelInAppEnabled) {
        [self deliverInAppTitle:title body:body taskId:@"test"];
        [parts addObject:@"inapp✓"];
    } else {
        [parts addObject:@"inapp关闭"];
    }
    if (store.channelCompanionEnabled) {
        BOOL ok = [CompanionChannel.sharedChannel sendMacNotificationTitle:title body:body taskId:@"test"];
        [parts addObject:ok ? @"companion✓" : @"companion未连接"];
    } else {
        [parts addObject:@"companion关闭"];
    }
    if (completion) completion([parts componentsJoinedByString:@" · "]);
}

- (void)syncSystemAlarmForTask:(MeoTask *)task {
    if (!task.taskId.length) return;
    [self cancelSystemAlarmForTaskId:task.taskId];
    if (!task.enabled) return;
    if (![task.type isEqualToString:MeoTaskTypeReminder]) return;
    if (![task.scheduleKind isEqualToString:MeoTaskScheduleOnce]) return;
    NSDate *fire = task.fireAt ?: task.nextRunAt;
    if (!fire || [fire timeIntervalSinceNow] < 1) return;

    [self requestMacOSAuthorizationIfNeeded];
    UNMutableNotificationContent *content = [[UNMutableNotificationContent alloc] init];
    content.title = task.title.length ? task.title : @"提醒";
    NSString *body = @"";
    id raw = task.payload[@"body"];
    if ([raw isKindOfClass:[NSString class]]) body = raw;
    content.body = body.length ? body : @"计划提醒";
    content.sound = [UNNotificationSound defaultSound];
    content.userInfo = @{
        @"taskId": task.taskId,
        @"meoKind": @"task.alarm",
        @"deepLink": [NSString stringWithFormat:@"meobrowser://tasks?id=%@", task.taskId],
    };

    NSDateComponents *comps = [[NSCalendar currentCalendar]
                               components:(NSCalendarUnitYear | NSCalendarUnitMonth | NSCalendarUnitDay |
                                           NSCalendarUnitHour | NSCalendarUnitMinute | NSCalendarUnitSecond)
                               fromDate:fire];
    UNCalendarNotificationTrigger *trigger =
        [UNCalendarNotificationTrigger triggerWithDateMatchingComponents:comps repeats:NO];
    UNNotificationRequest *req =
        [UNNotificationRequest requestWithIdentifier:[self alarmIdentifierForTaskId:task.taskId]
                                             content:content
                                             trigger:trigger];
    [UNUserNotificationCenter.currentNotificationCenter addNotificationRequest:req
                                                         withCompletionHandler:^(__unused NSError *error) {}];
}

- (void)cancelSystemAlarmForTaskId:(NSString *)taskId {
    if (!taskId.length) return;
    NSString *ident = [self alarmIdentifierForTaskId:taskId];
    [UNUserNotificationCenter.currentNotificationCenter
     removePendingNotificationRequestsWithIdentifiers:@[ ident ]];
    [UNUserNotificationCenter.currentNotificationCenter
     removeDeliveredNotificationsWithIdentifiers:@[ ident ]];
}

@end
