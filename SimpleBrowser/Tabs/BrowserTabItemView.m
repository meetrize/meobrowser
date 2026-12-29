#import "BrowserTabItemView.h"
#import "BrowserFaviconService.h"
#import "BrowserFaviconUtil.h"
#import "BrowserShortcutIconPalette.h"

const CGFloat BrowserTabItemAbsoluteMinWidth = 32.0;
const CGFloat BrowserTabItemMinimalSelectedWidth = 48.0;
const CGFloat BrowserTabItemCompactMinWidth = 56.0;
const CGFloat BrowserTabItemCompactMaxWidth = 107.0;
const CGFloat BrowserTabItemComfortMinWidth = 108.0;
const CGFloat BrowserTabItemMinWidth = 108.0; // 历史别名，同 ComfortMinWidth
const CGFloat BrowserTabItemMaxWidth = 200.0;
const CGFloat BrowserTabActiveWidthBonus = 24.0;
const CGFloat BrowserTabFaviconSize = 16.0;
const CGFloat BrowserTabFaviconLeadingPad = 6.0;
const CGFloat BrowserTabFaviconTitleGap = 4.0;
/// Safari 式固定标签：仅 favicon，固定宽度。
const CGFloat BrowserTabPinnedWidth = 32.0;

BrowserTabDisplayMode BrowserTabDisplayModeForWidth(CGFloat width, BOOL isSelected) {
    (void)isSelected; // TS-LRU-1：档位内关闭按钮策略可能区分选中
    if (width >= BrowserTabItemComfortMinWidth - 0.5) {
        return BrowserTabDisplayModeComfortable;
    }
    if (width >= BrowserTabItemCompactMinWidth - 0.5) {
        return BrowserTabDisplayModeCompact;
    }
    return BrowserTabDisplayModeMinimal;
}

static const CGFloat kCloseButtonWidth = 16.0;
static const CGFloat kCloseTrailingPad = 6.0;
static const CGFloat kCloseTitleGap = 4.0;
static const CGFloat kTitleTrailingPad = 8.0;
static const CGFloat kPinAfterFaviconGap = 4.0;
/// 距离 + 时间门控：防卡顿微抖误拖，同时兼顾拖出跟手。
static const CGFloat kReorderDragThreshold = 6.0;
static const NSTimeInterval kReorderDragMinDuration = 0.06;
/// 单帧位移过大：极短按住时视为卡顿「瞬移」；已按住够久则直接开拖。
static const CGFloat kReorderDragTeleportReject = 48.0;
/// 仅当 held 低于此值且单帧大跳时重定防抖起点（不抹掉原始 mouseDown 时间）。
static const NSTimeInterval kReorderDragTeleportResetMaxHeld = 0.06;
/// 超阈值即 commit（1 = 无需额外确认帧）。
static const NSInteger kReorderDragConfirmSamples = 1;
static const CGFloat kPinIconSize = 12.0;
static const CGFloat kAudioButtonSize = 14.0;
static const CGFloat kAudioBadgeSize = 10.0;
static const CGFloat kAudioAfterFaviconGap = 2.0;
static const CGFloat kAIBadgeSize = 10.0;
static const NSTimeInterval kTabHoverTipDelay = 0.65;

static const CGFloat kDefaultTabHeight = 31.0;
static const CGFloat kCloseAlwaysVisibleMinWidth = 120.0;

@interface BrowserTabAudioButton : NSButton
@end

@implementation BrowserTabAudioButton
@end

/// 标题不参与命中，全部由标签本身接收拖拽
@interface BrowserTabTitleLabel : NSTextField
@end

@implementation BrowserTabTitleLabel
- (NSView *)hitTest:(NSPoint)point {
    (void)point;
    return nil;
}
@end

@interface BrowserTabPinIconView : NSImageView
@end

@implementation BrowserTabPinIconView
- (NSView *)hitTest:(NSPoint)point {
    (void)point;
    return nil;
}
@end

@interface BrowserTabFaviconIconView : NSImageView
@end

@implementation BrowserTabFaviconIconView
- (NSView *)hitTest:(NSPoint)point {
    (void)point;
    return nil;
}
@end

@interface BrowserTabFaviconLetterBadgeView : NSView
@property (nonatomic, strong) NSTextField *letterLabel;
@end

@implementation BrowserTabFaviconLetterBadgeView
- (NSView *)hitTest:(NSPoint)point {
    (void)point;
    return nil;
}

- (instancetype)initWithFrame:(NSRect)frameRect {
    self = [super initWithFrame:frameRect];
    if (self) {
        self.wantsLayer = YES;
        self.layer.cornerRadius = 3.0;
        if (@available(macOS 10.15, *)) {
            self.layer.cornerCurve = kCACornerCurveContinuous;
        }
        _letterLabel = [NSTextField labelWithString:@"?"];
        _letterLabel.font = [NSFont systemFontOfSize:9 weight:NSFontWeightSemibold];
        _letterLabel.alignment = NSTextAlignmentCenter;
        _letterLabel.textColor = [NSColor whiteColor];
        _letterLabel.translatesAutoresizingMaskIntoConstraints = NO;
        [self addSubview:_letterLabel];
        [NSLayoutConstraint activateConstraints:@[
            [_letterLabel.centerXAnchor constraintEqualToAnchor:self.centerXAnchor],
            [_letterLabel.centerYAnchor constraintEqualToAnchor:self.centerYAnchor constant:0.5],
        ]];
    }
    return self;
}
@end

@interface BrowserTabAIBadgeView : NSImageView
@end

@implementation BrowserTabAIBadgeView
- (NSView *)hitTest:(NSPoint)point {
    (void)point;
    return nil;
}
@end

/// 已连接 AI 的小徽标；优先用 SF Symbol，旧系统退回自绘「AI」圆点。
static NSImage *BrowserTabAIBadgeImage(void) {
    static NSImage *image = nil;
    static dispatch_once_t once;
    dispatch_once(&once, ^{
        if (@available(macOS 11.0, *)) {
            NSImage *symbol = [NSImage imageWithSystemSymbolName:@"sparkles"
                                       accessibilityDescription:@"AI 已连接"];
            if (symbol) {
                NSImageSymbolConfiguration *cfg =
                    [NSImageSymbolConfiguration configurationWithPointSize:9 weight:NSFontWeightBold];
                image = [symbol imageWithSymbolConfiguration:cfg] ?: symbol;
            }
        }
        if (image) {
            return;
        }
        image = [NSImage imageWithSize:NSMakeSize(12, 12) flipped:NO drawingHandler:^BOOL(NSRect rect) {
            [[NSColor systemPurpleColor] setFill];
            [[NSBezierPath bezierPathWithOvalInRect:rect] fill];
            NSDictionary<NSAttributedStringKey, id> *attrs = @{
                NSFontAttributeName: [NSFont systemFontOfSize:5 weight:NSFontWeightBold],
                NSForegroundColorAttributeName: [NSColor whiteColor],
            };
            NSSize size = [@"AI" sizeWithAttributes:attrs];
            [@"AI" drawAtPoint:NSMakePoint((rect.size.width - size.width) / 2.0,
                                          (rect.size.height - size.height) / 2.0)
                withAttributes:attrs];
            return YES;
        }];
    });
    return image;
}

NSColor *BrowserTabActiveFillColor(void) {
    if ([[NSApp effectiveAppearance].name containsString:@"Dark"]) {
        return [NSColor colorWithCalibratedWhite:0.22 alpha:1.0];
    }
    return [NSColor whiteColor];
}

/// 标题栏 accessory 内系统 toolTip 基本不弹出；用共享浮层模拟 Chrome 悬停提示。
@interface BrowserTabHoverTipWindow : NSObject
@property (nonatomic, strong) NSPanel *panel;
@property (nonatomic, strong) NSTextField *label;
@property (nonatomic, weak) NSView *anchorView;
@property (nonatomic, copy, nullable) NSString *pendingText;
@property (nonatomic, strong, nullable) NSTimer *delayTimer;
+ (instancetype)shared;
- (void)scheduleText:(NSString *)text fromView:(NSView *)view;
- (void)cancelForView:(nullable NSView *)view;
- (void)hide;
@end

@implementation BrowserTabHoverTipWindow

+ (instancetype)shared {
    static BrowserTabHoverTipWindow *instance = nil;
    static dispatch_once_t onceToken;
    dispatch_once(&onceToken, ^{
        instance = [[BrowserTabHoverTipWindow alloc] init];
    });
    return instance;
}

- (instancetype)init {
    self = [super init];
    if (self) {
        _panel = [[NSPanel alloc] initWithContentRect:NSMakeRect(0, 0, 10, 10)
                                            styleMask:NSWindowStyleMaskBorderless
                                              backing:NSBackingStoreBuffered
                                                defer:YES];
        _panel.opaque = NO;
        _panel.backgroundColor = [NSColor clearColor];
        _panel.hasShadow = YES;
        _panel.level = NSFloatingWindowLevel;
        _panel.ignoresMouseEvents = YES;
        _panel.hidesOnDeactivate = YES;
        _panel.releasedWhenClosed = NO;

        NSView *root = [[NSView alloc] initWithFrame:NSZeroRect];
        root.wantsLayer = YES;
        root.layer.cornerRadius = 6.0;
        if (@available(macOS 10.15, *)) {
            root.layer.cornerCurve = kCACornerCurveContinuous;
        }

        _label = [[NSTextField alloc] initWithFrame:NSZeroRect];
        _label.editable = NO;
        _label.selectable = NO;
        _label.bordered = NO;
        _label.drawsBackground = NO;
        _label.font = [NSFont systemFontOfSize:11];
        _label.maximumNumberOfLines = 6;
        _label.lineBreakMode = NSLineBreakByWordWrapping;
        _label.translatesAutoresizingMaskIntoConstraints = NO;
        [root addSubview:_label];
        [NSLayoutConstraint activateConstraints:@[
            [_label.leadingAnchor constraintEqualToAnchor:root.leadingAnchor constant:8],
            [_label.trailingAnchor constraintEqualToAnchor:root.trailingAnchor constant:-8],
            [_label.topAnchor constraintEqualToAnchor:root.topAnchor constant:6],
            [_label.bottomAnchor constraintEqualToAnchor:root.bottomAnchor constant:-6],
        ]];
        _panel.contentView = root;
    }
    return self;
}

- (void)applyAppearance {
    BOOL dark = NO;
    NSAppearance *appearance = self.anchorView.effectiveAppearance ?: NSApp.effectiveAppearance;
    if ([appearance.name containsString:@"Dark"]) {
        dark = YES;
    }
    NSView *root = self.panel.contentView;
    if (dark) {
        root.layer.backgroundColor = [[NSColor colorWithCalibratedWhite:0.18 alpha:0.96] CGColor];
        self.label.textColor = [NSColor whiteColor];
    } else {
        root.layer.backgroundColor = [[NSColor colorWithCalibratedRed:1.0 green:1.0 blue:0.88 alpha:0.98] CGColor];
        self.label.textColor = [NSColor blackColor];
    }
    self.panel.appearance = appearance;
}

- (void)scheduleText:(NSString *)text fromView:(NSView *)view {
    if (text.length == 0 || view == nil || view.window == nil) {
        if (self.anchorView == view) {
            [self hide];
            self.anchorView = nil;
            self.pendingText = nil;
        }
        return;
    }

    // 同一锚点、同一文案：已显示或已在倒计时则不重置，避免 mouseMoved 抖掉 tip。
    if (self.anchorView == view && [self.pendingText isEqualToString:text]) {
        if (self.panel.isVisible || self.delayTimer != nil) {
            return;
        }
    }

    // 文案变化但 tip 已显示：立即更新内容。
    if (self.anchorView == view && self.panel.isVisible && self.delayTimer == nil) {
        self.pendingText = [text copy];
        [self displayText:text fromView:view];
        return;
    }

    [self cancelTimer];
    self.anchorView = view;
    self.pendingText = [text copy];
    __weak typeof(self) weakSelf = self;
    __weak NSView *weakView = view;
    NSString *payload = [text copy];
    self.delayTimer = [NSTimer timerWithTimeInterval:kTabHoverTipDelay
                                             repeats:NO
                                               block:^(NSTimer *timer) {
                                                   (void)timer;
                                                   [weakSelf displayText:payload fromView:weakView];
                                               }];
    [[NSRunLoop mainRunLoop] addTimer:self.delayTimer forMode:NSRunLoopCommonModes];
}

- (void)displayText:(NSString *)text fromView:(NSView *)view {
    if (view == nil || view != self.anchorView || view.window == nil || text.length == 0) {
        return;
    }
    NSPoint windowPoint = [view.window mouseLocationOutsideOfEventStream];
    NSPoint local = [view convertPoint:windowPoint fromView:nil];
    if (![view mouse:local inRect:view.bounds]) {
        [self hide];
        return;
    }

    self.label.stringValue = text;
    self.label.preferredMaxLayoutWidth = 420.0;
    [self applyAppearance];
    [self.label invalidateIntrinsicContentSize];
    NSSize labelSize = [self.label sizeThatFits:NSMakeSize(420.0, CGFLOAT_MAX)];
    CGFloat width = MIN(436.0, MAX(80.0, ceil(labelSize.width) + 16.0));
    CGFloat height = ceil(labelSize.height) + 12.0;
    [self.panel setContentSize:NSMakeSize(width, height)];

    NSRect viewRect = [view convertRect:view.bounds toView:nil];
    NSRect screenRect = [view.window convertRectToScreen:viewRect];
    CGFloat tipX = NSMidX(screenRect) - width * 0.5;
    CGFloat tipY = NSMinY(screenRect) - height - 6.0;
    NSScreen *screen = view.window.screen ?: NSScreen.mainScreen;
    NSRect visible = screen.visibleFrame;
    if (tipX < NSMinX(visible) + 4) {
        tipX = NSMinX(visible) + 4;
    }
    if (tipX + width > NSMaxX(visible) - 4) {
        tipX = NSMaxX(visible) - width - 4;
    }
    if (tipY < NSMinY(visible) + 4) {
        tipY = NSMaxY(screenRect) + 6.0;
    }
    [self.panel setFrameOrigin:NSMakePoint(tipX, tipY)];
    NSWindow *parent = view.window;
    if (parent) {
        NSInteger minLevel = (NSInteger)parent.level + 1;
        if ((NSInteger)self.panel.level < minLevel) {
            self.panel.level = (NSWindowLevel)minLevel;
        }
    }
    [self.panel orderFront:nil];
}

- (void)cancelTimer {
    [self.delayTimer invalidate];
    self.delayTimer = nil;
}

- (void)cancelForView:(NSView *)view {
    if (view != nil && self.anchorView != view) {
        return;
    }
    [self cancelTimer];
    [self hide];
    self.anchorView = nil;
    self.pendingText = nil;
}

- (void)hide {
    [self cancelTimer];
    [self.panel orderOut:nil];
}

@end

@interface BrowserTabItemView ()
@property (nonatomic, strong) NSImageView *faviconImageView;
@property (nonatomic, strong) BrowserTabFaviconLetterBadgeView *faviconLetterBadge;
@property (nonatomic, strong) BrowserTabAIBadgeView *aiBadgeView;
@property (nonatomic, strong) NSButton *audioButton;
@property (nonatomic, strong) NSTextField *titleLabel;
@property (nonatomic, strong) NSImageView *pinIconView;
@property (nonatomic, strong) NSButton *closeButton;
@property (nonatomic, strong) NSLayoutConstraint *heightConstraint;
@property (nonatomic, strong) NSLayoutConstraint *titleTrailingToClose;
@property (nonatomic, strong) NSLayoutConstraint *titleTrailingToEdge;
@property (nonatomic, strong) NSLayoutConstraint *titleLeadingToFavicon;
@property (nonatomic, strong) NSLayoutConstraint *titleLeadingToPin;
@property (nonatomic, strong) NSLayoutConstraint *titleLeadingToAudio;
@property (nonatomic, strong) NSLayoutConstraint *pinLeadingToFavicon;
@property (nonatomic, strong) NSLayoutConstraint *pinLeadingToAudio;
@property (nonatomic, strong) NSLayoutConstraint *audioLeadingToFavicon;
@property (nonatomic, strong) NSLayoutConstraint *audioCenterY;
@property (nonatomic, strong) NSLayoutConstraint *audioTrailingToFavicon;
@property (nonatomic, strong) NSLayoutConstraint *audioBottomToFavicon;
@property (nonatomic, strong) NSLayoutConstraint *audioWidthConstraint;
@property (nonatomic, strong) NSLayoutConstraint *audioHeightConstraint;
@property (nonatomic, copy, nullable) NSString *boundHost;
@property (nonatomic, assign) NSUInteger faviconLoadToken;
@property (nonatomic, assign) CGFloat appliedWidth;
@property (nonatomic, assign) BrowserTabDisplayMode tabDisplayMode;
@property (nonatomic, assign) BOOL pointerInside;
@end

@implementation BrowserTabItemView

+ (NSSet<NSString *> *)keyPathsForValuesAffectingIntrinsicContentSize {
    return [NSSet setWithObjects:@"tabTitle", @"tabSelected", @"tabPinned", nil];
}

- (NSSize)intrinsicContentSize {
    CGFloat height = self.heightConstraint ? self.heightConstraint.constant : kDefaultTabHeight;
    CGFloat width = self.tabPinned ? BrowserTabPinnedWidth : BrowserTabItemMinWidth;
    return NSMakeSize(width, height);
}

- (void)setTabHeight:(CGFloat)height {
    if (!self.heightConstraint) {
        self.heightConstraint = [self.heightAnchor constraintEqualToConstant:height];
        self.heightConstraint.active = YES;
    } else {
        self.heightConstraint.constant = height;
    }
    [self invalidateIntrinsicContentSize];
}

- (instancetype)initWithFrame:(NSRect)frameRect {
    self = [super initWithFrame:frameRect];
    if (self) {
        self.translatesAutoresizingMaskIntoConstraints = NO;
        self.wantsLayer = YES;
        self.layer.masksToBounds = YES;
        _appliedWidth = BrowserTabItemMaxWidth;
        _tabDisplayMode = BrowserTabDisplayModeComfortable;
        _tabTitle = @"";

        _faviconImageView = [[BrowserTabFaviconIconView alloc] initWithFrame:NSZeroRect];
        _faviconImageView.translatesAutoresizingMaskIntoConstraints = NO;
        _faviconImageView.imageScaling = NSImageScaleProportionallyDown;
        _faviconImageView.hidden = YES;
        [self addSubview:_faviconImageView];

        _faviconLetterBadge = [[BrowserTabFaviconLetterBadgeView alloc] initWithFrame:NSZeroRect];
        _faviconLetterBadge.translatesAutoresizingMaskIntoConstraints = NO;
        _faviconLetterBadge.hidden = YES;
        [self addSubview:_faviconLetterBadge];

        _aiBadgeView = [[BrowserTabAIBadgeView alloc] initWithFrame:NSZeroRect];
        _aiBadgeView.translatesAutoresizingMaskIntoConstraints = NO;
        _aiBadgeView.imageScaling = NSImageScaleProportionallyDown;
        _aiBadgeView.image = BrowserTabAIBadgeImage();
        _aiBadgeView.hidden = YES;
        if (@available(macOS 10.14, *)) {
            _aiBadgeView.contentTintColor = [NSColor systemPurpleColor];
        }
        [self addSubview:_aiBadgeView];

        _audioButton = [[BrowserTabAudioButton alloc] initWithFrame:NSZeroRect];
        _audioButton.translatesAutoresizingMaskIntoConstraints = NO;
        _audioButton.bezelStyle = NSBezelStyleInline;
        _audioButton.bordered = NO;
        _audioButton.hidden = YES;
        _audioButton.target = self;
        _audioButton.action = @selector(onToggleMute:);
        [_audioButton setContentHuggingPriority:NSLayoutPriorityRequired
                                  forOrientation:NSLayoutConstraintOrientationHorizontal];
        [_audioButton setContentCompressionResistancePriority:NSLayoutPriorityRequired
                                               forOrientation:NSLayoutConstraintOrientationHorizontal];
        [self addSubview:_audioButton];

        _titleLabel = [BrowserTabTitleLabel labelWithString:@"新标签页"];
        _titleLabel.font = [NSFont systemFontOfSize:12];
        _titleLabel.editable = NO;
        _titleLabel.selectable = NO;
        _titleLabel.usesSingleLineMode = YES;
        _titleLabel.lineBreakMode = NSLineBreakByTruncatingTail;
        _titleLabel.cell.lineBreakMode = NSLineBreakByTruncatingTail;
        _titleLabel.translatesAutoresizingMaskIntoConstraints = NO;
        _titleLabel.refusesFirstResponder = YES;
        [_titleLabel setContentCompressionResistancePriority:NSLayoutPriorityDefaultLow
                                               forOrientation:NSLayoutConstraintOrientationHorizontal];
        [self addSubview:_titleLabel];

        _pinIconView = [[BrowserTabPinIconView alloc] initWithFrame:NSZeroRect];
        _pinIconView.translatesAutoresizingMaskIntoConstraints = NO;
        _pinIconView.imageScaling = NSImageScaleProportionallyDown;
        _pinIconView.hidden = YES;
        if (@available(macOS 11.0, *)) {
            NSImageSymbolConfiguration *config =
                [NSImageSymbolConfiguration configurationWithPointSize:10
                                                                weight:NSFontWeightMedium
                                                                 scale:NSImageSymbolScaleMedium];
            NSImage *symbol = [NSImage imageWithSystemSymbolName:@"pin.fill"
                                        accessibilityDescription:@"固定标签页"];
            _pinIconView.image = symbol ? [symbol imageWithSymbolConfiguration:config] : nil;
            if (@available(macOS 10.14, *)) {
                _pinIconView.contentTintColor = [NSColor secondaryLabelColor];
            }
        }
        [self addSubview:_pinIconView];

        _closeButton = [NSButton buttonWithTitle:@"×" target:self action:@selector(onClose:)];
        _closeButton.bezelStyle = NSBezelStyleInline;
        _closeButton.font = [NSFont systemFontOfSize:12 weight:NSFontWeightMedium];
        _closeButton.translatesAutoresizingMaskIntoConstraints = NO;
        [_closeButton setContentHuggingPriority:NSLayoutPriorityRequired
                                  forOrientation:NSLayoutConstraintOrientationHorizontal];
        [_closeButton setContentCompressionResistancePriority:NSLayoutPriorityRequired
                                               forOrientation:NSLayoutConstraintOrientationHorizontal];
        [self addSubview:_closeButton];

        _titleTrailingToClose = [_titleLabel.trailingAnchor constraintLessThanOrEqualToAnchor:_closeButton.leadingAnchor
                                                                                     constant:-kCloseTitleGap];
        _titleTrailingToEdge = [_titleLabel.trailingAnchor constraintLessThanOrEqualToAnchor:self.trailingAnchor
                                                                                    constant:-kTitleTrailingPad];
        _audioLeadingToFavicon = [_audioButton.leadingAnchor constraintEqualToAnchor:_faviconImageView.trailingAnchor
                                                                            constant:kAudioAfterFaviconGap];
        _audioCenterY = [_audioButton.centerYAnchor constraintEqualToAnchor:self.centerYAnchor];
        _audioTrailingToFavicon = [_audioButton.trailingAnchor constraintEqualToAnchor:_faviconImageView.trailingAnchor
                                                                              constant:2.0];
        _audioBottomToFavicon = [_audioButton.bottomAnchor constraintEqualToAnchor:_faviconImageView.bottomAnchor
                                                                          constant:2.0];
        _audioWidthConstraint = [_audioButton.widthAnchor constraintEqualToConstant:kAudioButtonSize];
        _audioHeightConstraint = [_audioButton.heightAnchor constraintEqualToConstant:kAudioButtonSize];
        _pinLeadingToFavicon = [_pinIconView.leadingAnchor constraintEqualToAnchor:_faviconImageView.trailingAnchor
                                                                          constant:kPinAfterFaviconGap];
        _pinLeadingToAudio = [_pinIconView.leadingAnchor constraintEqualToAnchor:_audioButton.trailingAnchor
                                                                        constant:kPinAfterFaviconGap];
        _titleLeadingToFavicon = [_titleLabel.leadingAnchor constraintEqualToAnchor:_faviconImageView.trailingAnchor
                                                                           constant:BrowserTabFaviconTitleGap];
        _titleLeadingToPin = [_titleLabel.leadingAnchor constraintEqualToAnchor:_pinIconView.trailingAnchor
                                                                       constant:kPinAfterFaviconGap];
        _titleLeadingToAudio = [_titleLabel.leadingAnchor constraintEqualToAnchor:_audioButton.trailingAnchor
                                                                         constant:BrowserTabFaviconTitleGap];

        [NSLayoutConstraint activateConstraints:@[
            [_closeButton.trailingAnchor constraintEqualToAnchor:self.trailingAnchor constant:-kCloseTrailingPad],
            [_closeButton.centerYAnchor constraintEqualToAnchor:self.centerYAnchor],
            [_closeButton.widthAnchor constraintEqualToConstant:kCloseButtonWidth],
            [_closeButton.heightAnchor constraintEqualToConstant:kCloseButtonWidth],

            [_faviconImageView.leadingAnchor constraintEqualToAnchor:self.leadingAnchor
                                                            constant:BrowserTabFaviconLeadingPad],
            [_faviconImageView.centerYAnchor constraintEqualToAnchor:self.centerYAnchor],
            [_faviconImageView.widthAnchor constraintEqualToConstant:BrowserTabFaviconSize],
            [_faviconImageView.heightAnchor constraintEqualToConstant:BrowserTabFaviconSize],

            [_faviconLetterBadge.leadingAnchor constraintEqualToAnchor:_faviconImageView.leadingAnchor],
            [_faviconLetterBadge.trailingAnchor constraintEqualToAnchor:_faviconImageView.trailingAnchor],
            [_faviconLetterBadge.topAnchor constraintEqualToAnchor:_faviconImageView.topAnchor],
            [_faviconLetterBadge.bottomAnchor constraintEqualToAnchor:_faviconImageView.bottomAnchor],

            [_aiBadgeView.trailingAnchor constraintEqualToAnchor:_faviconImageView.trailingAnchor constant:2.0],
            [_aiBadgeView.bottomAnchor constraintEqualToAnchor:_faviconImageView.bottomAnchor constant:1.0],
            [_aiBadgeView.widthAnchor constraintEqualToConstant:kAIBadgeSize],
            [_aiBadgeView.heightAnchor constraintEqualToConstant:kAIBadgeSize],

            _audioWidthConstraint,
            _audioHeightConstraint,
            _audioLeadingToFavicon,
            _audioCenterY,

            _pinLeadingToFavicon,
            [_pinIconView.centerYAnchor constraintEqualToAnchor:self.centerYAnchor],
            [_pinIconView.widthAnchor constraintEqualToConstant:kPinIconSize],
            [_pinIconView.heightAnchor constraintEqualToConstant:kPinIconSize],

            _titleLeadingToFavicon,
            [_titleLabel.centerYAnchor constraintEqualToAnchor:self.centerYAnchor],
            _titleTrailingToClose,
        ]];
        _titleLeadingToPin.active = NO;
        _titleLeadingToAudio.active = NO;
        _pinLeadingToAudio.active = NO;
        _audioTrailingToFavicon.active = NO;
        _audioBottomToFavicon.active = NO;

        [self setContentHuggingPriority:NSLayoutPriorityDefaultLow
                          forOrientation:NSLayoutConstraintOrientationHorizontal];
        [self setContentCompressionResistancePriority:NSLayoutPriorityDefaultLow
                                       forOrientation:NSLayoutConstraintOrientationHorizontal];

        [self updateChromeAppearance];
        [self updateFaviconAppearance];
        [self updateAudioButtonAppearance];
        [self updateDisplayModeLayout];
        [self updateCloseButtonVisibility];

        [[NSNotificationCenter defaultCenter] addObserver:self
                                                 selector:@selector(faviconDidUpdate:)
                                                     name:BrowserFaviconDidUpdateNotification
                                                   object:nil];
    }
    return self;
}

- (void)dealloc {
    [[BrowserTabHoverTipWindow shared] cancelForView:self];
    [[NSNotificationCenter defaultCenter] removeObserver:self];
}

- (void)setTabSelected:(BOOL)tabSelected {
    _tabSelected = tabSelected;
    [self updateChromeAppearance];
    [self updateCloseButtonVisibility];
    [self invalidateIntrinsicContentSize];
}

- (void)setTabPinned:(BOOL)tabPinned {
    if (_tabPinned == tabPinned) {
        return;
    }
    _tabPinned = tabPinned;
    if (tabPinned) {
        self.tabDisplayMode = BrowserTabDisplayModeMinimal;
    } else {
        self.tabDisplayMode = BrowserTabDisplayModeForWidth(self.appliedWidth, self.tabSelected);
    }
    [self updateAudioButtonAppearance];
    [self updateDisplayModeLayout];
    [self updateCloseButtonVisibility];
    [self invalidateIntrinsicContentSize];
}

- (void)setTabTitle:(NSString *)tabTitle {
    NSString *normalized = tabTitle ?: @"";
    if ([_tabTitle isEqualToString:normalized]) {
        return;
    }
    _tabTitle = [normalized copy];
    self.titleLabel.stringValue = normalized.length > 0 ? normalized : @"新标签页";
    [self updateFaviconAppearance];
    [self invalidateIntrinsicContentSize];
}

- (void)setPageURLString:(NSString *)pageURLString {
    NSString *normalized = pageURLString ?: @"";
    if ((_pageURLString == nil && normalized.length == 0)
        || [_pageURLString isEqualToString:normalized]) {
        return;
    }
    _pageURLString = normalized.length > 0 ? [normalized copy] : nil;
    self.boundHost = BrowserFaviconHostFromURLString(normalized);
    [self updateFaviconAppearance];
    [self requestFaviconIfNeeded];
}

- (void)applyLoadedFaviconImage:(NSImage *)image {
    if (image) {
        self.faviconImageView.image = image;
        self.faviconImageView.hidden = NO;
        self.faviconLetterBadge.hidden = YES;
        return;
    }
    [self updateFaviconAppearance];
}

- (void)requestFaviconIfNeeded {
    NSString *urlString = self.pageURLString ?: @"";
    if (urlString.length == 0) {
        return;
    }
    self.faviconLoadToken += 1;
    NSUInteger token = self.faviconLoadToken;
    __weak typeof(self) weakSelf = self;
    [[BrowserFaviconService sharedService] imageForPageURLString:urlString
                                                 preferredIconURL:nil
                                                      triggerFetch:YES
                                                        completion:^(NSImage *image) {
        __strong typeof(weakSelf) strongSelf = weakSelf;
        if (!strongSelf || token != strongSelf.faviconLoadToken) {
            return;
        }
        if (image) {
            [strongSelf applyLoadedFaviconImage:image];
        }
    }];
}

- (void)faviconDidUpdate:(NSNotification *)notification {
    NSString *host = notification.userInfo[BrowserFaviconHostUserInfoKey];
    if (![host isKindOfClass:[NSString class]]) {
        host = nil;
    }
    if (host.length == 0 || self.boundHost.length == 0 || ![host isEqualToString:self.boundHost]) {
        return;
    }
    NSImage *image = [[BrowserFaviconService sharedService] cachedImageForHost:host];
    if (image) {
        [self applyLoadedFaviconImage:image];
    }
}

- (void)setTabToolTip:(NSString *)tabToolTip {
    NSString *normalized = tabToolTip.length > 0 ? [tabToolTip copy] : nil;
    if ((_tabToolTip == nil && normalized == nil) || [_tabToolTip isEqualToString:normalized]) {
        return;
    }
    _tabToolTip = normalized;
    if (self.pointerInside) {
        [self scheduleHoverTipIfNeeded];
    }
}

- (void)setShowsAIBindingIndicator:(BOOL)showsAIBindingIndicator {
    _showsAIBindingIndicator = showsAIBindingIndicator;
    self.aiBadgeView.hidden = !showsAIBindingIndicator;
}

- (void)setShowsAudioIndicator:(BOOL)showsAudioIndicator {
    if (_showsAudioIndicator == showsAudioIndicator) {
        return;
    }
    _showsAudioIndicator = showsAudioIndicator;
    [self updateAudioButtonAppearance];
    [self updateDisplayModeLayout];
}

- (void)setAudioMuted:(BOOL)audioMuted {
    if (_audioMuted == audioMuted) {
        return;
    }
    _audioMuted = audioMuted;
    [self updateAudioButtonAppearance];
}

- (void)updateAudioButtonAppearance {
    BOOL visible = self.showsAudioIndicator;
    self.audioButton.hidden = !visible;
    if (!visible) {
        return;
    }

    if (@available(macOS 11.0, *)) {
        CGFloat pointSize = (self.tabDisplayMode == BrowserTabDisplayModeMinimal) ? 9.0 : 11.0;
        NSImageSymbolConfiguration *config =
            [NSImageSymbolConfiguration configurationWithPointSize:pointSize
                                                            weight:NSFontWeightMedium
                                                             scale:NSImageSymbolScaleMedium];
        NSString *symbolName = self.audioMuted ? @"speaker.slash.fill" : @"speaker.wave.2.fill";
        NSString *a11y = self.audioMuted ? @"取消静音" : @"静音此标签";
        NSImage *symbol = [NSImage imageWithSystemSymbolName:symbolName accessibilityDescription:a11y];
        self.audioButton.image = symbol ? [symbol imageWithSymbolConfiguration:config] : nil;
        self.audioButton.title = @"";
        if (@available(macOS 10.14, *)) {
            self.audioButton.contentTintColor = self.tabSelected ? [NSColor labelColor]
                                                                : [NSColor secondaryLabelColor];
        }
    } else {
        self.audioButton.image = nil;
        self.audioButton.title = self.audioMuted ? @"🔇" : @"🔊";
        self.audioButton.font = [NSFont systemFontOfSize:10];
    }
    self.audioButton.toolTip = self.audioMuted ? @"取消静音" : @"静音此标签";
}

- (void)applyAvailableWidth:(CGFloat)width {
    // 固定标签始终仅 favicon（Safari），不随分配宽度升档显示标题。
    BrowserTabDisplayMode mode = self.tabPinned
        ? BrowserTabDisplayModeMinimal
        : BrowserTabDisplayModeForWidth(width, self.tabSelected);
    if (fabs(self.appliedWidth - width) < 0.5 && self.tabDisplayMode == mode) {
        return;
    }
    self.appliedWidth = width;
    self.tabDisplayMode = mode;
    [self updateAudioButtonAppearance];
    [self updateDisplayModeLayout];
    [self updateCloseButtonVisibility];
}

- (BOOL)showsPinIcon {
    // Safari 固定标签只显示站点图标，不再叠 pin 字形。
    return NO;
}

- (void)updateDisplayModeLayout {
    BOOL showTitle = self.tabDisplayMode != BrowserTabDisplayModeMinimal;
    BOOL showAudio = self.showsAudioIndicator;
    BOOL showPin = [self showsPinIcon] && showTitle;
    BOOL minimalBadge = showAudio && !showTitle;

    self.titleLabel.hidden = !showTitle;
    self.pinIconView.hidden = !showPin;

    self.audioWidthConstraint.constant = minimalBadge ? kAudioBadgeSize : kAudioButtonSize;
    self.audioHeightConstraint.constant = minimalBadge ? kAudioBadgeSize : kAudioButtonSize;

    self.audioLeadingToFavicon.active = showAudio && !minimalBadge;
    self.audioCenterY.active = showAudio && !minimalBadge;
    self.audioTrailingToFavicon.active = minimalBadge;
    self.audioBottomToFavicon.active = minimalBadge;

    self.pinLeadingToAudio.active = showPin && showAudio && !minimalBadge;
    self.pinLeadingToFavicon.active = showPin && !(showAudio && !minimalBadge);

    self.titleLeadingToPin.active = showTitle && showPin;
    self.titleLeadingToAudio.active = showTitle && !showPin && showAudio && !minimalBadge;
    self.titleLeadingToFavicon.active = showTitle && !showPin && !(showAudio && !minimalBadge);
}

- (void)updateFaviconAppearance {
    NSString *urlString = self.pageURLString ?: @"";
    if (urlString.length == 0) {
        self.faviconImageView.image = BrowserFaviconMakeDefaultGlobeImage();
        self.faviconImageView.hidden = NO;
        self.faviconLetterBadge.hidden = YES;
        return;
    }

    NSString *host = self.boundHost ?: BrowserFaviconHostFromURLString(urlString);
    if (host.length > 0) {
        NSImage *cached = [[BrowserFaviconService sharedService] cachedImageForHost:host];
        if (cached) {
            [self applyLoadedFaviconImage:cached];
            return;
        }
    }

    self.faviconImageView.image = nil;
    self.faviconImageView.hidden = YES;

    NSString *letter = [BrowserShortcutIconPalette defaultLetterForTitle:self.tabTitle
                                                               urlString:urlString];
    NSInteger colorIndex = [BrowserShortcutIconPalette defaultIndexForURLString:urlString];
    self.faviconLetterBadge.layer.backgroundColor = [BrowserShortcutIconPalette colorAtIndex:colorIndex].CGColor;
    self.faviconLetterBadge.letterLabel.stringValue = letter.length > 0 ? letter : @"?";
    self.faviconLetterBadge.hidden = NO;
}

- (void)updateCloseButtonVisibility {
    if (self.tabPinned) {
        self.closeButton.hidden = YES;
        self.titleTrailingToClose.active = NO;
        self.titleTrailingToEdge.active = YES;
        return;
    }

    BOOL alwaysShow = NO;
    switch (self.tabDisplayMode) {
        case BrowserTabDisplayModeComfortable:
            alwaysShow = self.tabSelected || self.appliedWidth >= kCloseAlwaysVisibleMinWidth;
            break;
        case BrowserTabDisplayModeCompact:
            alwaysShow = self.tabSelected;
            break;
        case BrowserTabDisplayModeMinimal:
            alwaysShow = NO;
            break;
    }

    BOOL visible = alwaysShow || self.pointerInside;
    self.closeButton.hidden = !visible;
    self.titleTrailingToClose.active = visible && self.tabDisplayMode != BrowserTabDisplayModeMinimal;
    self.titleTrailingToEdge.active = !visible || self.tabDisplayMode == BrowserTabDisplayModeMinimal;
}

- (void)updateChromeAppearance {
    BOOL dark = [self effectiveAppearanceIsDark];
    NSColor *active = BrowserTabActiveFillColor();
    NSColor *inactive = dark ? [NSColor colorWithCalibratedWhite:0.13 alpha:1.0]
                             : [NSColor colorWithCalibratedWhite:0.82 alpha:1.0];

    self.layer.backgroundColor = (self.tabSelected ? active : inactive).CGColor;

    if (@available(macOS 10.13, *)) {
        self.layer.cornerRadius = self.tabSelected ? 11.0 : 10.0;
        self.layer.maskedCorners = kCALayerMinXMaxYCorner | kCALayerMaxXMaxYCorner;
        if (@available(macOS 10.15, *)) {
            self.layer.cornerCurve = kCACornerCurveContinuous;
        }
    }

    self.titleLabel.textColor = [NSColor labelColor];
    self.titleLabel.font = [NSFont systemFontOfSize:12 weight:NSFontWeightRegular];
    if (@available(macOS 10.14, *)) {
        self.pinIconView.contentTintColor = self.tabSelected ? [NSColor labelColor]
                                                             : [NSColor secondaryLabelColor];
        self.audioButton.contentTintColor = self.tabSelected ? [NSColor labelColor]
                                                             : [NSColor secondaryLabelColor];
    }
}

- (BOOL)effectiveAppearanceIsDark {
    NSString *name = self.effectiveAppearance.name;
    return [name containsString:@"Dark"];
}

- (void)viewDidChangeEffectiveAppearance {
    [super viewDidChangeEffectiveAppearance];
    [self updateChromeAppearance];
}

- (void)updateTrackingAreas {
    [super updateTrackingAreas];
    for (NSTrackingArea *area in [self.trackingAreas copy]) {
        [self removeTrackingArea:area];
    }
    // 需要 MouseMoved：在标题区与关闭按钮之间移动时切换 tip 文案。
    NSTrackingAreaOptions options = NSTrackingMouseEnteredAndExited
        | NSTrackingMouseMoved
        | NSTrackingActiveInKeyWindow
        | NSTrackingInVisibleRect;
    NSTrackingArea *area = [[NSTrackingArea alloc] initWithRect:self.bounds
                                                        options:options
                                                          owner:self
                                                       userInfo:nil];
    [self addTrackingArea:area];
}

- (nullable NSString *)hoverTipTextForCurrentPointer {
    if (!self.window) {
        return nil;
    }
    NSPoint windowPoint = [self.window mouseLocationOutsideOfEventStream];
    NSPoint local = [self convertPoint:windowPoint fromView:nil];
    if (![self mouse:local inRect:self.bounds]) {
        return nil;
    }
    if (!self.audioButton.hidden) {
        NSPoint inAudio = [self.audioButton convertPoint:local fromView:self];
        if ([self.audioButton mouse:inAudio inRect:self.audioButton.bounds]) {
            return self.audioMuted ? @"取消静音" : @"静音此标签";
        }
    }
    if (!self.closeButton.hidden) {
        NSPoint inClose = [self.closeButton convertPoint:local fromView:self];
        if ([self.closeButton mouse:inClose inRect:self.closeButton.bounds]) {
            return @"关闭标签页";
        }
    }
    return self.tabToolTip;
}

- (void)scheduleHoverTipIfNeeded {
    NSString *text = [self hoverTipTextForCurrentPointer];
    if (text.length == 0) {
        [[BrowserTabHoverTipWindow shared] cancelForView:self];
        return;
    }
    [[BrowserTabHoverTipWindow shared] scheduleText:text fromView:self];
}

- (void)mouseEntered:(NSEvent *)event {
    (void)event;
    self.pointerInside = YES;
    [self updateCloseButtonVisibility];
    [self scheduleHoverTipIfNeeded];
}

- (void)mouseExited:(NSEvent *)event {
    (void)event;
    self.pointerInside = NO;
    [self updateCloseButtonVisibility];
    [[BrowserTabHoverTipWindow shared] cancelForView:self];
}

- (void)mouseMoved:(NSEvent *)event {
    (void)event;
    if (self.pointerInside) {
        [self scheduleHoverTipIfNeeded];
    }
}

- (BOOL)mouseDownCanMoveWindow {
    return NO;
}

- (BOOL)isOpaque {
    return YES;
}

- (BOOL)acceptsFirstMouse:(NSEvent *)event {
    (void)event;
    return YES;
}

- (NSView *)hitTest:(NSPoint)point {
    if (self.hidden || self.alphaValue < 0.01) {
        return nil;
    }
    NSPoint local = [self convertPoint:point fromView:self.superview];
    if (![self mouse:local inRect:self.bounds]) {
        return nil;
    }
    if (!self.audioButton.hidden) {
        NSPoint inAudio = [self.audioButton convertPoint:local fromView:self];
        if ([self.audioButton mouse:inAudio inRect:self.audioButton.bounds]) {
            return self.audioButton;
        }
    }
    if (!self.closeButton.hidden) {
        NSPoint inClose = [self.closeButton convertPoint:local fromView:self];
        if ([self.closeButton mouse:inClose inRect:self.closeButton.bounds]) {
            return self.closeButton;
        }
    }
    return self;
}

- (void)mouseDown:(NSEvent *)event {
    [[BrowserTabHoverTipWindow shared] cancelForView:self];

    // == 2（非 >= 2）：双击间隔内 clickCount 会继续到 3+，否则关完一个再点另一个会误关。
    if (event.type == NSEventTypeLeftMouseDown && event.clickCount == 2) {
        if (!self.tabPinned && self.onClose) {
            self.onClose();
        }
        return;
    }

    // 选中与拖拽解耦：先进入 tracking 排空延迟事件，再在 mouseUp / drag-commit 时选中。
    // 旧路径在 mouseDown 同步 onSelect→refreshTabsUI，主线程一卡就把单击判成拖拽。
    if (self.onSelectGestureBegan) {
        self.onSelectGestureBegan();
    }

    NSWindow *window = self.window;
    if (!window) {
        if (self.onSelect) {
            self.onSelect();
        }
        return;
    }

    NSPoint start = event.locationInWindow;
    NSTimeInterval mouseDownTime = event.timestamp;
    BOOL dragging = NO;
    NSInteger confirmSamples = 0;
    NSEventMask mask = NSEventMaskLeftMouseDragged | NSEventMaskLeftMouseUp;

    while (YES) {
        NSEvent *next = [window nextEventMatchingMask:mask
                                            untilDate:[NSDate distantFuture]
                                               inMode:NSEventTrackingRunLoopMode
                                              dequeue:YES];
        if (!next) {
            break;
        }

        if (next.type == NSEventTypeLeftMouseDragged) {
            CGFloat deltaX = next.locationInWindow.x - start.x;
            CGFloat deltaY = next.locationInWindow.y - start.y;
            CGFloat distance = hypot(deltaX, deltaY);
            if (!dragging) {
                // 时间门控相对真实 mouseDown，瞬移重置不得抹掉。
                NSTimeInterval held = next.timestamp - mouseDownTime;
                BOOL shouldCommit = NO;
                if (distance >= kReorderDragTeleportReject) {
                    if (held >= kReorderDragMinDuration) {
                        // 已按住够久后的大位移：有意快甩（拖出），直接开拖。
                        shouldCommit = YES;
                    } else if (held < kReorderDragTeleportResetMaxHeld) {
                        // 极短按住下的孤立大跳：只重定防抖起点，保留 mouseDownTime。
                        // 之后用原始按住时长 + 新起点距离继续判定，避免再等一整轮门控。
                        start = next.locationInWindow;
                        confirmSamples = 0;
                        continue;
                    } else {
                        shouldCommit = YES;
                    }
                } else if (distance >= kReorderDragThreshold && held >= kReorderDragMinDuration) {
                    confirmSamples += 1;
                    if (confirmSamples >= kReorderDragConfirmSamples) {
                        shouldCommit = YES;
                    } else {
                        continue;
                    }
                } else {
                    confirmSamples = 0;
                    continue;
                }
                if (shouldCommit) {
                    dragging = YES;
                    // 先出影子跟手，再选中：避免 select→refreshTabsUI 挡住 ghost 首帧。
                    // 不用 dispatch_async：tracking 模式下 main queue 常要到松手才跑。
                    if (self.onReorderDragBegan) {
                        self.onReorderDragBegan(next.locationInWindow);
                    }
                    if (self.onSelect) {
                        self.onSelect();
                    }
                }
            }
            if (self.onReorderDragMoved) {
                self.onReorderDragMoved(next.locationInWindow);
            }
            continue;
        }

        // mouseUp
        if (dragging) {
            if (self.onReorderDragEnded) {
                self.onReorderDragEnded(next.locationInWindow);
            }
        } else if (self.onSelect) {
            self.onSelect();
        }
        break;
    }
}

- (void)onToggleMute:(id)sender {
    (void)sender;
    [[BrowserTabHoverTipWindow shared] cancelForView:self];
    if (self.onToggleMute) {
        self.onToggleMute();
    }
}

- (void)onClose:(id)sender {
    (void)sender;
    [[BrowserTabHoverTipWindow shared] cancelForView:self];
    if (self.tabPinned) {
        return;
    }
    BOOL optionHeld = (NSEvent.modifierFlags & NSEventModifierFlagOption) != 0;
    if (optionHeld && self.onCloseTabsToTheRight) {
        self.onCloseTabsToTheRight();
        return;
    }
    if (self.onClose) {
        self.onClose();
    }
}

- (NSMenu *)menuForEvent:(NSEvent *)event {
    (void)event;
    [[BrowserTabHoverTipWindow shared] cancelForView:self];
    if (self.contextMenuProvider) {
        return self.contextMenuProvider();
    }
    return nil;
}

@end
