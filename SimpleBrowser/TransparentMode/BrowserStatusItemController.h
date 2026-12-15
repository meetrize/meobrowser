#import <Cocoa/Cocoa.h>

NS_ASSUME_NONNULL_BEGIN

/// 菜单栏 Status Item：品牌图标、下载旋转指示、透明/摸鱼、下载列表、退出。
@interface BrowserStatusItemController : NSObject

+ (instancetype)sharedController;

/// 安装菜单栏图标（可重复调用，仅首次生效）。
- (void)install;

/// 刷新模式菜单项勾选，并按下载状态更新图标动画。
- (void)refreshMenuAppearance;

@end

NS_ASSUME_NONNULL_END
