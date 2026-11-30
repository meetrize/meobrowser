#import <Foundation/Foundation.h>

@class MeoSkillMarketItem;

NS_ASSUME_NONNULL_BEGIN

@protocol MeoSkillMarketProvider <NSObject>

@property (nonatomic, readonly) NSString *providerId;
@property (nonatomic, readonly) NSString *displayName;

- (void)search:(NSString *)query
         limit:(NSUInteger)limit
    completion:(void (^)(NSArray<MeoSkillMarketItem *> * _Nullable items, NSError * _Nullable error))completion;

- (void)fetchDetail:(NSString *)skillId
         completion:(void (^)(MeoSkillMarketItem * _Nullable item, NSError * _Nullable error))completion;

/// 下载到临时目录，返回包含 SKILL.md 的包根路径
- (void)downloadSkill:(NSString *)skillId
           completion:(void (^)(NSURL * _Nullable packageRoot, NSError * _Nullable error))completion;

@end

NS_ASSUME_NONNULL_END
