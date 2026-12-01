#import <Foundation/Foundation.h>

NS_ASSUME_NONNULL_BEGIN

FOUNDATION_EXPORT NSString * const MeoTaskRunStatusRunning;
FOUNDATION_EXPORT NSString * const MeoTaskRunStatusSuccess;
FOUNDATION_EXPORT NSString * const MeoTaskRunStatusFailure;
FOUNDATION_EXPORT NSString * const MeoTaskRunStatusCancelled;

@interface MeoTaskRun : NSObject

@property (nonatomic, copy) NSString *runId;
@property (nonatomic, copy) NSString *taskId;
@property (nonatomic, copy) NSString *status;
@property (nonatomic, strong) NSDate *startedAt;
@property (nonatomic, strong, nullable) NSDate *finishedAt;
@property (nonatomic, copy, nullable) NSString *summary;
@property (nonatomic, copy, nullable) NSString *errorMessage;
@property (nonatomic, copy, nullable) NSDictionary *result;
@property (nonatomic, assign) BOOL manual;

+ (instancetype)runForTaskId:(NSString *)taskId manual:(BOOL)manual;
- (NSDictionary *)dictionaryRepresentation;
+ (nullable instancetype)runFromDictionary:(NSDictionary *)dict;

@end

NS_ASSUME_NONNULL_END
