#import <AppKit/AppKit.h>

@class MeoSkill;

NS_ASSUME_NONNULL_BEGIN

/// 技能 Popover：本地（常用/最近/推荐/已安装）+ 市场精选安装。
@interface BrowserAIAssistantSkillsPanel : NSView

@property (nonatomic, copy, nullable) void (^onRunSkill)(MeoSkill *skill);
@property (nonatomic, copy, nullable) void (^onPreferredSizeChanged)(NSSize size);

/// 打开面板时由侧栏注入，用于轻量推荐
@property (nonatomic, copy, nullable) NSString *recommendationPageURL;
@property (nonatomic, copy, nullable) NSString *recommendationSelectedText;

- (NSSize)preferredPopoverSize;
- (void)reload;

@end

NS_ASSUME_NONNULL_END
