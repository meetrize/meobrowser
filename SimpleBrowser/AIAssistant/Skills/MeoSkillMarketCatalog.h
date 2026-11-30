#import <Foundation/Foundation.h>
#import "MeoSkillMarketProvider.h"

@class MeoSkillMarketItem;

NS_ASSUME_NONNULL_BEGIN

FOUNDATION_EXPORT NSNotificationName const MeoSkillMarketCatalogDidChangeNotification;

/// 市场门面：当前默认源（精选）+ 安装编排
@interface MeoSkillMarketCatalog : NSObject

@property (class, readonly, strong) MeoSkillMarketCatalog *sharedCatalog;

@property (nonatomic, strong, readonly) id<MeoSkillMarketProvider> activeProvider;
@property (nonatomic, copy, readonly) NSString *activeSourceDisplayName;
/// 是否允许联网拉取索引 / downloadURL（断网时仍可用内嵌副本）
@property (nonatomic, assign) BOOL networkEnabled;

- (void)search:(NSString *)query
         limit:(NSUInteger)limit
    completion:(void (^)(NSArray<MeoSkillMarketItem *> *items, NSError * _Nullable error))completion;

- (void)refreshActiveSourceWithCompletion:(void (^ _Nullable)(NSError * _Nullable error))completion;

/// 下载 → 安全扫描 → 写入本地 Store；progress 可选 0～1
- (void)installSkillId:(NSString *)skillId
              progress:(void (^ _Nullable)(double progress, NSString *status))progress
            completion:(void (^)(BOOL ok, NSError * _Nullable error))completion;

/// 已安装版本是否低于市场项（有更新）
- (BOOL)hasUpdateForSkillId:(NSString *)skillId;

@end

NS_ASSUME_NONNULL_END
