#import <Foundation/Foundation.h>

@class MeoTask;
@class MeoTaskRun;

NS_ASSUME_NONNULL_BEGIN

@protocol MeoTaskHandler <NSObject>
@property (nonatomic, readonly) NSString *handledType;
- (void)runTask:(MeoTask *)task
            run:(MeoTaskRun *)run
     completion:(void (^)(BOOL ok, NSString * _Nullable summary, NSError * _Nullable error))completion;
@end

NS_ASSUME_NONNULL_END
