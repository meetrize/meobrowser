#import "BrowserProxySettingsViewController.h"
#import "BrowserProxyStore.h"
#import "BrowserProxyController.h"
#import "BrowserProxyPreferences.h"
#import "BrowserSystemProxyApplier.h"
#import "BrowserProxyKeychain.h"
#import "SBTextField.h"
#import "SBSecureTextField.h"
#import <UniformTypeIdentifiers/UniformTypeIdentifiers.h>

@interface BrowserProxySettingsViewController () <NSTableViewDataSource, NSTableViewDelegate, NSTextFieldDelegate>
@property (nonatomic, strong) NSTextField *statusLabel;
@property (nonatomic, strong) NSTableView *tableView;
@property (nonatomic, strong) NSPopUpButton *modePopUp;
@property (nonatomic, strong) SBTextField *nameField;
@property (nonatomic, strong) SBTextField *httpHostField;
@property (nonatomic, strong) SBTextField *httpPortField;
@property (nonatomic, strong) SBTextField *socksHostField;
@property (nonatomic, strong) SBTextField *socksPortField;
@property (nonatomic, strong) SBTextField *pacURLField;
@property (nonatomic, strong) SBTextField *bypassField;
@property (nonatomic, strong) SBTextField *httpUserField;
@property (nonatomic, strong) SBSecureTextField *httpPassField;
@property (nonatomic, strong) NSButton *syncHTTPSCheckbox;
@property (nonatomic, strong) NSButton *httpAuthCheckbox;
@property (nonatomic, strong) NSButton *socksEnableCheckbox;
@property (nonatomic, strong) NSButton *httpEnableCheckbox;
@property (nonatomic, strong) NSButton *restoreOnQuitCheckbox;
@property (nonatomic, strong) NSPopUpButton *servicePopUp;
@property (nonatomic, strong) NSSwitch *enableSwitch;
@property (nonatomic, strong) NSTextField *enableCaption;
@property (nonatomic, strong) NSButton *setDefaultButton;
@property (nonatomic, copy) NSArray<BrowserProxyProfile *> *rows;
@property (nonatomic, strong, nullable) BrowserProxyProfile *editing;
@property (nonatomic, assign) BOOL reloadingFromStore;
@property (nonatomic, assign) BOOL selectingProfile;
@property (nonatomic, assign) BOOL updatingSwitch;
@end

@implementation BrowserProxySettingsViewController

- (void)loadView {
    NSView *root = [[NSView alloc] initWithFrame:NSMakeRect(0, 0, 500, 560)];
    root.translatesAutoresizingMaskIntoConstraints = NO;
    self.view = root;

    self.statusLabel = [NSTextField wrappingLabelWithString:@"—"];
    self.statusLabel.font = [NSFont systemFontOfSize:11];
    self.statusLabel.textColor = [NSColor secondaryLabelColor];
    self.statusLabel.translatesAutoresizingMaskIntoConstraints = NO;
    self.statusLabel.preferredMaxLayoutWidth = 460;

    NSScrollView *scroll = [[NSScrollView alloc] initWithFrame:NSZeroRect];
    scroll.translatesAutoresizingMaskIntoConstraints = NO;
    scroll.hasVerticalScroller = YES;
    scroll.borderType = NSBezelBorder;
    self.tableView = [[NSTableView alloc] initWithFrame:NSZeroRect];
    NSTableColumn *col = [[NSTableColumn alloc] initWithIdentifier:@"name"];
    col.title = @"档案";
    col.width = 440;
    [self.tableView addTableColumn:col];
    self.tableView.headerView = nil;
    self.tableView.rowHeight = 28;
    self.tableView.dataSource = self;
    self.tableView.delegate = self;
    scroll.documentView = self.tableView;

    NSButton *addBtn = [NSButton buttonWithTitle:@"新建" target:self action:@selector(addClicked:)];
    NSButton *dupBtn = [NSButton buttonWithTitle:@"复制" target:self action:@selector(dupClicked:)];
    NSButton *delBtn = [NSButton buttonWithTitle:@"删除" target:self action:@selector(deleteClicked:)];
    NSButton *importBtn = [NSButton buttonWithTitle:@"导入…" target:self action:@selector(importClicked:)];
    NSButton *exportBtn = [NSButton buttonWithTitle:@"导出…" target:self action:@selector(exportClicked:)];
    NSButton *pasteBtn = [NSButton buttonWithTitle:@"从剪贴板" target:self action:@selector(pasteClicked:)];
    for (NSButton *b in @[addBtn, dupBtn, delBtn, importBtn, exportBtn, pasteBtn]) {
        b.bezelStyle = NSBezelStyleRounded;
        b.controlSize = NSControlSizeSmall;
    }
    NSStackView *toolbar = [NSStackView stackViewWithViews:@[addBtn, dupBtn, delBtn, importBtn, exportBtn, pasteBtn]];
    toolbar.orientation = NSUserInterfaceLayoutOrientationHorizontal;
    toolbar.spacing = 6;
    toolbar.translatesAutoresizingMaskIntoConstraints = NO;

    self.nameField = [SBTextField standardField];
    self.nameField.placeholderString = @"档案名称";
    self.nameField.delegate = self;

    self.modePopUp = [[NSPopUpButton alloc] initWithFrame:NSZeroRect pullsDown:NO];
    [self.modePopUp addItemWithTitle:@"手动代理"];
    self.modePopUp.lastItem.tag = BrowserProxyProfileModeManual;
    [self.modePopUp addItemWithTitle:@"PAC URL"];
    self.modePopUp.lastItem.tag = BrowserProxyProfileModePACURL;
    self.modePopUp.target = self;
    self.modePopUp.action = @selector(modeChanged:);

    self.httpEnableCheckbox = [NSButton checkboxWithTitle:@"HTTP" target:self action:@selector(fieldChanged:)];
    self.httpHostField = [SBTextField standardField];
    self.httpHostField.placeholderString = @"主机";
    self.httpPortField = [SBTextField standardField];
    self.httpPortField.placeholderString = @"端口";
    self.syncHTTPSCheckbox = [NSButton checkboxWithTitle:@"HTTPS 与 HTTP 相同" target:self action:@selector(fieldChanged:)];
    self.httpAuthCheckbox = [NSButton checkboxWithTitle:@"鉴权" target:self action:@selector(fieldChanged:)];
    self.httpUserField = [SBTextField standardField];
    self.httpUserField.placeholderString = @"用户名";
    self.httpPassField = [SBSecureTextField standardField];
    self.httpPassField.placeholderString = @"密码（存钥匙串）";

    self.socksEnableCheckbox = [NSButton checkboxWithTitle:@"SOCKS5" target:self action:@selector(fieldChanged:)];
    self.socksHostField = [SBTextField standardField];
    self.socksHostField.placeholderString = @"主机";
    self.socksPortField = [SBTextField standardField];
    self.socksPortField.placeholderString = @"端口";

    self.pacURLField = [SBTextField standardField];
    self.pacURLField.placeholderString = @"https://example.com/proxy.pac";

    self.bypassField = [SBTextField standardField];
    self.bypassField.placeholderString = @"旁路，逗号分隔";

    NSButton *fillBypass = [NSButton buttonWithTitle:@"填充常用内网"
                                              target:self
                                              action:@selector(fillBypassClicked:)];
    fillBypass.bezelStyle = NSBezelStyleRounded;
    fillBypass.controlSize = NSControlSizeSmall;

    NSButton *saveBtn = [NSButton buttonWithTitle:@"保存档案" target:self action:@selector(saveClicked:)];
    saveBtn.bezelStyle = NSBezelStyleRounded;
    self.setDefaultButton = [NSButton buttonWithTitle:@"设为默认"
                                               target:self
                                               action:@selector(setDefaultClicked:)];
    self.setDefaultButton.bezelStyle = NSBezelStyleRounded;
    NSButton *openSys = [NSButton buttonWithTitle:@"打开系统网络设置…"
                                           target:self
                                           action:@selector(openSystemClicked:)];
    openSys.bezelStyle = NSBezelStyleRounded;

    self.enableCaption = [NSTextField labelWithString:@"启用系统代理（默认档案）"];
    self.enableCaption.font = [NSFont systemFontOfSize:12];
    self.enableSwitch = [[NSSwitch alloc] initWithFrame:NSZeroRect];
    self.enableSwitch.target = self;
    self.enableSwitch.action = @selector(enableSwitchChanged:);
    NSStackView *enableRow = [NSStackView stackViewWithViews:@[self.enableCaption, self.enableSwitch]];
    enableRow.orientation = NSUserInterfaceLayoutOrientationHorizontal;
    enableRow.spacing = 10;
    enableRow.alignment = NSLayoutAttributeCenterY;
    enableRow.translatesAutoresizingMaskIntoConstraints = NO;

    self.restoreOnQuitCheckbox = [NSButton checkboxWithTitle:@"退出 MeoBrowser 时恢复系统代理"
                                                      target:self
                                                      action:@selector(restoreOnQuitChanged:)];
    self.servicePopUp = [[NSPopUpButton alloc] initWithFrame:NSZeroRect pullsDown:NO];
    self.servicePopUp.target = self;
    self.servicePopUp.action = @selector(serviceChanged:);

    NSGridView *grid = [NSGridView gridViewWithViews:@[
        @[[NSTextField labelWithString:@"名称"], self.nameField],
        @[[NSTextField labelWithString:@"模式"], self.modePopUp],
        @[self.httpEnableCheckbox, [self rowOf:@[self.httpHostField, self.httpPortField]]],
        @[self.syncHTTPSCheckbox, self.httpAuthCheckbox],
        @[[NSTextField labelWithString:@"账号"], [self rowOf:@[self.httpUserField, self.httpPassField]]],
        @[self.socksEnableCheckbox, [self rowOf:@[self.socksHostField, self.socksPortField]]],
        @[[NSTextField labelWithString:@"PAC"], self.pacURLField],
        @[[NSTextField labelWithString:@"旁路"], [self rowOf:@[self.bypassField, fillBypass]]],
        @[[NSTextField labelWithString:@"网卡"], self.servicePopUp],
    ]];
    grid.columnSpacing = 10;
    grid.rowSpacing = 6;
    grid.translatesAutoresizingMaskIntoConstraints = NO;
    [grid columnAtIndex:1].xPlacement = NSGridCellPlacementFill;

    NSStackView *actionRow = [NSStackView stackViewWithViews:@[saveBtn, self.setDefaultButton, openSys]];
    actionRow.orientation = NSUserInterfaceLayoutOrientationHorizontal;
    actionRow.spacing = 8;
    actionRow.translatesAutoresizingMaskIntoConstraints = NO;

    NSTextField *hint = [NSTextField wrappingLabelWithString:
        @"列表中带「默认」的档案由上方开关控制：打开=写入本机系统代理，关闭=取消。"
        @"首次开启需管理员授权，之后本会话内复用授权。代理密码仅存钥匙串。"];
    hint.font = [NSFont systemFontOfSize:11];
    hint.textColor = [NSColor secondaryLabelColor];
    hint.preferredMaxLayoutWidth = 460;
    hint.translatesAutoresizingMaskIntoConstraints = NO;

    NSStackView *stack = [NSStackView stackViewWithViews:@[
        self.statusLabel, enableRow, scroll, toolbar, grid, actionRow, self.restoreOnQuitCheckbox, hint
    ]];
    stack.orientation = NSUserInterfaceLayoutOrientationVertical;
    stack.alignment = NSLayoutAttributeLeading;
    stack.spacing = 10;
    stack.translatesAutoresizingMaskIntoConstraints = NO;
    [root addSubview:stack];

    [NSLayoutConstraint activateConstraints:@[
        [stack.topAnchor constraintEqualToAnchor:root.topAnchor constant:16],
        [stack.leadingAnchor constraintEqualToAnchor:root.leadingAnchor constant:16],
        [stack.trailingAnchor constraintEqualToAnchor:root.trailingAnchor constant:-16],
        [stack.bottomAnchor constraintLessThanOrEqualToAnchor:root.bottomAnchor constant:-16],
        [scroll.widthAnchor constraintEqualToAnchor:stack.widthAnchor],
        [scroll.heightAnchor constraintEqualToConstant:110],
        [grid.widthAnchor constraintEqualToAnchor:stack.widthAnchor],
        [hint.widthAnchor constraintEqualToAnchor:stack.widthAnchor],
        [self.statusLabel.widthAnchor constraintEqualToAnchor:stack.widthAnchor],
        [self.httpHostField.widthAnchor constraintGreaterThanOrEqualToConstant:160],
        [self.httpPortField.widthAnchor constraintEqualToConstant:64],
        [self.socksHostField.widthAnchor constraintGreaterThanOrEqualToConstant:160],
        [self.socksPortField.widthAnchor constraintEqualToConstant:64],
        [root.widthAnchor constraintGreaterThanOrEqualToConstant:480],
    ]];

    [[NSNotificationCenter defaultCenter] addObserver:self
                                             selector:@selector(proxyChanged:)
                                                 name:MeoBrowserProxyDidChangeNotification
                                               object:nil];
}

- (NSView *)rowOf:(NSArray<NSView *> *)views {
    NSStackView *row = [NSStackView stackViewWithViews:views];
    row.orientation = NSUserInterfaceLayoutOrientationHorizontal;
    row.spacing = 8;
    return row;
}

- (void)viewDidLoad {
    [super viewDidLoad];
    [self reloadFromStore];
}

- (void)dealloc {
    [[NSNotificationCenter defaultCenter] removeObserver:self];
}

- (void)proxyChanged:(NSNotification *)n {
    (void)n;
    // 只刷状态文案/开关，禁止再调 refreshStatus，否则会与通知形成死循环卡死。
    BrowserProxyController *ctl = [BrowserProxyController sharedController];
    self.statusLabel.stringValue = ctl.statusSummary ?: @"—";
    self.updatingSwitch = YES;
    self.enableSwitch.state = ctl.isSystemProxyEnabled ? NSControlStateValueOn : NSControlStateValueOff;
    self.updatingSwitch = NO;
    [self.tableView reloadData];
}

- (void)reloadFromStore {
    if (self.reloadingFromStore) {
        return;
    }
    self.reloadingFromStore = YES;
    @try {
        self.rows = [BrowserProxyStore sharedStore].profiles;
        [[BrowserProxyController sharedController] refreshStatus];
        BrowserProxyController *ctl = [BrowserProxyController sharedController];
        self.statusLabel.stringValue = ctl.statusSummary;
        self.updatingSwitch = YES;
        self.enableSwitch.state = ctl.isSystemProxyEnabled ? NSControlStateValueOn : NSControlStateValueOff;
        self.updatingSwitch = NO;
        self.restoreOnQuitCheckbox.state = [BrowserProxyPreferences sharedPreferences].restoreSystemProxyOnQuit
            ? NSControlStateValueOn : NSControlStateValueOff;

        NSString *selectedService = [BrowserProxyPreferences sharedPreferences].networkServiceName ?: @"";
        [self.servicePopUp removeAllItems];
        [self.servicePopUp addItemWithTitle:@"自动（优先 Wi‑Fi）"];
        self.servicePopUp.lastItem.representedObject = @"";
        for (NSString *name in [BrowserSystemProxyApplier availableNetworkServiceNames]) {
            [self.servicePopUp addItemWithTitle:name];
            self.servicePopUp.lastItem.representedObject = name;
        }
        for (NSMenuItem *item in self.servicePopUp.itemArray) {
            if ([item.representedObject isEqual:selectedService]) {
                [self.servicePopUp selectItem:item];
                break;
            }
        }

        [self.tableView reloadData];
        if (!self.editing && self.rows.count > 0) {
            [self selectProfile:self.rows.firstObject];
        } else if (self.editing) {
            BrowserProxyProfile *fresh = [[BrowserProxyStore sharedStore] profileWithID:self.editing.profileID];
            if (fresh) {
                [self selectProfile:fresh];
            }
        }
    } @finally {
        self.reloadingFromStore = NO;
    }
}

- (void)selectProfile:(BrowserProxyProfile *)profile {
    if (!profile || self.selectingProfile) {
        return;
    }
    self.selectingProfile = YES;
    @try {
        self.editing = [profile copy];
        self.nameField.stringValue = profile.name ?: @"";
        [self.modePopUp selectItemWithTag:profile.mode];
        self.httpEnableCheckbox.state = profile.http.enabled ? NSControlStateValueOn : NSControlStateValueOff;
        self.httpHostField.stringValue = profile.http.host ?: @"";
        self.httpPortField.stringValue = profile.http.port > 0 ? [NSString stringWithFormat:@"%ld", (long)profile.http.port] : @"";
        self.syncHTTPSCheckbox.state = profile.syncHTTPToHTTPS ? NSControlStateValueOn : NSControlStateValueOff;
        self.httpAuthCheckbox.state = profile.http.authEnabled ? NSControlStateValueOn : NSControlStateValueOff;
        self.httpUserField.stringValue = profile.http.username ?: @"";
        NSString *savedPass = [BrowserProxyKeychain passwordForProfileID:profile.profileID kind:@"http"];
        self.httpPassField.stringValue = savedPass ?: @"";
        self.socksEnableCheckbox.state = profile.socks.enabled ? NSControlStateValueOn : NSControlStateValueOff;
        self.socksHostField.stringValue = profile.socks.host ?: @"";
        self.socksPortField.stringValue = profile.socks.port > 0 ? [NSString stringWithFormat:@"%ld", (long)profile.socks.port] : @"";
        self.pacURLField.stringValue = profile.pacURL ?: @"";
        self.bypassField.stringValue = [profile.bypass componentsJoinedByString:@", "] ?: @"";
        [self updateModeEnabled];

        NSInteger idx = [self.rows indexOfObjectPassingTest:^BOOL(BrowserProxyProfile *obj, NSUInteger i, BOOL *stop) {
            (void)i; (void)stop;
            return [obj.profileID isEqualToString:profile.profileID];
        }];
        if (idx != NSNotFound && self.tableView.selectedRow != idx) {
            [self.tableView selectRowIndexes:[NSIndexSet indexSetWithIndex:idx] byExtendingSelection:NO];
        }
    } @finally {
        self.selectingProfile = NO;
    }
}

- (void)updateModeEnabled {
    BOOL pac = self.modePopUp.selectedItem.tag == BrowserProxyProfileModePACURL;
    self.pacURLField.enabled = pac;
    self.httpEnableCheckbox.enabled = !pac;
    self.httpHostField.enabled = !pac;
    self.httpPortField.enabled = !pac;
    self.socksEnableCheckbox.enabled = !pac;
    self.socksHostField.enabled = !pac;
    self.socksPortField.enabled = !pac;
}

- (BrowserProxyProfile *)profileFromFields {
    BrowserProxyProfile *p = self.editing ?: [BrowserProxyProfile profileWithDictionary:@{}];
    if (!self.editing) {
        self.editing = p;
    }
    p.name = self.nameField.stringValue;
    p.mode = (BrowserProxyProfileMode)self.modePopUp.selectedItem.tag;
    p.http.enabled = self.httpEnableCheckbox.state == NSControlStateValueOn;
    p.http.host = self.httpHostField.stringValue;
    p.http.port = self.httpPortField.stringValue.integerValue;
    p.syncHTTPToHTTPS = self.syncHTTPSCheckbox.state == NSControlStateValueOn;
    p.http.authEnabled = self.httpAuthCheckbox.state == NSControlStateValueOn;
    p.http.username = self.httpUserField.stringValue;
    p.http.passwordTransient = self.httpPassField.stringValue;
    if (p.syncHTTPToHTTPS) {
        p.https = [p.http copy];
    }
    p.socks.enabled = self.socksEnableCheckbox.state == NSControlStateValueOn;
    p.socks.host = self.socksHostField.stringValue;
    p.socks.port = self.socksPortField.stringValue.integerValue;
    p.pacURL = self.pacURLField.stringValue;
    NSMutableArray *bypass = [NSMutableArray array];
    for (NSString *part in [self.bypassField.stringValue componentsSeparatedByString:@","]) {
        NSString *t = [part stringByTrimmingCharactersInSet:NSCharacterSet.whitespaceAndNewlineCharacterSet];
        if (t.length) {
            [bypass addObject:t];
        }
    }
    p.bypass = bypass;
    return p;
}

#pragma mark - Actions

- (void)modeChanged:(id)sender { (void)sender; [self updateModeEnabled]; }
- (void)fieldChanged:(id)sender { (void)sender; }

- (void)restoreOnQuitChanged:(id)sender {
    (void)sender;
    [BrowserProxyPreferences sharedPreferences].restoreSystemProxyOnQuit =
        self.restoreOnQuitCheckbox.state == NSControlStateValueOn;
}

- (void)serviceChanged:(id)sender {
    (void)sender;
    NSString *name = self.servicePopUp.selectedItem.representedObject ?: @"";
    [BrowserProxyPreferences sharedPreferences].networkServiceName = name;
}

- (void)fillBypassClicked:(id)sender {
    (void)sender;
    self.bypassField.stringValue = [[BrowserProxyProfile defaultBypassList] componentsJoinedByString:@", "];
}

- (void)addClicked:(id)sender {
    (void)sender;
    BrowserProxyProfile *p = [BrowserProxyProfile profileWithDictionary:@{}];
    p.name = @"新代理";
    p.http.enabled = YES;
    p.http.host = @"127.0.0.1";
    p.http.port = 7890;
    p.https = [p.http copy];
    [[BrowserProxyStore sharedStore] upsertProfile:p];
    [self reloadFromStore];
    [self selectProfile:p];
}

- (void)dupClicked:(id)sender {
    (void)sender;
    if (!self.editing) return;
    BrowserProxyProfile *p = [self.editing copy];
    p.profileID = [[NSUUID UUID] UUIDString];
    p.name = [NSString stringWithFormat:@"%@ 副本", self.editing.name];
    p.createdAt = [NSDate date].timeIntervalSince1970;
    [[BrowserProxyStore sharedStore] upsertProfile:p];
    [self reloadFromStore];
    [self selectProfile:p];
}

- (void)deleteClicked:(id)sender {
    (void)sender;
    if (!self.editing) return;
    [[BrowserProxyStore sharedStore] deleteProfileWithID:self.editing.profileID];
    self.editing = nil;
    [self reloadFromStore];
}

- (void)saveClicked:(id)sender {
    (void)sender;
    BrowserProxyProfile *p = [self profileFromFields];
    NSError *error = nil;
    if (![p isValid:&error]) {
        NSAlert *a = [[NSAlert alloc] init];
        a.messageText = @"无法保存";
        a.informativeText = error.localizedDescription;
        [a runModal];
        return;
    }
    [[BrowserProxyStore sharedStore] upsertProfile:p];
    self.editing = p;
    [self reloadFromStore];
}

- (void)setDefaultClicked:(id)sender {
    (void)sender;
    [self saveClicked:nil];
    BrowserProxyProfile *p = self.editing;
    if (!p) return;
    [[BrowserProxyController sharedController] setDefaultProfileID:p.profileID completion:^(BOOL ok, NSError *error) {
        if (!ok) {
            NSAlert *a = [[NSAlert alloc] init];
            a.messageText = @"设为默认失败";
            a.informativeText = error.localizedDescription ?: @"";
            [a runModal];
        }
        [self reloadFromStore];
    }];
}

- (void)enableSwitchChanged:(id)sender {
    (void)sender;
    if (self.updatingSwitch) {
        return;
    }
    BOOL on = self.enableSwitch.state == NSControlStateValueOn;
    if (on && self.editing) {
        // 打开前先把当前编辑档案存成默认
        [self saveClicked:nil];
        BrowserProxyStore *store = [BrowserProxyStore sharedStore];
        store.defaultProfileID = self.editing.profileID;
        [store save:nil];
    }
    self.enableSwitch.enabled = NO;
    [[BrowserProxyController sharedController] setSystemProxyEnabled:on completion:^(BOOL ok, NSError *error) {
        self.enableSwitch.enabled = YES;
        if (!ok) {
            self.updatingSwitch = YES;
            self.enableSwitch.state = on ? NSControlStateValueOff : NSControlStateValueOn;
            self.updatingSwitch = NO;
            NSAlert *a = [[NSAlert alloc] init];
            a.messageText = on ? @"开启失败" : @"关闭失败";
            a.informativeText = error.localizedDescription ?: @"";
            [a runModal];
        }
        [self reloadFromStore];
    }];
}

- (void)openSystemClicked:(id)sender {
    (void)sender;
    [BrowserSystemProxyApplier openSystemNetworkSettings];
}

- (void)exportClicked:(id)sender {
    (void)sender;
    NSSavePanel *panel = [NSSavePanel savePanel];
    panel.allowedContentTypes = @[UTTypeJSON];
    panel.nameFieldStringValue = @"meo-proxy-profiles.json";
    [panel beginWithCompletionHandler:^(NSModalResponse result) {
        if (result != NSModalResponseOK) return;
        NSError *error = nil;
        if (![[BrowserProxyStore sharedStore] exportProfilesToURL:panel.URL error:&error]) {
            NSAlert *a = [[NSAlert alloc] init];
            a.messageText = @"导出失败";
            a.informativeText = error.localizedDescription;
            [a runModal];
        }
    }];
}

- (void)importClicked:(id)sender {
    (void)sender;
    NSOpenPanel *panel = [NSOpenPanel openPanel];
    panel.allowedContentTypes = @[UTTypeJSON];
    panel.allowsMultipleSelection = NO;
    [panel beginWithCompletionHandler:^(NSModalResponse result) {
        if (result != NSModalResponseOK) return;
        NSError *error = nil;
        NSArray<BrowserProxyProfile *> *imported = [[BrowserProxyStore sharedStore] importProfilesFromURL:panel.URL error:&error];
        if (!imported) {
            NSAlert *a = [[NSAlert alloc] init];
            a.messageText = @"导入失败";
            a.informativeText = error.localizedDescription;
            [a runModal];
            return;
        }
        for (BrowserProxyProfile *p in imported) {
            [[BrowserProxyStore sharedStore] upsertProfile:p];
        }
        [self reloadFromStore];
    }];
}

- (void)pasteClicked:(id)sender {
    (void)sender;
    NSString *text = [[NSPasteboard generalPasteboard] stringForType:NSPasteboardTypeString] ?: @"";
    BrowserProxyProfile *draft = [BrowserProxyStore profileDraftFromClipboardString:text];
    if (!draft) {
        NSAlert *a = [[NSAlert alloc] init];
        a.messageText = @"无法识别";
        a.informativeText = @"剪贴板需类似 127.0.0.1:7890 或 socks5://127.0.0.1:7890";
        [a runModal];
        return;
    }
    [[BrowserProxyStore sharedStore] upsertProfile:draft];
    [self reloadFromStore];
    [self selectProfile:draft];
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
    NSTableCellView *cell = [tableView makeViewWithIdentifier:@"c" owner:self];
    if (!cell) {
        cell = [[NSTableCellView alloc] init];
        cell.identifier = @"c";
        NSTextField *tf = [NSTextField labelWithString:@""];
        tf.translatesAutoresizingMaskIntoConstraints = NO;
        [cell addSubview:tf];
        cell.textField = tf;
        [NSLayoutConstraint activateConstraints:@[
            [tf.leadingAnchor constraintEqualToAnchor:cell.leadingAnchor constant:4],
            [tf.trailingAnchor constraintEqualToAnchor:cell.trailingAnchor constant:-4],
            [tf.centerYAnchor constraintEqualToAnchor:cell.centerYAnchor],
        ]];
    }
    BrowserProxyProfile *p = self.rows[(NSUInteger)row];
    NSString *defaultID = [BrowserProxyStore sharedStore].defaultProfileID;
    BOOL isDefault = defaultID.length && [p.profileID isEqualToString:defaultID];
    BOOL on = [BrowserProxyController sharedController].isSystemProxyEnabled && isDefault;
    NSString *mark = isDefault ? (on ? @"★ " : @"☆ ") : @"○ ";
    NSString *badge = isDefault ? @"[默认] " : @"";
    cell.textField.stringValue = [NSString stringWithFormat:@"%@%@%@ — %@",
                                  mark, badge, p.name, [p summaryLine] ?: @""];
    cell.textField.font = isDefault ? [NSFont boldSystemFontOfSize:12] : [NSFont systemFontOfSize:12];
    return cell;
}

- (void)tableViewSelectionDidChange:(NSNotification *)notification {
    (void)notification;
    NSInteger row = self.tableView.selectedRow;
    if (row < 0 || row >= (NSInteger)self.rows.count) return;
    [self selectProfile:self.rows[(NSUInteger)row]];
}

@end
