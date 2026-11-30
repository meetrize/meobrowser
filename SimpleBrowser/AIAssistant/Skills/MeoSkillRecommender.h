#import <Foundation/Foundation.h>

@class MeoSkill;

NS_ASSUME_NONNULL_BEGIN

/// 按页面 URL / 选区关键词做轻量推荐（无网络语义模型）
@interface MeoSkillRecommender : NSObject

+ (NSArray<MeoSkill *> *)recommendFromSkills:(NSArray<MeoSkill *> *)skills
                                   pageURL:(nullable NSString *)pageURL
                             selectedText:(nullable NSString *)selectedText
                                   limit:(NSUInteger)limit;

@end

NS_ASSUME_NONNULL_END
