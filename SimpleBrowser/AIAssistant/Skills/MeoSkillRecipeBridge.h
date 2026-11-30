#import <Foundation/Foundation.h>

@class MeoSkill;
@class AIPageContextRecipe;

NS_ASSUME_NONNULL_BEGIN

/// Skill ↔ Page Context Recipe 双向转换
@interface MeoSkillRecipeBridge : NSObject

+ (AIPageContextRecipe *)recipeFromSkill:(MeoSkill *)skill;
+ (NSString *)skillMarkdownFromRecipe:(AIPageContextRecipe *)recipe;

/// 将 Skill 导出为用户 Recipe 并保存；返回 recipeId
+ (nullable NSString *)exportSkillToUserRecipe:(MeoSkill *)skill
                                        error:(NSError *_Nullable *_Nullable)error;

/// 从 Recipe 安装为本地 Skill（写入 packages/）
+ (nullable MeoSkill *)importRecipeAsSkill:(AIPageContextRecipe *)recipe
                                    error:(NSError *_Nullable *_Nullable)error;

@end

NS_ASSUME_NONNULL_END
