#import "BrowserAIAssistantTasksPanel.h"
#import "MeoTask.h"
#import "MeoTaskRun.h"
#import "MeoTaskStore.h"
#import "MeoTaskRunner.h"
#import "MeoTaskNotifier.h"
#import "BrowserScraperRecipeStore.h"
#import "BrowserScraperModels.h"
#import "MeoSkill.h"
#import "MeoSkillStore.h"
#import "AIPageContextRecipe.h"
#import "AIPageContextRecipeStore.h"
#import "SBTextField.h"

static const CGFloat kPanelWidth = 360.0;
static const CGFloat kMaxH = 520.0;
static const CGFloat kHeaderH = 36.0;
static const CGFloat kRowH = 52.0;
static const CGFloat kPad = 10.0;

@interface BrowserAIAssistantTasksPanel ()
@property (nonatomic, strong) NSScrollView *scroll;
@property (nonatomic, strong) NSStackView *listStack;
@property (nonatomic, strong) NSTextField *emptyLabel;
@property (nonatomic, strong) NSLayoutConstraint *scrollHeightConstraint;
@property (nonatomic, strong) NSMutableSet<NSString *> *runningIds;
@end

@implementation BrowserAIAssistantTasksPanel

- (instancetype)initWithFrame:(NSRect)frameRect {
    self = [super initWithFrame:frameRect];
    if (self) {
        self.wantsLayer = YES;
        if (@available(macOS 10.14, *)) {
            self.layer.backgroundColor = NSColor.windowBackgroundColor.CGColor;
        }
        self.layer.cornerRadius = 10;
        self.runningIds = [NSMutableSet set];

        NSTextField *title = [NSTextField labelWithString:@"计划任务"];
        title.translatesAutoresizingMaskIntoConstraints = NO;
        title.font = [NSFont systemFontOfSize:13 weight:NSFontWeightSemibold];

        NSButton *addBtn = [NSButton buttonWithTitle:@"新建 ▾"
                                              target:self
                                              action:@selector(addMenuClicked:)];
        addBtn.bezelStyle = NSBezelStyleRounded;
        addBtn.controlSize = NSControlSizeMini;
        addBtn.translatesAutoresizingMaskIntoConstraints = NO;

        NSButton *channelsBtn = [NSButton buttonWithTitle:@"渠道…"
                                                   target:self
                                                   action:@selector(channelsClicked:)];
        channelsBtn.bezelStyle = NSBezelStyleRounded;
        channelsBtn.controlSize = NSControlSizeMini;
        channelsBtn.translatesAutoresizingMaskIntoConstraints = NO;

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

        self.emptyLabel = [NSTextField wrappingLabelWithString:@"暂无任务，点「新建」开始"];
        self.emptyLabel.translatesAutoresizingMaskIntoConstraints = NO;
        self.emptyLabel.font = [NSFont systemFontOfSize:12];
        self.emptyLabel.textColor = NSColor.secondaryLabelColor;
        self.emptyLabel.alignment = NSTextAlignmentCenter;
        self.emptyLabel.hidden = YES;

        [self addSubview:title];
        [self addSubview:channelsBtn];
        [self addSubview:addBtn];
        [self addSubview:self.scroll];
        [self addSubview:self.emptyLabel];

        self.scrollHeightConstraint = [self.scroll.heightAnchor constraintEqualToConstant:200];

        [NSLayoutConstraint activateConstraints:@[
            [title.topAnchor constraintEqualToAnchor:self.topAnchor constant:kPad],
            [title.leadingAnchor constraintEqualToAnchor:self.leadingAnchor constant:kPad + 2],
            [addBtn.centerYAnchor constraintEqualToAnchor:title.centerYAnchor],
            [addBtn.trailingAnchor constraintEqualToAnchor:self.trailingAnchor constant:-(kPad)],
            [channelsBtn.centerYAnchor constraintEqualToAnchor:title.centerYAnchor],
            [channelsBtn.trailingAnchor constraintEqualToAnchor:addBtn.leadingAnchor constant:-6],

            [self.scroll.topAnchor constraintEqualToAnchor:self.topAnchor constant:kHeaderH],
            [self.scroll.leadingAnchor constraintEqualToAnchor:self.leadingAnchor constant:6],
            [self.scroll.trailingAnchor constraintEqualToAnchor:self.trailingAnchor constant:-6],
            [self.scroll.bottomAnchor constraintEqualToAnchor:self.bottomAnchor constant:-6],
            self.scrollHeightConstraint,

            [self.emptyLabel.centerXAnchor constraintEqualToAnchor:self.scroll.centerXAnchor],
            [self.emptyLabel.centerYAnchor constraintEqualToAnchor:self.scroll.centerYAnchor],
            [self.emptyLabel.widthAnchor constraintLessThanOrEqualToConstant:280],

            [self.listStack.topAnchor constraintEqualToAnchor:self.scroll.contentView.topAnchor],
            [self.listStack.leadingAnchor constraintEqualToAnchor:self.scroll.contentView.leadingAnchor],
            [self.listStack.trailingAnchor constraintEqualToAnchor:self.scroll.contentView.trailingAnchor],
            [self.listStack.widthAnchor constraintEqualToAnchor:self.scroll.contentView.widthAnchor],
        ]];

        __weak typeof(self) weakSelf = self;
        NSNotificationCenter *nc = NSNotificationCenter.defaultCenter;
        [nc addObserverForName:MeoTaskStoreDidChangeNotification object:nil queue:NSOperationQueue.mainQueue
                    usingBlock:^(__unused NSNotification *n) { [weakSelf reload]; }];
        [nc addObserverForName:MeoTaskRunsDidChangeNotification object:nil queue:NSOperationQueue.mainQueue
                    usingBlock:^(__unused NSNotification *n) { [weakSelf reload]; }];
        [nc addObserverForName:MeoTaskRunnerDidFinishNotification object:nil queue:NSOperationQueue.mainQueue
                    usingBlock:^(__unused NSNotification *n) {
            NSString *tid = n.userInfo[@"taskId"];
            if (tid) [weakSelf.runningIds removeObject:tid];
            [weakSelf reload];
        }];
    }
    return self;
}

- (NSSize)preferredPopoverSize {
    CGFloat listH = 0;
    for (NSView *v in self.listStack.arrangedSubviews) {
        listH += MAX(v.fittingSize.height, 22);
        listH += self.listStack.spacing;
    }
    listH = MAX(listH, 100);
    CGFloat h = kHeaderH + MIN(listH, kMaxH - kHeaderH - 12) + 12;
    h = MIN(MAX(h, 220), kMaxH);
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
        [wrap.heightAnchor constraintEqualToConstant:22],
        [wrap.widthAnchor constraintEqualToConstant:kPanelWidth - 20],
        [lab.leadingAnchor constraintEqualToAnchor:wrap.leadingAnchor constant:8],
        [lab.bottomAnchor constraintEqualToAnchor:wrap.bottomAnchor constant:-2],
    ]];
    return wrap;
}

- (NSView *)rowForTask:(MeoTask *)task {
    NSView *row = [[NSView alloc] initWithFrame:NSZeroRect];
    row.translatesAutoresizingMaskIntoConstraints = NO;

    NSButton *toggle = [NSButton checkboxWithTitle:@"" target:self action:@selector(toggleEnabled:)];
    toggle.translatesAutoresizingMaskIntoConstraints = NO;
    toggle.state = task.enabled ? NSControlStateValueOn : NSControlStateValueOff;
    toggle.identifier = task.taskId;
    toggle.toolTip = task.enabled ? @"停用" : @"启用";

    NSTextField *title = [NSTextField labelWithString:task.title ?: task.taskId];
    title.translatesAutoresizingMaskIntoConstraints = NO;
    title.font = [NSFont systemFontOfSize:12 weight:NSFontWeightMedium];
    title.lineBreakMode = NSLineBreakByTruncatingTail;
    if (!task.enabled) title.textColor = NSColor.tertiaryLabelColor;

    NSDateFormatter *fmt = [[NSDateFormatter alloc] init];
    fmt.dateStyle = NSDateFormatterShortStyle;
    fmt.timeStyle = NSDateFormatterShortStyle;
    NSMutableArray *meta = [NSMutableArray array];
    [meta addObject:[task scheduleSummary]];
    if (task.nextRunAt) [meta addObject:[NSString stringWithFormat:@"下次 %@", [fmt stringFromDate:task.nextRunAt]]];
    if (task.lastStatus.length) [meta addObject:task.lastStatus];
    NSTextField *desc = [NSTextField labelWithString:[meta componentsJoinedByString:@" · "]];
    desc.translatesAutoresizingMaskIntoConstraints = NO;
    desc.font = [NSFont systemFontOfSize:11];
    desc.textColor = NSColor.secondaryLabelColor;
    desc.lineBreakMode = NSLineBreakByTruncatingTail;

    BOOL running = [self.runningIds containsObject:task.taskId];
    NSButton *run = [NSButton buttonWithTitle:running ? @"…" : @"运行"
                                       target:self
                                       action:@selector(runClicked:)];
    run.translatesAutoresizingMaskIntoConstraints = NO;
    run.bezelStyle = NSBezelStyleRounded;
    run.controlSize = NSControlSizeMini;
    run.identifier = task.taskId;
    run.enabled = !running;

    NSButton *more = [NSButton buttonWithTitle:@"⋯" target:self action:@selector(moreClicked:)];
    more.translatesAutoresizingMaskIntoConstraints = NO;
    more.bezelStyle = NSBezelStyleInline;
    more.bordered = NO;
    more.identifier = task.taskId;

    [row addSubview:toggle];
    [row addSubview:title];
    [row addSubview:desc];
    [row addSubview:run];
    [row addSubview:more];

    [NSLayoutConstraint activateConstraints:@[
        [row.heightAnchor constraintEqualToConstant:kRowH],
        [row.widthAnchor constraintEqualToConstant:kPanelWidth - 20],
        [toggle.leadingAnchor constraintEqualToAnchor:row.leadingAnchor constant:4],
        [toggle.centerYAnchor constraintEqualToAnchor:row.centerYAnchor],
        [title.topAnchor constraintEqualToAnchor:row.topAnchor constant:8],
        [title.leadingAnchor constraintEqualToAnchor:toggle.trailingAnchor constant:2],
        [title.trailingAnchor constraintLessThanOrEqualToAnchor:run.leadingAnchor constant:-6],
        [desc.topAnchor constraintEqualToAnchor:title.bottomAnchor constant:2],
        [desc.leadingAnchor constraintEqualToAnchor:title.leadingAnchor],
        [desc.trailingAnchor constraintLessThanOrEqualToAnchor:run.leadingAnchor constant:-6],
        [more.trailingAnchor constraintEqualToAnchor:row.trailingAnchor constant:-4],
        [more.centerYAnchor constraintEqualToAnchor:row.centerYAnchor],
        [more.widthAnchor constraintEqualToConstant:22],
        [run.trailingAnchor constraintEqualToAnchor:more.leadingAnchor constant:-2],
        [run.centerYAnchor constraintEqualToAnchor:row.centerYAnchor],
    ]];
    return row;
}

- (NSView *)rowForRun:(MeoTaskRun *)run {
    MeoTask *task = [MeoTaskStore.sharedStore taskWithId:run.taskId];
    NSDateFormatter *fmt = [[NSDateFormatter alloc] init];
    fmt.dateStyle = NSDateFormatterShortStyle;
    fmt.timeStyle = NSDateFormatterShortStyle;
    NSString *line = [NSString stringWithFormat:@"%@ · %@ · %@",
                      [fmt stringFromDate:run.startedAt],
                      task.title ?: run.taskId,
                      run.status ?: @""];
    if (run.summary.length) {
        line = [line stringByAppendingFormat:@" · %@", run.summary];
    } else if (run.errorMessage.length) {
        line = [line stringByAppendingFormat:@" · %@", run.errorMessage];
    }
    NSTextField *lab = [NSTextField labelWithString:line];
    lab.translatesAutoresizingMaskIntoConstraints = NO;
    lab.font = [NSFont systemFontOfSize:11];
    lab.textColor = NSColor.secondaryLabelColor;
    lab.lineBreakMode = NSLineBreakByTruncatingTail;
    NSView *wrap = [[NSView alloc] initWithFrame:NSZeroRect];
    wrap.translatesAutoresizingMaskIntoConstraints = NO;
    [wrap addSubview:lab];
    [NSLayoutConstraint activateConstraints:@[
        [wrap.heightAnchor constraintEqualToConstant:22],
        [wrap.widthAnchor constraintEqualToConstant:kPanelWidth - 20],
        [lab.leadingAnchor constraintEqualToAnchor:wrap.leadingAnchor constant:8],
        [lab.trailingAnchor constraintEqualToAnchor:wrap.trailingAnchor constant:-8],
        [lab.centerYAnchor constraintEqualToAnchor:wrap.centerYAnchor],
    ]];
    return wrap;
}

- (void)reload {
    for (NSView *v in [self.listStack.arrangedSubviews copy]) {
        [self.listStack removeArrangedSubview:v];
        [v removeFromSuperview];
    }

    NSArray<MeoTask *> *tasks = MeoTaskStore.sharedStore.allTasks;
    [self.listStack addArrangedSubview:[self sectionHeader:
        [NSString stringWithFormat:@"任务（%lu）", (unsigned long)tasks.count]]];
    for (MeoTask *t in tasks) {
        [self.listStack addArrangedSubview:[self rowForTask:t]];
    }

    NSDictionary *stats = [MeoTaskStore.sharedStore runStatsLimitedToRecent:50];
    NSInteger ok = [stats[@"success"] integerValue];
    NSInteger fail = [stats[@"failure"] integerValue];
    NSInteger total = [stats[@"total"] integerValue];
    if (total > 0) {
        [self.listStack addArrangedSubview:[self sectionHeader:
            [NSString stringWithFormat:@"近 %ld 次：成功 %ld · 失败 %ld", (long)total, (long)ok, (long)fail]]];
    }

    NSArray<MeoTaskRun *> *runs = [MeoTaskStore.sharedStore recentRunsLimit:8];
    if (runs.count) {
        [self.listStack addArrangedSubview:[self sectionHeader:@"最近运行"]];
        for (MeoTaskRun *r in runs) {
            [self.listStack addArrangedSubview:[self rowForRun:r]];
        }
    }

    self.emptyLabel.hidden = (tasks.count > 0);
    NSSize size = [self preferredPopoverSize];
    self.scrollHeightConstraint.constant = MAX(100, size.height - kHeaderH - 12);
    if (self.onPreferredSizeChanged) self.onPreferredSizeChanged(size);
}

#pragma mark - Create

- (void)addMenuClicked:(NSButton *)sender {
    NSMenu *menu = [[NSMenu alloc] initWithTitle:@"新建"];
    menu.autoenablesItems = NO;
    NSMenuItem *rem = [[NSMenuItem alloc] initWithTitle:@"单次提醒"
                                                  action:@selector(addReminderClicked:)
                                           keyEquivalent:@""];
    rem.target = self;
    [menu addItem:rem];
    NSMenuItem *loop = [[NSMenuItem alloc] initWithTitle:@"循环提醒"
                                                   action:@selector(addRecurringReminderClicked:)
                                            keyEquivalent:@""];
    loop.target = self;
    [menu addItem:loop];
    NSMenuItem *scrape = [[NSMenuItem alloc] initWithTitle:@"爬虫任务"
                                                     action:@selector(addScraperTaskClicked:)
                                              keyEquivalent:@""];
    scrape.target = self;
    [menu addItem:scrape];
    NSMenuItem *skill = [[NSMenuItem alloc] initWithTitle:@"技能任务"
                                                    action:@selector(addSkillTaskClicked:)
                                             keyEquivalent:@""];
    skill.target = self;
    [menu addItem:skill];
    NSMenuItem *recipe = [[NSMenuItem alloc] initWithTitle:@"配方任务"
                                                     action:@selector(addRecipeTaskClicked:)
                                              keyEquivalent:@""];
    recipe.target = self;
    [menu addItem:recipe];
    NSMenuItem *tab = [[NSMenuItem alloc] initWithTitle:@"打开页面"
                                                  action:@selector(addTabOpenClicked:)
                                           keyEquivalent:@""];
    tab.target = self;
    [menu addItem:tab];
    [menu popUpMenuPositioningItem:nil atLocation:NSMakePoint(0, NSMaxY(sender.bounds)) inView:sender];
}

- (void)channelsClicked:(id)sender {
    (void)sender;
    MeoTaskStore *store = MeoTaskStore.sharedStore;
    NSAlert *alert = [[NSAlert alloc] init];
    alert.messageText = @"提醒渠道";
    alert.informativeText = @"选择任务完成/失败时的通知方式。Companion 需手机已配对连接。";
    NSView *box = [[NSView alloc] initWithFrame:NSMakeRect(0, 0, 280, 96)];
    NSButton *macos = [NSButton checkboxWithTitle:@"macOS 通知" target:nil action:nil];
    macos.frame = NSMakeRect(0, 72, 280, 22);
    macos.state = store.channelMacOSEnabled ? NSControlStateValueOn : NSControlStateValueOff;
    NSButton *inapp = [NSButton checkboxWithTitle:@"侧栏内提示" target:nil action:nil];
    inapp.frame = NSMakeRect(0, 48, 280, 22);
    inapp.state = store.channelInAppEnabled ? NSControlStateValueOn : NSControlStateValueOff;
    NSButton *comp = [NSButton checkboxWithTitle:@"Companion 手机" target:nil action:nil];
    comp.frame = NSMakeRect(0, 24, 280, 22);
    comp.state = store.channelCompanionEnabled ? NSControlStateValueOn : NSControlStateValueOff;
    [box addSubview:macos];
    [box addSubview:inapp];
    [box addSubview:comp];
    alert.accessoryView = box;
    [alert addButtonWithTitle:@"保存"];
    [alert addButtonWithTitle:@"测试发送"];
    [alert addButtonWithTitle:@"取消"];
    NSModalResponse resp = [alert runModal];
    if (resp == NSAlertThirdButtonReturn) return;
    store.channelMacOSEnabled = (macos.state == NSControlStateValueOn);
    store.channelInAppEnabled = (inapp.state == NSControlStateValueOn);
    store.channelCompanionEnabled = (comp.state == NSControlStateValueOn);
    if (resp == NSAlertSecondButtonReturn) {
        __weak typeof(self) weakSelf = self;
        [MeoTaskNotifier.sharedNotifier sendTestNotificationWithCompletion:^(NSString *status) {
            if (weakSelf.onStatusTip) weakSelf.onStatusTip(status);
        }];
    } else if (self.onStatusTip) {
        self.onStatusTip(@"渠道设置已保存");
    }
}

/// 返回 scheduleKind / intervalMin / times / weekdays；取消则 nil
- (nullable NSDictionary *)promptScheduleFieldsWithTitle:(NSString *)alertTitle
                                                  extraTop:(nullable NSView *)extraTop
                                                extraHeight:(CGFloat)extraHeight {
    NSAlert *alert = [[NSAlert alloc] init];
    alert.messageText = alertTitle;
    alert.informativeText = @"选择循环方式。默认生效窗口 08:00–22:00。";

    CGFloat boxH = 118 + extraHeight;
    NSView *box = [[NSView alloc] initWithFrame:NSMakeRect(0, 0, 320, boxH)];

    CGFloat y = boxH - 28;
    if (extraTop) {
        extraTop.frame = NSMakeRect(0, y - (extraHeight - 8), 320, extraHeight - 8);
        [box addSubview:extraTop];
        y -= extraHeight;
    }

    NSPopUpButton *kindPopup = [[NSPopUpButton alloc] initWithFrame:NSMakeRect(0, y - 24, 320, 24) pullsDown:NO];
    [kindPopup addItemsWithTitles:@[ @"固定间隔", @"每天", @"每周（周一至五）" ]];
    kindPopup.tag = 101;
    [box addSubview:kindPopup];
    y -= 32;

    SBTextField *intervalField = [SBTextField standardField];
    intervalField.frame = NSMakeRect(0, y - 24, 320, 24);
    intervalField.placeholderString = @"间隔（分钟，间隔模式）";
    intervalField.stringValue = @"60";
    intervalField.tag = 102;
    [box addSubview:intervalField];
    y -= 32;

    SBTextField *timeField = [SBTextField standardField];
    timeField.frame = NSMakeRect(0, y - 24, 320, 24);
    timeField.placeholderString = @"时刻 HH:mm（每天/每周）";
    timeField.stringValue = @"09:00";
    timeField.tag = 103;
    [box addSubview:timeField];

    alert.accessoryView = box;
    [alert addButtonWithTitle:@"创建"];
    [alert addButtonWithTitle:@"取消"];
    if ([alert runModal] != NSAlertFirstButtonReturn) return nil;

    NSInteger idx = kindPopup.indexOfSelectedItem;
    NSString *kind = MeoTaskScheduleInterval;
    if (idx == 1) kind = MeoTaskScheduleDaily;
    else if (idx == 2) kind = MeoTaskScheduleWeekly;

    NSInteger mins = MAX(1, intervalField.stringValue.integerValue);
    NSString *tm = timeField.stringValue.length ? timeField.stringValue : @"09:00";
    NSArray *weekdays = @[ @2, @3, @4, @5, @6 ];
    return @{
        @"kind": kind,
        @"intervalMin": @(mins),
        @"times": @[ tm ],
        @"weekdays": weekdays,
    };
}

- (void)addReminderClicked:(id)sender {
    (void)sender;
    NSAlert *alert = [[NSAlert alloc] init];
    alert.messageText = @"新建提醒";
    alert.informativeText = @"到点后通过系统通知与侧栏提示送达（应用在运行时最可靠）。";

    NSView *box = [[NSView alloc] initWithFrame:NSMakeRect(0, 0, 300, 88)];
    SBTextField *titleField = [SBTextField standardField];
    titleField.frame = NSMakeRect(0, 56, 300, 28);
    titleField.placeholderString = @"标题";
    titleField.stringValue = @"提醒";

    SBTextField *bodyField = [SBTextField standardField];
    bodyField.frame = NSMakeRect(0, 28, 300, 28);
    bodyField.placeholderString = @"内容（可选）";

    NSDatePicker *picker = [[NSDatePicker alloc] initWithFrame:NSMakeRect(0, 0, 300, 24)];
    picker.datePickerStyle = NSDatePickerStyleTextFieldAndStepper;
    picker.datePickerElements = NSDatePickerElementFlagYearMonthDay | NSDatePickerElementFlagHourMinute;
    picker.dateValue = [NSDate dateWithTimeIntervalSinceNow:5 * 60];

    [box addSubview:titleField];
    [box addSubview:bodyField];
    [box addSubview:picker];
    alert.accessoryView = box;
    [alert addButtonWithTitle:@"创建"];
    [alert addButtonWithTitle:@"取消"];
    if ([alert runModal] != NSAlertFirstButtonReturn) return;

    MeoTask *task = [MeoTask reminderTaskWithTitle:titleField.stringValue
                                              body:bodyField.stringValue
                                            fireAt:picker.dateValue];
    task.channelIds = MeoTaskStore.sharedStore.defaultSuccessChannelIds;
    [self persistNewTask:task tipPrefix:@"已创建提醒"];
}

- (void)addRecurringReminderClicked:(id)sender {
    (void)sender;
    SBTextField *titleField = [SBTextField standardField];
    titleField.placeholderString = @"标题";
    titleField.stringValue = @"循环提醒";
    SBTextField *bodyField = [SBTextField standardField];
    bodyField.placeholderString = @"内容（可选）";
    NSView *top = [[NSView alloc] initWithFrame:NSMakeRect(0, 0, 320, 56)];
    titleField.frame = NSMakeRect(0, 28, 320, 24);
    bodyField.frame = NSMakeRect(0, 0, 320, 24);
    [top addSubview:titleField];
    [top addSubview:bodyField];

    NSDictionary *sched = [self promptScheduleFieldsWithTitle:@"新建循环提醒" extraTop:top extraHeight:64];
    if (!sched) return;

    MeoTask *task = [[MeoTask alloc] init];
    task.taskId = [NSString stringWithFormat:@"task_%@", NSUUID.UUID.UUIDString];
    task.title = titleField.stringValue.length ? titleField.stringValue : @"循环提醒";
    task.enabled = YES;
    task.type = MeoTaskTypeReminder;
    task.payload = @{ @"body": bodyField.stringValue ?: @"" };
    task.scheduleKind = sched[@"kind"];
    task.intervalSec = MAX(60, [sched[@"intervalMin"] integerValue] * 60);
    task.timesOfDay = sched[@"times"];
    task.weekdays = sched[@"weekdays"];
    task.activeHourStart = @"08:00";
    task.activeHourEnd = @"22:00";
    task.notifyOnSuccess = YES;
    task.notifyOnFailure = YES;
    task.channelIds = MeoTaskStore.sharedStore.defaultSuccessChannelIds;
    task.timeoutSec = 30;
    NSDate *now = [NSDate date];
    task.createdAt = now;
    task.updatedAt = now;
    task.nextRunAt = [task computeNextRunAfter:now];
    [self persistNewTask:task tipPrefix:@"已创建循环提醒"];
}

- (void)addScraperTaskClicked:(id)sender {
    (void)sender;
    NSArray<BrowserScraperRecipe *> *recipes = BrowserScraperRecipeStore.sharedStore.recipes;
    if (recipes.count == 0) {
        NSAlert *empty = [[NSAlert alloc] init];
        empty.messageText = @"没有可用爬虫策略";
        empty.informativeText = @"请先在爬虫侧栏保存一条策略，或从策略页点「加入计划任务」。";
        [empty runModal];
        return;
    }

    NSPopUpButton *recipePopup = [[NSPopUpButton alloc] initWithFrame:NSMakeRect(0, 0, 320, 24) pullsDown:NO];
    for (BrowserScraperRecipe *r in recipes) {
        [recipePopup addItemWithTitle:r.name.length ? r.name : r.recipeID];
        recipePopup.lastItem.representedObject = r.recipeID;
    }
    NSView *top = [[NSView alloc] initWithFrame:NSMakeRect(0, 0, 320, 28)];
    recipePopup.frame = NSMakeRect(0, 0, 320, 24);
    [top addSubview:recipePopup];

    NSDictionary *sched = [self promptScheduleFieldsWithTitle:@"新建爬虫任务" extraTop:top extraHeight:36];
    if (!sched) return;

    NSString *rid = recipePopup.selectedItem.representedObject;
    BrowserScraperRecipe *picked = [BrowserScraperRecipeStore.sharedStore recipeWithID:rid];
    MeoTask *task = [MeoTask scraperTaskWithRecipeId:rid
                                         recipeTitle:picked.name
                                        scheduleKind:sched[@"kind"]
                                         intervalMin:[sched[@"intervalMin"] integerValue]
                                          timesOfDay:sched[@"times"]
                                            weekdays:sched[@"weekdays"]];
    task.channelIds = MeoTaskStore.sharedStore.defaultSuccessChannelIds;
    [self persistNewTask:task tipPrefix:@"已创建爬虫任务"];
}

- (void)addSkillTaskClicked:(id)sender {
    (void)sender;
    NSArray<MeoSkill *> *skills = MeoSkillStore.sharedStore.allSkills;
    NSMutableArray<MeoSkill *> *enabled = [NSMutableArray array];
    for (MeoSkill *s in skills) {
        if (s.enabled) [enabled addObject:s];
    }
    if (enabled.count == 0) {
        NSAlert *empty = [[NSAlert alloc] init];
        empty.messageText = @"没有可用技能";
        [empty runModal];
        return;
    }
    NSPopUpButton *pop = [[NSPopUpButton alloc] initWithFrame:NSMakeRect(0, 0, 320, 24) pullsDown:NO];
    for (MeoSkill *s in enabled) {
        [pop addItemWithTitle:s.title.length ? s.title : s.skillId];
        pop.lastItem.representedObject = s.skillId;
    }
    NSView *top = [[NSView alloc] initWithFrame:NSMakeRect(0, 0, 320, 28)];
    pop.frame = NSMakeRect(0, 0, 320, 24);
    [top addSubview:pop];
    NSDictionary *sched = [self promptScheduleFieldsWithTitle:@"新建技能任务" extraTop:top extraHeight:36];
    if (!sched) return;
    NSString *sid = pop.selectedItem.representedObject;
    MeoSkill *picked = [MeoSkillStore.sharedStore skillWithId:sid];
    MeoTask *task = [MeoTask skillTaskWithSkillId:sid
                                       skillTitle:picked.title
                                         autoSend:YES
                                     scheduleKind:sched[@"kind"]
                                      intervalMin:[sched[@"intervalMin"] integerValue]
                                       timesOfDay:sched[@"times"]
                                         weekdays:sched[@"weekdays"]
                                           fireAt:nil];
    task.channelIds = MeoTaskStore.sharedStore.defaultSuccessChannelIds;
    [self persistNewTask:task tipPrefix:@"已创建技能任务"];
}

- (void)addRecipeTaskClicked:(id)sender {
    (void)sender;
    NSArray *recipes = AIPageContextRecipeStore.sharedStore.allRecipesSorted;
    if (recipes.count == 0) {
        NSAlert *empty = [[NSAlert alloc] init];
        empty.messageText = @"没有可用页面配方";
        [empty runModal];
        return;
    }
    NSPopUpButton *pop = [[NSPopUpButton alloc] initWithFrame:NSMakeRect(0, 0, 320, 24) pullsDown:NO];
    for (AIPageContextRecipe *r in recipes) {
        [pop addItemWithTitle:r.title.length ? r.title : r.recipeId];
        pop.lastItem.representedObject = r.recipeId;
    }
    NSView *top = [[NSView alloc] initWithFrame:NSMakeRect(0, 0, 320, 28)];
    pop.frame = NSMakeRect(0, 0, 320, 24);
    [top addSubview:pop];
    NSDictionary *sched = [self promptScheduleFieldsWithTitle:@"新建配方任务" extraTop:top extraHeight:36];
    if (!sched) return;
    NSString *rid = pop.selectedItem.representedObject;
    AIPageContextRecipe *picked = [AIPageContextRecipeStore.sharedStore recipeWithId:rid];
    MeoTask *task = [MeoTask recipeTaskWithRecipeId:rid
                                        recipeTitle:picked.title
                                           autoSend:picked.autoSend
                                       scheduleKind:sched[@"kind"]
                                        intervalMin:[sched[@"intervalMin"] integerValue]
                                         timesOfDay:sched[@"times"]
                                           weekdays:sched[@"weekdays"]
                                             fireAt:nil];
    task.channelIds = MeoTaskStore.sharedStore.defaultSuccessChannelIds;
    [self persistNewTask:task tipPrefix:@"已创建配方任务"];
}

- (void)addTabOpenClicked:(id)sender {
    (void)sender;
    NSAlert *alert = [[NSAlert alloc] init];
    alert.messageText = @"定时打开页面";
    alert.informativeText = @"到点后在本机浏览器新开标签。";
    NSView *box = [[NSView alloc] initWithFrame:NSMakeRect(0, 0, 300, 56)];
    SBTextField *urlField = [SBTextField standardField];
    urlField.frame = NSMakeRect(0, 28, 300, 24);
    urlField.placeholderString = @"https://…";
    NSDatePicker *picker = [[NSDatePicker alloc] initWithFrame:NSMakeRect(0, 0, 300, 24)];
    picker.datePickerStyle = NSDatePickerStyleTextFieldAndStepper;
    picker.datePickerElements = NSDatePickerElementFlagYearMonthDay | NSDatePickerElementFlagHourMinute;
    picker.dateValue = [NSDate dateWithTimeIntervalSinceNow:5 * 60];
    [box addSubview:urlField];
    [box addSubview:picker];
    alert.accessoryView = box;
    [alert addButtonWithTitle:@"创建"];
    [alert addButtonWithTitle:@"取消"];
    if ([alert runModal] != NSAlertFirstButtonReturn) return;
    MeoTask *task = [MeoTask tabOpenTaskWithURL:urlField.stringValue
                                          title:nil
                                     foreground:YES
                                         fireAt:picker.dateValue];
    task.channelIds = MeoTaskStore.sharedStore.defaultSuccessChannelIds;
    [self persistNewTask:task tipPrefix:@"已创建打开页面任务"];
}

- (void)persistNewTask:(MeoTask *)task tipPrefix:(NSString *)prefix {
    NSError *err = nil;
    if (![MeoTaskStore.sharedStore saveTask:task error:&err]) {
        NSAlert *fail = [[NSAlert alloc] init];
        fail.messageText = @"创建失败";
        fail.informativeText = err.localizedDescription ?: @"";
        [fail runModal];
        return;
    }
    [MeoTaskNotifier.sharedNotifier requestMacOSAuthorizationIfNeeded];
    if (self.onStatusTip) {
        self.onStatusTip([NSString stringWithFormat:@"%@「%@」", prefix, task.title]);
    }
}

#pragma mark - Actions

- (void)toggleEnabled:(NSButton *)sender {
    NSString *tid = sender.identifier;
    if (!tid.length) return;
    [MeoTaskStore.sharedStore setEnabled:(sender.state == NSControlStateValueOn) forTaskId:tid];
}

- (void)runClicked:(NSButton *)sender {
    NSString *tid = sender.identifier;
    if (!tid.length) return;
    [self.runningIds addObject:tid];
    [self reload];
    __weak typeof(self) weakSelf = self;
    [MeoTaskRunner.sharedRunner runTaskId:tid manual:YES completion:^(BOOL ok, NSError *error) {
        [weakSelf.runningIds removeObject:tid];
        if (!ok && error && weakSelf.onStatusTip) {
            weakSelf.onStatusTip(error.localizedDescription);
        } else if (ok && weakSelf.onStatusTip) {
            weakSelf.onStatusTip(@"任务已执行");
        }
        [weakSelf reload];
    }];
}

- (void)moreClicked:(NSButton *)sender {
    NSString *tid = sender.identifier;
    if (!tid.length) return;
    MeoTask *t = [MeoTaskStore.sharedStore taskWithId:tid];
    if (!t) return;

    NSMenu *menu = [[NSMenu alloc] initWithTitle:@"任务"];
    menu.autoenablesItems = NO;
    NSMenuItem *del = [[NSMenuItem alloc] initWithTitle:@"删除"
                                                  action:@selector(deleteFromMenu:)
                                           keyEquivalent:@""];
    del.target = self;
    del.representedObject = tid;
    [menu addItem:del];
    [menu popUpMenuPositioningItem:nil atLocation:NSMakePoint(NSMidX(sender.bounds), 0) inView:sender];
}

- (void)deleteFromMenu:(NSMenuItem *)item {
    NSString *tid = item.representedObject;
    if (![tid isKindOfClass:[NSString class]]) return;
    MeoTask *t = [MeoTaskStore.sharedStore taskWithId:tid];
    NSAlert *alert = [[NSAlert alloc] init];
    alert.alertStyle = NSAlertStyleWarning;
    alert.messageText = @"删除此任务？";
    alert.informativeText = t.title ?: tid;
    [alert addButtonWithTitle:@"删除"];
    [alert addButtonWithTitle:@"取消"];
    if ([alert runModal] != NSAlertFirstButtonReturn) return;
    [MeoTaskStore.sharedStore deleteTaskId:tid error:nil];
}

@end
