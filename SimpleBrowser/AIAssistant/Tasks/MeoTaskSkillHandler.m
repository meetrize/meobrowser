#import "MeoTaskSkillHandler.h"
#import "MeoTask.h"
#import "MeoTaskRun.h"
#import "MeoTaskUIBridge.h"

@implementation MeoTaskSkillHandler

- (NSString *)handledType {
    return MeoTaskTypeSkillRun;
}

- (void)runTask:(MeoTask *)task
            run:(MeoTaskRun *)run
     completion:(void (^)(BOOL, NSString *, NSError *))completion {
    (void)run;
    NSString *skillId = @"";
    id raw = task.payload[@"skillId"];
    if ([raw isKindOfClass:[NSString class]]) skillId = raw;
    if (skillId.length == 0) {
        if (completion) {
            completion(NO, nil, [NSError errorWithDomain:@"MeoTaskSkill" code:1
                                               userInfo:@{ NSLocalizedDescriptionKey: @"缺少 skillId" }]);
        }
        return;
    }
    BOOL autoSend = YES;
    if (task.payload[@"autoSend"]) autoSend = [task.payload[@"autoSend"] boolValue];
    [MeoTaskUIBridge.sharedBridge runSkillId:skillId autoSend:autoSend completion:completion];
}

@end
