#import "MeoTaskScraperHandler.h"
#import "MeoTask.h"
#import "MeoTaskRun.h"
#import "BrowserScraperFeedService.h"

@implementation MeoTaskScraperHandler

- (NSString *)handledType {
    return MeoTaskTypeScraperRun;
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
            completion(NO, nil, [NSError errorWithDomain:@"MeoTaskScraper"
                                                    code:1
                                                userInfo:@{ NSLocalizedDescriptionKey: @"缺少 recipeId" }]);
        }
        return;
    }

    [BrowserScraperFeedService.sharedService runScrapeRecipeID:recipeId
                                                    completion:^(NSData *rss, NSData *json, NSInteger itemCount, NSError *error) {
        (void)json;
        if (error) {
            if (completion) completion(NO, nil, error);
            return;
        }
        NSString *summary = [NSString stringWithFormat:@"抓取 %ld 条%@",
                             (long)itemCount,
                             rss.length ? [NSString stringWithFormat:@" · RSS %lu 字节", (unsigned long)rss.length] : @""];
        if (completion) completion(YES, summary, nil);
    }];
}

@end
