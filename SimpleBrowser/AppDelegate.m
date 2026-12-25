#import "AppDelegate.h"
#import "BrowserWindowController.h"
#import "BrowserSettingsWindowController.h"
#import "BrowserLoginAssistSettingsWindowController.h"
#import "BrowserMenus.h"
#import "BrowserAppInfo.h"
#import "SBApplicationMenus.h"
#import "BrowsingPreferences.h"
#import "BrowserTab.h"
#import "BrowserTabStripView.h"
#import "CompanionChannel.h"
#import "ServerSyncEngine.h"
#import "ServerSyncSettings.h"
#import "ServerSyncKeychain.h"
#import "BrowserHistoryStore.h"
#import "BrowserDeveloperPreferences.h"
#import "BrowserUserAgent.h"
#import "BrowserStatusItemController.h"
#import "BrowserFaviconCache.h"
#import "BrowserShortcutStore.h"
#import "BrowserShortcutItem.h"
#import "BrowserFaviconUtil.h"
#import "PagePackSeedInstaller.h"
#import "MeoApplication.h"
#import "BrowserTabUIDiagnostics.h"
#import "BrowserUserActivityMonitor.h"
#import "AIBridgePreferences.h"
#import "AIBridgeService.h"
#import "BrowserScraperFeedPreferences.h"
#import "BrowserScraperFeedService.h"
#import "BrowserProxyController.h"
#import "BrowserProxyStore.h"
#import "BrowserWindowVisibilityHotkeyController.h"

@implementation AppDelegate {
    NSMutableArray<BrowserWindowController *> *_browserWindows;
    /// 拖拽标签出窗时预热的隐藏窗口；drop 时直接收养，保证新窗口瞬时出现。
    BrowserWindowController *_prewarmedTabAdoptionWindow;
    BrowserSettingsWindowController *_settingsWindowController;
    BrowserLoginAssistSettingsWindowController *_loginAssistSettingsController;
    NSMutableArray<NSURL *> *_pendingExternalURLs;
    NSInteger _windowCascadeIndex;
    /// 退出流程中窗口会先关闭再走 terminate；此标志避免关窗时把已保存的会话覆盖成空。
    BOOL _isTerminating;
}

	- (void)applicationWillFinishLaunching:(NSNotification *)notification {
    (void)notification;
#if defined(MEO_ENABLE_INJECTION) && MEO_ENABLE_INJECTION
    {
        NSString *bundlePath = @"/Applications/InjectionIII.app/Contents/Resources/macOSInjection.bundle";
        NSBundle *injection = [NSBundle bundleWithPath:bundlePath];
        if (injection) {
            NSError *error = nil;
            if ([injection loadAndReturnError:&error]) {
                NSLog(@"[MeoInject] macOSInjection.bundle 已加载 — 保存 .m 后由 InjectionIII 热替换（无需重启）");
            } else {
                NSLog(@"[MeoInject] 加载失败: %@", error);
            }
        } else {
            NSLog(@"[MeoInject] 未找到 %@ — 请安装 InjectionIII.app 到 /Applications", bundlePath);
        }
    }
#endif
    // 地址栏等工具按钮悬停时立刻显示功能名 Tooltip（单位：毫秒）
    NSMutableDictionary *defaults = [@{@"NSInitialToolTipDelay": @1} mutableCopy];
#if DEBUG
    // Debug 构建默认允许网页检查，便于本机调试；Release 仍默认关。
    defaults[@"MeoBrowserAllowWebInspection"] = @YES;
#endif
    [[NSUserDefaults standardUserDefaults] registerDefaults:defaults];
    _browserWindows = [NSMutableArray array];
    _pendingExternalURLs = [NSMutableArray array];
    [SBApplicationMenus installStandardMenusWithAppName:BrowserAppDisplayName];
    [BrowserMenus installSettingsMenuForTarget:self];
    [BrowserMenus installBrowserChromeMenus];
    [BrowserUserAgent warmUpInBackground];
    [ServerSyncKeychain warmMemoryCacheInBackground];
    [self warmUpLaunchpadFaviconsInBackground];
    [[NSNotificationCenter defaultCenter] addObserver:self
                                             selector:@selector(developerPreferencesDidChange:)
                                                 name:BrowserDeveloperPreferencesDidChangeNotification
                                               object:nil];
}

- (void)applicationDidFinishLaunching:(NSNotification *)notification {
    (void)notification;
    (void)[BrowserUserActivityMonitor sharedMonitor];
    BrowserTabUIDiagnosticsStartHangWatchdogIfNeeded();
    [PagePackSeedInstaller installBundledSeedsIfNeeded];
    [BrowserUserAgent scheduleMainQueueSampleIfNeeded];
    [[CompanionChannel sharedChannel] start];
    // startIfNeeded 内部会判登录；此处勿再先读一次钥匙串 token。
    if (ServerSyncSettings.sharedSettings.enabled) {
        [[ServerSyncEngine sharedEngine] startIfNeeded];
    }
    // 启动内存压力监控
    [self startMemoryPressureMonitoring];
    (void)[BrowserProxyStore sharedStore];
    [[BrowserProxyController sharedController] handleLaunchResidueIfNeeded];
    NSArray<NSDictionary *> *sessions = [BrowsingPreferences savedWindowSessions];
    if (sessions.count == 0) {
        [self createBrowserWindowWithSession:nil];
    } else {
        for (NSDictionary *session in sessions) {
            [self createBrowserWindowWithSession:session];
        }
    }
    [self flushPendingExternalURLs];
    [[BrowserStatusItemController sharedController] install];
    [[BrowserWindowVisibilityHotkeyController sharedController] install];
    if (AIBridgePreferences.sharedPreferences.autoStartWithBrowser) {
        NSError *err = nil;
        if (![[AIBridgeService sharedService] startServer:&err]) {
            NSLog(@"[AIBridge] 随浏览器自动启动失败: %@", err.localizedDescription);
        }
    }
    if (BrowserScraperFeedPreferences.sharedPreferences.isEnabled) {
        NSError *feedErr = nil;
        if (![[BrowserScraperFeedService sharedService] startServer:&feedErr]) {
            NSLog(@"[ScraperFeed] 启动本机 RSS API 失败: %@", feedErr.localizedDescription);
        }
    }
}

- (void)warmUpLaunchpadFaviconsInBackground {
    [BrowserFaviconCache warmUpInBackground];
    dispatch_async(dispatch_get_global_queue(QOS_CLASS_UTILITY, 0), ^{
        BrowserFaviconCache *cache = [BrowserFaviconCache sharedCache];
        for (BrowserShortcutItem *item in [BrowserShortcutStore loadShortcuts]) {
            if (item.isFolder) {
                continue;
            }
            NSString *host = BrowserFaviconHostFromURLString(item.urlString);
            if (host.length > 0) {
                [cache prefetchImageForHost:host];
            }
        }
    });
}

#pragma mark - Memory Pressure

- (void)startMemoryPressureMonitoring {
    // 使用 dispatch_source 监听系统内存压力
    // macOS 上没有原生的内存警告通知，我们通过定时检查内存使用来模拟
    dispatch_source_t timer = dispatch_source_create(DISPATCH_SOURCE_TYPE_TIMER, 0, 0,
                                                    dispatch_get_main_queue());
    dispatch_source_set_timer(timer,
                             dispatch_time(DISPATCH_TIME_NOW, 30 * NSEC_PER_SEC), // 30秒后开始
                             30 * NSEC_PER_SEC, // 每30秒检查一次
                             1 * NSEC_PER_SEC); // 1秒容差
    __weak typeof(self) weakSelf = self;
    dispatch_source_set_event_handler(timer, ^{
        [weakSelf checkMemoryPressure];
    });
    dispatch_resume(timer);
}

- (void)checkMemoryPressure {
    // 获取进程内存使用量
    struct task_basic_info info;
    mach_msg_type_number_t size = TASK_BASIC_INFO_COUNT;
    kern_return_t kerr = task_info(mach_task_self(),
                                    TASK_BASIC_INFO,
                                    (task_info_t)&info,
                                    &size);
    if (kerr == KERN_SUCCESS) {
        // 转换为 MB
        NSUInteger memoryUsedMB = info.resident_size / (1024 * 1024);
        // 如果使用超过 1GB，触发内存警告
        if (memoryUsedMB > 1024) {
            BrowserTabUILog(@"memory pressure: using %lum MB", (unsigned long)memoryUsedMB);
            [[NSNotificationCenter defaultCenter] postNotificationName:BrowserMemoryPressureNotification
                                                                object:nil];
        }
    }
}

- (BrowserWindowController *)createBrowserWindowWithSession:(NSDictionary *)session {
    BrowserWindowController *controller = [[BrowserWindowController alloc] initWithSessionDictionary:session];
    [_browserWindows addObject:controller];
    [controller showWindow:nil];

    NSString *frameString = session[BrowserWindowSessionFrameKey];
    BOOL hasValidFrame = NO;
    if ([frameString isKindOfClass:[NSString class]] && frameString.length > 0) {
        NSRect frame = NSRectFromString(frameString);
        if (frame.size.width >= 200 && frame.size.height >= 300) {
            [controller.window setFrame:frame display:YES];
            hasValidFrame = YES;
        }
    }
    if (!hasValidFrame) {
        if (_browserWindows.count == 1) {
            [controller.window center];
        } else {
            [self cascadeWindow:controller.window];
        }
    }

    [controller scheduleTrafficLightPositioning];
    return controller;
}

- (BrowserWindowController *)createBrowserWindowAdoptingTab:(BrowserTab *)tab frame:(NSRect)frame {
    BOOL hasValidFrame = (frame.size.width >= 200 && frame.size.height >= 300);
    // 拖拽标签出窗时已在 drag 阶段预热过一套隐藏窗口：直接复用，drop 后无需现场建 chrome。
    BrowserWindowController *controller = _prewarmedTabAdoptionWindow;
    _prewarmedTabAdoptionWindow = nil;
    BOOL prewarmed = (controller != nil);
    if (!controller) {
        controller = [[BrowserWindowController alloc] initForTabAdoption];
    }
    [_browserWindows addObject:controller];

    if (prewarmed) {
        // 先定位置、再收养、最后显示：避免“先显示再改 frame”引起的一次整窗重排。
        if (hasValidFrame) {
            [controller.window setFrame:frame display:NO];
        } else if (_browserWindows.count == 1) {
            [controller.window center];
        } else {
            [self cascadeWindow:controller.window];
        }
        [controller adoptTab:tab];
        [controller showWindow:nil];
    } else {
        [controller adoptTab:tab];
        [controller showWindow:nil];
        if (hasValidFrame) {
            [controller.window setFrame:frame display:YES];
        } else if (_browserWindows.count == 1) {
            [controller.window center];
        } else {
            [self cascadeWindow:controller.window];
        }
    }
    [controller scheduleTrafficLightPositioning];
    return controller;
}

- (void)prewarmBrowserWindowForTabAdoption {
    if (_prewarmedTabAdoptionWindow) {
        return;
    }
    CFTimeInterval start = CFAbsoluteTimeGetCurrent();
    BrowserWindowController *controller = [[BrowserWindowController alloc] initForTabAdoption];
    // 隐藏窗口先跑一次布局，真正 drop 时只剩收养 + 显示 + 改 frame。
    [controller.window.contentView layoutSubtreeIfNeeded];
    _prewarmedTabAdoptionWindow = controller;
    if (BrowserTabUIDiagnosticsEnabled()) {
        BrowserTabUILog(@"adoptionPrewarm total=%.1fms",
                        (CFAbsoluteTimeGetCurrent() - start) * 1000.0);
    }
}

- (void)discardPrewarmedBrowserWindow {
    _prewarmedTabAdoptionWindow = nil;
}

- (nullable BrowserWindowController *)browserWindowAtScreenPoint:(NSPoint)screenPoint
                                                       excluding:(BrowserWindowController *)source {
    for (NSWindow *window in NSApp.orderedWindows) {
        NSWindowController *wc = window.windowController;
        if (![wc isKindOfClass:[BrowserWindowController class]]) {
            continue;
        }
        BrowserWindowController *browser = (BrowserWindowController *)wc;
        if (browser == source) {
            continue;
        }
        if (![_browserWindows containsObject:browser]) {
            continue;
        }
        BrowserTabStripView *strip = browser.tabStripView;
        if (!strip) {
            continue;
        }
        if (NSPointInRect(screenPoint, [strip stripEffectiveZoneInScreen])) {
            return browser;
        }
    }
    return nil;
}

- (void)hideForeignDropPlaceholdersExcludingStrip:(BrowserTabStripView *)strip {
    for (BrowserWindowController *browser in _browserWindows) {
        BrowserTabStripView *candidate = browser.tabStripView;
        if (!candidate || candidate == strip) {
            continue;
        }
        [candidate hideForeignDropPlaceholder];
    }
}

- (void)cascadeWindow:(NSWindow *)window {
    NSRect screenFrame = NSScreen.mainScreen.visibleFrame;
    CGFloat offset = 22.0 * (CGFloat)(_windowCascadeIndex % 8);
    _windowCascadeIndex += 1;
    NSRect frame = window.frame;
    frame.origin.x = NSMinX(screenFrame) + 40.0 + offset;
    frame.origin.y = NSMaxY(screenFrame) - NSHeight(frame) - 40.0 - offset;
    [window setFrame:frame display:YES];
}

- (void)newBrowserWindow:(id)sender {
    (void)sender;
    [self createBrowserWindowWithSession:nil];
}

- (void)openURLInNewBrowserWindow:(NSURL *)url {
    if (!url) {
        [self createBrowserWindowWithSession:nil];
        return;
    }
    NSDictionary *session = @{
        BrowserWindowSessionTabsKey: @[url.absoluteString ?: BrowserTabSessionNewTabMarker],
        BrowserWindowSessionSelectedIndexKey: @0,
        BrowserWindowSessionPinnedCountKey: @0,
    };
    BrowserWindowController *controller = [self createBrowserWindowWithSession:session];
    [controller.window makeKeyAndOrderFront:nil];
}

- (nullable BrowserWindowController *)keyBrowserWindowController {
    NSWindowController *controller = NSApp.keyWindow.windowController;
    if ([controller isKindOfClass:[BrowserWindowController class]]) {
        return (BrowserWindowController *)controller;
    }
    for (BrowserWindowController *browser in _browserWindows) {
        if (browser.window.isVisible) {
            return browser;
        }
    }
    return _browserWindows.firstObject;
}

- (NSArray<BrowserWindowController *> *)allBrowserWindowControllers {
    return [_browserWindows copy] ?: @[];
}

- (void)application:(NSApplication *)application openURLs:(NSArray<NSURL *> *)urls {
    (void)application;
    if (urls.count == 0) {
        return;
    }
    BrowserWindowController *target = [self keyBrowserWindowController];
    if (target) {
        [target openURLsFromExternalSource:urls];
        [target.window makeKeyAndOrderFront:nil];
        return;
    }
    [_pendingExternalURLs addObjectsFromArray:urls];
}

- (BOOL)application:(NSApplication *)sender openFile:(NSString *)filename {
    (void)sender;
    if (filename.length == 0) {
        return NO;
    }
    NSURL *url = [NSURL fileURLWithPath:filename];
    [self application:NSApp openURLs:@[ url ]];
    return YES;
}

- (void)application:(NSApplication *)sender openFiles:(NSArray<NSString *> *)filenames {
    (void)sender;
    if (filenames.count == 0) {
        return;
    }
    NSMutableArray<NSURL *> *urls = [NSMutableArray arrayWithCapacity:filenames.count];
    for (NSString *path in filenames) {
        if (path.length == 0) {
            continue;
        }
        [urls addObject:[NSURL fileURLWithPath:path]];
    }
    if (urls.count == 0) {
        [NSApp replyToOpenOrPrint:NSApplicationDelegateReplyFailure];
        return;
    }
    [self application:NSApp openURLs:urls];
    [NSApp replyToOpenOrPrint:NSApplicationDelegateReplySuccess];
}

- (void)flushPendingExternalURLs {
    if (_pendingExternalURLs.count == 0) {
        return;
    }
    BrowserWindowController *target = [self keyBrowserWindowController];
    if (!target) {
        target = [self createBrowserWindowWithSession:nil];
    }
    NSArray<NSURL *> *urls = [_pendingExternalURLs copy];
    [_pendingExternalURLs removeAllObjects];
    [target openURLsFromExternalSource:urls];
}

- (void)showBrowserSettings:(id)sender {
    (void)sender;
    if (!_settingsWindowController) {
        _settingsWindowController = [[BrowserSettingsWindowController alloc] init];
    }
    [_settingsWindowController showWindow:nil];
    [_settingsWindowController.window center];
    [_settingsWindowController.window makeKeyAndOrderFront:nil];
}

- (void)showBrowserSettingsSelectingTabIdentifier:(NSString *)identifier {
    [self showBrowserSettings:nil];
    [_settingsWindowController selectTabWithIdentifier:identifier];
}

- (void)showLoginAssistSettings:(id)sender {
    (void)sender;
    BrowserWindowController *keyBrowser = [self keyBrowserWindowController];
    if (keyBrowser) {
        [keyBrowser showLoginAssistSettings:sender];
        return;
    }
    if (!_loginAssistSettingsController) {
        _loginAssistSettingsController = [[BrowserLoginAssistSettingsWindowController alloc] init];
    }
    [_loginAssistSettingsController showWindow:nil];
    [_loginAssistSettingsController.window center];
    [_loginAssistSettingsController.window makeKeyAndOrderFront:nil];
}

- (void)showFormMemoSettings:(id)sender {
    (void)sender;
    BrowserWindowController *keyBrowser = [self keyBrowserWindowController];
    if (keyBrowser) {
        [keyBrowser showFormMemoSettings:sender];
        return;
    }
    if (!_loginAssistSettingsController) {
        _loginAssistSettingsController = [[BrowserLoginAssistSettingsWindowController alloc] init];
    }
    [_loginAssistSettingsController showWindow:nil];
    [_loginAssistSettingsController.window center];
    [_loginAssistSettingsController.window makeKeyAndOrderFront:nil];
    [_loginAssistSettingsController revealMemoSection];
}

- (void)showCompanionLinkSettings:(id)sender {
    (void)sender;
    BrowserWindowController *keyBrowser = [self keyBrowserWindowController];
    if (keyBrowser) {
        [keyBrowser showCompanionLinkSettings:sender];
        return;
    }
    if (!_loginAssistSettingsController) {
        _loginAssistSettingsController = [[BrowserLoginAssistSettingsWindowController alloc] init];
    }
    [_loginAssistSettingsController showWindow:nil];
    [_loginAssistSettingsController.window center];
    [_loginAssistSettingsController.window makeKeyAndOrderFront:nil];
    [_loginAssistSettingsController revealCompanionSection];
}

- (void)browserWindowControllerWillClose:(BrowserWindowController *)controller {
    if (!controller) {
        return;
    }

    BOOL isLastBrowserWindow = (_browserWindows.count == 1 &&
                                [_browserWindows containsObject:controller]);

    if (isLastBrowserWindow) {
        // 预热窗口不在 _browserWindows 里，但隐藏窗口可能阻止“最后一窗关闭即退出”，
        // 这里一并释放。
        [self discardPrewarmedBrowserWindow];
    }

    if (_isTerminating) {
        // ⌘Q 等路径已在 applicationShouldTerminate: 写过完整会话，勿再以空列表覆盖。
        [_browserWindows removeObject:controller];
        return;
    }

    if (isLastBrowserWindow) {
        // 关最后一窗会触发退出：先写入含本窗的会话，再移出列表。
        [self persistAllBrowserWindowSessions];
        _isTerminating = YES;
        [_browserWindows removeObject:controller];
        return;
    }

    [_browserWindows removeObject:controller];
    [self persistAllBrowserWindowSessions];
}

- (void)persistAllBrowserWindowSessions {
    NSMutableArray<NSDictionary *> *sessions = [[NSMutableArray alloc] init];
    for (BrowserWindowController *controller in _browserWindows) {
        NSDictionary *session = [controller sessionDictionary];
        if (session.count > 0) {
            [sessions addObject:session];
        }
    }
    [BrowsingPreferences saveWindowSessions:sessions];
}

- (BOOL)applicationShouldHandleReopen:(NSApplication *)sender hasVisibleWindows:(BOOL)flag {
    (void)sender;
    // 快捷键隐藏后 Dock 点击：恢复已有窗口，勿新建。
    if ([[BrowserWindowVisibilityHotkeyController sharedController] revealHiddenBrowserWindowsIfNeeded]) {
        return NO;
    }
    if (!flag) {
        [self createBrowserWindowWithSession:nil];
        return NO;
    }
    // Dock / 程序坞点击：只前置当前 key/main 窗，不要 arrangeInFront 全部窗口。
    NSWindow *preferred = NSApp.keyWindow ?: NSApp.mainWindow;
    if (!preferred) {
        for (BrowserWindowController *wc in _browserWindows) {
            if (wc.window.isVisible && !wc.window.isMiniaturized) {
                preferred = wc.window;
                break;
            }
        }
    }
    [MeoApplication activateFrontWindowOnlyPreferring:preferred];
    return NO;
}

- (BOOL)applicationShouldTerminateAfterLastWindowClosed:(NSApplication *)sender {
    (void)sender;
    // macOS 上 orderOut / Hide 最后一扇窗也会走到这里。
    // 快捷键隐藏态、或浏览器控制器仍在列表中时，绝不能退出。
    // 用户真正点关闭时，windowWillClose 会先把控制器移出列表，此处再返回 YES。
    if ([[BrowserWindowVisibilityHotkeyController sharedController] areBrowserWindowsHiddenByHotkey]) {
        return NO;
    }
    return _browserWindows.count == 0;
}

- (NSApplicationTerminateReply)applicationShouldTerminate:(NSApplication *)sender {
    (void)sender;
    // Cmd+Q / Dock 退出：在 AppKit 关闭各窗口之前先落盘当前全部窗口+标签。
    if (!_isTerminating) {
        [self persistAllBrowserWindowSessions];
        _isTerminating = YES;
    }
    return NSTerminateNow;
}

- (void)applicationWillTerminate:(NSNotification *)notification {
    (void)notification;
    if (!_isTerminating) {
        [self persistAllBrowserWindowSessions];
        _isTerminating = YES;
    }
    [[BrowserWindowVisibilityHotkeyController sharedController] uninstall];
    [[BrowserProxyController sharedController] restoreOnQuitIfNeeded];
    [[BrowserScraperFeedService sharedService] stopServer];
    [[BrowserHistoryStore sharedStore] clearIfConfiguredOnQuit];
    [[NSUserDefaults standardUserDefaults] synchronize];
}

- (void)developerPreferencesDidChange:(NSNotification *)notification {
    (void)notification;
    [BrowserWindowController applyWebInspectionPreferenceAcrossWindows];
}

@end
