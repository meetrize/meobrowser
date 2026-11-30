#import <Foundation/Foundation.h>
#import "MeoSkillMarketProvider.h"

NS_ASSUME_NONNULL_BEGIN

/// 对接 ginuim/skill-base（或兼容 `/api/v1/skills` 的自建 SkillHub）
@interface MeoSkillBaseHTTPProvider : NSObject <MeoSkillMarketProvider>

@property (nonatomic, copy) NSString *baseURL;
@property (nonatomic, copy, nullable) NSString *accessToken;
@property (nonatomic, assign) BOOL allowNetwork;

- (instancetype)initWithBaseURL:(NSString *)baseURL accessToken:(nullable NSString *)token;

/// 最近一次成功列表缓存（供更新检测）
- (nullable MeoSkillMarketItem *)cachedItemWithId:(NSString *)skillId;

@end

NS_ASSUME_NONNULL_END
