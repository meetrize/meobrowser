#import "MeoTaskReminderHandler.h"
#import "MeoTask.h"
#import "MeoTaskRun.h"

@implementation MeoTaskReminderHandler

- (NSString *)handledType {
    return MeoTaskTypeReminder;
}

- (void)runTask:(MeoTask *)task
            run:(MeoTaskRun *)run
     completion:(void (^)(BOOL, NSString *, NSError *))completion {
    (void)run;
    NSString *body = @"";
    id raw = task.payload[@"body"];
    if ([raw isKindOfClass:[NSString class]]) body = raw;
    NSString *summary = body.length ? body : (task.title ?: @"提醒");
    // 提醒本身无重活；通知由 Notifier 负责
    if (completion) completion(YES, summary, nil);
}

@end
