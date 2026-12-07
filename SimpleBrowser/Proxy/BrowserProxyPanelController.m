#import "BrowserProxyPanelController.h"
#import "BrowserProxyController.h"
#import "BrowserProxyStore.h"
#import "BrowserProxyLatencyProbe.h"
#import "BrowserSystemProxyApplier.h"

@interface BrowserProxyPanelController () <NSTableViewDataSource, NSTableViewDelegate>
@property (nonatomic, strong) NSPopover *popover;
@property (nonatomic, strong) NSViewController *contentController;
@property (nonatomic, strong) NSTextField *statusLabel;
@property (nonatomic, strong) NSTextField *defaultLabel;
@property (nonatomic, strong) NSSwitch *enableSwitch;
@property (nonatomic, strong) NSButton *probeButton;
@property (nonatomic, strong) NSTableView *tableView;
@property (nonatomic, strong) NSTextField *bypassLabel;
@property (nonatomic, copy) NSArray<BrowserProxyProfile *> *rows;
@property (nonatomic, strong) NSMutableDictionary<NSString *, NSNumber *> *latencyByID;
@property (nonatomic, assign) BOOL updatingSwitch;
@end

@implementation BrowserProxyPanelController

- (instancetype)init {
    self = [super init];
    if (self) {
        _latencyByID = [NSMutableDictionary dictionary];
        [self buildUI];
        [[NSNotificationCenter defaultCenter] addObserver:self
                                                 selector:@selector(proxyDidChange:)
                                                     name:MeoBrowserProxyDidChangeNotification
                                                   object:nil];
        [[NSNotificationCenter defaultCenter] addObserver:self
                                                 selector:@selector(storeDidChange:)
                                                     name:MeoBrowserProxyStoreDidChangeNotification
                                                   object:nil];
    }
    return self;
}

- (void)dealloc {
    [[NSNotificationCenter defaultCenter] removeObserver:self];
}

- (void)buildUI {
    NSView *root = [[NSView alloc] initWithFrame:NSMakeRect(0, 0, 360, 340)];
    root.translatesAutoresizingMaskIntoConstraints = NO;

    NSTextField *title = [NSTextField labelWithString:@"代理"];
    title.font = [NSFont boldSystemFontOfSize:13];
    title.translatesAutoresizingMaskIntoConstraints = NO;

    NSButton *manage = [NSButton buttonWithTitle:@"管理全部…" target:self action:@selector(manageClicked:)];
    manage.bezelStyle = NSBezelStyleRounded;
    manage.translatesAutoresizingMaskIntoConstraints = NO;
    manage.controlSize = NSControlSizeSmall;

    NSTextField *enableCaption = [NSTextField labelWithString:@"启用系统代理"];
    enableCaption.font = [NSFont systemFontOfSize:12];
    enableCaption.translatesAutoresizingMaskIntoConstraints = NO;

    self.enableSwitch = [[NSSwitch alloc] initWithFrame:NSZeroRect];
    self.enableSwitch.translatesAutoresizingMaskIntoConstraints = NO;
    self.enableSwitch.target = self;
    self.enableSwitch.action = @selector(enableSwitchChanged:);

    self.probeButton = [NSButton buttonWithTitle:@"测延迟"
                                          target:self
                                          action:@selector(probeClicked:)];
    self.probeButton.bezelStyle = NSBezelStyleRounded;
    self.probeButton.controlSize = NSControlSizeSmall;
    self.probeButton.translatesAutoresizingMaskIntoConstraints = NO;

    self.defaultLabel = [NSTextField wrappingLabelWithString:@"默认：—"];
    self.defaultLabel.font = [NSFont systemFontOfSize:11];
    self.defaultLabel.textColor = [NSColor secondaryLabelColor];
    self.defaultLabel.translatesAutoresizingMaskIntoConstraints = NO;
    self.defaultLabel.preferredMaxLayoutWidth = 330;

    self.statusLabel = [NSTextField wrappingLabelWithString:@"—"];
    self.statusLabel.font = [NSFont systemFontOfSize:11];
    self.statusLabel.textColor = [NSColor secondaryLabelColor];
    self.statusLabel.translatesAutoresizingMaskIntoConstraints = NO;
    self.statusLabel.preferredMaxLayoutWidth = 330;

    NSScrollView *scroll = [[NSScrollView alloc] initWithFrame:NSZeroRect];
    scroll.translatesAutoresizingMaskIntoConstraints = NO;
    scroll.hasVerticalScroller = YES;
    scroll.borderType = NSBezelBorder;
    scroll.drawsBackground = YES;

    self.tableView = [[NSTableView alloc] initWithFrame:NSZeroRect];
    NSTableColumn *col = [[NSTableColumn alloc] initWithIdentifier:@"profile"];
    col.title = @"档案";
    col.width = 320;
    [self.tableView addTableColumn:col];
    self.tableView.headerView = nil;
    self.tableView.rowHeight = 36;
    self.tableView.allowsEmptySelection = YES;
    self.tableView.dataSource = self;
    self.tableView.delegate = self;
    self.tableView.target = self;
    self.tableView.action = @selector(tableClicked:);
    scroll.documentView = self.tableView;

    self.bypassLabel = [NSTextField wrappingLabelWithString:@""];
    self.bypassLabel.font = [NSFont systemFontOfSize:10];
    self.bypassLabel.textColor = [NSColor tertiaryLabelColor];
    self.bypassLabel.translatesAutoresizingMaskIntoConstraints = NO;
    self.bypassLabel.preferredMaxLayoutWidth = 330;

    NSTextField *hint = [NSTextField wrappingLabelWithString:
                         @"点选设为默认；开关只控制本机「系统代理」。若路由器/旁路由本身在翻墙，关掉开关仍可能上外网。"];
    hint.font = [NSFont systemFontOfSize:10];
    hint.textColor = [NSColor secondaryLabelColor];
    hint.translatesAutoresizingMaskIntoConstraints = NO;
    hint.preferredMaxLayoutWidth = 330;

    [root addSubview:title];
    [root addSubview:manage];
    [root addSubview:enableCaption];
    [root addSubview:self.enableSwitch];
    [root addSubview:self.probeButton];
    [root addSubview:self.defaultLabel];
    [root addSubview:self.statusLabel];
    [root addSubview:scroll];
    [root addSubview:self.bypassLabel];
    [root addSubview:hint];

    [NSLayoutConstraint activateConstraints:@[
        [title.topAnchor constraintEqualToAnchor:root.topAnchor constant:12],
        [title.leadingAnchor constraintEqualToAnchor:root.leadingAnchor constant:12],
        [manage.centerYAnchor constraintEqualToAnchor:title.centerYAnchor],
        [manage.trailingAnchor constraintEqualToAnchor:root.trailingAnchor constant:-12],

        [enableCaption.topAnchor constraintEqualToAnchor:title.bottomAnchor constant:12],
        [enableCaption.leadingAnchor constraintEqualToAnchor:root.leadingAnchor constant:12],
        [self.enableSwitch.centerYAnchor constraintEqualToAnchor:enableCaption.centerYAnchor],
        [self.enableSwitch.leadingAnchor constraintEqualToAnchor:enableCaption.trailingAnchor constant:10],
        [self.probeButton.centerYAnchor constraintEqualToAnchor:enableCaption.centerYAnchor],
        [self.probeButton.trailingAnchor constraintEqualToAnchor:root.trailingAnchor constant:-12],

        [self.defaultLabel.topAnchor constraintEqualToAnchor:enableCaption.bottomAnchor constant:8],
        [self.defaultLabel.leadingAnchor constraintEqualToAnchor:root.leadingAnchor constant:12],
        [self.defaultLabel.trailingAnchor constraintEqualToAnchor:root.trailingAnchor constant:-12],

        [self.statusLabel.topAnchor constraintEqualToAnchor:self.defaultLabel.bottomAnchor constant:2],
        [self.statusLabel.leadingAnchor constraintEqualToAnchor:root.leadingAnchor constant:12],
        [self.statusLabel.trailingAnchor constraintEqualToAnchor:root.trailingAnchor constant:-12],

        [scroll.topAnchor constraintEqualToAnchor:self.statusLabel.bottomAnchor constant:10],
        [scroll.leadingAnchor constraintEqualToAnchor:root.leadingAnchor constant:12],
        [scroll.trailingAnchor constraintEqualToAnchor:root.trailingAnchor constant:-12],
        [scroll.heightAnchor constraintEqualToConstant:150],

        [self.bypassLabel.topAnchor constraintEqualToAnchor:scroll.bottomAnchor constant:8],
        [self.bypassLabel.leadingAnchor constraintEqualToAnchor:root.leadingAnchor constant:12],
        [self.bypassLabel.trailingAnchor constraintEqualToAnchor:root.trailingAnchor constant:-12],

        [hint.topAnchor constraintEqualToAnchor:self.bypassLabel.bottomAnchor constant:6],
        [hint.leadingAnchor constraintEqualToAnchor:root.leadingAnchor constant:12],
        [hint.trailingAnchor constraintEqualToAnchor:root.trailingAnchor constant:-12],
        [hint.bottomAnchor constraintEqualToAnchor:root.bottomAnchor constant:-12],

        [root.widthAnchor constraintEqualToConstant:360],
    ]];

    self.contentController = [[NSViewController alloc] init];
    self.contentController.view = root;

    self.popover = [[NSPopover alloc] init];
    self.popover.contentViewController = self.contentController;
    self.popover.behavior = NSPopoverBehaviorTransient;
    self.popover.animates = YES;
}

- (void)reloadData {
    [self reloadDataRefreshingStatus:YES];
}

- (void)reloadDataRefreshingStatus:(BOOL)shouldRefresh {
    self.rows = [BrowserProxyStore sharedStore].profiles;
    if (shouldRefresh) {
        [[BrowserProxyController sharedController] refreshStatus];
    }
    BrowserProxyController *ctl = [BrowserProxyController sharedController];
    BrowserProxyProfile *def = [ctl defaultProfile];
    self.defaultLabel.stringValue = def
        ? [NSString stringWithFormat:@"默认：%@ · %@", def.name, [def summaryLine] ?: @""]
        : @"默认：未选择";
    self.statusLabel.stringValue = ctl.statusSummary ?: @"—";

    self.updatingSwitch = YES;
    self.enableSwitch.state = ctl.isSystemProxyEnabled ? NSControlStateValueOn : NSControlStateValueOff;
    self.updatingSwitch = NO;
    self.enableSwitch.enabled = (def != nil);

    BrowserProxyProfile *active = def;
    if (active.bypass.count) {
        NSArray *show = active.bypass.count > 6
            ? [active.bypass subarrayWithRange:NSMakeRange(0, 6)]
            : active.bypass;
        NSString *more = active.bypass.count > 6 ? @"…" : @"";
        self.bypassLabel.stringValue = [NSString stringWithFormat:@"旁路：%@%@",
                                        [show componentsJoinedByString:@", "], more];
    } else {
        self.bypassLabel.stringValue = @"旁路：localhost, *.local, 内网段（见设置）";
    }
    [self.tableView reloadData];
}

- (BOOL)isVisible {
    return self.popover.isShown;
}

- (void)toggleRelativeToView:(NSView *)view {
    if (self.popover.isShown) {
        [self dismiss];
        return;
    }
    [self reloadData];
    [self.popover showRelativeToRect:view.bounds ofView:view preferredEdge:NSRectEdgeMaxY];
}

- (void)dismiss {
    [self.popover performClose:nil];
}

- (void)proxyDidChange:(NSNotification *)note {
    (void)note;
    if (self.popover.isShown) {
        [self reloadDataRefreshingStatus:NO];
    }
    if ([self.delegate respondsToSelector:@selector(proxyPanelDidChangeState)]) {
        [self.delegate proxyPanelDidChangeState];
    }
}

- (void)storeDidChange:(NSNotification *)note {
    (void)note;
    if (self.popover.isShown) {
        [self reloadDataRefreshingStatus:NO];
    }
}

- (void)manageClicked:(id)sender {
    (void)sender;
    [self dismiss];
    id<BrowserProxyPanelControllerDelegate> delegate = self.delegate;
    dispatch_async(dispatch_get_main_queue(), ^{
        [delegate proxyPanelDidRequestManageAll];
    });
}

- (void)enableSwitchChanged:(id)sender {
    (void)sender;
    if (self.updatingSwitch) {
        return;
    }
    BOOL on = self.enableSwitch.state == NSControlStateValueOn;
    self.enableSwitch.enabled = NO;
    [[BrowserProxyController sharedController] setSystemProxyEnabled:on completion:^(BOOL ok, NSError *error) {
        self.enableSwitch.enabled = YES;
        if (!ok) {
            self.updatingSwitch = YES;
            self.enableSwitch.state = on ? NSControlStateValueOff : NSControlStateValueOn;
            self.updatingSwitch = NO;
            NSAlert *alert = [[NSAlert alloc] init];
            alert.messageText = on ? @"开启代理失败" : @"关闭代理失败";
            alert.informativeText = error.localizedDescription ?: @"";
            [alert addButtonWithTitle:@"好"];
            if (on) {
                [alert addButtonWithTitle:@"打开系统网络设置…"];
            }
            if ([alert runModal] == NSAlertSecondButtonReturn) {
                [BrowserSystemProxyApplier openSystemNetworkSettings];
            }
        }
        [self reloadData];
    }];
}

- (void)probeClicked:(id)sender {
    (void)sender;
    self.probeButton.enabled = NO;
    dispatch_group_t group = dispatch_group_create();
    for (BrowserProxyProfile *p in self.rows) {
        dispatch_group_enter(group);
        [BrowserProxyLatencyProbe probeProfile:p completion:^(NSInteger ms, NSError *error) {
            (void)error;
            self.latencyByID[p.profileID] = (ms >= 0) ? @(ms) : @(-1);
            dispatch_group_leave(group);
        }];
    }
    dispatch_group_notify(group, dispatch_get_main_queue(), ^{
        self.probeButton.enabled = YES;
        [self.tableView reloadData];
    });
}

- (void)tableClicked:(id)sender {
    (void)sender;
    NSInteger row = self.tableView.clickedRow;
    if (row < 0 || row >= (NSInteger)self.rows.count) {
        return;
    }
    BrowserProxyProfile *profile = self.rows[(NSUInteger)row];
    // 点选 = 设为默认；若开关已开则自动应用到系统代理
    [[BrowserProxyController sharedController] setDefaultProfileID:profile.profileID
                                                        completion:^(BOOL ok, NSError *error) {
        if (!ok) {
            NSAlert *alert = [[NSAlert alloc] init];
            alert.messageText = @"切换默认档案失败";
            alert.informativeText = error.localizedDescription ?: @"";
            [alert runModal];
        }
        [self reloadData];
    }];
}

#pragma mark - Table

- (NSInteger)numberOfRowsInTableView:(NSTableView *)tableView {
    (void)tableView;
    return (NSInteger)self.rows.count;
}

- (NSView *)tableView:(NSTableView *)tableView
   viewForTableColumn:(NSTableColumn *)tableColumn
                  row:(NSInteger)row {
    (void)tableColumn;
    NSString *ident = @"ProxyRow";
    NSTableCellView *cell = [tableView makeViewWithIdentifier:ident owner:self];
    if (!cell) {
        cell = [[NSTableCellView alloc] initWithFrame:NSMakeRect(0, 0, 300, 36)];
        cell.identifier = ident;
        NSTextField *text = [NSTextField labelWithString:@""];
        text.translatesAutoresizingMaskIntoConstraints = NO;
        text.lineBreakMode = NSLineBreakByTruncatingTail;
        text.font = [NSFont systemFontOfSize:12];
        [cell addSubview:text];
        cell.textField = text;
        [NSLayoutConstraint activateConstraints:@[
            [text.leadingAnchor constraintEqualToAnchor:cell.leadingAnchor constant:6],
            [text.trailingAnchor constraintEqualToAnchor:cell.trailingAnchor constant:-6],
            [text.centerYAnchor constraintEqualToAnchor:cell.centerYAnchor],
        ]];
    }
    BrowserProxyProfile *p = self.rows[(NSUInteger)row];
    NSString *defaultID = [BrowserProxyStore sharedStore].defaultProfileID;
    BOOL isDefault = defaultID.length && [p.profileID isEqualToString:defaultID];
    BOOL enabled = [BrowserProxyController sharedController].isSystemProxyEnabled && isDefault;
    NSString *mark = isDefault ? (enabled ? @"★ " : @"☆ ") : @"○ ";
    NSString *badge = isDefault ? @"默认  " : @"";
    NSString *lat = @"";
    NSNumber *ms = self.latencyByID[p.profileID];
    if (ms) {
        lat = ms.integerValue >= 0
            ? [NSString stringWithFormat:@"  %ldms", (long)ms.integerValue]
            : @"  —";
    }
    cell.textField.stringValue = [NSString stringWithFormat:@"%@%@%@  %@%@",
                                  mark, badge, p.name, [p summaryLine] ?: @"", lat];
    cell.textField.font = isDefault
        ? [NSFont boldSystemFontOfSize:12]
        : [NSFont systemFontOfSize:12];
    return cell;
}

@end
