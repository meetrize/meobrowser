#import "MeoTaskRun.h"

NSString * const MeoTaskRunStatusRunning = @"running";
NSString * const MeoTaskRunStatusSuccess = @"success";
NSString * const MeoTaskRunStatusFailure = @"failure";
NSString * const MeoTaskRunStatusCancelled = @"cancelled";

@implementation MeoTaskRun

+ (instancetype)runForTaskId:(NSString *)taskId manual:(BOOL)manual {
    MeoTaskRun *r = [[MeoTaskRun alloc] init];
    r.runId = [NSString stringWithFormat:@"run_%@", NSUUID.UUID.UUIDString];
    r.taskId = taskId ?: @"";
    r.status = MeoTaskRunStatusRunning;
    r.startedAt = [NSDate date];
    r.manual = manual;
    return r;
}

- (NSDictionary *)dictionaryRepresentation {
    NSMutableDictionary *d = [@{
        @"id": self.runId ?: @"",
        @"taskId": self.taskId ?: @"",
        @"status": self.status ?: @"",
        @"startedAt": @([self.startedAt timeIntervalSince1970]),
        @"manual": @(self.manual),
    } mutableCopy];
    if (self.finishedAt) d[@"finishedAt"] = @([self.finishedAt timeIntervalSince1970]);
    if (self.summary.length) d[@"summary"] = self.summary;
    if (self.errorMessage.length) d[@"error"] = self.errorMessage;
    if (self.result) d[@"result"] = self.result;
    return d;
}

+ (instancetype)runFromDictionary:(NSDictionary *)dict {
    if (![dict isKindOfClass:[NSDictionary class]]) return nil;
    NSString *rid = dict[@"id"];
    if (![rid isKindOfClass:[NSString class]] || !rid.length) return nil;
    MeoTaskRun *r = [[MeoTaskRun alloc] init];
    r.runId = rid;
    r.taskId = [dict[@"taskId"] isKindOfClass:[NSString class]] ? dict[@"taskId"] : @"";
    r.status = [dict[@"status"] isKindOfClass:[NSString class]] ? dict[@"status"] : MeoTaskRunStatusFailure;
    if (dict[@"startedAt"]) r.startedAt = [NSDate dateWithTimeIntervalSince1970:[dict[@"startedAt"] doubleValue]];
    else r.startedAt = [NSDate date];
    if (dict[@"finishedAt"]) r.finishedAt = [NSDate dateWithTimeIntervalSince1970:[dict[@"finishedAt"] doubleValue]];
    r.summary = [dict[@"summary"] isKindOfClass:[NSString class]] ? dict[@"summary"] : nil;
    r.errorMessage = [dict[@"error"] isKindOfClass:[NSString class]] ? dict[@"error"] : nil;
    r.result = [dict[@"result"] isKindOfClass:[NSDictionary class]] ? dict[@"result"] : nil;
    r.manual = [dict[@"manual"] boolValue];
    return r;
}

@end
