#import "BrowserAIAssistantSidebarController.h"
#import "BrowserAIAssistantPreferences.h"
#import "BrowserAIAssistantPrompts.h"
#import "BrowserAIAssistantClient.h"
#import "BrowserAIAssistantChatPanel.h"
#import "AIAssistantSession.h"
#import "AIAssistantSessionStore.h"
#import "AIAssistantCitation.h"
#import "AIAssistantHistoryPanel.h"
#import "BrowserAIAssistantSkillsPanel.h"
#import "BrowserAIAssistantTasksPanel.h"
#import "MeoSkill.h"
#import "MeoSkillStore.h"
#import "MeoTask.h"
#import "MeoTaskStore.h"
#import "MeoTaskScheduler.h"
#import "MeoTaskNotifier.h"
#import "MeoTaskUIBridge.h"
#import "AppDelegate.h"
#import "BrowserWindowController.h"
#import "AIBridgeRegistry.h"
#import "AIBridgeService.h"
#import "AIPageContextCapturer.h"
#import "AIPageContextBundle.h"
#import "AIPageContextResource.h"
#import "AIPageContextStore.h"
#import "AIPageContextRecipe.h"
#import "AIPageContextRecipeStore.h"
#import "AIPageContextRecipeEditorController.h"
#import "AIPageContextPromptBuilder.h"
#import "AIPageContextBundleExporter.h"
#import "AIPageContextScraperBridge.h"
#import "BrowserScraperElementPicker.h"
#import "BrowserDownloadManager.h"
#import "SBTextView.h"
#import "SBTextField.h"
#import <UniformTypeIdentifiers/UniformTypeIdentifiers.h>

static const NSUInteger kPageContextPromptBudget = 32000;
static const CGFloat kPageContextPanelHeight = 210.0;

static const CGFloat kSidebarDefaultWidth = 400.0;
static const CGFloat kSidebarMinWidth = 320.0;
static const CGFloat kSidebarMaxWidthFraction = 0.80;
static const CGFloat kRailWidth = 30.0;
static const CGFloat kRailLeadingInset = 6.0;
static const CGFloat kCollapsedSidebarWidth = kRailLeadingInset + kRailWidth; // 仅竖工具条
static const CGFloat kRailButtonSize = 24.0;
static const CGFloat kCitationChipRowHeight = 24.0;
static const CGFloat kCitationChipSpacing = 4.0;
static const CGFloat kCitationMaxVisibleRows = 3.0;
static const CGFloat kInputCornerRadius = 12.0;
static const CGFloat kComposerToolbarHeight = 28.0;
static const CGFloat kComposerTextAreaHeight = 68.0;
static const unsigned long long kAssistantAttachmentMaxBytes = 20ULL * 1024ULL * 1024ULL;
static const NSUInteger kAssistantAttachmentMaxCount = 10;
static const NSInteger kAutoReconnectCountdownSeconds = 5;

typedef NS_ENUM(NSInteger, AIAssistantPane) {
    AIAssistantPaneChat = 0,
    AIAssistantPaneNewSession,
};

static NSArray<NSURL *> *MeoAIAssistantFileURLsFromPasteboard(NSPasteboard *pb) {
    NSMutableArray<NSURL *> *urls = [NSMutableArray array];
    if (!pb) return urls;
    NSArray *classes = @[ [NSURL class] ];
    NSDictionary *opts = @{ NSPasteboardURLReadingFileURLsOnlyKey: @YES };
    NSArray *items = [pb readObjectsForClasses:classes options:opts];
    for (id obj in items) {
        if ([obj isKindOfClass:[NSURL class]] && [(NSURL *)obj isFileURL]) {
            [urls addObject:obj];
        }
    }
    // 兼容旧类型：NSFilenamesPboardType
    NSArray *legacy = [pb propertyListForType:@"NSFilenamesPboardType"];
    if ([legacy isKindOfClass:[NSArray class]]) {
        for (id n in legacy) {
            if (![n isKindOfClass:[NSString class]] || ![n hasPrefix:@"/"]) continue;
            NSURL *u = [NSURL fileURLWithPath:(NSString *)n];
            BOOL dup = NO;
            for (NSURL *existing in urls) {
                if ([existing.path isEqualToString:u.path]) { dup = YES; break; }
            }
            if (!dup) [urls addObject:u];
        }
    }
    return urls;
}

static NSImage *MeoIconForFilenameExtension(NSString *ext) {
    if (ext.length == 0) return nil;
    if (@available(macOS 11.0, *)) {
        UTType *type = [UTType typeWithFilenameExtension:ext.lowercaseString];
        if (type) {
            return [[NSWorkspace sharedWorkspace] iconForContentType:type];
        }
    }
    return nil;
}

/// 剪贴板是否含截图/图片（系统 ⌘⌃⇧4 多为 TIFF，纯文本 NSTextView 默认会因此禁用「粘贴」）
static BOOL MeoAIAssistantPasteboardLooksLikeImage(NSPasteboard *pb) {
    if (!pb) return NO;
    if ([pb availableTypeFromArray:@[
            NSPasteboardTypePNG,
            NSPasteboardTypeTIFF,
            @"public.png",
            @"public.tiff",
            @"public.jpeg",
            @"public.jpg",
            @"public.heic",
            @"NeXT TIFF v4.0 pasteboard type",
        ]]) {
        return YES;
    }
    if ([pb canReadObjectForClasses:@[ [NSImage class] ] options:@{}]) return YES;
    // 轻量探测：不强制解码大图
    for (NSPasteboardItem *item in pb.pasteboardItems) {
        NSArray *types = item.types ?: @[];
        for (NSString *t in types) {
            if ([t hasPrefix:@"public."] &&
                ([t containsString:@"png"] || [t containsString:@"tiff"] ||
                 [t containsString:@"jpeg"] || [t containsString:@"jpg"] ||
                 [t containsString:@"heic"] || [t containsString:@"image"])) {
                return YES;
            }
        }
    }
    return NO;
}

/// 配方快捷按钮：能排一行就一行，宽度不够再换行。
@interface AIAssistantRecipeFlowView : NSView
@property (nonatomic, assign) CGFloat spacing;
@property (nonatomic, assign) CGFloat lineSpacing;
@property (nonatomic, strong) NSArray<NSButton *> *buttons;
- (void)setButtonsEnabled:(BOOL)enabled;
@end

@implementation AIAssistantRecipeFlowView {
    CGFloat _laidOutHeight;
    CGFloat _laidOutWidth;
}

- (instancetype)initWithFrame:(NSRect)frameRect {
    self = [super initWithFrame:frameRect];
    if (self) {
        _spacing = 6.0;
        _lineSpacing = 4.0;
        _buttons = @[];
        _laidOutHeight = 28.0;
        self.translatesAutoresizingMaskIntoConstraints = NO;
        [self setContentHuggingPriority:NSLayoutPriorityDefaultHigh
                         forOrientation:NSLayoutConstraintOrientationVertical];
        [self setContentCompressionResistancePriority:NSLayoutPriorityRequired
                                       forOrientation:NSLayoutConstraintOrientationVertical];
    }
    return self;
}

- (void)setButtons:(NSArray<NSButton *> *)buttons {
    for (NSView *v in [self.subviews copy]) {
        [v removeFromSuperview];
    }
    _buttons = [buttons copy] ?: @[];
    for (NSButton *b in _buttons) {
        b.translatesAutoresizingMaskIntoConstraints = YES;
        [self addSubview:b];
    }
    _laidOutWidth = -1;
    [self invalidateIntrinsicContentSize];
    [self setNeedsLayout:YES];
}

- (void)setButtonsEnabled:(BOOL)enabled {
    for (NSButton *b in self.buttons) {
        b.enabled = enabled;
    }
}

- (NSSize)intrinsicContentSize {
    CGFloat w = NSWidth(self.bounds);
    if (w < 1) w = 320;
    [self meo_layoutButtonsInWidth:w applyFrames:NO];
    return NSMakeSize(NSViewNoIntrinsicMetric, MAX(_laidOutHeight, 1));
}

- (void)layout {
    [super layout];
    CGFloat w = NSWidth(self.bounds);
    CGFloat oldH = _laidOutHeight;
    [self meo_layoutButtonsInWidth:w applyFrames:YES];
    if (fabs(oldH - _laidOutHeight) > 0.5) {
        dispatch_async(dispatch_get_main_queue(), ^{
            [self invalidateIntrinsicContentSize];
        });
    }
}

- (void)meo_layoutButtonsInWidth:(CGFloat)width applyFrames:(BOOL)apply {
    if (width < 1) width = 320;
    CGFloat x = 0;
    CGFloat y = 0;
    CGFloat rowH = 0;
    CGFloat maxY = 0;
    for (NSButton *b in self.buttons) {
        [b sizeToFit];
        NSSize sz = b.fittingSize;
        if (sz.width < 1) sz = b.frame.size;
        if (sz.height < 1) sz.height = 22;
        // 略收一点，避免贴边误换行
        if (x > 0 && x + sz.width > width - 0.5) {
            x = 0;
            y += rowH + self.lineSpacing;
            rowH = 0;
        }
        if (apply) {
            b.frame = NSMakeRect(floor(x), floor(y), ceil(sz.width), ceil(sz.height));
        }
        x += sz.width + self.spacing;
        rowH = MAX(rowH, sz.height);
        maxY = y + rowH;
    }
    _laidOutHeight = self.buttons.count ? maxY : 0;
    _laidOutWidth = width;
}

- (BOOL)isFlipped {
    return YES;
}

@end

/// 输入区拖放宿主：高亮 + 把文件 URL 交给侧栏（子视图未接手时兜底）。
@interface AIAssistantComposerDropView : NSView
@property (nonatomic, copy, nullable) BOOL (^canAcceptURLs)(NSArray<NSURL *> *urls);
@property (nonatomic, copy, nullable) void (^onDropURLs)(NSArray<NSURL *> *urls);
@property (nonatomic, assign) BOOL dropHighlight;
@end

@implementation AIAssistantComposerDropView
- (instancetype)initWithFrame:(NSRect)frameRect {
    self = [super initWithFrame:frameRect];
    if (self) {
        self.wantsLayer = YES;
        [self registerForDraggedTypes:@[ NSPasteboardTypeFileURL, @"public.file-url", @"NSFilenamesPboardType" ]];
    }
    return self;
}
- (void)setDropHighlight:(BOOL)dropHighlight {
    if (_dropHighlight == dropHighlight) return;
    _dropHighlight = dropHighlight;
    if (@available(macOS 10.14, *)) {
        self.layer.borderWidth = dropHighlight ? 2.0 : 0;
        self.layer.cornerRadius = kInputCornerRadius - 1.0;
        self.layer.borderColor = dropHighlight
            ? NSColor.controlAccentColor.CGColor
            : nil;
    }
}
- (NSDragOperation)draggingEntered:(id<NSDraggingInfo>)sender {
    NSArray<NSURL *> *urls = MeoAIAssistantFileURLsFromPasteboard(sender.draggingPasteboard);
    if (urls.count == 0) return NSDragOperationNone;
    if (self.canAcceptURLs && !self.canAcceptURLs(urls)) {
        self.dropHighlight = NO;
        return NSDragOperationNone;
    }
    self.dropHighlight = YES;
    return NSDragOperationCopy;
}
- (NSDragOperation)draggingUpdated:(id<NSDraggingInfo>)sender {
    return [self draggingEntered:sender];
}
- (void)draggingExited:(id<NSDraggingInfo>)sender {
    (void)sender;
    self.dropHighlight = NO;
}
- (BOOL)prepareForDragOperation:(id<NSDraggingInfo>)sender {
    NSArray<NSURL *> *urls = MeoAIAssistantFileURLsFromPasteboard(sender.draggingPasteboard);
    if (urls.count == 0) return NO;
    if (self.canAcceptURLs && !self.canAcceptURLs(urls)) return NO;
    return YES;
}
- (BOOL)performDragOperation:(id<NSDraggingInfo>)sender {
    self.dropHighlight = NO;
    NSArray<NSURL *> *urls = MeoAIAssistantFileURLsFromPasteboard(sender.draggingPasteboard);
    if (urls.count == 0) return NO;
    if (self.canAcceptURLs && !self.canAcceptURLs(urls)) return NO;
    if (self.onDropURLs) self.onDropURLs(urls);
    return YES;
}
- (void)concludeDragOperation:(id<NSDraggingInfo>)sender {
    (void)sender;
    self.dropHighlight = NO;
}
@end

/// 输入框：拦截 ⌘V / 菜单粘贴图，并优先接收文件拖放（避免 NSTextView 把路径当文字插入）。
@interface AIAssistantComposerTextView : SBTextView
@property (nonatomic, copy, nullable) BOOL (^canAcceptFileURLs)(NSArray<NSURL *> *urls);
@property (nonatomic, copy, nullable) void (^onDropFileURLs)(NSArray<NSURL *> *urls);
@property (nonatomic, copy, nullable) BOOL (^tryPasteAttachment)(void);
@end

@implementation AIAssistantComposerTextView
- (instancetype)initWithFrame:(NSRect)frameRect {
    self = [super initWithFrame:frameRect];
    if (self) {
        [self registerForDraggedTypes:@[
            NSPasteboardTypeFileURL,
            @"public.file-url",
            @"NSFilenamesPboardType",
            NSPasteboardTypePNG,
            NSPasteboardTypeTIFF,
            @"public.png",
            @"public.tiff",
            @"public.jpeg",
        ]];
    }
    return self;
}

/// 声明可读图片类型，否则系统认为「无可粘贴内容」，右键/菜单「粘贴」一直灰、⌘V 也不触发
- (NSArray<NSPasteboardType> *)readablePasteboardTypes {
    NSMutableArray<NSPasteboardType> *types =
        [[super readablePasteboardTypes] mutableCopy] ?: [NSMutableArray array];
    NSArray *extra = @[
        NSPasteboardTypePNG,
        NSPasteboardTypeTIFF,
        @"public.png",
        @"public.tiff",
        @"public.jpeg",
        @"public.jpg",
        @"public.heic",
        @"NeXT TIFF v4.0 pasteboard type",
    ];
    for (NSString *t in extra) {
        if (t.length && ![types containsObject:t]) [types addObject:t];
    }
    return types;
}

- (BOOL)pasteboardHasAttachmentContent {
    NSPasteboard *pb = NSPasteboard.generalPasteboard;
    return MeoAIAssistantPasteboardLooksLikeImage(pb) || MeoAIAssistantFileURLsFromPasteboard(pb).count > 0;
}

- (BOOL)validateUserInterfaceItem:(id<NSValidatedUserInterfaceItem>)item {
    SEL action = item.action;
    if (action == @selector(paste:) ||
        action == @selector(pasteAsPlainText:) ||
        action == @selector(pasteAsRichText:)) {
        if (!self.isEditable || !self.window) {
            return NO;
        }
        // 剪贴板是截图/文件时强制可粘贴（由 tryPasteAttachment 收成附件）
        if ([self pasteboardHasAttachmentContent]) {
            return YES;
        }
    }
    return [super validateUserInterfaceItem:item];
}

- (BOOL)validateMenuItem:(NSMenuItem *)menuItem {
    return [self validateUserInterfaceItem:menuItem];
}

- (void)paste:(id)sender {
    if (self.tryPasteAttachment && self.tryPasteAttachment()) {
        return;
    }
    [super paste:sender];
}
- (void)pasteAsPlainText:(id)sender {
    if (self.tryPasteAttachment && self.tryPasteAttachment()) {
        return;
    }
    [super pasteAsPlainText:sender];
}
- (void)pasteAsRichText:(id)sender {
    if (self.tryPasteAttachment && self.tryPasteAttachment()) {
        return;
    }
    [super pasteAsRichText:sender];
}
/// NSTextView 的 paste: 最终会走到这里；截图粘贴必须拦在此，避免变成内嵌附件字符
- (BOOL)readSelectionFromPasteboard:(NSPasteboard *)pboard {
    (void)pboard;
    if (self.tryPasteAttachment && self.tryPasteAttachment()) {
        return YES;
    }
    return [super readSelectionFromPasteboard:pboard];
}
- (NSDragOperation)draggingEntered:(id<NSDraggingInfo>)sender {
    NSArray<NSURL *> *urls = MeoAIAssistantFileURLsFromPasteboard(sender.draggingPasteboard);
    if (urls.count && self.canAcceptFileURLs && self.canAcceptFileURLs(urls)) {
        return NSDragOperationCopy;
    }
    return [super draggingEntered:sender];
}
- (NSDragOperation)draggingUpdated:(id<NSDraggingInfo>)sender {
    NSArray<NSURL *> *urls = MeoAIAssistantFileURLsFromPasteboard(sender.draggingPasteboard);
    if (urls.count && self.canAcceptFileURLs && self.canAcceptFileURLs(urls)) {
        return NSDragOperationCopy;
    }
    return [super draggingUpdated:sender];
}
- (BOOL)prepareForDragOperation:(id<NSDraggingInfo>)sender {
    NSArray<NSURL *> *urls = MeoAIAssistantFileURLsFromPasteboard(sender.draggingPasteboard);
    if (urls.count && self.canAcceptFileURLs && self.canAcceptFileURLs(urls)) {
        return YES;
    }
    return [super prepareForDragOperation:sender];
}
- (BOOL)performDragOperation:(id<NSDraggingInfo>)sender {
    NSArray<NSURL *> *urls = MeoAIAssistantFileURLsFromPasteboard(sender.draggingPasteboard);
    if (urls.count && self.canAcceptFileURLs && self.canAcceptFileURLs(urls)) {
        if (self.onDropFileURLs) self.onDropFileURLs(urls);
        return YES;
    }
    return [super performDragOperation:sender];
}
@end

@interface BrowserAIAssistantResizeView : NSView
@property (nonatomic, copy, nullable) void (^onDragBegan)(void);
@property (nonatomic, copy, nullable) void (^onDragToOffset)(CGFloat mouseDeltaXFromStart);
@property (nonatomic, copy, nullable) void (^onDragEnded)(void);
@property (nonatomic, assign) CGFloat dragStartScreenX;
@property (nonatomic, assign) BOOL dragging;
@end

@implementation BrowserAIAssistantResizeView
- (BOOL)acceptsFirstMouse:(NSEvent *)event { (void)event; return YES; }
- (BOOL)mouseDownCanMoveWindow { return NO; }
- (void)resetCursorRects {
    [self addCursorRect:self.bounds cursor:[NSCursor resizeLeftRightCursor]];
}
- (CGFloat)screenXFromEvent:(NSEvent *)event {
    NSPoint inWindow = event.locationInWindow;
    if (self.window) {
        return [self.window convertPointToScreen:inWindow].x;
    }
    return inWindow.x;
}
- (void)mouseDown:(NSEvent *)event {
    NSWindow *window = self.window;
    if (!window) return;
    self.dragging = YES;
    self.dragStartScreenX = [self screenXFromEvent:event];
    if (self.onDragBegan) self.onDragBegan();
    [[NSCursor resizeLeftRightCursor] push];
    while (self.dragging) {
        NSEvent *next = [window nextEventMatchingMask:(NSEventMaskLeftMouseDragged | NSEventMaskLeftMouseUp)
                                            untilDate:[NSDate distantFuture]
                                               inMode:NSEventTrackingRunLoopMode
                                              dequeue:YES];
        if (!next || next.type == NSEventTypeLeftMouseUp) break;
        if (next.type == NSEventTypeLeftMouseDragged && self.onDragToOffset) {
            self.onDragToOffset([self screenXFromEvent:next] - self.dragStartScreenX);
        }
    }
    self.dragging = NO;
    [NSCursor pop];
    if (self.onDragEnded) self.onDragEnded();
}
@end

@interface BrowserAIAssistantSidebarController () <NSTextViewDelegate, NSTextFieldDelegate, NSPopoverDelegate, MeoTaskUIHost>
@property (nonatomic, strong, readwrite) NSView *view;
@property (nonatomic, strong) NSLayoutConstraint *widthConstraint;
@property (nonatomic, assign, readwrite) BOOL visible;
@property (nonatomic, assign) CGFloat currentWidth;
@property (nonatomic, assign) CGFloat dragStartWidth;
@property (nonatomic, assign) BOOL isResizingWidth;
@property (nonatomic, strong) BrowserAIAssistantResizeView *resizeHandle;

@property (nonatomic, assign) AIAssistantPane pane;
@property (nonatomic, assign) BOOL collapsed;
@property (nonatomic, strong) NSView *leftRail;
@property (nonatomic, strong) NSView *railSeparator;
@property (nonatomic, strong) NSView *topEdgeSeparator;
@property (nonatomic, strong) NSView *headerBottomSeparator;
@property (nonatomic, strong) NSView *mainColumn;
@property (nonatomic, strong) NSLayoutConstraint *mainColumnLeadingConstraint;
@property (nonatomic, strong) NSLayoutConstraint *mainColumnTrailingConstraint;
@property (nonatomic, strong) NSLayoutConstraint *collapsedMainColumnWidthConstraint;
@property (nonatomic, strong) NSLayoutConstraint *collapsedRailTrailingConstraint;
@property (nonatomic, strong) NSView *chatPane;
@property (nonatomic, strong) NSView *createSessionPane;

@property (nonatomic, strong) NSButton *collapseButton;
@property (nonatomic, strong) NSButton *plusButton;
@property (nonatomic, strong) NSButton *historyButton;
@property (nonatomic, strong) NSButton *skillsButton;
@property (nonatomic, strong) NSButton *pluginsButton;
@property (nonatomic, strong) NSButton *tasksButton;
@property (nonatomic, strong) NSButton *displayButton;
@property (nonatomic, strong) NSButton *bridgeRailButton;
@property (nonatomic, strong) NSButton *settingsButton;

@property (nonatomic, strong) NSTextField *titleLabel;
@property (nonatomic, strong) NSButton *closeBtn;
@property (nonatomic, strong) NSView *statusDot;
/// 连接状态：未连接时可点直接连接；已连接时展示「已连接 · 平台」
@property (nonatomic, strong) NSButton *connectionStatusButton;
@property (nonatomic, strong) NSButton *focusTabButton;  // 已连接时：显示 AI 网页标签
@property (nonatomic, strong) NSButton *autoConnectCheckbox;
@property (nonatomic, strong) NSStackView *statusRow;
@property (nonatomic, strong) NSButton *moreButton;
@property (nonatomic, assign) BOOL autoConnectAttemptedThisShow;
/// 自动连接开启且 AI 网页已关闭时：5 秒倒计时后重连
@property (nonatomic, strong, nullable) NSTimer *autoReconnectTimer;
@property (nonatomic, assign) NSInteger autoReconnectSecondsLeft;
@property (nonatomic, strong) BrowserAIAssistantChatPanel *chatPanel;
@property (nonatomic, strong) AIAssistantRecipeFlowView *recipeButtonStack;
@property (nonatomic, strong) NSButton *pageContextToggleButton;
@property (nonatomic, strong) NSButton *pageContextAutoRecaptureCheckbox;
@property (nonatomic, strong) NSButton *pageContextRecaptureButton;
@property (nonatomic, strong) NSView *pageContextPanel;
@property (nonatomic, strong) NSLayoutConstraint *pageContextPanelHeightConstraint;
@property (nonatomic, strong) NSStackView *layerCheckboxStack;
@property (nonatomic, strong) NSMutableDictionary<NSString *, NSButton *> *layerCheckboxes;
@property (nonatomic, strong) NSScrollView *resourceScroll;
@property (nonatomic, strong) NSStackView *resourceStack;
@property (nonatomic, assign) BOOL pageContextExpanded;
@property (nonatomic, strong, nullable) NSUUID *lastPageContextTabID;
/// 切标签后待标题就绪再自动重采的目标 tab（避免页面未加载完就采到空/旧内容）。
@property (nonatomic, strong, nullable) NSUUID *pendingAutoRecaptureTabID;
@property (nonatomic, assign) BOOL pageContextCaptureInFlight;
@property (nonatomic, strong, nullable) AIPageContextBundle *currentPageBundle;
@property (nonatomic, copy, nullable) NSDictionary *lastPagePickResult;
@property (nonatomic, copy, nullable) NSString *pendingRegexPatternOverride;
@property (nonatomic, strong, nullable) NSPopover *citationPreviewPopover;
@property (nonatomic, strong, nullable) NSPopover *mentionPopover;
@property (nonatomic, assign) BOOL suppressMention;
@property (nonatomic, strong) NSScrollView *citationScroll;
@property (nonatomic, strong) NSStackView *citationStack;
@property (nonatomic, strong) NSLayoutConstraint *citationHeightConstraint;
@property (nonatomic, strong) NSMutableArray<AIAssistantCitation *> *citations;
@property (nonatomic, strong) NSMutableArray<NSMutableDictionary *> *pendingAttachments; // path/name/size
@property (nonatomic, strong) NSBox *inputBox;
@property (nonatomic, strong) NSLayoutConstraint *inputBoxHeightConstraint;
@property (nonatomic, strong) AIAssistantComposerDropView *composerDropView;
@property (nonatomic, strong) NSScrollView *attachChipScroll;
@property (nonatomic, strong) NSStackView *attachChipStack;
@property (nonatomic, strong) NSLayoutConstraint *attachChipHeightConstraint;
@property (nonatomic, strong) NSScrollView *inputScroll;
@property (nonatomic, strong) SBTextView *inputView;
@property (nonatomic, strong) NSButton *attachButton;
@property (nonatomic, strong) NSButton *sendButton;
@property (nonatomic, copy, nullable) NSString *pendingSystemHint;
/// 运行 Skill 时叠到 Recipe systemHint 后的 references 片段
@property (nonatomic, copy, nullable) NSString *pendingSkillReferencesSuffix;

@property (nonatomic, strong) NSStackView *providerStack;
@property (nonatomic, copy, nullable) NSString *pendingProviderId;

@property (nonatomic, strong, nullable) NSPopover *historyPopover;
@property (nonatomic, strong, nullable) AIAssistantHistoryPanel *historyPanel;
@property (nonatomic, strong, nullable) NSPopover *skillsPopover;
@property (nonatomic, strong, nullable) BrowserAIAssistantSkillsPanel *skillsPanel;
@property (nonatomic, strong, nullable) NSPopover *tasksPopover;
@property (nonatomic, strong, nullable) BrowserAIAssistantTasksPanel *tasksPanel;
@property (nonatomic, strong, nullable) id taskInAppObserver;

@property (nonatomic, assign) BOOL inFlight;
@property (nonatomic, copy, nullable) NSString *inFlightSessionId;

/// 会话尚未 Ready 时挂起的自动发送（冷启动右键 AI 总结等）。
@property (nonatomic, assign) BOOL hasPendingAutoSend;
@property (nonatomic, copy, nullable) NSString *pendingAutoSendPrompt;
@property (nonatomic, assign) BOOL pendingAutoSendClearInput;
/// 已在等待 AI 网页输入框就绪，避免重复启动 waiter。
@property (nonatomic, assign) BOOL pendingAutoSendWaitingPageReady;

@property (nonatomic, strong, nullable) id registryObserver;
@property (nonatomic, strong, nullable) id serviceObserver;
@property (nonatomic, strong, nullable) id storeObserver;
@property (nonatomic, strong, nullable) id recipeStoreObserver;
@property (nonatomic, strong, nullable) id skillStoreObserver;
@end

@implementation BrowserAIAssistantSidebarController

- (instancetype)init {
    self = [super init];
    if (self) {
        CGFloat w = BrowserAIAssistantPreferences.sharedPreferences.sidebarWidth;
        if (w < kSidebarMinWidth) w = kSidebarDefaultWidth;
        _currentWidth = w;
        _collapsed = BrowserAIAssistantPreferences.sharedPreferences.sidebarCollapsed;
        _pane = AIAssistantPaneChat;
        _citations = [NSMutableArray array];
        _pendingAttachments = [NSMutableArray array];
        _layerCheckboxes = [NSMutableDictionary dictionary];
        _pageContextExpanded = NO;
        [self buildUI];
        [self applyCollapsedLayoutAnimated:NO];
        MeoTaskUIBridge.sharedBridge.host = self;
        __weak typeof(self) weakSelf = self;
        NSNotificationCenter *nc = NSNotificationCenter.defaultCenter;
        _registryObserver = [nc addObserverForName:AIBridgeRegistryDidChangeNotification
                                             object:nil
                                              queue:NSOperationQueue.mainQueue
                                         usingBlock:^(__unused NSNotification *n) {
            [weakSelf refreshConnectionState];
            [weakSelf reloadUI];
        }];
        _serviceObserver = [nc addObserverForName:AIBridgeServiceStateDidChangeNotification
                                            object:nil
                                             queue:NSOperationQueue.mainQueue
                                        usingBlock:^(__unused NSNotification *n) {
            [weakSelf reloadUI];
        }];
        _storeObserver = [nc addObserverForName:AIAssistantSessionStoreDidChangeNotification
                                          object:nil
                                           queue:NSOperationQueue.mainQueue
                                      usingBlock:^(__unused NSNotification *n) {
            [weakSelf.historyPanel reload];
            [weakSelf reloadUI];
        }];
        _recipeStoreObserver = [nc addObserverForName:AIPageContextRecipeStoreDidChangeNotification
                                                object:nil
                                                 queue:NSOperationQueue.mainQueue
                                            usingBlock:^(__unused NSNotification *n) {
            [weakSelf rebuildRecipeButtons];
        }];
        _skillStoreObserver = [nc addObserverForName:MeoSkillStoreDidChangeNotification
                                               object:nil
                                                queue:NSOperationQueue.mainQueue
                                           usingBlock:^(__unused NSNotification *n) {
            [weakSelf rebuildRecipeButtons];
        }];
        _taskInAppObserver = [nc addObserverForName:MeoTaskInAppNotifyNotification
                                              object:nil
                                               queue:NSOperationQueue.mainQueue
                                          usingBlock:^(NSNotification *n) {
            NSString *title = n.userInfo[MeoTaskInAppNotifyTitleKey] ?: @"";
            NSString *body = n.userInfo[MeoTaskInAppNotifyBodyKey] ?: @"";
            NSString *tip = body.length ? [NSString stringWithFormat:@"%@：%@", title, body] : title;
            [weakSelf setStatusTip:tip.length ? tip : @"计划任务提醒"];
        }];
        [MeoTaskScheduler.sharedScheduler start];
        [MeoTaskNotifier.sharedNotifier requestMacOSAuthorizationIfNeeded];
        [self refreshConnectionState];
    }
    return self;
}

- (void)dealloc {
    [self cancelAutoReconnectCountdown];
    NSNotificationCenter *nc = NSNotificationCenter.defaultCenter;
    if (self.registryObserver) [nc removeObserver:self.registryObserver];
    if (self.serviceObserver) [nc removeObserver:self.serviceObserver];
    if (self.storeObserver) [nc removeObserver:self.storeObserver];
    if (self.recipeStoreObserver) [nc removeObserver:self.recipeStoreObserver];
    if (self.skillStoreObserver) [nc removeObserver:self.skillStoreObserver];
    if (self.taskInAppObserver) [nc removeObserver:self.taskInAppObserver];
}

#pragma mark - Symbols / rail buttons

- (NSImage *)symbolNamed:(NSString *)name {
    if (@available(macOS 11.0, *)) {
        NSImageSymbolConfiguration *cfg =
            [NSImageSymbolConfiguration configurationWithPointSize:14
                                                            weight:NSFontWeightMedium
                                                             scale:NSImageSymbolScaleMedium];
        NSImage *img = [NSImage imageWithSystemSymbolName:name accessibilityDescription:nil];
        return [img imageWithSymbolConfiguration:cfg] ?: img;
    }
    return nil;
}

- (NSButton *)composerIconButtonSymbol:(NSString *)symbol
                              fallback:(NSString *)fallback
                               tooltip:(NSString *)tip
                                action:(SEL)action {
    NSImage *img = [self symbolNamed:symbol];
    NSButton *b = img
        ? [NSButton buttonWithImage:img target:self action:action]
        : [NSButton buttonWithTitle:(fallback.length ? fallback : @"·") target:self action:action];
    b.translatesAutoresizingMaskIntoConstraints = NO;
    b.bezelStyle = NSBezelStyleInline;
    b.bordered = NO;
    b.imagePosition = img ? NSImageOnly : NSImageOverlaps;
    b.imageScaling = NSImageScaleProportionallyDown;
    b.toolTip = tip;
    if (@available(macOS 10.14, *)) {
        b.contentTintColor = NSColor.secondaryLabelColor;
    }
    [b.widthAnchor constraintEqualToConstant:24].active = YES;
    [b.heightAnchor constraintEqualToConstant:24].active = YES;
    return b;
}

- (void)applySendStopButtonAppearance {
    BOOL stop = self.inFlight;
    NSString *symbol = stop ? @"stop.fill" : @"arrow.up.circle.fill";
    NSString *fallback = stop ? @"■" : @"↑";
    NSString *tip = stop ? @"停止" : @"发送";
    NSImage *img = [self symbolNamed:symbol];
    if (img) {
        self.sendButton.image = img;
        self.sendButton.title = @"";
        self.sendButton.imagePosition = NSImageOnly;
    } else {
        self.sendButton.image = nil;
        self.sendButton.title = fallback;
        self.sendButton.imagePosition = NSImageOverlaps;
    }
    self.sendButton.toolTip = tip;
    if (@available(macOS 10.14, *)) {
        self.sendButton.contentTintColor = stop
            ? NSColor.systemOrangeColor
            : NSColor.controlAccentColor;
    }
}

- (void)updateComposerHeight {
    CGFloat h = kComposerToolbarHeight + kComposerTextAreaHeight
        + self.citationHeightConstraint.constant
        + self.attachChipHeightConstraint.constant;
    self.inputBoxHeightConstraint.constant = MAX(h, kComposerToolbarHeight + kComposerTextAreaHeight);
}

- (NSButton *)railButtonSymbol:(NSString *)symbol
                       tooltip:(NSString *)tip
                        action:(SEL)action
                     enabled:(BOOL)enabled {
    NSImage *img = [self symbolNamed:symbol];
    NSButton *b = img ? [NSButton buttonWithImage:img target:self action:action]
                      : [NSButton buttonWithTitle:@"·" target:self action:action];
    b.translatesAutoresizingMaskIntoConstraints = NO;
    b.bezelStyle = NSBezelStyleInline;
    b.bordered = NO;
    b.imagePosition = NSImageOnly;
    b.imageScaling = NSImageScaleProportionallyDown;
    b.toolTip = tip;
    b.enabled = enabled;
    if (@available(macOS 10.14, *)) {
        b.contentTintColor = enabled ? NSColor.secondaryLabelColor : NSColor.tertiaryLabelColor;
    }
    [NSLayoutConstraint activateConstraints:@[
        [b.widthAnchor constraintEqualToConstant:kRailButtonSize],
        [b.heightAnchor constraintEqualToConstant:kRailButtonSize],
    ]];
    return b;
}

#pragma mark - UI

- (void)buildUI {
    NSView *root = [[NSView alloc] initWithFrame:NSZeroRect];
    root.translatesAutoresizingMaskIntoConstraints = NO;
    root.wantsLayer = YES;
    root.clipsToBounds = YES;
    root.hidden = YES;
    root.layer.backgroundColor = NSColor.windowBackgroundColor.CGColor;
    self.widthConstraint = [root.widthAnchor constraintEqualToConstant:0];
    self.widthConstraint.active = YES;

    __weak typeof(self) weakSelf = self;
    BrowserAIAssistantResizeView *handle = [[BrowserAIAssistantResizeView alloc] initWithFrame:NSZeroRect];
    handle.translatesAutoresizingMaskIntoConstraints = NO;
    handle.onDragBegan = ^{
        weakSelf.dragStartWidth = weakSelf.currentWidth;
        weakSelf.isResizingWidth = YES;
    };
    handle.onDragToOffset = ^(CGFloat delta) {
        [weakSelf applyWidth:weakSelf.dragStartWidth - delta];
    };
    handle.onDragEnded = ^{
        weakSelf.isResizingWidth = NO;
        [weakSelf persistWidth];
        [weakSelf reloadCitationChips];
    };
    self.resizeHandle = handle;

    NSView *edgeSeparator = [[NSView alloc] initWithFrame:NSZeroRect];
    edgeSeparator.translatesAutoresizingMaskIntoConstraints = NO;
    edgeSeparator.wantsLayer = YES;
    edgeSeparator.layer.backgroundColor = NSColor.separatorColor.CGColor;

    self.topEdgeSeparator = [[NSView alloc] initWithFrame:NSZeroRect];
    self.topEdgeSeparator.translatesAutoresizingMaskIntoConstraints = NO;
    self.topEdgeSeparator.wantsLayer = YES;
    self.topEdgeSeparator.layer.backgroundColor = NSColor.separatorColor.CGColor;

    self.leftRail = [self buildLeftRail];
    self.mainColumn = [self buildMainColumn];

    self.railSeparator = [[NSView alloc] initWithFrame:NSZeroRect];
    self.railSeparator.translatesAutoresizingMaskIntoConstraints = NO;
    self.railSeparator.wantsLayer = YES;
    self.railSeparator.layer.backgroundColor = NSColor.separatorColor.CGColor;

    for (NSView *v in @[handle, edgeSeparator, self.leftRail, self.railSeparator, self.mainColumn, self.topEdgeSeparator]) {
        [root addSubview:v];
    }

    [NSLayoutConstraint activateConstraints:@[
        [handle.topAnchor constraintEqualToAnchor:root.topAnchor],
        [handle.bottomAnchor constraintEqualToAnchor:root.bottomAnchor],
        [handle.leadingAnchor constraintEqualToAnchor:root.leadingAnchor],
        [handle.widthAnchor constraintEqualToConstant:kRailLeadingInset],
        [edgeSeparator.topAnchor constraintEqualToAnchor:root.topAnchor],
        [edgeSeparator.bottomAnchor constraintEqualToAnchor:root.bottomAnchor],
        [edgeSeparator.leadingAnchor constraintEqualToAnchor:root.leadingAnchor],
        [edgeSeparator.widthAnchor constraintEqualToConstant:1],

        [self.topEdgeSeparator.topAnchor constraintEqualToAnchor:root.topAnchor],
        [self.topEdgeSeparator.leadingAnchor constraintEqualToAnchor:root.leadingAnchor],
        [self.topEdgeSeparator.trailingAnchor constraintEqualToAnchor:root.trailingAnchor],
        [self.topEdgeSeparator.heightAnchor constraintEqualToConstant:1],

        [self.leftRail.topAnchor constraintEqualToAnchor:root.topAnchor],
        [self.leftRail.bottomAnchor constraintEqualToAnchor:root.bottomAnchor],
        [self.leftRail.leadingAnchor constraintEqualToAnchor:root.leadingAnchor constant:kRailLeadingInset],
        [self.leftRail.widthAnchor constraintEqualToConstant:kRailWidth],

        // 竖分割线顶满上下，与顶部边线相交
        [self.railSeparator.topAnchor constraintEqualToAnchor:root.topAnchor],
        [self.railSeparator.bottomAnchor constraintEqualToAnchor:root.bottomAnchor],
        [self.railSeparator.leadingAnchor constraintEqualToAnchor:self.leftRail.trailingAnchor],
        [self.railSeparator.widthAnchor constraintEqualToConstant:1],

        [self.mainColumn.topAnchor constraintEqualToAnchor:root.topAnchor],
        [self.mainColumn.bottomAnchor constraintEqualToAnchor:root.bottomAnchor],
    ]];

    // 展开：主栏撑满；折叠：主栏宽归零并让竖条贴右，避免 intrinsic 把工具条挤扁/挡点击
    self.mainColumnLeadingConstraint =
        [self.mainColumn.leadingAnchor constraintEqualToAnchor:self.railSeparator.trailingAnchor];
    self.mainColumnTrailingConstraint =
        [self.mainColumn.trailingAnchor constraintEqualToAnchor:root.trailingAnchor];
    self.collapsedMainColumnWidthConstraint =
        [self.mainColumn.widthAnchor constraintEqualToConstant:0];
    self.collapsedRailTrailingConstraint =
        [self.leftRail.trailingAnchor constraintEqualToAnchor:root.trailingAnchor];
    self.mainColumnLeadingConstraint.active = YES;
    self.mainColumnTrailingConstraint.active = YES;
    self.collapsedMainColumnWidthConstraint.active = NO;
    self.collapsedRailTrailingConstraint.active = NO;

    self.view = root;
    [self showPane:AIAssistantPaneChat];
    [self reloadUI];
}

- (NSView *)buildLeftRail {
    NSView *rail = [[NSView alloc] initWithFrame:NSZeroRect];
    rail.translatesAutoresizingMaskIntoConstraints = NO;
    if (@available(macOS 10.14, *)) {
        rail.wantsLayer = YES;
        rail.layer.backgroundColor = NSColor.controlBackgroundColor.CGColor;
    }

    self.collapseButton = [self railButtonSymbol:@"sidebar.trailing"
                                          tooltip:@"折叠面板"
                                           action:@selector(collapseClicked:)
                                          enabled:YES];
    self.plusButton = [self railButtonSymbol:@"plus"
                                     tooltip:@"新建会话"
                                      action:@selector(newClicked:)
                                     enabled:YES];
    self.historyButton = [self railButtonSymbol:@"clock"
                                         tooltip:@"会话历史"
                                          action:@selector(historyClicked:)
                                         enabled:YES];
    self.skillsButton = [self railButtonSymbol:@"wand.and.stars"
                                        tooltip:@"技能"
                                         action:@selector(skillsClicked:)
                                        enabled:YES];
    self.pluginsButton = [self railButtonSymbol:@"puzzlepiece.extension"
                                         tooltip:@"插件（即将推出）"
                                          action:@selector(placeholderClicked:)
                                         enabled:YES];
    self.tasksButton = [self railButtonSymbol:@"checklist"
                                       tooltip:@"计划任务"
                                        action:@selector(tasksClicked:)
                                       enabled:YES];
    self.displayButton = [self railButtonSymbol:@"rectangle.split.3x3"
                                         tooltip:@"大屏（即将推出）"
                                          action:@selector(placeholderClicked:)
                                         enabled:YES];
    self.bridgeRailButton = [self railButtonSymbol:@"arrow.left.arrow.right.circle"
                                            tooltip:@"AI Bridge 设置"
                                             action:@selector(openBridgeClicked:)
                                            enabled:YES];
    self.settingsButton = [self railButtonSymbol:@"gearshape"
                                          tooltip:@"设置（即将推出）"
                                           action:@selector(placeholderClicked:)
                                          enabled:YES];

    NSStackView *top = [NSStackView stackViewWithViews:@[
        self.collapseButton, self.plusButton, self.historyButton, self.skillsButton,
        self.pluginsButton, self.tasksButton, self.displayButton
    ]];
    top.translatesAutoresizingMaskIntoConstraints = NO;
    top.orientation = NSUserInterfaceLayoutOrientationVertical;
    top.spacing = 4;
    top.alignment = NSLayoutAttributeCenterX;

    NSStackView *bottom = [NSStackView stackViewWithViews:@[ self.bridgeRailButton, self.settingsButton ]];
    bottom.translatesAutoresizingMaskIntoConstraints = NO;
    bottom.orientation = NSUserInterfaceLayoutOrientationVertical;
    bottom.spacing = 4;
    bottom.alignment = NSLayoutAttributeCenterX;

    [rail addSubview:top];
    [rail addSubview:bottom];
    [NSLayoutConstraint activateConstraints:@[
        [top.topAnchor constraintEqualToAnchor:rail.topAnchor constant:10],
        [top.centerXAnchor constraintEqualToAnchor:rail.centerXAnchor],
        [bottom.bottomAnchor constraintEqualToAnchor:rail.bottomAnchor constant:-12],
        [bottom.centerXAnchor constraintEqualToAnchor:rail.centerXAnchor],
    ]];
    return rail;
}

- (void)buildHeaderStatusControls {
    self.statusDot = [[NSView alloc] initWithFrame:NSZeroRect];
    self.statusDot.translatesAutoresizingMaskIntoConstraints = NO;
    self.statusDot.wantsLayer = YES;
    self.statusDot.layer.cornerRadius = 3.5;
    self.statusDot.layer.backgroundColor = NSColor.systemGrayColor.CGColor;
    [NSLayoutConstraint activateConstraints:@[
        [self.statusDot.widthAnchor constraintEqualToConstant:7],
        [self.statusDot.heightAnchor constraintEqualToConstant:7],
    ]];

    self.connectionStatusButton = [NSButton buttonWithTitle:@"未连接"
                                                     target:self
                                                     action:@selector(connectClicked:)];
    self.connectionStatusButton.translatesAutoresizingMaskIntoConstraints = NO;
    self.connectionStatusButton.bezelStyle = NSBezelStyleRounded;
    self.connectionStatusButton.controlSize = NSControlSizeMini;
    self.connectionStatusButton.font = [NSFont systemFontOfSize:11 weight:NSFontWeightMedium];
    self.connectionStatusButton.toolTip = @"点击连接 AI 网页";
    [self.connectionStatusButton setContentCompressionResistancePriority:NSLayoutPriorityDefaultLow
                                                          forOrientation:NSLayoutConstraintOrientationHorizontal];
    [self.connectionStatusButton setContentHuggingPriority:NSLayoutPriorityDefaultLow
                                            forOrientation:NSLayoutConstraintOrientationHorizontal];

    self.focusTabButton = [NSButton buttonWithTitle:@"显示" target:self action:@selector(focusTabClicked:)];
    self.focusTabButton.translatesAutoresizingMaskIntoConstraints = NO;
    self.focusTabButton.bezelStyle = NSBezelStyleRounded;
    self.focusTabButton.controlSize = NSControlSizeMini;
    self.focusTabButton.font = [NSFont systemFontOfSize:11];
    self.focusTabButton.toolTip = @"显示已绑定的 AI 网页标签";
    self.focusTabButton.hidden = YES;

    self.autoConnectCheckbox = [NSButton checkboxWithTitle:@"自动连接"
                                                    target:self
                                                    action:@selector(autoConnectToggled:)];
    self.autoConnectCheckbox.translatesAutoresizingMaskIntoConstraints = NO;
    self.autoConnectCheckbox.controlSize = NSControlSizeMini;
    self.autoConnectCheckbox.font = [NSFont systemFontOfSize:11];
    self.autoConnectCheckbox.toolTip = @"打开 AI 助手时自动连接；AI 网页关闭后 5 秒自动重连";
    self.autoConnectCheckbox.state = BrowserAIAssistantPreferences.sharedPreferences.autoConnect
        ? NSControlStateValueOn : NSControlStateValueOff;
    [self.autoConnectCheckbox setContentHuggingPriority:NSLayoutPriorityRequired
                                         forOrientation:NSLayoutConstraintOrientationHorizontal];

    self.statusRow = [NSStackView stackViewWithViews:@[
        self.statusDot, self.connectionStatusButton, self.focusTabButton, self.autoConnectCheckbox
    ]];
    self.statusRow.translatesAutoresizingMaskIntoConstraints = NO;
    self.statusRow.orientation = NSUserInterfaceLayoutOrientationHorizontal;
    self.statusRow.alignment = NSLayoutAttributeCenterY;
    self.statusRow.spacing = 6;
    self.statusRow.edgeInsets = NSEdgeInsetsMake(0, 0, 0, 0);
    [self.statusRow setCustomSpacing:8 afterView:self.connectionStatusButton];
    [self.statusRow setCustomSpacing:4 afterView:self.focusTabButton];
    [self.statusRow setContentCompressionResistancePriority:NSLayoutPriorityDefaultLow
                                             forOrientation:NSLayoutConstraintOrientationHorizontal];

    self.moreButton = [NSButton buttonWithTitle:@"⋯" target:self action:@selector(moreClicked:)];
    self.moreButton.translatesAutoresizingMaskIntoConstraints = NO;
    self.moreButton.bezelStyle = NSBezelStyleInline;
    self.moreButton.bordered = NO;
    self.moreButton.toolTip = @"更多";
    [self.moreButton setContentHuggingPriority:NSLayoutPriorityRequired
                                forOrientation:NSLayoutConstraintOrientationHorizontal];
}

- (NSView *)buildMainColumn {
    NSView *col = [[NSView alloc] initWithFrame:NSZeroRect];
    col.translatesAutoresizingMaskIntoConstraints = NO;

    NSView *headerBar = [[NSView alloc] initWithFrame:NSZeroRect];
    headerBar.translatesAutoresizingMaskIntoConstraints = NO;

    self.titleLabel = [NSTextField labelWithString:@"AI 助手"];
    self.titleLabel.translatesAutoresizingMaskIntoConstraints = NO;
    self.titleLabel.font = [NSFont systemFontOfSize:14 weight:NSFontWeightSemibold];
    self.titleLabel.lineBreakMode = NSLineBreakByTruncatingTail;
    self.titleLabel.editable = YES;
    self.titleLabel.selectable = YES;
    self.titleLabel.bezeled = NO;
    self.titleLabel.drawsBackground = NO;
    self.titleLabel.delegate = self;
    [self.titleLabel setContentHuggingPriority:NSLayoutPriorityDefaultHigh
                                forOrientation:NSLayoutConstraintOrientationHorizontal];
    [self.titleLabel setContentCompressionResistancePriority:NSLayoutPriorityDefaultHigh
                                              forOrientation:NSLayoutConstraintOrientationHorizontal];

    [self buildHeaderStatusControls];

    self.closeBtn = [self composerIconButtonSymbol:@"xmark"
                                          fallback:@"✕"
                                           tooltip:@"关闭侧栏"
                                            action:@selector(closeClicked:)];
    if (@available(macOS 10.14, *)) {
        self.closeBtn.contentTintColor = NSColor.secondaryLabelColor;
    }

    self.headerBottomSeparator = [[NSView alloc] initWithFrame:NSZeroRect];
    self.headerBottomSeparator.translatesAutoresizingMaskIntoConstraints = NO;
    self.headerBottomSeparator.wantsLayer = YES;
    self.headerBottomSeparator.layer.backgroundColor = NSColor.separatorColor.CGColor;

    for (NSView *v in @[self.titleLabel, self.statusRow, self.moreButton, self.closeBtn, self.headerBottomSeparator]) {
        [headerBar addSubview:v];
    }

    self.chatPane = [self buildChatPane];
    self.createSessionPane = [self buildCreateSessionPane];

    for (NSView *v in @[headerBar, self.chatPane, self.createSessionPane]) {
        [col addSubview:v];
    }

    [NSLayoutConstraint activateConstraints:@[
        [headerBar.topAnchor constraintEqualToAnchor:col.topAnchor],
        [headerBar.leadingAnchor constraintEqualToAnchor:col.leadingAnchor],
        [headerBar.trailingAnchor constraintEqualToAnchor:col.trailingAnchor],
        [headerBar.heightAnchor constraintEqualToConstant:44],

        [self.titleLabel.leadingAnchor constraintEqualToAnchor:headerBar.leadingAnchor constant:12],
        [self.titleLabel.centerYAnchor constraintEqualToAnchor:headerBar.centerYAnchor],

        [self.statusRow.leadingAnchor constraintEqualToAnchor:self.titleLabel.trailingAnchor constant:10],
        [self.statusRow.centerYAnchor constraintEqualToAnchor:headerBar.centerYAnchor],
        [self.statusRow.trailingAnchor constraintLessThanOrEqualToAnchor:self.moreButton.leadingAnchor constant:-6],
        [self.statusRow.heightAnchor constraintEqualToConstant:22],

        [self.closeBtn.centerYAnchor constraintEqualToAnchor:headerBar.centerYAnchor],
        [self.closeBtn.trailingAnchor constraintEqualToAnchor:headerBar.trailingAnchor constant:-10],

        [self.moreButton.centerYAnchor constraintEqualToAnchor:headerBar.centerYAnchor],
        [self.moreButton.trailingAnchor constraintEqualToAnchor:self.closeBtn.leadingAnchor constant:-2],

        [self.headerBottomSeparator.leadingAnchor constraintEqualToAnchor:headerBar.leadingAnchor],
        [self.headerBottomSeparator.trailingAnchor constraintEqualToAnchor:headerBar.trailingAnchor],
        [self.headerBottomSeparator.bottomAnchor constraintEqualToAnchor:headerBar.bottomAnchor],
        [self.headerBottomSeparator.heightAnchor constraintEqualToConstant:1],

        [self.chatPane.topAnchor constraintEqualToAnchor:headerBar.bottomAnchor],
        [self.chatPane.leadingAnchor constraintEqualToAnchor:col.leadingAnchor],
        [self.chatPane.trailingAnchor constraintEqualToAnchor:col.trailingAnchor],
        [self.chatPane.bottomAnchor constraintEqualToAnchor:col.bottomAnchor],

        [self.createSessionPane.topAnchor constraintEqualToAnchor:self.chatPane.topAnchor],
        [self.createSessionPane.leadingAnchor constraintEqualToAnchor:self.chatPane.leadingAnchor],
        [self.createSessionPane.trailingAnchor constraintEqualToAnchor:self.chatPane.trailingAnchor],
        [self.createSessionPane.bottomAnchor constraintEqualToAnchor:self.chatPane.bottomAnchor],
    ]];
    return col;
}

- (NSView *)buildChatPane {
    NSView *pane = [[NSView alloc] initWithFrame:NSZeroRect];
    pane.translatesAutoresizingMaskIntoConstraints = NO;

    self.chatPanel = [[BrowserAIAssistantChatPanel alloc] initWithFrame:NSZeroRect];
    self.chatPanel.translatesAutoresizingMaskIntoConstraints = NO;

    self.recipeButtonStack = [[AIAssistantRecipeFlowView alloc] initWithFrame:NSZeroRect];
    [self rebuildRecipeButtons];

    self.pageContextToggleButton = [NSButton buttonWithTitle:@"▸ 当前网页"
                                                      target:self
                                                      action:@selector(pageContextToggleClicked:)];
    self.pageContextToggleButton.translatesAutoresizingMaskIntoConstraints = NO;
    self.pageContextToggleButton.bezelStyle = NSBezelStyleInline;
    self.pageContextToggleButton.bordered = NO;
    self.pageContextToggleButton.font = [NSFont systemFontOfSize:11];
    self.pageContextToggleButton.alignment = NSTextAlignmentLeft;
    self.pageContextToggleButton.lineBreakMode = NSLineBreakByTruncatingTail;
    self.pageContextToggleButton.toolTip = @"展开资源盘，勾选要引用的层";
    [self.pageContextToggleButton setContentCompressionResistancePriority:NSLayoutPriorityDefaultLow
                                                           forOrientation:NSLayoutConstraintOrientationHorizontal];

    self.pageContextAutoRecaptureCheckbox =
        [NSButton checkboxWithTitle:@"自动重采"
                             target:self
                             action:@selector(pageContextAutoRecaptureToggled:)];
    self.pageContextAutoRecaptureCheckbox.translatesAutoresizingMaskIntoConstraints = NO;
    self.pageContextAutoRecaptureCheckbox.controlSize = NSControlSizeMini;
    self.pageContextAutoRecaptureCheckbox.font = [NSFont systemFontOfSize:10];
    self.pageContextAutoRecaptureCheckbox.toolTip = @"切换标签页后自动重新采集当前网页上下文";
    self.pageContextAutoRecaptureCheckbox.state =
        BrowserAIAssistantPreferences.sharedPreferences.pageContextAutoRecapture
            ? NSControlStateValueOn : NSControlStateValueOff;

    self.pageContextRecaptureButton = [NSButton buttonWithTitle:@"重采"
                                                         target:self
                                                         action:@selector(pageContextRecaptureClicked:)];
    self.pageContextRecaptureButton.translatesAutoresizingMaskIntoConstraints = NO;
    self.pageContextRecaptureButton.bezelStyle = NSBezelStyleRounded;
    self.pageContextRecaptureButton.controlSize = NSControlSizeMini;
    self.pageContextRecaptureButton.toolTip = @"重新采集当前标签页";
    if (@available(macOS 11.0, *)) {
        self.pageContextRecaptureButton.bezelColor = NSColor.systemBlueColor;
    }

    self.pageContextPanel = [[NSView alloc] initWithFrame:NSZeroRect];
    self.pageContextPanel.translatesAutoresizingMaskIntoConstraints = NO;
    self.pageContextPanel.hidden = YES;
    self.pageContextPanelHeightConstraint = [self.pageContextPanel.heightAnchor constraintEqualToConstant:0];

    self.layerCheckboxStack = [NSStackView stackViewWithViews:@[]];
    self.layerCheckboxStack.translatesAutoresizingMaskIntoConstraints = NO;
    self.layerCheckboxStack.orientation = NSUserInterfaceLayoutOrientationVertical;
    self.layerCheckboxStack.spacing = 2;
    self.layerCheckboxStack.alignment = NSLayoutAttributeLeading;
    [self.pageContextPanel addSubview:self.layerCheckboxStack];

    NSStackView *layerActions = [NSStackView stackViewWithViews:@[]];
    layerActions.translatesAutoresizingMaskIntoConstraints = NO;
    layerActions.orientation = NSUserInterfaceLayoutOrientationHorizontal;
    layerActions.spacing = 6;
    NSButton *onlyArticle = [NSButton buttonWithTitle:@"仅正文" target:self action:@selector(pageContextOnlyArticleClicked:)];
    onlyArticle.bezelStyle = NSBezelStyleRounded;
    onlyArticle.controlSize = NSControlSizeMini;
    NSButton *attachAll = [NSButton buttonWithTitle:@"全部引用…" target:self action:@selector(pageContextAttachAllClicked:)];
    attachAll.bezelStyle = NSBezelStyleRounded;
    attachAll.controlSize = NSControlSizeMini;
    [layerActions addArrangedSubview:onlyArticle];
    [layerActions addArrangedSubview:attachAll];
    [self.pageContextPanel addSubview:layerActions];

    AIPageContextBundle *nameHelper = [[AIPageContextBundle alloc] init];
    for (NSString *layerId in [AIPageContextBundle allLayerIds]) {
        NSButton *cb = [NSButton checkboxWithTitle:[nameHelper displayNameForLayer:layerId]
                                            target:self
                                            action:@selector(pageContextLayerToggled:)];
        cb.translatesAutoresizingMaskIntoConstraints = NO;
        cb.identifier = layerId;
        cb.font = [NSFont systemFontOfSize:11];
        cb.controlSize = NSControlSizeSmall;
        self.layerCheckboxes[layerId] = cb;
        [self.layerCheckboxStack addArrangedSubview:cb];
    }

    NSTextField *resCaption = [NSTextField labelWithString:@"资源"];
    resCaption.translatesAutoresizingMaskIntoConstraints = NO;
    resCaption.font = [NSFont systemFontOfSize:10 weight:NSFontWeightSemibold];
    resCaption.textColor = NSColor.secondaryLabelColor;
    [self.pageContextPanel addSubview:resCaption];

    self.resourceScroll = [[NSScrollView alloc] initWithFrame:NSZeroRect];
    self.resourceScroll.translatesAutoresizingMaskIntoConstraints = NO;
    self.resourceScroll.hasVerticalScroller = YES;
    self.resourceScroll.autohidesScrollers = YES;
    self.resourceScroll.borderType = NSNoBorder;
    self.resourceScroll.drawsBackground = NO;
    self.resourceStack = [NSStackView stackViewWithViews:@[]];
    self.resourceStack.translatesAutoresizingMaskIntoConstraints = NO;
    self.resourceStack.orientation = NSUserInterfaceLayoutOrientationVertical;
    self.resourceStack.spacing = 2;
    self.resourceStack.alignment = NSLayoutAttributeLeading;
    self.resourceScroll.documentView = self.resourceStack;
    [self.pageContextPanel addSubview:self.resourceScroll];

    [NSLayoutConstraint activateConstraints:@[
        [self.layerCheckboxStack.topAnchor constraintEqualToAnchor:self.pageContextPanel.topAnchor],
        [self.layerCheckboxStack.leadingAnchor constraintEqualToAnchor:self.pageContextPanel.leadingAnchor],
        [self.layerCheckboxStack.trailingAnchor constraintEqualToAnchor:self.pageContextPanel.trailingAnchor],
        [layerActions.topAnchor constraintEqualToAnchor:self.layerCheckboxStack.bottomAnchor constant:2],
        [layerActions.leadingAnchor constraintEqualToAnchor:self.pageContextPanel.leadingAnchor],
        [resCaption.topAnchor constraintEqualToAnchor:layerActions.bottomAnchor constant:4],
        [resCaption.leadingAnchor constraintEqualToAnchor:self.pageContextPanel.leadingAnchor],
        [self.resourceScroll.topAnchor constraintEqualToAnchor:resCaption.bottomAnchor constant:2],
        [self.resourceScroll.leadingAnchor constraintEqualToAnchor:self.pageContextPanel.leadingAnchor],
        [self.resourceScroll.trailingAnchor constraintEqualToAnchor:self.pageContextPanel.trailingAnchor],
        [self.resourceScroll.bottomAnchor constraintEqualToAnchor:self.pageContextPanel.bottomAnchor],
        [self.resourceStack.topAnchor constraintEqualToAnchor:self.resourceScroll.contentView.topAnchor],
        [self.resourceStack.leadingAnchor constraintEqualToAnchor:self.resourceScroll.contentView.leadingAnchor],
        [self.resourceStack.widthAnchor constraintEqualToAnchor:self.resourceScroll.contentView.widthAnchor],
    ]];

    NSBox *inputBox = [[NSBox alloc] initWithFrame:NSZeroRect];
    inputBox.translatesAutoresizingMaskIntoConstraints = NO;
    inputBox.titlePosition = NSNoTitle;
    inputBox.boxType = NSBoxCustom;
    inputBox.borderWidth = 1.0;
    inputBox.cornerRadius = kInputCornerRadius;
    inputBox.contentViewMargins = NSZeroSize;
    inputBox.fillColor = NSColor.textBackgroundColor;
    if (@available(macOS 10.14, *)) {
        inputBox.borderColor = [NSColor colorWithName:nil dynamicProvider:^NSColor *(NSAppearance *appearance) {
            NSAppearanceName matched =
                [appearance bestMatchFromAppearancesWithNames:@[NSAppearanceNameAqua, NSAppearanceNameDarkAqua]];
            if ([matched isEqualToString:NSAppearanceNameDarkAqua]) {
                return [NSColor colorWithCalibratedWhite:1.0 alpha:0.28];
            }
            return [NSColor colorWithCalibratedWhite:0.0 alpha:0.20];
        }];
    } else {
        inputBox.borderColor = [NSColor colorWithCalibratedWhite:0.0 alpha:0.22];
    }

    AIAssistantComposerDropView *drop = [[AIAssistantComposerDropView alloc] initWithFrame:NSZeroRect];
    drop.translatesAutoresizingMaskIntoConstraints = NO;
    __weak typeof(self) weakSelf = self;
    drop.canAcceptURLs = ^BOOL(NSArray<NSURL *> *urls) {
        return [weakSelf attachmentsSupportedForCurrentSession] && urls.count > 0;
    };
    drop.onDropURLs = ^(NSArray<NSURL *> *urls) {
        [weakSelf addAttachmentURLs:urls];
    };

    self.citationScroll = [[NSScrollView alloc] initWithFrame:NSZeroRect];
    self.citationScroll.translatesAutoresizingMaskIntoConstraints = NO;
    self.citationScroll.hasHorizontalScroller = NO;
    self.citationScroll.hasVerticalScroller = YES;
    self.citationScroll.autohidesScrollers = YES;
    self.citationScroll.borderType = NSNoBorder;
    self.citationScroll.drawsBackground = NO;
    self.citationScroll.horizontalScrollElasticity = NSScrollElasticityNone;
    self.citationScroll.hidden = YES;

    self.citationStack = [NSStackView stackViewWithViews:@[]];
    self.citationStack.translatesAutoresizingMaskIntoConstraints = NO;
    self.citationStack.orientation = NSUserInterfaceLayoutOrientationVertical;
    self.citationStack.alignment = NSLayoutAttributeLeading;
    self.citationStack.spacing = kCitationChipSpacing;
    self.citationStack.edgeInsets = NSEdgeInsetsMake(4, 8, 0, 8);
    self.citationScroll.documentView = self.citationStack;
    self.citationHeightConstraint = [self.citationScroll.heightAnchor constraintEqualToConstant:0];

    NSScrollView *attachChipScroll = [[NSScrollView alloc] initWithFrame:NSZeroRect];
    attachChipScroll.translatesAutoresizingMaskIntoConstraints = NO;
    attachChipScroll.hasHorizontalScroller = YES;
    attachChipScroll.hasVerticalScroller = NO;
    attachChipScroll.autohidesScrollers = YES;
    attachChipScroll.borderType = NSNoBorder;
    attachChipScroll.drawsBackground = NO;
    attachChipScroll.hidden = YES;
    NSStackView *attachChipStack = [NSStackView stackViewWithViews:@[]];
    attachChipStack.translatesAutoresizingMaskIntoConstraints = NO;
    attachChipStack.orientation = NSUserInterfaceLayoutOrientationHorizontal;
    attachChipStack.alignment = NSLayoutAttributeCenterY;
    attachChipStack.spacing = 6;
    attachChipStack.edgeInsets = NSEdgeInsetsMake(4, 8, 0, 8);
    attachChipScroll.documentView = attachChipStack;
    self.attachChipHeightConstraint = [attachChipScroll.heightAnchor constraintEqualToConstant:0];
    [attachChipStack.heightAnchor constraintEqualToConstant:24].active = YES;

    NSScrollView *inputScroll = [[NSScrollView alloc] initWithFrame:NSZeroRect];
    inputScroll.translatesAutoresizingMaskIntoConstraints = NO;
    inputScroll.hasVerticalScroller = YES;
    inputScroll.autohidesScrollers = YES;
    inputScroll.borderType = NSNoBorder;
    inputScroll.drawsBackground = NO;
    AIAssistantComposerTextView *input = [AIAssistantComposerTextView standardTextView];
    input.font = [NSFont systemFontOfSize:12];
    input.delegate = self;
    input.drawsBackground = NO;
    input.textContainerInset = NSMakeSize(8, 6);
    input.canAcceptFileURLs = ^BOOL(NSArray<NSURL *> *urls) {
        return [weakSelf attachmentsSupportedForCurrentSession] && urls.count > 0;
    };
    input.onDropFileURLs = ^(NSArray<NSURL *> *urls) {
        [weakSelf addAttachmentURLs:urls];
    };
    input.tryPasteAttachment = ^BOOL{
        return [weakSelf tryPasteImageAsAttachment];
    };
    inputScroll.documentView = input;

    self.attachButton = [self composerIconButtonSymbol:@"paperclip"
                                              fallback:@"📎"
                                               tooltip:@"添加本地附件（DeepSeek）"
                                                action:@selector(attachClicked:)];
    self.sendButton = [self composerIconButtonSymbol:@"arrow.up.circle.fill"
                                            fallback:@"↑"
                                             tooltip:@"发送"
                                              action:@selector(sendOrStopClicked:)];
    [self applySendStopButtonAppearance];

    [inputBox.contentView addSubview:drop];
    [drop addSubview:self.citationScroll];
    [drop addSubview:attachChipScroll];
    [drop addSubview:inputScroll];
    [drop addSubview:self.attachButton];
    [drop addSubview:self.sendButton];
    [NSLayoutConstraint activateConstraints:@[
        [drop.topAnchor constraintEqualToAnchor:inputBox.contentView.topAnchor],
        [drop.leadingAnchor constraintEqualToAnchor:inputBox.contentView.leadingAnchor],
        [drop.trailingAnchor constraintEqualToAnchor:inputBox.contentView.trailingAnchor],
        [drop.bottomAnchor constraintEqualToAnchor:inputBox.contentView.bottomAnchor],

        [self.citationScroll.topAnchor constraintEqualToAnchor:drop.topAnchor],
        [self.citationScroll.leadingAnchor constraintEqualToAnchor:drop.leadingAnchor],
        [self.citationScroll.trailingAnchor constraintEqualToAnchor:drop.trailingAnchor],
        self.citationHeightConstraint,

        [self.citationStack.topAnchor constraintEqualToAnchor:self.citationScroll.contentView.topAnchor],
        [self.citationStack.leadingAnchor constraintEqualToAnchor:self.citationScroll.contentView.leadingAnchor],
        [self.citationStack.widthAnchor constraintEqualToAnchor:self.citationScroll.contentView.widthAnchor],

        [attachChipScroll.topAnchor constraintEqualToAnchor:self.citationScroll.bottomAnchor],
        [attachChipScroll.leadingAnchor constraintEqualToAnchor:drop.leadingAnchor],
        [attachChipScroll.trailingAnchor constraintEqualToAnchor:drop.trailingAnchor],
        self.attachChipHeightConstraint,

        [inputScroll.topAnchor constraintEqualToAnchor:attachChipScroll.bottomAnchor],
        [inputScroll.leadingAnchor constraintEqualToAnchor:drop.leadingAnchor],
        [inputScroll.trailingAnchor constraintEqualToAnchor:drop.trailingAnchor],
        [inputScroll.bottomAnchor constraintEqualToAnchor:self.attachButton.topAnchor constant:-2],
        [inputScroll.heightAnchor constraintGreaterThanOrEqualToConstant:kComposerTextAreaHeight],

        [self.attachButton.leadingAnchor constraintEqualToAnchor:drop.leadingAnchor constant:6],
        [self.attachButton.bottomAnchor constraintEqualToAnchor:drop.bottomAnchor constant:-4],
        [self.attachButton.heightAnchor constraintEqualToConstant:kComposerToolbarHeight - 4],

        [self.sendButton.trailingAnchor constraintEqualToAnchor:drop.trailingAnchor constant:-6],
        [self.sendButton.bottomAnchor constraintEqualToAnchor:drop.bottomAnchor constant:-4],
        [self.sendButton.centerYAnchor constraintEqualToAnchor:self.attachButton.centerYAnchor],
    ]];
    self.inputBox = inputBox;
    self.inputBoxHeightConstraint =
        [inputBox.heightAnchor constraintEqualToConstant:kComposerToolbarHeight + kComposerTextAreaHeight];
    self.composerDropView = drop;
    self.attachChipScroll = attachChipScroll;
    self.attachChipStack = attachChipStack;
    self.inputScroll = inputScroll;
    self.inputView = input;

    for (NSView *v in @[self.chatPanel, self.recipeButtonStack,
                        self.pageContextToggleButton,
                        self.pageContextAutoRecaptureCheckbox, self.pageContextRecaptureButton,
                        self.pageContextPanel, inputBox]) {
        [pane addSubview:v];
    }

    [NSLayoutConstraint activateConstraints:@[
        [self.chatPanel.topAnchor constraintEqualToAnchor:pane.topAnchor constant:8],
        [self.chatPanel.leadingAnchor constraintEqualToAnchor:pane.leadingAnchor constant:12],
        [self.chatPanel.trailingAnchor constraintEqualToAnchor:pane.trailingAnchor constant:-12],
        [self.chatPanel.heightAnchor constraintGreaterThanOrEqualToConstant:120],

        [self.recipeButtonStack.topAnchor constraintEqualToAnchor:self.chatPanel.bottomAnchor constant:6],
        [self.recipeButtonStack.leadingAnchor constraintEqualToAnchor:pane.leadingAnchor constant:12],
        [self.recipeButtonStack.trailingAnchor constraintEqualToAnchor:pane.trailingAnchor constant:-12],

        [self.pageContextToggleButton.topAnchor constraintEqualToAnchor:self.recipeButtonStack.bottomAnchor constant:4],
        [self.pageContextToggleButton.leadingAnchor constraintEqualToAnchor:pane.leadingAnchor constant:12],
        [self.pageContextToggleButton.trailingAnchor constraintLessThanOrEqualToAnchor:self.pageContextAutoRecaptureCheckbox.leadingAnchor constant:-6],

        [self.pageContextAutoRecaptureCheckbox.centerYAnchor constraintEqualToAnchor:self.pageContextToggleButton.centerYAnchor],
        [self.pageContextAutoRecaptureCheckbox.trailingAnchor constraintEqualToAnchor:self.pageContextRecaptureButton.leadingAnchor constant:-6],

        [self.pageContextRecaptureButton.centerYAnchor constraintEqualToAnchor:self.pageContextToggleButton.centerYAnchor],
        [self.pageContextRecaptureButton.trailingAnchor constraintEqualToAnchor:pane.trailingAnchor constant:-12],

        [self.pageContextPanel.topAnchor constraintEqualToAnchor:self.pageContextToggleButton.bottomAnchor constant:2],
        [self.pageContextPanel.leadingAnchor constraintEqualToAnchor:pane.leadingAnchor constant:12],
        [self.pageContextPanel.trailingAnchor constraintEqualToAnchor:pane.trailingAnchor constant:-12],
        self.pageContextPanelHeightConstraint,

        [inputBox.topAnchor constraintEqualToAnchor:self.pageContextPanel.bottomAnchor constant:6],
        [inputBox.leadingAnchor constraintEqualToAnchor:pane.leadingAnchor constant:12],
        [inputBox.trailingAnchor constraintEqualToAnchor:pane.trailingAnchor constant:-12],
        self.inputBoxHeightConstraint,
        [inputBox.bottomAnchor constraintEqualToAnchor:pane.bottomAnchor constant:-14],
    ]];
    return pane;
}

- (NSView *)buildCreateSessionPane {
    NSView *pane = [[NSView alloc] initWithFrame:NSZeroRect];
    pane.translatesAutoresizingMaskIntoConstraints = NO;
    pane.hidden = YES;

    NSTextField *caption = [NSTextField labelWithString:@"选择平台（将自动打开网页并绑定）"];
    caption.translatesAutoresizingMaskIntoConstraints = NO;
    caption.font = [NSFont systemFontOfSize:12 weight:NSFontWeightSemibold];

    self.providerStack = [NSStackView stackViewWithViews:@[]];
    self.providerStack.translatesAutoresizingMaskIntoConstraints = NO;
    self.providerStack.orientation = NSUserInterfaceLayoutOrientationVertical;
    self.providerStack.spacing = 8;
    self.providerStack.alignment = NSLayoutAttributeLeading;

    for (NSDictionary *p in [BrowserAIAssistantPrompts providerCatalog]) {
        NSButton *btn = [NSButton buttonWithTitle:p[@"title"] ?: @""
                                           target:self
                                           action:@selector(providerPicked:)];
        btn.translatesAutoresizingMaskIntoConstraints = NO;
        btn.bezelStyle = NSBezelStyleRounded;
        btn.identifier = p[@"id"];
        [btn.widthAnchor constraintEqualToConstant:220].active = YES;
        [self.providerStack addArrangedSubview:btn];
    }

    NSButton *cancel = [NSButton buttonWithTitle:@"取消" target:self action:@selector(backToChatClicked:)];
    cancel.translatesAutoresizingMaskIntoConstraints = NO;
    cancel.bezelStyle = NSBezelStyleRounded;
    cancel.controlSize = NSControlSizeSmall;

    [pane addSubview:caption];
    [pane addSubview:self.providerStack];
    [pane addSubview:cancel];
    [NSLayoutConstraint activateConstraints:@[
        [caption.topAnchor constraintEqualToAnchor:pane.topAnchor constant:8],
        [caption.leadingAnchor constraintEqualToAnchor:pane.leadingAnchor constant:12],
        [caption.trailingAnchor constraintEqualToAnchor:pane.trailingAnchor constant:-12],
        [self.providerStack.topAnchor constraintEqualToAnchor:caption.bottomAnchor constant:14],
        [self.providerStack.leadingAnchor constraintEqualToAnchor:pane.leadingAnchor constant:12],
        [cancel.topAnchor constraintEqualToAnchor:self.providerStack.bottomAnchor constant:20],
        [cancel.leadingAnchor constraintEqualToAnchor:pane.leadingAnchor constant:12],
    ]];
    return pane;
}

- (void)showPane:(AIAssistantPane)pane {
    self.pane = pane;
    self.chatPane.hidden = (pane != AIAssistantPaneChat);
    self.createSessionPane.hidden = (pane != AIAssistantPaneNewSession);
    if (pane == AIAssistantPaneNewSession) {
        self.titleLabel.stringValue = @"新建会话";
        self.titleLabel.editable = NO;
    } else {
        self.titleLabel.editable = YES;
        [self syncChatFromCurrentSession];
    }
}

#pragma mark - Width

- (CGFloat)effectiveMaxWidth {
    CGFloat hostW = 0;
    NSView *host = self.view.superview;
    if (host && NSWidth(host.bounds) > 1) {
        hostW = NSWidth(host.bounds);
    } else if (self.view.window.contentView) {
        hostW = NSWidth(self.view.window.contentView.bounds);
    } else if (self.view.window) {
        hostW = NSWidth(self.view.window.frame);
    }
    if (hostW < kSidebarMinWidth) {
        return 1200.0; // 尚未入窗时给较宽临时上限，真正拖拽时会再按窗口裁
    }
    return MAX(kSidebarMinWidth, floor(hostW * kSidebarMaxWidthFraction));
}

- (CGFloat)displayedWidth {
    return self.collapsed ? kCollapsedSidebarWidth : self.currentWidth;
}

- (void)applyWidth:(CGFloat)width {
    if (self.collapsed) {
        // 折叠态拖宽：视为展开并应用新宽度
        if (width > kCollapsedSidebarWidth + 24.0) {
            [self setCollapsed:NO animated:NO];
        } else {
            return;
        }
    }
    CGFloat next = width;
    if (next < kSidebarMinWidth) next = kSidebarMinWidth;
    CGFloat maxW = [self effectiveMaxWidth];
    if (next > maxW) next = maxW;
    self.currentWidth = next;
    if (self.visible) {
        self.widthConstraint.constant = next;
    }
    if (self.citations.count > 0 && !self.isResizingWidth) {
        [self reloadCitationChips];
    }
}

- (void)persistWidth {
    if (self.collapsed) return;
    BrowserAIAssistantPreferences.sharedPreferences.sidebarWidth = self.currentWidth;
}

- (void)updateCollapseButtonAppearance {
    BOOL collapsed = self.collapsed;
    NSString *symbol = collapsed ? @"sidebar.leading" : @"sidebar.trailing";
    NSString *fallback = collapsed ? @"«" : @"»";
    NSString *tip = collapsed ? @"展开面板" : @"折叠为工具栏";
    NSImage *img = [self symbolNamed:symbol];
    if (!img) {
        // 旧系统回退到 chevron
        img = [self symbolNamed:(collapsed ? @"chevron.left" : @"chevron.right")];
    }
    if (img) {
        self.collapseButton.image = img;
        self.collapseButton.title = @"";
        self.collapseButton.imagePosition = NSImageOnly;
    } else {
        self.collapseButton.image = nil;
        self.collapseButton.title = fallback;
        self.collapseButton.imagePosition = NSImageOverlaps;
    }
    self.collapseButton.toolTip = tip;
}

- (void)applyCollapsedLayoutAnimated:(BOOL)animated {
    BOOL collapsed = self.collapsed;
    self.mainColumn.hidden = collapsed;
    self.railSeparator.hidden = collapsed;
    self.resizeHandle.hidden = collapsed;

    // 先切约束再改宽，避免折叠动画过程中主栏仍争宽度
    if (collapsed) {
        self.mainColumnTrailingConstraint.active = NO;
        self.collapsedMainColumnWidthConstraint.active = YES;
        self.collapsedRailTrailingConstraint.active = YES;
        // leading 仍挂在分隔线后，宽为 0，不参与争宽
        self.mainColumnLeadingConstraint.active = YES;
    } else {
        self.collapsedRailTrailingConstraint.active = NO;
        self.collapsedMainColumnWidthConstraint.active = NO;
        self.mainColumnLeadingConstraint.active = YES;
        self.mainColumnTrailingConstraint.active = YES;
    }

    if (collapsed) {
        // 保证工具条在最前可点（顶边线除外）
        [self.view addSubview:self.leftRail positioned:NSWindowAbove relativeTo:self.mainColumn];
        [self.view addSubview:self.topEdgeSeparator positioned:NSWindowAbove relativeTo:nil];
    }

    [self updateCollapseButtonAppearance];
    [self.view layoutSubtreeIfNeeded];

    if (!self.visible) return;
    CGFloat target = [self displayedWidth];
    if (animated) {
        [NSAnimationContext runAnimationGroup:^(NSAnimationContext *ctx) {
            ctx.duration = 0.18;
            self.widthConstraint.animator.constant = target;
        } completionHandler:^{
            if (!collapsed) [self reloadCitationChips];
        }];
    } else {
        self.widthConstraint.constant = target;
        if (!collapsed) [self reloadCitationChips];
    }
}

- (void)setCollapsed:(BOOL)collapsed animated:(BOOL)animated {
    if (self.collapsed == collapsed) {
        [self applyCollapsedLayoutAnimated:NO];
        return;
    }
    self.collapsed = collapsed;
    BrowserAIAssistantPreferences.sharedPreferences.sidebarCollapsed = collapsed;
    if (collapsed) {
        [self.historyPopover performClose:nil];
        [self.skillsPopover performClose:nil];
    }
    [self applyCollapsedLayoutAnimated:animated];
}

- (void)expandIfCollapsed {
    if (self.collapsed) {
        [self setCollapsed:NO animated:YES];
    }
}

- (void)setVisible:(BOOL)visible animated:(BOOL)animated {
    self.visible = visible;
    self.view.hidden = NO;
    if (visible) {
        if (!self.collapsed) {
            [self applyWidth:self.currentWidth];
        }
        [self applyCollapsedLayoutAnimated:NO];
    }
    CGFloat target = visible ? [self displayedWidth] : 0;
    if (!visible) {
        [self.historyPopover performClose:nil];
        [self.skillsPopover performClose:nil];
    }
    if (animated) {
        [NSAnimationContext runAnimationGroup:^(NSAnimationContext *ctx) {
            ctx.duration = 0.18;
            self.widthConstraint.animator.constant = target;
        } completionHandler:^{
            if (!visible) self.view.hidden = YES;
            else if (!self.collapsed) [self reloadCitationChips];
        }];
    } else {
        self.widthConstraint.constant = target;
        if (!visible) self.view.hidden = YES;
        else if (!self.collapsed) [self reloadCitationChips];
    }
    if (visible) {
        self.autoConnectAttemptedThisShow = NO;
        [self reloadUI];
        [self maybeAutoConnectIfNeeded];
    } else {
        self.autoConnectAttemptedThisShow = NO;
        [self cancelAutoReconnectCountdown];
    }
}

#pragma mark - Session helpers

- (AIAssistantSession *)currentSession {
    return AIAssistantSessionStore.sharedStore.currentSession;
}

- (NSString *)providerDisplayName:(NSString *)pid {
    for (NSDictionary *p in [BrowserAIAssistantPrompts providerCatalog]) {
        if ([p[@"id"] isEqualToString:pid]) {
            return p[@"title"] ?: pid;
        }
    }
    return pid ?: @"";
}

/// 状态行用短名（去掉「网页」后缀），如 DeepSeek
- (NSString *)providerShortName:(NSString *)pid {
    NSString *full = [self providerDisplayName:pid];
    if ([full hasSuffix:@" 网页"]) {
        return [full substringToIndex:full.length - 3];
    }
    return full;
}

- (void)refreshConnectionState {
    for (AIAssistantSession *s in AIAssistantSessionStore.sharedStore.allSessionsSorted) {
        // 打开网页过程中不要改写状态，否则会变成 Detached 并被 prune 误删
        if (s.connection == AIAssistantSessionConnectionOpening) {
            continue;
        }
        if (s.bindingId.length == 0) {
            if (s.connection != AIAssistantSessionConnectionError) {
                s.connection = AIAssistantSessionConnectionDetached;
            }
            continue;
        }
        AIBridgeBinding *b = [AIBridgeRegistry.sharedRegistry bindingForId:s.bindingId];
        if (!b || !b.tab) {
            s.connection = AIAssistantSessionConnectionDetached;
        } else {
            s.connection = AIAssistantSessionConnectionReady;
            if (b.modelId.length) s.modelId = b.modelId;
        }
    }
}

- (void)syncChatFromCurrentSession {
    AIAssistantSession *s = [self currentSession];
    [self.pendingAttachments removeAllObjects];
    [self refreshAttachmentChips];
    if (!s) {
        self.titleLabel.stringValue = @"AI 助手";
        [self.chatPanel clear];
        return;
    }
    self.titleLabel.stringValue = s.title.length ? s.title : @"新对话";
    [self.chatPanel reloadMessages:s.messages];
}

/// 顶部只展示连接态；临时提示不再覆盖（避免「已重新采集 / 正文提取较短」等抢占绑定区）。
- (void)setStatusTip:(NSString *)tip {
    (void)tip;
}

- (void)applyConnectionStatusTitle:(NSString *)title
                         clickable:(BOOL)clickable
                         tooltip:(NSString *)tooltip {
    self.connectionStatusButton.title = title.length ? title : @"未连接";
    self.connectionStatusButton.enabled = YES; // 已连接时也保持可读，只是不可点
    self.connectionStatusButton.toolTip = tooltip.length
        ? tooltip
        : (clickable ? @"点击连接 AI 网页" : nil);
    if (clickable) {
        self.connectionStatusButton.bezelStyle = NSBezelStyleRounded;
        self.connectionStatusButton.bordered = YES;
        self.connectionStatusButton.target = self;
        self.connectionStatusButton.action = @selector(connectClicked:);
        if (@available(macOS 10.14, *)) {
            self.connectionStatusButton.contentTintColor = NSColor.controlAccentColor;
        }
    } else {
        self.connectionStatusButton.bezelStyle = NSBezelStyleInline;
        self.connectionStatusButton.bordered = NO;
        self.connectionStatusButton.target = nil;
        self.connectionStatusButton.action = nil;
        if (@available(macOS 10.14, *)) {
            self.connectionStatusButton.contentTintColor = NSColor.secondaryLabelColor;
        }
    }
}

- (void)reloadUI {
    if (self.isResizingWidth) return;
    [self refreshConnectionState];
    if (self.pane == AIAssistantPaneNewSession) {
        return;
    }

    self.autoConnectCheckbox.state = BrowserAIAssistantPreferences.sharedPreferences.autoConnect
        ? NSControlStateValueOn : NSControlStateValueOff;

    AIAssistantSession *s = [self currentSession];
    if (!s) {
        self.titleLabel.stringValue = @"AI 助手";
        [self applyConnectionStatusTitle:@"未连接" clickable:YES tooltip:@"点击连接 AI 网页"];
        self.statusDot.layer.backgroundColor = NSColor.systemGrayColor.CGColor;
        // 无会话也可点发送：会建会话并挂起，就绪后自动发出
        self.sendButton.enabled = YES;
        self.attachButton.enabled = NO;
        self.focusTabButton.hidden = YES;
        [self applySendStopButtonAppearance];
        [self refreshAttachmentChips];
        [self refreshPageContextTray];
        return;
    }

    self.titleLabel.stringValue = s.title.length ? s.title : @"新对话";
    NSString *platform = [self providerShortName:s.providerId];
    BOOL ready = (s.connection == AIAssistantSessionConnectionReady && s.modelId.length > 0);
    BOOL detached = (s.connection == AIAssistantSessionConnectionDetached);
    BOOL opening = (s.connection == AIAssistantSessionConnectionOpening);
    BOOL errored = (s.connection == AIAssistantSessionConnectionError);
    BOOL attachOK = [self attachmentsSupportedForCurrentSession];
    self.focusTabButton.hidden = !ready;
    self.focusTabButton.enabled = ready;
    self.attachButton.enabled = attachOK && !self.inFlight;
    self.attachButton.toolTip = attachOK
        ? @"添加本地附件（可拖放；⌘V 可粘贴截图/图片）"
        : @"当前仅 DeepSeek 网页支持附件";
    if (!attachOK && self.pendingAttachments.count > 0) {
        [self.pendingAttachments removeAllObjects];
        [self refreshAttachmentChips];
    }

    if (detached || errored) {
        NSString *title = @"未连接";
        NSString *tip = platform.length
            ? [NSString stringWithFormat:@"点击连接 %@", platform]
            : @"点击连接 AI 网页";
        if (self.autoReconnectTimer && self.autoReconnectSecondsLeft > 0) {
            title = [NSString stringWithFormat:@"未连接 · %lds", (long)self.autoReconnectSecondsLeft];
            tip = @"AI 网页已关闭，倒计时结束后自动重连；也可点击立即连接";
        }
        [self applyConnectionStatusTitle:title clickable:YES tooltip:tip];
        self.statusDot.layer.backgroundColor = NSColor.systemOrangeColor.CGColor;
        // 允许发送：会排队并触发重连
        self.sendButton.enabled = YES;
    } else if (ready) {
        NSString *connected = platform.length
            ? [NSString stringWithFormat:@"已连接 · %@", platform]
            : @"已连接";
        [self applyConnectionStatusTitle:connected clickable:NO tooltip:nil];
        self.statusDot.layer.backgroundColor = NSColor.systemGreenColor.CGColor;
        self.sendButton.enabled = YES; // 发送或停止
    } else if (opening) {
        [self applyConnectionStatusTitle:@"连接中…" clickable:NO tooltip:@"正在打开并绑定 AI 网页"];
        self.statusDot.layer.backgroundColor = NSColor.systemYellowColor.CGColor;
        // 允许点击发送：未就绪时会挂起，连接成功后自动发出
        self.sendButton.enabled = YES;
    } else {
        NSString *title = @"未连接";
        NSString *tip = platform.length
            ? [NSString stringWithFormat:@"点击连接 %@", platform]
            : @"点击连接 AI 网页";
        if (self.autoReconnectTimer && self.autoReconnectSecondsLeft > 0) {
            title = [NSString stringWithFormat:@"未连接 · %lds", (long)self.autoReconnectSecondsLeft];
            tip = @"AI 网页已关闭，倒计时结束后自动重连；也可点击立即连接";
        }
        [self applyConnectionStatusTitle:title clickable:YES tooltip:tip];
        self.statusDot.layer.backgroundColor = NSColor.systemGrayColor.CGColor;
        self.sendButton.enabled = YES;
    }
    [self applySendStopButtonAppearance];
    [self refreshAttachmentChips];
    [self refreshPageContextTray];
    [self scheduleAutoReconnectCountdownIfNeeded];
    [self flushPendingAutoSendIfNeeded];
}

#pragma mark - History popover

- (void)applyHistoryPopoverSize:(NSSize)size {
    if (!self.historyPopover) return;
    self.historyPopover.contentSize = size;
    self.historyPopover.contentViewController.preferredContentSize = size;
}

- (void)ensureHistoryPopover {
    if (self.historyPopover) return;
    AIAssistantHistoryPanel *panel = [[AIAssistantHistoryPanel alloc] initWithFrame:NSMakeRect(0, 0, 320, 120)];
    __weak typeof(self) weakSelf = self;
    panel.onSelectSession = ^(AIAssistantSession *session) {
        [weakSelf selectSessionFromHistory:session];
    };
    panel.onTogglePin = ^(AIAssistantSession *session) {
        [AIAssistantSessionStore.sharedStore setPinned:!session.pinned forSessionId:session.sessionId];
        [weakSelf.historyPanel reload];
    };
    panel.onDeleteSession = ^(AIAssistantSession *session) {
        [weakSelf deleteSessionFromHistory:session];
    };
    panel.onPreferredSizeChanged = ^(NSSize size) {
        [weakSelf applyHistoryPopoverSize:size];
    };
    self.historyPanel = panel;
    [panel reload];

    NSViewController *vc = [[NSViewController alloc] init];
    vc.view = panel;
    vc.preferredContentSize = [panel preferredPopoverSize];

    NSPopover *pop = [[NSPopover alloc] init];
    pop.contentViewController = vc;
    pop.behavior = NSPopoverBehaviorTransient;
    pop.delegate = self;
    pop.contentSize = [panel preferredPopoverSize];
    self.historyPopover = pop;
}

- (void)selectSessionFromHistory:(AIAssistantSession *)session {
    [self.historyPopover performClose:nil];
    [self expandIfCollapsed];
    AIAssistantSessionStore.sharedStore.currentSessionId = session.sessionId;
    [self showPane:AIAssistantPaneChat];
    [self syncChatFromCurrentSession];
    [self reloadUI];
}

- (void)deleteSessionFromHistory:(AIAssistantSession *)session {
    NSAlert *alert = [[NSAlert alloc] init];
    alert.messageText = @"删除该会话？";
    alert.informativeText = session.title.length ? session.title : @"新对话";
    [alert addButtonWithTitle:@"删除并解绑"];
    [alert addButtonWithTitle:@"仅删除会话"];
    [alert addButtonWithTitle:@"取消"];
    NSModalResponse r = [alert runModal];
    if (r == NSAlertThirdButtonReturn) return;
    if (r == NSAlertFirstButtonReturn && session.bindingId.length) {
        [[AIBridgeService sharedService] unbindBindingId:session.bindingId];
    }
    NSString *deletedId = session.sessionId;
    [AIAssistantSessionStore.sharedStore deleteSessionId:deletedId];
    [self.historyPanel reload];
    if ([[self currentSession].sessionId isEqualToString:deletedId] || ![self currentSession]) {
        [self syncChatFromCurrentSession];
    }
    [self reloadUI];
}

- (void)popoverDidClose:(NSNotification *)notification {
    (void)notification;
}

#pragma mark - Text

- (BOOL)textView:(NSTextView *)textView doCommandBySelector:(SEL)commandSelector {
    if (textView != self.inputView) return NO;
    if (commandSelector == @selector(paste:)) {
        if ([self tryPasteImageAsAttachment]) {
            return YES;
        }
        return NO;
    }
    if (commandSelector == @selector(insertNewline:)) {
        NSEvent *e = NSApp.currentEvent;
        BOOL shift = (e.modifierFlags & NSEventModifierFlagShift) != 0;
        if (shift) return NO;
        if (!self.inFlight && self.sendButton.enabled) {
            [self sendOrStopClicked:nil];
        }
        return YES;
    }
    return NO;
}

#pragma mark - Attachments

- (BOOL)attachmentsSupportedForCurrentSession {
    AIAssistantSession *s = [self currentSession];
    if (!s) {
        // 无会话时允许先选附件，发送时会建 DeepSeek 会话；若 pendingProvider 非 deepseek 则否
        NSString *pid = self.pendingProviderId.length
            ? self.pendingProviderId
            : (BrowserAIAssistantPreferences.sharedPreferences.lastProviderId ?: @"deepseek");
        return [pid isEqualToString:@"deepseek"];
    }
    return [s.providerId isEqualToString:@"deepseek"];
}

- (NSString *)formatByteSize:(unsigned long long)bytes {
    if (bytes < 1024) return [NSString stringWithFormat:@"%lluB", bytes];
    if (bytes < 1024ULL * 1024ULL) return [NSString stringWithFormat:@"%.1fKB", bytes / 1024.0];
    return [NSString stringWithFormat:@"%.1fMB", bytes / (1024.0 * 1024.0)];
}

- (void)refreshAttachmentChips {
    while (self.attachChipStack.arrangedSubviews.count) {
        NSView *v = self.attachChipStack.arrangedSubviews.firstObject;
        [self.attachChipStack removeArrangedSubview:v];
        [v removeFromSuperview];
    }
    BOOL has = self.pendingAttachments.count > 0;
    self.attachChipScroll.hidden = !has;
    self.attachChipHeightConstraint.constant = has ? 28 : 0;
    [self updateComposerHeight];
    NSInteger idx = 0;
    for (NSDictionary *att in self.pendingAttachments) {
        NSString *name = att[@"name"] ?: @"file";
        NSString *path = att[@"path"] ?: @"";
        NSNumber *sz = att[@"size"];
        NSString *title = [NSString stringWithFormat:@"%@ · %@ ×",
                           name, [self formatByteSize:sz.unsignedLongLongValue]];
        NSButton *chip = [NSButton buttonWithTitle:title target:self action:@selector(removeAttachmentChip:)];
        chip.bezelStyle = NSBezelStyleRounded;
        chip.controlSize = NSControlSizeSmall;
        chip.font = [NSFont systemFontOfSize:10];
        chip.tag = idx;
        chip.toolTip = path.length ? path : name;
        NSImage *icon = path.length ? [[NSWorkspace sharedWorkspace] iconForFile:path] : nil;
        if (!icon) {
            icon = MeoIconForFilenameExtension(name.pathExtension);
        }
        if (icon) {
            icon = [icon copy];
            icon.size = NSMakeSize(14, 14);
            chip.image = icon;
            chip.imagePosition = NSImageLeft;
            chip.imageScaling = NSImageScaleProportionallyDown;
        }
        [self.attachChipStack addArrangedSubview:chip];
        idx += 1;
    }
}

- (void)removeAttachmentChip:(NSButton *)sender {
    NSInteger i = sender.tag;
    if (i < 0 || (NSUInteger)i >= self.pendingAttachments.count) return;
    [self.pendingAttachments removeObjectAtIndex:(NSUInteger)i];
    [self refreshAttachmentChips];
}

- (BOOL)addAttachmentPath:(NSString *)path errorMessage:(NSString **)outError {
    if (![self attachmentsSupportedForCurrentSession]) {
        if (outError) *outError = @"当前仅 DeepSeek 网页支持附件";
        return NO;
    }
    if (self.pendingAttachments.count >= kAssistantAttachmentMaxCount) {
        if (outError) *outError = [NSString stringWithFormat:@"最多 %lu 个附件", (unsigned long)kAssistantAttachmentMaxCount];
        return NO;
    }
    if (path.length == 0 || ![path hasPrefix:@"/"]) {
        if (outError) *outError = @"无效文件路径";
        return NO;
    }
    BOOL isDir = NO;
    if (![NSFileManager.defaultManager fileExistsAtPath:path isDirectory:&isDir] || isDir) {
        if (outError) *outError = @"文件不存在";
        return NO;
    }
    for (NSDictionary *existing in self.pendingAttachments) {
        if ([existing[@"path"] isEqualToString:path]) {
            if (outError) *outError = @"已添加该文件";
            return NO;
        }
    }
    NSDictionary *attrs = [NSFileManager.defaultManager attributesOfItemAtPath:path error:nil];
    unsigned long long sz = [attrs fileSize];
    if (sz > kAssistantAttachmentMaxBytes) {
        if (outError) *outError = [NSString stringWithFormat:@"超过 20MB：%@", path.lastPathComponent];
        return NO;
    }
    [self.pendingAttachments addObject:[@{
        @"path": path,
        @"name": path.lastPathComponent ?: @"file",
        @"size": @(sz)
    } mutableCopy]];
    return YES;
}

- (void)addAttachmentURLs:(NSArray<NSURL *> *)urls {
    NSMutableArray<NSString *> *errors = [NSMutableArray array];
    for (NSURL *url in urls) {
        if (!url.isFileURL) continue;
        NSString *err = nil;
        if (![self addAttachmentPath:url.path errorMessage:&err] && err.length) {
            [errors addObject:err];
        }
    }
    [self refreshAttachmentChips];
    if (errors.count) {
        [self setStatusTip:errors.firstObject];
    }
}

- (void)attachClicked:(id)sender {
    (void)sender;
    if (![self attachmentsSupportedForCurrentSession]) {
        [self setStatusTip:@"当前仅 DeepSeek 网页支持附件"];
        return;
    }
    NSOpenPanel *panel = [NSOpenPanel openPanel];
    panel.canChooseFiles = YES;
    panel.canChooseDirectories = NO;
    panel.allowsMultipleSelection = YES;
    panel.prompt = @"添加";
    panel.message = @"选择要上传到 DeepSeek 的附件（单文件 ≤20MB）";
    __weak typeof(self) weakSelf = self;
    [panel beginSheetModalForWindow:self.view.window completionHandler:^(NSModalResponse result) {
        if (result != NSModalResponseOK) return;
        [weakSelf addAttachmentURLs:panel.URLs];
    }];
}

/// 剪贴板是否像「截图/图片」（无文件 URL 时也要能识别）
- (BOOL)pasteboardLooksLikeImage:(NSPasteboard *)pb {
    return MeoAIAssistantPasteboardLooksLikeImage(pb);
}

/// 把剪贴板图片稳定编码为 PNG（⌘⌃⇧4 截图多为 TIFF）
- (nullable NSData *)pngDataFromPasteboardImage:(NSPasteboard *)pb {
    if (!pb) return nil;

    // 1) 直接拿 PNG
    NSData *png = [pb dataForType:NSPasteboardTypePNG] ?: [pb dataForType:@"public.png"];
    if (png.length > 16) return png;

    // 2) 合成 NSImage（对系统截图最稳）
    NSImage *img = [[NSImage alloc] initWithPasteboard:pb];
    if (!img || img.size.width < 1 || img.size.height < 1) {
        NSArray *objs = [pb readObjectsForClasses:@[ [NSImage class] ] options:@{}];
        img = [objs.firstObject isKindOfClass:[NSImage class]] ? objs.firstObject : nil;
    }
    if (!img || img.size.width < 1 || img.size.height < 1) {
        // 3) 按 UTI 扫 pasteboard item
        for (NSPasteboardItem *item in pb.pasteboardItems) {
            for (NSString *type in @[ NSPasteboardTypeTIFF, @"public.tiff", @"public.jpeg", @"public.jpg", @"public.heic" ]) {
                NSData *data = [item dataForType:type];
                if (data.length < 16) continue;
                img = [[NSImage alloc] initWithData:data];
                if (img && img.size.width > 0) break;
            }
            if (img && img.size.width > 0) break;
        }
    }
    if (!img || img.size.width < 1 || img.size.height < 1) return nil;

    NSBitmapImageRep *rep = nil;
    for (NSImageRep *r in img.representations) {
        if ([r isKindOfClass:[NSBitmapImageRep class]]) {
            rep = (NSBitmapImageRep *)r;
            break;
        }
    }
    if (!rep) {
        NSData *tiff = [img TIFFRepresentation];
        rep = tiff.length ? [NSBitmapImageRep imageRepWithData:tiff] : nil;
    }
    if (!rep) {
        NSSize sz = img.size;
        NSInteger w = MAX(1, (NSInteger)floor(sz.width));
        NSInteger h = MAX(1, (NSInteger)floor(sz.height));
        rep = [[NSBitmapImageRep alloc]
            initWithBitmapDataPlanes:NULL
                          pixelsWide:w
                          pixelsHigh:h
                       bitsPerSample:8
                     samplesPerPixel:4
                            hasAlpha:YES
                            isPlanar:NO
                      colorSpaceName:NSCalibratedRGBColorSpace
                         bytesPerRow:0
                        bitsPerPixel:0];
        if (!rep) return nil;
        NSGraphicsContext *ctx = [NSGraphicsContext graphicsContextWithBitmapImageRep:rep];
        if (!ctx) return nil;
        [NSGraphicsContext saveGraphicsState];
        [NSGraphicsContext setCurrentContext:ctx];
        [[NSColor clearColor] set];
        NSRectFill(NSMakeRect(0, 0, w, h));
        [img drawInRect:NSMakeRect(0, 0, w, h)
               fromRect:NSZeroRect
              operation:NSCompositingOperationSourceOver
               fraction:1.0
         respectFlipped:YES
                  hints:@{ NSImageHintInterpolation: @(NSImageInterpolationHigh) }];
        [NSGraphicsContext restoreGraphicsState];
    }
    return [rep representationUsingType:NSBitmapImageFileTypePNG properties:@{}];
}

/// 截图压缩为 JPEG：限制最长边，便于 Bridge 注入与 DeepSeek 上传
- (nullable NSData *)compressedJPEGDataFromPasteboardImage:(NSPasteboard *)pb maxSide:(CGFloat)maxSide {
    if (!pb) return nil;
    NSImage *img = [[NSImage alloc] initWithPasteboard:pb];
    if (!img || img.size.width < 1 || img.size.height < 1) {
        NSArray *objs = [pb readObjectsForClasses:@[ [NSImage class] ] options:@{}];
        img = [objs.firstObject isKindOfClass:[NSImage class]] ? objs.firstObject : nil;
    }
    if (!img || img.size.width < 1 || img.size.height < 1) {
        NSData *png = [self pngDataFromPasteboardImage:pb];
        if (png.length) img = [[NSImage alloc] initWithData:png];
    }
    if (!img || img.size.width < 1 || img.size.height < 1) return nil;

    NSSize src = img.size;
    for (NSImageRep *r in img.representations) {
        if (r.pixelsWide > 0 && r.pixelsHigh > 0) {
            src = NSMakeSize(r.pixelsWide, r.pixelsHigh);
            break;
        }
    }
    CGFloat longest = MAX(src.width, src.height);
    CGFloat scale = (maxSide > 0 && longest > maxSide) ? (maxSide / longest) : 1.0;
    NSInteger w = MAX(1, (NSInteger)floor(src.width * scale));
    NSInteger h = MAX(1, (NSInteger)floor(src.height * scale));

    NSBitmapImageRep *rep = [[NSBitmapImageRep alloc]
        initWithBitmapDataPlanes:NULL
                      pixelsWide:w
                      pixelsHigh:h
                   bitsPerSample:8
                 samplesPerPixel:4
                        hasAlpha:YES
                        isPlanar:NO
                  colorSpaceName:NSCalibratedRGBColorSpace
                     bytesPerRow:0
                    bitsPerPixel:0];
    if (!rep) return nil;
    NSGraphicsContext *ctx = [NSGraphicsContext graphicsContextWithBitmapImageRep:rep];
    if (!ctx) return nil;
    [NSGraphicsContext saveGraphicsState];
    [NSGraphicsContext setCurrentContext:ctx];
    [[NSColor whiteColor] set]; // JPEG 无透明：白底
    NSRectFill(NSMakeRect(0, 0, w, h));
    [img drawInRect:NSMakeRect(0, 0, w, h)
           fromRect:NSZeroRect
          operation:NSCompositingOperationSourceOver
           fraction:1.0
     respectFlipped:YES
              hints:@{ NSImageHintInterpolation: @(NSImageInterpolationHigh) }];
    [NSGraphicsContext restoreGraphicsState];

    NSData *jpeg = [rep representationUsingType:NSBitmapImageFileTypeJPEG
                                     properties:@{ NSImageCompressionFactor: @0.82 }];
    // 仍过大则再压一档
    if (jpeg.length > 2.5 * 1024 * 1024) {
        jpeg = [rep representationUsingType:NSBitmapImageFileTypeJPEG
                                 properties:@{ NSImageCompressionFactor: @0.65 }];
    }
    return jpeg.length ? jpeg : nil;
}

- (BOOL)tryPasteImageAsAttachment {
    NSPasteboard *pb = NSPasteboard.generalPasteboard;
    BOOL looksImage = [self pasteboardLooksLikeImage:pb];
    NSArray<NSURL *> *fileURLs = MeoAIAssistantFileURLsFromPasteboard(pb);

    if (![self attachmentsSupportedForCurrentSession]) {
        // 剪贴板是图片/文件时吞掉粘贴并提示；纯文字仍交给系统
        if (looksImage || fileURLs.count > 0) {
            [self setStatusTip:@"当前仅 DeepSeek 网页支持附件"];
            return YES;
        }
        return NO;
    }

    // 1) 剪贴板文件（Finder 拷贝）
    if (fileURLs.count) {
        [self addAttachmentURLs:fileURLs];
        return YES;
    }

    // 2) 截图 / 位图 → 压缩 JPEG 临时附件
    // 全分辨率 PNG 往往数 MB，Bridge 分片注入会卡住，DeepSeek 页表现为「毫无动静」
    NSData *raw = [self compressedJPEGDataFromPasteboardImage:pb maxSide:2048];
    if (!raw.length) {
        // 回退：未压缩 PNG（小图）
        raw = [self pngDataFromPasteboardImage:pb];
    }
    if (!raw.length) return NO;

    if (raw.length > kAssistantAttachmentMaxBytes) {
        [self setStatusTip:@"粘贴图片超过 20MB"];
        return YES;
    }
    BOOL isJPEG = (raw.length >= 3 &&
                   ((const unsigned char *)raw.bytes)[0] == 0xFF &&
                   ((const unsigned char *)raw.bytes)[1] == 0xD8);
    NSString *ext = isJPEG ? @"jpg" : @"png";
    NSString *dir = [NSTemporaryDirectory() stringByAppendingPathComponent:@"MeoAIAttachments"];
    [[NSFileManager defaultManager] createDirectoryAtPath:dir withIntermediateDirectories:YES attributes:nil error:nil];
    NSString *name = [NSString stringWithFormat:@"screenshot-%@.%@",
                      [[NSUUID UUID].UUIDString substringToIndex:8], ext];
    NSString *path = [dir stringByAppendingPathComponent:name];
    if (![raw writeToFile:path atomically:YES]) {
        [self setStatusTip:@"无法保存粘贴截图"];
        return YES;
    }
    NSString *err = nil;
    if ([self addAttachmentPath:path errorMessage:&err]) {
        [self refreshAttachmentChips];
        [self setStatusTip:[NSString stringWithFormat:@"已添加截图 %@（%.0fKB）",
                                        name, raw.length / 1024.0]];
    } else if (err.length) {
        [self setStatusTip:err];
    }
    return YES;
}

- (void)controlTextDidEndEditing:(NSNotification *)obj {
    if (obj.object == self.titleLabel) {
        AIAssistantSession *s = [self currentSession];
        if (!s) return;
        NSString *t = [self.titleLabel.stringValue stringByTrimmingCharactersInSet:NSCharacterSet.whitespaceAndNewlineCharacterSet];
        if (t.length == 0) t = @"新对话";
        s.title = t;
        [AIAssistantSessionStore.sharedStore touchAndPersist:s];
    }
}

#pragma mark - Actions

- (void)closeClicked:(id)sender {
    (void)sender;
    [self.historyPopover performClose:nil];
    [self.skillsPopover performClose:nil];
    [self.delegate aiAssistantSidebarDidRequestClose:self];
}

- (void)collapseClicked:(id)sender {
    (void)sender;
    [self setCollapsed:!self.collapsed animated:YES];
}

- (void)openBridgeClicked:(id)sender {
    (void)sender;
    [self.historyPopover performClose:nil];
    [self.skillsPopover performClose:nil];
    [self.delegate aiAssistantSidebarDidRequestOpenBridge:self];
}

- (void)placeholderClicked:(id)sender {
    (void)sender;
    NSButton *b = [sender isKindOfClass:[NSButton class]] ? sender : nil;
    NSString *tip = b.toolTip.length ? b.toolTip : @"即将推出";
    [self setStatusTip:tip];
}

- (void)applyTasksPopoverSize:(NSSize)size {
    if (!self.tasksPopover) return;
    self.tasksPopover.contentSize = size;
    self.tasksPopover.contentViewController.preferredContentSize = size;
}

- (void)ensureTasksPopover {
    if (self.tasksPopover) return;
    (void)MeoTaskStore.sharedStore;
    BrowserAIAssistantTasksPanel *panel =
        [[BrowserAIAssistantTasksPanel alloc] initWithFrame:NSMakeRect(0, 0, 360, 220)];
    __weak typeof(self) weakSelf = self;
    panel.onPreferredSizeChanged = ^(NSSize size) {
        [weakSelf applyTasksPopoverSize:size];
    };
    panel.onStatusTip = ^(NSString *tip) {
        [weakSelf setStatusTip:tip];
    };
    self.tasksPanel = panel;
    [panel reload];

    NSViewController *vc = [[NSViewController alloc] init];
    vc.view = panel;
    vc.preferredContentSize = [panel preferredPopoverSize];

    NSPopover *pop = [[NSPopover alloc] init];
    pop.contentViewController = vc;
    pop.behavior = NSPopoverBehaviorTransient;
    pop.delegate = self;
    pop.contentSize = [panel preferredPopoverSize];
    self.tasksPopover = pop;
}

- (void)tasksClicked:(id)sender {
    (void)sender;
    [self.historyPopover performClose:nil];
    [self.skillsPopover performClose:nil];
    [self ensureTasksPopover];
    if (self.tasksPopover.shown) {
        [self.tasksPopover performClose:nil];
        return;
    }
    [self expandIfCollapsed];
    [self.tasksPanel reload];
    [self applyTasksPopoverSize:[self.tasksPanel preferredPopoverSize]];
    NSRectEdge edge = self.collapsed ? NSRectEdgeMinX : NSRectEdgeMaxX;
    [self.tasksPopover showRelativeToRect:self.tasksButton.bounds
                                   ofView:self.tasksButton
                            preferredEdge:edge];
    dispatch_async(dispatch_get_main_queue(), ^{
        [self applyTasksPopoverSize:[self.tasksPanel preferredPopoverSize]];
    });
}

#pragma mark - MeoTaskUIHost

- (void)taskUIHostRunSkillId:(NSString *)skillId
                    autoSend:(BOOL)autoSend
                  completion:(void (^)(BOOL, NSString *, NSError *))completion {
    MeoSkill *skill = [MeoSkillStore.sharedStore loadFullSkillWithId:skillId];
    if (!skill || !skill.enabled) {
        if (completion) {
            completion(NO, nil, [NSError errorWithDomain:@"MeoTaskUI" code:1
                                               userInfo:@{ NSLocalizedDescriptionKey: @"技能不存在或已禁用" }]);
        }
        return;
    }
    // 任务调度强制 autoSend 时临时覆盖
    BOOL prev = skill.autoSend;
    if (autoSend) skill.autoSend = YES;
    [self setVisible:YES animated:YES];
    [self runSkill:skill];
    skill.autoSend = prev;
    if (completion) {
        completion(YES, [NSString stringWithFormat:@"已触发技能「%@」", skill.title ?: skillId], nil);
    }
}

- (void)taskUIHostRunRecipeId:(NSString *)recipeId
                     autoSend:(BOOL)autoSend
                   completion:(void (^)(BOOL, NSString *, NSError *))completion {
    AIPageContextRecipe *r = [[AIPageContextRecipeStore sharedStore] recipeWithId:recipeId];
    if (!r) {
        if (completion) {
            completion(NO, nil, [NSError errorWithDomain:@"MeoTaskUI" code:2
                                               userInfo:@{ NSLocalizedDescriptionKey: @"配方不存在" }]);
        }
        return;
    }
    [self setVisible:YES animated:YES];
    [self presentPageRecipe:recipeId autoSend:autoSend];
    if (completion) {
        completion(YES, [NSString stringWithFormat:@"已触发配方「%@」", r.title.length ? r.title : recipeId], nil);
    }
}

- (void)taskUIHostOpenURLString:(NSString *)urlString
                     foreground:(BOOL)foreground
                     completion:(void (^)(BOOL, NSString *, NSError *))completion {
    NSURL *url = [NSURL URLWithString:urlString ?: @""];
    if (!url || (![[url.scheme lowercaseString] isEqualToString:@"http"] &&
                 ![[url.scheme lowercaseString] isEqualToString:@"https"])) {
        if (completion) {
            completion(NO, nil, [NSError errorWithDomain:@"MeoTaskUI" code:3
                                               userInfo:@{ NSLocalizedDescriptionKey: @"无效 URL" }]);
        }
        return;
    }
    AppDelegate *app = (AppDelegate *)NSApp.delegate;
    BrowserWindowController *wc = [app keyBrowserWindowController];
    if (!wc) wc = [app createBrowserWindowWithSession:nil];
    if (foreground) {
        [wc showWindow:nil];
        [wc.window makeKeyAndOrderFront:nil];
    }
    [wc openURLsFromExternalSource:@[ url ]];
    if (completion) {
        completion(YES, [NSString stringWithFormat:@"已打开 %@", url.host ?: urlString], nil);
    }
}

- (void)taskUIHostRevealTasksPanel {
    [self setVisible:YES animated:YES];
    [self expandIfCollapsed];
    [self tasksClicked:nil];
}

- (void)applySkillsPopoverSize:(NSSize)size {
    if (!self.skillsPopover) return;
    self.skillsPopover.contentSize = size;
    self.skillsPopover.contentViewController.preferredContentSize = size;
}

- (void)ensureSkillsPopover {
    if (self.skillsPopover) return;
    (void)MeoSkillStore.sharedStore; // 确保内置技能已落盘
    BrowserAIAssistantSkillsPanel *panel =
        [[BrowserAIAssistantSkillsPanel alloc] initWithFrame:NSMakeRect(0, 0, 340, 160)];
    __weak typeof(self) weakSelf = self;
    panel.onRunSkill = ^(MeoSkill *skill) {
        [weakSelf runSkill:skill];
    };
    panel.onPreferredSizeChanged = ^(NSSize size) {
        [weakSelf applySkillsPopoverSize:size];
    };
    self.skillsPanel = panel;
    [panel reload];

    NSViewController *vc = [[NSViewController alloc] init];
    vc.view = panel;
    vc.preferredContentSize = [panel preferredPopoverSize];

    NSPopover *pop = [[NSPopover alloc] init];
    pop.contentViewController = vc;
    pop.behavior = NSPopoverBehaviorTransient;
    pop.delegate = self;
    pop.contentSize = [panel preferredPopoverSize];
    self.skillsPopover = pop;
}

- (void)skillsClicked:(id)sender {
    (void)sender;
    [self.historyPopover performClose:nil];
    [self.tasksPopover performClose:nil];
    [self ensureSkillsPopover];
    if (self.skillsPopover.shown) {
        [self.skillsPopover performClose:nil];
        return;
    }
    [self refreshSkillsRecommendationContext];
    [self.skillsPanel reload];
    [self applySkillsPopoverSize:[self.skillsPanel preferredPopoverSize]];
    NSRectEdge edge = self.collapsed ? NSRectEdgeMinX : NSRectEdgeMaxX;
    [self.skillsPopover showRelativeToRect:self.skillsButton.bounds
                                    ofView:self.skillsButton
                             preferredEdge:edge];
    dispatch_async(dispatch_get_main_queue(), ^{
        [self applySkillsPopoverSize:[self.skillsPanel preferredPopoverSize]];
    });
}

- (void)refreshSkillsRecommendationContext {
    if (!self.skillsPanel) return;
    WKWebView *web = [self currentBrowseWebView];
    self.skillsPanel.recommendationPageURL = web.URL.absoluteString;
    NSString *sel = nil;
    for (AIAssistantCitation *c in self.citations) {
        if (c.kind == AIAssistantCitationKindText && c.body.length) {
            sel = c.body;
            break;
        }
    }
    self.skillsPanel.recommendationSelectedText = sel;
}

- (void)runSkill:(MeoSkill *)skill {
    if (!skill) return;
    [self.skillsPopover performClose:nil];
    [self.historyPopover performClose:nil];
    [self expandIfCollapsed];
    [MeoSkillStore.sharedStore touchLastUsedForSkillId:skill.skillId];

    NSString *refs = [MeoSkillStore.sharedStore referencesMarkdownForSkillId:skill.skillId maxChars:8000];
    self.pendingSkillReferencesSuffix = refs.length ? refs : nil;

    if (skill.recipeId.length) {
        AIPageContextRecipe *r = [[AIPageContextRecipeStore sharedStore] recipeWithId:skill.recipeId];
        BOOL autoSend = r ? r.autoSend : skill.autoSend;
        [self presentPageRecipe:skill.recipeId autoSend:autoSend];
        [self setStatusTip:[NSString stringWithFormat:@"已应用技能「%@」%@",
                            skill.title ?: skill.skillId,
                            refs.length ? @"（含 references）" : @""]];
        return;
    }

    // 纯 SKILL.md：正文 + 可选 references 作 systemHint
    self.pendingSkillReferencesSuffix = nil;
    [self showPane:AIAssistantPaneChat];
    NSMutableString *hint = [NSMutableString string];
    if (skill.body.length) [hint appendString:skill.body];
    if (refs.length) [hint appendString:refs];
    self.pendingSystemHint = hint.length ? hint : nil;
    NSString *prompt = skill.userPrompt.length
        ? skill.userPrompt
        : @"请按技能说明，结合当前引用处理。";
    self.inputView.string = prompt;
    [self reloadUI];
    if (skill.autoSend) {
        AIAssistantSession *s = [self currentSession];
        if (s.connection == AIAssistantSessionConnectionReady && s.modelId.length) {
            [self sendPrompt:prompt clearInput:YES];
        } else {
            [self queuePendingAutoSend:prompt clearInput:YES];
            [self setStatusTip:@"已应用技能，连接就绪后自动发送"];
        }
    } else {
        [self setStatusTip:[NSString stringWithFormat:@"已应用技能「%@」%@，可编辑后发送",
                            skill.title ?: skill.skillId,
                            refs.length ? @"（含 references）" : @""]];
    }
}

- (void)historyClicked:(id)sender {
    (void)sender;
    [self.skillsPopover performClose:nil];
    [self.tasksPopover performClose:nil];
    [self ensureHistoryPopover];
    if (self.historyPopover.shown) {
        [self.historyPopover performClose:nil];
        return;
    }
    [self.historyPanel reload];
    [self applyHistoryPopoverSize:[self.historyPanel preferredPopoverSize]];
    // 折叠为竖条时贴窗口右缘，历史列表改向左弹出
    NSRectEdge edge = self.collapsed ? NSRectEdgeMinX : NSRectEdgeMaxX;
    [self.historyPopover showRelativeToRect:self.historyButton.bounds
                                     ofView:self.historyButton
                              preferredEdge:edge];
    dispatch_async(dispatch_get_main_queue(), ^{
        [self applyHistoryPopoverSize:[self.historyPanel preferredPopoverSize]];
        [self.historyPanel focusSearch];
    });
}

- (void)backToChatClicked:(id)sender {
    (void)sender;
    [self showPane:AIAssistantPaneChat];
    [self reloadUI];
}

- (void)newClicked:(id)sender {
    (void)sender;
    [self.historyPopover performClose:nil];
    [self.skillsPopover performClose:nil];
    [self expandIfCollapsed];
    [self showPane:AIAssistantPaneNewSession];
}

- (void)providerPicked:(NSButton *)sender {
    NSString *pid = sender.identifier;
    if (pid.length == 0) return;
    [self createSessionWithProviderId:pid];
}

- (void)createSessionWithProviderId:(NSString *)providerId {
    BrowserAIAssistantPreferences.sharedPreferences.lastProviderId = providerId;
    self.pendingProviderId = providerId;
    if (![providerId isEqualToString:@"deepseek"] && self.pendingAttachments.count > 0) {
        [self.pendingAttachments removeAllObjects];
        [self refreshAttachmentChips];
    }
    AIAssistantSession *session = [AIAssistantSessionStore.sharedStore createSessionWithProviderId:providerId
                                                                                         bindingId:nil
                                                                                           modelId:nil
                                                                                             title:@"新对话"];
    session.connection = AIAssistantSessionConnectionOpening;
    [AIAssistantSessionStore.sharedStore saveSession:session];
    [self showPane:AIAssistantPaneChat];
    [self syncChatFromCurrentSession];
    [self applyConnectionStatusTitle:@"连接中…" clickable:NO tooltip:@"正在打开并绑定 AI 网页"];
    self.statusDot.layer.backgroundColor = NSColor.systemYellowColor.CGColor;
    self.sendButton.enabled = YES; // 连接中也可点，提示词会挂起待发

    id<BrowserAIAssistantSidebarControllerDelegate> del = self.delegate;
    if (![del respondsToSelector:@selector(aiAssistantSidebar:openAndBindProviderId:sessionId:completion:)]) {
        [self applyConnectionStatusTitle:@"未连接" clickable:YES tooltip:@"无法打开网页（无窗口委托）"];
        return;
    }
    __weak typeof(self) weakSelf = self;
    NSString *sid = session.sessionId;
    [del aiAssistantSidebar:self openAndBindProviderId:providerId sessionId:sid completion:^(AIBridgeBinding *binding, NSString *errorDetail) {
        (void)errorDetail;
        AIAssistantSession *s = [AIAssistantSessionStore.sharedStore sessionForId:sid];
        if (!s) return;
        if (!binding) {
            s.connection = AIAssistantSessionConnectionError;
            [AIAssistantSessionStore.sharedStore saveSession:s];
            weakSelf.statusDot.layer.backgroundColor = NSColor.systemRedColor.CGColor;
            [weakSelf reloadUI];
            return;
        }
        binding.sessionId = sid;
        s.bindingId = binding.bindingId;
        s.modelId = binding.modelId;
        s.connection = AIAssistantSessionConnectionReady;
        [AIAssistantSessionStore.sharedStore touchAndPersist:s];
        BrowserAIAssistantPreferences.sharedPreferences.lastModelId = binding.modelId ?: @"";
        [weakSelf reloadUI]; // 内含 flushPendingAutoSendIfNeeded
    }];
}

- (void)focusTabClicked:(id)sender {
    (void)sender;
    AIAssistantSession *s = [self currentSession];
    if (!s.bindingId.length) return;
    [self.delegate aiAssistantSidebar:self focusTabForBindingId:s.bindingId];
}

- (void)autoConnectToggled:(id)sender {
    (void)sender;
    BOOL on = (self.autoConnectCheckbox.state == NSControlStateValueOn);
    BrowserAIAssistantPreferences.sharedPreferences.autoConnect = on;
    if (on) {
        self.autoConnectAttemptedThisShow = NO;
        [self maybeAutoConnectIfNeeded];
        [self scheduleAutoReconnectCountdownIfNeeded];
    } else {
        [self cancelAutoReconnectCountdown];
        [self reloadUI];
    }
}

- (void)connectClicked:(id)sender {
    (void)sender;
    [self cancelAutoReconnectCountdown];
    AIAssistantSession *s = [self currentSession];
    if (!s) {
        NSString *pid = BrowserAIAssistantPreferences.sharedPreferences.lastProviderId ?: @"deepseek";
        [self createSessionWithProviderId:pid];
        return;
    }
    [self reconnectCurrentSession];
}

- (void)reconnectCurrentSession {
    AIAssistantSession *s = [self currentSession];
    if (!s) return;
    if (s.connection == AIAssistantSessionConnectionOpening) return;
    [self cancelAutoReconnectCountdown];
    // 清掉失效 binding，避免 Opening 期间被 prune 当成「标签已死」删掉
    s.bindingId = nil;
    s.modelId = nil;
    s.connection = AIAssistantSessionConnectionOpening;
    [AIAssistantSessionStore.sharedStore saveSession:s];
    [self reloadUI];
    __weak typeof(self) weakSelf = self;
    NSString *sid = s.sessionId;
    NSString *pid = s.providerId.length ? s.providerId : @"deepseek";
    id<BrowserAIAssistantSidebarControllerDelegate> del = self.delegate;
    if (![del respondsToSelector:@selector(aiAssistantSidebar:reopenAndBindProviderId:sessionId:completion:)]) {
        s.connection = AIAssistantSessionConnectionError;
        [AIAssistantSessionStore.sharedStore saveSession:s];
        [self reloadUI];
        return;
    }
    [del aiAssistantSidebar:self reopenAndBindProviderId:pid sessionId:sid completion:^(AIBridgeBinding *binding, NSString *errorDetail) {
        (void)errorDetail;
        AIAssistantSession *sess = [AIAssistantSessionStore.sharedStore sessionForId:sid];
        if (!sess) return;
        if (!binding) {
            sess.connection = AIAssistantSessionConnectionDetached;
            [AIAssistantSessionStore.sharedStore saveSession:sess];
            [weakSelf reloadUI];
            return;
        }
        binding.sessionId = sid;
        sess.bindingId = binding.bindingId;
        sess.modelId = binding.modelId;
        sess.connection = AIAssistantSessionConnectionReady;
        [AIAssistantSessionStore.sharedStore touchAndPersist:sess];
        [weakSelf cancelAutoReconnectCountdown];
        [weakSelf reloadUI]; // 内含 flushPendingAutoSendIfNeeded
    }];
}

/// 打开侧栏或勾选「自动连接」时：无会话则新建并开 DeepSeek；已断线则重连。
- (void)maybeAutoConnectIfNeeded {
    if (!self.visible) return;
    if (!BrowserAIAssistantPreferences.sharedPreferences.autoConnect) return;
    if (self.pane != AIAssistantPaneChat) return;
    if (self.autoConnectAttemptedThisShow) return;

    AIAssistantSession *s = [self currentSession];
    if (!s) {
        self.autoConnectAttemptedThisShow = YES;
        NSString *pid = BrowserAIAssistantPreferences.sharedPreferences.lastProviderId ?: @"deepseek";
        [self createSessionWithProviderId:pid];
        return;
    }
    if (s.connection == AIAssistantSessionConnectionOpening) {
        self.autoConnectAttemptedThisShow = YES;
        return;
    }
    BOOL ready = (s.connection == AIAssistantSessionConnectionReady && s.modelId.length > 0);
    if (ready) {
        self.autoConnectAttemptedThisShow = YES;
        [self cancelAutoReconnectCountdown];
        return;
    }
    self.autoConnectAttemptedThisShow = YES;
    [self reconnectCurrentSession];
}

- (void)cancelAutoReconnectCountdown {
    [self.autoReconnectTimer invalidate];
    self.autoReconnectTimer = nil;
    self.autoReconnectSecondsLeft = 0;
}

/// AI 网页已关且开启自动连接时，启动 5 秒倒计时后重连（侧栏保持打开期间）。
- (void)scheduleAutoReconnectCountdownIfNeeded {
    if (!self.visible) {
        [self cancelAutoReconnectCountdown];
        return;
    }
    if (!BrowserAIAssistantPreferences.sharedPreferences.autoConnect) {
        [self cancelAutoReconnectCountdown];
        return;
    }
    if (self.pane != AIAssistantPaneChat) {
        [self cancelAutoReconnectCountdown];
        return;
    }
    AIAssistantSession *s = [self currentSession];
    if (!s) {
        [self cancelAutoReconnectCountdown];
        return;
    }
    if (s.connection == AIAssistantSessionConnectionOpening) {
        [self cancelAutoReconnectCountdown];
        return;
    }
    BOOL ready = (s.connection == AIAssistantSessionConnectionReady && s.modelId.length > 0);
    if (ready) {
        [self cancelAutoReconnectCountdown];
        return;
    }
    // 已在倒计时则保持，避免 reloadUI 反复重置
    if (self.autoReconnectTimer) return;

    self.autoReconnectSecondsLeft = kAutoReconnectCountdownSeconds;
    __weak typeof(self) weakSelf = self;
    self.autoReconnectTimer = [NSTimer scheduledTimerWithTimeInterval:1.0
                                                             repeats:YES
                                                               block:^(__unused NSTimer *timer) {
        typeof(self) strongSelf = weakSelf;
        if (!strongSelf) return;
        if (!strongSelf.visible
            || !BrowserAIAssistantPreferences.sharedPreferences.autoConnect) {
            [strongSelf cancelAutoReconnectCountdown];
            [strongSelf reloadUI];
            return;
        }
        AIAssistantSession *cur = [strongSelf currentSession];
        BOOL nowReady = (cur.connection == AIAssistantSessionConnectionReady && cur.modelId.length > 0);
        if (nowReady || cur.connection == AIAssistantSessionConnectionOpening) {
            [strongSelf cancelAutoReconnectCountdown];
            [strongSelf reloadUI];
            return;
        }
        strongSelf.autoReconnectSecondsLeft -= 1;
        if (strongSelf.autoReconnectSecondsLeft <= 0) {
            [strongSelf cancelAutoReconnectCountdown];
            if (!cur) {
                NSString *pid = BrowserAIAssistantPreferences.sharedPreferences.lastProviderId ?: @"deepseek";
                [strongSelf createSessionWithProviderId:pid];
            } else {
                [strongSelf reconnectCurrentSession];
            }
            return;
        }
        [strongSelf reloadUI];
    }];
    [[NSRunLoop mainRunLoop] addTimer:self.autoReconnectTimer forMode:NSRunLoopCommonModes];
}

- (void)moreClicked:(id)sender {
    NSButton *btn = (NSButton *)sender;
    NSMenu *menu = [[NSMenu alloc] init];

    NSMenu *recipeMenu = [[NSMenu alloc] init];
    for (AIPageContextRecipe *r in [[AIPageContextRecipeStore sharedStore] allRecipes]) {
        NSMenuItem *it = [[NSMenuItem alloc] initWithTitle:r.title
                                                    action:@selector(runRecipeFromMenu:)
                                             keyEquivalent:@""];
        it.target = self;
        it.representedObject = r.recipeId;
        [recipeMenu addItem:it];
    }
    NSMenuItem *runRecipes = [[NSMenuItem alloc] initWithTitle:@"运行配方" action:nil keyEquivalent:@""];
    runRecipes.submenu = recipeMenu;
    [menu addItem:runRecipes];

    [menu addItemWithTitle:@"管理配方…" action:@selector(manageRecipesClicked:) keyEquivalent:@""];
    menu.itemArray.lastObject.target = self;

    NSMenu *privMenu = [[NSMenu alloc] init];
    NSString *cur = BrowserAIAssistantPreferences.sharedPreferences.pageContextPrivacyMode ?: @"standard";
    NSArray *modes = @[
        @[@"严格（禁 HTML/脚本）", @"strict"],
        @[@"标准（默认）", @"standard"],
        @[@"开发（允许脚本资源）", @"developer"],
    ];
    for (NSArray *m in modes) {
        NSMenuItem *it = [[NSMenuItem alloc] initWithTitle:m[0]
                                                    action:@selector(privacyModeClicked:)
                                             keyEquivalent:@""];
        it.target = self;
        it.representedObject = m[1];
        it.state = [cur isEqualToString:m[1]] ? NSControlStateValueOn : NSControlStateValueOff;
        [privMenu addItem:it];
    }
    NSMenuItem *privItem = [[NSMenuItem alloc] initWithTitle:@"页面上下文隐私" action:nil keyEquivalent:@""];
    privItem.submenu = privMenu;
    [menu addItem:privItem];

    [menu addItem:[NSMenuItem separatorItem]];
    [menu addItemWithTitle:@"导出 Bundle 到剪贴板" action:@selector(exportCurrentBundleToPasteboard) keyEquivalent:@""];
    menu.itemArray.lastObject.target = self;
    [menu addItemWithTitle:@"导出 Bundle 到下载目录" action:@selector(exportCurrentBundleToDownloads) keyEquivalent:@""];
    menu.itemArray.lastObject.target = self;
    [menu addItemWithTitle:@"应用到页面爬虫…" action:@selector(applyCurrentContextToScraperDraft) keyEquivalent:@""];
    menu.itemArray.lastObject.target = self;
    [menu addItemWithTitle:@"点选区域加入引用…" action:@selector(startPickPageSubtreeForCitation) keyEquivalent:@""];
    menu.itemArray.lastObject.target = self;
    [menu addItemWithTitle:@"Regex Lab…" action:@selector(showRegexLab) keyEquivalent:@""];
    menu.itemArray.lastObject.target = self;

    [menu addItem:[NSMenuItem separatorItem]];
    [menu addItemWithTitle:@"导出会话到剪贴板" action:@selector(exportClicked:) keyEquivalent:@""];
    menu.itemArray.lastObject.target = self;
    [menu addItemWithTitle:@"删除当前会话" action:@selector(deleteCurrentClicked:) keyEquivalent:@""];
    menu.itemArray.lastObject.target = self;
    [menu addItem:[NSMenuItem separatorItem]];
    [menu addItemWithTitle:@"打开 AI Bridge…" action:@selector(openBridgeClicked:) keyEquivalent:@""];
    menu.itemArray.lastObject.target = self;
    [NSMenu popUpContextMenu:menu withEvent:NSApp.currentEvent forView:btn];
}

- (void)runRecipeFromMenu:(NSMenuItem *)sender {
    NSString *rid = sender.representedObject;
    if (![rid isKindOfClass:[NSString class]]) return;
    AIPageContextRecipe *r = [[AIPageContextRecipeStore sharedStore] recipeWithId:rid];
    [self presentPageRecipe:rid autoSend:r.autoSend];
}

- (void)privacyModeClicked:(NSMenuItem *)sender {
    NSString *mode = sender.representedObject;
    if (![mode isKindOfClass:[NSString class]]) return;
    BrowserAIAssistantPreferences.sharedPreferences.pageContextPrivacyMode = mode;
    [self refreshPageContextTray];
    [self setStatusTip:[NSString stringWithFormat:@"隐私档：%@", mode]];
}

- (void)manageRecipesClicked:(id)sender {
    (void)sender;
    [[AIPageContextRecipeEditorController sharedController] showEditor];
}

- (void)exportClicked:(id)sender {
    (void)sender;
    AIAssistantSession *s = [self currentSession];
    if (!s) return;
    NSMutableString *out = [NSMutableString string];
    [out appendFormat:@"# %@\n平台: %@\n\n", s.title ?: @"会话", [self providerDisplayName:s.providerId]];
    for (AIAssistantMessage *m in s.messages) {
        [out appendFormat:@"## %@\n%@\n\n", m.role, m.content];
    }
    NSPasteboard *pb = NSPasteboard.generalPasteboard;
    [pb clearContents];
    [pb setString:out forType:NSPasteboardTypeString];
    [self setStatusTip:@"已复制到剪贴板"];
}

- (void)deleteCurrentClicked:(id)sender {
    (void)sender;
    AIAssistantSession *s = [self currentSession];
    if (!s) return;
    [self deleteSessionFromHistory:s];
    [self.historyPopover performClose:nil];
}

- (void)sendOrStopClicked:(id)sender {
    if (self.inFlight) {
        [self cancelClicked:sender];
    } else {
        [self sendClicked:sender];
    }
}

- (void)cancelClicked:(id)sender {
    (void)sender;
    if (!self.inFlight) return;
    [[BrowserAIAssistantClient sharedClient] cancelInFlight];
    // 用户点停止：才清桥接队列；普通 HTTP 取消不会动局域网任务
    [[AIBridgeService sharedService] cancelAllJobs];
    self.inFlight = NO;
    self.inFlightSessionId = nil;
    [self.chatPanel hideThinkingStatus];
    AIAssistantSession *s = [self currentSession];
    if (s) {
        AIAssistantMessage *m = [AIAssistantMessage messageWithRole:@"system" content:@"已取消"];
        [s.messages addObject:m];
        [AIAssistantSessionStore.sharedStore touchAndPersist:s];
        [self.chatPanel appendSystemText:@"已取消"];
    }
    [self reloadUI];
}

#pragma mark - Slash / @ mentions

- (void)textDidChange:(NSNotification *)notification {
    if (notification.object != self.inputView) return;
    if (self.suppressMention) return;
    NSString *text = self.inputView.string ?: @"";
    NSUInteger loc = self.inputView.selectedRange.location;
    if (loc == 0 || loc > text.length) {
        [self.mentionPopover performClose:nil];
        return;
    }
    // 取光标前 token
    NSUInteger start = loc;
    while (start > 0) {
        unichar ch = [text characterAtIndex:start - 1];
        if ([[NSCharacterSet whitespaceAndNewlineCharacterSet] characterIsMember:ch]) break;
        start -= 1;
        if (loc - start > 40) break;
    }
    NSString *token = [text substringWithRange:NSMakeRange(start, loc - start)];
    if ([token hasPrefix:@"/"]) {
        [self showMentionPopoverKind:@"/" query:[token substringFromIndex:1] tokenRange:NSMakeRange(start, loc - start)];
    } else if ([token hasPrefix:@"@"]) {
        [self showMentionPopoverKind:@"@" query:[token substringFromIndex:1] tokenRange:NSMakeRange(start, loc - start)];
    } else {
        [self.mentionPopover performClose:nil];
    }
}

- (void)showMentionPopoverKind:(NSString *)kind query:(NSString *)query tokenRange:(NSRange)tokenRange {
    NSMutableArray<NSDictionary *> *items = [NSMutableArray array];
    NSString *q = query.lowercaseString ?: @"";
    if ([kind isEqualToString:@"/"]) {
        for (AIPageContextRecipe *r in [[AIPageContextRecipeStore sharedStore] allRecipes]) {
            if (q.length &&
                [r.title.lowercaseString rangeOfString:q].location == NSNotFound &&
                [r.recipeId.lowercaseString rangeOfString:q].location == NSNotFound) {
                continue;
            }
            [items addObject:@{ @"title": r.title ?: r.recipeId, @"id": r.recipeId, @"type": @"recipe" }];
        }
    } else {
        AIPageContextBundle *helper = [[AIPageContextBundle alloc] init];
        for (NSString *layerId in [AIPageContextBundle allLayerIds]) {
            NSString *name = [helper displayNameForLayer:layerId];
            if (q.length && [name.lowercaseString rangeOfString:q].location == NSNotFound &&
                [layerId rangeOfString:q].location == NSNotFound) continue;
            if ([layerId isEqualToString:AIPageContextLayerHTML] &&
                !BrowserAIAssistantPreferences.sharedPreferences.pageContextAllowsHTML) continue;
            [items addObject:@{ @"title": [NSString stringWithFormat:@"@%@", name],
                                @"id": layerId, @"type": @"layer" }];
        }
        for (AIPageContextResource *res in self.currentPageBundle.resources) {
            if (res.kind == AIPageContextResourceKindScript &&
                !BrowserAIAssistantPreferences.sharedPreferences.pageContextAllowsScriptResources) continue;
            NSString *label = res.chipLabel;
            if (q.length && [label.lowercaseString rangeOfString:q].location == NSNotFound) continue;
            [items addObject:@{ @"title": [NSString stringWithFormat:@"@%@", label],
                                @"id": res.resourceId ?: @"", @"type": @"resource" }];
            if (items.count > 24) break;
        }
    }
    if (items.count == 0) {
        [self.mentionPopover performClose:nil];
        return;
    }

    NSStackView *stack = [NSStackView stackViewWithViews:@[]];
    stack.orientation = NSUserInterfaceLayoutOrientationVertical;
    stack.spacing = 2;
    stack.edgeInsets = NSEdgeInsetsMake(6, 6, 6, 6);
    NSInteger i = 0;
    for (NSDictionary *item in items) {
        if (i >= 12) break;
        NSButton *b = [NSButton buttonWithTitle:item[@"title"] target:self action:@selector(mentionItemClicked:)];
        b.bezelStyle = NSBezelStyleRecessed;
        b.controlSize = NSControlSizeSmall;
        b.identifier = [NSString stringWithFormat:@"%@|%@|%lu|%lu",
                        item[@"type"], item[@"id"],
                        (unsigned long)tokenRange.location, (unsigned long)tokenRange.length];
        [stack addArrangedSubview:b];
        i += 1;
    }
    NSViewController *vc = [[NSViewController alloc] init];
    vc.view = stack;
    [stack layoutSubtreeIfNeeded];
    vc.preferredContentSize = NSMakeSize(220, MIN(280, 8 + i * 26.0));

    if (!self.mentionPopover) {
        self.mentionPopover = [[NSPopover alloc] init];
        self.mentionPopover.behavior = NSPopoverBehaviorTransient;
    }
    self.mentionPopover.contentViewController = vc;
    NSRect caret = [self.inputView firstRectForCharacterRange:self.inputView.selectedRange actualRange:NULL];
    // firstRect 是屏幕坐标；popover 需要相对 view
    NSRect inWindow = [self.inputView.window convertRectFromScreen:caret];
    NSRect inView = [self.inputView convertRect:inWindow fromView:nil];
    if (NSIsEmptyRect(inView)) inView = NSMakeRect(8, 8, 1, 1);
    [self.mentionPopover showRelativeToRect:inView ofView:self.inputView preferredEdge:NSRectEdgeMaxY];
}

- (void)mentionItemClicked:(NSButton *)sender {
    NSArray *parts = [sender.identifier componentsSeparatedByString:@"|"];
    if (parts.count < 4) return;
    NSString *type = parts[0];
    NSString *oid = parts[1];
    NSUInteger loc = (NSUInteger)[parts[2] integerValue];
    NSUInteger len = (NSUInteger)[parts[3] integerValue];
    [self.mentionPopover performClose:nil];

    self.suppressMention = YES;
    NSString *text = self.inputView.string ?: @"";
    if (loc + len <= text.length) {
        NSString *replacement = @"";
        if ([type isEqualToString:@"recipe"]) {
            // 删掉 /token，再跑配方
            NSMutableString *m = [text mutableCopy];
            [m replaceCharactersInRange:NSMakeRange(loc, len) withString:@""];
            self.inputView.string = m;
            self.suppressMention = NO;
            AIPageContextRecipe *rr = [[AIPageContextRecipeStore sharedStore] recipeWithId:oid];
            [self presentPageRecipe:oid autoSend:rr.autoSend];
            return;
        }
        // @ 层/资源：删 token，挂引用
        NSMutableString *m = [text mutableCopy];
        [m replaceCharactersInRange:NSMakeRange(loc, len) withString:replacement];
        self.inputView.string = m;
    }
    self.suppressMention = NO;

    if ([type isEqualToString:@"layer"]) {
        if (!self.currentPageBundle) {
            [self capturePageContextOnlyUpdatingTray:YES];
            [self setStatusTip:@"请先采集，再使用 @ 引用"];
            return;
        }
        if ([oid isEqualToString:AIPageContextLayerHTML] &&
            !BrowserAIAssistantPreferences.sharedPreferences.pageContextAllowsHTML) {
            [self setStatusTip:@"隐私档禁止 HTML"];
            return;
        }
        [self attachLayer:oid fromBundle:self.currentPageBundle];
        [self reloadCitationChips];
        [self refreshPageContextTray];
        [self setStatusTip:[NSString stringWithFormat:@"已引用 %@", oid]];
    } else if ([type isEqualToString:@"resource"]) {
        AIPageContextResource *res = [self.currentPageBundle resourceWithId:oid];
        if (!res) {
            [self setStatusTip:@"资源不存在，请先采集"];
            return;
        }
        // 复用 checkbox 逻辑
        NSButton *fake = [NSButton checkboxWithTitle:@"" target:nil action:nil];
        fake.identifier = oid;
        fake.state = NSControlStateValueOn;
        [self resourceCheckboxToggled:fake];
    }
}

- (void)sendClicked:(id)sender {
    (void)sender;
    [self.mentionPopover performClose:nil];
    NSString *prompt = [self.inputView.string stringByTrimmingCharactersInSet:NSCharacterSet.whitespaceAndNewlineCharacterSet];
    [self sendPrompt:prompt clearInput:YES];
}

- (void)queuePendingAutoSend:(NSString *)prompt clearInput:(BOOL)clearInput {
    self.hasPendingAutoSend = YES;
    self.pendingAutoSendPrompt = prompt ?: @"";
    self.pendingAutoSendClearInput = clearInput;
    self.pendingAutoSendWaitingPageReady = NO;
}

- (void)clearPendingAutoSend {
    self.hasPendingAutoSend = NO;
    self.pendingAutoSendPrompt = nil;
    self.pendingAutoSendClearInput = NO;
    self.pendingAutoSendWaitingPageReady = NO;
}

/// 会话 Ready 后冲刷挂起发送（冷启动自动连接 / 手动点发送时排队）。
/// 绑定成功 ≠ 网页输入框就绪：先等 document+composer，再真正 send，避免提示词丢失。
- (void)flushPendingAutoSendIfNeeded {
    if (!self.hasPendingAutoSend || self.inFlight) return;
    if (self.pendingAutoSendWaitingPageReady) return;
    AIAssistantSession *s = [self currentSession];
    if (!s || s.connection != AIAssistantSessionConnectionReady || s.modelId.length == 0) {
        return;
    }
    NSString *modelId = s.modelId;
    NSString *sessionId = s.sessionId;
    self.pendingAutoSendWaitingPageReady = YES;
    [self setStatusTip:@"等待 AI 网页就绪后自动发送…"];
    __weak typeof(self) weakSelf = self;
    [AIBridgeService.sharedService waitUntilModelPageReady:modelId
                                                   timeout:60.0
                                                completion:^(BOOL ok, NSString *errorDetail) {
        __strong typeof(weakSelf) strongSelf = weakSelf;
        if (!strongSelf) return;
        strongSelf.pendingAutoSendWaitingPageReady = NO;
        if (!strongSelf.hasPendingAutoSend || strongSelf.inFlight) return;
        AIAssistantSession *cur = [strongSelf currentSession];
        if (!cur || ![cur.sessionId isEqualToString:sessionId]
            || cur.connection != AIAssistantSessionConnectionReady
            || cur.modelId.length == 0) {
            return;
        }
        if (!ok) {
            [strongSelf setStatusTip:errorDetail.length
                                 ? errorDetail
                                 : @"AI 网页未就绪，请打开对话页登录后重试"];
            // 保留挂起内容，便于用户手动再点发送 / 网页加载好后 reloadUI 再冲刷
            return;
        }
        NSString *prompt = strongSelf.pendingAutoSendPrompt ?: @"";
        BOOL clearInput = strongSelf.pendingAutoSendClearInput;
        [strongSelf clearPendingAutoSend];
        [strongSelf sendPrompt:prompt clearInput:clearInput];
    }];
}

- (NSString *)composePromptWithUserText:(NSString *)userText {
    NSString *q = [userText stringByTrimmingCharactersInSet:NSCharacterSet.whitespaceAndNewlineCharacterSet] ?: @"";
    NSMutableString *out = [NSMutableString string];
    if (self.pendingSystemHint.length > 0) {
        [out appendString:self.pendingSystemHint];
        [out appendString:@"\n\n"];
    }
    if (self.citations.count == 0) {
        if (out.length == 0) return q;
        [out appendString:q];
        return out;
    }
    [out appendString:@"以下是用户提供的上下文引用，请结合它们回答后面的问题：\n\n"];
    NSInteger i = 1;
    for (AIAssistantCitation *c in self.citations) {
        [out appendFormat:@"### 引用 %ld\n%@\n\n", (long)i, [c promptBlock]];
        i += 1;
    }
    [out appendString:@"### 用户问题\n"];
    [out appendString:q.length ? q : @"（请根据以上引用作答）"];
    return out;
}

- (void)sendPrompt:(NSString *)prompt clearInput:(BOOL)clearInput {
    if (self.inFlight) return;
    NSString *text = [prompt stringByTrimmingCharactersInSet:NSCharacterSet.whitespaceAndNewlineCharacterSet];
    if (text.length == 0 && self.citations.count == 0 && self.pendingAttachments.count == 0) {
        [self setStatusTip:@"请输入提示词、加入引用或添加附件"];
        return;
    }
    if (self.pendingAttachments.count > 0 && ![self attachmentsSupportedForCurrentSession]) {
        [self setStatusTip:@"当前仅 DeepSeek 网页支持附件"];
        return;
    }
    AIAssistantSession *s = [self currentSession];
    if (!s) {
        self.pendingProviderId = BrowserAIAssistantPreferences.sharedPreferences.lastProviderId ?: @"deepseek";
        self.inputView.string = text;
        [self queuePendingAutoSend:text clearInput:clearInput];
        [self createSessionWithProviderId:self.pendingProviderId];
        [self setStatusTip:@"已创建会话，连接就绪后自动发送"];
        return;
    }
    if (s.connection == AIAssistantSessionConnectionOpening || s.modelId.length == 0) {
        self.inputView.string = text;
        [self queuePendingAutoSend:text clearInput:clearInput];
        // Ready 但无 modelId，或非 Opening 的异常态：主动重连，避免永远排队
        if (s.connection != AIAssistantSessionConnectionOpening) {
            [self reconnectCurrentSession];
        }
        [self setStatusTip:@"连接中，就绪后将自动发送"];
        return;
    }
    if (s.connection != AIAssistantSessionConnectionReady) {
        self.inputView.string = text;
        [self queuePendingAutoSend:text clearInput:clearInput];
        [self reconnectCurrentSession];
        [self setStatusTip:@"正在重连，就绪后将自动发送"];
        return;
    }

    // 仅附件无文案时给模型可读指令（避免「请根据引用作答」占位）
    NSString *apiPrompt = nil;
    if (text.length == 0 && self.citations.count == 0 && self.pendingAttachments.count > 0) {
        apiPrompt = @"请查看附件";
    } else {
        apiPrompt = [self composePromptWithUserText:text];
    }
    self.pendingSystemHint = nil;
    NSMutableArray<NSString *> *attachPaths = [NSMutableArray array];
    NSMutableArray<NSDictionary *> *uiAttachments = [NSMutableArray array];
    NSInteger imageCount = 0;
    NSInteger fileCount = 0;
    for (NSDictionary *att in self.pendingAttachments) {
        NSString *p = att[@"path"];
        NSString *n = att[@"name"] ?: p.lastPathComponent;
        if (p.length == 0) continue;
        [attachPaths addObject:p];
        if ([self pathLooksLikeImageAttachment:p]) {
            NSImage *img = [[NSImage alloc] initWithContentsOfFile:p];
            NSString *preview = [self jpegDataURLFromImage:img maxSide:320];
            if (!preview.length) continue;
            NSMutableDictionary *one = [@{
                @"kind": @"image",
                @"name": n.length ? n : @"image",
                @"path": p,
                @"preview": preview,
            } mutableCopy];
            [uiAttachments addObject:one];
            imageCount += 1;
        } else {
            NSMutableDictionary *one = [@{
                @"kind": @"file",
                @"name": n.length ? n : @"file",
                @"path": p,
            } mutableCopy];
            NSString *icon = [self pngDataURLForFileIconAtPath:p];
            if (icon.length) one[@"icon"] = icon;
            [uiAttachments addObject:one];
            fileCount += 1;
        }
        if (uiAttachments.count >= 10) break;
    }
    // 图片引用：无本地 path，点击时用 data URL 临时文件打开
    for (AIAssistantCitation *c in self.citations) {
        if (c.kind != AIAssistantCitationKindImage || !c.previewImage) continue;
        NSString *preview = [self jpegDataURLFromImage:c.previewImage maxSide:320];
        if (!preview.length) continue;
        [uiAttachments addObject:@{
            @"kind": @"image",
            @"name": c.title.length ? c.title : @"图片引用",
            @"preview": preview,
        }];
        imageCount += 1;
        if (uiAttachments.count >= 10) break;
    }

    NSMutableArray<NSDictionary *> *uiCitations = [NSMutableArray array];
    for (AIAssistantCitation *c in self.citations) {
        NSString *label = c.chipLabel.length ? c.chipLabel : c.kindDisplayName;
        if (label.length == 0) continue;
        NSMutableDictionary *one = [@{ @"label": label } mutableCopy];
        if (c.kindDisplayName.length) one[@"kind"] = c.kindDisplayName;
        [uiCitations addObject:one];
    }

    // 引用以芯片展示，文案只保留用户输入（空则交由气泡芯片/附件表达）
    NSString *displayText = text ?: @"";
    // 非图片附件已用图标条展示，不再把文件名塞进文案

    BOOL firstUser = YES;
    for (AIAssistantMessage *m in s.messages) {
        if ([m.role isEqualToString:@"user"]) { firstUser = NO; break; }
    }
    AIAssistantMessage *userMsg = [AIAssistantMessage messageWithRole:@"user" content:apiPrompt];
    userMsg.displayContent = displayText;
    if (uiCitations.count) userMsg.uiCitations = uiCitations;
    if (uiAttachments.count) userMsg.uiAttachments = uiAttachments;
    // 兼容：仍写 imageDataURLs，旧逻辑可读
    NSMutableArray<NSString *> *legacyImgs = [NSMutableArray array];
    for (NSDictionary *a in uiAttachments) {
        if ([a[@"kind"] isEqual:@"image"] && [a[@"preview"] isKindOfClass:[NSString class]]) {
            [legacyImgs addObject:a[@"preview"]];
        }
    }
    if (legacyImgs.count) userMsg.imageDataURLs = legacyImgs;
    [s.messages addObject:userMsg];
    if (firstUser && [s.title isEqualToString:@"新对话"]) {
        NSString *t = displayText.length
            ? [displayText stringByReplacingOccurrencesOfString:@"\n" withString:@" "]
            : (uiCitations.count
               ? (uiCitations.firstObject[@"label"] ?: @"引用上下文")
               : (imageCount ? @"图片附件" : (fileCount ? @"文件附件" : @"新对话")));
        if (t.length > 24) t = [[t substringToIndex:24] stringByAppendingString:@"…"];
        s.title = t;
        self.titleLabel.stringValue = t;
    }
    [AIAssistantSessionStore.sharedStore touchAndPersist:s];
    [self.chatPanel appendUserText:displayText uiCitations:uiCitations uiAttachments:uiAttachments];
    if (clearInput) {
        self.inputView.string = @"";
        [self.citations removeAllObjects];
        [self.pendingAttachments removeAllObjects];
        [self reloadCitationChips];
        [self refreshAttachmentChips];
        [self refreshPageContextTray];
    }

    NSString *model = s.modelId;
    NSString *sid = s.sessionId;
    BrowserAIAssistantPreferences.sharedPreferences.lastModelId = model;
    self.inFlight = YES;
    self.inFlightSessionId = sid;
    [self reloadUI];
    NSString *thinking = attachPaths.count ? @"正在阅读附件…" : @"正在思考…";
    [self setStatusTip:thinking];
    [self.chatPanel showThinkingStatus:thinking];

    __weak typeof(self) weakSelf = self;
    [[BrowserAIAssistantClient sharedClient] chatWithModel:model
                                                    prompt:apiPrompt
                                           attachmentPaths:attachPaths
                                                completion:^(NSInteger httpStatus, NSString *assistantText, NSString *errorMessage) {
        weakSelf.inFlight = NO;
        weakSelf.inFlightSessionId = nil;
        AIAssistantSession *sess = [AIAssistantSessionStore.sharedStore sessionForId:sid];
        BOOL sameSession = [[weakSelf currentSession].sessionId isEqualToString:sid];
        if (sameSession) {
            [weakSelf.chatPanel hideThinkingStatus];
        }
        if (errorMessage.length) {
            NSString *sys = [NSString stringWithFormat:@"HTTP %ld · %@", (long)httpStatus, errorMessage];
            if (sess) {
                [sess.messages addObject:[AIAssistantMessage messageWithRole:@"system" content:sys]];
                [AIAssistantSessionStore.sharedStore touchAndPersist:sess];
            }
            if (sameSession) {
                [weakSelf.chatPanel appendSystemText:sys];
            }
            [self setStatusTip:errorMessage];
        } else {
            NSString *reply = assistantText ?: @"";
            if (sess) {
                [sess.messages addObject:[AIAssistantMessage messageWithRole:@"assistant" content:reply]];
                [AIAssistantSessionStore.sharedStore touchAndPersist:sess];
            }
            if (sameSession) {
                [weakSelf.chatPanel appendAssistantMarkdown:reply];
            }
            [self setStatusTip:[NSString stringWithFormat:@"完成 · HTTP %ld", (long)httpStatus]];
        }
        [weakSelf reloadUI];
    }];
}

- (void)presentAction:(NSString *)actionKey
              context:(NSString *)context
          pageContext:(BOOL)pageContext
             autoSend:(BOOL)autoSend {
    if (pageContext && [actionKey isEqualToString:BrowserAIAssistantActionSummarize]) {
        [self presentPageRecipe:AIPageContextRecipeIDSummarizePage autoSend:autoSend];
        return;
    }
    [self expandIfCollapsed];
    NSString *prompt = [BrowserAIAssistantPrompts promptForAction:actionKey
                                                          context:context ?: @""
                                                      pageContext:pageContext];
    [self showPane:AIAssistantPaneChat];
    AIAssistantSession *s = [self currentSession];
    if (!s) {
        self.inputView.string = prompt;
        NSString *pid = BrowserAIAssistantPreferences.sharedPreferences.lastProviderId ?: @"deepseek";
        if (autoSend) {
            [self queuePendingAutoSend:prompt clearInput:YES];
        }
        [self createSessionWithProviderId:pid];
        [self setStatusTip:autoSend ? @"已创建会话，连接就绪后自动发送" : @"已创建会话，连接后可发送"];
        return;
    }
    self.inputView.string = prompt;
    [self reloadUI];
    if (autoSend) {
        if (s.connection == AIAssistantSessionConnectionReady && s.modelId.length) {
            [self sendPrompt:prompt clearInput:YES];
        } else {
            [self queuePendingAutoSend:prompt clearInput:YES];
            if (s.connection != AIAssistantSessionConnectionOpening) {
                [self reconnectCurrentSession];
            }
            [self setStatusTip:@"已填入提示，连接就绪后自动发送"];
        }
    } else {
        NSString *title = [BrowserAIAssistantPrompts displayTitleForAction:actionKey pageContext:pageContext];
        [self setStatusTip:[NSString stringWithFormat:@"已填入「%@」，可编辑后发送", title]];
    }
}

- (void)rebuildRecipeButtons {
    if (!self.recipeButtonStack) return;
    NSMutableArray<NSButton *> *btns = [NSMutableArray array];
    NSMutableSet *seenRecipeIds = [NSMutableSet set];
    NSMutableSet *seenSkillIds = [NSMutableSet set];

    // 星标且启用的 Skill → 侧栏快捷行（优先，与面板「常用」一致）
    for (MeoSkill *skill in MeoSkillStore.sharedStore.starredEnabledSkills) {
        if (!skill.skillId.length) continue;
        if ([seenSkillIds containsObject:skill.skillId]) continue;
        if (skill.recipeId.length && [seenRecipeIds containsObject:skill.recipeId]) continue;

        NSButton *b = [NSButton buttonWithTitle:skill.title ?: skill.skillId
                                         target:self
                                         action:@selector(skillShortcutClicked:)];
        b.bezelStyle = NSBezelStyleRounded;
        b.controlSize = NSControlSizeSmall;
        b.identifier = skill.skillId;
        b.toolTip = skill.skillDescription.length ? skill.skillDescription : skill.title;
        [btns addObject:b];
        [seenSkillIds addObject:skill.skillId];
        if (skill.recipeId.length) [seenRecipeIds addObject:skill.recipeId];
    }

    // Recipe 自带 showInSidebar，且尚未被星标 Skill 覆盖
    for (AIPageContextRecipe *r in [[AIPageContextRecipeStore sharedStore] allRecipesSorted]) {
        if (!r.showInSidebar) continue;
        if (r.recipeId.length && [seenRecipeIds containsObject:r.recipeId]) continue;
        NSButton *b = [NSButton buttonWithTitle:r.title ?: r.recipeId
                                         target:self
                                         action:@selector(recipeShortcutClicked:)];
        b.bezelStyle = NSBezelStyleRounded;
        b.controlSize = NSControlSizeSmall;
        b.identifier = r.recipeId;
        b.toolTip = r.systemHint.length
            ? [[r.systemHint substringToIndex:MIN(r.systemHint.length, (NSUInteger)80)]
                   stringByAppendingString:r.systemHint.length > 80 ? @"…" : @""]
            : r.title;
        [btns addObject:b];
        if (r.recipeId.length) [seenRecipeIds addObject:r.recipeId];
    }
    self.recipeButtonStack.buttons = btns;
}

- (void)skillShortcutClicked:(NSButton *)sender {
    NSString *sid = sender.identifier;
    if (!sid.length) return;
    MeoSkill *skill = [MeoSkillStore.sharedStore loadFullSkillWithId:sid];
    if (!skill || !skill.enabled) return;
    [self runSkill:skill];
}

- (void)recipeShortcutClicked:(NSButton *)sender {
    NSString *rid = sender.identifier;
    if (!rid.length) return;
    AIPageContextRecipe *r = [[AIPageContextRecipeStore sharedStore] recipeWithId:rid];
    [self presentPageRecipe:rid autoSend:r.autoSend];
}

- (BOOL)isPageContextCitationKind:(AIAssistantCitationKind)kind {
    switch (kind) {
        case AIAssistantCitationKindPageMeta:
        case AIAssistantCitationKindPageArticle:
        case AIAssistantCitationKindPageOutline:
        case AIAssistantCitationKindPageHTML:
        case AIAssistantCitationKindPageMarkdown:
        case AIAssistantCitationKindResourceScript:
        case AIAssistantCitationKindResourceStyle:
        case AIAssistantCitationKindResourceJSON:
            return YES;
        default:
            return NO;
    }
}

- (BOOL)hasCitationForResourceId:(NSString *)resourceId {
    if (resourceId.length == 0) return NO;
    for (AIAssistantCitation *c in self.citations) {
        if ([c.resourceId isEqualToString:resourceId]) return YES;
    }
    return NO;
}

- (void)removeCitationForResourceId:(NSString *)resourceId {
    if (resourceId.length == 0) return;
    NSIndexSet *idx = [self.citations indexesOfObjectsPassingTest:^BOOL(AIAssistantCitation *obj, NSUInteger i, BOOL *stop) {
        (void)i; (void)stop;
        return [obj.resourceId isEqualToString:resourceId];
    }];
    if (idx.count) [self.citations removeObjectsAtIndexes:idx];
}

- (void)removePageContextCitations {
    NSIndexSet *idx = [self.citations indexesOfObjectsPassingTest:^BOOL(AIAssistantCitation *obj, NSUInteger i, BOOL *stop) {
        (void)i; (void)stop;
        return [self isPageContextCitationKind:obj.kind];
    }];
    if (idx.count) {
        [self.citations removeObjectsAtIndexes:idx];
    }
}

- (void)removeCitationForLayer:(NSString *)layerId {
    NSInteger kind = [AIPageContextPromptBuilder citationKindForLayerId:layerId];
    if (kind < 0) return;
    NSIndexSet *idx = [self.citations indexesOfObjectsPassingTest:^BOOL(AIAssistantCitation *obj, NSUInteger i, BOOL *stop) {
        (void)i; (void)stop;
        return obj.kind == (AIAssistantCitationKind)kind;
    }];
    if (idx.count) [self.citations removeObjectsAtIndexes:idx];
}

- (BOOL)hasCitationForLayer:(NSString *)layerId {
    NSInteger kind = [AIPageContextPromptBuilder citationKindForLayerId:layerId];
    if (kind < 0) return NO;
    for (AIAssistantCitation *c in self.citations) {
        if (c.kind == (AIAssistantCitationKind)kind) return YES;
    }
    return NO;
}

- (void)attachLayer:(NSString *)layerId fromBundle:(AIPageContextBundle *)bundle {
    if (!bundle || layerId.length == 0) return;
    [self removeCitationForLayer:layerId];
    AIAssistantCitation *c = [AIPageContextPromptBuilder citationForLayer:layerId inBundle:bundle recipe:nil];
    if (c) [self.citations addObject:c];
}

- (nullable WKWebView *)currentBrowseWebView {
    id<BrowserAIAssistantSidebarControllerDelegate> del = self.delegate;
    if ([del respondsToSelector:@selector(aiAssistantSidebarCurrentWebView:)]) {
        return [del aiAssistantSidebarCurrentWebView:self];
    }
    return nil;
}

- (nullable NSUUID *)currentBrowseTabID {
    id<BrowserAIAssistantSidebarControllerDelegate> del = self.delegate;
    if ([del respondsToSelector:@selector(aiAssistantSidebarCurrentTabID:)]) {
        return [del aiAssistantSidebarCurrentTabID:self];
    }
    return nil;
}

- (NSString *)currentBrowsePageTitle {
    id<BrowserAIAssistantSidebarControllerDelegate> del = self.delegate;
    if ([del respondsToSelector:@selector(aiAssistantSidebarCurrentPageTitle:)]) {
        NSString *t = [del aiAssistantSidebarCurrentPageTitle:self];
        if (t.length) return t;
    }
    WKWebView *wv = [self currentBrowseWebView];
    if (wv.title.length) return wv.title;
    if (self.currentPageBundle.title.length) return self.currentPageBundle.title;
    return @"当前网页";
}

- (void)setPageContextButtonsEnabled:(BOOL)enabled {
    [self.recipeButtonStack setButtonsEnabled:enabled];
    self.pageContextRecaptureButton.enabled = enabled && !self.pageContextCaptureInFlight;
    self.pageContextAutoRecaptureCheckbox.enabled = YES;
}

- (void)refreshPageContextTray {
    NSUUID *tabID = [self currentBrowseTabID];
    if (tabID && !self.currentPageBundle) {
        self.currentPageBundle = [[AIPageContextStore sharedStore] bundleForTabID:tabID];
    } else if (tabID && self.currentPageBundle &&
               ![self.currentPageBundle.tabID isEqual:tabID]) {
        self.currentPageBundle = [[AIPageContextStore sharedStore] bundleForTabID:tabID];
    } else if (tabID) {
        AIPageContextBundle *stored = [[AIPageContextStore sharedStore] bundleForTabID:tabID];
        if (stored) self.currentPageBundle = stored;
    } else {
        self.currentPageBundle = nil;
    }

    AIPageContextBundle *b = self.currentPageBundle;
    NSString *pageTitle = [self currentBrowsePageTitle];
    if (pageTitle.length > 36) {
        pageTitle = [[pageTitle substringToIndex:36] stringByAppendingString:@"…"];
    }
    NSString *chevron = self.pageContextExpanded ? @"▾" : @"▸";
    NSString *title;
    if (!b) {
        title = [NSString stringWithFormat:@"%@ %@ · 未采集", chevron, pageTitle];
        self.pageContextToggleButton.contentTintColor = NSColor.secondaryLabelColor;
    } else if (b.stale) {
        title = [NSString stringWithFormat:@"%@ %@ · 已过期", chevron, pageTitle];
        if (@available(macOS 10.14, *)) {
            self.pageContextToggleButton.contentTintColor = NSColor.systemOrangeColor;
        }
    } else {
        title = [NSString stringWithFormat:@"%@ %@", chevron, pageTitle];
        if (@available(macOS 10.14, *)) {
            self.pageContextToggleButton.contentTintColor = NSColor.secondaryLabelColor;
        }
    }
    self.pageContextToggleButton.title = title;
    self.pageContextToggleButton.toolTip =
        [NSString stringWithFormat:@"%@\n点击展开资源盘，勾选要引用的层", [self currentBrowsePageTitle]];
    self.pageContextAutoRecaptureCheckbox.state =
        BrowserAIAssistantPreferences.sharedPreferences.pageContextAutoRecapture
            ? NSControlStateValueOn : NSControlStateValueOff;

    for (NSString *layerId in self.layerCheckboxes) {
        NSButton *cb = self.layerCheckboxes[layerId];
        BOOL has = b && [b hasContentForLayer:layerId];
        cb.enabled = has;
        NSString *name = [b ?: [[AIPageContextBundle alloc] init] displayNameForLayer:layerId];
        if (has) {
            NSUInteger n = [b charCountForLayer:layerId];
            if (n >= 1000) {
                cb.title = [NSString stringWithFormat:@"%@（%.1fk）", name, n / 1000.0];
            } else {
                cb.title = [NSString stringWithFormat:@"%@（%lu）", name, (unsigned long)n];
            }
        } else {
            cb.title = name;
        }
        cb.state = [self hasCitationForLayer:layerId] ? NSControlStateValueOn : NSControlStateValueOff;
        if ([layerId isEqualToString:AIPageContextLayerHTML] &&
            !BrowserAIAssistantPreferences.sharedPreferences.pageContextAllowsHTML) {
            cb.enabled = NO;
            cb.toolTip = @"当前隐私档为「严格」，禁止引用 HTML";
        } else {
            cb.toolTip = nil;
        }
    }

    [self rebuildResourceRows];

    self.pageContextPanel.hidden = !self.pageContextExpanded;
    self.pageContextPanelHeightConstraint.constant = self.pageContextExpanded ? kPageContextPanelHeight : 0;
}

- (void)rebuildResourceRows {
    for (NSView *v in [self.resourceStack.arrangedSubviews copy]) {
        [self.resourceStack removeArrangedSubview:v];
        [v removeFromSuperview];
    }
    AIPageContextBundle *b = self.currentPageBundle;
    if (!b.resources.count) {
        NSTextField *empty = [NSTextField labelWithString:@"（无资源或未采集）"];
        empty.font = [NSFont systemFontOfSize:10];
        empty.textColor = NSColor.tertiaryLabelColor;
        [self.resourceStack addArrangedSubview:empty];
        return;
    }
    BOOL allowScript = BrowserAIAssistantPreferences.sharedPreferences.pageContextAllowsScriptResources;
    NSUInteger shown = 0;
    for (AIPageContextResource *res in b.resources) {
        if (shown >= 30) break;
        if (res.kind == AIPageContextResourceKindScript && !allowScript) {
            // 标准/严格：仍列出，但禁用挂载；开发档才可挂 JS
        }
        NSView *row = [self resourceRowForResource:res allowScript:allowScript];
        [self.resourceStack addArrangedSubview:row];
        shown += 1;
    }
}

- (NSView *)resourceRowForResource:(AIPageContextResource *)res allowScript:(BOOL)allowScript {
    NSView *row = [[NSView alloc] initWithFrame:NSZeroRect];
    row.translatesAutoresizingMaskIntoConstraints = NO;

    NSButton *cb = [NSButton checkboxWithTitle:res.chipLabel target:self action:@selector(resourceCheckboxToggled:)];
    cb.translatesAutoresizingMaskIntoConstraints = NO;
    cb.identifier = res.resourceId;
    cb.font = [NSFont systemFontOfSize:10];
    cb.controlSize = NSControlSizeMini;
    cb.state = [self hasCitationForResourceId:res.resourceId] ? NSControlStateValueOn : NSControlStateValueOff;
    BOOL blockedScript = (res.kind == AIPageContextResourceKindScript && !allowScript);
    cb.enabled = !blockedScript;
    if (blockedScript) {
        cb.toolTip = @"将隐私档设为「开发」后可引用脚本";
    } else if (!res.hasTextBody && res.kind != AIPageContextResourceKindImage) {
        cb.toolTip = @"勾选将先加载正文（同源）";
    }

    NSButton *loadBtn = [NSButton buttonWithTitle:res.loading ? @"…" : (res.hasTextBody ? @"已载" : @"加载")
                                           target:self
                                           action:@selector(resourceLoadClicked:)];
    loadBtn.translatesAutoresizingMaskIntoConstraints = NO;
    loadBtn.bezelStyle = NSBezelStyleRounded;
    loadBtn.controlSize = NSControlSizeMini;
    loadBtn.identifier = res.resourceId;
    loadBtn.enabled = res.canFetchSameOrigin && !res.loading && !blockedScript;
    loadBtn.hidden = (res.kind == AIPageContextResourceKindImage) || res.inlineContent;

    [row addSubview:cb];
    [row addSubview:loadBtn];
    [NSLayoutConstraint activateConstraints:@[
        [row.heightAnchor constraintEqualToConstant:20],
        [cb.leadingAnchor constraintEqualToAnchor:row.leadingAnchor],
        [cb.centerYAnchor constraintEqualToAnchor:row.centerYAnchor],
        [cb.trailingAnchor constraintLessThanOrEqualToAnchor:loadBtn.leadingAnchor constant:-4],
        [loadBtn.trailingAnchor constraintEqualToAnchor:row.trailingAnchor],
        [loadBtn.centerYAnchor constraintEqualToAnchor:row.centerYAnchor],
        [row.widthAnchor constraintEqualToConstant:280],
    ]];
    return row;
}

- (void)resourceLoadClicked:(NSButton *)sender {
    NSString *rid = sender.identifier;
    AIPageContextResource *res = [self.currentPageBundle resourceWithId:rid];
    WKWebView *wv = [self currentBrowseWebView];
    if (!res || !wv) return;
    sender.enabled = NO;
    __weak typeof(self) weakSelf = self;
    [[AIPageContextCapturer sharedCapturer] loadTextForResource:res
                                                      inWebView:wv
                                                       maxChars:65536
                                                     completion:^(BOOL ok, NSString *text, NSString *errorMessage) {
        (void)text;
        typeof(self) strongSelf = weakSelf;
        if (!strongSelf) return;
        if (!ok) {
            [self setStatusTip:errorMessage.length ? errorMessage : @"资源加载失败"];
        } else {
            [self setStatusTip:[NSString stringWithFormat:@"已加载 %@", res.chipLabel]];
        }
        [strongSelf refreshPageContextTray];
    }];
}

- (void)resourceCheckboxToggled:(NSButton *)sender {
    NSString *rid = sender.identifier;
    AIPageContextResource *res = [self.currentPageBundle resourceWithId:rid];
    if (!res) {
        sender.state = NSControlStateValueOff;
        return;
    }
    if (res.kind == AIPageContextResourceKindScript &&
        !BrowserAIAssistantPreferences.sharedPreferences.pageContextAllowsScriptResources) {
        sender.state = NSControlStateValueOff;
        [self setStatusTip:@"隐私档「开发」才可引用脚本"];
        return;
    }
    if (sender.state != NSControlStateValueOn) {
        [self removeCitationForResourceId:rid];
        [self reloadCitationChips];
        return;
    }
    void (^attach)(void) = ^{
        [self removeCitationForResourceId:rid];
        AIAssistantCitation *c = [AIPageContextPromptBuilder citationForResource:res inBundle:self.currentPageBundle];
        if (c) [self.citations addObject:c];
        [self reloadCitationChips];
        [self refreshPageContextTray];
    };
    if (!res.hasTextBody && res.kind != AIPageContextResourceKindImage) {
        WKWebView *wv = [self currentBrowseWebView];
        if (!wv) {
            sender.state = NSControlStateValueOff;
            return;
        }
        [self setStatusTip:@"正在加载资源…"];
        __weak typeof(self) weakSelf = self;
        [[AIPageContextCapturer sharedCapturer] loadTextForResource:res
                                                          inWebView:wv
                                                           maxChars:65536
                                                         completion:^(BOOL ok, NSString *text, NSString *errorMessage) {
            (void)text;
            typeof(self) strongSelf = weakSelf;
            if (!strongSelf) return;
            if (!ok) {
                sender.state = NSControlStateValueOff;
                [self setStatusTip:errorMessage.length ? errorMessage : @"加载失败"];
                [strongSelf refreshPageContextTray];
                return;
            }
            attach();
        }];
        return;
    }
    attach();
}

- (void)pageContextToggleClicked:(id)sender {
    (void)sender;
    self.pageContextExpanded = !self.pageContextExpanded;
    [self refreshPageContextTray];
}

- (void)pageContextAutoRecaptureToggled:(NSButton *)sender {
    BrowserAIAssistantPreferences.sharedPreferences.pageContextAutoRecapture =
        (sender.state == NSControlStateValueOn);
}

- (void)pageContextRecaptureClicked:(id)sender {
    (void)sender;
    [self capturePageContextOnlyUpdatingTray:YES];
}

- (BOOL)shouldAutoRecaptureCurrentTab {
    if (!BrowserAIAssistantPreferences.sharedPreferences.pageContextAutoRecapture) return NO;
    if (!self.visible) return NO;
    if (![self currentBrowseWebView]) return NO;
    NSUUID *tabID = [self currentBrowseTabID];
    if (!tabID) return NO;
    if (self.pendingAutoRecaptureTabID && [self.pendingAutoRecaptureTabID isEqual:tabID]) {
        return YES;
    }
    AIPageContextBundle *b = self.currentPageBundle;
    if (!b || b.stale || ![b.tabID isEqual:tabID]) {
        return YES;
    }
    return NO;
}

- (void)autoRecaptureCurrentTabIfNeeded {
    if (![self shouldAutoRecaptureCurrentTab]) return;
    if (self.pageContextCaptureInFlight) return;
    [self capturePageContextOnlyUpdatingTray:YES];
}

- (void)noteSelectedTabDidChange {
    NSUUID *tabID = [self currentBrowseTabID];
    // 切到 AI Bridge 绑定页时不更新 page-context 选中源，避免冲掉文章引用 / 误采聊天页。
    if (!tabID) {
        [self refreshPageContextTray];
        return;
    }
    BOOL changed = (self.lastPageContextTabID != nil) && ![tabID isEqual:self.lastPageContextTabID];
    if (!self.lastPageContextTabID) {
        changed = YES;
    }
    self.lastPageContextTabID = tabID;
    [self refreshPageContextTray];
    if (!changed || !self.visible) {
        if (!changed) self.pendingAutoRecaptureTabID = nil;
        return;
    }
    if (!BrowserAIAssistantPreferences.sharedPreferences.pageContextAutoRecapture) {
        self.pendingAutoRecaptureTabID = nil;
        return;
    }
    // 记下待采标签：真正采集放到标题就绪回调，避免新标签尚在加载时采到空页/旧 stale。
    self.pendingAutoRecaptureTabID = tabID;
    // 若标题已就绪（切回已加载标签），立刻采；否则等 noteSelectedTabTitleDidChange。
    WKWebView *wv = [self currentBrowseWebView];
    if (wv.title.length > 0) {
        [self autoRecaptureCurrentTabIfNeeded];
    }
}

- (void)noteSelectedTabTitleDidChange {
    if (!self.visible) return;
    [self refreshPageContextTray];
    // 标题加载出来后补一次自动重采，清掉切标签后仍显示的「过期」。
    [self autoRecaptureCurrentTabIfNeeded];
}

- (void)pageContextOnlyArticleClicked:(id)sender {
    (void)sender;
    if (!self.currentPageBundle) {
        [self capturePageContextOnlyUpdatingTray:YES];
        return;
    }
    [self removePageContextCitations];
    [self attachLayer:AIPageContextLayerMeta fromBundle:self.currentPageBundle];
    [self attachLayer:AIPageContextLayerArticle fromBundle:self.currentPageBundle];
    [self reloadCitationChips];
    [self refreshPageContextTray];
    [self setStatusTip:@"已改为仅引用页信息 + 正文"];
}

- (void)pageContextAttachAllClicked:(id)sender {
    (void)sender;
    if (!self.currentPageBundle) {
        [self setStatusTip:@"请先采集本页上下文"];
        return;
    }
    NSAlert *alert = [[NSAlert alloc] init];
    alert.messageText = @"引用全部页面层？";
    alert.informativeText = @"将挂上页信息、正文、提纲、HTML、Markdown（若有）。超长内容会自动裁剪，可能影响模型回复质量。";
    [alert addButtonWithTitle:@"引用全部"];
    [alert addButtonWithTitle:@"取消"];
    if ([alert runModal] != NSAlertFirstButtonReturn) return;

    [self removePageContextCitations];
    NSMutableArray<AIAssistantCitation *> *added =
        [[AIPageContextPromptBuilder citationsFromBundle:self.currentPageBundle
                                                  layers:[AIPageContextBundle allLayerIds]
                                                  recipe:nil] mutableCopy];
    NSString *trimNote = [AIPageContextPromptBuilder trimCitations:added toMaxChars:kPageContextPromptBudget];
    [self.citations addObjectsFromArray:added];
    [self reloadCitationChips];
    [self refreshPageContextTray];
    if (trimNote.length) {
        [self setStatusTip:trimNote];
    } else {
        [self setStatusTip:[NSString stringWithFormat:@"已引用 %lu 个页面层", (unsigned long)added.count]];
    }
}

- (void)pageContextLayerToggled:(NSButton *)sender {
    NSString *layerId = sender.identifier;
    if (layerId.length == 0) return;
    if (!self.currentPageBundle) {
        sender.state = NSControlStateValueOff;
        [self setStatusTip:@"请先采集本页上下文"];
        return;
    }
    if (sender.state == NSControlStateValueOn) {
        if ([layerId isEqualToString:AIPageContextLayerHTML]) {
            if (!BrowserAIAssistantPreferences.sharedPreferences.pageContextAllowsHTML) {
                sender.state = NSControlStateValueOff;
                [self setStatusTip:@"隐私档「严格」禁止引用 HTML"];
                return;
            }
            NSAlert *alert = [[NSAlert alloc] init];
            alert.messageText = @"引用整页 HTML？";
            alert.informativeText = @"HTML 通常很长，可能超出模型上下文。确定继续？";
            [alert addButtonWithTitle:@"引用"];
            [alert addButtonWithTitle:@"取消"];
            if ([alert runModal] != NSAlertFirstButtonReturn) {
                sender.state = NSControlStateValueOff;
                return;
            }
        }
        [self attachLayer:layerId fromBundle:self.currentPageBundle];
        NSMutableArray *pageOnly = [NSMutableArray array];
        for (AIAssistantCitation *c in self.citations) {
            if ([self isPageContextCitationKind:c.kind]) [pageOnly addObject:c];
        }
        NSMutableArray *mutablePage = [pageOnly mutableCopy];
        NSString *note = [AIPageContextPromptBuilder trimCitations:mutablePage toMaxChars:kPageContextPromptBudget];
        if (note.length && mutablePage.count < pageOnly.count) {
            // 若裁剪删了当前层，同步 checkbox
            [self removePageContextCitations];
            [self.citations addObjectsFromArray:mutablePage];
            [self setStatusTip:note];
        }
    } else {
        [self removeCitationForLayer:layerId];
    }
    [self reloadCitationChips];
    [self refreshPageContextTray];
}

- (void)capturePageContextOnlyUpdatingTray:(BOOL)updateTray {
    WKWebView *webView = [self currentBrowseWebView];
    NSUUID *tabID = [self currentBrowseTabID];
    if (!webView) {
        [self setStatusTip:@"当前没有可采集的网页标签"];
        return;
    }
    if (self.pageContextCaptureInFlight) return;
    self.pageContextCaptureInFlight = YES;
    [self setStatusTip:@"正在采集页面上下文…"];
    [self setPageContextButtonsEnabled:NO];
    __weak typeof(self) weakSelf = self;
    [[AIPageContextCapturer sharedCapturer] captureFromWebView:webView
                                                         tabID:tabID
                                              maxArticleChars:24000
                                                    completion:^(AIPageContextBundle *bundle, NSString *errorMessage) {
        typeof(self) strongSelf = weakSelf;
        if (!strongSelf) return;
        strongSelf.pageContextCaptureInFlight = NO;
        [strongSelf setPageContextButtonsEnabled:YES];
        NSUUID *nowTab = [strongSelf currentBrowseTabID];
        if (tabID && nowTab && ![tabID isEqual:nowTab]) {
            // 采集期间已切走标签：丢弃过期结果，若仍开启自动重采则对当前页再采一次
            if ([strongSelf.pendingAutoRecaptureTabID isEqual:nowTab]
                || BrowserAIAssistantPreferences.sharedPreferences.pageContextAutoRecapture) {
                strongSelf.pendingAutoRecaptureTabID = nowTab;
            }
            if ([strongSelf shouldAutoRecaptureCurrentTab]) {
                [strongSelf capturePageContextOnlyUpdatingTray:YES];
            } else {
                [strongSelf refreshPageContextTray];
            }
            return;
        }
        if (!bundle) {
            [self setStatusTip:errorMessage.length ? errorMessage : @"采集失败"];
            // 失败仍保留 pending，标题后续变化时可再试
            return;
        }
        strongSelf.currentPageBundle = bundle;
        strongSelf.lastPageContextTabID = tabID ?: nowTab;
        if (tabID && [strongSelf.pendingAutoRecaptureTabID isEqual:tabID]) {
            strongSelf.pendingAutoRecaptureTabID = nil;
        }
        if (updateTray) {
            // 刷新已挂载页层内容
            NSArray *layers = [[strongSelf.citations valueForKey:@"kind"] copy];
            (void)layers;
            NSMutableArray<NSString *> *attached = [NSMutableArray array];
            for (AIAssistantCitation *c in strongSelf.citations) {
                NSString *lid = [AIPageContextPromptBuilder layerIdForCitationKind:c.kind];
                if (lid.length) [attached addObject:lid];
            }
            if (attached.count) {
                [strongSelf removePageContextCitations];
                for (NSString *lid in attached) {
                    [strongSelf attachLayer:lid fromBundle:bundle];
                }
                [strongSelf reloadCitationChips];
            }
            [strongSelf refreshPageContextTray];
            [self setStatusTip:[NSString stringWithFormat:@"已重新采集 · %@", [bundle ageDescription]]];
            if (bundle.articleQuality == AIPageContextArticleQualityLow && bundle.articleWarning.length) {
                [self setStatusTip:bundle.articleWarning];
            }
        }
    }];
}

- (void)presentPageRecipe:(NSString *)recipeId autoSend:(BOOL)autoSend {
    [self presentPageRecipe:recipeId autoSend:autoSend webView:nil tabID:nil];
}

- (void)presentPageRecipe:(NSString *)recipeId
                 autoSend:(BOOL)autoSend
                  webView:(WKWebView *)webView
                    tabID:(NSUUID *)tabID {
    AIPageContextRecipe *recipe = [[AIPageContextRecipeStore sharedStore] recipeWithId:recipeId];
    if (!recipe) {
        [self setStatusTip:@"未知配方"];
        return;
    }
    [self expandIfCollapsed];
    [self showPane:AIAssistantPaneChat];

    WKWebView *sourceView = webView ?: [self currentBrowseWebView];
    NSUUID *sourceTabID = tabID ?: [self currentBrowseTabID];
    if (!sourceView) {
        [self setStatusTip:@"当前没有可采集的网页标签"];
        self.inputView.string = recipe.userPrompt;
        return;
    }
    // 固定 lastPageContextTabID，避免自动连接切到 AI 页后 tray/重采跟丢文章标签。
    if (sourceTabID) {
        self.lastPageContextTabID = sourceTabID;
        self.pendingAutoRecaptureTabID = nil;
    }

    [self setStatusTip:@"正在采集页面正文…"];
    [self setPageContextButtonsEnabled:NO];

    __weak typeof(self) weakSelf = self;
    [[AIPageContextCapturer sharedCapturer] captureFromWebView:sourceView
                                                         tabID:sourceTabID
                                              maxArticleChars:recipe.maxArticleChars
                                                    completion:^(AIPageContextBundle *bundle, NSString *errorMessage) {
        typeof(self) strongSelf = weakSelf;
        if (!strongSelf) return;
        [strongSelf setPageContextButtonsEnabled:YES];
        if (!bundle) {
            [self setStatusTip:errorMessage.length ? errorMessage : @"采集失败"];
            strongSelf.inputView.string = recipe.userPrompt;
            return;
        }
        strongSelf.currentPageBundle = bundle;
        if (sourceTabID) strongSelf.lastPageContextTabID = sourceTabID;
        if (![bundle hasUsableArticle]) {
            [self setStatusTip:@"未能提取到可用正文"];
            strongSelf.inputView.string = recipe.userPrompt;
            [strongSelf refreshPageContextTray];
            return;
        }
        [strongSelf runPreprocessIfNeededForRecipe:recipe
                                           bundle:bundle
                                          webView:sourceView
                                       completion:^(NSArray<AIAssistantCitation *> *extra) {
            [strongSelf finishPresentPageRecipe:recipe
                                         bundle:bundle
                                       autoSend:autoSend
                                  extraCitations:extra];
        }];
    }];
}

/// PC-3：可选页内 preprocess（Recipe.preprocessScript 为 function(input) 函数体）。
- (void)runPreprocessIfNeededForRecipe:(AIPageContextRecipe *)recipe
                                bundle:(AIPageContextBundle *)bundle
                               webView:(WKWebView *)webView
                            completion:(void (^)(NSArray<AIAssistantCitation *> *extra))completion {
    if (!completion) return;
    NSString *scriptBody = recipe.preprocessScript;
    if (scriptBody.length == 0 || !webView) {
        completion(@[]);
        return;
    }
    NSString *article = [bundle effectiveArticleText] ?: @"";
    if (article.length > 8000) article = [article substringToIndex:8000];
    NSDictionary *input = @{
        @"url": bundle.urlString ?: @"",
        @"title": bundle.title ?: @"",
        @"article": article,
        @"outline": bundle.outlineText ?: @"",
    };
    NSData *jsonData = [NSJSONSerialization dataWithJSONObject:input options:0 error:nil];
    NSString *json = jsonData ? [[NSString alloc] initWithData:jsonData encoding:NSUTF8StringEncoding] : @"{}";
    NSString *js = [NSString stringWithFormat:
                    @"(function(){\n"
                    @"  var __meoInput = %@;\n"
                    @"  try {\n"
                    @"    var __meoOut = (function(input){\n%@\n})(__meoInput);\n"
                    @"    if (__meoOut === undefined || __meoOut === null) return {ok:true};\n"
                    @"    return __meoOut;\n"
                    @"  } catch (e) {\n"
                    @"    return {ok:false, error: String(e && e.message ? e.message : e)};\n"
                    @"  }\n"
                    @"})();", json, scriptBody];
    __weak typeof(self) weakSelf = self;
    [webView evaluateJavaScript:js completionHandler:^(id result, NSError *error) {
        typeof(self) strongSelf = weakSelf;
        (void)strongSelf;
        NSMutableArray<AIAssistantCitation *> *extra = [NSMutableArray array];
        if (error) {
            completion(extra);
            return;
        }
        NSDictionary *dict = nil;
        if ([result isKindOfClass:[NSDictionary class]]) {
            dict = (NSDictionary *)result;
        } else if ([result isKindOfClass:[NSString class]] && [(NSString *)result length] > 0) {
            AIAssistantCitation *c = [AIAssistantCitation textCitation:(NSString *)result
                                                             sourceURL:[NSURL URLWithString:bundle.urlString ?: @""]
                                                             pageTitle:bundle.title];
            if (c) [extra addObject:c];
            completion(extra);
            return;
        }
        if (![dict isKindOfClass:[NSDictionary class]]) {
            completion(extra);
            return;
        }
        if ([dict[@"ok"] respondsToSelector:@selector(boolValue)] && ![dict[@"ok"] boolValue]) {
            completion(extra);
            return;
        }
        NSString *extraText = [dict[@"extraText"] isKindOfClass:[NSString class]] ? dict[@"extraText"] : nil;
        if (extraText.length == 0 && [dict[@"text"] isKindOfClass:[NSString class]]) {
            extraText = dict[@"text"];
        }
        if (extraText.length) {
            AIAssistantCitation *c = [AIAssistantCitation textCitation:extraText
                                                             sourceURL:[NSURL URLWithString:bundle.urlString ?: @""]
                                                             pageTitle:bundle.title];
            if (c) [extra addObject:c];
        }
        NSArray *cites = [dict[@"citations"] isKindOfClass:[NSArray class]] ? dict[@"citations"] : nil;
        for (id item in cites) {
            if (![item isKindOfClass:[NSDictionary class]]) continue;
            NSDictionary *cd = (NSDictionary *)item;
            NSString *body = [cd[@"body"] isKindOfClass:[NSString class]] ? cd[@"body"] : nil;
            if (!body.length && [cd[@"text"] isKindOfClass:[NSString class]]) body = cd[@"text"];
            if (!body.length) continue;
            NSString *title = [cd[@"title"] isKindOfClass:[NSString class]] ? cd[@"title"] : @"预处理";
            AIAssistantCitation *c = [AIAssistantCitation textCitation:body
                                                             sourceURL:[NSURL URLWithString:bundle.urlString ?: @""]
                                                             pageTitle:title];
            if (c) [extra addObject:c];
            if (extra.count >= 8) break;
        }
        completion(extra);
    }];
}

- (void)finishPresentPageRecipe:(AIPageContextRecipe *)recipe
                         bundle:(AIPageContextBundle *)bundle
                       autoSend:(BOOL)autoSend
                  extraCitations:(NSArray<AIAssistantCitation *> *)extra {
    [self removePageContextCitations];
    NSMutableArray<NSString *> *layers = [recipe.autoAttachLayers mutableCopy] ?: [NSMutableArray array];
    if (!BrowserAIAssistantPreferences.sharedPreferences.pageContextAllowsHTML) {
        [layers removeObject:AIPageContextLayerHTML];
    }
    NSMutableArray<AIAssistantCitation *> *pageCites =
        [[AIPageContextPromptBuilder citationsFromBundle:bundle layers:layers recipe:recipe] mutableCopy];
    if (extra.count) [pageCites addObjectsFromArray:extra];
    NSString *trimNote = [AIPageContextPromptBuilder trimCitations:pageCites toMaxChars:kPageContextPromptBudget];
    [self.citations addObjectsFromArray:pageCites];
    [self reloadCitationChips];
    [self refreshPageContextTray];

    NSString *hint = recipe.systemHint ?: @"";
    if (self.pendingSkillReferencesSuffix.length) {
        hint = [hint stringByAppendingString:self.pendingSkillReferencesSuffix];
        self.pendingSkillReferencesSuffix = nil;
    }
    self.pendingSystemHint = hint.length ? hint : nil;
    NSString *prompt = recipe.userPrompt ?: @"";
    if ([recipe.recipeId isEqualToString:AIPageContextRecipeIDRegexExtract] &&
        self.pendingRegexPatternOverride.length) {
        NSString *pat = self.pendingRegexPatternOverride;
        self.pendingRegexPatternOverride = nil;
        NSRange mark = [prompt rangeOfString:@"正则：\n"];
        if (mark.location != NSNotFound) {
            prompt = [[prompt substringToIndex:NSMaxRange(mark)] stringByAppendingFormat:@"%@\n", pat];
        } else {
            prompt = [prompt stringByAppendingFormat:@"\n正则：\n%@\n", pat];
        }
    }
    self.inputView.string = prompt;

    NSString *warn = bundle.articleWarning ?: @"";
    if (trimNote.length) {
        [self setStatusTip:trimNote];
    } else if (bundle.articleQuality == AIPageContextArticleQualityLow && warn.length) {
        [self setStatusTip:warn];
    } else {
        [self setStatusTip:[NSString stringWithFormat:@"已引用正文（%lu 字）",
             (unsigned long)[bundle effectiveArticleText].length]];
    }

    AIAssistantSession *s = [self currentSession];
    if (!s) {
        NSString *pid = BrowserAIAssistantPreferences.sharedPreferences.lastProviderId ?: @"deepseek";
        if (autoSend) {
            [self queuePendingAutoSend:prompt clearInput:YES];
        }
        [self createSessionWithProviderId:pid];
        [self setStatusTip:autoSend
            ? @"已采集正文并创建会话，连接就绪后自动发送"
            : @"已采集正文并创建会话，网页就绪后请发送"];
        return;
    }
    [self reloadUI];
    [self refreshPageContextTray];
    if (autoSend) {
        if (s.connection == AIAssistantSessionConnectionReady && s.modelId.length) {
            [self sendPrompt:prompt clearInput:YES];
        } else {
            [self queuePendingAutoSend:prompt clearInput:YES];
            if (s.connection != AIAssistantSessionConnectionOpening) {
                [self reconnectCurrentSession];
            }
            [self setStatusTip:@"已采集正文，连接就绪后自动发送"];
        }
    } else {
        NSString *msg = [NSString stringWithFormat:@"已填入「%@」，可编辑后发送", recipe.title];
        if (bundle.articleQuality == AIPageContextArticleQualityLow && warn.length) {
            msg = [NSString stringWithFormat:@"%@ · %@", warn, msg];
        }
        [self setStatusTip:msg];
    }
}

#pragma mark - Page Context PC-3 Actions

- (void)withCurrentOrCapturedBundle:(void (^)(AIPageContextBundle *_Nullable bundle, NSString *_Nullable error))block {
    if (!block) return;
    if (self.currentPageBundle && [self.currentPageBundle hasUsableArticle]) {
        block(self.currentPageBundle, nil);
        return;
    }
    WKWebView *webView = [self currentBrowseWebView];
    NSUUID *tabID = [self currentBrowseTabID];
    if (!webView) {
        block(nil, @"当前没有可采集的网页标签");
        return;
    }
    [self setStatusTip:@"正在采集页面…"];
    __weak typeof(self) weakSelf = self;
    [[AIPageContextCapturer sharedCapturer] captureFromWebView:webView
                                                         tabID:tabID
                                              maxArticleChars:24000
                                                    completion:^(AIPageContextBundle *bundle, NSString *errorMessage) {
        typeof(self) strongSelf = weakSelf;
        if (!strongSelf) return;
        if (bundle) strongSelf.currentPageBundle = bundle;
        [strongSelf refreshPageContextTray];
        block(bundle, bundle ? nil : (errorMessage.length ? errorMessage : @"采集失败"));
    }];
}

- (void)exportCurrentBundleToPasteboard {
    [self withCurrentOrCapturedBundle:^(AIPageContextBundle *bundle, NSString *error) {
        if (!bundle) {
            [self setStatusTip:error ?: @"无 Bundle 可导出"];
            return;
        }
        [AIPageContextBundleExporter copyBundleJSONToPasteboard:bundle];
        [self setStatusTip:@"已复制 Bundle JSON（摘要，无正文全文）到剪贴板"];
    }];
}

- (void)exportCurrentBundleToDownloads {
    [self withCurrentOrCapturedBundle:^(AIPageContextBundle *bundle, NSString *error) {
        if (!bundle) {
            [self setStatusTip:error ?: @"无 Bundle 可导出"];
            return;
        }
        NSURL *dirURL = [BrowserDownloadManager.sharedManager downloadDirectoryURL];
        NSString *dir = dirURL.path;
        if (dir.length == 0) {
            dir = [NSHomeDirectory() stringByAppendingPathComponent:@"Downloads"];
        }
        NSError *err = nil;
        NSString *path = [AIPageContextBundleExporter exportBundle:bundle toDirectory:dir error:&err];
        if (!path) {
            [self setStatusTip:err.localizedDescription ?: @"导出失败"];
            return;
        }
        [self setStatusTip:[NSString stringWithFormat:@"已导出 %@", path.lastPathComponent]];
        [[NSWorkspace sharedWorkspace] activateFileViewerSelectingURLs:@[ [NSURL fileURLWithPath:path] ]];
    }];
}

- (void)applyCurrentContextToScraperDraft {
    __weak typeof(self) weakSelf = self;
    [self withCurrentOrCapturedBundle:^(AIPageContextBundle *bundle, NSString *error) {
        typeof(self) strongSelf = weakSelf;
        if (!strongSelf) return;
        if (!bundle) {
            [self setStatusTip:error ?: @"无 Bundle 可导入爬虫"];
            return;
        }
        id recipe = [AIPageContextScraperBridge draftRecipeFromBundle:bundle
                                                          pickResult:strongSelf.lastPagePickResult];
        id<BrowserAIAssistantSidebarControllerDelegate> del = strongSelf.delegate;
        if ([del respondsToSelector:@selector(aiAssistantSidebar:applyScraperDraftRecipe:)]) {
            [del aiAssistantSidebar:strongSelf applyScraperDraftRecipe:recipe];
            [self setStatusTip:strongSelf.lastPagePickResult
                ? @"已打开页面爬虫并套用点选草稿"
                : @"已打开页面爬虫并套用草稿"];
        } else {
            [self setStatusTip:@"无法打开页面爬虫"];
        }
    }];
}

- (void)startPickPageSubtreeForCitation {
    WKWebView *webView = [self currentBrowseWebView];
    if (!webView) {
        [self setStatusTip:@"当前没有可点选的网页"];
        return;
    }
    [self showPane:AIAssistantPaneChat];
    [self setStatusTip:@"请在页面上点选要引用的区域（Esc 取消）…"];
    __weak typeof(self) weakSelf = self;
    [BrowserScraperElementPicker startPickingInWebView:webView
                                                  mode:BrowserScraperPickModeContainer
                                            completion:^(NSDictionary *result, BOOL cancelled) {
        typeof(self) strongSelf = weakSelf;
        if (!strongSelf) return;
        if (cancelled || !result) {
            [self setStatusTip:@"已取消点选"];
            return;
        }
        NSString *path = [result[@"absolutePath"] isKindOfClass:[NSString class]] ? result[@"absolutePath"] : nil;
        if (!path.length && [result[@"cssPath"] isKindOfClass:[NSString class]]) {
            path = result[@"cssPath"];
        }
        if (!path.length) {
            [self setStatusTip:@"未能解析点选路径"];
            return;
        }
        NSString *nameHint = [result[@"nameHint"] isKindOfClass:[NSString class]] ? result[@"nameHint"] : @"";
        NSString *tag = [result[@"tagName"] isKindOfClass:[NSString class]] ? result[@"tagName"] : @"区域";
        NSString *pathJSON = [[NSString alloc] initWithData:[NSJSONSerialization dataWithJSONObject:path options:0 error:nil]
                                                   encoding:NSUTF8StringEncoding] ?: @"\"\"";
        NSString *fetchJS = [NSString stringWithFormat:
                             @"(function(){\n"
                             @"  var p = %@;\n"
                             @"  var el = null;\n"
                             @"  try { el = document.querySelector(p); } catch (e) { el = null; }\n"
                             @"  if (!el) return null;\n"
                             @"  var text = (el.innerText || el.textContent || '').trim();\n"
                             @"  if (text.length > 50000) text = text.slice(0, 50000);\n"
                             @"  var html = '';\n"
                             @"  try { html = String(el.outerHTML || '').slice(0, 60000); } catch (e2) {}\n"
                             @"  return { text: text, html: html, tag: (el.tagName || '').toLowerCase() };\n"
                             @"})();", pathJSON];
        [webView evaluateJavaScript:fetchJS completionHandler:^(id payload, NSError *error) {
            typeof(self) s2 = weakSelf;
            if (!s2) return;
            NSString *text = nil;
            NSString *html = nil;
            if ([payload isKindOfClass:[NSDictionary class]]) {
                text = [payload[@"text"] isKindOfClass:[NSString class]] ? payload[@"text"] : nil;
                html = [payload[@"html"] isKindOfClass:[NSString class]] ? payload[@"html"] : nil;
            }
            if (!text.length) {
                text = [result[@"textSample"] isKindOfClass:[NSString class]] ? result[@"textSample"] : @"";
            }
            if (!text.length && !html.length) {
                [self setStatusTip:error.localizedDescription ?: @"点选区域无可用文本"];
                return;
            }
            NSString *pageTitle = s2.currentPageBundle.title;
            NSString *pageURL = s2.currentPageBundle.urlString;
            if (!pageURL.length) {
                pageURL = webView.URL.absoluteString;
                pageTitle = webView.title;
            }
            NSString *chipTitle = nameHint.length ? nameHint
                : [NSString stringWithFormat:@"点选 · %@", tag.length ? tag : @"区域"];
            NSMutableString *body = [NSMutableString string];
            [body appendFormat:@"【DOM 区域】%@\n选择器：%@\n\n", chipTitle, path];
            if (text.length) {
                [body appendString:text];
            } else if (html.length) {
                [body appendString:html];
            }
            AIAssistantCitation *c = [AIAssistantCitation textCitation:body
                                                             sourceURL:[NSURL URLWithString:pageURL ?: @""]
                                                             pageTitle:pageTitle.length ? pageTitle : chipTitle];
            if (c) {
                [s2.citations addObject:c];
                [s2 reloadCitationChips];
            }
            // 可选：同时预填爬虫草稿（不强制打开）
            s2.lastPagePickResult = result;
            [self setStatusTip:[NSString stringWithFormat:@"已加入点选引用（%lu 字）· 可用 ⋯ → 应用到页面爬虫",
                 (unsigned long)text.length]];
        }];
    }];
}

- (void)showRegexLab {
    AIPageContextBundle *bundle = self.currentPageBundle;
    NSString *source = bundle ? [bundle effectiveArticleText] : @"";
    if (source.length == 0) {
        source = self.inputView.string ?: @"";
    }
    if (source.length == 0) {
        [self setStatusTip:@"请先采集页面或粘贴待匹配文本"];
        return;
    }

    NSAlert *alert = [[NSAlert alloc] init];
    alert.messageText = @"Regex Lab";
    alert.informativeText = @"对当前正文（或输入框文本）做本地正则预览；确认后可填入「按正则提取」配方。";

    NSView *box = [[NSView alloc] initWithFrame:NSMakeRect(0, 0, 420, 120)];
    SBTextField *patternField = [SBTextField standardField];
    patternField.frame = NSMakeRect(0, 88, 420, 24);
    patternField.placeholderString = @"正则，例如 \\d{4}-\\d{2}-\\d{2}";
    NSString *existing = self.inputView.string ?: @"";
    NSRange r = [existing rangeOfString:@"正则：\n"];
    if (r.location != NSNotFound) {
        NSString *tail = [existing substringFromIndex:NSMaxRange(r)];
        NSString *line = [[tail componentsSeparatedByCharactersInSet:[NSCharacterSet newlineCharacterSet]] firstObject];
        if (line.length) patternField.stringValue = line;
    }
    NSTextField *hint = [NSTextField labelWithString:
                         [NSString stringWithFormat:@"样本：%lu 字（取前 2 万）", (unsigned long)MIN(source.length, (NSUInteger)20000)]];
    hint.frame = NSMakeRect(0, 60, 420, 18);
    hint.textColor = NSColor.secondaryLabelColor;
    hint.font = [NSFont systemFontOfSize:11];
    SBTextField *previewField = [SBTextField standardField];
    previewField.frame = NSMakeRect(0, 0, 420, 52);
    previewField.editable = NO;
    previewField.selectable = YES;
    previewField.placeholderString = @"匹配预览";
    [box addSubview:patternField];
    [box addSubview:hint];
    [box addSubview:previewField];
    alert.accessoryView = box;
    [alert addButtonWithTitle:@"预览"];
    [alert addButtonWithTitle:@"填入配方"];
    [alert addButtonWithTitle:@"关闭"];

    // 循环：预览可反复点
    while (YES) {
        NSModalResponse resp = [alert runModal];
        NSString *pat = [patternField.stringValue stringByTrimmingCharactersInSet:NSCharacterSet.whitespaceAndNewlineCharacterSet];
        if (resp == NSAlertThirdButtonReturn) return;
        if (pat.length == 0) {
            previewField.stringValue = @"请输入正则";
            continue;
        }
        NSError *rxErr = nil;
        NSRegularExpression *rx = [NSRegularExpression regularExpressionWithPattern:pat
                                                                            options:NSRegularExpressionCaseInsensitive
                                                                              error:&rxErr];
        if (!rx) {
            previewField.stringValue = rxErr.localizedDescription ?: @"正则无效";
            if (resp == NSAlertSecondButtonReturn) continue;
            continue;
        }
        NSString *hay = source.length > 20000 ? [source substringToIndex:20000] : source;
        NSArray<NSTextCheckingResult *> *matches =
            [rx matchesInString:hay options:0 range:NSMakeRange(0, hay.length)];
        NSMutableArray<NSString *> *hits = [NSMutableArray array];
        NSMutableSet<NSString *> *seen = [NSMutableSet set];
        for (NSTextCheckingResult *m in matches) {
            if (m.range.length == 0) continue;
            NSString *hit = [hay substringWithRange:m.range];
            if ([seen containsObject:hit]) continue;
            [seen addObject:hit];
            [hits addObject:hit];
            if (hits.count >= 30) break;
        }
        NSString *preview = hits.count
            ? [NSString stringWithFormat:@"%lu 命中（去重展示 %lu）：\n%@",
               (unsigned long)matches.count, (unsigned long)hits.count, [hits componentsJoinedByString:@" · "]]
            : @"无匹配";
        previewField.stringValue = preview;
        if (resp == NSAlertFirstButtonReturn) {
            continue; // 预览后再弹
        }
        if (resp == NSAlertSecondButtonReturn) {
            self.pendingRegexPatternOverride = pat;
            [self presentPageRecipe:AIPageContextRecipeIDRegexExtract autoSend:NO];
            [self setStatusTip:[NSString stringWithFormat:@"正在采集并填入正则（本地预览 %lu 命中）…",
                 (unsigned long)matches.count]];
            return;
        }
    }
}

#pragma mark - Citations

- (NSString *)stringValueFromPayload:(NSDictionary *)payload key:(NSString *)key {
    id v = payload[key];
    if ([v isKindOfClass:[NSString class]]) return v;
    if ([v isKindOfClass:[NSNumber class]]) return [(NSNumber *)v stringValue];
    return @"";
}

- (nullable NSImage *)imageFromDataURLString:(NSString *)dataURL {
    if (dataURL.length == 0 || ![dataURL hasPrefix:@"data:"]) {
        return nil;
    }
    NSRange comma = [dataURL rangeOfString:@","];
    if (comma.location == NSNotFound || comma.location + 1 >= dataURL.length) {
        return nil;
    }
    NSString *b64 = [dataURL substringFromIndex:comma.location + 1];
    NSData *data = [[NSData alloc] initWithBase64EncodedString:b64
                                                       options:NSDataBase64DecodingIgnoreUnknownCharacters];
    if (data.length == 0) {
        return nil;
    }
    return [[NSImage alloc] initWithData:data];
}

/// 对话气泡用 JPEG data URL；最长边限制，控制会话持久化体积。
- (nullable NSString *)jpegDataURLFromImage:(NSImage *)image maxSide:(CGFloat)maxSide {
    if (!image) return nil;
    NSSize src = image.size;
    if (src.width < 1 || src.height < 1) {
        NSArray *reps = image.representations;
        for (NSImageRep *rep in reps) {
            if (rep.pixelsWide > 0 && rep.pixelsHigh > 0) {
                src = NSMakeSize(rep.pixelsWide, rep.pixelsHigh);
                break;
            }
        }
    }
    if (src.width < 1 || src.height < 1) return nil;
    CGFloat longest = MAX(src.width, src.height);
    CGFloat scale = longest > maxSide ? (maxSide / longest) : 1.0;
    NSInteger w = MAX(1, (NSInteger)floor(src.width * scale));
    NSInteger h = MAX(1, (NSInteger)floor(src.height * scale));
    NSBitmapImageRep *rep = [[NSBitmapImageRep alloc]
        initWithBitmapDataPlanes:NULL
                      pixelsWide:w
                      pixelsHigh:h
                   bitsPerSample:8
                 samplesPerPixel:4
                        hasAlpha:YES
                        isPlanar:NO
                  colorSpaceName:NSCalibratedRGBColorSpace
                     bytesPerRow:0
                    bitsPerPixel:0];
    if (!rep) return nil;
    NSGraphicsContext *ctx = [NSGraphicsContext graphicsContextWithBitmapImageRep:rep];
    if (!ctx) return nil;
    [NSGraphicsContext saveGraphicsState];
    [NSGraphicsContext setCurrentContext:ctx];
    [[NSColor clearColor] set];
    NSRectFill(NSMakeRect(0, 0, w, h));
    [image drawInRect:NSMakeRect(0, 0, w, h)
             fromRect:NSZeroRect
            operation:NSCompositingOperationSourceOver
             fraction:1.0
       respectFlipped:YES
                hints:@{ NSImageHintInterpolation: @(NSImageInterpolationHigh) }];
    [NSGraphicsContext restoreGraphicsState];
    NSData *jpeg = [rep representationUsingType:NSBitmapImageFileTypeJPEG
                                     properties:@{ NSImageCompressionFactor: @0.72 }];
    if (jpeg.length == 0 || jpeg.length > 450 * 1024) return nil;
    NSString *b64 = [jpeg base64EncodedStringWithOptions:0];
    if (b64.length == 0) return nil;
    return [NSString stringWithFormat:@"data:image/jpeg;base64,%@", b64];
}

- (BOOL)pathLooksLikeImageAttachment:(NSString *)path {
    NSString *ext = path.pathExtension.lowercaseString ?: @"";
    static NSSet<NSString *> *exts;
    static dispatch_once_t once;
    dispatch_once(&once, ^{
        exts = [NSSet setWithArray:@[
            @"png", @"jpg", @"jpeg", @"gif", @"webp", @"bmp",
            @"tif", @"tiff", @"heic", @"heif"
        ]];
    });
    return [exts containsObject:ext];
}

/// Finder/系统文件类型图标 → 小 PNG data URL，供对话气泡使用
- (nullable NSString *)pngDataURLForFileIconAtPath:(NSString *)path {
    if (path.length == 0) return nil;
    NSImage *icon = [[NSWorkspace sharedWorkspace] iconForFile:path];
    if (!icon) {
        icon = MeoIconForFilenameExtension(path.pathExtension);
    }
    if (!icon) return nil;
    NSInteger side = 64;
    NSBitmapImageRep *rep = [[NSBitmapImageRep alloc]
        initWithBitmapDataPlanes:NULL
                      pixelsWide:side
                      pixelsHigh:side
                   bitsPerSample:8
                 samplesPerPixel:4
                        hasAlpha:YES
                        isPlanar:NO
                  colorSpaceName:NSCalibratedRGBColorSpace
                     bytesPerRow:0
                    bitsPerPixel:0];
    if (!rep) return nil;
    NSGraphicsContext *ctx = [NSGraphicsContext graphicsContextWithBitmapImageRep:rep];
    if (!ctx) return nil;
    [NSGraphicsContext saveGraphicsState];
    [NSGraphicsContext setCurrentContext:ctx];
    [[NSColor clearColor] set];
    NSRectFill(NSMakeRect(0, 0, side, side));
    [icon drawInRect:NSMakeRect(0, 0, side, side)
            fromRect:NSZeroRect
           operation:NSCompositingOperationSourceOver
            fraction:1.0
      respectFlipped:YES
               hints:@{ NSImageHintInterpolation: @(NSImageInterpolationHigh) }];
    [NSGraphicsContext restoreGraphicsState];
    NSData *png = [rep representationUsingType:NSBitmapImageFileTypePNG properties:@{}];
    if (png.length == 0 || png.length > 80 * 1024) return nil;
    NSString *b64 = [png base64EncodedStringWithOptions:0];
    if (b64.length == 0) return nil;
    return [NSString stringWithFormat:@"data:image/png;base64,%@", b64];
}

- (void)applyPreviewImage:(NSImage *)image forImageURLString:(NSString *)imageURL {
    if (!image) return;
    if (imageURL.length > 0) {
        for (AIAssistantCitation *c in self.citations) {
            if (c.kind == AIAssistantCitationKindImage &&
                [c.url.absoluteString isEqualToString:imageURL]) {
                c.previewImage = image;
                [self reloadCitationChips];
                return;
            }
        }
    }
    for (AIAssistantCitation *c in [self.citations reverseObjectEnumerator]) {
        if (c.kind == AIAssistantCitationKindImage && !c.previewImage) {
            c.previewImage = image;
            [self reloadCitationChips];
            return;
        }
    }
}

- (void)applyPreviewDataURL:(NSString *)dataURL forImageURLString:(NSString *)imageURL {
    [self applyPreviewImage:[self imageFromDataURLString:dataURL] forImageURLString:imageURL];
}

- (void)addCitationFromPayload:(NSDictionary *)payload {
    [self expandIfCollapsed];
    [self showPane:AIAssistantPaneChat];
    NSString *kind = [self stringValueFromPayload:payload key:@"kind"];
    NSString *url = [self stringValueFromPayload:payload key:@"url"];
    NSString *title = [self stringValueFromPayload:payload key:@"title"];
    NSString *text = [self stringValueFromPayload:payload key:@"text"];
    NSString *thumb = [self stringValueFromPayload:payload key:@"thumb"];

    NSString *pageURL = [self stringValueFromPayload:payload key:@"pageURL"];
    NSString *pageTitle = [self stringValueFromPayload:payload key:@"pageTitle"];

    AIAssistantCitation *citation = nil;
    if ([kind isEqualToString:@"text"] || (text.length > 0 && ![kind isEqualToString:@"url"]
                                           && ![kind isEqualToString:@"image"]
                                           && ![kind isEqualToString:@"file"]
                                           && ![kind isEqualToString:@"link"]
                                           && url.length == 0)) {
        NSURL *sourceURL = url.length ? [NSURL URLWithString:url] : nil;
        citation = [AIAssistantCitation textCitation:(text.length ? text : title)
                                           sourceURL:sourceURL
                                           pageTitle:title];
    } else {
        citation = [AIAssistantCitation citationWithURLString:url.length ? url : text
                                                        title:title
                                                         hint:kind
                                                sourcePageURL:pageURL
                                              sourcePageTitle:pageTitle];
    }
    if (!citation) {
        [self setStatusTip:@"无法加入引用"];
        return;
    }

    // 去重：同选区文本 / 同非文本 URL 不重复加（划词可与同页「网页」引用并存）
    for (AIAssistantCitation *existing in self.citations) {
        if (citation.kind == AIAssistantCitationKindText &&
            existing.kind == AIAssistantCitationKindText &&
            [existing.body isEqualToString:citation.body]) {
            [self setStatusTip:@"该引用已在列表中"];
            [self focusAssistantInput];
            return;
        }
        if (citation.kind != AIAssistantCitationKindText &&
            existing.kind != AIAssistantCitationKindText &&
            citation.url && existing.url &&
            [existing.url.absoluteString isEqualToString:citation.url.absoluteString]) {
            // 已有同图：若新 payload 带缩略图则补上
            if (existing.kind == AIAssistantCitationKindImage && !existing.previewImage) {
                NSImage *fromThumb = [self imageFromDataURLString:thumb];
                if (!fromThumb && [url hasPrefix:@"data:image"]) {
                    fromThumb = [self imageFromDataURLString:url];
                }
                if (fromThumb) {
                    existing.previewImage = fromThumb;
                    [self reloadCitationChips];
                } else {
                    [self loadThumbnailForCitation:existing];
                }
            }
            [self setStatusTip:@"该引用已在列表中"];
            [self focusAssistantInput];
            return;
        }
    }

    if (citation.kind == AIAssistantCitationKindImage) {
        NSImage *fromThumb = [self imageFromDataURLString:thumb];
        if (!fromThumb && [url hasPrefix:@"data:image"]) {
            fromThumb = [self imageFromDataURLString:url];
        }
        if (fromThumb) {
            citation.previewImage = fromThumb;
        }
    }

    [self.citations addObject:citation];
    [self reloadCitationChips];
    if (citation.kind == AIAssistantCitationKindImage && citation.url && !citation.previewImage) {
        [self loadThumbnailForCitation:citation];
    }
    if (!self.currentSession) {
        NSString *pid = BrowserAIAssistantPreferences.sharedPreferences.lastProviderId ?: @"deepseek";
        [self createSessionWithProviderId:pid];
    }
    if (citation.kind == AIAssistantCitationKindImage) {
        NSString *img = citation.url.absoluteString ?: @"";
        NSString *page = citation.sourcePageURL.absoluteString ?: @"";
        if (img.length && page.length) {
            [self setStatusTip:@"已加入图片引用（含图片网址与网页地址）"];
        } else if (img.length) {
            [self setStatusTip:@"已加入图片引用（含图片网址）"];
        } else {
            [self setStatusTip:@"已加入引用 · 图片"];
        }
    } else {
        [self setStatusTip:[NSString stringWithFormat:@"已加入引用 · %@", citation.kindDisplayName]];
    }
    [self focusAssistantInput];
}

- (void)focusAssistantInput {
    [self.view.window makeFirstResponder:self.inputView];
}

- (void)removeCitationId:(NSString *)citationId {
    if (citationId.length == 0) return;
    NSUInteger idx = [self.citations indexOfObjectPassingTest:^BOOL(AIAssistantCitation *obj, NSUInteger i, BOOL *stop) {
        (void)i; (void)stop;
        return [obj.citationId isEqualToString:citationId];
    }];
    if (idx != NSNotFound) {
        [self.citations removeObjectAtIndex:idx];
        [self reloadCitationChips];
    }
}

- (CGFloat)citationAvailableWidth {
    CGFloat w = NSWidth(self.citationScroll.bounds);
    if (w < 40) {
        w = MAX(120.0, self.currentWidth - kRailWidth - 36.0);
    }
    return w;
}

- (void)reloadCitationChips {
    for (NSView *v in [self.citationStack.arrangedSubviews copy]) {
        [self.citationStack removeArrangedSubview:v];
        [v removeFromSuperview];
    }
    BOOL has = self.citations.count > 0;
    self.citationScroll.hidden = !has;
    if (!has) {
        self.citationHeightConstraint.constant = 0;
        [self updateComposerHeight];
        return;
    }

    CGFloat avail = [self citationAvailableWidth];
    NSStackView *row = nil;
    CGFloat rowUsed = 0;
    NSInteger rowCount = 0;

    for (AIAssistantCitation *c in self.citations) {
        NSView *chip = [self chipViewForCitation:c];
        [chip layoutSubtreeIfNeeded];
        CGFloat chipW = chip.fittingSize.width;
        if (chipW < 1) {
            chipW = 72;
        }
        BOOL needNewRow = (row == nil) ||
            (row.arrangedSubviews.count > 0 && rowUsed + kCitationChipSpacing + chipW > avail);
        if (needNewRow) {
            row = [NSStackView stackViewWithViews:@[]];
            row.translatesAutoresizingMaskIntoConstraints = NO;
            row.orientation = NSUserInterfaceLayoutOrientationHorizontal;
            row.alignment = NSLayoutAttributeCenterY;
            row.spacing = kCitationChipSpacing;
            [row.heightAnchor constraintEqualToConstant:kCitationChipRowHeight].active = YES;
            [self.citationStack addArrangedSubview:row];
            rowUsed = 0;
            rowCount += 1;
        }
        [row addArrangedSubview:chip];
        rowUsed += (row.arrangedSubviews.count > 1 ? kCitationChipSpacing : 0) + chipW;
    }

    CGFloat contentH = rowCount * kCitationChipRowHeight
        + MAX(0, rowCount - 1) * kCitationChipSpacing
        + 4;
    CGFloat maxH = kCitationMaxVisibleRows * kCitationChipRowHeight
        + MAX(0, kCitationMaxVisibleRows - 1) * kCitationChipSpacing
        + 4;
    self.citationScroll.hasVerticalScroller = (contentH > maxH + 0.5);
    self.citationHeightConstraint.constant = MIN(contentH, maxH);
    [self updateComposerHeight];
}

- (NSView *)chipViewForCitation:(AIAssistantCitation *)citation {
    NSView *chip = [[NSView alloc] initWithFrame:NSZeroRect];
    chip.translatesAutoresizingMaskIntoConstraints = NO;
    chip.wantsLayer = YES;
    chip.layer.cornerRadius = 6;
    chip.layer.masksToBounds = YES;
    if (@available(macOS 10.14, *)) {
        chip.layer.backgroundColor = [NSColor.controlAccentColor colorWithAlphaComponent:0.10].CGColor;
        chip.layer.borderColor = [NSColor.controlAccentColor colorWithAlphaComponent:0.28].CGColor;
    } else {
        chip.layer.backgroundColor = [[NSColor blackColor] colorWithAlphaComponent:0.05].CGColor;
        chip.layer.borderColor = NSColor.gridColor.CGColor;
    }
    chip.layer.borderWidth = 1.0;

    NSImageView *icon = [[NSImageView alloc] initWithFrame:NSZeroRect];
    icon.translatesAutoresizingMaskIntoConstraints = NO;
    icon.imageScaling = NSImageScaleProportionallyUpOrDown;
    icon.wantsLayer = YES;
    icon.layer.cornerRadius = 3;
    icon.layer.masksToBounds = YES;
    CGFloat iconSize = 14;
    if (citation.kind == AIAssistantCitationKindImage) {
        iconSize = 16;
        if (citation.previewImage) {
            citation.previewImage.template = NO;
            icon.image = citation.previewImage;
        } else {
            NSImage *ph = [NSImage imageNamed:NSImageNameIconViewTemplate];
            ph.template = YES;
            icon.image = ph;
        }
        icon.layer.backgroundColor = [[NSColor blackColor] colorWithAlphaComponent:0.05].CGColor;
    } else if (citation.kind == AIAssistantCitationKindFile) {
        NSString *ext = citation.url.pathExtension.length ? citation.url.pathExtension : @"txt";
#pragma clang diagnostic push
#pragma clang diagnostic ignored "-Wdeprecated-declarations"
        icon.image = [[NSWorkspace sharedWorkspace] iconForFileType:ext]
            ?: [NSImage imageNamed:NSImageNameMultipleDocuments];
#pragma clang diagnostic pop
    } else if (citation.kind == AIAssistantCitationKindText ||
               citation.kind == AIAssistantCitationKindPageArticle ||
               citation.kind == AIAssistantCitationKindPageMarkdown) {
        icon.image = [NSImage imageNamed:NSImageNameFontPanel];
    } else if (citation.kind == AIAssistantCitationKindPageOutline) {
        icon.image = [NSImage imageNamed:NSImageNameListViewTemplate];
    } else if (citation.kind == AIAssistantCitationKindPageHTML) {
        icon.image = [NSImage imageNamed:NSImageNameActionTemplate];
    } else if (citation.kind == AIAssistantCitationKindPageMeta) {
        if (@available(macOS 11.0, *)) {
            icon.image = [NSImage imageWithSystemSymbolName:@"info.circle" accessibilityDescription:nil];
        } else {
            icon.image = [NSImage imageNamed:NSImageNameNetwork];
        }
    } else {
        icon.image = [NSImage imageNamed:NSImageNameNetwork];
    }

    NSTextField *label = [NSTextField labelWithString:citation.chipLabel];
    label.translatesAutoresizingMaskIntoConstraints = NO;
    label.font = [NSFont systemFontOfSize:10];
    label.textColor = NSColor.labelColor;
    label.lineBreakMode = NSLineBreakByTruncatingTail;
    label.toolTip = @"点击预览 · ✕ 移除";
    if (citation.kind == AIAssistantCitationKindImage) {
        NSMutableString *tip = [NSMutableString stringWithString:@"点击预览\n"];
        if (citation.url.absoluteString.length) {
            [tip appendFormat:@"图片：%@\n", citation.url.absoluteString];
        }
        if (citation.sourcePageURL.absoluteString.length) {
            [tip appendFormat:@"网页：%@", citation.sourcePageURL.absoluteString];
        }
        label.toolTip = tip;
    }

    NSButton *remove = [NSButton buttonWithTitle:@"✕" target:self action:@selector(citationRemoveClicked:)];
    remove.translatesAutoresizingMaskIntoConstraints = NO;
    remove.bezelStyle = NSBezelStyleInline;
    remove.bordered = NO;
    remove.font = [NSFont systemFontOfSize:9 weight:NSFontWeightMedium];
    remove.identifier = citation.citationId;
    remove.toolTip = @"移除引用";

    [chip addSubview:icon];
    [chip addSubview:label];
    [chip addSubview:remove];

    NSClickGestureRecognizer *click = [[NSClickGestureRecognizer alloc] initWithTarget:self
                                                                                action:@selector(citationChipClicked:)];
    click.numberOfClicksRequired = 1;
    [chip addGestureRecognizer:click];
    chip.identifier = citation.citationId;

    [NSLayoutConstraint activateConstraints:@[
        [chip.heightAnchor constraintEqualToConstant:kCitationChipRowHeight],
        [icon.leadingAnchor constraintEqualToAnchor:chip.leadingAnchor constant:4],
        [icon.centerYAnchor constraintEqualToAnchor:chip.centerYAnchor],
        [icon.widthAnchor constraintEqualToConstant:iconSize],
        [icon.heightAnchor constraintEqualToConstant:iconSize],
        [label.leadingAnchor constraintEqualToAnchor:icon.trailingAnchor constant:4],
        [label.centerYAnchor constraintEqualToAnchor:chip.centerYAnchor],
        [label.trailingAnchor constraintEqualToAnchor:remove.leadingAnchor constant:-1],
        [label.widthAnchor constraintLessThanOrEqualToConstant:96],
        [remove.trailingAnchor constraintEqualToAnchor:chip.trailingAnchor constant:-2],
        [remove.centerYAnchor constraintEqualToAnchor:chip.centerYAnchor],
        [remove.widthAnchor constraintEqualToConstant:14],
        [remove.heightAnchor constraintEqualToConstant:14],
    ]];
    return chip;
}

- (void)citationRemoveClicked:(NSButton *)sender {
    [self removeCitationId:sender.identifier];
    [self refreshPageContextTray];
}

- (nullable AIAssistantCitation *)citationWithId:(NSString *)cid {
    if (cid.length == 0) return nil;
    for (AIAssistantCitation *c in self.citations) {
        if ([c.citationId isEqualToString:cid]) return c;
    }
    return nil;
}

- (void)citationChipClicked:(NSClickGestureRecognizer *)gr {
    if (gr.state != NSGestureRecognizerStateEnded) return;
    NSView *chip = gr.view;
    // 点在 ✕ 上时不弹预览
    NSPoint p = [gr locationInView:chip];
    for (NSView *sub in chip.subviews) {
        if (![sub isKindOfClass:[NSButton class]]) continue;
        if (NSPointInRect(p, sub.frame)) return;
    }
    AIAssistantCitation *c = [self citationWithId:chip.identifier];
    if (!c) return;
    [self showPreviewForCitation:c relativeToView:chip];
}

- (void)showPreviewForCitation:(AIAssistantCitation *)citation relativeToView:(NSView *)anchor {
    if (!citation || !anchor) return;
    [self.citationPreviewPopover performClose:nil];

    NSUInteger chars = citation.body.length;
    NSMutableString *header = [NSMutableString stringWithFormat:@"%@ · %lu 字",
                               citation.kindDisplayName, (unsigned long)chars];
    if ([citation.body containsString:@"…（已截断）"] ||
        [citation.body containsString:@"HTML 已截断"] ||
        [citation.title containsString:@"…"]) {
        [header appendString:@" · 已截断"];
    }

    NSArray<NSString *> *lines = [citation.body componentsSeparatedByCharactersInSet:[NSCharacterSet newlineCharacterSet]];
    NSMutableArray<NSString *> *previewLines = [NSMutableArray array];
    NSUInteger count = 0;
    for (NSString *line in lines) {
        if (count >= 20) {
            [previewLines addObject:@"…"];
            break;
        }
        [previewLines addObject:line];
        count += 1;
    }
    NSString *body = [previewLines componentsJoinedByString:@"\n"];

    NSView *content = [[NSView alloc] initWithFrame:NSMakeRect(0, 0, 320, 220)];
    NSTextField *title = [NSTextField labelWithString:header];
    title.translatesAutoresizingMaskIntoConstraints = NO;
    title.font = [NSFont systemFontOfSize:11 weight:NSFontWeightSemibold];
    title.lineBreakMode = NSLineBreakByTruncatingTail;

    NSScrollView *scroll = [[NSScrollView alloc] initWithFrame:NSZeroRect];
    scroll.translatesAutoresizingMaskIntoConstraints = NO;
    scroll.hasVerticalScroller = YES;
    scroll.borderType = NSNoBorder;
    scroll.drawsBackground = NO;
    SBTextView *tv = [SBTextView standardTextView];
    tv.string = body.length ? body : @"(空)";
    tv.editable = NO;
    tv.font = [NSFont monospacedSystemFontOfSize:11 weight:NSFontWeightRegular];
    if (![tv.font.fontName containsString:@"Mono"]) {
        tv.font = [NSFont userFixedPitchFontOfSize:11] ?: [NSFont systemFontOfSize:11];
    }
    tv.textContainerInset = NSMakeSize(6, 6);
    scroll.documentView = tv;
    [content addSubview:title];
    [content addSubview:scroll];
    [NSLayoutConstraint activateConstraints:@[
        [title.topAnchor constraintEqualToAnchor:content.topAnchor constant:8],
        [title.leadingAnchor constraintEqualToAnchor:content.leadingAnchor constant:10],
        [title.trailingAnchor constraintEqualToAnchor:content.trailingAnchor constant:-10],
        [scroll.topAnchor constraintEqualToAnchor:title.bottomAnchor constant:6],
        [scroll.leadingAnchor constraintEqualToAnchor:content.leadingAnchor constant:4],
        [scroll.trailingAnchor constraintEqualToAnchor:content.trailingAnchor constant:-4],
        [scroll.bottomAnchor constraintEqualToAnchor:content.bottomAnchor constant:-8],
        [content.widthAnchor constraintEqualToConstant:320],
        [content.heightAnchor constraintEqualToConstant:220],
    ]];

    NSViewController *vc = [[NSViewController alloc] init];
    vc.view = content;
    vc.preferredContentSize = NSMakeSize(320, 220);

    NSPopover *pop = [[NSPopover alloc] init];
    pop.contentViewController = vc;
    pop.behavior = NSPopoverBehaviorTransient;
    self.citationPreviewPopover = pop;
    [pop showRelativeToRect:anchor.bounds ofView:anchor preferredEdge:NSRectEdgeMinY];
}

- (void)applyPreviewImage:(NSImage *)img forCitationId:(NSString *)cid {
    if (!img || cid.length == 0) return;
    for (AIAssistantCitation *c in self.citations) {
        if ([c.citationId isEqualToString:cid]) {
            c.previewImage = img;
            [self reloadCitationChips];
            break;
        }
    }
}

- (void)loadThumbnailForCitation:(AIAssistantCitation *)citation {
    NSURL *url = citation.url;
    if (!url) return;
    NSString *cid = citation.citationId;
    __weak typeof(self) weakSelf = self;

    // data: / 本地 file: 直接解码
    NSString *scheme = url.scheme.lowercaseString ?: @"";
    if ([scheme isEqualToString:@"data"]) {
        NSURLSessionDataTask *task = [[NSURLSession sharedSession] dataTaskWithURL:url
                                                                completionHandler:^(NSData *data, NSURLResponse *r, NSError *error) {
            (void)r;
            if (error || data.length == 0) return;
            NSImage *img = [[NSImage alloc] initWithData:data];
            if (!img) return;
            dispatch_async(dispatch_get_main_queue(), ^{
                [weakSelf applyPreviewImage:img forCitationId:cid];
            });
        }];
        [task resume];
        return;
    }

    NSMutableURLRequest *req = [NSMutableURLRequest requestWithURL:url];
    req.timeoutInterval = 20;
    // 部分站点防盗链：带上所在页 Referer
    NSString *referer = citation.sourcePageURL.absoluteString;
    if (referer.length > 0) {
        [req setValue:referer forHTTPHeaderField:@"Referer"];
    }
    [req setValue:@"Mozilla/5.0 (Macintosh; Intel Mac OS X) AppleWebKit/605.1.15 (KHTML, like Gecko) Version/17.0 Safari/605.1.15"
        forHTTPHeaderField:@"User-Agent"];

    NSURLSessionDataTask *task = [[NSURLSession sharedSession] dataTaskWithRequest:req
                                                                 completionHandler:^(NSData *data, NSURLResponse *response, NSError *error) {
        (void)response;
        if (error || data.length == 0) return;
        NSImage *img = [[NSImage alloc] initWithData:data];
        if (!img) return;
        dispatch_async(dispatch_get_main_queue(), ^{
            [weakSelf applyPreviewImage:img forCitationId:cid];
        });
    }];
    [task resume];
}

@end
