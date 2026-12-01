#import "MeoTaskScheduler.h"
#import "MeoTask.h"
#import "MeoTaskStore.h"
#import "MeoTaskRunner.h"
#import <AppKit/AppKit.h>

@interface MeoTaskScheduler ()
@property (nonatomic, strong, nullable) NSTimer *timer;
@property (nonatomic, assign) BOOL started;
@end

@implementation MeoTaskScheduler

+ (MeoTaskScheduler *)sharedScheduler {
    static MeoTaskScheduler *s;
    static dispatch_once_t once;
    dispatch_once(&once, ^{
        s = [[MeoTaskScheduler alloc] init];
    });
    return s;
}

- (instancetype)init {
    self = [super init];
    if (self) {
        __weak typeof(self) weakSelf = self;
        [[NSNotificationCenter defaultCenter] addObserverForName:MeoTaskStoreDidChangeNotification
                                                          object:nil
                                                           queue:NSOperationQueue.mainQueue
                                                      usingBlock:^(__unused NSNotification *n) {
            [weakSelf reschedule];
        }];
        [[NSNotificationCenter defaultCenter] addObserverForName:NSApplicationDidBecomeActiveNotification
                                                          object:nil
                                                           queue:NSOperationQueue.mainQueue
                                                      usingBlock:^(__unused NSNotification *n) {
            [weakSelf catchUpMissed];
            [weakSelf reschedule];
        }];
    }
    return self;
}

- (void)start {
    self.started = YES;
    // 到期任务交给 timer/fireDue，避免与 catch-up 双跑
    [self reschedule];
}

- (void)stop {
    self.started = NO;
    [self.timer invalidate];
    self.timer = nil;
}

- (void)catchUpMissed {
    NSDate *now = [NSDate date];
    // misfire: 只补跑「已到期」的每个任务最近一次
    for (MeoTask *t in MeoTaskStore.sharedStore.enabledTasksSortedByNextRun) {
        if (!t.nextRunAt) continue;
        if ([t.nextRunAt timeIntervalSinceDate:now] > 0) continue;
        // 过期超过 24h 的单次：标记错过，不盲跑
        if ([t.scheduleKind isEqualToString:MeoTaskScheduleOnce] &&
            [now timeIntervalSinceDate:t.nextRunAt] > 24 * 3600) {
            t.lastStatus = @"missed";
            [MeoTaskStore.sharedStore refreshNextRunForTaskId:t.taskId after:now];
            continue;
        }
        // 生效窗口外：推到窗口内的下次，不盲跑
        if (t.activeHourStart.length && t.activeHourEnd.length) {
            NSDate *adjusted = [t computeNextRunAfter:[now dateByAddingTimeInterval:-1]];
            if (adjusted && [adjusted timeIntervalSinceDate:now] > 60) {
                t.nextRunAt = adjusted;
                t.updatedAt = now;
                [MeoTaskStore.sharedStore saveTask:t error:nil];
                continue;
            }
        }
        NSString *tid = t.taskId;
        [MeoTaskRunner.sharedRunner runTaskId:tid manual:NO completion:nil];
    }
}

- (nullable MeoTask *)nextDueTask {
    NSDate *now = [NSDate date];
    MeoTask *best = nil;
    for (MeoTask *t in MeoTaskStore.sharedStore.enabledTasksSortedByNextRun) {
        if (!t.nextRunAt) continue;
        if (!best || [t.nextRunAt compare:best.nextRunAt] == NSOrderedAscending) {
            best = t;
        }
        // 已到期的优先立刻跑
        if ([t.nextRunAt timeIntervalSinceDate:now] <= 0) return t;
    }
    return best;
}

- (void)reschedule {
    if (!self.started) return;
    [self.timer invalidate];
    self.timer = nil;

    MeoTask *next = [self nextDueTask];
    if (!next.nextRunAt) return;

    NSTimeInterval delay = [next.nextRunAt timeIntervalSinceNow];
    if (delay <= 0) {
        delay = 0.05;
    }
    // 最长 6 小时醒一次再对齐，避免超长 timer 漂移
    if (delay > 6 * 3600) delay = 6 * 3600;

    __weak typeof(self) weakSelf = self;
    self.timer = [NSTimer scheduledTimerWithTimeInterval:delay
                                                 repeats:NO
                                                   block:^(__unused NSTimer *timer) {
        [weakSelf fireDue];
    }];
    [[NSRunLoop mainRunLoop] addTimer:self.timer forMode:NSRunLoopCommonModes];
}

- (void)fireDue {
    NSDate *now = [NSDate date];
    NSArray *due = MeoTaskStore.sharedStore.enabledTasksSortedByNextRun;
    BOOL any = NO;
    for (MeoTask *t in due) {
        if (!t.nextRunAt) continue;
        if ([t.nextRunAt timeIntervalSinceDate:now] > 0.5) break;
        any = YES;
        [MeoTaskRunner.sharedRunner runTaskId:t.taskId manual:NO completion:^(__unused BOOL ok, __unused NSError *err) {
            [MeoTaskScheduler.sharedScheduler reschedule];
        }];
    }
    if (!any) [self reschedule];
}

@end
