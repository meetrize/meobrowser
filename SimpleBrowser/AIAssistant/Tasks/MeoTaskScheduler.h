#import <Foundation/Foundation.h>

NS_ASSUME_NONNULL_BEGIN

@interface MeoTaskScheduler : NSObject

@property (class, readonly, strong) MeoTaskScheduler *sharedScheduler;

- (void)start;
- (void)stop;
- (void)reschedule;

@end

NS_ASSUME_NONNULL_END
