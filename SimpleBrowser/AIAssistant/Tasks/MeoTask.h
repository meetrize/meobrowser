#import <Foundation/Foundation.h>

NS_ASSUME_NONNULL_BEGIN

FOUNDATION_EXPORT NSString * const MeoTaskTypeReminder;
FOUNDATION_EXPORT NSString * const MeoTaskTypeScraperRun;
FOUNDATION_EXPORT NSString * const MeoTaskTypeSkillRun;
FOUNDATION_EXPORT NSString * const MeoTaskTypeRecipeRun;
FOUNDATION_EXPORT NSString * const MeoTaskTypeTabOpen;

FOUNDATION_EXPORT NSString * const MeoTaskScheduleOnce;
FOUNDATION_EXPORT NSString * const MeoTaskScheduleInterval;
FOUNDATION_EXPORT NSString * const MeoTaskScheduleDaily;
FOUNDATION_EXPORT NSString * const MeoTaskScheduleWeekly;

@interface MeoTask : NSObject

@property (nonatomic, copy) NSString *taskId;
@property (nonatomic, copy) NSString *title;
@property (nonatomic, assign) BOOL enabled;
@property (nonatomic, copy) NSString *type; // reminder | scraper.run | …
@property (nonatomic, copy) NSDictionary *payload;
/// once | interval | daily | weekly
@property (nonatomic, copy) NSString *scheduleKind;
@property (nonatomic, strong, nullable) NSDate *fireAt;          // once
@property (nonatomic, assign) NSTimeInterval intervalSec;        // interval
@property (nonatomic, copy, nullable) NSArray<NSNumber *> *weekdays; // 1=周日…7=周六（NSCalendar）
@property (nonatomic, copy, nullable) NSArray<NSString *> *timesOfDay; // "HH:mm"
@property (nonatomic, copy, nullable) NSString *timeZoneName;
/// 生效窗口 "HH:mm"；空表示全天
@property (nonatomic, copy, nullable) NSString *activeHourStart;
@property (nonatomic, copy, nullable) NSString *activeHourEnd;
@property (nonatomic, assign) BOOL notifyOnSuccess;
@property (nonatomic, assign) BOOL notifyOnFailure;
@property (nonatomic, copy) NSArray<NSString *> *channelIds;
@property (nonatomic, copy, nullable) NSString *notifyTitleTemplate;
@property (nonatomic, copy, nullable) NSString *notifyBodyTemplate;
@property (nonatomic, assign) NSInteger timeoutSec;
@property (nonatomic, assign) NSInteger retryMax;
@property (nonatomic, assign) NSTimeInterval retryBackoffSec;
@property (nonatomic, strong) NSDate *createdAt;
@property (nonatomic, strong) NSDate *updatedAt;
@property (nonatomic, strong, nullable) NSDate *nextRunAt;
@property (nonatomic, strong, nullable) NSDate *lastRunAt;
@property (nonatomic, copy, nullable) NSString *lastStatus; // success | failure | cancelled | running

+ (instancetype)reminderTaskWithTitle:(NSString *)title
                                 body:(NSString *)body
                               fireAt:(NSDate *)fireAt;

+ (instancetype)scraperTaskWithRecipeId:(NSString *)recipeId
                            recipeTitle:(nullable NSString *)recipeTitle
                           scheduleKind:(NSString *)scheduleKind
                            intervalMin:(NSInteger)intervalMin
                             timesOfDay:(nullable NSArray<NSString *> *)timesOfDay
                               weekdays:(nullable NSArray<NSNumber *> *)weekdays;

+ (instancetype)skillTaskWithSkillId:(NSString *)skillId
                          skillTitle:(nullable NSString *)skillTitle
                            autoSend:(BOOL)autoSend
                        scheduleKind:(NSString *)scheduleKind
                         intervalMin:(NSInteger)intervalMin
                          timesOfDay:(nullable NSArray<NSString *> *)timesOfDay
                            weekdays:(nullable NSArray<NSNumber *> *)weekdays
                              fireAt:(nullable NSDate *)fireAt;

+ (instancetype)recipeTaskWithRecipeId:(NSString *)recipeId
                           recipeTitle:(nullable NSString *)recipeTitle
                              autoSend:(BOOL)autoSend
                          scheduleKind:(NSString *)scheduleKind
                           intervalMin:(NSInteger)intervalMin
                            timesOfDay:(nullable NSArray<NSString *> *)timesOfDay
                              weekdays:(nullable NSArray<NSNumber *> *)weekdays
                                fireAt:(nullable NSDate *)fireAt;

+ (instancetype)tabOpenTaskWithURL:(NSString *)urlString
                             title:(nullable NSString *)title
                        foreground:(BOOL)foreground
                            fireAt:(NSDate *)fireAt;

- (NSDictionary *)dictionaryRepresentation;
+ (nullable instancetype)taskFromDictionary:(NSDictionary *)dict;

/// 根据调度规则计算下一次（from 之后）；无则 nil
- (nullable NSDate *)computeNextRunAfter:(NSDate *)from;

- (NSString *)scheduleSummary;

@end

NS_ASSUME_NONNULL_END
