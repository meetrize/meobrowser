#import "BrowserWindowVisibilityHotkeyController.h"
#import "BrowserKeyboardPreferences.h"
#import "AppDelegate.h"
#import "BrowserWindowController.h"
#import "MeoApplication.h"
#import <Carbon/Carbon.h>

static const UInt32 kWindowVisibilityHotKeyID = 'mbwv';
static EventHandlerRef sHotKeyHandlerRef = NULL;

@interface BrowserWindowVisibilityHotkeyController ()
@property (nonatomic, assign) BOOL installed;
@property (nonatomic, assign) BOOL suspended;
@property (nonatomic, assign) EventHotKeyRef hotKeyRef;
@property (nonatomic, assign) BOOL hotKeyRegistered;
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
    [self ensureEventHandlerInstalled];
    [self reloadHotKeyRegistration];
}

- (void)uninstall {
    [self unregisterHotKey];
    if (self.installed) {
        [[NSNotificationCenter defaultCenter] removeObserver:self
                                                        name:BrowserKeyboardPreferencesDidChangeNotification
                                                      object:nil];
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

- (void)keyboardPreferencesDidChange:(NSNotification *)note {
    (void)note;
    [self reloadHotKeyRegistration];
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
    dispatch_async(dispatch_get_main_queue(), ^{
        [[BrowserWindowVisibilityHotkeyController sharedController]
            toggleBrowserWindowsVisibility:nil];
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
    for (BrowserWindowController *wc in [self browserWindowControllers]) {
        NSWindow *window = wc.window;
        if (!window) {
            continue;
        }
        if (window.isMiniaturized) {
            [window deminiaturize:nil];
        }
        [window orderOut:nil];
    }
}

- (void)showAllBrowserWindows {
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
    [MeoApplication activateFrontWindowOnlyPreferring:preferred];
}

- (void)toggleBrowserWindowsVisibility:(id)sender {
    (void)sender;
    if ([self hasVisibleBrowserWindow]) {
        [self hideAllBrowserWindows];
    } else {
        [self showAllBrowserWindows];
    }
}

- (BOOL)revealHiddenBrowserWindowsIfNeeded {
    NSArray<BrowserWindowController *> *controllers = [self browserWindowControllers];
    if (controllers.count == 0) {
        return NO;
    }
    if ([self hasVisibleBrowserWindow]) {
        return NO;
    }
    [self showAllBrowserWindows];
    return YES;
}

@end
