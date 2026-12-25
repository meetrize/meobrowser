#import "BrowserSettingsWindowController.h"
#import "BrowsingPreferences.h"
#import "BrowserKeyboardPreferences.h"
#import "BrowserWindowVisibilityHotkeyController.h"
#import "BrowserUserAgent.h"
#import "BrowserLocationPreferences.h"
#import "BrowserLocationService.h"
#import "BrowserSitePermissionStore.h"
#import "BrowserPageNotificationPresenter.h"
#import "BrowserDeveloperPreferences.h"
#import "BrowserWebInspector.h"
#import "BrowserDownloadPreferences.h"
#import "BrowserTransparentModePreferences.h"
#import "BrowserAutoScrollPreferences.h"
#import "BrowserTranslationPreferences.h"
#import "BrowserAIAssistantPreferences.h"
#import "MeoSkillMarketCatalog.h"
#import "MeoTaskStore.h"
#import "MeoTaskNotifier.h"
#import "AppDelegate.h"
#import "BrowserWindowController.h"
#import "ServerSyncSettings.h"
#import "ServerSyncEngine.h"
#import "ServerSyncAuth.h"
#import "SBTextField.h"
#import "SBSecureTextField.h"
#import "BrowserHistoryStore.h"
#import "BrowserProxySettingsViewController.h"
#import <WebKit/WebKit.h>

NSString * const BrowserSettingsTabGeneral = @"general";
NSString * const BrowserSettingsTabSync = @"sync";
NSString * const BrowserSettingsTabKeyboard = @"keyboard";
NSString * const BrowserSettingsTabPrivacy = @"privacy";
NSString * const BrowserSettingsTabNetwork = @"network";
NSString * const BrowserSettingsTabDeveloper = @"developer";
NSString * const BrowserSettingsTabAIAssistant = @"ai-assistant";

@interface BrowserSettingsWindowController () <NSTabViewDelegate>
@property (nonatomic, strong) NSTabView *tabView;
@property (nonatomic, strong) NSPopUpButton *searchEnginePopUp;
@property (nonatomic, strong) NSTextField *defaultBrowserStatusLabel;
@property (nonatomic, strong) NSButton *setDefaultBrowserButton;
@property (nonatomic, strong) NSButton *clearWebsiteDataButton;
@property (nonatomic, strong) NSButton *clearHistoryButton;
@property (nonatomic, strong) NSButton *clearHistoryOnQuitCheckbox;
@property (nonatomic, strong) NSButton *userAgentCopyButton;
@property (nonatomic, strong) NSTextField *clearWebsiteDataStatusLabel;
@property (nonatomic, strong) NSTextField *privacyHintLabel;
@property (nonatomic, strong) NSButton *geolocationEnabledCheckbox;
@property (nonatomic, strong) NSTextField *locationHintLabel;
@property (nonatomic, strong) NSButton *openSystemLocationSettingsButton;
@property (nonatomic, strong) NSTextField *notificationHintLabel;
@property (nonatomic, strong) NSButton *openSystemNotificationSettingsButton;
@property (nonatomic, strong) NSButton *clearSiteNotificationPermissionsButton;

@property (nonatomic, strong) NSButton *allowWebInspectionCheckbox;
@property (nonatomic, strong) NSTextField *developerHintLabel;

@property (nonatomic, strong) NSTextField *downloadPathLabel;
@property (nonatomic, strong) NSButton *chooseDownloadDirectoryButton;
@property (nonatomic, strong) NSButton *resetDownloadDirectoryButton;
@property (nonatomic, strong) NSTextField *downloadDirectoryHintLabel;

@property (nonatomic, strong) NSColorWell *transparentTextColorWell;
@property (nonatomic, strong) NSColorWell *transparentShadowColorWell;
@property (nonatomic, strong) NSButton *transparentTextColorResetButton;
@property (nonatomic, strong) NSSlider *transparentShadowStrengthSlider;
@property (nonatomic, strong) NSTextField *transparentShadowStrengthValueLabel;
@property (nonatomic, strong) NSSlider *transparentShadowRadiusSlider;
@property (nonatomic, strong) NSTextField *transparentShadowRadiusValueLabel;
@property (nonatomic, strong) NSButton *transparentShadowResetButton;
@property (nonatomic, strong) NSStackView *transparentStylePresetRow;
@property (nonatomic, strong) NSTextField *transparentModeHintLabel;

@property (nonatomic, strong) NSSlider *autoScrollSpeedSlider;
@property (nonatomic, strong) NSTextField *autoScrollSpeedValueLabel;
@property (nonatomic, strong) NSTextField *autoScrollHintLabel;

@property (nonatomic, strong) NSPopUpButton *translationProviderPopUp;
@property (nonatomic, strong) NSPopUpButton *translationModelPopUp;
@property (nonatomic, strong) SBTextField *translationAPIBaseURLField;
@property (nonatomic, strong) SBSecureTextField *translationAPITokenField;
@property (nonatomic, strong) NSButton *translationAPIBaseURLResetButton;
@property (nonatomic, strong) NSTextField *translationHintLabel;
@property (nonatomic, strong) NSStackView *translationURLRow;
@property (nonatomic, strong) NSGridView *translationGrid;

@property (nonatomic, strong) NSButton *reloadShortcutEnabledCheckbox;
@property (nonatomic, strong) NSButton *reloadShortcutButton;
@property (nonatomic, strong) NSButton *reloadShortcutResetButton;
@property (nonatomic, strong) NSButton *windowVisibilityShortcutEnabledCheckbox;
@property (nonatomic, strong) NSButton *windowVisibilityShortcutButton;
@property (nonatomic, strong) NSButton *windowVisibilityShortcutResetButton;
@property (nonatomic, strong) NSTextField *keyboardHintLabel;
@property (nonatomic, assign) BOOL recordingReloadShortcut;
@property (nonatomic, assign) BOOL recordingWindowVisibilityShortcut;
@property (nonatomic, strong, nullable) id reloadShortcutRecordMonitor;
@property (nonatomic, strong, nullable) id windowVisibilityShortcutRecordMonitor;

@property (nonatomic, strong) SBTextField *serverURLField;
@property (nonatomic, strong) SBTextField *serverEmailField;
@property (nonatomic, strong) SBSecureTextField *serverPasswordField;
@property (nonatomic, strong) NSView *serverLoginBadge;
@property (nonatomic, strong) NSTextField *serverLoginBadgeLabel;
@property (nonatomic, strong) NSTextField *serverStatusLabel;
@property (nonatomic, strong) NSButton *serverRegisterButton;
@property (nonatomic, strong) NSButton *serverLoginButton;
@property (nonatomic, strong) NSButton *serverLogoutButton;
@property (nonatomic, strong) NSButton *serverEnabledCheckbox;
@property (nonatomic, strong) NSButton *serverShortcutCheckbox;
@property (nonatomic, strong) NSButton *serverLoginCredentialCheckbox;
@property (nonatomic, strong) NSButton *serverFormMemoCheckbox;
@property (nonatomic, strong) NSPopUpButton *serverDirectionPopUp;
@property (nonatomic, strong) NSTextField *serverLastSyncLabel;
@property (nonatomic, strong) NSButton *serverSyncNowButton;
@property (nonatomic, strong) NSTextField *serverHintLabel;

@property (nonatomic, strong) NSButton *skillsMarketNetworkCheckbox;
@property (nonatomic, strong) NSPopUpButton *skillsMarketSourcePopUp;
@property (nonatomic, strong) SBTextField *skillsMarketSkillBaseURLField;
@property (nonatomic, strong) SBSecureTextField *skillsMarketSkillBaseTokenField;
@property (nonatomic, strong) NSGridView *skillsMarketGrid;
@property (nonatomic, strong) NSTextField *skillsMarketHintLabel;
@property (nonatomic, strong) NSButton *skillsMarketOpenSkillHubButton;
@property (nonatomic, strong) NSButton *skillsMarketTestButton;
@property (nonatomic, strong) NSTextField *skillsMarketStatusLabel;
@property (nonatomic, strong) NSButton *tasksChannelMacOSCheckbox;
@property (nonatomic, strong) NSButton *tasksChannelInAppCheckbox;
@property (nonatomic, strong) NSButton *tasksChannelCompanionCheckbox;
@property (nonatomic, strong) NSButton *tasksChannelTestButton;
@property (nonatomic, strong) NSTextField *tasksChannelStatusLabel;

@property (nonatomic, strong) BrowserProxySettingsViewController *proxySettingsViewController;
@end

@implementation BrowserSettingsWindowController

- (instancetype)init {
    NSWindow *window = [[NSWindow alloc] initWithContentRect:NSMakeRect(0, 0, 540, 860)
                                                   styleMask:NSWindowStyleMaskTitled | NSWindowStyleMaskClosable
                                                     backing:NSBackingStoreBuffered
                                                       defer:NO];
    window.title = @"设置";
    window.releasedWhenClosed = NO;

    self = [super initWithWindow:window];
    if (self) {
        [self buildUI];
        [[NSNotificationCenter defaultCenter] addObserver:self
                                                 selector:@selector(serverSyncUINeedsRefresh:)
                                                     name:ServerSyncSettingsDidChangeNotification
                                                   object:nil];
        [[NSNotificationCenter defaultCenter] addObserver:self
                                                 selector:@selector(serverSyncUINeedsRefresh:)
                                                     name:ServerSyncEngineStateDidChangeNotification
                                                   object:nil];
        [[NSNotificationCenter defaultCenter] addObserver:self
                                                 selector:@selector(keyboardPreferencesDidChange:)
                                                     name:BrowserKeyboardPreferencesDidChangeNotification
                                                   object:nil];
        [[NSNotificationCenter defaultCenter] addObserver:self
                                                 selector:@selector(locationPreferencesDidChange:)
                                                     name:BrowserLocationPreferencesDidChangeNotification
                                                   object:nil];
        [[NSNotificationCenter defaultCenter] addObserver:self
                                                 selector:@selector(developerPreferencesDidChange:)
                                                     name:BrowserDeveloperPreferencesDidChangeNotification
                                                   object:nil];
        [[NSNotificationCenter defaultCenter] addObserver:self
                                                 selector:@selector(downloadPreferencesDidChange:)
                                                     name:BrowserDownloadPreferencesDidChangeNotification
                                                   object:nil];
        [[NSNotificationCenter defaultCenter] addObserver:self
                                                 selector:@selector(transparentModePreferencesDidChange:)
                                                     name:BrowserTransparentModePreferencesDidChangeNotification
                                                   object:nil];
        [[NSNotificationCenter defaultCenter] addObserver:self
                                                 selector:@selector(autoScrollPreferencesDidChange:)
                                                     name:BrowserAutoScrollPreferencesDidChangeNotification
                                                   object:nil];
        [[NSNotificationCenter defaultCenter] addObserver:self
                                                 selector:@selector(translationPreferencesDidChange:)
                                                     name:BrowserTranslationPreferencesDidChangeNotification
                                                   object:nil];
        [[NSNotificationCenter defaultCenter] addObserver:self
                                                 selector:@selector(translationFieldDidEndEditing:)
                                                     name:NSControlTextDidEndEditingNotification
                                                   object:nil];
    }
    return self;
}

- (void)dealloc {
    [self stopRecordingReloadShortcut];
    [self stopRecordingWindowVisibilityShortcut];
    [[NSNotificationCenter defaultCenter] removeObserver:self];
}

- (NSTextField *)makeCaption:(NSString *)text {
    NSTextField *label = [NSTextField labelWithString:text];
    label.font = [NSFont systemFontOfSize:13];
    return label;
}

- (NSTextField *)makeHint:(NSString *)text {
    NSTextField *label = [NSTextField wrappingLabelWithString:text];
    label.font = [NSFont systemFontOfSize:11];
    label.textColor = [NSColor secondaryLabelColor];
    label.preferredMaxLayoutWidth = 460;
    return label;
}

- (NSStackView *)makeVerticalStackWithViews:(NSArray<NSView *> *)views {
    NSStackView *stack = [NSStackView stackViewWithViews:views];
    stack.orientation = NSUserInterfaceLayoutOrientationVertical;
    stack.alignment = NSLayoutAttributeLeading;
    stack.spacing = 10;
    // 边距由 addTabNamed 钉在 content 上，避免 edgeInsets + width=stack-32 冲突，
    // 登录等刷新触发布局时整页表单会向右下「爬移」出窗口。
    stack.edgeInsets = NSEdgeInsetsZero;
    stack.translatesAutoresizingMaskIntoConstraints = NO;
    return stack;
}

- (void)addTabNamed:(NSString *)title
         identifier:(NSString *)identifier
              views:(NSArray<NSView *> *)views
          toTabView:(NSTabView *)tabView
       widthViews:(NSArray<NSView *> *)widthViews {
    NSTabViewItem *item = [[NSTabViewItem alloc] initWithIdentifier:identifier];
    item.label = title;
    NSView *content = [[NSView alloc] initWithFrame:NSZeroRect];
    content.translatesAutoresizingMaskIntoConstraints = NO;
    NSStackView *stack = [self makeVerticalStackWithViews:views];
    [content addSubview:stack];
    const CGFloat inset = 16.0;
    NSMutableArray<NSLayoutConstraint *> *constraints = [NSMutableArray arrayWithArray:@[
        [stack.topAnchor constraintEqualToAnchor:content.topAnchor constant:inset],
        [stack.leadingAnchor constraintEqualToAnchor:content.leadingAnchor constant:inset],
        [stack.trailingAnchor constraintEqualToAnchor:content.trailingAnchor constant:-inset],
        [stack.bottomAnchor constraintLessThanOrEqualToAnchor:content.bottomAnchor constant:-inset],
    ]];
    for (NSView *view in widthViews) {
        [constraints addObject:[view.widthAnchor constraintEqualToAnchor:stack.widthAnchor]];
    }
    [NSLayoutConstraint activateConstraints:constraints];
    item.view = content;
    [tabView addTabViewItem:item];
}

- (void)buildUI {
    // —— 常规 ——
    NSTextField *searchCaption = [self makeCaption:@"默认搜索引擎"];
    self.searchEnginePopUp = [[NSPopUpButton alloc] initWithFrame:NSZeroRect pullsDown:NO];
    self.searchEnginePopUp.translatesAutoresizingMaskIntoConstraints = NO;
    self.searchEnginePopUp.target = self;
    self.searchEnginePopUp.action = @selector(searchEngineChanged:);
    for (NSDictionary *engine in [BrowsingPreferences availableSearchEngines]) {
        [self.searchEnginePopUp addItemWithTitle:engine[@"name"]];
        self.searchEnginePopUp.lastItem.representedObject = engine[@"id"];
    }
    [self selectCurrentSearchEngineInPopUp];
    NSGridView *searchGrid = [NSGridView gridViewWithViews:@[@[searchCaption, self.searchEnginePopUp]]];
    searchGrid.columnSpacing = 12;
    [searchGrid columnAtIndex:1].xPlacement = NSGridCellPlacementFill;

    NSTextField *searchHint = [self makeHint:@"在地址栏输入非网址内容时将使用所选搜索引擎。"];

    NSTextField *translationCaption = [self makeCaption:@"网页翻译"];
    self.translationProviderPopUp = [[NSPopUpButton alloc] initWithFrame:NSZeroRect pullsDown:NO];
    self.translationProviderPopUp.translatesAutoresizingMaskIntoConstraints = NO;
    self.translationProviderPopUp.target = self;
    self.translationProviderPopUp.action = @selector(translationProviderChanged:);
    for (NSString *provider in [BrowserTranslationPreferences availableProviders]) {
        [self.translationProviderPopUp addItemWithTitle:[BrowserTranslationPreferences displayNameForProvider:provider]];
        self.translationProviderPopUp.lastItem.representedObject = provider;
    }
    [self.translationProviderPopUp.widthAnchor constraintGreaterThanOrEqualToConstant:220].active = YES;

    self.translationModelPopUp = [[NSPopUpButton alloc] initWithFrame:NSZeroRect pullsDown:NO];
    self.translationModelPopUp.translatesAutoresizingMaskIntoConstraints = NO;
    self.translationModelPopUp.target = self;
    self.translationModelPopUp.action = @selector(translationModelChanged:);
    for (NSString *model in [BrowserTranslationPreferences availableIndexTranslateModels]) {
        [self.translationModelPopUp addItemWithTitle:[BrowserTranslationPreferences displayNameForIndexTranslateModel:model]];
        self.translationModelPopUp.lastItem.representedObject = model;
    }
    [self.translationModelPopUp.widthAnchor constraintGreaterThanOrEqualToConstant:220].active = YES;

    self.translationAPIBaseURLField = [SBTextField standardField];
    self.translationAPIBaseURLField.placeholderString = BrowserTranslationDefaultIndexTranslateBaseURL;
    self.translationAPIBaseURLField.translatesAutoresizingMaskIntoConstraints = NO;
    [self.translationAPIBaseURLField.widthAnchor constraintGreaterThanOrEqualToConstant:260].active = YES;

    self.translationAPIBaseURLResetButton = [NSButton buttonWithTitle:@"恢复默认"
                                                              target:self
                                                              action:@selector(translationAPIBaseURLResetClicked:)];
    self.translationAPIBaseURLResetButton.bezelStyle = NSBezelStyleRounded;

    self.translationURLRow = [NSStackView stackViewWithViews:@[
        self.translationAPIBaseURLField, self.translationAPIBaseURLResetButton
    ]];
    self.translationURLRow.orientation = NSUserInterfaceLayoutOrientationHorizontal;
    self.translationURLRow.spacing = 8;
    self.translationURLRow.alignment = NSLayoutAttributeCenterY;

    self.translationAPITokenField = [SBSecureTextField standardField];
    self.translationAPITokenField.placeholderString = @"可选；公开 API 可留空";
    self.translationAPITokenField.translatesAutoresizingMaskIntoConstraints = NO;
    [self.translationAPITokenField.widthAnchor constraintGreaterThanOrEqualToConstant:260].active = YES;

    self.translationGrid = [NSGridView gridViewWithViews:@[
        @[[NSTextField labelWithString:@"服务"], self.translationProviderPopUp],
        @[[NSTextField labelWithString:@"模型"], self.translationModelPopUp],
        @[[NSTextField labelWithString:@"地址"], self.translationURLRow],
        @[[NSTextField labelWithString:@"Token"], self.translationAPITokenField],
    ]];
    self.translationGrid.columnSpacing = 12;
    self.translationGrid.rowSpacing = 8;
    [self.translationGrid columnAtIndex:1].xPlacement = NSGridCellPlacementFill;

    self.translationHintLabel = [self makeHint:
        @"地址栏翻译（替换 / 双语对照 / 即指即译）共用此后端。默认 Index-Translate-2B 公开 API（快）；也可切 MTranServer 局域网地址，或 Google 在线文本 API。"];
    [self refreshTranslationUI];

    NSTextField *browserCaption = [self makeCaption:@"默认浏览器"];
    self.defaultBrowserStatusLabel = [NSTextField labelWithString:@""];
    self.defaultBrowserStatusLabel.font = [NSFont systemFontOfSize:12];
    self.defaultBrowserStatusLabel.textColor = [NSColor secondaryLabelColor];
    self.setDefaultBrowserButton = [NSButton buttonWithTitle:@"设为默认浏览器" target:self action:@selector(setDefaultBrowserClicked:)];
    self.setDefaultBrowserButton.bezelStyle = NSBezelStyleRounded;
    NSStackView *browserRow = [NSStackView stackViewWithViews:@[self.defaultBrowserStatusLabel, self.setDefaultBrowserButton]];
    browserRow.orientation = NSUserInterfaceLayoutOrientationHorizontal;
    browserRow.spacing = 12;
    NSTextField *browserHint = [self makeHint:@"设为默认后，系统中打开的 http/https 链接将由 MeoBrowser 处理。"];

    NSTextField *downloadCaption = [self makeCaption:@"下载位置"];
    self.downloadPathLabel = [NSTextField labelWithString:@""];
    self.downloadPathLabel.font = [NSFont systemFontOfSize:12];
    self.downloadPathLabel.lineBreakMode = NSLineBreakByTruncatingMiddle;
    self.downloadPathLabel.usesSingleLineMode = YES;
    self.downloadPathLabel.translatesAutoresizingMaskIntoConstraints = NO;
    [self.downloadPathLabel setContentHuggingPriority:NSLayoutPriorityDefaultLow
                                       forOrientation:NSLayoutConstraintOrientationHorizontal];
    [self.downloadPathLabel setContentCompressionResistancePriority:NSLayoutPriorityDefaultLow
                                                     forOrientation:NSLayoutConstraintOrientationHorizontal];
    self.chooseDownloadDirectoryButton = [NSButton buttonWithTitle:@"选择…"
                                                            target:self
                                                            action:@selector(chooseDownloadDirectoryClicked:)];
    self.chooseDownloadDirectoryButton.bezelStyle = NSBezelStyleRounded;
    self.resetDownloadDirectoryButton = [NSButton buttonWithTitle:@"恢复默认"
                                                           target:self
                                                           action:@selector(resetDownloadDirectoryClicked:)];
    self.resetDownloadDirectoryButton.bezelStyle = NSBezelStyleRounded;
    NSStackView *downloadRow = [NSStackView stackViewWithViews:@[
        self.downloadPathLabel, self.chooseDownloadDirectoryButton, self.resetDownloadDirectoryButton
    ]];
    downloadRow.orientation = NSUserInterfaceLayoutOrientationHorizontal;
    downloadRow.spacing = 12;
    downloadRow.alignment = NSLayoutAttributeCenterY;
    self.downloadDirectoryHintLabel = [self makeHint:@"将文件保存到此文件夹，不再询问。"];
    [self refreshDownloadDirectoryUI];

    NSTextField *stylePresetCaption = [self makeCaption:@"配色风格"];
    NSMutableArray<NSView *> *presetButtons = [NSMutableArray array];
    for (NSDictionary *preset in [BrowserTransparentModePreferences availableStylePresets]) {
        NSString *title = preset[BrowserTransparentModeStylePresetTitleKey] ?: @"预设";
        NSString *presetID = preset[BrowserTransparentModeStylePresetIDKey] ?: @"";
        NSButton *button = [NSButton buttonWithTitle:title
                                              target:self
                                              action:@selector(transparentStylePresetClicked:)];
        button.bezelStyle = NSBezelStyleRounded;
        button.identifier = presetID;
        [presetButtons addObject:button];
    }
    self.transparentStylePresetRow = [NSStackView stackViewWithViews:presetButtons];
    self.transparentStylePresetRow.orientation = NSUserInterfaceLayoutOrientationHorizontal;
    self.transparentStylePresetRow.spacing = 10;
    self.transparentStylePresetRow.alignment = NSLayoutAttributeCenterY;

    NSTextField *transparentCaption = [self makeCaption:@"文字颜色"];
    self.transparentTextColorWell = [[NSColorWell alloc] initWithFrame:NSZeroRect];
    self.transparentTextColorWell.translatesAutoresizingMaskIntoConstraints = NO;
    [self.transparentTextColorWell.widthAnchor constraintEqualToConstant:44].active = YES;
    [self.transparentTextColorWell.heightAnchor constraintEqualToConstant:24].active = YES;
    self.transparentTextColorWell.target = self;
    self.transparentTextColorWell.action = @selector(transparentTextColorWellChanged:);
    self.transparentTextColorResetButton = [NSButton buttonWithTitle:@"恢复默认字色"
                                                             target:self
                                                             action:@selector(transparentTextColorResetClicked:)];
    self.transparentTextColorResetButton.bezelStyle = NSBezelStyleRounded;
    NSStackView *transparentColorRow = [NSStackView stackViewWithViews:@[
        self.transparentTextColorWell,
        self.transparentTextColorResetButton,
    ]];
    transparentColorRow.orientation = NSUserInterfaceLayoutOrientationHorizontal;
    transparentColorRow.spacing = 10;
    transparentColorRow.alignment = NSLayoutAttributeCenterY;

    NSTextField *shadowColorCaption = [self makeCaption:@"阴影颜色"];
    self.transparentShadowColorWell = [[NSColorWell alloc] initWithFrame:NSZeroRect];
    self.transparentShadowColorWell.translatesAutoresizingMaskIntoConstraints = NO;
    [self.transparentShadowColorWell.widthAnchor constraintEqualToConstant:44].active = YES;
    [self.transparentShadowColorWell.heightAnchor constraintEqualToConstant:24].active = YES;
    self.transparentShadowColorWell.target = self;
    self.transparentShadowColorWell.action = @selector(transparentShadowColorWellChanged:);
    NSStackView *shadowColorRow = [NSStackView stackViewWithViews:@[self.transparentShadowColorWell]];
    shadowColorRow.orientation = NSUserInterfaceLayoutOrientationHorizontal;
    shadowColorRow.spacing = 10;
    shadowColorRow.alignment = NSLayoutAttributeCenterY;

    self.transparentModeHintLabel = [self makeHint:@"进入透明模式后，页面文字使用所选颜色与阴影。点「月光 / 墨影 / 暖阅 / 青辉」可一键套用整套配色；修改后对已开启透明模式的窗口立即生效。"];

    NSTextField *shadowStrengthCaption = [self makeCaption:@"文字阴影深浅"];
    self.transparentShadowStrengthSlider = [[NSSlider alloc] initWithFrame:NSZeroRect];
    self.transparentShadowStrengthSlider.minValue = 0;
    self.transparentShadowStrengthSlider.maxValue = 100;
    self.transparentShadowStrengthSlider.numberOfTickMarks = 0;
    self.transparentShadowStrengthSlider.continuous = YES;
    self.transparentShadowStrengthSlider.target = self;
    self.transparentShadowStrengthSlider.action = @selector(transparentShadowStrengthChanged:);
    self.transparentShadowStrengthSlider.translatesAutoresizingMaskIntoConstraints = NO;
    [self.transparentShadowStrengthSlider.widthAnchor constraintGreaterThanOrEqualToConstant:220].active = YES;
    self.transparentShadowStrengthValueLabel = [NSTextField labelWithString:@"90%"];
    self.transparentShadowStrengthValueLabel.font = [NSFont monospacedDigitSystemFontOfSize:12 weight:NSFontWeightRegular];
    self.transparentShadowStrengthValueLabel.textColor = [NSColor secondaryLabelColor];
    NSStackView *shadowStrengthRow = [NSStackView stackViewWithViews:@[
        self.transparentShadowStrengthSlider, self.transparentShadowStrengthValueLabel
    ]];
    shadowStrengthRow.orientation = NSUserInterfaceLayoutOrientationHorizontal;
    shadowStrengthRow.spacing = 12;
    shadowStrengthRow.alignment = NSLayoutAttributeCenterY;

    NSTextField *shadowRadiusCaption = [self makeCaption:@"文字阴影大小"];
    self.transparentShadowRadiusSlider = [[NSSlider alloc] initWithFrame:NSZeroRect];
    self.transparentShadowRadiusSlider.minValue = 0;
    self.transparentShadowRadiusSlider.maxValue = 24;
    self.transparentShadowRadiusSlider.numberOfTickMarks = 0;
    self.transparentShadowRadiusSlider.continuous = YES;
    self.transparentShadowRadiusSlider.target = self;
    self.transparentShadowRadiusSlider.action = @selector(transparentShadowRadiusChanged:);
    self.transparentShadowRadiusSlider.translatesAutoresizingMaskIntoConstraints = NO;
    [self.transparentShadowRadiusSlider.widthAnchor constraintGreaterThanOrEqualToConstant:220].active = YES;
    self.transparentShadowRadiusValueLabel = [NSTextField labelWithString:@"3 pt"];
    self.transparentShadowRadiusValueLabel.font = [NSFont monospacedDigitSystemFontOfSize:12 weight:NSFontWeightRegular];
    self.transparentShadowRadiusValueLabel.textColor = [NSColor secondaryLabelColor];
    self.transparentShadowResetButton = [NSButton buttonWithTitle:@"阴影恢复默认"
                                                          target:self
                                                          action:@selector(transparentShadowResetClicked:)];
    self.transparentShadowResetButton.bezelStyle = NSBezelStyleRounded;
    NSStackView *shadowRadiusRow = [NSStackView stackViewWithViews:@[
        self.transparentShadowRadiusSlider,
        self.transparentShadowRadiusValueLabel,
        self.transparentShadowResetButton,
    ]];
    shadowRadiusRow.orientation = NSUserInterfaceLayoutOrientationHorizontal;
    shadowRadiusRow.spacing = 12;
    shadowRadiusRow.alignment = NSLayoutAttributeCenterY;

    [self refreshTransparentModeColorUI];

    NSTextField *autoScrollCaption = [self makeCaption:@"自动滚动速度"];
    self.autoScrollSpeedSlider = [[NSSlider alloc] initWithFrame:NSZeroRect];
    self.autoScrollSpeedSlider.minValue = 10;
    self.autoScrollSpeedSlider.maxValue = 200;
    self.autoScrollSpeedSlider.numberOfTickMarks = 0;
    self.autoScrollSpeedSlider.continuous = YES;
    self.autoScrollSpeedSlider.target = self;
    self.autoScrollSpeedSlider.action = @selector(autoScrollSpeedChanged:);
    self.autoScrollSpeedSlider.translatesAutoresizingMaskIntoConstraints = NO;
    [self.autoScrollSpeedSlider.widthAnchor constraintGreaterThanOrEqualToConstant:220].active = YES;
    self.autoScrollSpeedValueLabel = [NSTextField labelWithString:@"80 px/s"];
    self.autoScrollSpeedValueLabel.font = [NSFont monospacedDigitSystemFontOfSize:12 weight:NSFontWeightRegular];
    self.autoScrollSpeedValueLabel.textColor = [NSColor secondaryLabelColor];
    NSStackView *autoScrollRow = [NSStackView stackViewWithViews:@[
        self.autoScrollSpeedSlider, self.autoScrollSpeedValueLabel
    ]];
    autoScrollRow.orientation = NSUserInterfaceLayoutOrientationHorizontal;
    autoScrollRow.spacing = 12;
    autoScrollRow.alignment = NSLayoutAttributeCenterY;
    self.autoScrollHintLabel = [self makeHint:@"约 10～200 像素/秒。标签栏「更多 → 自动滚动」开启后生效；调节滑杆时若正在滚动，速度立即变化。"];
    [self refreshAutoScrollSpeedUI];

    // —— 云同步 ——
    // 用普通 NSView + layer 做徽标，避免 NSBox contentViewMargins 在反复改色时搅乱 Auto Layout。
    self.serverLoginBadge = [[NSView alloc] initWithFrame:NSZeroRect];
    self.serverLoginBadge.wantsLayer = YES;
    self.serverLoginBadge.layer.cornerRadius = 8.0;
    self.serverLoginBadge.layer.borderWidth = 1.0;
    self.serverLoginBadge.translatesAutoresizingMaskIntoConstraints = NO;
    self.serverLoginBadgeLabel = [NSTextField labelWithString:@""];
    self.serverLoginBadgeLabel.font = [NSFont systemFontOfSize:14 weight:NSFontWeightSemibold];
    self.serverLoginBadgeLabel.alignment = NSTextAlignmentCenter;
    self.serverLoginBadgeLabel.translatesAutoresizingMaskIntoConstraints = NO;
    [self.serverLoginBadge addSubview:self.serverLoginBadgeLabel];
    [NSLayoutConstraint activateConstraints:@[
        [self.serverLoginBadge.heightAnchor constraintEqualToConstant:36],
        [self.serverLoginBadgeLabel.centerYAnchor constraintEqualToAnchor:self.serverLoginBadge.centerYAnchor],
        [self.serverLoginBadgeLabel.leadingAnchor constraintEqualToAnchor:self.serverLoginBadge.leadingAnchor constant:12],
        [self.serverLoginBadgeLabel.trailingAnchor constraintEqualToAnchor:self.serverLoginBadge.trailingAnchor constant:-12],
    ]];

    self.serverStatusLabel = [NSTextField labelWithString:@""];
    self.serverStatusLabel.font = [NSFont systemFontOfSize:12];
    self.serverStatusLabel.textColor = [NSColor secondaryLabelColor];

    self.serverURLField = [SBTextField standardField];
    self.serverURLField.placeholderString = @"http://117.72.44.160:8090";
    self.serverURLField.translatesAutoresizingMaskIntoConstraints = NO;
    [self.serverURLField.widthAnchor constraintGreaterThanOrEqualToConstant:320].active = YES;

    self.serverEmailField = [SBTextField standardField];
    self.serverEmailField.placeholderString = @"邮箱";
    self.serverPasswordField = [SBSecureTextField standardField];
    self.serverPasswordField.placeholderString = @"密码（至少 8 位）";

    NSGridView *syncGrid = [NSGridView gridViewWithViews:@[
        @[[NSTextField labelWithString:@"服务器"], self.serverURLField],
        @[[NSTextField labelWithString:@"邮箱"], self.serverEmailField],
        @[[NSTextField labelWithString:@"密码"], self.serverPasswordField],
    ]];
    syncGrid.columnSpacing = 12;
    syncGrid.rowSpacing = 8;
    [syncGrid columnAtIndex:1].xPlacement = NSGridCellPlacementFill;

    self.serverRegisterButton = [NSButton buttonWithTitle:@"注册" target:self action:@selector(serverRegisterClicked:)];
    self.serverLoginButton = [NSButton buttonWithTitle:@"登录" target:self action:@selector(serverLoginClicked:)];
    self.serverLogoutButton = [NSButton buttonWithTitle:@"退出登录" target:self action:@selector(serverLogoutClicked:)];
    for (NSButton *b in @[self.serverRegisterButton, self.serverLoginButton, self.serverLogoutButton]) {
        b.bezelStyle = NSBezelStyleRounded;
    }
    NSStackView *authRow = [NSStackView stackViewWithViews:@[self.serverRegisterButton, self.serverLoginButton, self.serverLogoutButton]];
    authRow.orientation = NSUserInterfaceLayoutOrientationHorizontal;
    authRow.spacing = 8;

    self.serverEnabledCheckbox = [NSButton checkboxWithTitle:@"启用云同步" target:self action:@selector(serverEnabledToggled:)];
    self.serverShortcutCheckbox = [NSButton checkboxWithTitle:@"新标签页快捷方式" target:self action:@selector(serverShortcutToggled:)];
    self.serverLoginCredentialCheckbox = [NSButton checkboxWithTitle:@"登录帐号密码" target:self action:@selector(serverLoginCredentialToggled:)];
    self.serverFormMemoCheckbox = [NSButton checkboxWithTitle:@"站点表单备忘" target:self action:@selector(serverFormMemoToggled:)];

    NSTextField *directionCaption = [self makeCaption:@"同步方向"];
    self.serverDirectionPopUp = [[NSPopUpButton alloc] initWithFrame:NSZeroRect pullsDown:NO];
    self.serverDirectionPopUp.translatesAutoresizingMaskIntoConstraints = NO;
    self.serverDirectionPopUp.target = self;
    self.serverDirectionPopUp.action = @selector(serverDirectionChanged:);
    NSArray *directions = @[
        @(ServerSyncDirectionBidirectional),
        @(ServerSyncDirectionUploadOnly),
        @(ServerSyncDirectionDownloadOnly),
    ];
    for (NSNumber *dirNum in directions) {
        ServerSyncDirection dir = (ServerSyncDirection)dirNum.integerValue;
        [self.serverDirectionPopUp addItemWithTitle:[ServerSyncSettings displayNameForSyncDirection:dir]];
        self.serverDirectionPopUp.lastItem.tag = dir;
    }
    NSGridView *directionGrid = [NSGridView gridViewWithViews:@[@[directionCaption, self.serverDirectionPopUp]]];
    directionGrid.columnSpacing = 12;
    [directionGrid columnAtIndex:1].xPlacement = NSGridCellPlacementFill;

    self.serverLastSyncLabel = [NSTextField labelWithString:@""];
    self.serverLastSyncLabel.font = [NSFont systemFontOfSize:11];
    self.serverLastSyncLabel.textColor = [NSColor secondaryLabelColor];
    self.serverSyncNowButton = [NSButton buttonWithTitle:@"立即同步" target:self action:@selector(serverSyncNowClicked:)];
    self.serverSyncNowButton.bezelStyle = NSBezelStyleRounded;

    self.serverHintLabel = [self makeHint:
        @"数据保存在你自己的 PocketBase 服务器。勾选下方模块后才会同步对应数据；"
        @"登录帐号密码与表单备忘为明文上传，请使用可信服务器。Cookie、Companion 通知不会上传。\n"
        @"同步方向：双向=拉取合并再上传；仅上传=本机覆盖云端对应记录；仅下载=云端合并进本机且不上传。"];

    // —— 键盘 ——
    self.reloadShortcutEnabledCheckbox = [NSButton checkboxWithTitle:@"启用刷新快捷键"
                                                              target:self
                                                              action:@selector(reloadShortcutEnabledToggled:)];
    self.reloadShortcutButton = [NSButton buttonWithTitle:@"F5"
                                                   target:self
                                                   action:@selector(reloadShortcutButtonClicked:)];
    self.reloadShortcutButton.bezelStyle = NSBezelStyleRounded;
    [self.reloadShortcutButton.widthAnchor constraintGreaterThanOrEqualToConstant:88].active = YES;
    self.reloadShortcutResetButton = [NSButton buttonWithTitle:@"恢复默认"
                                                        target:self
                                                        action:@selector(reloadShortcutResetClicked:)];
    self.reloadShortcutResetButton.bezelStyle = NSBezelStyleRounded;
    NSTextField *reloadCaption = [NSTextField labelWithString:@"刷新页面"];
    reloadCaption.font = [NSFont systemFontOfSize:12];
    NSStackView *reloadShortcutRow = [NSStackView stackViewWithViews:@[
        reloadCaption, self.reloadShortcutButton, self.reloadShortcutResetButton
    ]];
    reloadShortcutRow.orientation = NSUserInterfaceLayoutOrientationHorizontal;
    reloadShortcutRow.spacing = 12;
    reloadShortcutRow.alignment = NSLayoutAttributeCenterY;

    self.windowVisibilityShortcutEnabledCheckbox =
        [NSButton checkboxWithTitle:@"启用显示/隐藏窗口快捷键"
                             target:self
                             action:@selector(windowVisibilityShortcutEnabledToggled:)];
    self.windowVisibilityShortcutButton =
        [NSButton buttonWithTitle:[BrowserKeyboardPreferences displayStringForWindowVisibilityShortcut]
                           target:self
                           action:@selector(windowVisibilityShortcutButtonClicked:)];
    self.windowVisibilityShortcutButton.bezelStyle = NSBezelStyleRounded;
    [self.windowVisibilityShortcutButton.widthAnchor constraintGreaterThanOrEqualToConstant:120].active = YES;
    self.windowVisibilityShortcutResetButton = [NSButton buttonWithTitle:@"恢复默认"
                                                                  target:self
                                                                  action:@selector(windowVisibilityShortcutResetClicked:)];
    self.windowVisibilityShortcutResetButton.bezelStyle = NSBezelStyleRounded;
    NSTextField *windowVisibilityCaption = [NSTextField labelWithString:@"显示/隐藏窗口"];
    windowVisibilityCaption.font = [NSFont systemFontOfSize:12];
    NSStackView *windowVisibilityShortcutRow = [NSStackView stackViewWithViews:@[
        windowVisibilityCaption,
        self.windowVisibilityShortcutButton,
        self.windowVisibilityShortcutResetButton
    ]];
    windowVisibilityShortcutRow.orientation = NSUserInterfaceLayoutOrientationHorizontal;
    windowVisibilityShortcutRow.spacing = 12;
    windowVisibilityShortcutRow.alignment = NSLayoutAttributeCenterY;

    self.keyboardHintLabel = [self makeHint:
        @"刷新默认 F5；显示/隐藏窗口默认 ⌘⇧⌥5（系统级）。"
        @"行为：不在最前则置前；正在最前则隐藏；已隐藏则显示并置前。"
        @"点击快捷键按钮后按下新组合即可更改；Esc 取消。⌘R 始终可用（查看 → 刷新）。"];

    // —— 隐私 ——
    self.clearWebsiteDataButton = [NSButton buttonWithTitle:@"清除网站数据…" target:self action:@selector(clearWebsiteDataClicked:)];
    self.clearWebsiteDataButton.bezelStyle = NSBezelStyleRounded;
    self.clearHistoryButton = [NSButton buttonWithTitle:@"清除浏览历史…" target:self action:@selector(clearHistoryClicked:)];
    self.clearHistoryButton.bezelStyle = NSBezelStyleRounded;
    self.userAgentCopyButton = [NSButton buttonWithTitle:@"复制 User-Agent" target:self action:@selector(copyUserAgentClicked:)];
    self.userAgentCopyButton.bezelStyle = NSBezelStyleRounded;
    self.clearWebsiteDataStatusLabel = [NSTextField labelWithString:@"缓存、Cookie 与网站本地存储"];
    self.clearWebsiteDataStatusLabel.font = [NSFont systemFontOfSize:11];
    self.clearWebsiteDataStatusLabel.textColor = [NSColor secondaryLabelColor];
    NSStackView *privacyRow = [NSStackView stackViewWithViews:@[self.clearWebsiteDataButton, self.clearHistoryButton, self.userAgentCopyButton]];
    privacyRow.orientation = NSUserInterfaceLayoutOrientationHorizontal;
    privacyRow.spacing = 12;
    self.clearHistoryOnQuitCheckbox = [NSButton checkboxWithTitle:@"退出时清除浏览历史"
                                                           target:self
                                                           action:@selector(clearHistoryOnQuitChanged:)];
    self.clearHistoryOnQuitCheckbox.state = BrowserHistoryStore.clearOnQuitEnabled ? NSControlStateValueOn : NSControlStateValueOff;
    self.geolocationEnabledCheckbox = [NSButton checkboxWithTitle:@"允许网站请求定位"
                                                             target:self
                                                             action:@selector(geolocationEnabledChanged:)];
    self.geolocationEnabledCheckbox.state = [BrowserLocationPreferences sharedPreferences].geolocationEnabled
        ? NSControlStateValueOn : NSControlStateValueOff;
    self.locationHintLabel = [self makeHint:
        @"网站可通过 navigator.geolocation 获取你的位置。首次访问时仍会询问是否允许该站点。"];
    self.openSystemLocationSettingsButton = [NSButton buttonWithTitle:@"打开系统定位设置…"
                                                               target:self
                                                               action:@selector(openSystemLocationSettingsClicked:)];
    self.openSystemLocationSettingsButton.bezelStyle = NSBezelStyleRounded;
    self.notificationHintLabel = [self makeHint:
        @"网站可通过 Notification API 在通知中心发送桌面通知。首次请求时会询问是否允许该站点。"];
    self.openSystemNotificationSettingsButton = [NSButton buttonWithTitle:@"打开系统通知设置…"
                                                                   target:self
                                                                   action:@selector(openSystemNotificationSettingsClicked:)];
    self.openSystemNotificationSettingsButton.bezelStyle = NSBezelStyleRounded;
    self.clearSiteNotificationPermissionsButton = [NSButton buttonWithTitle:@"清除网站通知权限…"
                                                                     target:self
                                                                     action:@selector(clearSiteNotificationPermissionsClicked:)];
    self.clearSiteNotificationPermissionsButton.bezelStyle = NSBezelStyleRounded;
    self.privacyHintLabel = [self makeHint:
        @"清除网站数据不会删除浏览历史；频繁清除 Cookie 可能导致部分站点反复要求人机验证。\n"
        @"网页流量遵循本机系统代理。快速切换与多档案管理请到「网络」页，或使用工具栏「代理」按钮。"];

    // —— 开发者 ——
    self.allowWebInspectionCheckbox = [NSButton checkboxWithTitle:@"允许网页检查"
                                                           target:self
                                                           action:@selector(allowWebInspectionChanged:)];
    self.developerHintLabel = [self makeHint:@""];
    [self refreshDeveloperInspectionUI];

    self.tabView = [[NSTabView alloc] initWithFrame:NSZeroRect];
    self.tabView.translatesAutoresizingMaskIntoConstraints = NO;
    self.tabView.tabViewType = NSTopTabsBezelBorder;
    self.tabView.delegate = self;

    [self addTabNamed:@"常规"
           identifier:BrowserSettingsTabGeneral
                views:@[
                    searchGrid, searchHint,
                    translationCaption, self.translationGrid, self.translationHintLabel,
                    browserCaption, browserRow, browserHint,
                    downloadCaption, downloadRow, self.downloadDirectoryHintLabel,
                    stylePresetCaption, self.transparentStylePresetRow,
                    transparentCaption, transparentColorRow,
                    shadowColorCaption, shadowColorRow,
                    shadowStrengthCaption, shadowStrengthRow,
                    shadowRadiusCaption, shadowRadiusRow,
                    self.transparentModeHintLabel,
                    autoScrollCaption, autoScrollRow, self.autoScrollHintLabel,
                ]
            toTabView:self.tabView
           widthViews:@[searchHint, self.translationHintLabel, browserHint, downloadRow, self.downloadDirectoryHintLabel,
                        self.transparentStylePresetRow, transparentColorRow, shadowColorRow,
                        shadowStrengthRow, shadowRadiusRow,
                        self.transparentModeHintLabel, autoScrollRow, self.autoScrollHintLabel]];

    [self addTabNamed:@"云同步"
           identifier:BrowserSettingsTabSync
                views:@[
                    self.serverLoginBadge, self.serverStatusLabel, syncGrid, authRow,
                    self.serverEnabledCheckbox, self.serverShortcutCheckbox, self.serverLoginCredentialCheckbox, self.serverFormMemoCheckbox,
                    directionGrid,
                    self.serverLastSyncLabel, self.serverSyncNowButton, self.serverHintLabel,
                ]
            toTabView:self.tabView
           widthViews:@[self.serverLoginBadge, self.serverHintLabel]];

    [self addTabNamed:@"键盘"
           identifier:BrowserSettingsTabKeyboard
                views:@[
                    self.reloadShortcutEnabledCheckbox, reloadShortcutRow,
                    self.windowVisibilityShortcutEnabledCheckbox, windowVisibilityShortcutRow,
                    self.keyboardHintLabel,
                ]
            toTabView:self.tabView
           widthViews:@[self.keyboardHintLabel]];

    NSStackView *notificationRow = [NSStackView stackViewWithViews:@[
        self.openSystemNotificationSettingsButton, self.clearSiteNotificationPermissionsButton
    ]];
    notificationRow.orientation = NSUserInterfaceLayoutOrientationHorizontal;
    notificationRow.spacing = 12;

    [self addTabNamed:@"隐私"
           identifier:BrowserSettingsTabPrivacy
                views:@[
                    privacyRow, self.clearWebsiteDataStatusLabel,
                    self.geolocationEnabledCheckbox, self.locationHintLabel, self.openSystemLocationSettingsButton,
                    self.notificationHintLabel, notificationRow,
                    self.clearHistoryOnQuitCheckbox, self.privacyHintLabel,
                ]
            toTabView:self.tabView
           widthViews:@[self.locationHintLabel, self.notificationHintLabel, self.privacyHintLabel]];

    self.proxySettingsViewController = [[BrowserProxySettingsViewController alloc] init];
    NSView *proxyRoot = self.proxySettingsViewController.view;
    proxyRoot.translatesAutoresizingMaskIntoConstraints = NO;
    [self addTabNamed:@"网络"
           identifier:BrowserSettingsTabNetwork
                views:@[proxyRoot]
            toTabView:self.tabView
           widthViews:@[proxyRoot]];

    [self addTabNamed:@"开发者"
           identifier:BrowserSettingsTabDeveloper
                views:@[self.allowWebInspectionCheckbox, self.developerHintLabel]
            toTabView:self.tabView
           widthViews:@[self.developerHintLabel]];

    // —— AI 助手 / 技能市场 ——
    NSTextField *skillsCaption = [self makeCaption:@"技能市场"];
    self.skillsMarketNetworkCheckbox = [NSButton checkboxWithTitle:@"允许联网访问市场源"
                                                            target:self
                                                            action:@selector(skillsMarketNetworkChanged:)];
    self.skillsMarketSourcePopUp = [[NSPopUpButton alloc] initWithFrame:NSZeroRect pullsDown:NO];
    self.skillsMarketSourcePopUp.translatesAutoresizingMaskIntoConstraints = NO;
    self.skillsMarketSourcePopUp.target = self;
    self.skillsMarketSourcePopUp.action = @selector(skillsMarketSourceChanged:);
    [self.skillsMarketSourcePopUp addItemWithTitle:@"Meo 精选（内置 / 开源索引）"];
    self.skillsMarketSourcePopUp.lastItem.representedObject = @"curated";
    [self.skillsMarketSourcePopUp addItemWithTitle:@"Skill Base / 自建源"];
    self.skillsMarketSourcePopUp.lastItem.representedObject = @"skillbase";
    [self.skillsMarketSourcePopUp.widthAnchor constraintGreaterThanOrEqualToConstant:260].active = YES;

    self.skillsMarketSkillBaseURLField = [SBTextField standardField];
    self.skillsMarketSkillBaseURLField.placeholderString = @"http://localhost:8000";
    self.skillsMarketSkillBaseURLField.translatesAutoresizingMaskIntoConstraints = NO;
    [self.skillsMarketSkillBaseURLField.widthAnchor constraintGreaterThanOrEqualToConstant:260].active = YES;

    self.skillsMarketSkillBaseTokenField = [SBSecureTextField standardField];
    self.skillsMarketSkillBaseTokenField.placeholderString = @"可选 PAT；公开源留空";
    self.skillsMarketSkillBaseTokenField.translatesAutoresizingMaskIntoConstraints = NO;
    [self.skillsMarketSkillBaseTokenField.widthAnchor constraintGreaterThanOrEqualToConstant:260].active = YES;

    self.skillsMarketGrid = [NSGridView gridViewWithViews:@[
        @[[NSTextField labelWithString:@"当前源"], self.skillsMarketSourcePopUp],
        @[[NSTextField labelWithString:@"源地址"], self.skillsMarketSkillBaseURLField],
        @[[NSTextField labelWithString:@"Token"], self.skillsMarketSkillBaseTokenField],
    ]];
    self.skillsMarketGrid.columnSpacing = 12;
    self.skillsMarketGrid.rowSpacing = 8;
    [self.skillsMarketGrid columnAtIndex:1].xPlacement = NSGridCellPlacementFill;

    self.skillsMarketTestButton = [NSButton buttonWithTitle:@"测试连接"
                                                     target:self
                                                     action:@selector(skillsMarketTestClicked:)];
    self.skillsMarketTestButton.bezelStyle = NSBezelStyleRounded;
    self.skillsMarketOpenSkillHubButton = [NSButton buttonWithTitle:@"打开 skillhub.cn 发现页…"
                                                             target:self
                                                             action:@selector(skillsMarketOpenSkillHubClicked:)];
    self.skillsMarketOpenSkillHubButton.bezelStyle = NSBezelStyleRounded;
    NSStackView *skillsActionRow = [NSStackView stackViewWithViews:@[
        self.skillsMarketTestButton, self.skillsMarketOpenSkillHubButton
    ]];
    skillsActionRow.orientation = NSUserInterfaceLayoutOrientationHorizontal;
    skillsActionRow.spacing = 12;

    self.skillsMarketStatusLabel = [NSTextField labelWithString:@""];
    self.skillsMarketStatusLabel.font = [NSFont systemFontOfSize:12];
    self.skillsMarketStatusLabel.textColor = NSColor.secondaryLabelColor;
    self.skillsMarketStatusLabel.translatesAutoresizingMaskIntoConstraints = NO;

    self.skillsMarketHintLabel = [self makeHint:
        @"默认使用随包「Meo 精选」，不访问闭源平台。团队可切换到自建 Skill Base / SkillHub（ginuim/skill-base 兼容 /api/v1）。"
        @"skillhub.cn 仅作网页发现入口，安装仍走 Meo 校验管道。"];

    NSTextField *tasksCaption = [self makeCaption:@"计划任务 · 提醒渠道"];
    self.tasksChannelMacOSCheckbox = [NSButton checkboxWithTitle:@"macOS 系统通知"
                                                          target:self
                                                          action:@selector(tasksChannelChanged:)];
    self.tasksChannelInAppCheckbox = [NSButton checkboxWithTitle:@"AI 侧栏内提示"
                                                          target:self
                                                          action:@selector(tasksChannelChanged:)];
    self.tasksChannelCompanionCheckbox = [NSButton checkboxWithTitle:@"Companion 推送到手机"
                                                              target:self
                                                              action:@selector(tasksChannelChanged:)];
    self.tasksChannelTestButton = [NSButton buttonWithTitle:@"测试发送"
                                                     target:self
                                                     action:@selector(tasksChannelTestClicked:)];
    self.tasksChannelTestButton.bezelStyle = NSBezelStyleRounded;
    self.tasksChannelStatusLabel = [NSTextField labelWithString:@""];
    self.tasksChannelStatusLabel.font = [NSFont systemFontOfSize:12];
    self.tasksChannelStatusLabel.textColor = NSColor.secondaryLabelColor;
    NSTextField *tasksHint = [self makeHint:
        @"单次提醒会双写系统通知闹钟（App 未运行也能响）。Companion 需手机已配对且在线；失败不重试轰炸。"];

    [self addTabNamed:@"AI 助手"
           identifier:BrowserSettingsTabAIAssistant
                views:@[
                    skillsCaption,
                    self.skillsMarketNetworkCheckbox,
                    self.skillsMarketGrid,
                    skillsActionRow,
                    self.skillsMarketStatusLabel,
                    self.skillsMarketHintLabel,
                    tasksCaption,
                    self.tasksChannelMacOSCheckbox,
                    self.tasksChannelInAppCheckbox,
                    self.tasksChannelCompanionCheckbox,
                    self.tasksChannelTestButton,
                    self.tasksChannelStatusLabel,
                    tasksHint,
                ]
            toTabView:self.tabView
           widthViews:@[self.skillsMarketHintLabel, self.skillsMarketStatusLabel, tasksHint, self.tasksChannelStatusLabel]];

    [self refreshSkillsMarketUI];
    [self refreshTasksChannelUI];

    NSView *contentView = self.window.contentView;
    [contentView addSubview:self.tabView];
    [NSLayoutConstraint activateConstraints:@[
        [self.tabView.topAnchor constraintEqualToAnchor:contentView.topAnchor constant:12],
        [self.tabView.leadingAnchor constraintEqualToAnchor:contentView.leadingAnchor constant:12],
        [self.tabView.trailingAnchor constraintEqualToAnchor:contentView.trailingAnchor constant:-12],
        [self.tabView.bottomAnchor constraintEqualToAnchor:contentView.bottomAnchor constant:-12],
    ]];

    [self refreshDefaultBrowserStatus];
    [self refreshServerSyncUI];
    [self refreshKeyboardShortcutUI];
    [self refreshLocationPermissionHint];
    [self refreshDownloadDirectoryUI];
    [self refreshTransparentModeColorUI];
}

- (void)tabView:(NSTabView *)tabView didSelectTabViewItem:(NSTabViewItem *)tabViewItem {
    (void)tabView;
    (void)tabViewItem;
    // 离开「键盘」页时结束快捷键录制，避免焦点混乱。
    BOOL stopped = NO;
    if (self.recordingReloadShortcut) {
        [self stopRecordingReloadShortcut];
        stopped = YES;
    }
    if (self.recordingWindowVisibilityShortcut) {
        [self stopRecordingWindowVisibilityShortcut];
        stopped = YES;
    }
    if (stopped) {
        [self refreshKeyboardShortcutUI];
    }
}

- (void)serverSyncUINeedsRefresh:(NSNotification *)note {
    (void)note;
    [self refreshServerSyncUI];
}

- (void)keyboardPreferencesDidChange:(NSNotification *)note {
    (void)note;
    if (self.recordingReloadShortcut || self.recordingWindowVisibilityShortcut) {
        return;
    }
    [self refreshKeyboardShortcutUI];
}

- (void)refreshKeyboardShortcutUI {
    BOOL reloadEnabled = [BrowserKeyboardPreferences reloadShortcutEnabled];
    self.reloadShortcutEnabledCheckbox.state = reloadEnabled ? NSControlStateValueOn : NSControlStateValueOff;
    self.reloadShortcutButton.enabled = reloadEnabled && !self.recordingWindowVisibilityShortcut;
    self.reloadShortcutResetButton.enabled = reloadEnabled && !self.recordingReloadShortcut
        && !self.recordingWindowVisibilityShortcut;
    if (self.recordingReloadShortcut) {
        self.reloadShortcutButton.title = @"按下新快捷键…";
    } else {
        self.reloadShortcutButton.title = [BrowserKeyboardPreferences displayStringForReloadShortcut];
    }

    BOOL visibilityEnabled = [BrowserKeyboardPreferences windowVisibilityShortcutEnabled];
    self.windowVisibilityShortcutEnabledCheckbox.state =
        visibilityEnabled ? NSControlStateValueOn : NSControlStateValueOff;
    self.windowVisibilityShortcutButton.enabled =
        visibilityEnabled && !self.recordingReloadShortcut;
    self.windowVisibilityShortcutResetButton.enabled =
        visibilityEnabled && !self.recordingWindowVisibilityShortcut && !self.recordingReloadShortcut;
    if (self.recordingWindowVisibilityShortcut) {
        self.windowVisibilityShortcutButton.title = @"按下新快捷键…";
    } else {
        self.windowVisibilityShortcutButton.title =
            [BrowserKeyboardPreferences displayStringForWindowVisibilityShortcut];
    }
}

- (void)updateHotkeyRecordingSuspension {
    BOOL recording = self.recordingReloadShortcut || self.recordingWindowVisibilityShortcut;
    [[BrowserWindowVisibilityHotkeyController sharedController] setSuspended:recording];
}

- (void)reloadShortcutEnabledToggled:(id)sender {
    (void)sender;
    [self stopRecordingReloadShortcut];
    [self stopRecordingWindowVisibilityShortcut];
    [BrowserKeyboardPreferences setReloadShortcutEnabled:
        (self.reloadShortcutEnabledCheckbox.state == NSControlStateValueOn)];
    [self refreshKeyboardShortcutUI];
}

- (void)reloadShortcutResetClicked:(id)sender {
    (void)sender;
    [self stopRecordingReloadShortcut];
    [self stopRecordingWindowVisibilityShortcut];
    [BrowserKeyboardPreferences resetReloadShortcutToDefault];
    [self refreshKeyboardShortcutUI];
}

- (void)reloadShortcutButtonClicked:(id)sender {
    (void)sender;
    if (self.recordingReloadShortcut) {
        [self stopRecordingReloadShortcut];
        [self refreshKeyboardShortcutUI];
        return;
    }
    [self stopRecordingWindowVisibilityShortcut];
    [self startRecordingReloadShortcut];
}

- (void)startRecordingReloadShortcut {
    if (self.recordingReloadShortcut) {
        return;
    }
    self.recordingReloadShortcut = YES;
    [self updateHotkeyRecordingSuspension];
    [self refreshKeyboardShortcutUI];
    __weak typeof(self) weakSelf = self;
    self.reloadShortcutRecordMonitor =
        [NSEvent addLocalMonitorForEventsMatchingMask:NSEventMaskKeyDown
                                              handler:^NSEvent *(NSEvent *event) {
            return [weakSelf handleReloadShortcutRecordEvent:event];
        }];
}

- (void)stopRecordingReloadShortcut {
    self.recordingReloadShortcut = NO;
    if (self.reloadShortcutRecordMonitor) {
        [NSEvent removeMonitor:self.reloadShortcutRecordMonitor];
        self.reloadShortcutRecordMonitor = nil;
    }
    [self updateHotkeyRecordingSuspension];
}

- (NSEvent *)handleReloadShortcutRecordEvent:(NSEvent *)event {
    if (!self.recordingReloadShortcut || self.window != NSApp.keyWindow) {
        return event;
    }

    if ([self shouldCancelShortcutRecordingForEvent:event]) {
        [self stopRecordingReloadShortcut];
        [self refreshKeyboardShortcutUI];
        return nil;
    }
    if ([self isModifierOnlyKeyCode:event.keyCode]) {
        return nil;
    }

    [BrowserKeyboardPreferences setReloadShortcutFromEvent:event];
    [self stopRecordingReloadShortcut];
    [self refreshKeyboardShortcutUI];
    return nil;
}

- (void)windowVisibilityShortcutEnabledToggled:(id)sender {
    (void)sender;
    [self stopRecordingReloadShortcut];
    [self stopRecordingWindowVisibilityShortcut];
    [BrowserKeyboardPreferences setWindowVisibilityShortcutEnabled:
        (self.windowVisibilityShortcutEnabledCheckbox.state == NSControlStateValueOn)];
    [self refreshKeyboardShortcutUI];
}

- (void)windowVisibilityShortcutResetClicked:(id)sender {
    (void)sender;
    [self stopRecordingReloadShortcut];
    [self stopRecordingWindowVisibilityShortcut];
    [BrowserKeyboardPreferences resetWindowVisibilityShortcutToDefault];
    [self refreshKeyboardShortcutUI];
}

- (void)windowVisibilityShortcutButtonClicked:(id)sender {
    (void)sender;
    if (self.recordingWindowVisibilityShortcut) {
        [self stopRecordingWindowVisibilityShortcut];
        [self refreshKeyboardShortcutUI];
        return;
    }
    [self stopRecordingReloadShortcut];
    [self startRecordingWindowVisibilityShortcut];
}

- (void)startRecordingWindowVisibilityShortcut {
    if (self.recordingWindowVisibilityShortcut) {
        return;
    }
    self.recordingWindowVisibilityShortcut = YES;
    [self updateHotkeyRecordingSuspension];
    [self refreshKeyboardShortcutUI];
    __weak typeof(self) weakSelf = self;
    self.windowVisibilityShortcutRecordMonitor =
        [NSEvent addLocalMonitorForEventsMatchingMask:NSEventMaskKeyDown
                                              handler:^NSEvent *(NSEvent *event) {
            return [weakSelf handleWindowVisibilityShortcutRecordEvent:event];
        }];
}

- (void)stopRecordingWindowVisibilityShortcut {
    self.recordingWindowVisibilityShortcut = NO;
    if (self.windowVisibilityShortcutRecordMonitor) {
        [NSEvent removeMonitor:self.windowVisibilityShortcutRecordMonitor];
        self.windowVisibilityShortcutRecordMonitor = nil;
    }
    [self updateHotkeyRecordingSuspension];
}

- (NSEvent *)handleWindowVisibilityShortcutRecordEvent:(NSEvent *)event {
    if (!self.recordingWindowVisibilityShortcut || self.window != NSApp.keyWindow) {
        return event;
    }

    if ([self shouldCancelShortcutRecordingForEvent:event]) {
        [self stopRecordingWindowVisibilityShortcut];
        [self refreshKeyboardShortcutUI];
        return nil;
    }
    if ([self isModifierOnlyKeyCode:event.keyCode]) {
        return nil;
    }

    [BrowserKeyboardPreferences setWindowVisibilityShortcutFromEvent:event];
    [self stopRecordingWindowVisibilityShortcut];
    [self refreshKeyboardShortcutUI];
    return nil;
}

- (BOOL)shouldCancelShortcutRecordingForEvent:(NSEvent *)event {
    NSEventModifierFlags mods =
        event.modifierFlags & NSEventModifierFlagDeviceIndependentFlagsMask;
    BOOL cmd = (mods & NSEventModifierFlagCommand) != 0;
    BOOL alt = (mods & NSEventModifierFlagOption) != 0;
    BOOL ctrl = (mods & NSEventModifierFlagControl) != 0;
    return event.keyCode == 53 && !cmd && !alt && !ctrl;
}

- (BOOL)isModifierOnlyKeyCode:(unsigned short)keyCode {
    switch (keyCode) {
        case 54: case 55: case 56: case 57: case 58:
        case 59: case 60: case 61: case 62: case 63:
            return YES;
        default:
            return NO;
    }
}

- (void)persistServerFields {
    ServerSyncSettings.sharedSettings.baseURL = self.serverURLField.stringValue ?: @"";
    ServerSyncSettings.sharedSettings.email = self.serverEmailField.stringValue ?: @"";
}

- (void)refreshServerSyncUI {
    ServerSyncSettings *settings = ServerSyncSettings.sharedSettings;
    ServerSyncEngine *engine = ServerSyncEngine.sharedEngine;
    BOOL loggedIn = ServerSyncAuth.sharedAuth.isLoggedIn;

    if (self.serverURLField.currentEditor == nil) {
        self.serverURLField.stringValue = settings.baseURL.length ? settings.baseURL : @"http://117.72.44.160:8090";
    }
    if (self.serverEmailField.currentEditor == nil) {
        self.serverEmailField.stringValue = settings.email ?: @"";
    }

    // 登录徽标
    self.serverLoginBadge.wantsLayer = YES;
    if (loggedIn) {
        NSString *email = settings.email.length ? settings.email : @"已登录";
        self.serverLoginBadgeLabel.stringValue = [NSString stringWithFormat:@"● 已登录  ·  %@", email];
        self.serverLoginBadgeLabel.textColor = [NSColor colorWithCalibratedRed:0.10 green:0.45 blue:0.20 alpha:1.0];
        self.serverLoginBadge.layer.backgroundColor = [NSColor colorWithCalibratedRed:0.82 green:0.94 blue:0.86 alpha:1.0].CGColor;
        self.serverLoginBadge.layer.borderColor = [NSColor colorWithCalibratedRed:0.35 green:0.70 blue:0.45 alpha:1.0].CGColor;
    } else {
        self.serverLoginBadgeLabel.stringValue = @"○ 未登录  ·  请先注册或登录";
        self.serverLoginBadgeLabel.textColor = [NSColor colorWithCalibratedRed:0.55 green:0.25 blue:0.10 alpha:1.0];
        self.serverLoginBadge.layer.backgroundColor = [NSColor colorWithCalibratedRed:0.98 green:0.92 blue:0.86 alpha:1.0].CGColor;
        self.serverLoginBadge.layer.borderColor = [NSColor colorWithCalibratedRed:0.85 green:0.55 blue:0.30 alpha:1.0].CGColor;
    }

    NSString *status = engine.statusText.length ? engine.statusText : (loggedIn ? @"就绪" : @"等待登录");
    if (settings.lastErrorMessage.length > 0 && engine.state == ServerSyncEngineStateError) {
        status = settings.lastErrorMessage;
    }
    self.serverStatusLabel.stringValue = [NSString stringWithFormat:@"同步：%@", status];

    self.serverEnabledCheckbox.state = settings.enabled ? NSControlStateValueOn : NSControlStateValueOff;
    self.serverShortcutCheckbox.state = settings.shortcutEnabled ? NSControlStateValueOn : NSControlStateValueOff;
    self.serverLoginCredentialCheckbox.state = settings.loginCredentialEnabled ? NSControlStateValueOn : NSControlStateValueOff;
    self.serverFormMemoCheckbox.state = settings.formMemoEnabled ? NSControlStateValueOn : NSControlStateValueOff;
    [self.serverDirectionPopUp selectItemWithTag:settings.syncDirection];

    // 未登录时仍可勾选「启用」，但会提示先登录；分项随总开关
    self.serverEnabledCheckbox.enabled = YES;
    self.serverEnabledCheckbox.toolTip = loggedIn ? nil : @"勾选后需登录才会开始同步";
    self.serverShortcutCheckbox.enabled = settings.enabled;
    self.serverLoginCredentialCheckbox.enabled = settings.enabled;
    self.serverFormMemoCheckbox.enabled = settings.enabled;
    self.serverDirectionPopUp.enabled = settings.enabled;
    self.serverSyncNowButton.enabled = settings.enabled && loggedIn;
    NSString *syncTitle = @"立即同步";
    if (settings.syncDirection == ServerSyncDirectionUploadOnly) {
        syncTitle = @"立即上传";
    } else if (settings.syncDirection == ServerSyncDirectionDownloadOnly) {
        syncTitle = @"立即下载";
    }
    self.serverSyncNowButton.title = syncTitle;
    self.serverLogoutButton.enabled = loggedIn;
    self.serverRegisterButton.enabled = !loggedIn;
    self.serverLoginButton.enabled = !loggedIn;

    if (settings.lastSyncAt > 0) {
        NSDateFormatter *fmt = [[NSDateFormatter alloc] init];
        fmt.dateStyle = NSDateFormatterMediumStyle;
        fmt.timeStyle = NSDateFormatterShortStyle;
        self.serverLastSyncLabel.stringValue = [NSString stringWithFormat:@"上次同步：%@", [fmt stringFromDate:[NSDate dateWithTimeIntervalSince1970:settings.lastSyncAt]]];
    } else {
        self.serverLastSyncLabel.stringValue = @"上次同步：—";
    }
}

- (void)serverRegisterClicked:(id)sender {
    (void)sender;
    [self persistServerFields];
    NSString *email = self.serverEmailField.stringValue;
    NSString *password = self.serverPasswordField.stringValue;
    __weak typeof(self) weakSelf = self;
    [[ServerSyncAuth sharedAuth] registerWithEmail:email password:password completion:^(NSError *error) {
        typeof(self) self = weakSelf;
        if (!self) return;
        if (error) {
            NSAlert *alert = [[NSAlert alloc] init];
            alert.messageText = @"注册失败";
            alert.informativeText = error.localizedDescription ?: @"";
            [alert beginSheetModalForWindow:self.window completionHandler:nil];
        } else {
            self.serverPasswordField.stringValue = @"";
            // 注册成功后自动打开云同步
            ServerSyncSettings.sharedSettings.enabled = YES;
            [[ServerSyncEngine sharedEngine] startIfNeeded];
        }
        [self refreshServerSyncUI];
    }];
}

- (void)serverLoginClicked:(id)sender {
    (void)sender;
    [self persistServerFields];
    NSString *email = self.serverEmailField.stringValue;
    NSString *password = self.serverPasswordField.stringValue;
    __weak typeof(self) weakSelf = self;
    [[ServerSyncAuth sharedAuth] loginWithEmail:email password:password completion:^(NSError *error) {
        typeof(self) self = weakSelf;
        if (!self) return;
        if (error) {
            NSAlert *alert = [[NSAlert alloc] init];
            alert.messageText = @"登录失败";
            alert.informativeText = error.localizedDescription ?: @"";
            [alert beginSheetModalForWindow:self.window completionHandler:nil];
        } else {
            self.serverPasswordField.stringValue = @"";
            if (!ServerSyncSettings.sharedSettings.enabled) {
                ServerSyncSettings.sharedSettings.enabled = YES;
            }
            [[ServerSyncEngine sharedEngine] startIfNeeded];
        }
        [self refreshServerSyncUI];
    }];
}

- (void)serverLogoutClicked:(id)sender {
    (void)sender;
    [[ServerSyncAuth sharedAuth] logout];
    [[ServerSyncEngine sharedEngine] stop];
    [self refreshServerSyncUI];
}

- (void)serverEnabledToggled:(id)sender {
    (void)sender;
    // 必须先读 checkbox 状态：persist 可能触发 refresh，会把状态写回旧值
    BOOL turnOn = (self.serverEnabledCheckbox.state == NSControlStateValueOn);
    [self persistServerFields];
    ServerSyncSettings.sharedSettings.enabled = turnOn;
    if (turnOn) {
        [[ServerSyncEngine sharedEngine] startIfNeeded];
    } else {
        [[ServerSyncEngine sharedEngine] stop];
    }
    [self refreshServerSyncUI];
}

- (void)serverShortcutToggled:(id)sender {
    (void)sender;
    ServerSyncSettings.sharedSettings.shortcutEnabled = (self.serverShortcutCheckbox.state == NSControlStateValueOn);
}

- (void)serverLoginCredentialToggled:(id)sender {
    (void)sender;
    ServerSyncSettings.sharedSettings.loginCredentialEnabled = (self.serverLoginCredentialCheckbox.state == NSControlStateValueOn);
}

- (void)serverFormMemoToggled:(id)sender {
    (void)sender;
    ServerSyncSettings.sharedSettings.formMemoEnabled = (self.serverFormMemoCheckbox.state == NSControlStateValueOn);
}

- (void)serverDirectionChanged:(id)sender {
    (void)sender;
    NSInteger tag = self.serverDirectionPopUp.selectedItem.tag;
    ServerSyncSettings.sharedSettings.syncDirection = (ServerSyncDirection)tag;
    [self refreshServerSyncUI];
}

- (void)serverSyncNowClicked:(id)sender {
    (void)sender;
    [self persistServerFields];
    [[ServerSyncEngine sharedEngine] syncNow];
    [self refreshServerSyncUI];
}

- (nullable NSString *)currentBrowserPageHost {
    id delegate = NSApp.delegate;
    if (![delegate isKindOfClass:[AppDelegate class]]) return nil;
    BrowserWindowController *browser = [(AppDelegate *)delegate keyBrowserWindowController];
    NSURL *url = browser.webView.URL;
    if (![BrowsingPreferences isPersistableURL:url]) return nil;
    return url.host;
}

- (void)selectCurrentSearchEngineInPopUp {
    NSString *currentID = [BrowsingPreferences defaultSearchEngineID];
    for (NSInteger i = 0; i < self.searchEnginePopUp.numberOfItems; i++) {
        NSMenuItem *item = [self.searchEnginePopUp itemAtIndex:i];
        if ([item.representedObject isEqual:currentID]) {
            [self.searchEnginePopUp selectItemAtIndex:i];
            return;
        }
    }
}

- (void)refreshDefaultBrowserStatus {
    BOOL isDefault = [BrowsingPreferences isDefaultBrowser];
    if (isDefault) {
        self.defaultBrowserStatusLabel.stringValue = @"当前已是默认浏览器";
        self.setDefaultBrowserButton.enabled = NO;
        self.setDefaultBrowserButton.title = @"已是默认浏览器";
    } else {
        self.defaultBrowserStatusLabel.stringValue = @"当前不是默认浏览器";
        self.setDefaultBrowserButton.enabled = YES;
        self.setDefaultBrowserButton.title = @"设为默认浏览器";
    }
}

- (void)searchEngineChanged:(id)sender {
    (void)sender;
    NSString *engineID = self.searchEnginePopUp.selectedItem.representedObject;
    if ([engineID isKindOfClass:[NSString class]]) {
        [BrowsingPreferences setDefaultSearchEngineID:engineID];
    }
}

- (void)setDefaultBrowserClicked:(id)sender {
    (void)sender;
    self.setDefaultBrowserButton.enabled = NO;
    __weak typeof(self) weakSelf = self;
    [BrowsingPreferences requestSetAsDefaultBrowserWithCompletion:^(NSError *error) {
        typeof(self) self = weakSelf;
        if (!self) return;
        if (error) {
            BOOL cancelled = ([error.domain isEqualToString:NSCocoaErrorDomain] && error.code == NSUserCancelledError)
                || ([error.domain isEqualToString:NSURLErrorDomain] && error.code == NSURLErrorCancelled);
            if (!cancelled) {
                NSAlert *alert = [[NSAlert alloc] init];
                alert.messageText = @"无法设为默认浏览器";
                alert.informativeText = error.localizedDescription ?: @"";
                [alert beginSheetModalForWindow:self.window completionHandler:nil];
            }
        }
        [self refreshDefaultBrowserStatus];
    }];
}

- (void)copyUserAgentClicked:(id)sender {
    (void)sender;
    NSString *ua = [BrowserUserAgent safariAlignedUserAgent];
    if (ua.length == 0) {
        self.clearWebsiteDataStatusLabel.stringValue = @"无法读取 User-Agent";
        return;
    }
    NSPasteboard *pb = NSPasteboard.generalPasteboard;
    [pb clearContents];
    [pb setString:ua forType:NSPasteboardTypeString];
    self.clearWebsiteDataStatusLabel.stringValue = @"已复制 User-Agent";
}

- (void)clearWebsiteDataClicked:(id)sender {
    (void)sender;
    NSString *currentHost = [self currentBrowserPageHost];
    NSAlert *confirm = [[NSAlert alloc] init];
    confirm.messageText = @"清除网站数据？";
    confirm.informativeText = @"将删除 Cookie、缓存与网站本地存储。不会删除登录助手、站点备忘与浏览历史。";
    confirm.alertStyle = NSAlertStyleWarning;
    [confirm addButtonWithTitle:@"清除全部"];
    NSButton *currentButton = [confirm addButtonWithTitle:@"清除当前站点"];
    currentButton.enabled = (currentHost.length > 0);
    [confirm addButtonWithTitle:@"取消"];
    __weak typeof(self) weakSelf = self;
    [confirm beginSheetModalForWindow:self.window completionHandler:^(NSModalResponse returnCode) {
        typeof(self) self = weakSelf;
        if (!self || returnCode == NSAlertThirdButtonReturn) return;
        BOOL clearAll = (returnCode == NSAlertFirstButtonReturn);
        BOOL clearCurrent = (returnCode == NSAlertSecondButtonReturn);
        if (!clearAll && !clearCurrent) return;
        if (clearCurrent && currentHost.length == 0) return;
        self.clearWebsiteDataButton.enabled = NO;
        self.clearWebsiteDataStatusLabel.stringValue = @"正在清除…";
        void (^finish)(NSError *, NSString *) = ^(NSError *error, NSString *ok) {
            typeof(self) inner = weakSelf;
            if (!inner) return;
            inner.clearWebsiteDataButton.enabled = YES;
            inner.clearWebsiteDataStatusLabel.stringValue = error ? @"清除失败" : ok;
            if (error) {
                NSAlert *alert = [[NSAlert alloc] init];
                alert.messageText = @"无法清除网站数据";
                alert.informativeText = error.localizedDescription ?: @"";
                [alert beginSheetModalForWindow:inner.window completionHandler:nil];
            }
        };
        if (clearAll) {
            [BrowsingPreferences clearWebsiteDataWithCompletion:^(NSError *error) { finish(error, @"已清除全部"); }];
        } else {
            [BrowsingPreferences clearWebsiteDataForHost:currentHost completion:^(NSError *error) {
                finish(error, [NSString stringWithFormat:@"已清除 %@", currentHost]);
            }];
        }
    }];
}

- (void)clearHistoryClicked:(id)sender {
    (void)sender;
    NSAlert *confirm = [[NSAlert alloc] init];
    confirm.messageText = @"清除全部浏览历史？";
    confirm.informativeText = @"将删除本地浏览记录。不会删除快捷方式、Cookie 或网站数据。";
    confirm.alertStyle = NSAlertStyleWarning;
    [confirm addButtonWithTitle:@"清除"];
    [confirm addButtonWithTitle:@"取消"];
    __weak typeof(self) weakSelf = self;
    [confirm beginSheetModalForWindow:self.window completionHandler:^(NSModalResponse returnCode) {
        typeof(self) self = weakSelf;
        if (!self || returnCode != NSAlertFirstButtonReturn) {
            return;
        }
        [[BrowserHistoryStore sharedStore] clearAll];
        [[BrowserHistoryStore sharedStore] flushSynchronously];
        self.clearWebsiteDataStatusLabel.stringValue = @"已清除浏览历史";
    }];
}

- (void)locationPreferencesDidChange:(NSNotification *)note {
    (void)note;
    self.geolocationEnabledCheckbox.state = [BrowserLocationPreferences sharedPreferences].geolocationEnabled
        ? NSControlStateValueOn : NSControlStateValueOff;
    [self refreshLocationPermissionHint];
}

- (void)refreshLocationPermissionHint {
    NSString *status = [BrowserLocationService systemAuthorizationStatusDescription];
    if ([BrowserLocationPreferences sharedPreferences].geolocationEnabled) {
        self.locationHintLabel.stringValue =
            [NSString stringWithFormat:@"%@。网站首次请求定位时会询问是否允许该站点。", status];
    } else {
        self.locationHintLabel.stringValue =
            [NSString stringWithFormat:@"%@。开启上方选项后，网站才可请求定位。", status];
    }
}

- (void)geolocationEnabledChanged:(id)sender {
    (void)sender;
    [BrowserLocationPreferences sharedPreferences].geolocationEnabled =
        (self.geolocationEnabledCheckbox.state == NSControlStateValueOn);
    [self refreshLocationPermissionHint];
}

- (void)developerPreferencesDidChange:(NSNotification *)note {
    (void)note;
    [self refreshDeveloperInspectionUI];
}

- (void)refreshDeveloperInspectionUI {
    BOOL supported = [BrowserWebInspector isInspectionSupported];
    self.allowWebInspectionCheckbox.enabled = supported;
    self.allowWebInspectionCheckbox.state =
        [BrowserDeveloperPreferences sharedPreferences].allowWebInspection
            ? NSControlStateValueOn : NSControlStateValueOff;
    if (!supported) {
        self.developerHintLabel.stringValue =
            @"需要 macOS 13.3 或更高版本才能使用系统 Web Inspector。";
        return;
    }
    self.developerHintLabel.stringValue =
        @"开启后可使用系统 Web Inspector（检查元素、控制台、网络等）。"
        @"快捷键 ⌘⌥I，或页面右键「检查元素」。"
        @"也可在 Safari 启用「开发」菜单后，通过「开发 → MeoBrowser」附加调试。"
        @"仅在调试时建议开启；关闭时不影响日常浏览。";
}

- (void)allowWebInspectionChanged:(id)sender {
    (void)sender;
    [BrowserDeveloperPreferences sharedPreferences].allowWebInspection =
        (self.allowWebInspectionCheckbox.state == NSControlStateValueOn);
}

- (void)openSystemLocationSettingsClicked:(id)sender {
    (void)sender;
    [BrowserLocationService openSystemLocationSettings];
}

- (void)openSystemNotificationSettingsClicked:(id)sender {
    (void)sender;
    [BrowserPageNotificationPresenter openSystemNotificationSettings];
}

- (void)clearSiteNotificationPermissionsClicked:(id)sender {
    (void)sender;
    NSAlert *alert = [[NSAlert alloc] init];
    alert.messageText = @"清除所有网站的通知权限？";
    alert.informativeText = @"之后网站再次请求通知时会重新询问。不会更改系统「通知」里对 MeoBrowser 的授权。";
    [alert addButtonWithTitle:@"清除"];
    [alert addButtonWithTitle:@"取消"];
    [alert beginSheetModalForWindow:self.window completionHandler:^(NSModalResponse returnCode) {
        if (returnCode != NSAlertFirstButtonReturn) {
            return;
        }
        [[BrowserSitePermissionStore sharedStore] removeAllNotificationDecisions];
        self.clearWebsiteDataStatusLabel.stringValue = @"已清除网站通知权限";
    }];
}

- (void)clearHistoryOnQuitChanged:(id)sender {
    (void)sender;
    BrowserHistoryStore.clearOnQuitEnabled = (self.clearHistoryOnQuitCheckbox.state == NSControlStateValueOn);
}

- (void)selectTabWithIdentifier:(NSString *)identifier {
    if (identifier.length == 0 || !self.tabView) {
        return;
    }
    NSInteger index = [self.tabView indexOfTabViewItemWithIdentifier:identifier];
    if (index == NSNotFound) {
        return;
    }
    [self.tabView selectTabViewItemAtIndex:index];
    if ([identifier isEqualToString:BrowserSettingsTabNetwork]) {
        [self.proxySettingsViewController reloadFromStore];
    }
}

- (void)downloadPreferencesDidChange:(NSNotification *)note {
    (void)note;
    [self refreshDownloadDirectoryUI];
}

- (void)transparentModePreferencesDidChange:(NSNotification *)note {
    (void)note;
    [self refreshTransparentModeColorUI];
}

- (void)autoScrollPreferencesDidChange:(NSNotification *)note {
    (void)note;
    [self refreshAutoScrollSpeedUI];
}

- (void)refreshAutoScrollSpeedUI {
    if (!self.autoScrollSpeedSlider) {
        return;
    }
    CGFloat speed = [BrowserAutoScrollPreferences speedPxPerSec];
    self.autoScrollSpeedSlider.doubleValue = speed;
    self.autoScrollSpeedValueLabel.stringValue =
        [NSString stringWithFormat:@"%.0f px/s", speed];
}

- (void)autoScrollSpeedChanged:(id)sender {
    (void)sender;
    [BrowserAutoScrollPreferences setSpeedPxPerSec:self.autoScrollSpeedSlider.doubleValue];
    [self refreshAutoScrollSpeedUI];
}

- (void)translationPreferencesDidChange:(NSNotification *)note {
    (void)note;
    [self refreshTranslationUI];
}

- (void)refreshTranslationUI {
    if (!self.translationProviderPopUp) {
        return;
    }
    BrowserTranslationPreferences *prefs = BrowserTranslationPreferences.sharedPreferences;
    BOOL editingURL = (self.translationAPIBaseURLField.currentEditor != nil);
    BOOL editingToken = (self.translationAPITokenField.currentEditor != nil);

    NSInteger selected = -1;
    for (NSInteger i = 0; i < self.translationProviderPopUp.numberOfItems; i++) {
        NSString *provider = [self.translationProviderPopUp itemAtIndex:i].representedObject;
        if ([provider isEqualToString:prefs.provider]) {
            selected = i;
            break;
        }
    }
    if (selected >= 0) {
        [self.translationProviderPopUp selectItemAtIndex:selected];
    }

    NSInteger modelSelected = -1;
    for (NSInteger i = 0; i < self.translationModelPopUp.numberOfItems; i++) {
        NSString *model = [self.translationModelPopUp itemAtIndex:i].representedObject;
        if ([model isEqualToString:prefs.model]) {
            modelSelected = i;
            break;
        }
    }
    if (modelSelected >= 0) {
        [self.translationModelPopUp selectItemAtIndex:modelSelected];
    }

    BOOL useIndex = [prefs.provider isEqualToString:BrowserTranslationProviderIndexTranslate];
    BOOL useMTran = [prefs.provider isEqualToString:BrowserTranslationProviderMTran];
    BOOL needsEndpoint = useIndex || useMTran;
    self.translationModelPopUp.enabled = useIndex;
    self.translationAPIBaseURLField.enabled = needsEndpoint;
    self.translationAPITokenField.enabled = needsEndpoint;
    self.translationAPIBaseURLResetButton.enabled = needsEndpoint;

    NSString *placeholder = [BrowserTranslationPreferences defaultAPIBaseURLForProvider:prefs.provider];
    self.translationAPIBaseURLField.placeholderString = placeholder;
    if (useIndex) {
        self.translationAPITokenField.placeholderString = @"可选；公开 API 可留空";
    } else if (useMTran) {
        self.translationAPITokenField.placeholderString = @"可选；服务器设置了 MT_API_TOKEN 时填写";
    } else {
        self.translationAPITokenField.placeholderString = @"Google 路径无需 Token";
    }

    if (!editingURL) {
        self.translationAPIBaseURLField.stringValue = prefs.apiBaseURL.length > 0 ? prefs.apiBaseURL : placeholder;
    }
    if (!editingToken) {
        self.translationAPITokenField.stringValue = prefs.apiToken ?: @"";
    }

    if (useIndex) {
        self.translationHintLabel.stringValue =
            @"默认调用 bilibili Index-Translate 公开 API（OpenAI 兼容 /chat/completions），模型 Index-Translate-2B 更快；也可填自建服务地址。";
    } else if (useMTran) {
        self.translationHintLabel.stringValue =
            @"MTranServer 填根地址，如 http://192.168.31.111:8989；局域网其他机器填对应 IP。";
    } else {
        self.translationHintLabel.stringValue =
            @"使用 Google 在线文本 API，失败时回退 Lingva；无需填写地址与 Token。";
    }
}

- (void)persistTranslationFields {
    BrowserTranslationPreferences *prefs = BrowserTranslationPreferences.sharedPreferences;
    NSString *provider = self.translationProviderPopUp.selectedItem.representedObject;
    if ([provider isKindOfClass:[NSString class]] && provider.length > 0) {
        prefs.provider = provider;
    }
    NSString *model = self.translationModelPopUp.selectedItem.representedObject;
    if ([model isKindOfClass:[NSString class]] && model.length > 0) {
        prefs.model = model;
    }
    if ([prefs.provider isEqualToString:BrowserTranslationProviderIndexTranslate]
        || [prefs.provider isEqualToString:BrowserTranslationProviderMTran]) {
        prefs.apiBaseURL = self.translationAPIBaseURLField.stringValue ?: @"";
        prefs.apiToken = self.translationAPITokenField.stringValue ?: @"";
    }
}

- (void)translationProviderChanged:(id)sender {
    (void)sender;
    BrowserTranslationPreferences *prefs = BrowserTranslationPreferences.sharedPreferences;
    NSString *provider = self.translationProviderPopUp.selectedItem.representedObject;
    NSString *model = self.translationModelPopUp.selectedItem.representedObject;
    if ([model isKindOfClass:[NSString class]] && model.length > 0) {
        prefs.model = model;
    }
    // 只改 provider：setProvider 会在地址仍是旧默认时自动换成新默认；
    // 不要用输入框里的旧地址覆盖回去。
    if ([provider isKindOfClass:[NSString class]] && provider.length > 0) {
        prefs.provider = provider;
    }
    [self refreshTranslationUI];
}

- (void)translationModelChanged:(id)sender {
    (void)sender;
    [self persistTranslationFields];
}

- (void)translationAPIBaseURLResetClicked:(id)sender {
    (void)sender;
    BrowserTranslationPreferences *prefs = BrowserTranslationPreferences.sharedPreferences;
    prefs.apiBaseURL = [BrowserTranslationPreferences defaultAPIBaseURLForProvider:prefs.provider];
    [self refreshTranslationUI];
}

- (void)translationFieldDidEndEditing:(NSNotification *)note {
    id obj = note.object;
    if (obj == self.translationAPIBaseURLField || obj == self.translationAPITokenField) {
        [self persistTranslationFields];
        return;
    }
    if (obj == self.skillsMarketSkillBaseURLField || obj == self.skillsMarketSkillBaseTokenField) {
        [self persistSkillsMarketFields];
    }
}

- (void)refreshSkillsMarketUI {
    if (!self.skillsMarketNetworkCheckbox) return;
    BrowserAIAssistantPreferences *prefs = BrowserAIAssistantPreferences.sharedPreferences;
    self.skillsMarketNetworkCheckbox.state = prefs.skillsMarketNetworkEnabled ? NSControlStateValueOn : NSControlStateValueOff;

    NSString *src = prefs.skillsMarketSourceId ?: @"curated";
    for (NSMenuItem *item in self.skillsMarketSourcePopUp.itemArray) {
        if ([item.representedObject isEqual:src]) {
            [self.skillsMarketSourcePopUp selectItem:item];
            break;
        }
    }
    BOOL skillBase = [src isEqualToString:@"skillbase"];
    self.skillsMarketSkillBaseURLField.enabled = skillBase;
    self.skillsMarketSkillBaseTokenField.enabled = skillBase;
    self.skillsMarketTestButton.enabled = skillBase;
    if (self.skillsMarketSkillBaseURLField.currentEditor == nil) {
        self.skillsMarketSkillBaseURLField.stringValue = prefs.skillsMarketSkillBaseURL ?: @"";
    }
    if (self.skillsMarketSkillBaseTokenField.currentEditor == nil) {
        self.skillsMarketSkillBaseTokenField.stringValue = prefs.skillsMarketSkillBaseToken ?: @"";
    }
    NSString *active = MeoSkillMarketCatalog.sharedCatalog.activeSourceDisplayName ?: @"";
    if (self.skillsMarketStatusLabel.stringValue.length == 0 ||
        [self.skillsMarketStatusLabel.stringValue hasPrefix:@"当前生效"]) {
        self.skillsMarketStatusLabel.stringValue = [NSString stringWithFormat:@"当前生效：%@", active];
    }
}

- (void)persistSkillsMarketFields {
    BrowserAIAssistantPreferences *prefs = BrowserAIAssistantPreferences.sharedPreferences;
    prefs.skillsMarketSkillBaseURL = self.skillsMarketSkillBaseURLField.stringValue ?: @"";
    prefs.skillsMarketSkillBaseToken = self.skillsMarketSkillBaseTokenField.stringValue ?: @"";
    [self refreshSkillsMarketUI];
}

- (void)skillsMarketNetworkChanged:(id)sender {
    (void)sender;
    BrowserAIAssistantPreferences.sharedPreferences.skillsMarketNetworkEnabled =
        self.skillsMarketNetworkCheckbox.state == NSControlStateValueOn;
    MeoSkillMarketCatalog.sharedCatalog.networkEnabled =
        BrowserAIAssistantPreferences.sharedPreferences.skillsMarketNetworkEnabled;
    [self refreshSkillsMarketUI];
}

- (void)skillsMarketSourceChanged:(id)sender {
    (void)sender;
    NSString *src = self.skillsMarketSourcePopUp.selectedItem.representedObject;
    if (![src isKindOfClass:[NSString class]]) src = @"curated";
    [self persistSkillsMarketFields];
    BrowserAIAssistantPreferences.sharedPreferences.skillsMarketSourceId = src;
    [self refreshSkillsMarketUI];
}

- (void)skillsMarketTestClicked:(id)sender {
    (void)sender;
    [self persistSkillsMarketFields];
    self.skillsMarketStatusLabel.stringValue = @"正在测试…";
    __weak typeof(self) weakSelf = self;
    [MeoSkillMarketCatalog.sharedCatalog refreshActiveSourceWithCompletion:^(NSError *error) {
        if (error) {
            weakSelf.skillsMarketStatusLabel.stringValue =
                [NSString stringWithFormat:@"连接失败：%@", error.localizedDescription ?: @"未知错误"];
        } else {
            weakSelf.skillsMarketStatusLabel.stringValue =
                [NSString stringWithFormat:@"连接成功 · %@", MeoSkillMarketCatalog.sharedCatalog.activeSourceDisplayName];
        }
    }];
}

- (void)skillsMarketOpenSkillHubClicked:(id)sender {
    (void)sender;
    NSURL *url = [NSURL URLWithString:@"https://www.skillhub.cn/"];
    if (url) [[NSWorkspace sharedWorkspace] openURL:url];
}

- (void)refreshTasksChannelUI {
    if (!self.tasksChannelMacOSCheckbox) return;
    MeoTaskStore *store = MeoTaskStore.sharedStore;
    self.tasksChannelMacOSCheckbox.state = store.channelMacOSEnabled ? NSControlStateValueOn : NSControlStateValueOff;
    self.tasksChannelInAppCheckbox.state = store.channelInAppEnabled ? NSControlStateValueOn : NSControlStateValueOff;
    self.tasksChannelCompanionCheckbox.state = store.channelCompanionEnabled ? NSControlStateValueOn : NSControlStateValueOff;
}

- (void)tasksChannelChanged:(id)sender {
    (void)sender;
    MeoTaskStore *store = MeoTaskStore.sharedStore;
    store.channelMacOSEnabled = self.tasksChannelMacOSCheckbox.state == NSControlStateValueOn;
    store.channelInAppEnabled = self.tasksChannelInAppCheckbox.state == NSControlStateValueOn;
    store.channelCompanionEnabled = self.tasksChannelCompanionCheckbox.state == NSControlStateValueOn;
    self.tasksChannelStatusLabel.stringValue = @"已保存";
}

- (void)tasksChannelTestClicked:(id)sender {
    (void)sender;
    [self tasksChannelChanged:nil];
    self.tasksChannelStatusLabel.stringValue = @"正在发送…";
    __weak typeof(self) weakSelf = self;
    [MeoTaskNotifier.sharedNotifier sendTestNotificationWithCompletion:^(NSString *status) {
        weakSelf.tasksChannelStatusLabel.stringValue = status ?: @"";
    }];
}

- (void)refreshTransparentModeColorUI {
    if (!self.transparentTextColorWell) {
        return;
    }
    self.transparentTextColorWell.color = [BrowserTransparentModePreferences textColor];
    if (self.transparentShadowColorWell) {
        self.transparentShadowColorWell.color = [BrowserTransparentModePreferences textShadowColor];
    }
    if (self.transparentShadowStrengthSlider) {
        CGFloat strength = [BrowserTransparentModePreferences textShadowStrength];
        self.transparentShadowStrengthSlider.doubleValue = strength * 100.0;
        self.transparentShadowStrengthValueLabel.stringValue =
            [NSString stringWithFormat:@"%.0f%%", strength * 100.0];
    }
    if (self.transparentShadowRadiusSlider) {
        CGFloat radius = [BrowserTransparentModePreferences textShadowRadius];
        self.transparentShadowRadiusSlider.doubleValue = radius;
        self.transparentShadowRadiusValueLabel.stringValue =
            [NSString stringWithFormat:@"%.0f pt", radius];
    }
}

- (void)transparentTextColorWellChanged:(id)sender {
    (void)sender;
    [BrowserTransparentModePreferences setTextColor:self.transparentTextColorWell.color];
}

- (void)transparentShadowColorWellChanged:(id)sender {
    (void)sender;
    [BrowserTransparentModePreferences setTextShadowColor:self.transparentShadowColorWell.color];
}

- (void)transparentTextColorResetClicked:(id)sender {
    (void)sender;
    [BrowserTransparentModePreferences resetTextColorToDefault];
    [self refreshTransparentModeColorUI];
}

- (void)transparentStylePresetClicked:(id)sender {
    NSButton *button = [sender isKindOfClass:[NSButton class]] ? (NSButton *)sender : nil;
    NSString *presetID = button.identifier;
    if (presetID.length == 0) {
        return;
    }
    [BrowserTransparentModePreferences applyStylePresetWithID:presetID];
    [self refreshTransparentModeColorUI];
}

- (void)transparentShadowStrengthChanged:(id)sender {
    (void)sender;
    CGFloat strength = self.transparentShadowStrengthSlider.doubleValue / 100.0;
    self.transparentShadowStrengthValueLabel.stringValue =
        [NSString stringWithFormat:@"%.0f%%", strength * 100.0];
    [BrowserTransparentModePreferences setTextShadowStrength:strength];
}

- (void)transparentShadowRadiusChanged:(id)sender {
    (void)sender;
    CGFloat radius = self.transparentShadowRadiusSlider.doubleValue;
    self.transparentShadowRadiusValueLabel.stringValue =
        [NSString stringWithFormat:@"%.0f pt", radius];
    [BrowserTransparentModePreferences setTextShadowRadius:radius];
}

- (void)transparentShadowResetClicked:(id)sender {
    (void)sender;
    [BrowserTransparentModePreferences resetTextShadowToDefault];
    [self refreshTransparentModeColorUI];
}

- (void)refreshDownloadDirectoryUI {
    BrowserDownloadPreferences *prefs = [BrowserDownloadPreferences sharedPreferences];
    self.downloadPathLabel.stringValue = prefs.displayPath ?: @"~/Downloads";
    NSURL *tooltipURL = prefs.customDirectoryURL ?: prefs.effectiveDirectoryURL;
    self.downloadPathLabel.toolTip = tooltipURL.path;
    self.resetDownloadDirectoryButton.enabled = prefs.usesCustomDirectory;
    if (prefs.usesCustomDirectory && !prefs.customDirectoryIsReachable) {
        self.downloadDirectoryHintLabel.stringValue =
            @"该文件夹不可用，新下载将保存到系统下载文件夹。可重新选择或恢复默认。";
        self.downloadDirectoryHintLabel.textColor = [NSColor systemOrangeColor];
    } else {
        self.downloadDirectoryHintLabel.stringValue = @"将文件保存到此文件夹，不再询问。";
        self.downloadDirectoryHintLabel.textColor = [NSColor secondaryLabelColor];
    }
}

- (void)chooseDownloadDirectoryClicked:(id)sender {
    (void)sender;
    NSOpenPanel *panel = [NSOpenPanel openPanel];
    panel.canChooseFiles = NO;
    panel.canChooseDirectories = YES;
    panel.allowsMultipleSelection = NO;
    panel.canCreateDirectories = YES;
    panel.prompt = @"选择";
    panel.message = @"选择下载文件夹";
    NSURL *current = [BrowserDownloadPreferences sharedPreferences].customDirectoryURL
        ?: [BrowserDownloadPreferences sharedPreferences].effectiveDirectoryURL;
    if (current) {
        panel.directoryURL = current;
    }
    __weak typeof(self) weakSelf = self;
    [panel beginSheetModalForWindow:self.window completionHandler:^(NSModalResponse result) {
        typeof(self) self = weakSelf;
        if (!self || result != NSModalResponseOK || panel.URL == nil) {
            return;
        }
        [BrowserDownloadPreferences sharedPreferences].customDirectoryURL = panel.URL;
        [self refreshDownloadDirectoryUI];
    }];
}

- (void)resetDownloadDirectoryClicked:(id)sender {
    (void)sender;
    [[BrowserDownloadPreferences sharedPreferences] resetToSystemDownloadsDirectory];
    [self refreshDownloadDirectoryUI];
}

- (void)showWindow:(id)sender {
    [self stopRecordingReloadShortcut];
    [self stopRecordingWindowVisibilityShortcut];
    [self selectCurrentSearchEngineInPopUp];
    [self refreshDefaultBrowserStatus];
    self.clearWebsiteDataStatusLabel.stringValue = @"缓存、Cookie 与网站本地存储";
    self.clearHistoryOnQuitCheckbox.state = BrowserHistoryStore.clearOnQuitEnabled ? NSControlStateValueOn : NSControlStateValueOff;
    self.geolocationEnabledCheckbox.state = [BrowserLocationPreferences sharedPreferences].geolocationEnabled
        ? NSControlStateValueOn : NSControlStateValueOff;
    [self refreshLocationPermissionHint];
    [self refreshDeveloperInspectionUI];
    [self refreshServerSyncUI];
    [self refreshKeyboardShortcutUI];
    [self refreshDownloadDirectoryUI];
    [self refreshTransparentModeColorUI];
    [super showWindow:sender];
}

@end
