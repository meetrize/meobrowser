#import <Foundation/Foundation.h>
#import "BrowserScraperModels.h"

@class MeoTask;

NS_ASSUME_NONNULL_BEGIN

@interface BrowserScraperScheduleManager : NSObject

+ (instancetype)sharedManager;

/// 按 recipe.schedule 安装或卸载 LaunchAgent（遗留路径；优先用 syncIntervalToPlanTasks）。
- (BOOL)applyScheduleForRecipe:(BrowserScraperRecipe *)recipe error:(NSError **)error;
- (BOOL)unloadScheduleForRecipeID:(NSString *)recipeID label:(nullable NSString *)label error:(NSError **)error;

/// 将间隔定时同步到 AI 助手计划任务（权威时钟），并默认卸载 LaunchAgent 避免双跑。
/// 返回创建/更新后的任务；disabled 时停用已有同步任务。
- (nullable MeoTask *)syncIntervalToPlanTasksForRecipe:(BrowserScraperRecipe *)recipe
                                    keepLaunchAgent:(BOOL)keepLaunchAgent
                                              error:(NSError *_Nullable *_Nullable)error;

+ (NSString *)runnerExecutablePath;

@end

NS_ASSUME_NONNULL_END
