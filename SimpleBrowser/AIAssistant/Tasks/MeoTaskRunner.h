#import <Foundation/Foundation.h>

@class MeoTask;

NS_ASSUME_NONNULL_BEGIN

FOUNDATION_EXPORT NSNotificationName const MeoTaskRunnerDidFinishNotification;

@interface MeoTaskRunner : NSObject

@property (class, readonly, strong) MeoTaskRunner *sharedRunner;

- (void)registerDefaultHandlers;
- (void)runTaskId:(NSString *)taskId
           manual:(BOOL)manual
       completion:(void (^ _Nullable)(BOOL ok, NSError * _Nullable error))completion;

@end

NS_ASSUME_NONNULL_END
