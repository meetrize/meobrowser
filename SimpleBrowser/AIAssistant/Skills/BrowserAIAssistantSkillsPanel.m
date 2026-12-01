#import "BrowserAIAssistantSkillsPanel.h"
#import "MeoSkill.h"
#import "MeoSkillStore.h"
#import "MeoSkillMarketItem.h"
#import "MeoSkillMarketCatalog.h"
#import "MeoSkillRecommender.h"
#import "MeoSkillRecipeBridge.h"
#import "MeoTask.h"
#import "MeoTaskStore.h"
#import "MeoTaskNotifier.h"
#import "AIPageContextRecipe.h"
#import "AIPageContextRecipeStore.h"
#import "SBTextField.h"
#import <UniformTypeIdentifiers/UniformTypeIdentifiers.h>

static const CGFloat kPanelWidth = 340.0;
static const CGFloat kMaxPopoverHeight = 520.0;
static const CGFloat kHeaderH = 36.0;
static const CGFloat kSegmentH = 26.0;
static const CGFloat kSearchH = 28.0;
static const CGFloat kSectionH = 22.0;
static const CGFloat kRowH = 56.0;
static const CGFloat kPad = 10.0;
static const NSUInteger kRecentLimit = 5;

typedef NS_ENUM(NSInteger, MeoSkillsPanelMode) {
    MeoSkillsPanelModeLocal = 0,
    MeoSkillsPanelModeMarket = 1,
};

@interface MeoSkillRowView : NSView
@property (nonatomic, copy) NSString *skillId;
@property (nonatomic, weak) BrowserAIAssistantSkillsPanel *panel;
@property (nonatomic, assign) BOOL hovered;
@property (nonatomic, strong) NSTrackingArea *trackingArea;
@property (nonatomic, strong) NSButton *starButton;
@property (nonatomic, strong) NSButton *runButton;
@property (nonatomic, strong) NSButton *moreButton;
@property (nonatomic, strong) NSButton *installButton;
@end

@interface BrowserAIAssistantSkillsPanel () <NSTextFieldDelegate>
@property (nonatomic, strong) NSTextField *hintLabel;
@property (nonatomic, strong) NSSegmentedControl *modeSegment;
@property (nonatomic, strong) SBTextField *searchField;
@property (nonatomic, strong) NSScrollView *scroll;
@property (nonatomic, strong) NSStackView *listStack;
@property (nonatomic, strong) NSTextField *emptyLabel;
@property (nonatomic, strong) NSLayoutConstraint *scrollHeightConstraint;
@property (nonatomic, copy) NSString *filterQuery;
@property (nonatomic, assign) MeoSkillsPanelMode mode;
@property (nonatomic, strong) NSMutableSet<NSString *> *installingIds;
@property (nonatomic, copy, nullable) NSString *statusTip;
@property (nonatomic, copy) NSArray<MeoSkillMarketItem *> *marketItems;
@property (nonatomic, copy, nullable) NSString *marketErrorText;
@property (nonatomic, assign) NSUInteger marketSearchToken;
- (void)toggleStarSkillId:(NSString *)skillId;
- (void)runSkillId:(NSString *)skillId;
- (void)showMoreMenuForSkillId:(NSString *)skillId relativeTo:(NSView *)anchor;
- (void)installMarketSkillId:(NSString *)skillId;
@end

@implementation MeoSkillRowView

- (BOOL)acceptsFirstMouse:(NSEvent *)event {
    (void)event;
    return YES;
}

- (void)updateTrackingAreas {
    [super updateTrackingAreas];
    if (self.trackingArea) [self removeTrackingArea:self.trackingArea];
    self.trackingArea = [[NSTrackingArea alloc] initWithRect:self.bounds
                                                     options:(NSTrackingMouseEnteredAndExited |
                                                              NSTrackingActiveInKeyWindow |
                                                              NSTrackingInVisibleRect)
                                                       owner:self
                                                    userInfo:nil];
    [self addTrackingArea:self.trackingArea];
}

- (void)applyHighlight {
    if (!self.wantsLayer) {
        self.wantsLayer = YES;
        self.layer.cornerRadius = 6;
    }
    NSColor *bg = NSColor.clearColor;
    if (self.hovered) {
        if (@available(macOS 10.14, *)) {
            bg = [NSColor.controlAccentColor colorWithAlphaComponent:0.12];
        } else {
            bg = [[NSColor blackColor] colorWithAlphaComponent:0.06];
        }
    }
    self.layer.backgroundColor = bg.CGColor;
}

- (void)mouseEntered:(NSEvent *)event {
    (void)event;
    self.hovered = YES;
    [self applyHighlight];
}

- (void)mouseExited:(NSEvent *)event {
    (void)event;
    self.hovered = NO;
    [self applyHighlight];
}

- (NSView *)hitTest:(NSPoint)point {
    NSView *hit = [super hitTest:point];
    if (!hit) return nil;
    if ([hit isKindOfClass:[NSButton class]]) return hit;
    return self;
}

@end

@implementation BrowserAIAssistantSkillsPanel

- (CGFloat)chromeHeight {
    return kHeaderH + kSegmentH + 4 + kSearchH + 8;
}

- (instancetype)initWithFrame:(NSRect)frameRect {
    self = [super initWithFrame:frameRect];
    if (self) {
        self.wantsLayer = YES;
        if (@available(macOS 10.14, *)) {
            self.layer.backgroundColor = NSColor.windowBackgroundColor.CGColor;
        }
        self.layer.cornerRadius = 10;
        self.filterQuery = @"";
        self.mode = MeoSkillsPanelModeLocal;
        self.installingIds = [NSMutableSet set];
        self.marketItems = @[];

        NSTextField *title = [NSTextField labelWithString:@"技能"];
        title.translatesAutoresizingMaskIntoConstraints = NO;
        title.font = [NSFont systemFontOfSize:13 weight:NSFontWeightSemibold];

        self.hintLabel = [NSTextField labelWithString:@"常用 · 最近 · 已安装"];
        self.hintLabel.translatesAutoresizingMaskIntoConstraints = NO;
        self.hintLabel.font = [NSFont systemFontOfSize:11];
        self.hintLabel.textColor = NSColor.secondaryLabelColor;

        self.modeSegment = [[NSSegmentedControl alloc] initWithFrame:NSZeroRect];
        self.modeSegment.translatesAutoresizingMaskIntoConstraints = NO;
        self.modeSegment.segmentCount = 2;
        [self.modeSegment setLabel:@"本地" forSegment:0];
        [self.modeSegment setLabel:@"市场" forSegment:1];
        self.modeSegment.selectedSegment = 0;
        self.modeSegment.segmentStyle = NSSegmentStyleRounded;
        self.modeSegment.target = self;
        self.modeSegment.action = @selector(modeChanged:);

        self.searchField = [SBTextField standardField];
        self.searchField.translatesAutoresizingMaskIntoConstraints = NO;
        self.searchField.placeholderString = @"搜索技能…";
        self.searchField.delegate = self;
        self.searchField.font = [NSFont systemFontOfSize:12];

        self.scroll = [[NSScrollView alloc] initWithFrame:NSZeroRect];
        self.scroll.translatesAutoresizingMaskIntoConstraints = NO;
        self.scroll.hasVerticalScroller = YES;
        self.scroll.autohidesScrollers = YES;
        self.scroll.borderType = NSNoBorder;
        self.scroll.drawsBackground = NO;

        self.listStack = [NSStackView stackViewWithViews:@[]];
        self.listStack.translatesAutoresizingMaskIntoConstraints = NO;
        self.listStack.orientation = NSUserInterfaceLayoutOrientationVertical;
        self.listStack.alignment = NSLayoutAttributeLeading;
        self.listStack.spacing = 2;
        self.listStack.edgeInsets = NSEdgeInsetsMake(0, 0, 8, 0);
        self.scroll.documentView = self.listStack;

        self.emptyLabel = [NSTextField wrappingLabelWithString:@"暂无技能"];
        self.emptyLabel.translatesAutoresizingMaskIntoConstraints = NO;
        self.emptyLabel.font = [NSFont systemFontOfSize:12];
        self.emptyLabel.textColor = NSColor.secondaryLabelColor;
        self.emptyLabel.alignment = NSTextAlignmentCenter;
        self.emptyLabel.hidden = YES;

        [self addSubview:title];
        [self addSubview:self.hintLabel];
        [self addSubview:self.modeSegment];
        [self addSubview:self.searchField];
        [self addSubview:self.scroll];
        [self addSubview:self.emptyLabel];

        self.scrollHeightConstraint = [self.scroll.heightAnchor constraintEqualToConstant:160];

        [NSLayoutConstraint activateConstraints:@[
            [title.topAnchor constraintEqualToAnchor:self.topAnchor constant:kPad],
            [title.leadingAnchor constraintEqualToAnchor:self.leadingAnchor constant:kPad + 2],
            [self.hintLabel.centerYAnchor constraintEqualToAnchor:title.centerYAnchor],
            [self.hintLabel.trailingAnchor constraintEqualToAnchor:self.trailingAnchor constant:-(kPad + 2)],

            [self.modeSegment.topAnchor constraintEqualToAnchor:self.topAnchor constant:kHeaderH],
            [self.modeSegment.leadingAnchor constraintEqualToAnchor:self.leadingAnchor constant:kPad],
            [self.modeSegment.trailingAnchor constraintEqualToAnchor:self.trailingAnchor constant:-kPad],
            [self.modeSegment.heightAnchor constraintEqualToConstant:kSegmentH],

            [self.searchField.topAnchor constraintEqualToAnchor:self.modeSegment.bottomAnchor constant:4],
            [self.searchField.leadingAnchor constraintEqualToAnchor:self.leadingAnchor constant:kPad],
            [self.searchField.trailingAnchor constraintEqualToAnchor:self.trailingAnchor constant:-kPad],
            [self.searchField.heightAnchor constraintEqualToConstant:kSearchH],

            [self.scroll.topAnchor constraintEqualToAnchor:self.searchField.bottomAnchor constant:6],
            [self.scroll.leadingAnchor constraintEqualToAnchor:self.leadingAnchor constant:6],
            [self.scroll.trailingAnchor constraintEqualToAnchor:self.trailingAnchor constant:-6],
            [self.scroll.bottomAnchor constraintEqualToAnchor:self.bottomAnchor constant:-6],
            self.scrollHeightConstraint,

            [self.emptyLabel.centerXAnchor constraintEqualToAnchor:self.scroll.centerXAnchor],
            [self.emptyLabel.centerYAnchor constraintEqualToAnchor:self.scroll.centerYAnchor],
            [self.emptyLabel.widthAnchor constraintLessThanOrEqualToConstant:260],

            [self.listStack.topAnchor constraintEqualToAnchor:self.scroll.contentView.topAnchor],
            [self.listStack.leadingAnchor constraintEqualToAnchor:self.scroll.contentView.leadingAnchor],
            [self.listStack.trailingAnchor constraintEqualToAnchor:self.scroll.contentView.trailingAnchor],
            [self.listStack.widthAnchor constraintEqualToAnchor:self.scroll.contentView.widthAnchor],
        ]];

        __weak typeof(self) weakSelf = self;
        NSNotificationCenter *nc = NSNotificationCenter.defaultCenter;
        [nc addObserverForName:MeoSkillStoreDidChangeNotification
                        object:nil
                         queue:NSOperationQueue.mainQueue
                    usingBlock:^(__unused NSNotification *n) {
            [weakSelf reload];
        }];
        [nc addObserverForName:MeoSkillMarketCatalogDidChangeNotification
                        object:nil
                         queue:NSOperationQueue.mainQueue
                    usingBlock:^(__unused NSNotification *n) {
            [weakSelf reload];
        }];

        (void)MeoSkillMarketCatalog.sharedCatalog;
    }
    return self;
}

- (NSSize)preferredPopoverSize {
    CGFloat listH = 0;
    for (NSView *v in self.listStack.arrangedSubviews) {
        listH += MAX(v.fittingSize.height, v.intrinsicContentSize.height);
        listH += self.listStack.spacing;
    }
    listH = MAX(listH, 80);
    CGFloat chrome = [self chromeHeight];
    CGFloat h = chrome + MIN(listH, kMaxPopoverHeight - chrome);
    h = MIN(MAX(h, 220), kMaxPopoverHeight);
    return NSMakeSize(kPanelWidth, h);
}

- (NSView *)sectionHeader:(NSString *)text {
    NSTextField *lab = [NSTextField labelWithString:text];
    lab.translatesAutoresizingMaskIntoConstraints = NO;
    lab.font = [NSFont systemFontOfSize:11 weight:NSFontWeightSemibold];
    lab.textColor = NSColor.secondaryLabelColor;
    NSView *wrap = [[NSView alloc] initWithFrame:NSZeroRect];
    wrap.translatesAutoresizingMaskIntoConstraints = NO;
    [wrap addSubview:lab];
    [NSLayoutConstraint activateConstraints:@[
        [wrap.heightAnchor constraintEqualToConstant:kSectionH],
        [wrap.widthAnchor constraintEqualToConstant:kPanelWidth - 20],
        [lab.leadingAnchor constraintEqualToAnchor:wrap.leadingAnchor constant:8],
        [lab.bottomAnchor constraintEqualToAnchor:wrap.bottomAnchor constant:-2],
    ]];
    return wrap;
}

- (BOOL)skill:(MeoSkill *)skill matchesQuery:(NSString *)q {
    if (q.length == 0) return YES;
    NSString *hay = [[NSString stringWithFormat:@"%@ %@ %@",
                      skill.title ?: @"",
                      skill.skillDescription ?: @"",
                      skill.skillId ?: @""] lowercaseString];
    return [hay containsString:q.lowercaseString];
}

- (NSView *)rowForSkill:(MeoSkill *)skill {
    MeoSkillRowView *row = [[MeoSkillRowView alloc] initWithFrame:NSZeroRect];
    row.translatesAutoresizingMaskIntoConstraints = NO;
    row.skillId = skill.skillId;
    row.panel = self;

    NSString *titleText = skill.title ?: skill.skillId;
    if (!skill.enabled) {
        titleText = [titleText stringByAppendingString:@"（已禁用）"];
    }
    NSTextField *title = [NSTextField labelWithString:titleText];
    title.translatesAutoresizingMaskIntoConstraints = NO;
    title.font = [NSFont systemFontOfSize:12 weight:NSFontWeightMedium];
    title.lineBreakMode = NSLineBreakByTruncatingTail;
    if (!skill.enabled) title.textColor = NSColor.tertiaryLabelColor;

    NSTextField *desc = [NSTextField labelWithString:skill.skillDescription ?: @""];
    desc.translatesAutoresizingMaskIntoConstraints = NO;
    desc.font = [NSFont systemFontOfSize:11];
    desc.textColor = NSColor.secondaryLabelColor;
    desc.lineBreakMode = NSLineBreakByTruncatingTail;

    NSButton *star = [NSButton buttonWithTitle:skill.starred ? @"★" : @"☆"
                                        target:self
                                        action:@selector(starClicked:)];
    star.translatesAutoresizingMaskIntoConstraints = NO;
    star.bezelStyle = NSBezelStyleInline;
    star.bordered = NO;
    star.toolTip = skill.starred ? @"取消常用（并从侧栏快捷行移除）" : @"标为常用（同步到侧栏快捷行）";
    star.identifier = skill.skillId;
    star.enabled = skill.enabled;
    if (@available(macOS 10.14, *)) {
        star.contentTintColor = skill.starred ? NSColor.systemOrangeColor : NSColor.tertiaryLabelColor;
    }
    row.starButton = star;

    NSButton *run = [NSButton buttonWithTitle:@"运行" target:self action:@selector(runClicked:)];
    run.translatesAutoresizingMaskIntoConstraints = NO;
    run.bezelStyle = NSBezelStyleRounded;
    run.controlSize = NSControlSizeMini;
    run.identifier = skill.skillId;
    run.enabled = skill.enabled;
    row.runButton = run;

    NSButton *more = [NSButton buttonWithTitle:@"⋯" target:self action:@selector(moreClicked:)];
    more.translatesAutoresizingMaskIntoConstraints = NO;
    more.bezelStyle = NSBezelStyleInline;
    more.bordered = NO;
    more.toolTip = @"更多";
    more.identifier = skill.skillId;
    row.moreButton = more;

    [row addSubview:title];
    [row addSubview:desc];
    [row addSubview:star];
    [row addSubview:run];
    [row addSubview:more];

    [NSLayoutConstraint activateConstraints:@[
        [row.heightAnchor constraintEqualToConstant:kRowH],
        [row.widthAnchor constraintEqualToConstant:kPanelWidth - 20],

        [title.topAnchor constraintEqualToAnchor:row.topAnchor constant:8],
        [title.leadingAnchor constraintEqualToAnchor:row.leadingAnchor constant:8],
        [title.trailingAnchor constraintLessThanOrEqualToAnchor:star.leadingAnchor constant:-8],

        [desc.topAnchor constraintEqualToAnchor:title.bottomAnchor constant:2],
        [desc.leadingAnchor constraintEqualToAnchor:title.leadingAnchor],
        [desc.trailingAnchor constraintLessThanOrEqualToAnchor:star.leadingAnchor constant:-6],

        [more.trailingAnchor constraintEqualToAnchor:row.trailingAnchor constant:-4],
        [more.centerYAnchor constraintEqualToAnchor:row.centerYAnchor],
        [more.widthAnchor constraintEqualToConstant:22],

        [run.trailingAnchor constraintEqualToAnchor:more.leadingAnchor constant:-2],
        [run.centerYAnchor constraintEqualToAnchor:row.centerYAnchor],

        [star.trailingAnchor constraintEqualToAnchor:run.leadingAnchor constant:-4],
        [star.centerYAnchor constraintEqualToAnchor:row.centerYAnchor],
        [star.widthAnchor constraintEqualToConstant:22],
    ]];
    return row;
}

- (NSView *)rowForMarketItem:(MeoSkillMarketItem *)item {
    MeoSkillRowView *row = [[MeoSkillRowView alloc] initWithFrame:NSZeroRect];
    row.translatesAutoresizingMaskIntoConstraints = NO;
    row.skillId = item.skillId;
    row.panel = self;

    MeoSkill *installed = [MeoSkillStore.sharedStore skillWithId:item.skillId];
    BOOL hasUpdate = [MeoSkillMarketCatalog.sharedCatalog hasUpdateForSkillId:item.skillId];
    BOOL installing = [self.installingIds containsObject:item.skillId];

    NSTextField *title = [NSTextField labelWithString:item.title ?: item.skillId];
    title.translatesAutoresizingMaskIntoConstraints = NO;
    title.font = [NSFont systemFontOfSize:12 weight:NSFontWeightMedium];
    title.lineBreakMode = NSLineBreakByTruncatingTail;

    NSMutableArray *meta = [NSMutableArray array];
    if (item.license.length) [meta addObject:item.license];
    if (item.version.length) [meta addObject:[NSString stringWithFormat:@"v%@", item.version]];
    if (item.sourceLabel.length) [meta addObject:item.sourceLabel];
    if (installed && hasUpdate) [meta addObject:@"有更新"];
    else if (installed) [meta addObject:@"已安装"];
    NSString *descText = item.skillDescription.length ? item.skillDescription : [meta componentsJoinedByString:@" · "];
    if (meta.count && item.skillDescription.length) {
        descText = [NSString stringWithFormat:@"%@ · %@", [meta componentsJoinedByString:@" · "], item.skillDescription];
    }
    NSTextField *desc = [NSTextField labelWithString:descText ?: @""];
    desc.translatesAutoresizingMaskIntoConstraints = NO;
    desc.font = [NSFont systemFontOfSize:11];
    desc.textColor = NSColor.secondaryLabelColor;
    desc.lineBreakMode = NSLineBreakByTruncatingTail;

    NSString *btnTitle = @"安装";
    if (installing) btnTitle = @"…";
    else if (hasUpdate) btnTitle = @"更新";
    else if (installed) btnTitle = @"已装";

    NSButton *install = [NSButton buttonWithTitle:btnTitle target:self action:@selector(installClicked:)];
    install.translatesAutoresizingMaskIntoConstraints = NO;
    install.bezelStyle = NSBezelStyleRounded;
    install.controlSize = NSControlSizeMini;
    install.identifier = item.skillId;
    install.enabled = !installing && (!installed || hasUpdate);
    if (installed && !hasUpdate) install.enabled = NO;
    row.installButton = install;

    NSButton *run = nil;
    if (installed && installed.enabled) {
        run = [NSButton buttonWithTitle:@"运行" target:self action:@selector(runClicked:)];
        run.translatesAutoresizingMaskIntoConstraints = NO;
        run.bezelStyle = NSBezelStyleRounded;
        run.controlSize = NSControlSizeMini;
        run.identifier = item.skillId;
        row.runButton = run;
    }

    [row addSubview:title];
    [row addSubview:desc];
    [row addSubview:install];
    if (run) [row addSubview:run];

    NSMutableArray *constraints = [NSMutableArray arrayWithArray:@[
        [row.heightAnchor constraintEqualToConstant:kRowH],
        [row.widthAnchor constraintEqualToConstant:kPanelWidth - 20],

        [title.topAnchor constraintEqualToAnchor:row.topAnchor constant:8],
        [title.leadingAnchor constraintEqualToAnchor:row.leadingAnchor constant:8],
        [title.trailingAnchor constraintLessThanOrEqualToAnchor:install.leadingAnchor constant:-8],

        [desc.topAnchor constraintEqualToAnchor:title.bottomAnchor constant:2],
        [desc.leadingAnchor constraintEqualToAnchor:title.leadingAnchor],
        [desc.trailingAnchor constraintLessThanOrEqualToAnchor:install.leadingAnchor constant:-6],

        [install.trailingAnchor constraintEqualToAnchor:row.trailingAnchor constant:-6],
        [install.centerYAnchor constraintEqualToAnchor:row.centerYAnchor],
    ]];
    if (run) {
        [constraints addObject:[run.trailingAnchor constraintEqualToAnchor:install.leadingAnchor constant:-4]];
        [constraints addObject:[run.centerYAnchor constraintEqualToAnchor:row.centerYAnchor]];
    }
    [NSLayoutConstraint activateConstraints:constraints];
    return row;
}

- (void)reload {
    for (NSView *v in [self.listStack.arrangedSubviews copy]) {
        [self.listStack removeArrangedSubview:v];
        [v removeFromSuperview];
    }

    if (self.mode == MeoSkillsPanelModeMarket) {
        [self reloadMarket];
    } else {
        [self reloadLocal];
    }

    NSSize size = [self preferredPopoverSize];
    self.scrollHeightConstraint.constant = MAX(80, size.height - [self chromeHeight]);
    if (self.onPreferredSizeChanged) self.onPreferredSizeChanged(size);
}

- (void)reloadLocal {
    self.hintLabel.stringValue = @"常用 · 推荐 · 最近 · 已安装";
    self.searchField.placeholderString = @"搜索已安装…";

    [self.listStack addArrangedSubview:[self localToolbarRow]];

    NSString *q = self.filterQuery ?: @"";
    BOOL filtering = q.length > 0;

    NSArray<MeoSkill *> *all = MeoSkillStore.sharedStore.allSkills;
    NSMutableArray<MeoSkill *> *filtered = [NSMutableArray array];
    for (MeoSkill *s in all) {
        if ([self skill:s matchesQuery:q]) [filtered addObject:s];
    }

    NSUInteger listed = 0;
    if (filtering) {
        [self.listStack addArrangedSubview:[self sectionHeader:
            [NSString stringWithFormat:@"搜索结果（%lu）", (unsigned long)filtered.count]]];
        for (MeoSkill *s in filtered) {
            [self.listStack addArrangedSubview:[self rowForSkill:s]];
            listed++;
        }
        self.emptyLabel.stringValue = @"无匹配技能";
        self.emptyLabel.hidden = (listed > 0);
        return;
    }

    NSMutableArray<MeoSkill *> *starred = [NSMutableArray array];
    for (MeoSkill *s in filtered) {
        if (s.starred) [starred addObject:s];
    }
    if (starred.count) {
        [self.listStack addArrangedSubview:[self sectionHeader:@"常用"]];
        for (MeoSkill *s in starred) {
            [self.listStack addArrangedSubview:[self rowForSkill:s]];
            listed++;
        }
    }

    NSMutableSet *shown = [NSMutableSet set];
    for (MeoSkill *s in starred) {
        if (s.skillId) [shown addObject:s.skillId];
    }

    NSArray<MeoSkill *> *recommended = [MeoSkillRecommender recommendFromSkills:all
                                                                        pageURL:self.recommendationPageURL
                                                                  selectedText:self.recommendationSelectedText
                                                                          limit:3];
    NSMutableArray<MeoSkill *> *recShown = [NSMutableArray array];
    for (MeoSkill *s in recommended) {
        if (s.skillId && [shown containsObject:s.skillId]) continue;
        [recShown addObject:s];
        if (s.skillId) [shown addObject:s.skillId];
    }
    if (recShown.count) {
        [self.listStack addArrangedSubview:[self sectionHeader:@"推荐（本页）"]];
        for (MeoSkill *s in recShown) {
            [self.listStack addArrangedSubview:[self rowForSkill:s]];
            listed++;
        }
    }

    NSArray<MeoSkill *> *recentRaw = [MeoSkillStore.sharedStore recentSkillsLimit:kRecentLimit];
    NSMutableArray<MeoSkill *> *recent = [NSMutableArray array];
    for (MeoSkill *s in recentRaw) {
        if (!s.lastUsedAt) continue;
        if (s.skillId && [shown containsObject:s.skillId]) continue;
        if (![self skill:s matchesQuery:q]) continue;
        [recent addObject:s];
        if (s.skillId) [shown addObject:s.skillId];
    }
    if (recent.count) {
        [self.listStack addArrangedSubview:[self sectionHeader:@"最近"]];
        for (MeoSkill *s in recent) {
            [self.listStack addArrangedSubview:[self rowForSkill:s]];
            listed++;
        }
    }

    [self.listStack addArrangedSubview:[self sectionHeader:@"已安装"]];
    for (MeoSkill *s in filtered) {
        [self.listStack addArrangedSubview:[self rowForSkill:s]];
        listed++;
    }

    self.emptyLabel.stringValue = @"暂无技能";
    self.emptyLabel.hidden = (filtered.count > 0);
}

- (NSView *)localToolbarRow {
    NSButton *importBtn = [NSButton buttonWithTitle:@"导入…"
                                             target:self
                                             action:@selector(importLocalPackageClicked:)];
    importBtn.bezelStyle = NSBezelStyleRounded;
    importBtn.controlSize = NSControlSizeMini;
    importBtn.toolTip = @"导入 ZIP / 文件夹 / SKILL.md";

    NSButton *fromRecipe = [NSButton buttonWithTitle:@"从配方…"
                                              target:self
                                              action:@selector(importFromRecipeClicked:)];
    fromRecipe.bezelStyle = NSBezelStyleRounded;
    fromRecipe.controlSize = NSControlSizeMini;
    fromRecipe.toolTip = @"把已有 Page Context Recipe 安装为 Skill";

    NSStackView *stack = [NSStackView stackViewWithViews:@[importBtn, fromRecipe]];
    stack.orientation = NSUserInterfaceLayoutOrientationHorizontal;
    stack.spacing = 8;
    stack.translatesAutoresizingMaskIntoConstraints = NO;

    NSView *wrap = [[NSView alloc] initWithFrame:NSZeroRect];
    wrap.translatesAutoresizingMaskIntoConstraints = NO;
    [wrap addSubview:stack];
    [NSLayoutConstraint activateConstraints:@[
        [wrap.heightAnchor constraintEqualToConstant:28],
        [wrap.widthAnchor constraintEqualToConstant:kPanelWidth - 20],
        [stack.leadingAnchor constraintEqualToAnchor:wrap.leadingAnchor constant:6],
        [stack.centerYAnchor constraintEqualToAnchor:wrap.centerYAnchor],
    ]];
    return wrap;
}

- (NSView *)marketToolbarRow {
    NSButton *importBtn = [NSButton buttonWithTitle:@"导入…"
                                             target:self
                                             action:@selector(importLocalPackageClicked:)];
    importBtn.bezelStyle = NSBezelStyleRounded;
    importBtn.controlSize = NSControlSizeMini;

    NSButton *discover = [NSButton buttonWithTitle:@"发现…"
                                            target:self
                                            action:@selector(openSkillHubDiscover:)];
    discover.bezelStyle = NSBezelStyleRounded;
    discover.controlSize = NSControlSizeMini;
    discover.toolTip = @"在浏览器打开 skillhub.cn（外链，不接入其 API）";

    NSView *wrap = [[NSView alloc] initWithFrame:NSZeroRect];
    wrap.translatesAutoresizingMaskIntoConstraints = NO;
    [wrap addSubview:importBtn];
    [wrap addSubview:discover];
    [NSLayoutConstraint activateConstraints:@[
        [wrap.heightAnchor constraintEqualToConstant:28],
        [wrap.widthAnchor constraintEqualToConstant:kPanelWidth - 20],
        [importBtn.leadingAnchor constraintEqualToAnchor:wrap.leadingAnchor constant:6],
        [importBtn.centerYAnchor constraintEqualToAnchor:wrap.centerYAnchor],
        [discover.trailingAnchor constraintEqualToAnchor:wrap.trailingAnchor constant:-6],
        [discover.centerYAnchor constraintEqualToAnchor:wrap.centerYAnchor],
    ]];
    return wrap;
}

- (void)openSkillHubDiscover:(id)sender {
    (void)sender;
    NSURL *url = [NSURL URLWithString:@"https://www.skillhub.cn/"];
    if (url) [[NSWorkspace sharedWorkspace] openURL:url];
}

- (void)reloadMarket {
    NSString *source = MeoSkillMarketCatalog.sharedCatalog.activeSourceDisplayName ?: @"精选";
    self.hintLabel.stringValue = [NSString stringWithFormat:@"源：%@", source];
    self.searchField.placeholderString = @"搜索市场技能…";

    NSString *q = self.filterQuery ?: @"";
    NSArray<MeoSkillMarketItem *> *items = self.marketItems ?: @[];
    NSString *errText = self.marketErrorText;

    [self.listStack addArrangedSubview:[self marketToolbarRow]];

    NSString *header = q.length
        ? [NSString stringWithFormat:@"搜索结果（%lu）", (unsigned long)items.count]
        : @"市场技能";
    [self.listStack addArrangedSubview:[self sectionHeader:header]];

    NSString *tipText = self.statusTip;
    if (!tipText.length && errText.length) tipText = errText;
    if (tipText.length) {
        NSTextField *tip = [NSTextField wrappingLabelWithString:tipText];
        tip.translatesAutoresizingMaskIntoConstraints = NO;
        tip.font = [NSFont systemFontOfSize:11];
        tip.textColor = errText.length ? NSColor.systemRedColor : NSColor.secondaryLabelColor;
        NSView *wrap = [[NSView alloc] initWithFrame:NSZeroRect];
        wrap.translatesAutoresizingMaskIntoConstraints = NO;
        [wrap addSubview:tip];
        [NSLayoutConstraint activateConstraints:@[
            [wrap.widthAnchor constraintEqualToConstant:kPanelWidth - 20],
            [tip.leadingAnchor constraintEqualToAnchor:wrap.leadingAnchor constant:8],
            [tip.trailingAnchor constraintEqualToAnchor:wrap.trailingAnchor constant:-8],
            [tip.topAnchor constraintEqualToAnchor:wrap.topAnchor constant:2],
            [tip.bottomAnchor constraintEqualToAnchor:wrap.bottomAnchor constant:-2],
        ]];
        [self.listStack addArrangedSubview:wrap];
    }

    for (MeoSkillMarketItem *item in items) {
        [self.listStack addArrangedSubview:[self rowForMarketItem:item]];
    }

    if (errText.length && items.count == 0) {
        self.emptyLabel.stringValue = errText;
        self.emptyLabel.hidden = NO;
    } else {
        self.emptyLabel.stringValue = q.length ? @"无匹配技能" : @"市场暂无条目";
        self.emptyLabel.hidden = (items.count > 0);
    }

    // 异步刷新列表（精选源也会立刻回调）
    NSUInteger token = ++self.marketSearchToken;
    __weak typeof(self) weakSelf = self;
    [MeoSkillMarketCatalog.sharedCatalog search:q limit:50 completion:^(NSArray<MeoSkillMarketItem *> *found, NSError *error) {
        __strong typeof(weakSelf) self = weakSelf;
        if (!self || token != self.marketSearchToken) return;
        if (self.mode != MeoSkillsPanelModeMarket) return;
        self.marketItems = found ?: @[];
        self.marketErrorText = error.localizedDescription;
        // 避免递归触发新 search：直接重绘当前缓存
        NSUInteger keep = self.marketSearchToken;
        [self renderMarketFromCache];
        self.marketSearchToken = keep;
    }];
}

- (void)renderMarketFromCache {
    for (NSView *v in [self.listStack.arrangedSubviews copy]) {
        [self.listStack removeArrangedSubview:v];
        [v removeFromSuperview];
    }
    NSString *source = MeoSkillMarketCatalog.sharedCatalog.activeSourceDisplayName ?: @"精选";
    self.hintLabel.stringValue = [NSString stringWithFormat:@"源：%@", source];

    NSString *q = self.filterQuery ?: @"";
    NSArray<MeoSkillMarketItem *> *items = self.marketItems ?: @[];
    NSString *errText = self.marketErrorText;

    [self.listStack addArrangedSubview:[self marketToolbarRow]];
    NSString *header = q.length
        ? [NSString stringWithFormat:@"搜索结果（%lu）", (unsigned long)items.count]
        : @"市场技能";
    [self.listStack addArrangedSubview:[self sectionHeader:header]];

    NSString *tipText = self.statusTip;
    if (!tipText.length && errText.length) tipText = errText;
    if (tipText.length) {
        NSTextField *tip = [NSTextField wrappingLabelWithString:tipText];
        tip.translatesAutoresizingMaskIntoConstraints = NO;
        tip.font = [NSFont systemFontOfSize:11];
        tip.textColor = errText.length ? NSColor.systemRedColor : NSColor.secondaryLabelColor;
        NSView *wrap = [[NSView alloc] initWithFrame:NSZeroRect];
        wrap.translatesAutoresizingMaskIntoConstraints = NO;
        [wrap addSubview:tip];
        [NSLayoutConstraint activateConstraints:@[
            [wrap.widthAnchor constraintEqualToConstant:kPanelWidth - 20],
            [tip.leadingAnchor constraintEqualToAnchor:wrap.leadingAnchor constant:8],
            [tip.trailingAnchor constraintEqualToAnchor:wrap.trailingAnchor constant:-8],
            [tip.topAnchor constraintEqualToAnchor:wrap.topAnchor constant:2],
            [tip.bottomAnchor constraintEqualToAnchor:wrap.bottomAnchor constant:-2],
        ]];
        [self.listStack addArrangedSubview:wrap];
    }
    for (MeoSkillMarketItem *item in items) {
        [self.listStack addArrangedSubview:[self rowForMarketItem:item]];
    }
    if (errText.length && items.count == 0) {
        self.emptyLabel.stringValue = errText;
        self.emptyLabel.hidden = NO;
    } else {
        self.emptyLabel.stringValue = q.length ? @"无匹配技能" : @"市场暂无条目";
        self.emptyLabel.hidden = (items.count > 0);
    }
    NSSize size = [self preferredPopoverSize];
    self.scrollHeightConstraint.constant = MAX(80, size.height - [self chromeHeight]);
    if (self.onPreferredSizeChanged) self.onPreferredSizeChanged(size);
}

#pragma mark - Actions

- (void)modeChanged:(NSSegmentedControl *)sender {
    self.mode = sender.selectedSegment == 1 ? MeoSkillsPanelModeMarket : MeoSkillsPanelModeLocal;
    if (self.mode == MeoSkillsPanelModeMarket) {
        __weak typeof(self) weakSelf = self;
        [MeoSkillMarketCatalog.sharedCatalog refreshActiveSourceWithCompletion:^(__unused NSError *error) {
            [weakSelf reload];
        }];
    }
    [self reload];
}

- (void)controlTextDidChange:(NSNotification *)obj {
    if (obj.object != self.searchField) return;
    self.filterQuery = self.searchField.stringValue ?: @"";
    [self reload];
}

- (void)starClicked:(NSButton *)sender {
    NSString *sid = sender.identifier;
    if (!sid.length) return;
    [self toggleStarSkillId:sid];
}

- (void)runClicked:(NSButton *)sender {
    NSString *sid = sender.identifier;
    if (!sid.length) return;
    [self runSkillId:sid];
}

- (void)moreClicked:(NSButton *)sender {
    NSString *sid = sender.identifier;
    if (!sid.length) return;
    [self showMoreMenuForSkillId:sid relativeTo:sender];
}

- (void)installClicked:(NSButton *)sender {
    NSString *sid = sender.identifier;
    if (!sid.length) return;
    [self installMarketSkillId:sid];
}

- (void)toggleStarSkillId:(NSString *)skillId {
    MeoSkill *s = [MeoSkillStore.sharedStore skillWithId:skillId];
    if (!s || !s.enabled) return;
    [MeoSkillStore.sharedStore setStarred:!s.starred forSkillId:skillId];
}

- (void)runSkillId:(NSString *)skillId {
    MeoSkill *s = [MeoSkillStore.sharedStore loadFullSkillWithId:skillId];
    if (!s || !s.enabled) return;
    if (self.onRunSkill) self.onRunSkill(s);
}

- (void)installMarketSkillId:(NSString *)skillId {
    if ([self.installingIds containsObject:skillId]) return;
    [self.installingIds addObject:skillId];
    self.statusTip = @"正在安装…";
    [self reload];

    __weak typeof(self) weakSelf = self;
    [MeoSkillMarketCatalog.sharedCatalog installSkillId:skillId
                                               progress:^(double progress, NSString *status) {
        (void)progress;
        weakSelf.statusTip = status;
        [weakSelf reload];
    } completion:^(BOOL ok, NSError *error) {
        [weakSelf.installingIds removeObject:skillId];
        if (ok) {
            weakSelf.statusTip = @"安装完成，可在「本地」运行或标为常用";
        } else {
            weakSelf.statusTip = error.localizedDescription ?: @"安装失败";
            NSAlert *alert = [[NSAlert alloc] init];
            alert.messageText = @"安装失败";
            alert.informativeText = error.localizedDescription ?: @"未知错误";
            [alert runModal];
        }
        [weakSelf reload];
    }];
}

- (void)showMoreMenuForSkillId:(NSString *)skillId relativeTo:(NSView *)anchor {
    MeoSkill *s = [MeoSkillStore.sharedStore skillWithId:skillId];
    if (!s) return;

    NSMenu *menu = [[NSMenu alloc] initWithTitle:@"技能操作"];
    menu.autoenablesItems = NO;

    NSMenuItem *enableItem = [[NSMenuItem alloc] initWithTitle:s.enabled ? @"禁用" : @"启用"
                                                        action:@selector(toggleEnabledFromMenu:)
                                                 keyEquivalent:@""];
    enableItem.target = self;
    enableItem.representedObject = skillId;
    [menu addItem:enableItem];

    NSMenuItem *toRecipe = [[NSMenuItem alloc] initWithTitle:@"导出为配方…"
                                                      action:@selector(exportToRecipeFromMenu:)
                                               keyEquivalent:@""];
    toRecipe.target = self;
    toRecipe.representedObject = skillId;
    toRecipe.enabled = s.enabled;
    [menu addItem:toRecipe];

    NSMenuItem *schedule = [[NSMenuItem alloc] initWithTitle:@"定时运行…"
                                                      action:@selector(scheduleSkillFromMenu:)
                                               keyEquivalent:@""];
    schedule.target = self;
    schedule.representedObject = skillId;
    schedule.enabled = s.enabled;
    [menu addItem:schedule];

    NSString *uninstallTitle = s.bundled ? @"卸载（内置将禁用）" : @"卸载";
    NSMenuItem *uninstallItem = [[NSMenuItem alloc] initWithTitle:uninstallTitle
                                                           action:@selector(uninstallFromMenu:)
                                                    keyEquivalent:@""];
    uninstallItem.target = self;
    uninstallItem.representedObject = skillId;
    [menu addItem:uninstallItem];

    NSPoint p = NSMakePoint(NSMidX(anchor.bounds), 0);
    [menu popUpMenuPositioningItem:nil atLocation:p inView:anchor];
}

- (void)importLocalPackageClicked:(id)sender {
    (void)sender;
    NSOpenPanel *panel = [NSOpenPanel openPanel];
    panel.canChooseFiles = YES;
    panel.canChooseDirectories = YES;
    panel.allowsMultipleSelection = NO;
    panel.allowedContentTypes = @[
        [UTType typeWithFilenameExtension:@"zip"],
        [UTType typeWithFilenameExtension:@"md"],
        UTTypeFolder,
    ];
    panel.message = @"选择 Skill 包：ZIP、含 SKILL.md 的文件夹，或单个 SKILL.md";
    if ([panel runModal] != NSModalResponseOK) return;
    NSError *err = nil;
    MeoSkill *skill = [MeoSkillStore.sharedStore importLocalPackageAtURL:panel.URL error:&err];
    if (!skill) {
        NSAlert *fail = [[NSAlert alloc] init];
        fail.messageText = @"导入失败";
        fail.informativeText = err.localizedDescription ?: @"未知错误";
        [fail runModal];
        return;
    }
    self.statusTip = [NSString stringWithFormat:@"已导入「%@」", skill.title ?: skill.skillId];
    [self reload];
}

- (void)importFromRecipeClicked:(id)sender {
    (void)sender;
    NSArray<AIPageContextRecipe *> *recipes = AIPageContextRecipeStore.sharedStore.allRecipesSorted;
    if (recipes.count == 0) {
        NSAlert *a = [[NSAlert alloc] init];
        a.messageText = @"没有可用配方";
        [a runModal];
        return;
    }
    NSAlert *alert = [[NSAlert alloc] init];
    alert.messageText = @"从配方导入为技能";
    alert.informativeText = @"将生成 SKILL.md 并写入本地技能库。";
    NSPopUpButton *pop = [[NSPopUpButton alloc] initWithFrame:NSMakeRect(0, 0, 280, 24) pullsDown:NO];
    for (AIPageContextRecipe *r in recipes) {
        [pop addItemWithTitle:r.title.length ? r.title : r.recipeId];
        pop.lastItem.representedObject = r.recipeId;
    }
    alert.accessoryView = pop;
    [alert addButtonWithTitle:@"导入"];
    [alert addButtonWithTitle:@"取消"];
    if ([alert runModal] != NSAlertFirstButtonReturn) return;
    NSString *rid = pop.selectedItem.representedObject;
    AIPageContextRecipe *recipe = [AIPageContextRecipeStore.sharedStore recipeWithId:rid];
    if (!recipe) return;
    NSError *err = nil;
    MeoSkill *skill = [MeoSkillRecipeBridge importRecipeAsSkill:recipe error:&err];
    if (!skill) {
        NSAlert *fail = [[NSAlert alloc] init];
        fail.messageText = @"导入失败";
        fail.informativeText = err.localizedDescription ?: @"未知错误";
        [fail runModal];
        return;
    }
    self.statusTip = [NSString stringWithFormat:@"已从配方导入「%@」", skill.title ?: skill.skillId];
    [self reload];
}

- (void)scheduleSkillFromMenu:(NSMenuItem *)item {
    NSString *sid = item.representedObject;
    if (![sid isKindOfClass:[NSString class]] || !sid.length) return;
    MeoSkill *s = [MeoSkillStore.sharedStore skillWithId:sid];
    if (!s) return;

    NSAlert *alert = [[NSAlert alloc] init];
    alert.messageText = @"定时运行技能";
    alert.informativeText = [NSString stringWithFormat:@"将「%@」加入计划任务。", s.title ?: sid];
    NSView *box = [[NSView alloc] initWithFrame:NSMakeRect(0, 0, 300, 88)];
    NSPopUpButton *kindPopup = [[NSPopUpButton alloc] initWithFrame:NSMakeRect(0, 60, 300, 24) pullsDown:NO];
    [kindPopup addItemsWithTitles:@[ @"单次", @"固定间隔", @"每天", @"每周（周一至五）" ]];
    SBTextField *intervalField = [SBTextField standardField];
    intervalField.frame = NSMakeRect(0, 30, 300, 24);
    intervalField.stringValue = @"60";
    intervalField.placeholderString = @"间隔（分钟）";
    NSDatePicker *picker = [[NSDatePicker alloc] initWithFrame:NSMakeRect(0, 0, 300, 24)];
    picker.datePickerStyle = NSDatePickerStyleTextFieldAndStepper;
    picker.datePickerElements = NSDatePickerElementFlagYearMonthDay | NSDatePickerElementFlagHourMinute;
    picker.dateValue = [NSDate dateWithTimeIntervalSinceNow:30 * 60];
    [box addSubview:kindPopup];
    [box addSubview:intervalField];
    [box addSubview:picker];
    alert.accessoryView = box;
    [alert addButtonWithTitle:@"创建"];
    [alert addButtonWithTitle:@"取消"];
    if ([alert runModal] != NSAlertFirstButtonReturn) return;

    NSInteger idx = kindPopup.indexOfSelectedItem;
    NSString *kind = MeoTaskScheduleOnce;
    if (idx == 1) kind = MeoTaskScheduleInterval;
    else if (idx == 2) kind = MeoTaskScheduleDaily;
    else if (idx == 3) kind = MeoTaskScheduleWeekly;

    MeoTask *task = [MeoTask skillTaskWithSkillId:sid
                                       skillTitle:s.title
                                         autoSend:YES
                                     scheduleKind:kind
                                      intervalMin:MAX(1, intervalField.stringValue.integerValue)
                                       timesOfDay:@[ @"09:00" ]
                                         weekdays:@[ @2, @3, @4, @5, @6 ]
                                           fireAt:picker.dateValue];
    task.channelIds = MeoTaskStore.sharedStore.defaultSuccessChannelIds;
    NSError *err = nil;
    if (![MeoTaskStore.sharedStore saveTask:task error:&err]) {
        self.statusTip = err.localizedDescription ?: @"创建失败";
        return;
    }
    [MeoTaskNotifier.sharedNotifier requestMacOSAuthorizationIfNeeded];
    self.statusTip = [NSString stringWithFormat:@"已加入计划任务「%@」", task.title];
}

- (void)exportToRecipeFromMenu:(NSMenuItem *)item {
    NSString *sid = item.representedObject;
    if (![sid isKindOfClass:[NSString class]] || !sid.length) return;
    MeoSkill *s = [MeoSkillStore.sharedStore loadFullSkillWithId:sid];
    if (!s) return;
    NSError *err = nil;
    NSString *rid = [MeoSkillRecipeBridge exportSkillToUserRecipe:s error:&err];
    if (!rid.length) {
        NSAlert *fail = [[NSAlert alloc] init];
        fail.messageText = @"导出失败";
        fail.informativeText = err.localizedDescription ?: @"未知错误";
        [fail runModal];
        return;
    }
    NSAlert *ok = [[NSAlert alloc] init];
    ok.messageText = @"已导出为配方";
    ok.informativeText = [NSString stringWithFormat:@"配方 id：%@\n可在「页面上下文配方」中编辑。", rid];
    [ok runModal];
}

- (void)toggleEnabledFromMenu:(NSMenuItem *)item {
    NSString *sid = item.representedObject;
    if (![sid isKindOfClass:[NSString class]] || !sid.length) return;
    MeoSkill *s = [MeoSkillStore.sharedStore skillWithId:sid];
    if (!s) return;
    [MeoSkillStore.sharedStore setEnabled:!s.enabled forSkillId:sid];
}

- (void)uninstallFromMenu:(NSMenuItem *)item {
    NSString *sid = item.representedObject;
    if (![sid isKindOfClass:[NSString class]] || !sid.length) return;
    MeoSkill *s = [MeoSkillStore.sharedStore skillWithId:sid];
    if (!s) return;

    NSAlert *alert = [[NSAlert alloc] init];
    alert.alertStyle = NSAlertStyleWarning;
    if (s.bundled) {
        alert.messageText = @"禁用内置技能？";
        alert.informativeText = @"内置技能不会删除文件，仅禁用并取消常用。可稍后在列表中重新启用。";
    } else {
        alert.messageText = @"卸载此技能？";
        alert.informativeText = [NSString stringWithFormat:@"将删除「%@」的本地包文件，此操作不可撤销。",
                                 s.title ?: sid];
    }
    [alert addButtonWithTitle:s.bundled ? @"禁用" : @"卸载"];
    [alert addButtonWithTitle:@"取消"];
    if ([alert runModal] != NSAlertFirstButtonReturn) return;

    NSError *err = nil;
    if (![MeoSkillStore.sharedStore uninstallSkillId:sid error:&err] && err) {
        NSAlert *fail = [[NSAlert alloc] init];
        fail.messageText = @"操作失败";
        fail.informativeText = err.localizedDescription ?: @"未知错误";
        [fail runModal];
    }
}

@end
