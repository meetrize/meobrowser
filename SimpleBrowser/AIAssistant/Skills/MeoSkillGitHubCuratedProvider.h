#import <Foundation/Foundation.h>
#import "MeoSkillMarketProvider.h"

NS_ASSUME_NONNULL_BEGIN

/// 精选索引：App 内置 JSON + 可选 remoteIndexURL 刷新；支持内嵌 markdown 或 downloadURL。
@interface MeoSkillGitHubCuratedProvider : NSObject <MeoSkillMarketProvider>

@property (nonatomic, assign) BOOL allowNetwork;

+ (instancetype)sharedProvider;

- (void)reloadBundledIndex;
/// 有网且配置了 remoteIndexURL 时拉取并缓存；否则仅用本地
- (void)refreshFromRemoteIfNeededWithCompletion:(void (^ _Nullable)(NSError * _Nullable error))completion;

- (NSArray<MeoSkillMarketItem *> *)allCachedItems;

@end

NS_ASSUME_NONNULL_END
