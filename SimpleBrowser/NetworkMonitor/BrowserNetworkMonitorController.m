#import "BrowserNetworkMonitorController.h"
#import "BrowserNetworkSession.h"
#import "BrowserNetworkEntry.h"
#import "BrowserNetworkPreferences.h"
#import "BrowserNetworkCaptureService.h"
#import "BrowserNetworkBodyLoader.h"
#import "BrowserDOMInspectorController.h"
#import "BrowserTab.h"
#import "SBTextField.h"
#import "SBTextView.h"
#import <QuartzCore/QuartzCore.h>
#import <WebKit/WebKit.h>

static const CGFloat kSidebarMinWidth = 320.0;
static const CGFloat kSidebarMaxWidth = 560.0;
static const CGFloat kResizeHandleWidth = 8.0;
/// 预览区默认只排这么多字符；超过则需用户点「显示全部」。
static const NSUInteger kSoftPreviewChars = 48 * 1024;
/// 超过此长度不做 JSON pretty / sizeToFit。
static const NSUInteger kHeavyTextChars = 12 * 1024;

@interface BrowserNetworkResizeHandle : NSView
@property (nonatomic, copy, nullable) void (^onDragBegan)(void);
@property (nonatomic, copy, nullable) void (^onDragToOffset)(CGFloat mouseDeltaXFromStart);
@property (nonatomic, copy, nullable) void (^onDragEnded)(void);
@property (nonatomic, assign) CGFloat dragStartScreenX;
@property (nonatomic, assign) BOOL dragging;
@end

@implementation BrowserNetworkResizeHandle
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

@interface BrowserNetworkMonitorController () <NSTableViewDataSource, NSTableViewDelegate, NSWindowDelegate, NSTextFieldDelegate, WKNavigationDelegate, NSSplitViewDelegate>
@property (nonatomic, strong) NSView *view;
@property (nonatomic, strong) NSLayoutConstraint *widthConstraint;
@property (nonatomic, assign, readwrite) BOOL visible;
@property (nonatomic, assign, readwrite) BOOL poppedOut;
@property (nonatomic, assign) CGFloat currentWidth;
@property (nonatomic, assign) CGFloat dragStartWidth;
@property (nonatomic, assign) BOOL isResizingWidth;

@property (nonatomic, strong) NSView *chromeRoot; // migrates between sidebar and panel
@property (nonatomic, strong) NSView *contentColumn;
@property (nonatomic, strong) BrowserNetworkResizeHandle *resizeHandle;
@property (nonatomic, strong) NSView *edgeSeparator;
@property (nonatomic, strong) NSView *topBar; // DOM 探针 + 类型 Chip + 右侧工具按钮（无内嵌标题）
@property (nonatomic, strong) NSButton *domProbeButton;
@property (nonatomic, strong) NSButton *popButton;
@property (nonatomic, strong, nullable) id domInspectorObserver;
@property (nonatomic, strong) NSButton *pauseButton;
@property (nonatomic, strong) NSButton *clearButton;
@property (nonatomic, strong) NSButton *closeButton;
@property (nonatomic, strong) NSSegmentedControl *typeChips;
@property (nonatomic, strong) NSView *listColumn; // 过滤行 + 列表（仅占左侧）
@property (nonatomic, strong) NSStackView *listFilterRow;
@property (nonatomic, strong) NSSegmentedControl *listModeChips; // 精简 | 详细
@property (nonatomic, strong) SBTextField *filterField;
@property (nonatomic, assign) BOOL suppressSplitPersist;
@property (nonatomic, strong) NSButton *failFilterButton;
@property (nonatomic, strong) NSButton *thirdPartyButton;
@property (nonatomic, strong) NSButton *slowButton;
@property (nonatomic, strong) NSButton *preserveHistoryButton;
@property (nonatomic, strong) NSButton *moreButton;
@property (nonatomic, strong) NSSplitView *splitView;
@property (nonatomic, strong) NSScrollView *listScroll;
@property (nonatomic, strong) NSTableView *tableView;
@property (nonatomic, strong) NSView *detailPane;
@property (nonatomic, strong) NSStackView *detailChrome; // 仅详情 Tab；动作条按需显隐
@property (nonatomic, strong) NSView *detailBodyHost;   // 正文区：独占剩余高度
@property (nonatomic, strong) NSSegmentedControl *detailTabs;
@property (nonatomic, strong) NSStackView *detailActionRow;
@property (nonatomic, strong) NSView *summaryCard;
@property (nonatomic, strong) NSTextField *summaryLabel;
@property (nonatomic, strong) NSScrollView *headersScroll;
@property (nonatomic, strong) NSTextView *headersView;
@property (nonatomic, strong) NSView *previewHost;
@property (nonatomic, strong) NSImageView *imagePreview;
@property (nonatomic, strong) WKWebView *htmlPreview;
@property (nonatomic, strong) NSStackView *responseColumn; // findBar + responseScroll
@property (nonatomic, strong) NSScrollView *responseScroll;
@property (nonatomic, strong) NSTextView *responseView;
@property (nonatomic, strong) NSView *findBar;
@property (nonatomic, strong) SBTextField *findField;
@property (nonatomic, strong) NSTextField *findCountLabel;
@property (nonatomic, strong) NSButton *formatButton;
@property (nonatomic, strong) NSButton *htmlModeButton; // HTML：纯文本 ⇄ 网页渲染
@property (nonatomic, strong) NSButton *refetchButton;
@property (nonatomic, strong) NSButton *expandBodyButton; // 大正文默认截断预览，手动展开
@property (nonatomic, strong) NSButton *urlCopyButton;
@property (nonatomic, strong) NSButton *bodyCopyButton;
@property (nonatomic, strong) NSButton *inspectorButton;
@property (nonatomic, copy, nullable) NSString *detailTextFingerprint; // 避免列表刷新反复灌入大字符串
@property (nonatomic, strong) NSTextField *statusBar;
@property (nonatomic, strong) NSTextField *emptyLabel;
@property (nonatomic, strong, nullable) NSPanel *panel;
@property (nonatomic, assign) BOOL isDismissingPanel; // 防止 windowWillClose ↔ close 重入卡死
@property (nonatomic, strong) NSMapTable<NSUUID *, BrowserNetworkSession *> *sessionsByTab;
@property (nonatomic, strong, nullable) BrowserNetworkSession *activeSession;
@property (nonatomic, weak, nullable) BrowserTab *activeTab;
@property (nonatomic, weak, nullable) WKWebView *activeWebView;
@property (nonatomic, strong) BrowserNetworkCaptureService *capture;
@property (nonatomic, strong) BrowserNetworkBodyLoader *bodyLoader;
@property (nonatomic, copy) NSArray<BrowserNetworkEntry *> *displayedEntries;
@property (nonatomic, assign) BOOL prettyFormat;
@property (nonatomic, assign) BOOL htmlRenderMode; // NO=纯文本（默认），YES=沙箱网页渲染
@property (nonatomic, copy, nullable) NSString *htmlPreviewEntryID; // 已载入预览的条目，避免列表刷新反复 loadHTMLString
@property (nonatomic, copy) NSString *findQuery;
@property (nonatomic, assign) NSInteger findIndex;
@property (nonatomic, strong) NSMutableArray<NSValue *> *findRanges;
@property (nonatomic, strong, nullable) id sessionObserver;
@property (nonatomic, strong, nullable) id prefsObserver;
@end

@implementation BrowserNetworkMonitorController

- (instancetype)init {
    self = [super init];
    if (self) {
        _sessionsByTab = [NSMapTable strongToStrongObjectsMapTable];
        _capture = [[BrowserNetworkCaptureService alloc] init];
        _bodyLoader = [[BrowserNetworkBodyLoader alloc] init];
        _displayedEntries = @[];
        _prettyFormat = YES;
        _htmlRenderMode = NO;
        _findQuery = @"";
        _findRanges = [NSMutableArray array];
        _currentWidth = [BrowserNetworkPreferences sharedPreferences].sidebarWidth;
        [self buildUI];
        __weak typeof(self) weakSelf = self;
        _sessionObserver = [[NSNotificationCenter defaultCenter] addObserverForName:BrowserNetworkSessionDidChangeNotification
                                                                              object:nil
                                                                               queue:[NSOperationQueue mainQueue]
                                                                          usingBlock:^(__unused NSNotification *note) {
            BrowserNetworkMonitorController *strongSelf = weakSelf;
            if (!strongSelf) return;
            if (note.object == strongSelf.activeSession) {
                [strongSelf reloadListPreservingSelection];
            }
        }];
        _prefsObserver = [[NSNotificationCenter defaultCenter] addObserverForName:BrowserNetworkPreferencesDidChangeNotification
                                                                            object:nil
                                                                             queue:[NSOperationQueue mainQueue]
                                                                        usingBlock:^(__unused NSNotification *note) {
            BrowserNetworkMonitorController *strongSelf = weakSelf;
            if (!strongSelf) return;
            [strongSelf applyPanelKeepFront];
            BrowserNetworkPreferences *prefs = [BrowserNetworkPreferences sharedPreferences];
            strongSelf.preserveHistoryButton.state =
                prefs.preserveHistoryOnNavigation ? NSControlStateValueOn : NSControlStateValueOff;
            strongSelf.listModeChips.selectedSegment = prefs.listCompactMode ? 0 : 1;
            [strongSelf applyListDensityFromPreferences];
            [strongSelf refreshDetail];
            [strongSelf updateStatusBar];
        }];
        _domInspectorObserver = [[NSNotificationCenter defaultCenter]
            addObserverForName:BrowserDOMInspectorStateDidChangeNotification
                        object:nil
                         queue:[NSOperationQueue mainQueue]
                    usingBlock:^(__unused NSNotification *note) {
            [weakSelf syncDOMProbeButtonState];
        }];
    }
    return self;
}

- (void)dealloc {
    if (self.sessionObserver) [[NSNotificationCenter defaultCenter] removeObserver:self.sessionObserver];
    if (self.prefsObserver) [[NSNotificationCenter defaultCenter] removeObserver:self.prefsObserver];
    if (self.domInspectorObserver) [[NSNotificationCenter defaultCenter] removeObserver:self.domInspectorObserver];
    [self.capture stop];
    [self.panel close];
}

- (BOOL)isPresented {
    return self.visible || self.poppedOut;
}

#pragma mark - UI build

- (NSTextField *)makeLabel:(NSString *)text font:(NSFont *)font color:(NSColor *)color {
    NSTextField *tf = [NSTextField labelWithString:text ?: @""];
    tf.translatesAutoresizingMaskIntoConstraints = NO;
    tf.font = font;
    tf.textColor = color;
    tf.lineBreakMode = NSLineBreakByTruncatingTail;
    return tf;
}

- (NSButton *)makeIconButton:(NSString *)symbol tooltip:(NSString *)tip action:(SEL)action {
    NSButton *b = [NSButton buttonWithTitle:@"" target:self action:action];
    b.translatesAutoresizingMaskIntoConstraints = NO;
    b.bezelStyle = NSBezelStyleInline;
    b.bordered = NO;
    b.toolTip = tip;
    if (@available(macOS 11.0, *)) {
        b.image = [NSImage imageWithSystemSymbolName:symbol accessibilityDescription:tip];
        b.imagePosition = NSImageOnly;
    } else {
        b.title = tip.length ? tip : @"•";
    }
    if (@available(macOS 10.14, *)) {
        b.contentTintColor = [NSColor secondaryLabelColor];
    }
    [b.widthAnchor constraintEqualToConstant:28].active = YES;
    [b.heightAnchor constraintEqualToConstant:28].active = YES;
    return b;
}

- (void)buildUI {
    __weak typeof(self) weakSelf = self;

    NSView *root = [[NSView alloc] initWithFrame:NSZeroRect];
    root.translatesAutoresizingMaskIntoConstraints = NO;
    root.wantsLayer = YES;
    root.hidden = YES;
    self.view = root;

    self.widthConstraint = [root.widthAnchor constraintEqualToConstant:0];
    self.widthConstraint.active = YES;

    self.chromeRoot = [[NSView alloc] initWithFrame:NSZeroRect];
    self.chromeRoot.translatesAutoresizingMaskIntoConstraints = NO;
    self.chromeRoot.wantsLayer = YES;
    [root addSubview:self.chromeRoot];

    self.resizeHandle = [[BrowserNetworkResizeHandle alloc] initWithFrame:NSZeroRect];
    self.resizeHandle.translatesAutoresizingMaskIntoConstraints = NO;
    self.resizeHandle.onDragBegan = ^{
        weakSelf.dragStartWidth = weakSelf.currentWidth;
        weakSelf.isResizingWidth = YES;
    };
    self.resizeHandle.onDragToOffset = ^(CGFloat delta) {
        [weakSelf applyWidth:weakSelf.dragStartWidth - delta];
    };
    self.resizeHandle.onDragEnded = ^{
        weakSelf.isResizingWidth = NO;
        [BrowserNetworkPreferences sharedPreferences].sidebarWidth = weakSelf.currentWidth;
        [weakSelf.delegate networkMonitor:weakSelf didChangeWidth:weakSelf.currentWidth];
    };
    [root addSubview:self.resizeHandle];

    self.edgeSeparator = [[NSView alloc] initWithFrame:NSZeroRect];
    self.edgeSeparator.translatesAutoresizingMaskIntoConstraints = NO;
    self.edgeSeparator.wantsLayer = YES;
    self.edgeSeparator.layer.backgroundColor = [NSColor separatorColor].CGColor;
    [root addSubview:self.edgeSeparator];

    self.contentColumn = [[NSView alloc] initWithFrame:NSZeroRect];
    self.contentColumn.translatesAutoresizingMaskIntoConstraints = NO;
    [self.chromeRoot addSubview:self.contentColumn];

    self.topBar = [[NSView alloc] initWithFrame:NSZeroRect];
    self.topBar.translatesAutoresizingMaskIntoConstraints = NO;

    self.domProbeButton = [self makeIconButton:@"viewfinder" tooltip:@"开启 DOM 探针" action:@selector(domProbeClicked:)];
    self.popButton = [self makeIconButton:@"arrow.up.forward.app" tooltip:@"弹出独立窗口" action:@selector(popOutClicked:)];
    self.pauseButton = [self makeIconButton:@"pause.fill" tooltip:@"暂停记录" action:@selector(pauseClicked:)];
    self.clearButton = [self makeIconButton:@"trash" tooltip:@"清除" action:@selector(clearClicked:)];
    self.closeButton = [self makeIconButton:@"sidebar.trailing" tooltip:@"关闭侧栏" action:@selector(closeClicked:)];
    self.moreButton = [NSButton buttonWithTitle:@"⋯" target:self action:@selector(moreClicked:)];
    self.moreButton.translatesAutoresizingMaskIntoConstraints = NO;
    self.moreButton.bezelStyle = NSBezelStyleInline;
    self.moreButton.bordered = NO;
    self.moreButton.toolTip = @"更多选项";
    [self.moreButton.widthAnchor constraintEqualToConstant:28].active = YES;
    [self.moreButton.heightAnchor constraintEqualToConstant:28].active = YES;

    self.typeChips = [NSSegmentedControl segmentedControlWithLabels:@[ @"全部", @"文档", @"CSS", @"图片", @"字体", @"JS", @"XHR", @"其他" ]
                                                       trackingMode:NSSegmentSwitchTrackingSelectOne
                                                             target:self
                                                             action:@selector(typeChipChanged:)];
    self.typeChips.translatesAutoresizingMaskIntoConstraints = NO;
    self.typeChips.segmentStyle = NSSegmentStyleRounded;
    self.typeChips.controlSize = NSControlSizeSmall;
    self.typeChips.selectedSegment = 0;
    // 窄侧栏里不强制撑开：允许压缩
    [self.typeChips setContentCompressionResistancePriority:NSLayoutPriorityDefaultLow
                                             forOrientation:NSLayoutConstraintOrientationHorizontal];

    NSStackView *topTools = [NSStackView stackViewWithViews:@[
        self.popButton, self.pauseButton, self.clearButton, self.moreButton, self.closeButton
    ]];
    topTools.orientation = NSUserInterfaceLayoutOrientationHorizontal;
    topTools.spacing = 0;
    topTools.alignment = NSLayoutAttributeCenterY;
    topTools.translatesAutoresizingMaskIntoConstraints = NO;
    [topTools setContentHuggingPriority:NSLayoutPriorityRequired
                         forOrientation:NSLayoutConstraintOrientationHorizontal];

    [self.topBar addSubview:self.domProbeButton];
    [self.topBar addSubview:self.typeChips];
    [self.topBar addSubview:topTools];
    [self syncDOMProbeButtonState];

    self.filterField = [SBTextField standardField];
    self.filterField.translatesAutoresizingMaskIntoConstraints = NO;
    self.filterField.placeholderString = @"过滤路径、主机…";
    self.filterField.delegate = self;
    self.filterField.controlSize = NSControlSizeSmall;
    self.filterField.font = [NSFont systemFontOfSize:11];
    ((NSTextField *)self.filterField).target = self;
    ((NSTextField *)self.filterField).action = @selector(filterChanged:);
    [self.filterField setContentHuggingPriority:NSLayoutPriorityDefaultLow
                                 forOrientation:NSLayoutConstraintOrientationHorizontal];

    self.failFilterButton = [NSButton checkboxWithTitle:@"失败" target:self action:@selector(quickFilterChanged:)];
    self.thirdPartyButton = [NSButton checkboxWithTitle:@"第三方" target:self action:@selector(quickFilterChanged:)];
    self.slowButton = [NSButton checkboxWithTitle:@"慢请求" target:self action:@selector(quickFilterChanged:)];
    // 默认不勾选 = DevTools 逻辑：每次导航清空；勾选后跨跳转保留全部请求。
    self.preserveHistoryButton = [NSButton checkboxWithTitle:@"保留历史"
                                                      target:self
                                                      action:@selector(preserveHistoryToggled:)];
    self.preserveHistoryButton.toolTip = @"关闭：跳转/刷新清空，只看当前页。开启：累积全部请求；相同 URL 每次也各占一行，历史不会被覆盖或挤掉。";
    self.preserveHistoryButton.state = [BrowserNetworkPreferences sharedPreferences].preserveHistoryOnNavigation
        ? NSControlStateValueOn : NSControlStateValueOff;
    for (NSButton *cb in @[ self.failFilterButton, self.thirdPartyButton, self.slowButton, self.preserveHistoryButton ]) {
        cb.controlSize = NSControlSizeSmall;
        cb.font = [NSFont systemFontOfSize:11];
        [cb setContentHuggingPriority:NSLayoutPriorityRequired
                       forOrientation:NSLayoutConstraintOrientationHorizontal];
    }
    self.listModeChips = [NSSegmentedControl segmentedControlWithLabels:@[ @"精简", @"详细" ]
                                                           trackingMode:NSSegmentSwitchTrackingSelectOne
                                                                 target:self
                                                                 action:@selector(listModeChanged:)];
    self.listModeChips.translatesAutoresizingMaskIntoConstraints = NO;
    self.listModeChips.segmentStyle = NSSegmentStyleRounded;
    self.listModeChips.controlSize = NSControlSizeMini;
    self.listModeChips.selectedSegment =
        [BrowserNetworkPreferences sharedPreferences].listCompactMode ? 0 : 1;
    [self.listModeChips setContentHuggingPriority:NSLayoutPriorityRequired
                                   forOrientation:NSLayoutConstraintOrientationHorizontal];

    self.listFilterRow = [NSStackView stackViewWithViews:@[
        self.filterField, self.failFilterButton, self.thirdPartyButton, self.slowButton,
        self.preserveHistoryButton, self.listModeChips
    ]];
    self.listFilterRow.orientation = NSUserInterfaceLayoutOrientationHorizontal;
    self.listFilterRow.alignment = NSLayoutAttributeCenterY;
    self.listFilterRow.spacing = 6;
    self.listFilterRow.translatesAutoresizingMaskIntoConstraints = NO;
    [self.listFilterRow setHuggingPriority:NSLayoutPriorityRequired
                             forOrientation:NSLayoutConstraintOrientationVertical];

    self.tableView = [[NSTableView alloc] initWithFrame:NSZeroRect];
    self.tableView.headerView = nil;
    self.tableView.rowHeight = [BrowserNetworkPreferences sharedPreferences].listCompactMode ? 22.0 : 38.0;
    self.tableView.usesAlternatingRowBackgroundColors = YES;
    self.tableView.delegate = self;
    self.tableView.dataSource = self;
    if (@available(macOS 11.0, *)) {
        self.tableView.style = NSTableViewStylePlain;
    }
    NSTableColumn *col = [[NSTableColumn alloc] initWithIdentifier:@"main"];
    col.width = 280;
    [self.tableView addTableColumn:col];
    self.listScroll = [[NSScrollView alloc] initWithFrame:NSZeroRect];
    self.listScroll.documentView = self.tableView;
    self.listScroll.hasVerticalScroller = YES;
    self.listScroll.borderType = NSNoBorder;
    self.listScroll.autohidesScrollers = YES;
    self.listScroll.translatesAutoresizingMaskIntoConstraints = NO;

    self.emptyLabel = [self makeLabel:@"打开本面板即开始记录当前标签的网络请求。"
                                 font:[NSFont systemFontOfSize:12]
                                color:[NSColor secondaryLabelColor]];
    self.emptyLabel.alignment = NSTextAlignmentCenter;
    self.emptyLabel.maximumNumberOfLines = 3;
    [self.listScroll addSubview:self.emptyLabel];

    // 左侧列：过滤只覆盖资源列表上方，不跨整个窗口。
    // NSSplitView 子视图须保持 translatesAutoresizingMaskIntoConstraints=YES，由 split 设 frame。
    self.listColumn = [[NSView alloc] initWithFrame:NSZeroRect];
    self.listColumn.translatesAutoresizingMaskIntoConstraints = YES;
    self.listColumn.autoresizingMask = NSViewWidthSizable | NSViewHeightSizable;
    [self.listColumn addSubview:self.listFilterRow];
    [self.listColumn addSubview:self.listScroll];

    self.detailPane = [[NSView alloc] initWithFrame:NSZeroRect];
    self.detailPane.translatesAutoresizingMaskIntoConstraints = YES;
    self.detailPane.autoresizingMask = NSViewWidthSizable | NSViewHeightSizable;

    self.detailTabs = [NSSegmentedControl segmentedControlWithLabels:@[ @"摘要", @"标头", @"预览" ]
                                                        trackingMode:NSSegmentSwitchTrackingSelectOne
                                                              target:self
                                                              action:@selector(detailTabChanged:)];
    self.detailTabs.translatesAutoresizingMaskIntoConstraints = NO;
    self.detailTabs.selectedSegment = 0;
    self.detailTabs.segmentStyle = NSSegmentStyleRounded;
    self.detailTabs.controlSize = NSControlSizeSmall;
    if (@available(macOS 10.13, *)) {
        self.detailTabs.segmentDistribution = NSSegmentDistributionFillEqually;
    }
    [self.detailTabs setContentHuggingPriority:NSLayoutPriorityDefaultLow
                                forOrientation:NSLayoutConstraintOrientationHorizontal];

    self.summaryLabel = [self makeLabel:@"" font:[NSFont systemFontOfSize:11] color:[NSColor secondaryLabelColor]];
    self.summaryLabel.maximumNumberOfLines = 4;
    self.summaryLabel.lineBreakMode = NSLineBreakByTruncatingMiddle;
    self.summaryLabel.translatesAutoresizingMaskIntoConstraints = NO;
    [self.summaryLabel setContentHuggingPriority:NSLayoutPriorityRequired
                                  forOrientation:NSLayoutConstraintOrientationVertical];
    [self.summaryLabel setContentCompressionResistancePriority:NSLayoutPriorityRequired
                                                forOrientation:NSLayoutConstraintOrientationVertical];

    self.summaryCard = [[NSView alloc] initWithFrame:NSZeroRect];
    self.summaryCard.translatesAutoresizingMaskIntoConstraints = NO;
    self.summaryCard.wantsLayer = YES;
    self.summaryCard.layer.cornerRadius = 8;
    self.summaryCard.layer.backgroundColor = [NSColor.textBackgroundColor colorWithAlphaComponent:0.72].CGColor;
    [self.summaryCard addSubview:self.summaryLabel];
    [self.summaryCard setContentHuggingPriority:NSLayoutPriorityRequired
                                 forOrientation:NSLayoutConstraintOrientationVertical];

    self.headersView = [SBTextView standardTextView];
    self.headersView.editable = NO;
    self.headersView.font = [NSFont monospacedSystemFontOfSize:11 weight:NSFontWeightRegular];
    self.headersScroll = [[NSScrollView alloc] initWithFrame:NSZeroRect];
    self.headersScroll.documentView = self.headersView;
    self.headersScroll.hasVerticalScroller = YES;
    self.headersScroll.borderType = NSNoBorder;
    self.headersScroll.drawsBackground = YES;
    self.headersScroll.translatesAutoresizingMaskIntoConstraints = NO;
    self.headersScroll.hidden = YES;
    self.headersScroll.wantsLayer = YES;
    self.headersScroll.layer.cornerRadius = 8;
    self.headersScroll.layer.masksToBounds = YES;

    self.previewHost = [[NSView alloc] initWithFrame:NSZeroRect];
    self.previewHost.translatesAutoresizingMaskIntoConstraints = NO;
    self.previewHost.hidden = YES;
    self.previewHost.wantsLayer = YES;
    self.previewHost.layer.cornerRadius = 8;
    self.previewHost.layer.masksToBounds = YES;
    self.previewHost.layer.backgroundColor = NSColor.textBackgroundColor.CGColor;

    self.imagePreview = [[NSImageView alloc] initWithFrame:NSZeroRect];
    self.imagePreview.imageScaling = NSImageScaleProportionallyDown;
    self.imagePreview.translatesAutoresizingMaskIntoConstraints = NO;
    self.imagePreview.hidden = YES;

    WKWebViewConfiguration *cfg = [[WKWebViewConfiguration alloc] init];
    self.htmlPreview = [[WKWebView alloc] initWithFrame:NSZeroRect configuration:cfg];
    self.htmlPreview.translatesAutoresizingMaskIntoConstraints = NO;
    self.htmlPreview.hidden = YES;
    self.htmlPreview.navigationDelegate = self;

    [self.previewHost addSubview:self.imagePreview];
    [self.previewHost addSubview:self.htmlPreview];

    self.responseView = [SBTextView standardTextView];
    self.responseView.editable = NO;
    self.responseView.font = [NSFont monospacedSystemFontOfSize:11 weight:NSFontWeightRegular];
    self.responseView.minSize = NSMakeSize(0, 0);
    self.responseView.maxSize = NSMakeSize(CGFLOAT_MAX, CGFLOAT_MAX);
    self.responseView.verticallyResizable = YES;
    self.responseView.horizontallyResizable = NO;
    self.responseView.autoresizingMask = NSViewWidthSizable;
    if (self.responseView.textContainer) {
        self.responseView.textContainer.widthTracksTextView = YES;
        self.responseView.textContainer.containerSize = NSMakeSize(200, CGFLOAT_MAX);
    }
    self.responseScroll = [[NSScrollView alloc] initWithFrame:NSZeroRect];
    self.responseScroll.documentView = self.responseView;
    self.responseScroll.hasVerticalScroller = YES;
    self.responseScroll.hasHorizontalScroller = NO;
    self.responseScroll.autohidesScrollers = YES;
    self.responseScroll.borderType = NSNoBorder;
    self.responseScroll.drawsBackground = YES;
    self.responseScroll.translatesAutoresizingMaskIntoConstraints = NO;
    self.responseScroll.wantsLayer = YES;
    self.responseScroll.layer.cornerRadius = 8;
    self.responseScroll.layer.masksToBounds = YES;
    self.responseView.frame = NSMakeRect(0, 0, 400, 200);

    self.findField = [SBTextField standardField];
    self.findField.placeholderString = @"在正文中查找";
    self.findField.delegate = self;
    ((NSTextField *)self.findField).target = self;
    ((NSTextField *)self.findField).action = @selector(findChanged:);
    self.findCountLabel = [self makeLabel:@"" font:[NSFont systemFontOfSize:11] color:[NSColor secondaryLabelColor]];
    NSButton *findPrev = [NSButton buttonWithTitle:@"↑" target:self action:@selector(findPrev:)];
    NSButton *findNext = [NSButton buttonWithTitle:@"↓" target:self action:@selector(findNext:)];
    findPrev.bezelStyle = NSBezelStyleInline;
    findNext.bezelStyle = NSBezelStyleInline;
    self.findBar = [NSStackView stackViewWithViews:@[ self.findField, findPrev, findNext, self.findCountLabel ]];
    ((NSStackView *)self.findBar).orientation = NSUserInterfaceLayoutOrientationHorizontal;
    ((NSStackView *)self.findBar).alignment = NSLayoutAttributeCenterY;
    ((NSStackView *)self.findBar).spacing = 6;
    self.findBar.translatesAutoresizingMaskIntoConstraints = NO;
    [self.findBar setContentHuggingPriority:NSLayoutPriorityRequired
                             forOrientation:NSLayoutConstraintOrientationVertical];
    [self.findField setContentHuggingPriority:NSLayoutPriorityDefaultLow
                               forOrientation:NSLayoutConstraintOrientationHorizontal];

    self.responseColumn = [NSStackView stackViewWithViews:@[ self.findBar, self.responseScroll ]];
    self.responseColumn.orientation = NSUserInterfaceLayoutOrientationVertical;
    self.responseColumn.alignment = NSLayoutAttributeLeading;
    self.responseColumn.distribution = NSStackViewDistributionFill;
    self.responseColumn.spacing = 6;
    self.responseColumn.translatesAutoresizingMaskIntoConstraints = NO;
    self.responseColumn.hidden = YES;
    [self.responseScroll setContentHuggingPriority:1 forOrientation:NSLayoutConstraintOrientationVertical];
    [self.responseColumn setHuggingPriority:1 forOrientation:NSLayoutConstraintOrientationVertical];

    self.formatButton = [NSButton checkboxWithTitle:@"格式化" target:self action:@selector(formatToggled:)];
    self.formatButton.state = NSControlStateValueOn;
    self.formatButton.font = [NSFont systemFontOfSize:11];
    self.formatButton.controlSize = NSControlSizeSmall;
    self.htmlModeButton = [NSButton buttonWithTitle:@"预览网页" target:self action:@selector(htmlModeToggled:)];
    self.refetchButton = [NSButton buttonWithTitle:@"重新获取" target:self action:@selector(refetchClicked:)];
    self.expandBodyButton = [NSButton buttonWithTitle:@"显示全部" target:self action:@selector(expandBodyClicked:)];
    self.urlCopyButton = [NSButton buttonWithTitle:@"复制 URL" target:self action:@selector(copyURLClicked:)];
    self.bodyCopyButton = [NSButton buttonWithTitle:@"复制响应" target:self action:@selector(copyBodyClicked:)];
    self.inspectorButton = [NSButton buttonWithTitle:@"系统检查器" target:self action:@selector(inspectorClicked:)];
    for (NSButton *b in @[ self.htmlModeButton, self.refetchButton, self.expandBodyButton,
                           self.urlCopyButton, self.bodyCopyButton, self.inspectorButton ]) {
        b.bezelStyle = NSBezelStyleRoundRect;
        b.font = [NSFont systemFontOfSize:11];
        b.controlSize = NSControlSizeSmall;
    }
    self.htmlModeButton.hidden = YES;
    self.expandBodyButton.hidden = YES;
    self.htmlModeButton.toolTip = @"在 HTML 纯文本与沙箱网页渲染之间切换";
    self.expandBodyButton.toolTip = @"大文档默认只预览前几万字符以免卡顿；点击加载已缓存的全部正文";
    self.detailActionRow = [NSStackView stackViewWithViews:@[
        self.formatButton, self.htmlModeButton, self.expandBodyButton, self.refetchButton,
        self.urlCopyButton, self.bodyCopyButton, self.inspectorButton
    ]];
    self.detailActionRow.orientation = NSUserInterfaceLayoutOrientationHorizontal;
    self.detailActionRow.alignment = NSLayoutAttributeCenterY;
    self.detailActionRow.spacing = 6;
    self.detailActionRow.translatesAutoresizingMaskIntoConstraints = NO;
    self.detailActionRow.hidden = YES;
    [self.detailActionRow setContentHuggingPriority:NSLayoutPriorityRequired
                                     forOrientation:NSLayoutConstraintOrientationVertical];
    [self.detailActionRow setHuggingPriority:NSLayoutPriorityRequired
                               forOrientation:NSLayoutConstraintOrientationVertical];

    // 详情顶栏：Tab 顶到面板边缘；动作条仅在预览等需要时出现。
    self.detailChrome = [NSStackView stackViewWithViews:@[
        self.detailTabs, self.detailActionRow
    ]];
    self.detailChrome.orientation = NSUserInterfaceLayoutOrientationVertical;
    self.detailChrome.alignment = NSLayoutAttributeLeading;
    self.detailChrome.spacing = 4;
    self.detailChrome.edgeInsets = NSEdgeInsetsMake(2, 6, 0, 6);
    self.detailChrome.translatesAutoresizingMaskIntoConstraints = NO;
    [self.detailChrome setHuggingPriority:NSLayoutPriorityRequired
                            forOrientation:NSLayoutConstraintOrientationVertical];
    [self.detailChrome setContentHuggingPriority:NSLayoutPriorityRequired
                                  forOrientation:NSLayoutConstraintOrientationVertical];

    self.detailBodyHost = [[NSView alloc] initWithFrame:NSZeroRect];
    self.detailBodyHost.translatesAutoresizingMaskIntoConstraints = NO;
    [self.detailBodyHost setContentHuggingPriority:1 forOrientation:NSLayoutConstraintOrientationVertical];
    [self.detailBodyHost setContentCompressionResistancePriority:1 forOrientation:NSLayoutConstraintOrientationVertical];
    [self.detailBodyHost addSubview:self.summaryCard];
    [self.detailBodyHost addSubview:self.headersScroll];
    [self.detailBodyHost addSubview:self.previewHost];
    [self.detailBodyHost addSubview:self.responseColumn];
    self.summaryCard.hidden = YES;

    [self.detailPane addSubview:self.detailChrome];
    [self.detailPane addSubview:self.detailBodyHost];

    self.splitView = [[NSSplitView alloc] initWithFrame:NSZeroRect];
    self.splitView.vertical = NO;
    self.splitView.dividerStyle = NSSplitViewDividerStyleThin;
    self.splitView.translatesAutoresizingMaskIntoConstraints = NO;
    self.splitView.delegate = self;
    // 列表分栏宽/高由偏好记忆，不走系统 autosave，避免与默认偏宽冲突。
    [self.splitView addSubview:self.listColumn];
    [self.splitView addSubview:self.detailPane];
    CGFloat listH = [BrowserNetworkPreferences sharedPreferences].listPaneHeight;
    self.listColumn.frame = NSMakeRect(0, 0, 320, listH);
    self.detailPane.frame = NSMakeRect(0, 0, 320, 220);
    [self.splitView setHoldingPriority:NSLayoutPriorityDefaultLow forSubviewAtIndex:0];
    [self.splitView setHoldingPriority:NSLayoutPriorityDefaultLow forSubviewAtIndex:1];
    [self.splitView setContentHuggingPriority:1 forOrientation:NSLayoutConstraintOrientationVertical];
    [self.splitView setContentCompressionResistancePriority:1 forOrientation:NSLayoutConstraintOrientationVertical];

    self.statusBar = [self makeLabel:@"" font:[NSFont systemFontOfSize:11] color:[NSColor secondaryLabelColor]];
    [self.statusBar setContentHuggingPriority:NSLayoutPriorityRequired
                               forOrientation:NSLayoutConstraintOrientationVertical];

    [self.contentColumn addSubview:self.topBar];
    [self.contentColumn addSubview:self.splitView];
    [self.contentColumn addSubview:self.statusBar];

    [NSLayoutConstraint activateConstraints:@[
        [self.chromeRoot.topAnchor constraintEqualToAnchor:root.topAnchor],
        [self.chromeRoot.bottomAnchor constraintEqualToAnchor:root.bottomAnchor],
        [self.chromeRoot.leadingAnchor constraintEqualToAnchor:root.leadingAnchor],
        [self.chromeRoot.trailingAnchor constraintEqualToAnchor:root.trailingAnchor],

        [self.resizeHandle.leadingAnchor constraintEqualToAnchor:root.leadingAnchor],
        [self.resizeHandle.topAnchor constraintEqualToAnchor:root.topAnchor],
        [self.resizeHandle.bottomAnchor constraintEqualToAnchor:root.bottomAnchor],
        [self.resizeHandle.widthAnchor constraintEqualToConstant:kResizeHandleWidth],

        [self.edgeSeparator.leadingAnchor constraintEqualToAnchor:root.leadingAnchor],
        [self.edgeSeparator.topAnchor constraintEqualToAnchor:root.topAnchor],
        [self.edgeSeparator.bottomAnchor constraintEqualToAnchor:root.bottomAnchor],
        [self.edgeSeparator.widthAnchor constraintEqualToConstant:1],

        [self.contentColumn.topAnchor constraintEqualToAnchor:self.chromeRoot.topAnchor],
        [self.contentColumn.bottomAnchor constraintEqualToAnchor:self.chromeRoot.bottomAnchor],
        [self.contentColumn.leadingAnchor constraintEqualToAnchor:self.chromeRoot.leadingAnchor],
        [self.contentColumn.trailingAnchor constraintEqualToAnchor:self.chromeRoot.trailingAnchor],

        [self.topBar.topAnchor constraintEqualToAnchor:self.contentColumn.topAnchor constant:2],
        [self.topBar.leadingAnchor constraintEqualToAnchor:self.contentColumn.leadingAnchor],
        [self.topBar.trailingAnchor constraintEqualToAnchor:self.contentColumn.trailingAnchor],
        [self.topBar.heightAnchor constraintEqualToConstant:30],

        [self.domProbeButton.leadingAnchor constraintEqualToAnchor:self.topBar.leadingAnchor constant:4],
        [self.domProbeButton.centerYAnchor constraintEqualToAnchor:self.topBar.centerYAnchor],
        [self.typeChips.leadingAnchor constraintEqualToAnchor:self.domProbeButton.trailingAnchor constant:4],
        [self.typeChips.centerYAnchor constraintEqualToAnchor:self.topBar.centerYAnchor],
        [topTools.trailingAnchor constraintEqualToAnchor:self.topBar.trailingAnchor constant:-4],
        [topTools.centerYAnchor constraintEqualToAnchor:self.topBar.centerYAnchor],
        [self.typeChips.trailingAnchor constraintLessThanOrEqualToAnchor:topTools.leadingAnchor constant:-8],

        [self.listFilterRow.topAnchor constraintEqualToAnchor:self.listColumn.topAnchor constant:4],
        [self.listFilterRow.leadingAnchor constraintEqualToAnchor:self.listColumn.leadingAnchor constant:6],
        [self.listFilterRow.trailingAnchor constraintEqualToAnchor:self.listColumn.trailingAnchor constant:-6],
        [self.listFilterRow.heightAnchor constraintEqualToConstant:26],
        [self.filterField.heightAnchor constraintEqualToConstant:24],

        [self.listScroll.topAnchor constraintEqualToAnchor:self.listFilterRow.bottomAnchor constant:4],
        [self.listScroll.leadingAnchor constraintEqualToAnchor:self.listColumn.leadingAnchor],
        [self.listScroll.trailingAnchor constraintEqualToAnchor:self.listColumn.trailingAnchor],
        [self.listScroll.bottomAnchor constraintEqualToAnchor:self.listColumn.bottomAnchor],

        [self.splitView.topAnchor constraintEqualToAnchor:self.topBar.bottomAnchor constant:2],
        [self.splitView.leadingAnchor constraintEqualToAnchor:self.contentColumn.leadingAnchor],
        [self.splitView.trailingAnchor constraintEqualToAnchor:self.contentColumn.trailingAnchor],
        [self.splitView.bottomAnchor constraintEqualToAnchor:self.statusBar.topAnchor constant:-2],

        [self.statusBar.leadingAnchor constraintEqualToAnchor:self.contentColumn.leadingAnchor constant:8],
        [self.statusBar.trailingAnchor constraintEqualToAnchor:self.contentColumn.trailingAnchor constant:-8],
        [self.statusBar.bottomAnchor constraintEqualToAnchor:self.contentColumn.bottomAnchor constant:-4],

        [self.emptyLabel.centerXAnchor constraintEqualToAnchor:self.listScroll.centerXAnchor],
        [self.emptyLabel.centerYAnchor constraintEqualToAnchor:self.listScroll.centerYAnchor],
        [self.emptyLabel.leadingAnchor constraintGreaterThanOrEqualToAnchor:self.listScroll.leadingAnchor constant:16],
        [self.emptyLabel.trailingAnchor constraintLessThanOrEqualToAnchor:self.listScroll.trailingAnchor constant:-16],

        [self.detailChrome.topAnchor constraintEqualToAnchor:self.detailPane.topAnchor],
        [self.detailChrome.leadingAnchor constraintEqualToAnchor:self.detailPane.leadingAnchor],
        [self.detailChrome.trailingAnchor constraintEqualToAnchor:self.detailPane.trailingAnchor],

        [self.detailTabs.widthAnchor constraintEqualToAnchor:self.detailChrome.widthAnchor constant:-12],

        [self.summaryLabel.topAnchor constraintEqualToAnchor:self.summaryCard.topAnchor constant:8],
        [self.summaryLabel.leadingAnchor constraintEqualToAnchor:self.summaryCard.leadingAnchor constant:10],
        [self.summaryLabel.trailingAnchor constraintEqualToAnchor:self.summaryCard.trailingAnchor constant:-10],
        [self.summaryLabel.bottomAnchor constraintEqualToAnchor:self.summaryCard.bottomAnchor constant:-8],

        [self.detailBodyHost.topAnchor constraintEqualToAnchor:self.detailChrome.bottomAnchor constant:4],
        [self.detailBodyHost.leadingAnchor constraintEqualToAnchor:self.detailPane.leadingAnchor constant:6],
        [self.detailBodyHost.trailingAnchor constraintEqualToAnchor:self.detailPane.trailingAnchor constant:-6],
        [self.detailBodyHost.bottomAnchor constraintEqualToAnchor:self.detailPane.bottomAnchor constant:-6],

        [self.summaryCard.topAnchor constraintEqualToAnchor:self.detailBodyHost.topAnchor],
        [self.summaryCard.leadingAnchor constraintEqualToAnchor:self.detailBodyHost.leadingAnchor],
        [self.summaryCard.trailingAnchor constraintEqualToAnchor:self.detailBodyHost.trailingAnchor],
        [self.summaryCard.bottomAnchor constraintLessThanOrEqualToAnchor:self.detailBodyHost.bottomAnchor],

        [self.headersScroll.topAnchor constraintEqualToAnchor:self.detailBodyHost.topAnchor],
        [self.headersScroll.leadingAnchor constraintEqualToAnchor:self.detailBodyHost.leadingAnchor],
        [self.headersScroll.trailingAnchor constraintEqualToAnchor:self.detailBodyHost.trailingAnchor],
        [self.headersScroll.bottomAnchor constraintEqualToAnchor:self.detailBodyHost.bottomAnchor],

        [self.previewHost.topAnchor constraintEqualToAnchor:self.detailBodyHost.topAnchor],
        [self.previewHost.leadingAnchor constraintEqualToAnchor:self.detailBodyHost.leadingAnchor],
        [self.previewHost.trailingAnchor constraintEqualToAnchor:self.detailBodyHost.trailingAnchor],
        [self.previewHost.bottomAnchor constraintEqualToAnchor:self.detailBodyHost.bottomAnchor],

        [self.responseColumn.topAnchor constraintEqualToAnchor:self.detailBodyHost.topAnchor],
        [self.responseColumn.leadingAnchor constraintEqualToAnchor:self.detailBodyHost.leadingAnchor],
        [self.responseColumn.trailingAnchor constraintEqualToAnchor:self.detailBodyHost.trailingAnchor],
        [self.responseColumn.bottomAnchor constraintEqualToAnchor:self.detailBodyHost.bottomAnchor],
        [self.findBar.widthAnchor constraintEqualToAnchor:self.responseColumn.widthAnchor],
        [self.responseScroll.widthAnchor constraintEqualToAnchor:self.responseColumn.widthAnchor],

        [self.imagePreview.topAnchor constraintEqualToAnchor:self.previewHost.topAnchor],
        [self.imagePreview.leadingAnchor constraintEqualToAnchor:self.previewHost.leadingAnchor],
        [self.imagePreview.trailingAnchor constraintEqualToAnchor:self.previewHost.trailingAnchor],
        [self.imagePreview.bottomAnchor constraintEqualToAnchor:self.previewHost.bottomAnchor],

        [self.htmlPreview.topAnchor constraintEqualToAnchor:self.previewHost.topAnchor],
        [self.htmlPreview.leadingAnchor constraintEqualToAnchor:self.previewHost.leadingAnchor],
        [self.htmlPreview.trailingAnchor constraintEqualToAnchor:self.previewHost.trailingAnchor],
        [self.htmlPreview.bottomAnchor constraintEqualToAnchor:self.previewHost.bottomAnchor],

        [self.findField.widthAnchor constraintGreaterThanOrEqualToConstant:120],
    ]];

    [self updateDetailVisibility];
}

- (void)applyWidth:(CGFloat)width {
    if (!self.visible || self.poppedOut) return;
    CGFloat next = MIN(kSidebarMaxWidth, MAX(kSidebarMinWidth, width));
    self.currentWidth = next;
    self.widthConstraint.constant = next;
}

#pragma mark - NSSplitViewDelegate

- (CGFloat)splitView:(NSSplitView *)splitView constrainMinCoordinate:(CGFloat)proposedMinimumPosition ofSubviewAt:(NSInteger)dividerIndex {
    (void)proposedMinimumPosition;
    (void)dividerIndex;
    return splitView.isVertical ? 140.0 : 100.0;
}

- (CGFloat)splitView:(NSSplitView *)splitView constrainMaxCoordinate:(CGFloat)proposedMaximumPosition ofSubviewAt:(NSInteger)dividerIndex {
    (void)dividerIndex;
    CGFloat total = splitView.isVertical ? NSWidth(splitView.bounds) : NSHeight(splitView.bounds);
    return MAX(splitView.isVertical ? 140.0 : 100.0, total - (splitView.isVertical ? 240.0 : 140.0));
}

- (BOOL)splitView:(NSSplitView *)splitView canCollapseSubview:(NSView *)subview {
    (void)splitView;
    (void)subview;
    return NO;
}

- (void)splitViewDidResizeSubviews:(NSNotification *)notification {
    (void)notification;
    if (self.suppressSplitPersist || !self.splitView) return;
    if (self.splitView.isVertical) {
        CGFloat w = NSWidth(self.listColumn.frame);
        if (w >= 140) {
            [BrowserNetworkPreferences sharedPreferences].listPaneWidth = w;
        }
    } else {
        CGFloat h = NSHeight(self.listColumn.frame);
        if (h >= 100) {
            [BrowserNetworkPreferences sharedPreferences].listPaneHeight = h;
        }
    }
}

- (void)applySavedListPaneSize {
    if (!self.splitView || self.splitView.subviews.count < 2) return;
    self.suppressSplitPersist = YES;
    BrowserNetworkPreferences *p = [BrowserNetworkPreferences sharedPreferences];
    if (self.splitView.isVertical) {
        CGFloat total = NSWidth(self.splitView.bounds);
        CGFloat w = p.listPaneWidth;
        if (total > 0) {
            w = MIN(w, MAX(140.0, total - 240.0));
        }
        [self.splitView setPosition:w ofDividerAtIndex:0];
    } else {
        CGFloat total = NSHeight(self.splitView.bounds);
        CGFloat h = p.listPaneHeight;
        if (total > 0) {
            h = MIN(h, MAX(100.0, total - 140.0));
        }
        [self.splitView setPosition:h ofDividerAtIndex:0];
    }
    self.suppressSplitPersist = NO;
}

#pragma mark - Visibility / popout

- (void)installChromeRootConstraintsInHost:(NSView *)host {
    if (!host || !self.chromeRoot) return;
    self.chromeRoot.translatesAutoresizingMaskIntoConstraints = NO;
    [NSLayoutConstraint activateConstraints:@[
        [self.chromeRoot.leadingAnchor constraintEqualToAnchor:host.leadingAnchor],
        [self.chromeRoot.trailingAnchor constraintEqualToAnchor:host.trailingAnchor],
        [self.chromeRoot.topAnchor constraintEqualToAnchor:host.topAnchor],
        [self.chromeRoot.bottomAnchor constraintEqualToAnchor:host.bottomAnchor],
    ]];
}

- (void)preparePreviewWebViewForTeardown {
    // 关闭/迁移窗口前先停掉预览 WKWebView，避免随窗销毁时 WebKit 卡死。
    @try {
        [self.htmlPreview stopLoading];
        [self.htmlPreview loadHTMLString:@"" baseURL:nil];
    } @catch (__unused NSException *ex) {
    }
    self.htmlPreview.hidden = YES;
    self.imagePreview.hidden = YES;
    self.previewHost.hidden = YES;
}

- (void)reclaimChromeRootToSidebarHost {
    [self preparePreviewWebViewForTeardown];
    if (self.chromeRoot.superview != self.view) {
        [self.chromeRoot removeFromSuperview];
        [self.view addSubview:self.chromeRoot];
        [self installChromeRootConstraintsInHost:self.view];
    }
    self.splitView.vertical = NO;
    [self.splitView adjustSubviews];
    __weak typeof(self) weakSelf = self;
    dispatch_async(dispatch_get_main_queue(), ^{
        [weakSelf applySavedListPaneSize];
    });
    self.popButton.toolTip = @"弹出独立窗口";
    if (@available(macOS 11.0, *)) {
        self.popButton.image = [NSImage imageWithSystemSymbolName:@"arrow.up.forward.app" accessibilityDescription:@"弹出"];
    }
    self.resizeHandle.hidden = NO;
    self.edgeSeparator.hidden = NO;
    self.closeButton.toolTip = @"关闭侧栏";
}

/// 关闭独立窗口并完全收起监视器（不重入 [panel close]）。
/// @param hidePanel 是否自行 orderOut；系统标题栏关闭过程中应传 NO。
- (void)dismissPoppedPanelCompletelyHidingPanel:(BOOL)hidePanel {
    if (self.isDismissingPanel) return;
    self.isDismissingPanel = YES;

    NSPanel *panel = self.panel;
    if (panel) {
        // 先摘掉 delegate，避免 orderOut/close 再进 windowWillClose 形成重入。
        panel.delegate = nil;
        if (panel.frame.size.width > 50 && panel.frame.size.height > 50) {
            [BrowserNetworkPreferences sharedPreferences].windowFrameString = NSStringFromRect(panel.frame);
        }
    }

    self.poppedOut = NO;
    self.panel = nil;

    // 先停预览再迁移视图，避免关窗瞬间 WebKit 同步销毁卡死。
    [self reclaimChromeRootToSidebarHost];

    self.visible = NO;
    self.widthConstraint.constant = 0;
    self.view.hidden = YES;
    [self stopCaptureIfNeeded];

    if (hidePanel && panel) {
        [panel orderOut:nil];
    }

    id<BrowserNetworkMonitorControllerDelegate> delegate = self.delegate;
    if ([delegate respondsToSelector:@selector(networkMonitorVisibilityDidChange:)]) {
        [delegate networkMonitorVisibilityDidChange:self];
    }
    [delegate networkMonitorDidRequestClose:self];

    self.isDismissingPanel = NO;
}

- (void)dismissPoppedPanelCompletely {
    [self dismissPoppedPanelCompletelyHidingPanel:YES];
}

- (void)setVisible:(BOOL)visible animated:(BOOL)animated {
    if (self.isDismissingPanel) return;

    // 已弹出独立窗时：侧栏 setVisible:YES 无效；setVisible:NO 表示彻底关闭。
    if (self.poppedOut) {
        if (!visible) {
            [self dismissPoppedPanelCompletely];
        }
        return;
    }

    BOOL already = (self.visible == visible);
    if (already && visible && self.widthConstraint.constant > 1) return;
    if (already && !visible && self.widthConstraint.constant < 1) return;

    self.visible = visible;
    if (visible) {
        self.currentWidth = [BrowserNetworkPreferences sharedPreferences].sidebarWidth;
        self.view.hidden = NO;
        [self ensureCaptureStarted];
        [self reloadListPreservingSelection];
        [self syncDOMProbeButtonState];
        __weak typeof(self) weakSelf = self;
        dispatch_async(dispatch_get_main_queue(), ^{
            [weakSelf applySavedListPaneSize];
        });
    } else {
        [self stopCaptureIfNeeded];
    }
    CGFloat target = visible ? self.currentWidth : 0;
    void (^finish)(void) = ^{
        if (!self.visible) {
            self.view.hidden = YES;
        }
        if ([self.delegate respondsToSelector:@selector(networkMonitorVisibilityDidChange:)]) {
            [self.delegate networkMonitorVisibilityDidChange:self];
        }
    };
    if (animated && self.view.superview) {
        [NSAnimationContext runAnimationGroup:^(NSAnimationContext *context) {
            context.duration = 0.2;
            self.widthConstraint.animator.constant = target;
        } completionHandler:finish];
    } else {
        self.widthConstraint.constant = target;
        finish();
    }
    if (visible) {
        [self.delegate networkMonitor:self didChangeWidth:self.currentWidth];
    }
}

- (void)togglePopOut {
    if (self.poppedOut) {
        [self dockPanelIfNeeded];
        [self setVisible:YES animated:YES];
    } else {
        [self popOutClicked:nil];
    }
}

- (void)popOutClicked:(id)sender {
    (void)sender;
    if (self.isDismissingPanel) return;
    if (self.poppedOut) {
        [self dockPanelIfNeeded];
        [self setVisible:YES animated:YES];
        return;
    }
    NSRect frame = NSMakeRect(0, 0, 960, 640);
    NSString *saved = [BrowserNetworkPreferences sharedPreferences].windowFrameString;
    if (saved.length) {
        NSRect r = NSRectFromString(saved);
        if (r.size.width > 200 && r.size.height > 200) frame = r;
    }
    NSPanel *panel = [[NSPanel alloc] initWithContentRect:frame
                                                styleMask:(NSWindowStyleMaskTitled | NSWindowStyleMaskClosable | NSWindowStyleMaskResizable | NSWindowStyleMaskMiniaturizable)
                                                  backing:NSBackingStoreBuffered
                                                    defer:NO];
    panel.title = @"网络监视器";
    panel.minSize = NSMakeSize(640, 420);
    panel.releasedWhenClosed = NO;
    panel.delegate = self;
    panel.hidesOnDeactivate = NO;
    [self applyKeepFrontToPanel:panel];

    [self.chromeRoot removeFromSuperview];
    NSView *content = panel.contentView;
    [content addSubview:self.chromeRoot];
    [self installChromeRootConstraintsInHost:content];
    self.splitView.vertical = YES;
    [self.splitView adjustSubviews];
    self.popButton.toolTip = @"贴回侧栏";
    if (@available(macOS 11.0, *)) {
        self.popButton.image = [NSImage imageWithSystemSymbolName:@"rectangle.dock" accessibilityDescription:@"贴回侧栏"];
    }
    self.resizeHandle.hidden = YES;
    self.edgeSeparator.hidden = YES;
    self.closeButton.toolTip = @"关闭窗口";

    self.panel = panel;
    self.poppedOut = YES;
    __weak typeof(self) weakSelf = self;
    dispatch_async(dispatch_get_main_queue(), ^{
        [weakSelf applySavedListPaneSize];
    });
    // Hide sidebar slot but keep capture
    self.visible = NO;
    self.widthConstraint.constant = 0;
    self.view.hidden = YES;
    [panel center];
    [panel makeKeyAndOrderFront:nil];
    [self ensureCaptureStarted];
    if ([self.delegate respondsToSelector:@selector(networkMonitorVisibilityDidChange:)]) {
        [self.delegate networkMonitorVisibilityDidChange:self];
    }
}

/// 贴回侧栏（保留监视器打开）。不得在 windowWillClose 里再 [panel close]。
- (void)dockPanelIfNeeded {
    if (!self.poppedOut || self.isDismissingPanel) return;

    NSPanel *panel = self.panel;
    if (panel) {
        panel.delegate = nil;
        if (panel.frame.size.width > 50 && panel.frame.size.height > 50) {
            [BrowserNetworkPreferences sharedPreferences].windowFrameString = NSStringFromRect(panel.frame);
        }
    }

    self.poppedOut = NO;
    [self reclaimChromeRootToSidebarHost];
    self.panel = nil;

    if (panel) {
        [panel orderOut:nil];
    }
}

- (void)applyKeepFrontToPanel:(NSPanel *)panel {
    BOOL front = [BrowserNetworkPreferences sharedPreferences].panelKeepFront;
    panel.floatingPanel = front;
    panel.level = front ? NSFloatingWindowLevel : NSNormalWindowLevel;
}

- (void)applyPanelKeepFront {
    if (self.panel) [self applyKeepFrontToPanel:self.panel];
}

- (BOOL)windowShouldClose:(NSWindow *)sender {
    if (sender != self.panel) return YES;
    if (self.isDismissingPanel) return NO;
    // 拦截标题栏关闭：不让系统走 close 路径（会进 windowWillClose 再动 WKWebView 易卡死）。
    // 下一拍自行收起并 orderOut。
    __weak typeof(self) weakSelf = self;
    dispatch_async(dispatch_get_main_queue(), ^{
        [weakSelf dismissPoppedPanelCompletelyHidingPanel:YES];
    });
    return NO;
}

- (void)windowWillClose:(NSNotification *)notification {
    if (notification.object != self.panel) return;
    // 兜底：若仍进入 willClose（例如程序化 close），异步收起且不再 orderOut/close。
    if (self.isDismissingPanel) return;
    __weak typeof(self) weakSelf = self;
    dispatch_async(dispatch_get_main_queue(), ^{
        [weakSelf dismissPoppedPanelCompletelyHidingPanel:NO];
    });
}

#pragma mark - Capture / tab

- (BrowserNetworkSession *)sessionForTab:(BrowserTab *)tab {
    if (!tab.tabID) return nil;
    BrowserNetworkSession *s = [self.sessionsByTab objectForKey:tab.tabID];
    if (!s) {
        s = [[BrowserNetworkSession alloc] initWithTabID:tab.tabID];
        [self.sessionsByTab setObject:s forKey:tab.tabID];
    }
    return s;
}

- (void)attachToTab:(BrowserTab *)tab webView:(WKWebView *)webView {
    BOOL sameTab = (tab != nil && self.activeTab.tabID && [tab.tabID isEqual:self.activeTab.tabID]);
    BOOL sameWV = (webView != nil && webView == self.activeWebView);
    self.activeTab = tab;
    self.activeWebView = webView;
    if (!self.isPresented) return;
    if (!tab) {
        [self.capture stop];
        self.activeSession = nil;
        [self reloadListPreservingSelection];
        return;
    }
    BrowserNetworkSession *session = [self sessionForTab:tab];
    BOOL sameSession = (session == self.activeSession);
    self.activeSession = session;
    if (webView) {
        [self.capture startForWebView:webView session:session];
    } else {
        [self.capture stop];
    }
    // 同标签刷新导航时不要整表重建过滤 UI，避免闪烁与额外开销。
    if (!(sameTab && sameWV && sameSession)) {
        [self syncFilterUIFromSession];
    }
    [self reloadListPreservingSelection];
}

- (void)ensureCaptureStarted {
    BrowserTab *tab = self.activeTab ?: [self.delegate networkMonitorCurrentTab:self];
    WKWebView *wv = self.activeWebView ?: [self.delegate networkMonitorCurrentWebView:self];
    if (!tab) {
        tab = [self.delegate networkMonitorCurrentTab:self];
    }
    if (!wv) {
        wv = [self.delegate networkMonitorCurrentWebView:self];
    }
    [self attachToTab:tab webView:wv];
}

- (void)stopCaptureIfNeeded {
    if (self.isPresented) return;
    [self.capture stop];
    // Drop body caches to free memory
    for (BrowserNetworkSession *s in self.sessionsByTab.objectEnumerator) {
        for (BrowserNetworkEntry *e in s.entries) {
            e.bodyText = nil;
            e.bodyData = nil;
            if (e.bodyState == BrowserNetworkBodyStateReady || e.bodyState == BrowserNetworkBodyStateTruncated) {
                e.bodyState = BrowserNetworkBodyStateNone;
            }
        }
    }
}

- (void)notifyMainDocumentNavigationStartedForWebView:(WKWebView *)webView {
    if (!self.isPresented) return;
    // 打开监视器后，当前页上的点击跳转也必须进入录制。
    if (webView != self.activeWebView && webView != self.capture.webView) {
        BrowserTab *tab = [self.delegate networkMonitorCurrentTab:self];
        if (tab.webView == webView) {
            [self attachToTab:tab webView:webView];
        } else {
            return;
        }
    }
    [self.capture noteNavigationStarted];
    [self reloadListPreservingSelection];
    [self updateStatusBar];
}

- (void)notifyMainDocumentCommittedForWebView:(WKWebView *)webView {
    if (!self.isPresented) return;
    if (webView != self.activeWebView && webView != self.capture.webView) {
        BrowserTab *tab = [self.delegate networkMonitorCurrentTab:self];
        if (tab.webView == webView) {
            [self attachToTab:tab webView:webView];
        } else {
            return;
        }
    }
    [self.capture refreshProbesAfterNavigation];
    [self updateStatusBar];
}

- (void)notifyWebViewURLChanged:(WKWebView *)webView {
    if (!self.isPresented || !webView) return;
    if (webView != self.activeWebView && webView != self.capture.webView) {
        BrowserTab *tab = [self.delegate networkMonitorCurrentTab:self];
        if (tab.webView == webView) {
            [self attachToTab:tab webView:webView];
        } else {
            return;
        }
    }
    [self.capture noteWebViewURLChanged:webView.URL];
    [self reloadListPreservingSelection];
    [self updateStatusBar];
}

#pragma mark - Actions

- (void)closeClicked:(id)sender {
    (void)sender;
    if (self.poppedOut) {
        [self dismissPoppedPanelCompletely];
        return;
    }
    [self setVisible:NO animated:YES];
    [self.delegate networkMonitorDidRequestClose:self];
}

- (void)pauseClicked:(id)sender {
    (void)sender;
    if (!self.activeSession) return;
    if (self.activeSession.paused) {
        [self.capture resume];
        self.pauseButton.toolTip = @"暂停记录";
        if (@available(macOS 11.0, *)) {
            self.pauseButton.image = [NSImage imageWithSystemSymbolName:@"pause.fill" accessibilityDescription:@"暂停"];
        }
    } else {
        [self.capture pause];
        self.pauseButton.toolTip = @"继续记录";
        if (@available(macOS 11.0, *)) {
            self.pauseButton.image = [NSImage imageWithSystemSymbolName:@"play.fill" accessibilityDescription:@"继续"];
        }
    }
    [self updateStatusBar];
}

- (void)clearClicked:(id)sender {
    (void)sender;
    [self.activeSession clear];
}

- (void)typeChipChanged:(id)sender {
    (void)sender;
    if (!self.activeSession) return;
    self.activeSession.filterType = (BrowserNetworkFilterType)self.typeChips.selectedSegment;
    [self reloadListPreservingSelection];
}

- (void)applyListDensityFromPreferences {
    BOOL compact = [BrowserNetworkPreferences sharedPreferences].listCompactMode;
    self.tableView.rowHeight = compact ? 22.0 : 38.0;
    [self.tableView reloadData];
    [self.tableView noteHeightOfRowsWithIndexesChanged:
        [NSIndexSet indexSetWithIndexesInRange:NSMakeRange(0, (NSUInteger)MAX(0, self.tableView.numberOfRows))]];
}

- (void)listModeChanged:(id)sender {
    (void)sender;
    BOOL compact = (self.listModeChips.selectedSegment == 0);
    [BrowserNetworkPreferences sharedPreferences].listCompactMode = compact;
    [self applyListDensityFromPreferences];
}

- (void)domProbeClicked:(id)sender {
    (void)sender;
    if ([self.delegate respondsToSelector:@selector(networkMonitorDidRequestToggleDOMInspector:)]) {
        [self.delegate networkMonitorDidRequestToggleDOMInspector:self];
    }
    [self syncDOMProbeButtonState];
}

- (void)syncDOMProbeButtonState {
    BOOL on = NO;
    if ([self.delegate respondsToSelector:@selector(networkMonitorDOMInspectorIsActive:)]) {
        on = [self.delegate networkMonitorDOMInspectorIsActive:self];
    }
    self.domProbeButton.toolTip = on ? @"关闭 DOM 探针" : @"开启 DOM 探针";
    if (@available(macOS 11.0, *)) {
        NSString *symbol = on ? @"viewfinder.circle.fill" : @"viewfinder";
        self.domProbeButton.image = [NSImage imageWithSystemSymbolName:symbol
                                              accessibilityDescription:self.domProbeButton.toolTip];
    }
    if (@available(macOS 10.14, *)) {
        self.domProbeButton.contentTintColor = on ? [NSColor controlAccentColor] : [NSColor secondaryLabelColor];
    }
}

- (void)filterChanged:(id)sender {
    (void)sender;
    if (!self.activeSession) return;
    self.activeSession.filterQuery = self.filterField.stringValue ?: @"";
    [self reloadListPreservingSelection];
}

- (void)controlTextDidChange:(NSNotification *)obj {
    if (obj.object == self.filterField) {
        [self filterChanged:nil];
    } else if (obj.object == self.findField) {
        [self findChanged:nil];
    }
}

- (void)quickFilterChanged:(id)sender {
    (void)sender;
    if (!self.activeSession) return;
    self.activeSession.filterFailuresOnly = self.failFilterButton.state == NSControlStateValueOn;
    self.activeSession.filterThirdPartyOnly = self.thirdPartyButton.state == NSControlStateValueOn;
    self.activeSession.filterSlowOnly = self.slowButton.state == NSControlStateValueOn;
    [self reloadListPreservingSelection];
}

- (void)preserveHistoryToggled:(id)sender {
    (void)sender;
    BOOL on = self.preserveHistoryButton.state == NSControlStateValueOn;
    [BrowserNetworkPreferences sharedPreferences].preserveHistoryOnNavigation = on;
    [self updateStatusBar];
}

- (void)moreClicked:(id)sender {
    NSMenu *menu = [[NSMenu alloc] initWithTitle:@"设置"];
    BrowserNetworkPreferences *p = [BrowserNetworkPreferences sharedPreferences];
    NSMenuItem *preserve = [[NSMenuItem alloc] initWithTitle:@"导航时保留历史（记录全部请求）"
                                                      action:@selector(togglePreserve:)
                                               keyEquivalent:@""];
    preserve.state = p.preserveHistoryOnNavigation ? NSControlStateValueOn : NSControlStateValueOff;
    preserve.target = self;
    NSMenuItem *xhr = [[NSMenuItem alloc] initWithTitle:@"捕获 XHR/Fetch 正文" action:@selector(toggleXHR:) keyEquivalent:@""];
    xhr.state = p.captureXHRBodies ? NSControlStateValueOn : NSControlStateValueOff;
    xhr.target = self;
    NSMenuItem *mask = [[NSMenuItem alloc] initWithTitle:@"掩码敏感请求头" action:@selector(toggleMask:) keyEquivalent:@""];
    mask.state = p.maskSensitiveHeaders ? NSControlStateValueOn : NSControlStateValueOff;
    mask.target = self;
    NSMenuItem *front = [[NSMenuItem alloc] initWithTitle:@"独立窗口前置" action:@selector(toggleFront:) keyEquivalent:@""];
    front.state = p.panelKeepFront ? NSControlStateValueOn : NSControlStateValueOff;
    front.target = self;
    [menu addItem:preserve];
    [menu addItem:xhr];
    [menu addItem:mask];
    [menu addItem:front];
    [NSMenu popUpContextMenu:menu withEvent:NSApp.currentEvent forView:self.moreButton];
    (void)sender;
}

- (void)togglePreserve:(id)sender {
    (void)sender;
    BrowserNetworkPreferences *p = [BrowserNetworkPreferences sharedPreferences];
    p.preserveHistoryOnNavigation = !p.preserveHistoryOnNavigation;
    self.preserveHistoryButton.state = p.preserveHistoryOnNavigation ? NSControlStateValueOn : NSControlStateValueOff;
    [self updateStatusBar];
}
- (void)toggleXHR:(id)sender {
    (void)sender;
    BrowserNetworkPreferences *p = [BrowserNetworkPreferences sharedPreferences];
    p.captureXHRBodies = !p.captureXHRBodies;
    [self.capture reinstallOptionalHooks];
}
- (void)toggleMask:(id)sender {
    (void)sender;
    BrowserNetworkPreferences *p = [BrowserNetworkPreferences sharedPreferences];
    p.maskSensitiveHeaders = !p.maskSensitiveHeaders;
    [self refreshDetail];
}
- (void)toggleFront:(id)sender {
    (void)sender;
    BrowserNetworkPreferences *p = [BrowserNetworkPreferences sharedPreferences];
    p.panelKeepFront = !p.panelKeepFront;
}

- (void)detailTabChanged:(id)sender {
    (void)sender;
    if (self.activeSession) {
        self.activeSession.detailSegment = self.detailTabs.selectedSegment;
    }
    [self updateDetailVisibility];
    [self refreshDetail];
}

- (void)formatToggled:(id)sender {
    (void)sender;
    self.prettyFormat = self.formatButton.state == NSControlStateValueOn;
    [self refreshDetail];
}

- (void)htmlModeToggled:(id)sender {
    (void)sender;
    self.htmlRenderMode = !self.htmlRenderMode;
    // 切换模式时强制按当前封存正文刷新一次展示。
    self.htmlPreviewEntryID = nil;
    [self refreshDetail];
}

- (void)updateHTMLModeButtonForEntry:(BrowserNetworkEntry *)e segment:(NSInteger)seg {
    BOOL show = (seg == 2) && e.isHTMLLike && e.bodyText.length > 0;
    self.htmlModeButton.hidden = !show;
    if (!show) return;
    if (self.htmlRenderMode) {
        self.htmlModeButton.title = @"查看源码";
        self.htmlModeButton.toolTip = @"切换回 HTML 纯文本";
    } else {
        self.htmlModeButton.title = @"预览网页";
        self.htmlModeButton.toolTip = @"在沙箱中渲染 HTML（不执行脚本）";
    }
}

- (void)refetchClicked:(id)sender {
    (void)sender;
    BrowserNetworkEntry *e = self.activeSession.selectedEntry;
    if (!e) return;
    self.detailTextFingerprint = nil;
    self.htmlPreviewEntryID = nil;
    __weak typeof(self) weakSelf = self;
    [self.bodyLoader loadBodyForEntry:e inWebView:self.activeWebView bypassCache:YES completion:^(BrowserNetworkEntry *entry) {
        (void)entry;
        [weakSelf refreshDetail];
    }];
}

- (void)expandBodyClicked:(id)sender {
    (void)sender;
    BrowserNetworkEntry *e = self.activeSession.selectedEntry;
    if (!e) return;
    e.bodyPreviewExpanded = !e.bodyPreviewExpanded;
    self.detailTextFingerprint = nil;
    self.htmlPreviewEntryID = nil;
    if (e.bodyPreviewExpanded && e.bodyText.length > kSoftPreviewChars) {
        // 先让出主线程一帧，避免点击当下同步灌入超大字符串造成假死。
        self.responseView.string = @"正在展开全文…";
        self.expandBodyButton.title = @"收起预览";
        __weak typeof(self) weakSelf = self;
        dispatch_async(dispatch_get_main_queue(), ^{
            [weakSelf refreshDetail];
        });
        return;
    }
    [self refreshDetail];
}

- (void)copyURLClicked:(id)sender {
    (void)sender;
    NSString *u = self.activeSession.selectedEntry.urlString;
    if (u.length) {
        NSPasteboard *pb = NSPasteboard.generalPasteboard;
        [pb clearContents];
        [pb setString:u forType:NSPasteboardTypeString];
    }
}

- (void)copyBodyClicked:(id)sender {
    (void)sender;
    NSString *t = self.activeSession.selectedEntry.bodyText;
    if (t.length) {
        NSPasteboard *pb = NSPasteboard.generalPasteboard;
        [pb clearContents];
        [pb setString:t forType:NSPasteboardTypeString];
    }
}

- (void)inspectorClicked:(id)sender {
    (void)sender;
    [self.delegate networkMonitorDidRequestOpenWebInspector:self];
}

#pragma mark - List

- (void)syncFilterUIFromSession {
    BrowserNetworkSession *s = self.activeSession;
    if (!s) return;
    self.typeChips.selectedSegment = (NSInteger)s.filterType;
    self.filterField.stringValue = s.filterQuery ?: @"";
    self.failFilterButton.state = s.filterFailuresOnly ? NSControlStateValueOn : NSControlStateValueOff;
    self.thirdPartyButton.state = s.filterThirdPartyOnly ? NSControlStateValueOn : NSControlStateValueOff;
    self.slowButton.state = s.filterSlowOnly ? NSControlStateValueOn : NSControlStateValueOff;
    // 旧版曾有「响应/时序」段索引，越界则回摘要。
    NSInteger seg = s.detailSegment;
    if (seg < 0 || seg > 2) seg = 0;
    self.detailTabs.selectedSegment = seg;
    s.detailSegment = seg;
}

- (void)reloadListPreservingSelection {
    BrowserNetworkEntry *sel = self.activeSession.selectedEntry;
    BOOL keepHTMLMode = self.htmlRenderMode;
    NSString *keepPreviewID = self.htmlPreviewEntryID;
    self.displayedEntries = self.activeSession ? [self.activeSession filteredEntries] : @[];
    [self.tableView reloadData];
    self.emptyLabel.hidden = self.displayedEntries.count > 0;
    if (sel) {
        NSInteger idx = [self.displayedEntries indexOfObject:sel];
        if (idx != NSNotFound) {
            // 屏蔽因 reload+重选触发的 selectionDidChange，避免把「预览网页」打回源码。
            id oldDelegate = self.tableView.delegate;
            self.tableView.delegate = nil;
            [self.tableView selectRowIndexes:[NSIndexSet indexSetWithIndex:idx] byExtendingSelection:NO];
            self.tableView.delegate = oldDelegate;
            self.activeSession.selectedEntry = sel;
        }
    }
    self.htmlRenderMode = keepHTMLMode;
    self.htmlPreviewEntryID = keepPreviewID;
    [self updateStatusBar];
    [self updateChipLabels];
    [self refreshDetail];
}

- (void)updateChipLabels {
    // 窄侧栏保持短标签，计数放到底栏，避免 Segment 把布局撑爆。
    (void)[self.activeSession countsByType];
}

- (void)updateStatusBar {
    NSUInteger total = self.activeSession.entries.count;
    NSUInteger shown = self.displayedEntries.count;
    NSString *rec = self.activeSession.paused ? @"已暂停" : (self.activeSession.recording ? @"录制中" : @"未录制");
    BOOL keep = [BrowserNetworkPreferences sharedPreferences].preserveHistoryOnNavigation;
    NSString *hist = keep ? @"保留历史" : @"仅当前页";
    self.statusBar.stringValue = [NSString stringWithFormat:@"%@ · %@ · 已记录 %lu · 筛选后 %lu",
                                  rec, hist, (unsigned long)total, (unsigned long)shown];
}

- (NSInteger)numberOfRowsInTableView:(NSTableView *)tableView {
    (void)tableView;
    return (NSInteger)self.displayedEntries.count;
}

- (NSView *)tableView:(NSTableView *)tableView viewForTableColumn:(NSTableColumn *)tableColumn row:(NSInteger)row {
    (void)tableColumn;
    BOOL compact = [BrowserNetworkPreferences sharedPreferences].listCompactMode;
    NSString *cid = compact ? @"netRowCompact" : @"netRowDetail";
    NSTableCellView *cell = [tableView makeViewWithIdentifier:cid owner:self];
    if (!cell) {
        cell = [[NSTableCellView alloc] initWithFrame:NSZeroRect];
        cell.identifier = cid;
        NSTextField *title = [NSTextField labelWithString:@""];
        title.translatesAutoresizingMaskIntoConstraints = NO;
        title.lineBreakMode = NSLineBreakByTruncatingMiddle;
        title.tag = 1;
        [cell addSubview:title];
        cell.textField = title;
        if (compact) {
            title.font = [NSFont systemFontOfSize:11 weight:NSFontWeightMedium];
            [NSLayoutConstraint activateConstraints:@[
                [title.leadingAnchor constraintEqualToAnchor:cell.leadingAnchor constant:6],
                [title.trailingAnchor constraintEqualToAnchor:cell.trailingAnchor constant:-6],
                [title.centerYAnchor constraintEqualToAnchor:cell.centerYAnchor],
            ]];
        } else {
            NSTextField *sub = [NSTextField labelWithString:@""];
            sub.translatesAutoresizingMaskIntoConstraints = NO;
            sub.font = [NSFont systemFontOfSize:10];
            sub.textColor = [NSColor secondaryLabelColor];
            sub.lineBreakMode = NSLineBreakByTruncatingMiddle;
            sub.tag = 2;
            [cell addSubview:sub];
            title.font = [NSFont systemFontOfSize:11 weight:NSFontWeightMedium];
            [NSLayoutConstraint activateConstraints:@[
                [title.leadingAnchor constraintEqualToAnchor:cell.leadingAnchor constant:6],
                [title.trailingAnchor constraintEqualToAnchor:cell.trailingAnchor constant:-6],
                [title.topAnchor constraintEqualToAnchor:cell.topAnchor constant:3],
                [sub.leadingAnchor constraintEqualToAnchor:title.leadingAnchor],
                [sub.trailingAnchor constraintEqualToAnchor:title.trailingAnchor],
                [sub.topAnchor constraintEqualToAnchor:title.bottomAnchor constant:0],
            ]];
        }
    }
    if (row < 0 || row >= (NSInteger)self.displayedEntries.count) return cell;
    BrowserNetworkEntry *e = self.displayedEntries[row];
    NSTextField *title = [cell viewWithTag:1];
    NSTextField *sub = [cell viewWithTag:2];
    NSString *method = e.method.length ? e.method : @"GET";
    if (e.failed || e.statusCode >= 400) {
        title.textColor = [NSColor systemRedColor];
    } else {
        title.textColor = [NSColor labelColor];
    }
    if (compact) {
        // 单行：文件名为主，附带状态 / 类型 / 耗时。
        title.stringValue = [NSString stringWithFormat:@"%@  %@  %@ · %@ · %@",
                             method, e.shortName, e.displayStatus,
                             BrowserNetworkResourceTypeDisplayName(e.resourceType),
                             e.displayDuration];
        if (sub) sub.hidden = YES;
    } else {
        title.stringValue = [NSString stringWithFormat:@"%@  %@   %@", method, e.shortName, e.displayStatus];
        if (sub) {
            sub.hidden = NO;
            // 第二行：完整路径（含 query）。
            sub.stringValue = e.pathForList ?: (e.urlString ?: @"—");
            sub.toolTip = e.urlString;
        }
    }
    return cell;
}

- (void)tableViewSelectionDidChange:(NSNotification *)notification {
    (void)notification;
    NSInteger row = self.tableView.selectedRow;
    if (row < 0 || row >= (NSInteger)self.displayedEntries.count) {
        self.activeSession.selectedEntry = nil;
        self.htmlRenderMode = NO;
        self.htmlPreviewEntryID = nil;
        [self refreshDetail];
        return;
    }
    BrowserNetworkEntry *e = self.displayedEntries[row];
    // 同一条目（列表因新请求刷新而重选）不得重置预览模式，也不得再次触发正文加载。
    if (self.activeSession.selectedEntry == e) {
        return;
    }
    self.activeSession.selectedEntry = e;
    // 换资源时 HTML 预览回到默认纯文本；大正文重新走软截断预览。
    self.htmlRenderMode = NO;
    self.htmlPreviewEntryID = nil;
    self.detailTextFingerprint = nil;
    e.bodyPreviewExpanded = NO;
    [self refreshDetail];
    if ([self entryNeedsBodyLoad:e]) {
        __weak typeof(self) weakSelf = self;
        [self.bodyLoader loadBodyForEntry:e inWebView:self.activeWebView bypassCache:NO completion:^(BrowserNetworkEntry *entry) {
            if (weakSelf.activeSession.selectedEntry == entry) {
                [weakSelf refreshDetail];
            }
        }];
    }
}

#pragma mark - Detail

- (void)showDetailBodyMode:(NSString *)mode {
    // mode: summary | headers | preview | text | none
    BOOL summary = [mode isEqualToString:@"summary"];
    BOOL headers = [mode isEqualToString:@"headers"];
    BOOL preview = [mode isEqualToString:@"preview"];
    BOOL text = [mode isEqualToString:@"text"];
    self.detailBodyHost.hidden = !(summary || headers || preview || text);
    self.summaryCard.hidden = !summary;
    self.headersScroll.hidden = !headers;
    self.previewHost.hidden = !preview;
    self.responseColumn.hidden = !text;
    if (!preview) {
        self.imagePreview.hidden = YES;
        self.htmlPreview.hidden = YES;
    }
}

- (void)updateContextualActionsForEntry:(BrowserNetworkEntry *)e segment:(NSInteger)seg {
    // 各 Tab 只露出与自己相关的动作；摘要/标头不显示正文工具条。
    BOOL showBar = (seg == 0 || seg == 2) && (e != nil);
    self.detailActionRow.hidden = !showBar;
    if (!showBar) {
        self.htmlModeButton.hidden = YES;
        self.expandBodyButton.hidden = YES;
        return;
    }
    BOOL isPreview = (seg == 2);
    BOOL isSummary = (seg == 0);
    self.formatButton.hidden = !isPreview;
    self.htmlModeButton.hidden = !(isPreview && e.isHTMLLike && e.bodyText.length > 0);
    self.refetchButton.hidden = !isPreview;
    self.expandBodyButton.hidden = !(isPreview && [self entryNeedsExpandControl:e]);
    if (!self.expandBodyButton.hidden) {
        self.expandBodyButton.title = e.bodyPreviewExpanded ? @"收起预览" : @"显示全部";
    }
    self.bodyCopyButton.hidden = !isPreview;
    self.urlCopyButton.hidden = !isSummary;
    self.inspectorButton.hidden = !isSummary;
    if (isPreview) {
        [self updateHTMLModeButtonForEntry:e segment:seg];
    }
}

- (void)updateDetailVisibility {
    NSInteger seg = self.detailTabs.selectedSegment;
    if (seg == 0) {
        [self showDetailBodyMode:@"summary"];
    } else if (seg == 1) {
        [self showDetailBodyMode:@"headers"];
    } else if (seg == 2) {
        // refreshDetail 按类型决定 preview / text
        [self showDetailBodyMode:@"text"];
    } else {
        [self showDetailBodyMode:@"none"];
    }
}

- (BOOL)entryNeedsBodyLoad:(BrowserNetworkEntry *)e {
    if (!e) return NO;
    // 已封存快照：不再自动取正文（避免用「当前页」覆盖历史请求）。
    if (e.bodySealed) return NO;
    // XHR/Fetch 禁止点选后自动重放；只展示请求当下钩子已截获的正文。
    if (e.resourceType == BrowserNetworkResourceTypeXHR) return NO;
    if (e.bodyState == BrowserNetworkBodyStateLoading) return NO;
    if (e.isImageLike) return (e.bodyData.length == 0);
    if (e.bodyText.length > 0 || e.bodyData.length > 0) {
        return (e.bodyState != BrowserNetworkBodyStateReady
                && e.bodyState != BrowserNetworkBodyStateTruncated);
    }
    return (e.bodyState == BrowserNetworkBodyStateNone || e.bodyState == BrowserNetworkBodyStateFailed);
}

- (NSString *)xhrBodyMissingHint {
    BOOL on = [BrowserNetworkPreferences sharedPreferences].captureXHRBodies;
    if (on) {
        return @"未在请求发生时捕获到正文。\n\n"
               @"XHR/Fetch 的响应体只会在页面实际发请求时截获；点选时再次请求会因缺少原 method/参数/鉴权而失败（如 HTTP 400）。\n\n"
               @"请刷新当前页面，让监视器在请求当下重新捕获。";
    }
    return @"未开启「捕获 XHR/Fetch 正文」。\n\n"
           @"请在监视器菜单中开启该选项，然后刷新页面；"
           @"正文只在请求发生时记录，不会在点选资源时重新请求。";
}

- (BOOL)entryNeedsExpandControl:(BrowserNetworkEntry *)e {
    if (!e) return NO;
    NSUInteger stored = e.bodyText.length;
    NSUInteger original = MAX(e.bodyOriginalCharCount, stored);
    if (e.bodyPreviewExpanded) {
        return stored > kSoftPreviewChars || original > stored || e.bodyState == BrowserNetworkBodyStateTruncated;
    }
    return stored > kSoftPreviewChars || original > stored || e.bodyState == BrowserNetworkBodyStateTruncated;
}

- (NSString *)rawPreviewBodyForEntry:(BrowserNetworkEntry *)e {
    NSString *body = e.bodyText ?: @"";
    if (body.length == 0) return body;
    if (!e.bodyPreviewExpanded && body.length > kSoftPreviewChars) {
        return [body substringToIndex:kSoftPreviewChars];
    }
    return body;
}

- (NSString *)previewTextForEntry:(BrowserNetworkEntry *)e {
    NSString *body = e.bodyText ?: @"";
    if (body.length == 0) return body;
    NSUInteger original = MAX(e.bodyOriginalCharCount, body.length);
    if (!e.bodyPreviewExpanded && body.length > kSoftPreviewChars) {
        NSString *head = [body substringToIndex:kSoftPreviewChars];
        return [head stringByAppendingFormat:
                @"\n\n————\n已截断预览：显示前 %lu / 共 %lu 字符（避免大文档卡顿）。\n点击工具栏「显示全部」查看已缓存正文。",
                (unsigned long)kSoftPreviewChars, (unsigned long)original];
    }
    if (e.bodyState == BrowserNetworkBodyStateTruncated || original > body.length) {
        return [body stringByAppendingFormat:
                @"\n\n————\n正文在采集时已截断至 %lu 字符（原文约 %lu）。可用「重新获取」再试。",
                (unsigned long)body.length, (unsigned long)original];
    }
    return body;
}

- (void)fillResponseTextForEntry:(BrowserNetworkEntry *)e emptyPlaceholder:(NSString *)placeholder {
    NSString *body = [self previewTextForEntry:e];
    BOOL allowPretty = (body.length > 0 && body.length <= kHeavyTextChars
                        && (e.isJSONLike || [e.mimeType.lowercaseString containsString:@"json"]
                            || [e.urlString.lowercaseString.pathExtension isEqualToString:@"json"]));
    if (allowPretty) {
        body = [self prettyJSONIfNeeded:body];
    }
    if (!body.length) {
        if (e.bodyState == BrowserNetworkBodyStateLoading) body = @"加载中…";
        else if (e.bodyState == BrowserNetworkBodyStateFailed) {
            body = [NSString stringWithFormat:@"未能取得正文：%@", e.bodyError ?: @"未知错误"];
        } else {
            body = placeholder;
        }
    }

    NSString *fp = [NSString stringWithFormat:@"%@|%lu|%d|%lu",
                    e.entryID ?: @"",
                    (unsigned long)e.bodyText.length,
                    e.bodyPreviewExpanded ? 1 : 0,
                    (unsigned long)body.length];
    if ([fp isEqualToString:self.detailTextFingerprint]
        && self.responseView.string.length > 0
        && self.findQuery.length == 0) {
        return; // 列表刷新时不要反复灌入大字符串
    }
    self.detailTextFingerprint = fp;

    // 先清查找态，避免对旧 attributedString 做重活。
    [self.findRanges removeAllObjects];
    self.findCountLabel.stringValue = @"";
    self.responseView.string = body;

    NSClipView *clip = self.responseScroll.contentView;
    CGFloat width = MAX(clip.bounds.size.width, self.responseColumn.bounds.size.width);
    if (width < 40) width = MAX(self.detailPane.bounds.size.width - 24, 200);
    [self.responseView.textContainer setContainerSize:NSMakeSize(width, CGFLOAT_MAX)];
    [self.responseView.textContainer setWidthTracksTextView:YES];
    // 大文本禁止 sizeToFit：会对整篇做同步排版，quotes 这类页面会明显卡死。
    if (body.length <= kHeavyTextChars) {
        [self.responseView setFrameSize:NSMakeSize(width, MAX(self.responseView.frame.size.height, 1))];
        [self.responseView sizeToFit];
    } else {
        CGFloat approxLine = 14.0;
        CGFloat approxH = MAX(clip.bounds.size.height, (CGFloat)body.length / 80.0 * approxLine);
        approxH = MIN(approxH, 200000.0); // 硬顶，防止极端高度
        [self.responseView setFrameSize:NSMakeSize(width, approxH)];
    }
    if (self.findQuery.length > 0) {
        [self applyFindHighlights];
    }
}

- (NSString *)maskedHeadersString:(NSDictionary<NSString *, NSString *> *)headers {
    BOOL mask = [BrowserNetworkPreferences sharedPreferences].maskSensitiveHeaders;
    NSArray *sensitive = @[ @"cookie", @"authorization", @"set-cookie", @"proxy-authorization" ];
    NSMutableString *s = [NSMutableString string];
    NSArray *keys = [[headers allKeys] sortedArrayUsingSelector:@selector(caseInsensitiveCompare:)];
    for (NSString *k in keys) {
        NSString *v = headers[k] ?: @"";
        if (mask) {
            for (NSString *sen in sensitive) {
                if ([k.lowercaseString isEqualToString:sen]) {
                    v = @"••••••";
                    break;
                }
            }
        }
        [s appendFormat:@"%@: %@\n", k, v];
    }
    return s;
}

- (NSString *)prettyJSONIfNeeded:(NSString *)text {
    if (!self.prettyFormat || text.length == 0) return text;
    NSData *data = [text dataUsingEncoding:NSUTF8StringEncoding];
    if (!data) return text;
    id obj = [NSJSONSerialization JSONObjectWithData:data options:NSJSONReadingFragmentsAllowed error:nil];
    if (!obj) return text;
    NSData *pretty = [NSJSONSerialization dataWithJSONObject:obj options:NSJSONWritingPrettyPrinted error:nil];
    if (!pretty) return text;
    return [[NSString alloc] initWithData:pretty encoding:NSUTF8StringEncoding] ?: text;
}

- (NSString *)bodySourceBadge:(BrowserNetworkEntry *)e {
    switch (e.bodySource) {
        case BrowserNetworkBodySourceDOMSnapshot: return @"DOM 快照";
        case BrowserNetworkBodySourceNetworkRefetch: return @"重新获取";
        case BrowserNetworkBodySourceCacheFetch: return @"缓存/再取";
        case BrowserNetworkBodySourceXHRHook: return @"XHR 钩子";
        default: return @"";
    }
}

- (NSString *)compactSummaryForEntry:(BrowserNetworkEntry *)e segment:(NSInteger)seg {
    (void)seg;
    NSString *badge = [self bodySourceBadge:e];
    NSMutableString *sum = [NSMutableString string];
    [sum appendFormat:@"%@ %@  ·  %@  ·  %@  ·  %@",
     e.method ?: @"GET", e.displayStatus,
     BrowserNetworkResourceTypeDisplayName(e.resourceType),
     e.displaySize, e.displayDuration];
    if (e.fromCache) [sum appendString:@"  ·  缓存"];
    [sum appendFormat:@"\n%@", e.urlString ?: @""];
    if (badge.length) [sum appendFormat:@"\n正文来源：%@", badge];
    if (e.bodyState == BrowserNetworkBodyStateLoading) [sum appendString:@"\n正在加载正文…"];
    if (e.bodyState == BrowserNetworkBodyStateFailed) [sum appendFormat:@"\n正文失败：%@", e.bodyError ?: @""];
    if (e.bodyText.length || e.bodyOriginalCharCount > 0) {
        NSUInteger original = MAX(e.bodyOriginalCharCount, e.bodyText.length);
        if (original > e.bodyText.length || e.bodyState == BrowserNetworkBodyStateTruncated) {
            [sum appendFormat:@"\n正文：已存 %lu / 约 %lu 字符（已截断）",
             (unsigned long)e.bodyText.length, (unsigned long)original];
        } else {
            [sum appendFormat:@"\n正文长度：%lu 字符", (unsigned long)e.bodyText.length];
        }
    }
    [sum appendFormat:@"\n\n时序\n总耗时：%@", e.displayDuration];
    if (e.startTime > 0) {
        [sum appendFormat:@"\n开始：%.3f s（相对会话）", e.startTime];
    }
    return sum;
}

- (void)refreshDetail {
    BrowserNetworkEntry *e = self.activeSession.selectedEntry;
    CGFloat labelW = MAX(self.detailPane.bounds.size.width - 28, 160);
    self.summaryLabel.preferredMaxLayoutWidth = labelW;
    if (self.summaryCard.layer) {
        self.summaryCard.layer.backgroundColor = [NSColor.textBackgroundColor colorWithAlphaComponent:0.72].CGColor;
    }

    if (!e) {
        [self showDetailBodyMode:@"summary"];
        [self updateContextualActionsForEntry:nil segment:self.detailTabs.selectedSegment];
        self.htmlModeButton.hidden = YES;
        self.htmlRenderMode = NO;
        self.htmlPreviewEntryID = nil;
        self.summaryLabel.stringValue = @"选择资源查看详情。需要改 DOM / 打断点请用系统 Web Inspector。";
        self.headersView.string = @"";
        self.responseView.string = @"";
        self.imagePreview.image = nil;
        return;
    }
    NSInteger seg = self.detailTabs.selectedSegment;
    // 去掉「点选后重放」留下的假失败，避免摘要一直显示 HTTP 400。
    if (e.resourceType == BrowserNetworkResourceTypeXHR
        && e.bodySource != BrowserNetworkBodySourceXHRHook
        && e.bodyText.length == 0
        && e.bodyState == BrowserNetworkBodyStateFailed) {
        e.bodyState = BrowserNetworkBodyStateNone;
        e.bodyError = nil;
    }
    [self updateContextualActionsForEntry:e segment:seg];

    if (seg == 0) {
        self.summaryLabel.stringValue = [self compactSummaryForEntry:e segment:seg];
        [self showDetailBodyMode:@"summary"];
        self.htmlPreviewEntryID = nil;
        return;
    }

    if (seg == 1) {
        NSMutableString *headers = [NSMutableString string];
        [headers appendFormat:@"%@ %@\n\n", e.method ?: @"GET", e.urlString ?: @""];
        [headers appendString:@"— 请求头 —\n"];
        [headers appendString:[self maskedHeadersString:e.requestHeaders ?: @{}]];
        [headers appendFormat:@"\n— 响应 %@ —\n", e.displayStatus];
        [headers appendString:[self maskedHeadersString:e.responseHeaders ?: @{}]];
        self.headersView.string = headers;
        [self showDetailBodyMode:@"headers"];
        self.htmlPreviewEntryID = nil;
        return;
    }

    // seg == 2 预览（含原「响应」正文能力）
    if (e.isImageLike && e.bodyData.length) {
        [self showDetailBodyMode:@"preview"];
        NSImage *img = [[NSImage alloc] initWithData:e.bodyData];
        self.imagePreview.image = img;
        self.imagePreview.hidden = (img == nil);
        self.htmlPreview.hidden = YES;
    } else if (e.isHTMLLike && e.bodyText.length && self.htmlRenderMode) {
        [self showDetailBodyMode:@"preview"];
        self.imagePreview.hidden = YES;
        self.imagePreview.image = nil;
        self.htmlPreview.hidden = NO;
        NSString *html = [self rawPreviewBodyForEntry:e];
        NSString *htmlFP = [NSString stringWithFormat:@"%@|%lu|%d",
                            e.entryID ?: @"", (unsigned long)html.length, e.bodyPreviewExpanded ? 1 : 0];
        if (![htmlFP isEqualToString:self.htmlPreviewEntryID]) {
            // 大 HTML 也只喂软截断前缀进 WKWebView，展开后再加载已缓存全文。
            [self.htmlPreview loadHTMLString:html baseURL:[NSURL URLWithString:@"about:blank"]];
            self.htmlPreviewEntryID = htmlFP;
        }
    } else {
        [self showDetailBodyMode:@"text"];
        if (!self.htmlRenderMode) {
            self.htmlPreviewEntryID = nil;
        }
        NSString *placeholder = (e.resourceType == BrowserNetworkResourceTypeXHR)
            ? [self xhrBodyMissingHint]
            : @"（无可预览内容。静态资源可点「重新获取」；XHR 请刷新页面以在请求当下捕获。）";
        if (e.resourceType == BrowserNetworkResourceTypeXHR
            && e.bodySource != BrowserNetworkBodySourceXHRHook
            && e.bodyText.length == 0
            && !e.bodySealed) {
            e.bodyState = BrowserNetworkBodyStateNone;
            e.bodyError = nil;
        }
        [self fillResponseTextForEntry:e emptyPlaceholder:placeholder];
    }
}

#pragma mark - Find

- (void)findChanged:(id)sender {
    (void)sender;
    self.findQuery = self.findField.stringValue ?: @"";
    self.findIndex = 0;
    [self applyFindHighlights];
}

- (void)findPrev:(id)sender {
    (void)sender;
    if (self.findRanges.count == 0) return;
    self.findIndex = (self.findIndex - 1 + (NSInteger)self.findRanges.count) % (NSInteger)self.findRanges.count;
    [self revealFindIndex];
}

- (void)findNext:(id)sender {
    (void)sender;
    if (self.findRanges.count == 0) return;
    self.findIndex = (self.findIndex + 1) % (NSInteger)self.findRanges.count;
    [self revealFindIndex];
}

- (void)applyFindHighlights {
    [self.findRanges removeAllObjects];
    NSString *text = self.responseView.string ?: @"";
    NSString *q = self.findQuery;
    if (q.length == 0 || text.length == 0) {
        self.findCountLabel.stringValue = @"";
        return;
    }
    // 超大文本查找只扫前缀，避免主线程扫描整篇卡死。
    NSUInteger scanLen = MIN(text.length, (NSUInteger)(128 * 1024));
    NSMutableAttributedString *attr = [[NSMutableAttributedString alloc] initWithString:text attributes:@{
        NSFontAttributeName: [NSFont monospacedSystemFontOfSize:11 weight:NSFontWeightRegular],
        NSForegroundColorAttributeName: [NSColor labelColor]
    }];
    if (q.length > 0 && scanLen > 0) {
        NSRange search = NSMakeRange(0, scanLen);
        NSUInteger hitCap = 500;
        while (search.location < scanLen && self.findRanges.count < hitCap) {
            NSRange r = [text rangeOfString:q options:NSCaseInsensitiveSearch range:search];
            if (r.location == NSNotFound || r.location >= scanLen) break;
            [self.findRanges addObject:[NSValue valueWithRange:r]];
            [attr addAttributes:@{
                NSBackgroundColorAttributeName: [[NSColor systemYellowColor] colorWithAlphaComponent:0.35]
            } range:r];
            search.location = NSMaxRange(r);
            search.length = scanLen - search.location;
        }
    }
    [self.responseView.textStorage setAttributedString:attr];
    if (self.findRanges.count) {
        self.findCountLabel.stringValue = [NSString stringWithFormat:@"%ld / %lu", (long)(self.findIndex + 1), (unsigned long)self.findRanges.count];
        [self revealFindIndex];
    } else {
        self.findCountLabel.stringValue = q.length ? @"0" : @"";
    }
}

- (void)revealFindIndex {
    if (self.findIndex < 0 || self.findIndex >= (NSInteger)self.findRanges.count) return;
    NSRange r = self.findRanges[self.findIndex].rangeValue;
    [self.responseView.textStorage addAttribute:NSBackgroundColorAttributeName
                                          value:[[NSColor systemOrangeColor] colorWithAlphaComponent:0.55]
                                          range:r];
    [self.responseView scrollRangeToVisible:r];
    self.findCountLabel.stringValue = [NSString stringWithFormat:@"%ld / %lu", (long)(self.findIndex + 1), (unsigned long)self.findRanges.count];
}

- (void)webView:(WKWebView *)webView
decidePolicyForNavigationAction:(WKNavigationAction *)navigationAction
    preferences:(WKWebpagePreferences *)preferences
decisionHandler:(void (^)(WKNavigationActionPolicy, WKWebpagePreferences *))decisionHandler {
    (void)webView;
    preferences.allowsContentJavaScript = NO;
    if (navigationAction.navigationType == WKNavigationTypeOther) {
        decisionHandler(WKNavigationActionPolicyAllow, preferences);
    } else {
        decisionHandler(WKNavigationActionPolicyCancel, preferences);
    }
}

@end
