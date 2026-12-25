#import "BrowserWindowVisibilityHotkeyController.h"
#import "BrowserKeyboardPreferences.h"
#import "AppDelegate.h"
#import "BrowserWindowController.h"
#import "MeoApplication.h"
#import <Carbon/Carbon.h>

static const UInt32 kWindowVisibilityHotKeyID = 'mbwv';
static EventHandlerRef sHotKeyHandlerRef = NULL;

static OSStatus BrowserWindowVisibilityHotKeyHandler(EventHandlerCallRef nextHandler,
                                                     EventRef event,
                                                     void *userData);

@interface BrowserWindowVisibilityHotkeyController ()
@property (nonatomic, assign) BOOL installed;
@property (nonatomic, assign) BOOL suspended;
@property (nonatomic, assign) EventHotKeyRef hotKeyRef;
@property (nonatomic, assign) BOOL hotKeyRegistered;
/// 快捷键主动隐藏（与 Cmd+H / 关闭区分，供 terminate 判定）。
@property (nonatomic, assign) BOOL hiddenByHotkey;
@property (nonatomic, assign) BOOL toggleInProgress;
@property (nonatomic, assign) BOOL toggleScheduled;
@property (nonatomic, strong, nullable) NSPanel *keepAlivePanel;
@end

@implementation BrowserWindowVisibilityHotkeyController

+ (instancetype)sharedController {
    static BrowserWindowVisibilityHotkeyController *instance = nil;
    static dispatch_once_t onceToken;
    dispatch_once(&onceToken, ^{
        instance = [[BrowserWindowVisibilityHotkeyController alloc] init];
    });
    return instance;
}

- (void)dealloc {
    [self uninstall];
}

- (void)install {
    if (self.installed) {
        [self reloadHotKeyRegistration];
        return;
    }
    self.installed = YES;
    [[NSNotificationCenter defaultCenter] addObserver:self
                                             selector:@selector(keyboardPreferencesDidChange:)
                                                 name:BrowserKeyboardPreferencesDidChangeNotification
                                               object:nil];
    [[NSNotificationCenter defaultCenter] addObserver:self
                                             selector:@selector(applicationDidUnhide:)
                                                 name:NSApplicationDidUnhideNotification
                                               object:nil];
    [self ensureEventHandlerInstalled];
    [self reloadHotKeyRegistration];
}

- (void)uninstall {
    [self unregisterHotKey];
    [self destroyKeepAlivePanel];
    self.hiddenByHotkey = NO;
    if (self.installed) {
        [[NSNotificationCenter defaultCenter] removeObserver:self];
        self.installed = NO;
    }
}

- (void)setSuspended:(BOOL)suspended {
    if (_suspended == suspended) {
        return;
    }
    _suspended = suspended;
    [self reloadHotKeyRegistration];
}

- (BOOL)areBrowserWindowsHiddenByHotkey {
    return self.hiddenByHotkey || NSApp.isHidden;
}

- (void)keyboardPreferencesDidChange:(NSNotification *)note {
    (void)note;
    [self reloadHotKeyRegistration];
}

- (void)applicationDidUnhide:(NSNotification *)note {
    (void)note;
    // Dock / Cmd+H 恢复后清掉隐藏标记，并去掉保活窗。
    if (self.hiddenByHotkey && !NSApp.isHidden) {
        self.hiddenByHotkey = NO;
        [self destroyKeepAlivePanel];
    }
}

#pragma mark - Carbon hotkey

- (void)ensureEventHandlerInstalled {
    if (sHotKeyHandlerRef) {
        return;
    }
    EventTypeSpec spec = { kEventClassKeyboard, kEventHotKeyPressed };
    InstallApplicationEventHandler(BrowserWindowVisibilityHotKeyHandler,
                                   1,
                                   &spec,
                                   NULL,
                                   &sHotKeyHandlerRef);
}

static OSStatus BrowserWindowVisibilityHotKeyHandler(EventHandlerCallRef nextHandler,
                                                     EventRef event,
                                                     void *userData) {
    (void)nextHandler;
    (void)userData;
    EventHotKeyID hotKeyID;
    if (GetEventParameter(event,
                          kEventParamDirectObject,
                          typeEventHotKeyID,
                          NULL,
                          sizeof(hotKeyID),
                          NULL,
                          &hotKeyID) != noErr) {
        return eventNotHandledErr;
    }
    if (hotKeyID.id != kWindowVisibilityHotKeyID) {
        return eventNotHandledErr;
    }

    BrowserWindowVisibilityHotkeyController *controller =
        [BrowserWindowVisibilityHotkeyController sharedController];
    // 合并连击，避免 hide/show 重入把 AppKit 打崩。
    if (controller.toggleScheduled) {
        return noErr;
    }
    controller.toggleScheduled = YES;
    dispatch_async(dispatch_get_main_queue(), ^{
        controller.toggleScheduled = NO;
        [controller toggleBrowserWindowsVisibility:nil];
    });
    return noErr;
}

+ (UInt32)carbonModifiersFromNSEventFlags:(NSEventModifierFlags)flags {
    UInt32 carbon = 0;
    if (flags & NSEventModifierFlagCommand) {
        carbon |= cmdKey;
    }
    if (flags & NSEventModifierFlagShift) {
        carbon |= shiftKey;
    }
    if (flags & NSEventModifierFlagOption) {
        carbon |= optionKey;
    }
    if (flags & NSEventModifierFlagControl) {
        carbon |= controlKey;
    }
    return carbon;
}

- (void)unregisterHotKey {
    if (self.hotKeyRegistered && self.hotKeyRef) {
        UnregisterEventHotKey(self.hotKeyRef);
        self.hotKeyRef = NULL;
        self.hotKeyRegistered = NO;
    }
}

- (void)reloadHotKeyRegistration {
    [self unregisterHotKey];
    if (!self.installed || self.suspended) {
        return;
    }
    if (![BrowserKeyboardPreferences windowVisibilityShortcutEnabled]) {
        return;
    }

    EventHotKeyID hotKeyID = { .signature = 'MeoB', .id = kWindowVisibilityHotKeyID };
    EventHotKeyRef ref = NULL;
    OSStatus status = RegisterEventHotKey([BrowserKeyboardPreferences windowVisibilityShortcutKeyCode],
                                          [[self class] carbonModifiersFromNSEventFlags:
                                              [BrowserKeyboardPreferences windowVisibilityShortcutModifierFlags]],
                                          hotKeyID,
                                          GetApplicationEventTarget(),
                                          0,
                                          &ref);
    if (status == noErr && ref) {
        self.hotKeyRef = ref;
        self.hotKeyRegistered = YES;
    } else {
        NSLog(@"[WindowVisibility] RegisterEventHotKey 失败: %d", (int)status);
    }
}

#pragma mark - Keep-alive window

/// AppKit 在 orderOut 最后一扇窗时会问「是否退出」；保活窗保证始终有窗口存活。
- (void)ensureKeepAlivePanel {
    if (self.keepAlivePanel) {
        return;
    }
    NSPanel *panel = [[NSPanel alloc] initWithContentRect:NSMakeRect(-10000, -10000, 1, 1)
                                                styleMask:NSWindowStyleMaskBorderless
                                                  backing:NSBackingStoreBuffered
                                                    defer:NO];
    panel.releasedWhenClosed = NO;
    panel.hidesOnDeactivate = NO;
    panel.excludedFromWindowsMenu = YES;
    panel.opaque = NO;
    panel.alphaValue = 0.0;
    panel.ignoresMouseEvents = YES;
    panel.collectionBehavior = NSWindowCollectionBehaviorTransient
        | NSWindowCollectionBehaviorIgnoresCycle
        | NSWindowCollectionBehaviorStationary;
    panel.level = kCGMinimumWindowLevel;
    [panel orderBack:nil];
    self.keepAlivePanel = panel;
}

- (void)destroyKeepAlivePanel {
    NSPanel *panel = self.keepAlivePanel;
    self.keepAlivePanel = nil;
    if (panel) {
        // 只 orderOut，勿 close，避免再次踩上「最后一窗即退出」。
        [panel orderOut:nil];
    }
}

#pragma mark - Show / hide

- (NSArray<BrowserWindowController *> *)browserWindowControllers {
    id delegate = NSApp.delegate;
    if (![delegate respondsToSelector:@selector(allBrowserWindowControllers)]) {
        return @[];
    }
    return [(AppDelegate *)delegate allBrowserWindowControllers] ?: @[];
}

- (BOOL)hasVisibleBrowserWindow {
    for (BrowserWindowController *wc in [self browserWindowControllers]) {
        NSWindow *window = wc.window;
        if (window && window.isVisible && !window.isMiniaturized) {
            return YES;
        }
    }
    return NO;
}

- (void)hideAllBrowserWindows {
    [self ensureKeepAlivePanel];
    self.hiddenByHotkey = YES;

    // 仅退出我们自己的网页全屏；系统 Space 全屏交给 NSApp hide 处理。
    // 不要在 hide 前 toggleFullScreen——异步全屏过渡 + hide 会间歇性崩。
    for (BrowserWindowController *wc in [self browserWindowControllers]) {
        [wc exitPresentationFullscreenIfNeeded];
    }

    // 只用系统 Hide：对全屏/多窗更稳，也不会因「最后一窗」退出。
    // 不要再 orderOut——会破坏 unhide 时 AppKit 对窗口可见性的恢复。
    if (!NSApp.isHidden) {
        [NSApp hide:nil];
    }
}

- (void)showAllBrowserWindows {
    self.hiddenByHotkey = NO;
    [self destroyKeepAlivePanel];

    if (NSApp.isHidden) {
        [NSApp unhide:nil];
    }

    NSArray<BrowserWindowController *> *controllers = [self browserWindowControllers];
    if (controllers.count == 0) {
        id delegate = NSApp.delegate;
        if ([delegate respondsToSelector:@selector(createBrowserWindowWithSession:)]) {
            [(AppDelegate *)delegate createBrowserWindowWithSession:nil];
        }
        return;
    }

    NSWindow *preferred = nil;
    for (BrowserWindowController *wc in controllers.reverseObjectEnumerator) {
        NSWindow *window = wc.window;
        if (!window) {
            continue;
        }
        if (window.isMiniaturized) {
            [window deminiaturize:nil];
        }
        [window orderFront:nil];
        preferred = window;
    }
    if (preferred) {
        [MeoApplication activateFrontWindowOnlyPreferring:preferred];
    } else {
        [NSApp activateIgnoringOtherApps:YES];
    }
}

/// 浏览器是否处于「最前」：应用激活且至少有一扇可见浏览器窗。
- (BOOL)isBrowserFrontmost {
    if (NSApp.isHidden || self.hiddenByHotkey) {
        return NO;
    }
    if (!NSApp.isActive) {
        return NO;
    }
    return [self hasVisibleBrowserWindow];
}

- (void)toggleBrowserWindowsVisibility:(id)sender {
    (void)sender;
    if (![NSThread isMainThread]) {
        dispatch_async(dispatch_get_main_queue(), ^{
            [self toggleBrowserWindowsVisibility:nil];
        });
        return;
    }
    if (self.toggleInProgress) {
        return;
    }
    self.toggleInProgress = YES;
    @try {
        // 三态：已隐藏 → 显示置前；可见但不在最前 → 只置前；正在最前 → 隐藏。
        if ([self isBrowserFrontmost]) {
            [self hideAllBrowserWindows];
        } else {
            [self showAllBrowserWindows];
        }
    } @finally {
        self.toggleInProgress = NO;
    }
}

- (BOOL)revealHiddenBrowserWindowsIfNeeded {
    NSArray<BrowserWindowController *> *controllers = [self browserWindowControllers];
    BOOL needsReveal = NSApp.isHidden || self.hiddenByHotkey
        || (controllers.count > 0 && ![self hasVisibleBrowserWindow]);
    if (!needsReveal) {
        return NO;
    }
    [self showAllBrowserWindows];
    return YES;
}

@end
