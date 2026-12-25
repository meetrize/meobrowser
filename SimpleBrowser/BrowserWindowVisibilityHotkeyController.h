#import <AppKit/AppKit.h>

NS_ASSUME_NONNULL_BEGIN

/// 系统级「显示/隐藏浏览器窗口」快捷键（Carbon HotKey，无需辅助功能权限）。
@interface BrowserWindowVisibilityHotkeyController : NSObject

+ (instancetype)sharedController;

/// 启动时安装；偏好变更时自动重装。
- (void)install;
- (void)uninstall;

/// 设置页录制快捷键期间暂停，避免旧键仍触发显隐。
- (void)setSuspended:(BOOL)suspended;

/// 当前是否处于快捷键隐藏态（含 App hide / 窗口 orderOut）。
- (BOOL)areBrowserWindowsHiddenByHotkey;

/// 切换所有浏览器窗口的显示/隐藏（不含预热窗）。
- (void)toggleBrowserWindowsVisibility:(nullable id)sender;

/// 若有被隐藏的浏览器窗口则全部显示；供 Dock 点击等路径复用。
- (BOOL)revealHiddenBrowserWindowsIfNeeded;

@end

NS_ASSUME_NONNULL_END
