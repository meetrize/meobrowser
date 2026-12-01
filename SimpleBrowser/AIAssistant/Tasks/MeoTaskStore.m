#import "MeoTaskStore.h"
#import "MeoTask.h"
#import "MeoTaskRun.h"
#import "MeoTaskNotifier.h"

NSNotificationName const MeoTaskStoreDidChangeNotification = @"MeoTaskStoreDidChangeNotification";
NSNotificationName const MeoTaskRunsDidChangeNotification = @"MeoTaskRunsDidChangeNotification";

static NSString * const kChannelMacOSKey = @"AIAssistant.Tasks.channelMacOSEnabled";
static NSString * const kChannelInAppKey = @"AIAssistant.Tasks.channelInAppEnabled";
static NSString * const kChannelCompanionKey = @"AIAssistant.Tasks.channelCompanionEnabled";

@interface MeoTaskStore ()
@property (nonatomic, strong) NSMutableDictionary<NSString *, MeoTask *> *byId;
@property (nonatomic, strong) NSMutableArray<MeoTaskRun *> *runs;
@end

@implementation MeoTaskStore

+ (MeoTaskStore *)sharedStore {
    static MeoTaskStore *store;
    static dispatch_once_t once;
    dispatch_once(&once, ^{
        store = [[MeoTaskStore alloc] init];
        [store reloadFromDisk];
    });
    return store;
}

- (instancetype)init {
    self = [super init];
    if (self) {
        _byId = [NSMutableDictionary dictionary];
        _runs = [NSMutableArray array];
        NSUserDefaults *ud = NSUserDefaults.standardUserDefaults;
        _channelMacOSEnabled = [ud objectForKey:kChannelMacOSKey] == nil ? YES : [ud boolForKey:kChannelMacOSKey];
        _channelInAppEnabled = [ud objectForKey:kChannelInAppKey] == nil ? YES : [ud boolForKey:kChannelInAppKey];
        _channelCompanionEnabled = [ud boolForKey:kChannelCompanionKey];
        _defaultSuccessChannelIds = @[ @"macos", @"inapp" ];
        _defaultFailureChannelIds = @[ @"macos", @"inapp" ];
    }
    return self;
}

- (NSString *)rootDir {
    NSString *base = NSSearchPathForDirectoriesInDomains(NSApplicationSupportDirectory, NSUserDomainMask, YES).firstObject;
    NSString *dir = [base stringByAppendingPathComponent:@"MeoBrowser/AIAssistant/Tasks"];
    [[NSFileManager defaultManager] createDirectoryAtPath:dir withIntermediateDirectories:YES attributes:nil error:nil];
    return dir;
}

- (NSString *)tasksPath {
    return [[self rootDir] stringByAppendingPathComponent:@"tasks.json"];
}

- (NSString *)runsPath {
    return [[self rootDir] stringByAppendingPathComponent:@"runs.json"];
}

- (void)notifyTasks {
    [[NSNotificationCenter defaultCenter] postNotificationName:MeoTaskStoreDidChangeNotification object:self];
}

- (void)notifyRuns {
    [[NSNotificationCenter defaultCenter] postNotificationName:MeoTaskRunsDidChangeNotification object:self];
}

- (void)reloadFromDisk {
    [self.byId removeAllObjects];
    NSData *td = [NSData dataWithContentsOfFile:[self tasksPath]];
    if (td) {
        id obj = [NSJSONSerialization JSONObjectWithData:td options:0 error:nil];
        NSArray *list = nil;
        if ([obj isKindOfClass:[NSDictionary class]] && [obj[@"tasks"] isKindOfClass:[NSArray class]]) {
            list = obj[@"tasks"];
        } else if ([obj isKindOfClass:[NSArray class]]) {
            list = obj;
        }
        for (id raw in list ?: @[]) {
            MeoTask *t = [MeoTask taskFromDictionary:raw];
            if (t.taskId.length) self.byId[t.taskId] = t;
        }
    }

    [self.runs removeAllObjects];
    NSData *rd = [NSData dataWithContentsOfFile:[self runsPath]];
    if (rd) {
        id obj = [NSJSONSerialization JSONObjectWithData:rd options:0 error:nil];
        NSArray *list = nil;
        if ([obj isKindOfClass:[NSDictionary class]] && [obj[@"runs"] isKindOfClass:[NSArray class]]) {
            list = obj[@"runs"];
        } else if ([obj isKindOfClass:[NSArray class]]) {
            list = obj;
        }
        for (id raw in list ?: @[]) {
            MeoTaskRun *r = [MeoTaskRun runFromDictionary:raw];
            if (r) [self.runs addObject:r];
        }
    }
}

- (void)persistTasks {
    NSMutableArray *arr = [NSMutableArray array];
    for (MeoTask *t in [self allTasks]) {
        [arr addObject:[t dictionaryRepresentation]];
    }
    NSDictionary *root = @{ @"version": @1, @"tasks": arr };
    NSData *data = [NSJSONSerialization dataWithJSONObject:root options:NSJSONWritingPrettyPrinted error:nil];
    if (data) [data writeToFile:[self tasksPath] atomically:YES];
}

- (void)persistRuns {
    // 只保留最近 200 条
    if (self.runs.count > 200) {
        NSArray *trimmed = [self.runs subarrayWithRange:NSMakeRange(self.runs.count - 200, 200)];
        [self.runs removeAllObjects];
        [self.runs addObjectsFromArray:trimmed];
    }
    NSMutableArray *arr = [NSMutableArray array];
    for (MeoTaskRun *r in self.runs) {
        [arr addObject:[r dictionaryRepresentation]];
    }
    NSDictionary *root = @{ @"version": @1, @"runs": arr };
    NSData *data = [NSJSONSerialization dataWithJSONObject:root options:NSJSONWritingPrettyPrinted error:nil];
    if (data) [data writeToFile:[self runsPath] atomically:YES];
}

- (NSArray<MeoTask *> *)allTasks {
    return [self.byId.allValues sortedArrayUsingComparator:^NSComparisonResult(MeoTask *a, MeoTask *b) {
        NSDate *da = a.nextRunAt ?: [NSDate distantFuture];
        NSDate *db = b.nextRunAt ?: [NSDate distantFuture];
        NSComparisonResult c = [da compare:db];
        if (c != NSOrderedSame) return c;
        return [a.title localizedStandardCompare:b.title];
    }];
}

- (NSArray<MeoTask *> *)enabledTasksSortedByNextRun {
    NSMutableArray *out = [NSMutableArray array];
    for (MeoTask *t in [self allTasks]) {
        if (t.enabled && t.nextRunAt) [out addObject:t];
    }
    return out;
}

- (MeoTask *)taskWithId:(NSString *)taskId {
    if (!taskId.length) return nil;
    return self.byId[taskId];
}

- (NSArray<MeoTask *> *)scraperTasksForRecipeId:(NSString *)recipeId {
    if (!recipeId.length) return @[];
    NSMutableArray *out = [NSMutableArray array];
    for (MeoTask *t in self.byId.allValues) {
        if (![t.type isEqualToString:MeoTaskTypeScraperRun]) continue;
        id rid = t.payload[@"recipeId"];
        if ([rid isKindOfClass:[NSString class]] && [rid isEqualToString:recipeId]) {
            [out addObject:t];
        }
    }
    return [out sortedArrayUsingComparator:^NSComparisonResult(MeoTask *a, MeoTask *b) {
        return [b.updatedAt compare:a.updatedAt];
    }];
}

- (NSDictionary *)runStatsLimitedToRecent:(NSUInteger)limit {
    NSArray *runs = [self recentRunsLimit:limit > 0 ? limit : 50];
    NSInteger ok = 0, fail = 0, other = 0;
    for (MeoTaskRun *r in runs) {
        if ([r.status isEqualToString:MeoTaskRunStatusSuccess]) ok++;
        else if ([r.status isEqualToString:MeoTaskRunStatusFailure]) fail++;
        else other++;
    }
    return @{
        @"total": @(runs.count),
        @"success": @(ok),
        @"failure": @(fail),
        @"other": @(other),
    };
}

- (BOOL)saveTask:(MeoTask *)task error:(NSError *__autoreleasing *)error {
    if (!task.taskId.length) {
        if (error) {
            *error = [NSError errorWithDomain:@"MeoTaskStore" code:1
                                     userInfo:@{ NSLocalizedDescriptionKey: @"无效任务" }];
        }
        return NO;
    }
    task.updatedAt = [NSDate date];
    if (!task.nextRunAt && task.enabled) {
        task.nextRunAt = [task computeNextRunAfter:[NSDate date]];
    }
    self.byId[task.taskId] = task;
    [self persistTasks];
    [self notifyTasks];
    [MeoTaskNotifier.sharedNotifier syncSystemAlarmForTask:task];
    return YES;
}

- (BOOL)deleteTaskId:(NSString *)taskId error:(NSError *__autoreleasing *)error {
    if (!taskId.length || !self.byId[taskId]) {
        if (error) {
            *error = [NSError errorWithDomain:@"MeoTaskStore" code:2
                                     userInfo:@{ NSLocalizedDescriptionKey: @"任务不存在" }];
        }
        return NO;
    }
    [MeoTaskNotifier.sharedNotifier cancelSystemAlarmForTaskId:taskId];
    [self.byId removeObjectForKey:taskId];
    [self persistTasks];
    [self notifyTasks];
    return YES;
}

- (void)setEnabled:(BOOL)enabled forTaskId:(NSString *)taskId {
    MeoTask *t = [self taskWithId:taskId];
    if (!t || t.enabled == enabled) return;
    t.enabled = enabled;
    t.updatedAt = [NSDate date];
    if (enabled) {
        t.nextRunAt = [t computeNextRunAfter:[NSDate date]];
    }
    [self persistTasks];
    [self notifyTasks];
    [MeoTaskNotifier.sharedNotifier syncSystemAlarmForTask:t];
}

- (void)refreshNextRunForTaskId:(NSString *)taskId after:(NSDate *)date {
    MeoTask *t = [self taskWithId:taskId];
    if (!t) return;
    t.nextRunAt = t.enabled ? [t computeNextRunAfter:date ?: [NSDate date]] : t.nextRunAt;
    if ([t.scheduleKind isEqualToString:MeoTaskScheduleOnce] && !t.nextRunAt) {
        // 单次已执行完毕：保留记录但关闭
        t.enabled = NO;
    }
    t.updatedAt = [NSDate date];
    [self persistTasks];
    [self notifyTasks];
    [MeoTaskNotifier.sharedNotifier syncSystemAlarmForTask:t];
}

- (void)appendRun:(MeoTaskRun *)run {
    if (!run) return;
    [self.runs addObject:run];
    MeoTask *t = [self taskWithId:run.taskId];
    if (t) {
        t.lastRunAt = run.finishedAt ?: run.startedAt;
        t.lastStatus = run.status;
        [self persistTasks];
        [self notifyTasks];
    }
    [self persistRuns];
    [self notifyRuns];
}

- (NSArray<MeoTaskRun *> *)recentRunsLimit:(NSUInteger)limit {
    NSArray *sorted = [self.runs sortedArrayUsingComparator:^NSComparisonResult(MeoTaskRun *a, MeoTaskRun *b) {
        return [b.startedAt compare:a.startedAt];
    }];
    if (limit == 0 || sorted.count <= limit) return sorted;
    return [sorted subarrayWithRange:NSMakeRange(0, limit)];
}

- (NSArray<MeoTaskRun *> *)runsForTaskId:(NSString *)taskId limit:(NSUInteger)limit {
    NSMutableArray *out = [NSMutableArray array];
    for (MeoTaskRun *r in [self recentRunsLimit:200]) {
        if ([r.taskId isEqualToString:taskId]) [out addObject:r];
        if (limit > 0 && out.count >= limit) break;
    }
    return out;
}

- (void)setChannelMacOSEnabled:(BOOL)channelMacOSEnabled {
    if (_channelMacOSEnabled == channelMacOSEnabled) return;
    _channelMacOSEnabled = channelMacOSEnabled;
    [NSUserDefaults.standardUserDefaults setBool:channelMacOSEnabled forKey:kChannelMacOSKey];
}

- (void)setChannelInAppEnabled:(BOOL)channelInAppEnabled {
    if (_channelInAppEnabled == channelInAppEnabled) return;
    _channelInAppEnabled = channelInAppEnabled;
    [NSUserDefaults.standardUserDefaults setBool:channelInAppEnabled forKey:kChannelInAppKey];
}

- (void)setChannelCompanionEnabled:(BOOL)channelCompanionEnabled {
    if (_channelCompanionEnabled == channelCompanionEnabled) return;
    _channelCompanionEnabled = channelCompanionEnabled;
    [NSUserDefaults.standardUserDefaults setBool:channelCompanionEnabled forKey:kChannelCompanionKey];
    // 开启 companion 时写入默认失败/成功组（不重复）
    if (channelCompanionEnabled) {
        NSMutableArray *ok = [self.defaultSuccessChannelIds mutableCopy] ?: [NSMutableArray array];
        if (![ok containsObject:@"companion"]) [ok addObject:@"companion"];
        self.defaultSuccessChannelIds = ok;
        NSMutableArray *fail = [self.defaultFailureChannelIds mutableCopy] ?: [NSMutableArray array];
        if (![fail containsObject:@"companion"]) [fail addObject:@"companion"];
        self.defaultFailureChannelIds = fail;
    }
}

@end
