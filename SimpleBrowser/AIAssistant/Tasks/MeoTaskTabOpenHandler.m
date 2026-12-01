#import "MeoTaskTabOpenHandler.h"
#import "MeoTask.h"
#import "MeoTaskRun.h"
#import "MeoTaskUIBridge.h"

@implementation MeoTaskTabOpenHandler

- (NSString *)handledType {
    return MeoTaskTypeTabOpen;
}

- (void)runTask:(MeoTask *)task
            run:(MeoTaskRun *)run
     completion:(void (^)(BOOL, NSString *, NSError *))completion {
    (void)run;
    NSString *url = @"";
    id raw = task.payload[@"url"];
    if ([raw isKindOfClass:[NSString class]]) url = raw;
    if (url.length == 0) {
        if (completion) {
            completion(NO, nil, [NSError errorWithDomain:@"MeoTaskTabOpen" code:1
                                               userInfo:@{ NSLocalizedDescriptionKey: @"缺少 url" }]);
        }
        return;
    }
    BOOL foreground = YES;
    if (task.payload[@"foreground"]) foreground = [task.payload[@"foreground"] boolValue];
    [MeoTaskUIBridge.sharedBridge openURLString:url foreground:foreground completion:completion];
}

@end
