#import "MeoTaskRunner.h"
#import "MeoTask.h"
#import "MeoTaskRun.h"
#import "MeoTaskStore.h"
#import "MeoTaskHandler.h"
#import "MeoTaskReminderHandler.h"
#import "MeoTaskScraperHandler.h"
#import "MeoTaskSkillHandler.h"
#import "MeoTaskRecipeHandler.h"
#import "MeoTaskTabOpenHandler.h"
#import "MeoTaskNotifier.h"

NSNotificationName const MeoTaskRunnerDidFinishNotification = @"MeoTaskRunnerDidFinishNotification";

@interface MeoTaskRunner ()
@property (nonatomic, strong) NSMutableDictionary<NSString *, id<MeoTaskHandler>> *handlers;
@property (nonatomic, strong) NSMutableSet<NSString *> *runningIds;
@property (nonatomic, strong) dispatch_queue_t queue;
@end

@implementation MeoTaskRunner

+ (MeoTaskRunner *)sharedRunner {
    static MeoTaskRunner *r;
    static dispatch_once_t once;
    dispatch_once(&once, ^{
        r = [[MeoTaskRunner alloc] init];
        [r registerDefaultHandlers];
    });
    return r;
}

- (instancetype)init {
    self = [super init];
    if (self) {
        _handlers = [NSMutableDictionary dictionary];
        _runningIds = [NSMutableSet set];
        _queue = dispatch_queue_create("meo.task.runner", DISPATCH_QUEUE_SERIAL);
    }
    return self;
}

- (void)registerDefaultHandlers {
    NSArray *builtIns = @[
        [[MeoTaskReminderHandler alloc] init],
        [[MeoTaskScraperHandler alloc] init],
        [[MeoTaskSkillHandler alloc] init],
        [[MeoTaskRecipeHandler alloc] init],
        [[MeoTaskTabOpenHandler alloc] init],
    ];
    for (id<MeoTaskHandler> h in builtIns) {
        self.handlers[h.handledType] = h;
    }
}

- (void)runTaskId:(NSString *)taskId
           manual:(BOOL)manual
       completion:(void (^)(BOOL, NSError *))completion {
    if (!taskId.length) {
        if (completion) {
            completion(NO, [NSError errorWithDomain:@"MeoTaskRunner" code:1
                                           userInfo:@{ NSLocalizedDescriptionKey: @"无效任务" }]);
        }
        return;
    }
    dispatch_async(self.queue, ^{
        if ([self.runningIds containsObject:taskId]) {
            dispatch_async(dispatch_get_main_queue(), ^{
                if (completion) {
                    completion(NO, [NSError errorWithDomain:@"MeoTaskRunner" code:2
                                                   userInfo:@{ NSLocalizedDescriptionKey: @"任务正在运行" }]);
                }
            });
            return;
        }
        MeoTask *task = [MeoTaskStore.sharedStore taskWithId:taskId];
        if (!task) {
            dispatch_async(dispatch_get_main_queue(), ^{
                if (completion) {
                    completion(NO, [NSError errorWithDomain:@"MeoTaskRunner" code:3
                                                   userInfo:@{ NSLocalizedDescriptionKey: @"任务不存在" }]);
                }
            });
            return;
        }
        id<MeoTaskHandler> handler = self.handlers[task.type];
        if (!handler) {
            dispatch_async(dispatch_get_main_queue(), ^{
                if (completion) {
                    completion(NO, [NSError errorWithDomain:@"MeoTaskRunner" code:4
                                                   userInfo:@{ NSLocalizedDescriptionKey:
                        [NSString stringWithFormat:@"不支持的任务类型：%@", task.type] }]);
                }
            });
            return;
        }

        [self.runningIds addObject:taskId];
        MeoTaskRun *run = [MeoTaskRun runForTaskId:taskId manual:manual];
        task.lastStatus = MeoTaskRunStatusRunning;
        NSInteger maxAttempts = 1 + MAX(0, task.retryMax);
        NSTimeInterval backoff = task.retryBackoffSec > 0 ? task.retryBackoffSec : 60;

        [self executeHandler:handler
                        task:task
                         run:run
                     attempt:1
                 maxAttempts:maxAttempts
                     backoff:backoff
                  completion:completion];
    });
}

- (void)executeHandler:(id<MeoTaskHandler>)handler
                  task:(MeoTask *)task
                   run:(MeoTaskRun *)run
               attempt:(NSInteger)attempt
           maxAttempts:(NSInteger)maxAttempts
               backoff:(NSTimeInterval)backoff
            completion:(void (^)(BOOL, NSError *))completion {
    NSString *taskId = task.taskId;
    dispatch_async(dispatch_get_main_queue(), ^{
        [handler runTask:task run:run completion:^(BOOL ok, NSString *summary, NSError *error) {
            if (!ok && attempt < maxAttempts) {
                NSTimeInterval wait = backoff * attempt;
                dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(wait * NSEC_PER_SEC)),
                               self.queue, ^{
                    [self executeHandler:handler
                                    task:task
                                     run:run
                                 attempt:attempt + 1
                             maxAttempts:maxAttempts
                                 backoff:backoff
                              completion:completion];
                });
                return;
            }

            dispatch_async(self.queue, ^{
                run.finishedAt = [NSDate date];
                run.status = ok ? MeoTaskRunStatusSuccess : MeoTaskRunStatusFailure;
                NSString *finalSummary = summary;
                if (attempt > 1) {
                    NSString *suffix = [NSString stringWithFormat:@"（第 %ld 次尝试）", (long)attempt];
                    finalSummary = finalSummary.length
                        ? [finalSummary stringByAppendingString:suffix]
                        : suffix;
                }
                run.summary = finalSummary;
                run.errorMessage = error.localizedDescription;
                if (finalSummary.length) {
                    run.result = @{ @"summary": finalSummary, @"attempts": @(attempt) };
                } else {
                    run.result = @{ @"attempts": @(attempt) };
                }
                [self.runningIds removeObject:taskId];

                dispatch_async(dispatch_get_main_queue(), ^{
                    [MeoTaskStore.sharedStore appendRun:run];
                    if (!run.manual) {
                        [MeoTaskStore.sharedStore refreshNextRunForTaskId:taskId after:[NSDate date]];
                    }
                    [MeoTaskNotifier.sharedNotifier notifyTask:task run:run success:ok];
                    [[NSNotificationCenter defaultCenter] postNotificationName:MeoTaskRunnerDidFinishNotification
                                                                        object:self
                                                                      userInfo:@{ @"taskId": taskId ?: @"", @"ok": @(ok) }];
                    if (completion) completion(ok, error);
                });
            });
        }];
    });
}

@end
