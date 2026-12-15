#import "BrowserTabOverviewView.h"
#import "BrowserTabOverviewCardView.h"
#import "BrowserTabItemView.h"
#import "SBTextField.h"
#import <QuartzCore/QuartzCore.h>

static const CGFloat kTopBarHeight = 48.0;
static const CGFloat kGridInset = 24.0;
static const CGFloat kCardSpacing = 18.0;
static const CGFloat kMaxCardWidth = 320.0;
static const CGFloat kMinCardWidth = 140.0;

#pragma mark - New Tab Tile

@interface BrowserTabOverviewNewTabTileView : NSView
@property (nonatomic, copy, nullable) void (^onActivate)(void);
@property (nonatomic, assign, getter=isTileFocused) BOOL tileFocused;
@property (nonatomic, strong) NSTextField *plusLabel;
@property (nonatomic, strong, nullable) NSTrackingArea *hoverTracking;
@property (nonatomic, assign) BOOL hovering;
@end

@implementation BrowserTabOverviewNewTabTileView

- (instancetype)initWithFrame:(NSRect)frameRect {
    self = [super initWithFrame:frameRect];
    if (self) {
        self.wantsLayer = YES;
        self.layer.cornerRadius = 10.0;
        self.layer.masksToBounds = NO;

        _plusLabel = [NSTextField labelWithString:@"＋"];
        _plusLabel.font = [NSFont systemFontOfSize:42 weight:NSFontWeightLight];
        _plusLabel.textColor = [NSColor secondaryLabelColor];
        _plusLabel.alignment = NSTextAlignmentCenter;
        _plusLabel.translatesAutoresizingMaskIntoConstraints = NO;
        [self addSubview:_plusLabel];

        [NSLayoutConstraint activateConstraints:@[
            [_plusLabel.centerXAnchor constraintEqualToAnchor:self.centerXAnchor],
            [_plusLabel.centerYAnchor constraintEqualToAnchor:self.centerYAnchor],
        ]];

        self.toolTip = @"新建标签页";
        [self applyChrome];
    }
    return self;
}

- (void)viewDidChangeEffectiveAppearance {
    [super viewDidChangeEffectiveAppearance];
    [self applyChrome];
}

- (void)applyChrome {
    BOOL dark = [[NSApp effectiveAppearance].name containsString:@"Dark"];
    self.layer.backgroundColor = (dark
        ? [NSColor colorWithCalibratedWhite:0.20 alpha:1.0]
        : [NSColor colorWithCalibratedWhite:0.90 alpha:1.0]).CGColor;
    [self updateFocusChrome];
}

- (void)setTileFocused:(BOOL)tileFocused {
    if (_tileFocused == tileFocused) {
        return;
    }
    _tileFocused = tileFocused;
    [self updateFocusChrome];
}

- (void)updateFocusChrome {
    if (self.tileFocused || self.hovering) {
        self.layer.borderWidth = self.tileFocused ? 2.0 : 1.0;
        self.layer.borderColor = self.tileFocused
            ? [NSColor controlAccentColor].CGColor
            : [NSColor separatorColor].CGColor;
        self.layer.shadowOpacity = 0.18;
        self.layer.shadowRadius = self.hovering ? 10.0 : 6.0;
        self.layer.shadowOffset = CGSizeMake(0, -2);
        self.layer.shadowColor = [NSColor blackColor].CGColor;
    } else {
        self.layer.borderWidth = 0.0;
        self.layer.shadowOpacity = 0.06;
        self.layer.shadowRadius = 3.0;
        self.layer.shadowOffset = CGSizeMake(0, -1);
        self.layer.shadowColor = [NSColor blackColor].CGColor;
    }
}

- (void)updateTrackingAreas {
    [super updateTrackingAreas];
    if (self.hoverTracking) {
        [self removeTrackingArea:self.hoverTracking];
    }
    self.hoverTracking = [[NSTrackingArea alloc] initWithRect:NSZeroRect
                                                      options:(NSTrackingMouseEnteredAndExited
                                                               | NSTrackingActiveInKeyWindow
                                                               | NSTrackingInVisibleRect)
                                                        owner:self
                                                     userInfo:nil];
    [self addTrackingArea:self.hoverTracking];
}

- (void)applyHoverScale:(BOOL)enlarged {
    BOOL reduce = NO;
    if (@available(macOS 10.9, *)) {
        reduce = NSWorkspace.sharedWorkspace.accessibilityDisplayShouldReduceMotion;
    }
    if (reduce) {
        self.layer.transform = CATransform3DIdentity;
        return;
    }
    CATransform3D target = enlarged
        ? CATransform3DMakeScale(1.06, 1.06, 1.0)
        : CATransform3DIdentity;
    [NSAnimationContext runAnimationGroup:^(NSAnimationContext *context) {
        context.duration = 0.14;
        context.allowsImplicitAnimation = YES;
        self.layer.transform = target;
    } completionHandler:nil];
}

- (void)mouseEntered:(NSEvent *)event {
    (void)event;
    self.hovering = YES;
    [self.superview addSubview:self positioned:NSWindowAbove relativeTo:nil];
    [self applyHoverScale:YES];
    [self updateFocusChrome];
}

- (void)mouseExited:(NSEvent *)event {
    (void)event;
    self.hovering = NO;
    [self applyHoverScale:NO];
    [self updateFocusChrome];
}

- (void)mouseUp:(NSEvent *)event {
    (void)event;
    if (self.onActivate) {
        self.onActivate();
    }
}

@end

#pragma mark - Grid document

@interface BrowserTabOverviewGridDocumentView : NSView
@property (nonatomic, weak) BrowserTabOverviewView *owner;
@end

@implementation BrowserTabOverviewGridDocumentView
- (void)mouseUp:(NSEvent *)event {
    NSPoint p = [self convertPoint:event.locationInWindow fromView:nil];
    for (NSView *sub in self.subviews) {
        if (!sub.hidden && NSPointInRect(p, sub.frame)) {
            return;
        }
    }
    [self.owner.delegate tabOverviewViewDidClickBackground:self.owner];
}
@end

#pragma mark - Overview View

@interface BrowserTabOverviewView () <NSTextFieldDelegate>
@property (nonatomic, strong) NSView *topBar;
@property (nonatomic, strong, readwrite) NSTextField *titleLabel;
@property (nonatomic, strong, readwrite) SBTextField *searchField;
@property (nonatomic, strong) NSButton *addTabButton;
@property (nonatomic, strong) NSButton *closeButton;
@property (nonatomic, strong, readwrite) NSScrollView *scrollView;
@property (nonatomic, strong, readwrite) NSView *gridDocumentView;
@property (nonatomic, strong, readwrite) NSTextField *emptyLabel;
@property (nonatomic, strong) NSMutableArray<BrowserTabOverviewCardView *> *mutableCards;
@property (nonatomic, strong) BrowserTabOverviewNewTabTileView *addTabTile;
@property (nonatomic, assign) NSUInteger tabCount;
@property (nonatomic, assign, readwrite) NSUInteger currentColumnCount;
@end

@implementation BrowserTabOverviewView

- (instancetype)initWithFrame:(NSRect)frameRect {
    self = [super initWithFrame:frameRect];
    if (self) {
        self.wantsLayer = YES;
        _mutableCards = [NSMutableArray array];
        _currentColumnCount = 2;

        _topBar = [[NSView alloc] initWithFrame:NSZeroRect];
        _topBar.translatesAutoresizingMaskIntoConstraints = NO;
        [self addSubview:_topBar];

        _titleLabel = [NSTextField labelWithString:@"标签概览"];
        _titleLabel.font = [NSFont systemFontOfSize:15 weight:NSFontWeightSemibold];
        _titleLabel.textColor = [NSColor labelColor];
        _titleLabel.translatesAutoresizingMaskIntoConstraints = NO;
        [_topBar addSubview:_titleLabel];

        _searchField = [SBTextField standardField];
        _searchField.placeholderString = @"搜索标签页";
        _searchField.delegate = self;
        _searchField.translatesAutoresizingMaskIntoConstraints = NO;
        [_topBar addSubview:_searchField];

        _addTabButton = [NSButton buttonWithTitle:@"＋" target:self action:@selector(newTabClicked:)];
        _addTabButton.bezelStyle = NSBezelStyleInline;
        _addTabButton.bordered = NO;
        _addTabButton.font = [NSFont systemFontOfSize:18 weight:NSFontWeightMedium];
        _addTabButton.toolTip = @"新建标签页";
        _addTabButton.translatesAutoresizingMaskIntoConstraints = NO;
        if (@available(macOS 10.14, *)) {
            _addTabButton.contentTintColor = [NSColor secondaryLabelColor];
        }
        [_topBar addSubview:_addTabButton];

        _closeButton = [NSButton buttonWithTitle:@"✕" target:self action:@selector(closeClicked:)];
        _closeButton.bezelStyle = NSBezelStyleInline;
        _closeButton.bordered = NO;
        _closeButton.font = [NSFont systemFontOfSize:14 weight:NSFontWeightSemibold];
        _closeButton.toolTip = @"关闭概览";
        _closeButton.translatesAutoresizingMaskIntoConstraints = NO;
        if (@available(macOS 10.14, *)) {
            _closeButton.contentTintColor = [NSColor secondaryLabelColor];
        }
        [_topBar addSubview:_closeButton];

        _scrollView = [[NSScrollView alloc] initWithFrame:NSZeroRect];
        _scrollView.hasVerticalScroller = YES;
        _scrollView.hasHorizontalScroller = NO;
        _scrollView.autohidesScrollers = YES;
        _scrollView.borderType = NSNoBorder;
        _scrollView.drawsBackground = NO;
        _scrollView.translatesAutoresizingMaskIntoConstraints = NO;
        [self addSubview:_scrollView];

        _gridDocumentView = [[BrowserTabOverviewGridDocumentView alloc] initWithFrame:NSZeroRect];
        _gridDocumentView.wantsLayer = YES;
        ((BrowserTabOverviewGridDocumentView *)_gridDocumentView).owner = self;
        _scrollView.documentView = _gridDocumentView;

        _addTabTile = [[BrowserTabOverviewNewTabTileView alloc] initWithFrame:NSZeroRect];
        _addTabTile.translatesAutoresizingMaskIntoConstraints = YES;
        __weak typeof(self) weakSelf = self;
        _addTabTile.onActivate = ^{
            [weakSelf.delegate tabOverviewViewDidRequestNewTab:weakSelf];
        };
        [_gridDocumentView addSubview:_addTabTile];

        _emptyLabel = [NSTextField labelWithString:@"无匹配标签"];
        _emptyLabel.font = [NSFont systemFontOfSize:14 weight:NSFontWeightMedium];
        _emptyLabel.textColor = [NSColor secondaryLabelColor];
        _emptyLabel.alignment = NSTextAlignmentCenter;
        _emptyLabel.translatesAutoresizingMaskIntoConstraints = NO;
        _emptyLabel.hidden = YES;
        [self addSubview:_emptyLabel];

        [NSLayoutConstraint activateConstraints:@[
            [_topBar.topAnchor constraintEqualToAnchor:self.topAnchor],
            [_topBar.leadingAnchor constraintEqualToAnchor:self.leadingAnchor],
            [_topBar.trailingAnchor constraintEqualToAnchor:self.trailingAnchor],
            [_topBar.heightAnchor constraintEqualToConstant:kTopBarHeight],

            [_titleLabel.leadingAnchor constraintEqualToAnchor:_topBar.leadingAnchor constant:24],
            [_titleLabel.centerYAnchor constraintEqualToAnchor:_topBar.centerYAnchor],

            [_closeButton.trailingAnchor constraintEqualToAnchor:_topBar.trailingAnchor constant:-16],
            [_closeButton.centerYAnchor constraintEqualToAnchor:_topBar.centerYAnchor],
            [_closeButton.widthAnchor constraintEqualToConstant:28],
            [_closeButton.heightAnchor constraintEqualToConstant:28],

            [_addTabButton.trailingAnchor constraintEqualToAnchor:_closeButton.leadingAnchor constant:-4],
            [_addTabButton.centerYAnchor constraintEqualToAnchor:_topBar.centerYAnchor],
            [_addTabButton.widthAnchor constraintEqualToConstant:28],
            [_addTabButton.heightAnchor constraintEqualToConstant:28],

            [_searchField.trailingAnchor constraintEqualToAnchor:_addTabButton.leadingAnchor constant:-12],
            [_searchField.centerYAnchor constraintEqualToAnchor:_topBar.centerYAnchor],
            [_searchField.heightAnchor constraintEqualToConstant:28],
            [_searchField.leadingAnchor constraintGreaterThanOrEqualToAnchor:_titleLabel.trailingAnchor constant:16],

            [_scrollView.topAnchor constraintEqualToAnchor:_topBar.bottomAnchor],
            [_scrollView.leadingAnchor constraintEqualToAnchor:self.leadingAnchor],
            [_scrollView.trailingAnchor constraintEqualToAnchor:self.trailingAnchor],
            [_scrollView.bottomAnchor constraintEqualToAnchor:self.bottomAnchor],

            [_emptyLabel.centerXAnchor constraintEqualToAnchor:self.centerXAnchor],
            [_emptyLabel.centerYAnchor constraintEqualToAnchor:self.centerYAnchor constant:12],
        ]];
        // 不可 Required：概览若贴边进窗口树，定宽 220 会抬高窗口 minSize ≈400
        NSLayoutConstraint *searchWidth = [_searchField.widthAnchor constraintEqualToConstant:220];
        searchWidth.priority = NSLayoutPriorityWindowSizeStayPut - 1;
        searchWidth.active = YES;

        [self applyBackground];
    }
    return self;
}

- (void)viewDidChangeEffectiveAppearance {
    [super viewDidChangeEffectiveAppearance];
    [self applyBackground];
}

- (void)applyBackground {
    BOOL dark = [[NSApp effectiveAppearance].name containsString:@"Dark"];
    NSColor *fill = dark
        ? [NSColor colorWithCalibratedWhite:0.14 alpha:0.97]
        : [BrowserTabActiveFillColor() colorWithAlphaComponent:0.97];
    self.layer.backgroundColor = fill.CGColor;
}

- (void)setTabCount:(NSUInteger)count {
    _tabCount = count;
    self.titleLabel.stringValue = [NSString stringWithFormat:@"标签概览 · %lu 个", (unsigned long)count];
}

- (void)setEmptyVisible:(BOOL)visible {
    self.emptyLabel.hidden = !visible;
    self.scrollView.hidden = visible;
    if (visible) {
        self.addTabTile.hidden = YES;
    }
}

- (void)setNewTabTileVisible:(BOOL)visible {
    self.addTabTile.hidden = !visible;
}

- (void)setNewTabTileFocused:(BOOL)newTabTileFocused {
    _newTabTileFocused = newTabTileFocused;
    self.addTabTile.tileFocused = newTabTileFocused;
}

- (void)focusSearchField {
    [self.window makeFirstResponder:self.searchField];
}

- (NSArray<BrowserTabOverviewCardView *> *)cardViews {
    return [self.mutableCards copy];
}

- (void)setCardViews:(NSArray<BrowserTabOverviewCardView *> *)cards {
    for (NSView *sub in [self.mutableCards copy]) {
        [sub removeFromSuperview];
    }
    [self.mutableCards removeAllObjects];
    [self.mutableCards addObjectsFromArray:cards ?: @[]];
    for (BrowserTabOverviewCardView *card in self.mutableCards) {
        card.translatesAutoresizingMaskIntoConstraints = YES;
        [self.gridDocumentView addSubview:card];
    }
    // 保证「＋」瓦片始终在卡片之上，便于悬停放大
    [self.gridDocumentView addSubview:self.addTabTile positioned:NSWindowAbove relativeTo:nil];
    [self relayoutGrid];
}

/// 按标签数量与可视区域，挑选使卡片尽量大、尽量铺满且接近方形的列数。
- (NSUInteger)optimalColumnCountForItemCount:(NSUInteger)itemCount
                                contentWidth:(CGFloat)contentWidth
                               contentHeight:(CGFloat)contentHeight {
    if (itemCount == 0) {
        return 2;
    }

    NSUInteger maxByWidth = 1;
    CGFloat inner = contentWidth - kGridInset * 2;
    for (NSUInteger cols = 8; cols >= 1; cols--) {
        CGFloat cardW = floor((inner - kCardSpacing * (cols - 1)) / (CGFloat)cols);
        if (cardW >= kMinCardWidth) {
            maxByWidth = cols;
            break;
        }
    }
    maxByWidth = MAX((NSUInteger)1, MIN(maxByWidth, itemCount));

    CGFloat bestScore = -INFINITY;
    NSUInteger bestCols = maxByWidth;

    for (NSUInteger cols = 1; cols <= maxByWidth; cols++) {
        NSUInteger rows = (itemCount + cols - 1) / cols;
        CGFloat available = inner - kCardSpacing * (cols - 1);
        CGFloat cardW = MIN(kMaxCardWidth, floor(available / (CGFloat)cols));
        if (cardW < kMinCardWidth && cols > 1) {
            continue;
        }
        CGFloat cardH = BrowserTabOverviewCardHeightForWidth(cardW);
        CGFloat totalH = kGridInset * 2 + rows * cardH + (rows > 0 ? (rows - 1) * kCardSpacing : 0);
        BOOL fits = totalH <= contentHeight + 0.5;

        // 优先：整屏放下；其次：卡片更大；再次：行列更接近方形。
        CGFloat aspectPenalty = fabs((CGFloat)cols - (CGFloat)rows) * 8.0;
        CGFloat overflowPenalty = fits ? 0.0 : (totalH - contentHeight);
        CGFloat score = (fits ? 5000.0 : 0.0) + cardW * 12.0 - overflowPenalty - aspectPenalty;
        // 轻微偏好贴近 √N 的列数
        CGFloat ideal = sqrt((CGFloat)itemCount);
        score -= fabs((CGFloat)cols - ideal) * 3.0;

        if (score > bestScore) {
            bestScore = score;
            bestCols = cols;
        }
    }
    return MAX((NSUInteger)1, bestCols);
}

- (void)relayoutGrid {
    NSRect visible = self.scrollView.contentView.bounds;
    CGFloat contentWidth = MAX(visible.size.width, 200);
    CGFloat contentHeight = MAX(visible.size.height, 200);

    NSUInteger cardCount = self.mutableCards.count;
    BOOL showNew = !self.addTabTile.hidden && !self.scrollView.hidden;
    NSUInteger itemCount = cardCount + (showNew ? 1 : 0);

    NSUInteger columns = [self optimalColumnCountForItemCount:MAX(itemCount, (NSUInteger)1)
                                                 contentWidth:contentWidth
                                                contentHeight:contentHeight];
    self.currentColumnCount = columns;

    CGFloat available = contentWidth - kGridInset * 2 - kCardSpacing * (columns - 1);
    CGFloat cardWidth = MIN(kMaxCardWidth, floor(available / (CGFloat)columns));
    cardWidth = MAX(kMinCardWidth, cardWidth);
    // 若最宽仍装不下当前列数，回退列数
    while (columns > 1
           && (columns * cardWidth + (columns - 1) * kCardSpacing) > (contentWidth - kGridInset * 2) + 0.5) {
        columns -= 1;
        available = contentWidth - kGridInset * 2 - kCardSpacing * (columns - 1);
        cardWidth = MIN(kMaxCardWidth, floor(available / (CGFloat)columns));
    }
    self.currentColumnCount = columns;

    CGFloat cardHeight = BrowserTabOverviewCardHeightForWidth(cardWidth);
    CGFloat usedWidth = columns * cardWidth + (columns - 1) * kCardSpacing;
    CGFloat originX = kGridInset + MAX(0, (contentWidth - kGridInset * 2 - usedWidth) / 2.0);

    NSUInteger rows = itemCount == 0 ? 0 : (itemCount + columns - 1) / columns;
    CGFloat docHeight = kGridInset * 2 + rows * cardHeight + (rows > 0 ? (rows - 1) * kCardSpacing : 0);
    docHeight = MAX(docHeight, visible.size.height);

    self.gridDocumentView.frame = NSMakeRect(0, 0, contentWidth, docHeight);

    for (NSUInteger i = 0; i < cardCount; i++) {
        NSUInteger row = i / columns;
        NSUInteger col = i % columns;
        CGFloat x = originX + col * (cardWidth + kCardSpacing);
        CGFloat yFromTop = kGridInset + row * (cardHeight + kCardSpacing);
        CGFloat y = docHeight - yFromTop - cardHeight;
        self.mutableCards[i].frame = NSMakeRect(x, y, cardWidth, cardHeight);
    }

    if (showNew) {
        NSUInteger i = cardCount;
        NSUInteger row = i / columns;
        NSUInteger col = i % columns;
        CGFloat x = originX + col * (cardWidth + kCardSpacing);
        CGFloat yFromTop = kGridInset + row * (cardHeight + kCardSpacing);
        CGFloat y = docHeight - yFromTop - cardHeight;
        self.addTabTile.frame = NSMakeRect(x, y, cardWidth, cardHeight);
    }
}

- (void)layout {
    [super layout];
    [self relayoutGrid];
}

- (void)closeClicked:(id)sender {
    (void)sender;
    [self.delegate tabOverviewViewDidRequestClose:self];
}

- (void)newTabClicked:(id)sender {
    (void)sender;
    [self.delegate tabOverviewViewDidRequestNewTab:self];
}

- (void)controlTextDidChange:(NSNotification *)obj {
    (void)obj;
    [self.delegate tabOverviewView:self searchQueryDidChange:self.searchField.stringValue ?: @""];
}

- (BOOL)control:(NSControl *)control textView:(NSTextView *)textView doCommandBySelector:(SEL)commandSelector {
    (void)control;
    (void)textView;
    if (commandSelector == @selector(insertNewline:)
        || commandSelector == @selector(moveUp:)
        || commandSelector == @selector(moveDown:)
        || commandSelector == @selector(moveLeft:)
        || commandSelector == @selector(moveRight:)
        || commandSelector == @selector(moveBackward:)
        || commandSelector == @selector(moveForward:)
        || commandSelector == @selector(cancelOperation:)) {
        if ([self.delegate respondsToSelector:@selector(tabOverviewView:handleSearchCommand:)]) {
            return [self.delegate tabOverviewView:self handleSearchCommand:commandSelector];
        }
    }
    return NO;
}

- (void)mouseUp:(NSEvent *)event {
    NSPoint p = [self convertPoint:event.locationInWindow fromView:nil];
    if (NSPointInRect(p, self.topBar.frame)) {
        return;
    }
    NSPoint inScroll = [self.scrollView convertPoint:event.locationInWindow fromView:nil];
    NSPoint inDoc = [self.gridDocumentView convertPoint:inScroll fromView:self.scrollView];
    for (BrowserTabOverviewCardView *card in self.mutableCards) {
        if (NSPointInRect(inDoc, card.frame)) {
            return;
        }
    }
    if (!self.addTabTile.hidden && NSPointInRect(inDoc, self.addTabTile.frame)) {
        return;
    }
    [self.delegate tabOverviewViewDidClickBackground:self];
}

@end
