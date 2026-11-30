#import <Foundation/Foundation.h>
#import <CoreGraphics/CoreGraphics.h>

NS_ASSUME_NONNULL_BEGIN

FOUNDATION_EXPORT NSNotificationName const BrowserAIAssistantPreferencesDidChangeNotification;

@interface BrowserAIAssistantPreferences : NSObject

@property (class, readonly, strong) BrowserAIAssistantPreferences *sharedPreferences;

/// 侧栏宽度，默认 380；持久化下限 300，上限由侧栏按窗口约 80% 裁剪
@property (nonatomic, assign) CGFloat sidebarWidth;

/// 是否折叠为仅竖向工具条；默认 NO
@property (nonatomic, assign) BOOL sidebarCollapsed;

/// 上次选用的 modelId（兼容；优先 lastProviderId）
@property (nonatomic, copy) NSString *lastModelId;
/// 新建会话默认平台，如 deepseek
@property (nonatomic, copy) NSString *lastProviderId;

/// 打开 AI 助手侧栏时自动连接 Bridge（默认 DeepSeek 网页）；默认开启
@property (nonatomic, assign) BOOL autoConnect;

/// 切换浏览标签后自动重采本页上下文；默认关闭
@property (nonatomic, assign) BOOL pageContextAutoRecapture;

/// 页面上下文隐私档：strict | standard | developer（默认 standard）
@property (nonatomic, copy) NSString *pageContextPrivacyMode;
- (BOOL)pageContextAllowsHTML;
- (BOOL)pageContextAllowsScriptResources;

/// 技能市场是否允许联网拉取索引 / downloadURL（默认开启；关则仅用内嵌离线副本）
@property (nonatomic, assign) BOOL skillsMarketNetworkEnabled;

/// 市场源：`curated`（Meo 精选，默认）或 `skillbase`（自建 Skill Base）
@property (nonatomic, copy) NSString *skillsMarketSourceId;
/// Skill Base / 自建源根地址，如 http://localhost:8000（不含 /api/v1）
@property (nonatomic, copy) NSString *skillsMarketSkillBaseURL;
/// 私有源 PAT（Bearer）；公开源可留空
@property (nonatomic, copy) NSString *skillsMarketSkillBaseToken;

@end

NS_ASSUME_NONNULL_END
