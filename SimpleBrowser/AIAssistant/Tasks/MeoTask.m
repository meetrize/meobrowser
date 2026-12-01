#import "MeoTask.h"

NSString * const MeoTaskTypeReminder = @"reminder";
NSString * const MeoTaskTypeScraperRun = @"scraper.run";
NSString * const MeoTaskTypeSkillRun = @"skill.run";
NSString * const MeoTaskTypeRecipeRun = @"recipe.run";
NSString * const MeoTaskTypeTabOpen = @"tab.open";
NSString * const MeoTaskScheduleOnce = @"once";
NSString * const MeoTaskScheduleInterval = @"interval";
NSString * const MeoTaskScheduleDaily = @"daily";
NSString * const MeoTaskScheduleWeekly = @"weekly";

@implementation MeoTask

+ (NSString *)newTaskId {
    return [NSString stringWithFormat:@"task_%@", NSUUID.UUID.UUIDString];
}

+ (instancetype)reminderTaskWithTitle:(NSString *)title
                                 body:(NSString *)body
                               fireAt:(NSDate *)fireAt {
    MeoTask *t = [[MeoTask alloc] init];
    t.taskId = [self newTaskId];
    t.title = title.length ? title : @"提醒";
    t.enabled = YES;
    t.type = MeoTaskTypeReminder;
    t.payload = @{ @"body": body ?: @"" };
    t.scheduleKind = MeoTaskScheduleOnce;
    t.fireAt = fireAt ?: [NSDate dateWithTimeIntervalSinceNow:60];
    t.notifyOnSuccess = YES;
    t.notifyOnFailure = YES;
    t.channelIds = @[ @"macos", @"inapp" ];
    t.timeoutSec = 30;
    NSDate *now = [NSDate date];
    t.createdAt = now;
    t.updatedAt = now;
    t.nextRunAt = [t computeNextRunAfter:now];
    return t;
}

+ (void)applyRecurringDefaults:(MeoTask *)t
                  scheduleKind:(NSString *)scheduleKind
                   intervalMin:(NSInteger)intervalMin
                    timesOfDay:(NSArray<NSString *> *)timesOfDay
                      weekdays:(NSArray<NSNumber *> *)weekdays
                        fireAt:(NSDate *)fireAt {
    t.scheduleKind = scheduleKind.length ? scheduleKind : MeoTaskScheduleInterval;
    t.intervalSec = MAX(60, intervalMin * 60);
    t.timesOfDay = timesOfDay.count ? timesOfDay : @[ @"09:00" ];
    t.weekdays = weekdays.count ? weekdays : @[ @2, @3, @4, @5, @6 ];
    if ([t.scheduleKind isEqualToString:MeoTaskScheduleOnce]) {
        t.fireAt = fireAt ?: [NSDate dateWithTimeIntervalSinceNow:5 * 60];
    }
    t.activeHourStart = @"08:00";
    t.activeHourEnd = @"22:00";
    t.notifyOnSuccess = YES;
    t.notifyOnFailure = YES;
    t.channelIds = @[ @"macos", @"inapp" ];
    NSDate *now = [NSDate date];
    t.createdAt = now;
    t.updatedAt = now;
    t.nextRunAt = [t computeNextRunAfter:now];
}

+ (instancetype)scraperTaskWithRecipeId:(NSString *)recipeId
                            recipeTitle:(NSString *)recipeTitle
                           scheduleKind:(NSString *)scheduleKind
                            intervalMin:(NSInteger)intervalMin
                             timesOfDay:(NSArray<NSString *> *)timesOfDay
                               weekdays:(NSArray<NSNumber *> *)weekdays {
    MeoTask *t = [[MeoTask alloc] init];
    t.taskId = [self newTaskId];
    NSString *name = recipeTitle.length ? recipeTitle : recipeId;
    t.title = [NSString stringWithFormat:@"爬虫：%@", name ?: @"未命名"];
    t.enabled = YES;
    t.type = MeoTaskTypeScraperRun;
    t.payload = @{ @"recipeId": recipeId ?: @"" };
    t.timeoutSec = 600;
    t.retryMax = 2;
    t.retryBackoffSec = 60;
    [self applyRecurringDefaults:t scheduleKind:scheduleKind intervalMin:intervalMin
                      timesOfDay:timesOfDay weekdays:weekdays fireAt:nil];
    return t;
}

+ (instancetype)skillTaskWithSkillId:(NSString *)skillId
                          skillTitle:(NSString *)skillTitle
                            autoSend:(BOOL)autoSend
                        scheduleKind:(NSString *)scheduleKind
                         intervalMin:(NSInteger)intervalMin
                          timesOfDay:(NSArray<NSString *> *)timesOfDay
                            weekdays:(NSArray<NSNumber *> *)weekdays
                              fireAt:(NSDate *)fireAt {
    MeoTask *t = [[MeoTask alloc] init];
    t.taskId = [self newTaskId];
    NSString *name = skillTitle.length ? skillTitle : skillId;
    t.title = [NSString stringWithFormat:@"技能：%@", name ?: @"未命名"];
    t.enabled = YES;
    t.type = MeoTaskTypeSkillRun;
    t.payload = @{ @"skillId": skillId ?: @"", @"autoSend": @(autoSend) };
    t.timeoutSec = 120;
    t.retryMax = 0;
    [self applyRecurringDefaults:t scheduleKind:scheduleKind intervalMin:intervalMin
                      timesOfDay:timesOfDay weekdays:weekdays fireAt:fireAt];
    return t;
}

+ (instancetype)recipeTaskWithRecipeId:(NSString *)recipeId
                           recipeTitle:(NSString *)recipeTitle
                              autoSend:(BOOL)autoSend
                          scheduleKind:(NSString *)scheduleKind
                           intervalMin:(NSInteger)intervalMin
                            timesOfDay:(NSArray<NSString *> *)timesOfDay
                              weekdays:(NSArray<NSNumber *> *)weekdays
                                fireAt:(NSDate *)fireAt {
    MeoTask *t = [[MeoTask alloc] init];
    t.taskId = [self newTaskId];
    NSString *name = recipeTitle.length ? recipeTitle : recipeId;
    t.title = [NSString stringWithFormat:@"配方：%@", name ?: @"未命名"];
    t.enabled = YES;
    t.type = MeoTaskTypeRecipeRun;
    t.payload = @{ @"recipeId": recipeId ?: @"", @"autoSend": @(autoSend) };
    t.timeoutSec = 180;
    t.retryMax = 0;
    [self applyRecurringDefaults:t scheduleKind:scheduleKind intervalMin:intervalMin
                      timesOfDay:timesOfDay weekdays:weekdays fireAt:fireAt];
    return t;
}

+ (instancetype)tabOpenTaskWithURL:(NSString *)urlString
                             title:(NSString *)title
                        foreground:(BOOL)foreground
                            fireAt:(NSDate *)fireAt {
    MeoTask *t = [[MeoTask alloc] init];
    t.taskId = [self newTaskId];
    t.title = title.length ? title : [NSString stringWithFormat:@"打开：%@", urlString ?: @""];
    t.enabled = YES;
    t.type = MeoTaskTypeTabOpen;
    t.payload = @{ @"url": urlString ?: @"", @"foreground": @(foreground) };
    t.scheduleKind = MeoTaskScheduleOnce;
    t.fireAt = fireAt ?: [NSDate dateWithTimeIntervalSinceNow:5 * 60];
    t.notifyOnSuccess = YES;
    t.notifyOnFailure = YES;
    t.channelIds = @[ @"macos", @"inapp" ];
    t.timeoutSec = 30;
    NSDate *now = [NSDate date];
    t.createdAt = now;
    t.updatedAt = now;
    t.nextRunAt = [t computeNextRunAfter:now];
    return t;
}

- (instancetype)init {
    self = [super init];
    if (self) {
        _taskId = [[self class] newTaskId];
        _title = @"未命名任务";
        _enabled = YES;
        _type = MeoTaskTypeReminder;
        _payload = @{};
        _scheduleKind = MeoTaskScheduleOnce;
        _channelIds = @[ @"macos", @"inapp" ];
        _notifyOnSuccess = YES;
        _notifyOnFailure = YES;
        _timeoutSec = 60;
        _retryMax = 0;
        _retryBackoffSec = 60;
        _createdAt = [NSDate date];
        _updatedAt = _createdAt;
        _intervalSec = 3600;
    }
    return self;
}

- (NSTimeZone *)resolvedTimeZone {
    if (self.timeZoneName.length) {
        NSTimeZone *tz = [NSTimeZone timeZoneWithName:self.timeZoneName];
        if (tz) return tz;
    }
    return NSTimeZone.localTimeZone;
}

- (NSDictionary *)dictionaryRepresentation {
    NSMutableDictionary *d = [@{
        @"id": self.taskId ?: @"",
        @"title": self.title ?: @"",
        @"enabled": @(self.enabled),
        @"type": self.type ?: MeoTaskTypeReminder,
        @"payload": self.payload ?: @{},
        @"scheduleKind": self.scheduleKind ?: MeoTaskScheduleOnce,
        @"intervalSec": @(self.intervalSec),
        @"notifyOnSuccess": @(self.notifyOnSuccess),
        @"notifyOnFailure": @(self.notifyOnFailure),
        @"channelIds": self.channelIds ?: @[],
        @"timeoutSec": @(self.timeoutSec),
        @"retryMax": @(self.retryMax),
        @"retryBackoffSec": @(self.retryBackoffSec),
        @"createdAt": @([self.createdAt timeIntervalSince1970]),
        @"updatedAt": @([self.updatedAt timeIntervalSince1970]),
    } mutableCopy];
    if (self.fireAt) d[@"fireAt"] = @([self.fireAt timeIntervalSince1970]);
    if (self.weekdays.count) d[@"weekdays"] = self.weekdays;
    if (self.timesOfDay.count) d[@"timesOfDay"] = self.timesOfDay;
    if (self.timeZoneName.length) d[@"timeZone"] = self.timeZoneName;
    if (self.activeHourStart.length) d[@"activeHourStart"] = self.activeHourStart;
    if (self.activeHourEnd.length) d[@"activeHourEnd"] = self.activeHourEnd;
    if (self.notifyTitleTemplate.length) d[@"notifyTitleTemplate"] = self.notifyTitleTemplate;
    if (self.notifyBodyTemplate.length) d[@"notifyBodyTemplate"] = self.notifyBodyTemplate;
    if (self.nextRunAt) d[@"nextRunAt"] = @([self.nextRunAt timeIntervalSince1970]);
    if (self.lastRunAt) d[@"lastRunAt"] = @([self.lastRunAt timeIntervalSince1970]);
    if (self.lastStatus.length) d[@"lastStatus"] = self.lastStatus;
    return d;
}

+ (instancetype)taskFromDictionary:(NSDictionary *)dict {
    if (![dict isKindOfClass:[NSDictionary class]]) return nil;
    NSString *tid = dict[@"id"];
    if (![tid isKindOfClass:[NSString class]] || tid.length == 0) return nil;
    MeoTask *t = [[MeoTask alloc] init];
    t.taskId = tid;
    t.title = [dict[@"title"] isKindOfClass:[NSString class]] ? dict[@"title"] : @"未命名任务";
    t.enabled = dict[@"enabled"] ? [dict[@"enabled"] boolValue] : YES;
    t.type = [dict[@"type"] isKindOfClass:[NSString class]] ? dict[@"type"] : MeoTaskTypeReminder;
    t.payload = [dict[@"payload"] isKindOfClass:[NSDictionary class]] ? dict[@"payload"] : @{};
    t.scheduleKind = [dict[@"scheduleKind"] isKindOfClass:[NSString class]] ? dict[@"scheduleKind"] : MeoTaskScheduleOnce;
    t.intervalSec = dict[@"intervalSec"] ? [dict[@"intervalSec"] doubleValue] : 3600;
    if (dict[@"fireAt"]) t.fireAt = [NSDate dateWithTimeIntervalSince1970:[dict[@"fireAt"] doubleValue]];
    if ([dict[@"weekdays"] isKindOfClass:[NSArray class]]) t.weekdays = dict[@"weekdays"];
    if ([dict[@"timesOfDay"] isKindOfClass:[NSArray class]]) t.timesOfDay = dict[@"timesOfDay"];
    t.timeZoneName = [dict[@"timeZone"] isKindOfClass:[NSString class]] ? dict[@"timeZone"] : nil;
    t.activeHourStart = [dict[@"activeHourStart"] isKindOfClass:[NSString class]] ? dict[@"activeHourStart"] : nil;
    t.activeHourEnd = [dict[@"activeHourEnd"] isKindOfClass:[NSString class]] ? dict[@"activeHourEnd"] : nil;
    t.notifyOnSuccess = dict[@"notifyOnSuccess"] ? [dict[@"notifyOnSuccess"] boolValue] : YES;
    t.notifyOnFailure = dict[@"notifyOnFailure"] ? [dict[@"notifyOnFailure"] boolValue] : YES;
    t.channelIds = [dict[@"channelIds"] isKindOfClass:[NSArray class]] ? dict[@"channelIds"] : @[ @"macos", @"inapp" ];
    t.notifyTitleTemplate = [dict[@"notifyTitleTemplate"] isKindOfClass:[NSString class]] ? dict[@"notifyTitleTemplate"] : nil;
    t.notifyBodyTemplate = [dict[@"notifyBodyTemplate"] isKindOfClass:[NSString class]] ? dict[@"notifyBodyTemplate"] : nil;
    t.timeoutSec = dict[@"timeoutSec"] ? [dict[@"timeoutSec"] integerValue] : 60;
    t.retryMax = dict[@"retryMax"] ? [dict[@"retryMax"] integerValue] : 0;
    t.retryBackoffSec = dict[@"retryBackoffSec"] ? [dict[@"retryBackoffSec"] doubleValue] : 60;
    if (dict[@"createdAt"]) t.createdAt = [NSDate dateWithTimeIntervalSince1970:[dict[@"createdAt"] doubleValue]];
    if (dict[@"updatedAt"]) t.updatedAt = [NSDate dateWithTimeIntervalSince1970:[dict[@"updatedAt"] doubleValue]];
    if (dict[@"nextRunAt"]) t.nextRunAt = [NSDate dateWithTimeIntervalSince1970:[dict[@"nextRunAt"] doubleValue]];
    if (dict[@"lastRunAt"]) t.lastRunAt = [NSDate dateWithTimeIntervalSince1970:[dict[@"lastRunAt"] doubleValue]];
    t.lastStatus = [dict[@"lastStatus"] isKindOfClass:[NSString class]] ? dict[@"lastStatus"] : nil;
    return t;
}

- (NSDate *)dateBySettingTimeHHMM:(NSString *)hhmm onDay:(NSDate *)day calendar:(NSCalendar *)cal {
    NSArray *parts = [hhmm componentsSeparatedByString:@":"];
    if (parts.count < 2) return nil;
    NSInteger h = [parts[0] integerValue];
    NSInteger m = [parts[1] integerValue];
    NSDateComponents *dc = [cal components:NSCalendarUnitYear|NSCalendarUnitMonth|NSCalendarUnitDay fromDate:day];
    dc.hour = h;
    dc.minute = m;
    dc.second = 0;
    return [cal dateFromComponents:dc];
}

- (BOOL)date:(NSDate *)date isInsideActiveHoursWithCalendar:(NSCalendar *)cal {
    if (self.activeHourStart.length == 0 || self.activeHourEnd.length == 0) return YES;
    NSDate *start = [self dateBySettingTimeHHMM:self.activeHourStart onDay:date calendar:cal];
    NSDate *end = [self dateBySettingTimeHHMM:self.activeHourEnd onDay:date calendar:cal];
    if (!start || !end) return YES;
    // 跨午夜：end < start 时视为到次日
    if ([end compare:start] != NSOrderedDescending) {
        return [date compare:start] != NSOrderedAscending || [date compare:end] != NSOrderedDescending;
    }
    return [date compare:start] != NSOrderedAscending && [date compare:end] != NSOrderedDescending;
}

- (NSDate *)bumpIntoActiveHours:(NSDate *)cand calendar:(NSCalendar *)cal {
    if (!cand) return nil;
    if ([self date:cand isInsideActiveHoursWithCalendar:cal]) return cand;
    if (self.activeHourStart.length == 0) return cand;
    // 推到当天或次日窗口开始
    NSDate *todayStart = [self dateBySettingTimeHHMM:self.activeHourStart onDay:cand calendar:cal];
    if (todayStart && [todayStart timeIntervalSinceDate:cand] > 0.5) return todayStart;
    NSDate *nextDay = [cal dateByAddingUnit:NSCalendarUnitDay value:1 toDate:cand options:0];
    return [self dateBySettingTimeHHMM:self.activeHourStart onDay:nextDay calendar:cal];
}

- (NSDate *)computeNextRunAfter:(NSDate *)from {
    NSDate *base = from ?: [NSDate date];
    NSString *kind = self.scheduleKind ?: MeoTaskScheduleOnce;
    NSCalendar *cal = [NSCalendar calendarWithIdentifier:NSCalendarIdentifierGregorian];
    cal.timeZone = [self resolvedTimeZone];

    if ([kind isEqualToString:MeoTaskScheduleOnce]) {
        if (self.fireAt && [self.fireAt timeIntervalSinceDate:base] > 0.5) {
            return [self bumpIntoActiveHours:self.fireAt calendar:cal];
        }
        return nil;
    }

    if ([kind isEqualToString:MeoTaskScheduleInterval]) {
        NSTimeInterval sec = self.intervalSec > 0 ? self.intervalSec : 3600;
        NSDate *cand = nil;
        if (self.lastRunAt) {
            cand = [self.lastRunAt dateByAddingTimeInterval:sec];
        } else if (self.fireAt && [self.fireAt timeIntervalSinceDate:base] > 0) {
            cand = self.fireAt;
        } else {
            cand = [base dateByAddingTimeInterval:sec];
        }
        while (cand && [cand timeIntervalSinceDate:base] <= 0.5) {
            cand = [cand dateByAddingTimeInterval:sec];
        }
        // 若落在窗口外，推进到窗口内并保持间隔对齐宽松处理
        for (NSInteger i = 0; i < 48 && cand; i++) {
            NSDate *adj = [self bumpIntoActiveHours:cand calendar:cal];
            if (adj && [self date:adj isInsideActiveHoursWithCalendar:cal] && [adj timeIntervalSinceDate:base] > 0.5) {
                return adj;
            }
            cand = [cand dateByAddingTimeInterval:sec];
        }
        return cand;
    }

    NSArray *times = self.timesOfDay.count ? self.timesOfDay : @[ @"09:00" ];

    if ([kind isEqualToString:MeoTaskScheduleDaily]) {
        for (NSInteger dayOffset = 0; dayOffset < 8; dayOffset++) {
            NSDate *day = [cal dateByAddingUnit:NSCalendarUnitDay value:dayOffset toDate:base options:0];
            for (NSString *tm in times) {
                NSDate *cand = [self dateBySettingTimeHHMM:tm onDay:day calendar:cal];
                cand = [self bumpIntoActiveHours:cand calendar:cal];
                if (cand && [cand timeIntervalSinceDate:base] > 0.5 &&
                    [self date:cand isInsideActiveHoursWithCalendar:cal]) {
                    return cand;
                }
            }
        }
        return nil;
    }

    if ([kind isEqualToString:MeoTaskScheduleWeekly]) {
        NSArray *days = self.weekdays.count ? self.weekdays : @[ @2, @3, @4, @5, @6 ]; // 周一至五
        NSMutableSet *want = [NSMutableSet setWithArray:days];
        for (NSInteger dayOffset = 0; dayOffset < 15; dayOffset++) {
            NSDate *day = [cal dateByAddingUnit:NSCalendarUnitDay value:dayOffset toDate:base options:0];
            NSInteger wd = [cal component:NSCalendarUnitWeekday fromDate:day];
            if (![want containsObject:@(wd)]) continue;
            for (NSString *tm in times) {
                NSDate *cand = [self dateBySettingTimeHHMM:tm onDay:day calendar:cal];
                cand = [self bumpIntoActiveHours:cand calendar:cal];
                if (cand && [cand timeIntervalSinceDate:base] > 0.5 &&
                    [self date:cand isInsideActiveHoursWithCalendar:cal]) {
                    return cand;
                }
            }
        }
        return nil;
    }

    return nil;
}

- (NSString *)scheduleSummary {
    NSDateFormatter *fmt = [[NSDateFormatter alloc] init];
    fmt.dateStyle = NSDateFormatterShortStyle;
    fmt.timeStyle = NSDateFormatterShortStyle;
    if ([self.scheduleKind isEqualToString:MeoTaskScheduleOnce]) {
        return self.fireAt ? [NSString stringWithFormat:@"单次 · %@", [fmt stringFromDate:self.fireAt]] : @"单次";
    }
    if ([self.scheduleKind isEqualToString:MeoTaskScheduleInterval]) {
        NSInteger m = (NSInteger)(self.intervalSec / 60.0);
        if (m < 60) return [NSString stringWithFormat:@"每 %ld 分钟", (long)MAX(m, 1)];
        return [NSString stringWithFormat:@"每 %.1f 小时", self.intervalSec / 3600.0];
    }
    if ([self.scheduleKind isEqualToString:MeoTaskScheduleDaily]) {
        return [NSString stringWithFormat:@"每天 · %@", [self.timesOfDay componentsJoinedByString:@"、"] ?: @"09:00"];
    }
    if ([self.scheduleKind isEqualToString:MeoTaskScheduleWeekly]) {
        return [NSString stringWithFormat:@"每周 · %@", [self.timesOfDay componentsJoinedByString:@"、"] ?: @"09:00"];
    }
    return self.scheduleKind ?: @"";
}

@end
