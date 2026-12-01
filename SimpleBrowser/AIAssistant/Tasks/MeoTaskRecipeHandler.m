#import "MeoTaskRecipeHandler.h"
#import "MeoTask.h"
#import "MeoTaskRun.h"
#import "MeoTaskUIBridge.h"

@implementation MeoTaskRecipeHandler

- (NSString *)handledType {
    return MeoTaskTypeRecipeRun;
}

- (void)runTask:(MeoTask *)task
            run:(MeoTaskRun *)run
     completion:(void (^)(BOOL, NSString *, NSError *))completion {
    (void)run;
    NSString *recipeId = @"";
    id raw = task.payload[@"recipeId"];
    if ([raw isKindOfClass:[NSString class]]) recipeId = raw;
    if (recipeId.length == 0) {
        if (completion) {
            completion(NO, nil, [NSError errorWithDomain:@"MeoTaskRecipe" code:1
                                               userInfo:@{ NSLocalizedDescriptionKey: @"缺少 recipeId" }]);
        }
        return;
    }
    BOOL autoSend = YES;
    if (task.payload[@"autoSend"]) autoSend = [task.payload[@"autoSend"] boolValue];
    [MeoTaskUIBridge.sharedBridge runRecipeId:recipeId autoSend:autoSend completion:completion];
}

@end
