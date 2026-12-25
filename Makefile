APP_NAME := SimpleWindow
BROWSER_DISPLAY_NAME := MeoBrowser
BROWSER_EXECUTABLE := MeoBrowser
BROWSER_BUNDLE_NAME := MeoBrowser
BUILD_DIR := build
SRC_DIR := SimpleWindow
BROWSER_SRC_DIR := SimpleBrowser
SBKIT_DIR := SBKit
RES_DIR := $(BUILD_DIR)/$(APP_NAME).app/Contents/Resources
BROWSER_RES_DIR := $(BUILD_DIR)/$(BROWSER_BUNDLE_NAME).app/Contents/Resources
BROWSER_ICON_SRC := $(BROWSER_SRC_DIR)/Resources/AppIcon.icns
BROWSER_ICON_NAME := AppIcon

# Direct 构建默认启用程序化打开 Web Inspector（私有运行时路径）；MAS 可 `make browser MEO_ENABLE_PRIVATE_INSPECTOR_SHOW=0`
MEO_ENABLE_PRIVATE_INSPECTOR_SHOW ?= 1
# Direct 构建默认启用网络监视器 ResourceLoad 私有回调；可 `make browser MEO_ENABLE_PRIVATE_RESOURCE_LOAD=0`
MEO_ENABLE_PRIVATE_RESOURCE_LOAD ?= 1

SOURCES := $(SRC_DIR)/main.m $(SRC_DIR)/AppDelegate.m $(SRC_DIR)/MainWindowController.m
BROWSER_SOURCES := $(BROWSER_SRC_DIR)/main.m \
                   $(BROWSER_SRC_DIR)/MeoApplication.m \
                   $(BROWSER_SRC_DIR)/AppDelegate.m \
                   $(BROWSER_SRC_DIR)/BrowserAppInfo.m \
                   $(BROWSER_SRC_DIR)/BrowserWindowController.m \
                   $(BROWSER_SRC_DIR)/BrowserTrailingSidebarSlot.m \
                   $(BROWSER_SRC_DIR)/BrowserLoadingProgressView.m \
                   $(BROWSER_SRC_DIR)/BrowsingPreferences.m \
                   $(BROWSER_SRC_DIR)/BrowserDefaultBrowserTipBar.m \
                   $(BROWSER_SRC_DIR)/BrowserKeyboardPreferences.m \
                   $(BROWSER_SRC_DIR)/BrowserWindowVisibilityHotkeyController.m \
                   $(BROWSER_SRC_DIR)/BrowserLocalFileSupport.m \
                   $(BROWSER_SRC_DIR)/BrowserUserAgent.m \
                   $(BROWSER_SRC_DIR)/BrowserRiskHostPolicy.m \
                   $(BROWSER_SRC_DIR)/BrowserMenus.m \
                   $(BROWSER_SRC_DIR)/MeoContextMenuLocalizer.m \
                   $(BROWSER_SRC_DIR)/BrowserSettingsWindowController.m \
                   $(BROWSER_SRC_DIR)/BrowserTransientToast.m \
                   $(BROWSER_SRC_DIR)/Tabs/BrowserTab.m \
                   $(BROWSER_SRC_DIR)/Tabs/BrowserBackgroundMediaController.m \
                   $(BROWSER_SRC_DIR)/Tabs/BrowserTabAudioController.m \
                   $(BROWSER_SRC_DIR)/Tabs/BrowserWebView.m \
                   $(BROWSER_SRC_DIR)/Tabs/BrowserTabController.m \
                   $(BROWSER_SRC_DIR)/Tabs/BrowserTabUIDiagnostics.m \
                   $(BROWSER_SRC_DIR)/Tabs/BrowserUserActivityMonitor.m \
                   $(BROWSER_SRC_DIR)/Tabs/BrowserTabStripView.m \
                   $(BROWSER_SRC_DIR)/Tabs/BrowserTabItemView.m \
                   $(BROWSER_SRC_DIR)/Tabs/BrowserTabOverflowMenuRowView.m \
                   $(BROWSER_SRC_DIR)/Tabs/BrowserTabDragGhostController.m \
                   $(BROWSER_SRC_DIR)/Tabs/BrowserTabDropPlaceholderView.m \
                   $(BROWSER_SRC_DIR)/ChromeActions/BrowserChromeActionItem.m \
                   $(BROWSER_SRC_DIR)/ChromeActions/BrowserChromeActionLayoutStore.m \
                   $(BROWSER_SRC_DIR)/ChromeActions/BrowserChromeActionMenuRowView.m \
                   $(BROWSER_SRC_DIR)/ChromeActions/BrowserTabStripChromeActionsView.m \
                   $(BROWSER_SRC_DIR)/AfkMode/BrowserAfkModeController.m \
                   $(BROWSER_SRC_DIR)/PresentationFullscreen/BrowserPresentationFullscreenController.m \
                   $(BROWSER_SRC_DIR)/PresentationFullscreen/BrowserPresentationFullscreenExitOverlay.m \
                   $(BROWSER_SRC_DIR)/AutoScroll/BrowserAutoScrollPreferences.m \
                   $(BROWSER_SRC_DIR)/AutoScroll/BrowserAutoScrollController.m \
                   $(BROWSER_SRC_DIR)/WindowLayout/BrowserWindowLayoutPresetStore.m \
                   $(BROWSER_SRC_DIR)/SplitView/BrowserSplitLayout.m \
                   $(BROWSER_SRC_DIR)/SplitView/BrowserThinDivider.m \
                   $(BROWSER_SRC_DIR)/SplitView/BrowserPaneView.m \
                   $(BROWSER_SRC_DIR)/SplitView/BrowserSplitContainerView.m \
                   $(BROWSER_SRC_DIR)/SplitView/BrowserSplitPresetStore.m \
                   $(BROWSER_SRC_DIR)/SplitView/BrowserPaneSyncCoordinator.m \
                   $(BROWSER_SRC_DIR)/TransparentMode/BrowserStatusItemController.m \
                   $(BROWSER_SRC_DIR)/TransparentMode/BrowserTransparentModeController.m \
                   $(BROWSER_SRC_DIR)/TransparentMode/BrowserTransparentModePreferences.m \
                   $(BROWSER_SRC_DIR)/TransparentMode/BrowserTransparentModeWindowDragMonitor.m \
                   $(BROWSER_SRC_DIR)/TransparentMode/BrowserTransparentChromeAutoHideController.m \
                   $(BROWSER_SRC_DIR)/NewTab/BrowserShortcutItem.m \
                   $(BROWSER_SRC_DIR)/NewTab/BrowserShortcutIconPalette.m \
                   $(BROWSER_SRC_DIR)/NewTab/BrowserShortcutStore.m \
                   $(BROWSER_SRC_DIR)/NewTab/BrowserShortcutCellView.m \
                   $(BROWSER_SRC_DIR)/NewTab/BrowserShortcutEditorSheet.m \
                   $(BROWSER_SRC_DIR)/NewTab/BrowserLaunchpadView.m \
                   $(BROWSER_SRC_DIR)/NewTab/BrowserShortcutFolderOverlay.m \
                   $(BROWSER_SRC_DIR)/NewTab/BrowserLaunchpadAppearance.m \
                   $(BROWSER_SRC_DIR)/NewTab/BrowserLaunchpadAppearancePanel.m \
                   $(BROWSER_SRC_DIR)/NewTab/BrowserWallpaperStore.m \
                   $(BROWSER_SRC_DIR)/NewTab/BrowserLaunchpadBackgroundPreset.m \
                   $(BROWSER_SRC_DIR)/Favicon/BrowserFaviconUtil.m \
                   $(BROWSER_SRC_DIR)/Favicon/BrowserFaviconCache.m \
                   $(BROWSER_SRC_DIR)/Favicon/BrowserFaviconHTMLParser.m \
                   $(BROWSER_SRC_DIR)/Favicon/BrowserFaviconService.m \
                   $(BROWSER_SRC_DIR)/AddressBar/BrowserAddressBarAutocompleteController.m \
                   $(BROWSER_SRC_DIR)/AddressBar/BrowserAddressBarActionGroup.m \
                   $(BROWSER_SRC_DIR)/AddressBar/BrowserAddressBarRowView.m \
                   $(BROWSER_SRC_DIR)/AddressBar/BrowserShortcutSuggestionPanel.m \
                   $(BROWSER_SRC_DIR)/AddressBar/BrowserURLInputClassifier.m \
                   $(BROWSER_SRC_DIR)/Translation/BrowserPageTranslationController.m \
                   $(BROWSER_SRC_DIR)/Translation/BrowserInPageTranslator.m \
                   $(BROWSER_SRC_DIR)/Translation/BrowserTextTranslationService.m \
                   $(BROWSER_SRC_DIR)/Translation/BrowserTranslationPipeline.m \
                   $(BROWSER_SRC_DIR)/Translation/BrowserTranslationPreferences.m \
                   $(BROWSER_SRC_DIR)/Translation/BrowserAutoTranslatePreferences.m \
                   $(BROWSER_SRC_DIR)/Translation/BrowserSelectionTranslationPresenter.m \
                   $(BROWSER_SRC_DIR)/Security/BrowserSSLExceptionStore.m \
                   $(BROWSER_SRC_DIR)/Security/BrowserCertificateWarningView.m \
                   $(BROWSER_SRC_DIR)/Security/BrowserNavigationErrorView.m \
                   $(BROWSER_SRC_DIR)/Security/BrowserHTTPAuthPrompt.m \
                   $(BROWSER_SRC_DIR)/Privacy/BrowserLocationPreferences.m \
                   $(BROWSER_SRC_DIR)/Privacy/BrowserSitePermissionStore.m \
                   $(BROWSER_SRC_DIR)/Privacy/BrowserLocationService.m \
                   $(BROWSER_SRC_DIR)/Privacy/BrowserGeolocationBridge.m \
                   $(BROWSER_SRC_DIR)/Privacy/BrowserPageNotificationPresenter.m \
                   $(BROWSER_SRC_DIR)/Privacy/BrowserPageNotificationBridge.m \
                   $(BROWSER_SRC_DIR)/Privacy/BrowserWebNotificationBridge.m \
                   $(BROWSER_SRC_DIR)/Developer/BrowserDeveloperPreferences.m \
                   $(BROWSER_SRC_DIR)/Developer/BrowserWebInspector.m \
                   $(BROWSER_SRC_DIR)/Developer/BrowserPageSource.m \
                   $(BROWSER_SRC_DIR)/Developer/BrowserWebViewPickCoordinator.m \
                   $(BROWSER_SRC_DIR)/Developer/BrowserDOMInspectorScript.m \
                   $(BROWSER_SRC_DIR)/Developer/BrowserDOMInspectorBridge.m \
                   $(BROWSER_SRC_DIR)/Developer/BrowserDOMInspectorHUD.m \
                   $(BROWSER_SRC_DIR)/Developer/BrowserDOMInspectorController.m \
                   $(BROWSER_SRC_DIR)/Developer/BrowserDOMValueSegmenter.m \
                   $(BROWSER_SRC_DIR)/Developer/BrowserDOMInspectorRowView.m \
                   $(BROWSER_SRC_DIR)/Developer/BrowserDOMInspectorPanel.m \
                   $(BROWSER_SRC_DIR)/NetworkMonitor/BrowserNetworkEntry.m \
                   $(BROWSER_SRC_DIR)/NetworkMonitor/BrowserNetworkSyntaxHighlighter.m \
                   $(BROWSER_SRC_DIR)/NetworkMonitor/BrowserNetworkPreferences.m \
                   $(BROWSER_SRC_DIR)/NetworkMonitor/BrowserNetworkSession.m \
                   $(BROWSER_SRC_DIR)/NetworkMonitor/BrowserNetworkResourceLoadProbe.m \
                   $(BROWSER_SRC_DIR)/NetworkMonitor/BrowserNetworkCaptureService.m \
                   $(BROWSER_SRC_DIR)/NetworkMonitor/BrowserNetworkBodyLoader.m \
                   $(BROWSER_SRC_DIR)/NetworkMonitor/BrowserNetworkMonitorController.m \
                   $(BROWSER_SRC_DIR)/Navigation/BrowserNavigationTimeouts.m \
                   $(BROWSER_SRC_DIR)/Navigation/BrowserNavigationSession.m \
                   $(BROWSER_SRC_DIR)/Navigation/BrowserNavigationWatchdog.m \
                   $(BROWSER_SRC_DIR)/Navigation/BrowserReachabilityProbe.m \
                   $(BROWSER_SRC_DIR)/Navigation/BrowserSystemURLSession.m \
                   $(BROWSER_SRC_DIR)/Navigation/BrowserTabLoadIsolator.m \
                   $(BROWSER_SRC_DIR)/Navigation/BrowserNavigationDiagnostics.m \
                   $(BROWSER_SRC_DIR)/Proxy/BrowserProxyProfile.m \
                   $(BROWSER_SRC_DIR)/Proxy/BrowserProxyPreferences.m \
                   $(BROWSER_SRC_DIR)/Proxy/BrowserProxyPrivilege.m \
                   $(BROWSER_SRC_DIR)/Proxy/BrowserProxyKeychain.m \
                   $(BROWSER_SRC_DIR)/Proxy/BrowserProxyStore.m \
                   $(BROWSER_SRC_DIR)/Proxy/BrowserSystemProxySnapshot.m \
                   $(BROWSER_SRC_DIR)/Proxy/BrowserSystemProxyApplier.m \
                   $(BROWSER_SRC_DIR)/Proxy/BrowserProxyController.m \
                   $(BROWSER_SRC_DIR)/Proxy/BrowserProxyLatencyProbe.m \
                   $(BROWSER_SRC_DIR)/Proxy/BrowserProxyPanelController.m \
                   $(BROWSER_SRC_DIR)/Proxy/BrowserProxySettingsViewController.m \
                   $(BROWSER_SRC_DIR)/Feed/BrowserFeedItem.m \
                   $(BROWSER_SRC_DIR)/Feed/BrowserFeedDetector.m \
                   $(BROWSER_SRC_DIR)/Feed/BrowserFeedReader.m \
                   $(BROWSER_SRC_DIR)/Feed/BrowserFeedURLSchemeHandler.m \
                   $(BROWSER_SRC_DIR)/Feed/BrowserFeedAssistController.m \
                   $(BROWSER_SRC_DIR)/Downloads/BrowserDownloadItem.m \
                   $(BROWSER_SRC_DIR)/Downloads/BrowserDownloadPreferences.m \
                   $(BROWSER_SRC_DIR)/Downloads/BrowserDownloadManager.m \
                   $(BROWSER_SRC_DIR)/Downloads/BrowserDownloadPanel.m \
                   $(BROWSER_SRC_DIR)/Downloads/BrowserDownloadProgressRingView.m \
                   $(BROWSER_SRC_DIR)/History/BrowserHistoryEntry.m \
                   $(BROWSER_SRC_DIR)/History/BrowserHistoryStore.m \
                   $(BROWSER_SRC_DIR)/History/BrowserHistorySettings.m \
                   $(BROWSER_SRC_DIR)/History/BrowserHistorySidebarController.m \
                   $(BROWSER_SRC_DIR)/PagePack/PagePackModels.m \
                   $(BROWSER_SRC_DIR)/PagePack/PagePackMatcher.m \
                   $(BROWSER_SRC_DIR)/PagePack/PagePackStore.m \
                   $(BROWSER_SRC_DIR)/PagePack/PagePackSettings.m \
                   $(BROWSER_SRC_DIR)/PagePack/PagePackInjector.m \
                   $(BROWSER_SRC_DIR)/PagePack/PagePackSidebarController.m \
                   $(BROWSER_SRC_DIR)/PagePack/PagePackSeedInstaller.m \
                   $(BROWSER_SRC_DIR)/PagePack/MeoMapAlignTileBridge.m \
                   $(BROWSER_SRC_DIR)/Scraper/BrowserScraperModels.m \
                   $(BROWSER_SRC_DIR)/Scraper/BrowserScraperSettings.m \
                   $(BROWSER_SRC_DIR)/Scraper/BrowserScraperRecipeStore.m \
                   $(BROWSER_SRC_DIR)/Scraper/BrowserScraperElementPicker.m \
                   $(BROWSER_SRC_DIR)/Scraper/BrowserScraperCandidateOverlay.m \
                   $(BROWSER_SRC_DIR)/Scraper/BrowserScraperMessageHub.m \
                   $(BROWSER_SRC_DIR)/Scraper/BrowserScraperDetector.m \
                   $(BROWSER_SRC_DIR)/Scraper/BrowserScraperValueTransform.m \
                   $(BROWSER_SRC_DIR)/Scraper/BrowserScraperPaginationDriver.m \
                   $(BROWSER_SRC_DIR)/Scraper/BrowserScraperExcelWriter.m \
                   $(BROWSER_SRC_DIR)/Scraper/BrowserScraperMySQLWriter.m \
                   $(BROWSER_SRC_DIR)/Scraper/BrowserScraperEngine.m \
                   $(BROWSER_SRC_DIR)/Scraper/BrowserScraperAPIRunner.m \
                   $(BROWSER_SRC_DIR)/Scraper/BrowserScraperScheduleManager.m \
                   $(BROWSER_SRC_DIR)/Scraper/BrowserScraperFeedPreferences.m \
                   $(BROWSER_SRC_DIR)/Scraper/BrowserScraperFeedHTTPServer.m \
                   $(BROWSER_SRC_DIR)/Scraper/BrowserScraperRSSWriter.m \
                   $(BROWSER_SRC_DIR)/Scraper/BrowserScraperFeedService.m \
                   $(BROWSER_SRC_DIR)/Scraper/BrowserScraperSidebarController.m \
                   $(BROWSER_SRC_DIR)/AIBridge/AIBridgePreferences.m \
                   $(BROWSER_SRC_DIR)/AIBridge/AIBridgeRegistry.m \
                   $(BROWSER_SRC_DIR)/AIBridge/AIBridgeDOMProvider.m \
                   $(BROWSER_SRC_DIR)/AIBridge/AIBridgeJobQueue.m \
                   $(BROWSER_SRC_DIR)/AIBridge/AIBridgeHTTPServer.m \
                   $(BROWSER_SRC_DIR)/AIBridge/AIBridgeUpstreamClient.m \
                   $(BROWSER_SRC_DIR)/AIBridge/AIBridgeToolSimulator.m \
                   $(BROWSER_SRC_DIR)/AIBridge/AIBridgeService.m \
                   $(BROWSER_SRC_DIR)/AIBridge/AIBridgeSidebarController.m \
                   $(BROWSER_SRC_DIR)/AIAssistant/AIAssistantSession.m \
                   $(BROWSER_SRC_DIR)/AIAssistant/AIAssistantSessionStore.m \
                   $(BROWSER_SRC_DIR)/AIAssistant/AIAssistantCitation.m \
                   $(BROWSER_SRC_DIR)/AIAssistant/AIAssistantHistoryPanel.m \
                   $(BROWSER_SRC_DIR)/AIAssistant/BrowserAIAssistantPreferences.m \
                   $(BROWSER_SRC_DIR)/AIAssistant/BrowserAIAssistantPrompts.m \
                   $(BROWSER_SRC_DIR)/AIAssistant/BrowserAIAssistantClient.m \
                   $(BROWSER_SRC_DIR)/AIAssistant/BrowserAIAssistantChatPanel.m \
                   $(BROWSER_SRC_DIR)/AIAssistant/BrowserAIAssistantSidebarController.m \
                   $(BROWSER_SRC_DIR)/AIAssistant/Skills/MeoSkill.m \
                   $(BROWSER_SRC_DIR)/AIAssistant/Skills/MeoSkillStore.m \
                   $(BROWSER_SRC_DIR)/AIAssistant/Skills/MeoSkillMarketItem.m \
                   $(BROWSER_SRC_DIR)/AIAssistant/Skills/MeoSkillSecurityScanner.m \
                   $(BROWSER_SRC_DIR)/AIAssistant/Skills/MeoSkillZIPExtractor.m \
                   $(BROWSER_SRC_DIR)/AIAssistant/Skills/MeoSkillGitHubCuratedProvider.m \
                   $(BROWSER_SRC_DIR)/AIAssistant/Skills/MeoSkillBaseHTTPProvider.m \
                   $(BROWSER_SRC_DIR)/AIAssistant/Skills/MeoSkillMarketCatalog.m \
                   $(BROWSER_SRC_DIR)/AIAssistant/Skills/MeoSkillRecipeBridge.m \
                   $(BROWSER_SRC_DIR)/AIAssistant/Skills/MeoSkillRecommender.m \
                   $(BROWSER_SRC_DIR)/AIAssistant/Skills/BrowserAIAssistantSkillsPanel.m \
                   $(BROWSER_SRC_DIR)/AIAssistant/Tasks/MeoTask.m \
                   $(BROWSER_SRC_DIR)/AIAssistant/Tasks/MeoTaskRun.m \
                   $(BROWSER_SRC_DIR)/AIAssistant/Tasks/MeoTaskStore.m \
                   $(BROWSER_SRC_DIR)/AIAssistant/Tasks/MeoTaskReminderHandler.m \
                   $(BROWSER_SRC_DIR)/AIAssistant/Tasks/MeoTaskScraperHandler.m \
                   $(BROWSER_SRC_DIR)/AIAssistant/Tasks/MeoTaskSkillHandler.m \
                   $(BROWSER_SRC_DIR)/AIAssistant/Tasks/MeoTaskRecipeHandler.m \
                   $(BROWSER_SRC_DIR)/AIAssistant/Tasks/MeoTaskTabOpenHandler.m \
                   $(BROWSER_SRC_DIR)/AIAssistant/Tasks/MeoTaskUIBridge.m \
                   $(BROWSER_SRC_DIR)/AIAssistant/Tasks/MeoTaskNotifier.m \
                   $(BROWSER_SRC_DIR)/AIAssistant/Tasks/MeoTaskRunner.m \
                   $(BROWSER_SRC_DIR)/AIAssistant/Tasks/MeoTaskScheduler.m \
                   $(BROWSER_SRC_DIR)/AIAssistant/Tasks/BrowserAIAssistantTasksPanel.m \
                   $(BROWSER_SRC_DIR)/AIAssistant/PageContext/AIPageContextBundle.m \
                   $(BROWSER_SRC_DIR)/AIAssistant/PageContext/AIPageContextResource.m \
                   $(BROWSER_SRC_DIR)/AIAssistant/PageContext/AIPageContextStore.m \
                   $(BROWSER_SRC_DIR)/AIAssistant/PageContext/AIPageContextRecipe.m \
                   $(BROWSER_SRC_DIR)/AIAssistant/PageContext/AIPageContextRecipeStore.m \
                   $(BROWSER_SRC_DIR)/AIAssistant/PageContext/AIPageContextRecipeEditorController.m \
                   $(BROWSER_SRC_DIR)/AIAssistant/PageContext/AIPageContextCapturer.m \
                   $(BROWSER_SRC_DIR)/AIAssistant/PageContext/AIPageContextPromptBuilder.m \
                   $(BROWSER_SRC_DIR)/AIAssistant/PageContext/AIPageContextBundleExporter.m \
                   $(BROWSER_SRC_DIR)/AIAssistant/PageContext/AIPageContextScraperBridge.m \
                   $(BROWSER_SRC_DIR)/FindInPage/BrowserFindSession.m \
                   $(BROWSER_SRC_DIR)/FindInPage/BrowserFindEngine.m \
                   $(BROWSER_SRC_DIR)/FindInPage/BrowserFindBarView.m \
                   $(BROWSER_SRC_DIR)/FindInPage/BrowserFindBarController.m \
                   $(BROWSER_SRC_DIR)/TabOverview/BrowserTabThumbnailCache.m \
                   $(BROWSER_SRC_DIR)/TabOverview/BrowserTabOverviewCardView.m \
                   $(BROWSER_SRC_DIR)/TabOverview/BrowserTabOverviewView.m \
                   $(BROWSER_SRC_DIR)/TabOverview/BrowserTabOverviewController.m \
                   $(BROWSER_SRC_DIR)/LoginAssist/LoginRecipe.m \
                   $(BROWSER_SRC_DIR)/LoginAssist/MeoSiteMatch.m \
                   $(BROWSER_SRC_DIR)/LoginAssist/LoginRecipeStore.m \
                   $(BROWSER_SRC_DIR)/LoginAssist/LoginCredentialStore.m \
                   $(BROWSER_SRC_DIR)/LoginAssist/LoginRunner.m \
                   $(BROWSER_SRC_DIR)/LoginAssist/FormMemo/FormMemo.m \
                   $(BROWSER_SRC_DIR)/LoginAssist/FormMemo/FormMemoStore.m \
                   $(BROWSER_SRC_DIR)/LoginAssist/FormMemo/FormMemoRunner.m \
                   $(BROWSER_SRC_DIR)/LoginAssist/FormMemo/FormMemoPreferences.m \
                   $(BROWSER_SRC_DIR)/LoginAssist/FormMemo/FormMemoInlineDetector.m \
                   $(BROWSER_SRC_DIR)/LoginAssist/FormMemo/FormMemoPageSaveCoordinator.m \
                   $(BROWSER_SRC_DIR)/LoginAssist/AssistSidebar/AssistSidebarSettings.m \
                   $(BROWSER_SRC_DIR)/LoginAssist/AssistSidebar/AssistSidebarController.m \
                   $(BROWSER_SRC_DIR)/LoginAssist/AssistSidebar/AssistSidebarMemoEditor.m \
                   $(BROWSER_SRC_DIR)/LoginAssist/AssistSidebar/AssistSidebarRecipeEditor.m \
                   $(BROWSER_SRC_DIR)/LoginAssist/OTPInbox.m \
                   $(BROWSER_SRC_DIR)/LoginAssist/Companion/CompanionPairingStore.m \
                   $(BROWSER_SRC_DIR)/LoginAssist/Companion/CompanionBonjourServer.m \
                   $(BROWSER_SRC_DIR)/LoginAssist/Companion/CompanionPhoneDiscovery.m \
                   $(BROWSER_SRC_DIR)/LoginAssist/Companion/CompanionChannel.m \
                   $(BROWSER_SRC_DIR)/LoginAssist/Companion/CompanionLinkUI.m \
                   $(BROWSER_SRC_DIR)/LoginAssist/Companion/PhoneNotificationSettings.m \
                   $(BROWSER_SRC_DIR)/LoginAssist/Companion/PhoneNotificationInboxSettings.m \
                   $(BROWSER_SRC_DIR)/LoginAssist/Companion/PhoneNotificationItem.m \
                   $(BROWSER_SRC_DIR)/LoginAssist/Companion/PhoneNotificationInboxStore.m \
                   $(BROWSER_SRC_DIR)/LoginAssist/Companion/PhoneNotificationSidebarController.m \
                   $(BROWSER_SRC_DIR)/LoginAssist/Companion/PhoneChatModels.m \
                   $(BROWSER_SRC_DIR)/LoginAssist/Companion/PhoneChatStore.m \
                   $(BROWSER_SRC_DIR)/LoginAssist/Companion/PhoneChatWindowController.m \
                   $(BROWSER_SRC_DIR)/LoginAssist/Companion/PhoneAppIconCache.m \
                   $(BROWSER_SRC_DIR)/LoginAssist/Companion/PhoneNotificationPresenter.m \
                   $(BROWSER_SRC_DIR)/LoginAssist/Companion/CallAlertSettings.m \
                   $(BROWSER_SRC_DIR)/LoginAssist/Companion/CallAlertPresenter.m \
                   $(BROWSER_SRC_DIR)/LoginAssist/Companion/CallAlertBannerController.m \
                   $(BROWSER_SRC_DIR)/LoginAssist/Companion/PhoneRuleClassifier.m \
                   $(BROWSER_SRC_DIR)/LoginAssist/Companion/PhonePolicyStore.m \
                   $(BROWSER_SRC_DIR)/LoginAssist/Companion/PhonePolicyPanelController.m \
                   $(BROWSER_SRC_DIR)/LoginAssist/Companion/CompanionSyncSettings.m \
                   $(BROWSER_SRC_DIR)/LoginAssist/Companion/CompanionShortcutSync.m \
                   $(BROWSER_SRC_DIR)/LoginAssist/Companion/CompanionBrowseSyncStore.m \
                   $(BROWSER_SRC_DIR)/SyncCore/SyncKind.m \
                   $(BROWSER_SRC_DIR)/SyncCore/SyncRecord.m \
                   $(BROWSER_SRC_DIR)/SyncCore/SyncDevice.m \
                   $(BROWSER_SRC_DIR)/SyncCore/SyncMerger.m \
                   $(BROWSER_SRC_DIR)/SyncCore/SyncShortcutBridge.m \
                   $(BROWSER_SRC_DIR)/SyncCore/SyncFormMemoBridge.m \
                   $(BROWSER_SRC_DIR)/SyncCore/SyncLoginAssistBridge.m \
                   $(BROWSER_SRC_DIR)/ServerSync/ServerSyncSettings.m \
                   $(BROWSER_SRC_DIR)/ServerSync/ServerSyncKeychain.m \
                   $(BROWSER_SRC_DIR)/ServerSync/ServerSyncAPIClient.m \
                   $(BROWSER_SRC_DIR)/ServerSync/ServerSyncAuth.m \
                   $(BROWSER_SRC_DIR)/ServerSync/ServerSyncTransport.m \
                   $(BROWSER_SRC_DIR)/ServerSync/ServerSyncEngine.m \
                   $(BROWSER_SRC_DIR)/LoginAssist/LoginAssistScriptMessageProxy.m \
                   $(BROWSER_SRC_DIR)/LoginAssist/LoginElementPicker.m \
                   $(BROWSER_SRC_DIR)/LoginAssist/LoginAssistController.m \
                   $(BROWSER_SRC_DIR)/LoginAssist/BrowserLoginAssistSettingsWindowController.m \
                   $(BROWSER_SRC_DIR)/LoginAssist/LoginFormDetector.m \
                   $(BROWSER_SRC_DIR)/LoginAssist/LoginAssistPreferences.m \
                   $(BROWSER_SRC_DIR)/LoginAssist/LoginFieldSaveCoordinator.m \
                   $(BROWSER_SRC_DIR)/LoginAssist/SystemPasswordBridge.m \
                   $(BROWSER_SRC_DIR)/LoginAssist/SaveRecipePromptCoordinator.m \
                   $(BROWSER_SRC_DIR)/CaptchaAssist/CaptchaDetection.m \
                   $(BROWSER_SRC_DIR)/CaptchaAssist/CaptchaAssistPreferences.m \
                   $(BROWSER_SRC_DIR)/CaptchaAssist/CaptchaDetector.m \
                   $(BROWSER_SRC_DIR)/CaptchaAssist/CaptchaCaptureService.m \
                   $(BROWSER_SRC_DIR)/CaptchaAssist/CaptchaSessionLog.m \
                   $(BROWSER_SRC_DIR)/CaptchaAssist/CaptchaAssistPanel.m \
                   $(BROWSER_SRC_DIR)/CaptchaAssist/CaptchaAssistController.m \
                   $(BROWSER_SRC_DIR)/CaptchaAssist/CaptchaHelperBridge.m \
                   $(BROWSER_SRC_DIR)/CaptchaAssist/MathCaptchaAdapter.m \
                   $(BROWSER_SRC_DIR)/CaptchaAssist/OCRCaptchaAdapter.m \
                   $(BROWSER_SRC_DIR)/CaptchaAssist/CaptchaActor.m \
                   $(BROWSER_SRC_DIR)/CaptchaAssist/CaptchaPipeline.m \
                   $(SBKIT_DIR)/SBApplicationMenus.m \
                   $(SBKIT_DIR)/SBTextInputConfiguration.m \
                   $(SBKIT_DIR)/SBTextFieldLayout.m \
                   $(SBKIT_DIR)/SBTextField.m \
                   $(SBKIT_DIR)/SBSecureTextField.m \
                   $(SBKIT_DIR)/SBTextView.m
XIB_SRC := $(SRC_DIR)/MainWindow.xib
NIB_OUT := $(RES_DIR)/MainWindow.nib
APP_BUNDLE := $(BUILD_DIR)/$(APP_NAME).app
BROWSER_BUNDLE := $(BUILD_DIR)/$(BROWSER_BUNDLE_NAME).app
BROWSER_ENTITLEMENTS := $(BROWSER_SRC_DIR)/MeoBrowser.entitlements
BINARY := $(APP_BUNDLE)/Contents/MacOS/$(APP_NAME)
BROWSER_BINARY := $(BROWSER_BUNDLE)/Contents/MacOS/$(BROWSER_EXECUTABLE)

SDK_PATH := $(shell xcrun --show-sdk-path 2>/dev/null)
CC := clang
CFLAGS := -Wall -Wextra -O2 -fobjc-arc -I$(SRC_DIR)

# MEO_INJECT=1：-O0 + -interposable，供 InjectionIII 方法级热替换（需安装 InjectionIII.app）
MEO_INJECT ?= 0
BROWSER_OPT := -O2
BROWSER_INJECT_CFLAGS :=
BROWSER_INJECT_LDFLAGS :=
ifeq ($(MEO_INJECT),1)
BROWSER_OPT := -O0 -g
BROWSER_INJECT_CFLAGS := -DMEO_ENABLE_INJECTION=1
BROWSER_INJECT_LDFLAGS := -Xlinker -interposable
endif

BROWSER_CFLAGS := -Wall -Wextra $(BROWSER_OPT) -fobjc-arc $(BROWSER_INJECT_CFLAGS) -DMEO_ENABLE_PRIVATE_INSPECTOR_SHOW=$(MEO_ENABLE_PRIVATE_INSPECTOR_SHOW) -DMEO_ENABLE_PRIVATE_RESOURCE_LOAD=$(MEO_ENABLE_PRIVATE_RESOURCE_LOAD) -I$(BROWSER_SRC_DIR) -I$(BROWSER_SRC_DIR)/Tabs -I$(BROWSER_SRC_DIR)/ChromeActions -I$(BROWSER_SRC_DIR)/AfkMode -I$(BROWSER_SRC_DIR)/PresentationFullscreen -I$(BROWSER_SRC_DIR)/AutoScroll -I$(BROWSER_SRC_DIR)/WindowLayout -I$(BROWSER_SRC_DIR)/SplitView -I$(BROWSER_SRC_DIR)/TransparentMode -I$(BROWSER_SRC_DIR)/NewTab -I$(BROWSER_SRC_DIR)/AddressBar -I$(BROWSER_SRC_DIR)/Downloads -I$(BROWSER_SRC_DIR)/History -I$(BROWSER_SRC_DIR)/PagePack -I$(BROWSER_SRC_DIR)/Scraper -I$(BROWSER_SRC_DIR)/AIBridge -I$(BROWSER_SRC_DIR)/AIAssistant -I$(BROWSER_SRC_DIR)/AIAssistant/PageContext -I$(BROWSER_SRC_DIR)/AIAssistant/Skills -I$(BROWSER_SRC_DIR)/AIAssistant/Tasks -I$(BROWSER_SRC_DIR)/FindInPage -I$(BROWSER_SRC_DIR)/TabOverview -I$(BROWSER_SRC_DIR)/Favicon -I$(BROWSER_SRC_DIR)/LoginAssist -I$(BROWSER_SRC_DIR)/LoginAssist/FormMemo -I$(BROWSER_SRC_DIR)/LoginAssist/AssistSidebar -I$(BROWSER_SRC_DIR)/LoginAssist/Companion -I$(BROWSER_SRC_DIR)/CaptchaAssist -I$(BROWSER_SRC_DIR)/Security -I$(BROWSER_SRC_DIR)/Privacy -I$(BROWSER_SRC_DIR)/Developer -I$(BROWSER_SRC_DIR)/NetworkMonitor -I$(BROWSER_SRC_DIR)/Navigation -I$(BROWSER_SRC_DIR)/Proxy -I$(BROWSER_SRC_DIR)/Feed -I$(BROWSER_SRC_DIR)/SyncCore -I$(BROWSER_SRC_DIR)/ServerSync -I$(BROWSER_SRC_DIR)/Translation -I$(SBKIT_DIR)
LDFLAGS := -framework Cocoa -framework Foundation
BROWSER_LDFLAGS := -framework Cocoa -framework Foundation -framework WebKit -framework QuartzCore -framework ImageIO -framework Security -framework AuthenticationServices -framework Network -framework UserNotifications -framework CoreLocation -framework UniformTypeIdentifiers -framework Carbon $(BROWSER_INJECT_LDFLAGS)

# 增量编译：每个 .m → build/obj/browser/.../*.o
BROWSER_OBJ_DIR := $(BUILD_DIR)/obj/browser
BROWSER_OBJECTS := $(patsubst %.m,$(BROWSER_OBJ_DIR)/%.o,$(BROWSER_SOURCES))
BROWSER_DEPFILES := $(BROWSER_OBJECTS:%.o=%.d)
BROWSER_RES_STAMP := $(BROWSER_RES_DIR)/.res-stamp
BROWSER_JOBS := $(shell sysctl -n hw.ncpu 2>/dev/null || echo 4)

# Open-source ibtool (works without full Xcode); Apple ibtool preferred if available
IBTOOL_PY := tools/ibtool
IBTOOL_APP := $(shell xcrun --find ibtool 2>/dev/null || true)

define WRITE_INFO_PLIST
	@echo '<?xml version="1.0" encoding="UTF-8"?>' > $(1)/Contents/Info.plist
	@echo '<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">' >> $(1)/Contents/Info.plist
	@echo '<plist version="1.0"><dict>' >> $(1)/Contents/Info.plist
	@echo '  <key>CFBundleExecutable</key><string>$(2)</string>' >> $(1)/Contents/Info.plist
	@echo '  <key>CFBundleIdentifier</key><string>com.example.$(2)</string>' >> $(1)/Contents/Info.plist
	@echo '  <key>CFBundleName</key><string>$(2)</string>' >> $(1)/Contents/Info.plist
	@echo '  <key>CFBundlePackageType</key><string>APPL</string>' >> $(1)/Contents/Info.plist
	@echo '  <key>CFBundleShortVersionString</key><string>1.0</string>' >> $(1)/Contents/Info.plist
	@echo '  <key>LSMinimumSystemVersion</key><string>11.0</string>' >> $(1)/Contents/Info.plist
	@echo '  <key>NSHighResolutionCapable</key><true/>' >> $(1)/Contents/Info.plist
	@echo '  <key>NSMainNibFile</key><string></string>' >> $(1)/Contents/Info.plist
	@echo '  <key>NSPrincipalClass</key><string>NSApplication</string>' >> $(1)/Contents/Info.plist
	@echo '</dict></plist>' >> $(1)/Contents/Info.plist
endef

define WRITE_BROWSER_INFO_PLIST
	@echo '<?xml version="1.0" encoding="UTF-8"?>' > $(1)/Contents/Info.plist
	@echo '<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">' >> $(1)/Contents/Info.plist
	@echo '<plist version="1.0"><dict>' >> $(1)/Contents/Info.plist
	@echo '  <key>CFBundleExecutable</key><string>$(2)</string>' >> $(1)/Contents/Info.plist
	@echo '  <key>CFBundleIdentifier</key><string>com.example.MeoBrowser</string>' >> $(1)/Contents/Info.plist
	@echo '  <key>CFBundleName</key><string>$(3)</string>' >> $(1)/Contents/Info.plist
	@echo '  <key>CFBundleDisplayName</key><string>$(3)</string>' >> $(1)/Contents/Info.plist
	@echo '  <key>CFBundleIconFile</key><string>$(BROWSER_ICON_NAME)</string>' >> $(1)/Contents/Info.plist
	@echo '  <key>CFBundlePackageType</key><string>APPL</string>' >> $(1)/Contents/Info.plist
	@echo '  <key>CFBundleShortVersionString</key><string>1.0</string>' >> $(1)/Contents/Info.plist
	@echo '  <key>LSMinimumSystemVersion</key><string>11.0</string>' >> $(1)/Contents/Info.plist
	@echo '  <key>NSHighResolutionCapable</key><true/>' >> $(1)/Contents/Info.plist
	@echo '  <key>NSMainNibFile</key><string></string>' >> $(1)/Contents/Info.plist
	@echo '  <key>NSPrincipalClass</key><string>MeoApplication</string>' >> $(1)/Contents/Info.plist
	@echo '  <key>LSApplicationCategoryType</key><string>public.app-category.productivity</string>' >> $(1)/Contents/Info.plist
	@echo '  <key>CFBundleURLTypes</key>' >> $(1)/Contents/Info.plist
	@echo '  <array>' >> $(1)/Contents/Info.plist
	@echo '    <dict>' >> $(1)/Contents/Info.plist
	@echo '      <key>CFBundleTypeRole</key><string>Viewer</string>' >> $(1)/Contents/Info.plist
	@echo '      <key>CFBundleURLName</key><string>Web site URL</string>' >> $(1)/Contents/Info.plist
	@echo '      <key>CFBundleURLSchemes</key>' >> $(1)/Contents/Info.plist
	@echo '      <array><string>http</string><string>https</string></array>' >> $(1)/Contents/Info.plist
	@echo '    </dict>' >> $(1)/Contents/Info.plist
	@echo '    <dict>' >> $(1)/Contents/Info.plist
	@echo '      <key>CFBundleTypeRole</key><string>Viewer</string>' >> $(1)/Contents/Info.plist
	@echo '      <key>CFBundleURLName</key><string>MeoBrowser AI</string>' >> $(1)/Contents/Info.plist
	@echo '      <key>CFBundleURLSchemes</key>' >> $(1)/Contents/Info.plist
	@echo '      <array><string>meobrowser</string></array>' >> $(1)/Contents/Info.plist
	@echo '    </dict>' >> $(1)/Contents/Info.plist
	@echo '  </array>' >> $(1)/Contents/Info.plist
	@echo '  <key>CFBundleDocumentTypes</key>' >> $(1)/Contents/Info.plist
	@echo '  <array>' >> $(1)/Contents/Info.plist
	@echo '    <dict>' >> $(1)/Contents/Info.plist
	@echo '      <key>CFBundleTypeName</key><string>HTML Document</string>' >> $(1)/Contents/Info.plist
	@echo '      <key>CFBundleTypeRole</key><string>Viewer</string>' >> $(1)/Contents/Info.plist
	@echo '      <key>LSHandlerRank</key><string>Default</string>' >> $(1)/Contents/Info.plist
	@echo '      <key>LSItemContentTypes</key>' >> $(1)/Contents/Info.plist
	@echo '      <array>' >> $(1)/Contents/Info.plist
	@echo '        <string>public.html</string>' >> $(1)/Contents/Info.plist
	@echo '        <string>public.xhtml</string>' >> $(1)/Contents/Info.plist
	@echo '      </array>' >> $(1)/Contents/Info.plist
	@echo '      <key>CFBundleTypeExtensions</key>' >> $(1)/Contents/Info.plist
	@echo '      <array>' >> $(1)/Contents/Info.plist
	@echo '        <string>html</string>' >> $(1)/Contents/Info.plist
	@echo '        <string>htm</string>' >> $(1)/Contents/Info.plist
	@echo '        <string>xhtml</string>' >> $(1)/Contents/Info.plist
	@echo '      </array>' >> $(1)/Contents/Info.plist
	@echo '    </dict>' >> $(1)/Contents/Info.plist
	@echo '  </array>' >> $(1)/Contents/Info.plist
	@# ATS：不要同时写 NSAllowsArbitraryLoadsInWebContent，否则 macOS 会忽略 NSAllowsArbitraryLoads，原生 http 注册会失败
	@echo '  <key>NSAppTransportSecurity</key>' >> $(1)/Contents/Info.plist
	@echo '  <dict>' >> $(1)/Contents/Info.plist
	@echo '    <key>NSAllowsArbitraryLoads</key><true/>' >> $(1)/Contents/Info.plist
	@echo '  </dict>' >> $(1)/Contents/Info.plist
	@echo '  <key>NSLocalNetworkUsageDescription</key>' >> $(1)/Contents/Info.plist
	@echo '  <string>登录助手通过局域网与手机 Companion 配对，以自动填入短信验证码。</string>' >> $(1)/Contents/Info.plist
	@echo '  <key>NSBonjourServices</key>' >> $(1)/Contents/Info.plist
	@echo '  <array><string>_meologin._tcp</string><string>_meocompanion._tcp</string></array>' >> $(1)/Contents/Info.plist
	@echo '  <key>NSCameraUsageDescription</key>' >> $(1)/Contents/Info.plist
	@echo '  <string>网页可请求使用摄像头进行视频通话或拍照。</string>' >> $(1)/Contents/Info.plist
	@echo '  <key>NSMicrophoneUsageDescription</key>' >> $(1)/Contents/Info.plist
	@echo '  <string>网页可请求使用麦克风进行语音通话或录音。</string>' >> $(1)/Contents/Info.plist
	@echo '  <key>NSLocationWhenInUseUsageDescription</key>' >> $(1)/Contents/Info.plist
	@echo '  <string>网页可请求在使用期间访问你的位置。</string>' >> $(1)/Contents/Info.plist
	@echo '</dict></plist>' >> $(1)/Contents/Info.plist
endef

.PHONY: all browser clean run run-browser install-browser watch-browser live-browser stats stats-browser stats-all verify setup-tools test-ai-bridge-tools test-ai-bridge-poll

all: $(BINARY) $(NIB_OUT)

test-ai-bridge-poll: | $(BUILD_DIR)
	$(CC) -fobjc-arc -fblocks -I$(BROWSER_SRC_DIR)/AIBridge Tests/ai_bridge_poll_test.m \
		$(BROWSER_SRC_DIR)/AIBridge/AIBridgeDOMProvider.m -framework Foundation -framework WebKit \
		-o $(BUILD_DIR)/ai_bridge_poll_test
	$(BUILD_DIR)/ai_bridge_poll_test

$(BINARY): $(SOURCES) | $(BUILD_DIR)
	mkdir -p $(APP_BUNDLE)/Contents/MacOS
	$(CC) $(CFLAGS) -isysroot $(SDK_PATH) $(SOURCES) $(LDFLAGS) -o $(BINARY)
	$(call WRITE_INFO_PLIST,$(APP_BUNDLE),$(APP_NAME))

browser:
	@$(MAKE) -j$(BROWSER_JOBS) $(BROWSER_BINARY)

$(BROWSER_OBJ_DIR)/%.o: %.m
	@mkdir -p $(dir $@)
	$(CC) $(BROWSER_CFLAGS) -MMD -MP -MF $(@:.o=.d) -isysroot $(SDK_PATH) -c $< -o $@

$(BROWSER_RES_STAMP): $(BROWSER_ICON_SRC) \
		$(BROWSER_SRC_DIR)/Resources/StatusItem/MeoBrowserStatusItemTemplate.png \
		$(BROWSER_SRC_DIR)/Resources/StatusItem/MeoBrowserStatusItemTemplate@2x.png \
		$(BROWSER_SRC_DIR)/Resources/StatusItem/MeoBrowserStatusItemTemplate-1024.png \
		$(BROWSER_SRC_DIR)/Resources/StatusItem/MeoBrowserStatusItemSolidTemplate.png \
		$(BROWSER_SRC_DIR)/Resources/StatusItem/MeoBrowserStatusItemSolidTemplate@2x.png \
		$(BROWSER_SRC_DIR)/Resources/StatusItem/MeoBrowserStatusItemSolidTemplate-1024.png \
		$(BROWSER_SRC_DIR)/LoginAssist/login-assist-test.html \
		$(BROWSER_SRC_DIR)/LoginAssist/FormMemo/form-memo-test.html \
		$(BROWSER_SRC_DIR)/CaptchaAssist/captcha-assist-test.html \
		$(BROWSER_SRC_DIR)/FindInPage/Resources/find-in-page.js \
		$(BROWSER_SRC_DIR)/Translation/Resources/page-translation.js \
		$(BROWSER_SRC_DIR)/SplitView/Resources/split-sync.js \
		$(BROWSER_SRC_DIR)/TransparentMode/Resources/transparent-mode-style.js \
		$(BROWSER_SRC_DIR)/Resources/PhoneRules/simple_rules.json \
		$(BROWSER_SRC_DIR)/CaptchaAssist/helpers/captcha_helper.py \
		$(BROWSER_SRC_DIR)/AIBridge/Spike/runtime.js \
		$(BROWSER_SRC_DIR)/AIBridge/Spike/adapters/mock.js \
		$(BROWSER_SRC_DIR)/AIBridge/Spike/adapters/deepseek.js \
		$(BROWSER_SRC_DIR)/AIBridge/Spike/adapters/kimi.js \
		$(BROWSER_SRC_DIR)/AIBridge/Spike/adapters/iwencai.js \
		$(BROWSER_SRC_DIR)/AIBridge/Spike/adapters/doubao.js \
		$(BROWSER_SRC_DIR)/AIBridge/Spike/adapters/gemini.js \
		$(BROWSER_SRC_DIR)/AIBridge/Spike/adapters/chatgpt.js \
		$(BROWSER_SRC_DIR)/AIBridge/Spike/mock-chat.html \
		$(BROWSER_SRC_DIR)/AIAssistant/Resources/chat.html \
		$(BROWSER_SRC_DIR)/AIAssistant/PageContext/Resources/meo-page-context.js \
		$(BROWSER_SRC_DIR)/AIAssistant/Skills/Resources/meo-skills-curated.json \
		$(BROWSER_SRC_DIR)/PagePack/BundledPacks/maps-overlay-calibration/manifest.json \
		$(BROWSER_SRC_DIR)/PagePack/BundledPacks/maps-overlay-calibration/pack-identity.js \
		$(BROWSER_SRC_DIR)/PagePack/BundledPacks/maps-overlay-calibration/overlay-calibration.js \
		$(BROWSER_SRC_DIR)/PagePack/BundledPacks/maps-overlay-calibration/overlay-calibration.css \
		$(BROWSER_SRC_DIR)/PagePack/BundledPacks/maps-overlay-calibration/leaflet.js \
		$(BROWSER_SRC_DIR)/PagePack/BundledPacks/maps-overlay-calibration/leaflet.css \
		$(BROWSER_SRC_DIR)/PagePack/BundledPacks/earth-overlay-calibration/manifest.json \
		$(BROWSER_SRC_DIR)/PagePack/BundledPacks/earth-overlay-calibration/pack-identity.js \
		$(BROWSER_SRC_DIR)/PagePack/BundledPacks/nytimes-paywall-remover/manifest.json \
		$(BROWSER_SRC_DIR)/PagePack/BundledPacks/nytimes-paywall-remover/nytimes-paywall.css \
		$(BROWSER_SRC_DIR)/PagePack/BundledPacks/nytimes-paywall-remover/nytimes-paywall.js \
		$(BROWSER_SRC_DIR)/PagePack/BundledPacks/bloomberg-paywall-remover/manifest.json \
		$(BROWSER_SRC_DIR)/PagePack/BundledPacks/bloomberg-paywall-remover/bloomberg-paywall.css \
		$(BROWSER_SRC_DIR)/PagePack/BundledPacks/bloomberg-paywall-remover/bloomberg-paywall.js \
		$(BROWSER_SRC_DIR)/PagePack/BundledPacks/bloomberg-paywall-remover/bloomberg-reader.css \
		$(BROWSER_SRC_DIR)/PagePack/BundledPacks/bloomberg-paywall-remover/bloomberg-reader.js \
		$(BROWSER_SRC_DIR)/PagePack/BundledPacks/bloomberg-reader-mode/manifest.json \
		$(BROWSER_SRC_DIR)/PagePack/BundledPacks/bloomberg-reader-mode/bloomberg-reader.css \
		$(BROWSER_SRC_DIR)/PagePack/BundledPacks/bloomberg-reader-mode/bloomberg-reader.js \
		$(BROWSER_SRC_DIR)/PagePack/BundledPacks/weread-export/manifest.json \
		$(BROWSER_SRC_DIR)/PagePack/BundledPacks/weread-export/weread-export.js \
		| $(BUILD_DIR)
	mkdir -p $(BROWSER_BUNDLE)/Contents/MacOS $(BROWSER_RES_DIR)
	$(call WRITE_BROWSER_INFO_PLIST,$(BROWSER_BUNDLE),$(BROWSER_EXECUTABLE),$(BROWSER_DISPLAY_NAME))
	cp "$(BROWSER_ICON_SRC)" "$(BROWSER_RES_DIR)/$(BROWSER_ICON_NAME).icns"
	mkdir -p "$(BROWSER_RES_DIR)/StatusItem"
	cp "$(BROWSER_SRC_DIR)/Resources/StatusItem/MeoBrowserStatusItemTemplate.png" "$(BROWSER_RES_DIR)/StatusItem/MeoBrowserStatusItemTemplate.png"
	cp "$(BROWSER_SRC_DIR)/Resources/StatusItem/MeoBrowserStatusItemTemplate@2x.png" "$(BROWSER_RES_DIR)/StatusItem/MeoBrowserStatusItemTemplate@2x.png"
	cp "$(BROWSER_SRC_DIR)/Resources/StatusItem/MeoBrowserStatusItemTemplate-1024.png" "$(BROWSER_RES_DIR)/StatusItem/MeoBrowserStatusItemTemplate-1024.png"
	cp "$(BROWSER_SRC_DIR)/Resources/StatusItem/MeoBrowserStatusItemSolidTemplate.png" "$(BROWSER_RES_DIR)/StatusItem/MeoBrowserStatusItemSolidTemplate.png"
	cp "$(BROWSER_SRC_DIR)/Resources/StatusItem/MeoBrowserStatusItemSolidTemplate@2x.png" "$(BROWSER_RES_DIR)/StatusItem/MeoBrowserStatusItemSolidTemplate@2x.png"
	cp "$(BROWSER_SRC_DIR)/Resources/StatusItem/MeoBrowserStatusItemSolidTemplate-1024.png" "$(BROWSER_RES_DIR)/StatusItem/MeoBrowserStatusItemSolidTemplate-1024.png"
	cp "$(BROWSER_SRC_DIR)/LoginAssist/login-assist-test.html" "$(BROWSER_RES_DIR)/login-assist-test.html"
	cp "$(BROWSER_SRC_DIR)/LoginAssist/FormMemo/form-memo-test.html" "$(BROWSER_RES_DIR)/form-memo-test.html"
	cp "$(BROWSER_SRC_DIR)/CaptchaAssist/captcha-assist-test.html" "$(BROWSER_RES_DIR)/captcha-assist-test.html"
	cp "$(BROWSER_SRC_DIR)/FindInPage/Resources/find-in-page.js" "$(BROWSER_RES_DIR)/find-in-page.js"
	cp "$(BROWSER_SRC_DIR)/Translation/Resources/page-translation.js" "$(BROWSER_RES_DIR)/page-translation.js"
	cp "$(BROWSER_SRC_DIR)/SplitView/Resources/split-sync.js" "$(BROWSER_RES_DIR)/split-sync.js"
	cp "$(BROWSER_SRC_DIR)/TransparentMode/Resources/transparent-mode-style.js" "$(BROWSER_RES_DIR)/transparent-mode-style.js"
	mkdir -p "$(BROWSER_RES_DIR)/PhoneRules"
	cp "$(BROWSER_SRC_DIR)/Resources/PhoneRules/simple_rules.json" "$(BROWSER_RES_DIR)/PhoneRules/simple_rules.json"
	mkdir -p "$(BROWSER_RES_DIR)/CaptchaAssist/helpers"
	cp "$(BROWSER_SRC_DIR)/CaptchaAssist/helpers/captcha_helper.py" "$(BROWSER_RES_DIR)/CaptchaAssist/helpers/captcha_helper.py"
	mkdir -p "$(BROWSER_RES_DIR)/AIBridge/Adapters"
	cp "$(BROWSER_SRC_DIR)/AIBridge/Spike/runtime.js" "$(BROWSER_RES_DIR)/AIBridge/runtime.js"
	cp "$(BROWSER_SRC_DIR)/AIBridge/Spike/adapters/mock.js" "$(BROWSER_RES_DIR)/AIBridge/Adapters/mock.js"
	cp "$(BROWSER_SRC_DIR)/AIBridge/Spike/adapters/deepseek.js" "$(BROWSER_RES_DIR)/AIBridge/Adapters/deepseek.js"
	cp "$(BROWSER_SRC_DIR)/AIBridge/Spike/adapters/kimi.js" "$(BROWSER_RES_DIR)/AIBridge/Adapters/kimi.js"
	cp "$(BROWSER_SRC_DIR)/AIBridge/Spike/adapters/iwencai.js" "$(BROWSER_RES_DIR)/AIBridge/Adapters/iwencai.js"
	cp "$(BROWSER_SRC_DIR)/AIBridge/Spike/adapters/doubao.js" "$(BROWSER_RES_DIR)/AIBridge/Adapters/doubao.js"
	cp "$(BROWSER_SRC_DIR)/AIBridge/Spike/adapters/gemini.js" "$(BROWSER_RES_DIR)/AIBridge/Adapters/gemini.js"
	cp "$(BROWSER_SRC_DIR)/AIBridge/Spike/adapters/chatgpt.js" "$(BROWSER_RES_DIR)/AIBridge/Adapters/chatgpt.js"
	cp "$(BROWSER_SRC_DIR)/AIBridge/Spike/mock-chat.html" "$(BROWSER_RES_DIR)/AIBridge/mock-chat.html"
	mkdir -p "$(BROWSER_RES_DIR)/AIAssistant"
	cp "$(BROWSER_SRC_DIR)/AIAssistant/Resources/chat.html" "$(BROWSER_RES_DIR)/AIAssistant/chat.html"
	cp "$(BROWSER_SRC_DIR)/AIAssistant/PageContext/Resources/meo-page-context.js" "$(BROWSER_RES_DIR)/AIAssistant/meo-page-context.js"
	cp "$(BROWSER_SRC_DIR)/AIAssistant/Skills/Resources/meo-skills-curated.json" "$(BROWSER_RES_DIR)/AIAssistant/meo-skills-curated.json"
	mkdir -p "$(BROWSER_RES_DIR)/BundledPacks/maps-overlay-calibration"
	cp "$(BROWSER_SRC_DIR)/PagePack/BundledPacks/maps-overlay-calibration/manifest.json" "$(BROWSER_RES_DIR)/BundledPacks/maps-overlay-calibration/manifest.json"
	cp "$(BROWSER_SRC_DIR)/PagePack/BundledPacks/maps-overlay-calibration/pack-identity.js" "$(BROWSER_RES_DIR)/BundledPacks/maps-overlay-calibration/pack-identity.js"
	cp "$(BROWSER_SRC_DIR)/PagePack/BundledPacks/maps-overlay-calibration/overlay-calibration.js" "$(BROWSER_RES_DIR)/BundledPacks/maps-overlay-calibration/overlay-calibration.js"
	cp "$(BROWSER_SRC_DIR)/PagePack/BundledPacks/maps-overlay-calibration/overlay-calibration.css" "$(BROWSER_RES_DIR)/BundledPacks/maps-overlay-calibration/overlay-calibration.css"
	cp "$(BROWSER_SRC_DIR)/PagePack/BundledPacks/maps-overlay-calibration/leaflet.js" "$(BROWSER_RES_DIR)/BundledPacks/maps-overlay-calibration/leaflet.js"
	cp "$(BROWSER_SRC_DIR)/PagePack/BundledPacks/maps-overlay-calibration/leaflet.css" "$(BROWSER_RES_DIR)/BundledPacks/maps-overlay-calibration/leaflet.css"
	mkdir -p "$(BROWSER_RES_DIR)/BundledPacks/earth-overlay-calibration"
	cp "$(BROWSER_SRC_DIR)/PagePack/BundledPacks/earth-overlay-calibration/manifest.json" "$(BROWSER_RES_DIR)/BundledPacks/earth-overlay-calibration/manifest.json"
	cp "$(BROWSER_SRC_DIR)/PagePack/BundledPacks/earth-overlay-calibration/pack-identity.js" "$(BROWSER_RES_DIR)/BundledPacks/earth-overlay-calibration/pack-identity.js"
	cp "$(BROWSER_SRC_DIR)/PagePack/BundledPacks/maps-overlay-calibration/overlay-calibration.js" "$(BROWSER_RES_DIR)/BundledPacks/earth-overlay-calibration/overlay-calibration.js"
	cp "$(BROWSER_SRC_DIR)/PagePack/BundledPacks/maps-overlay-calibration/overlay-calibration.css" "$(BROWSER_RES_DIR)/BundledPacks/earth-overlay-calibration/overlay-calibration.css"
	cp "$(BROWSER_SRC_DIR)/PagePack/BundledPacks/maps-overlay-calibration/leaflet.js" "$(BROWSER_RES_DIR)/BundledPacks/earth-overlay-calibration/leaflet.js"
	cp "$(BROWSER_SRC_DIR)/PagePack/BundledPacks/maps-overlay-calibration/leaflet.css" "$(BROWSER_RES_DIR)/BundledPacks/earth-overlay-calibration/leaflet.css"
	mkdir -p "$(BROWSER_RES_DIR)/BundledPacks/nytimes-paywall-remover"
	cp "$(BROWSER_SRC_DIR)/PagePack/BundledPacks/nytimes-paywall-remover/manifest.json" "$(BROWSER_RES_DIR)/BundledPacks/nytimes-paywall-remover/manifest.json"
	cp "$(BROWSER_SRC_DIR)/PagePack/BundledPacks/nytimes-paywall-remover/nytimes-paywall.css" "$(BROWSER_RES_DIR)/BundledPacks/nytimes-paywall-remover/nytimes-paywall.css"
	cp "$(BROWSER_SRC_DIR)/PagePack/BundledPacks/nytimes-paywall-remover/nytimes-paywall.js" "$(BROWSER_RES_DIR)/BundledPacks/nytimes-paywall-remover/nytimes-paywall.js"
	mkdir -p "$(BROWSER_RES_DIR)/BundledPacks/bloomberg-paywall-remover"
	cp "$(BROWSER_SRC_DIR)/PagePack/BundledPacks/bloomberg-paywall-remover/manifest.json" "$(BROWSER_RES_DIR)/BundledPacks/bloomberg-paywall-remover/manifest.json"
	cp "$(BROWSER_SRC_DIR)/PagePack/BundledPacks/bloomberg-paywall-remover/bloomberg-paywall.css" "$(BROWSER_RES_DIR)/BundledPacks/bloomberg-paywall-remover/bloomberg-paywall.css"
	cp "$(BROWSER_SRC_DIR)/PagePack/BundledPacks/bloomberg-paywall-remover/bloomberg-paywall.js" "$(BROWSER_RES_DIR)/BundledPacks/bloomberg-paywall-remover/bloomberg-paywall.js"
	cp "$(BROWSER_SRC_DIR)/PagePack/BundledPacks/bloomberg-paywall-remover/bloomberg-reader.css" "$(BROWSER_RES_DIR)/BundledPacks/bloomberg-paywall-remover/bloomberg-reader.css"
	cp "$(BROWSER_SRC_DIR)/PagePack/BundledPacks/bloomberg-paywall-remover/bloomberg-reader.js" "$(BROWSER_RES_DIR)/BundledPacks/bloomberg-paywall-remover/bloomberg-reader.js"
	mkdir -p "$(BROWSER_RES_DIR)/BundledPacks/bloomberg-reader-mode"
	cp "$(BROWSER_SRC_DIR)/PagePack/BundledPacks/bloomberg-reader-mode/manifest.json" "$(BROWSER_RES_DIR)/BundledPacks/bloomberg-reader-mode/manifest.json"
	cp "$(BROWSER_SRC_DIR)/PagePack/BundledPacks/bloomberg-reader-mode/bloomberg-reader.css" "$(BROWSER_RES_DIR)/BundledPacks/bloomberg-reader-mode/bloomberg-reader.css"
	cp "$(BROWSER_SRC_DIR)/PagePack/BundledPacks/bloomberg-reader-mode/bloomberg-reader.js" "$(BROWSER_RES_DIR)/BundledPacks/bloomberg-reader-mode/bloomberg-reader.js"
	mkdir -p "$(BROWSER_RES_DIR)/BundledPacks/weread-export"
	cp "$(BROWSER_SRC_DIR)/PagePack/BundledPacks/weread-export/manifest.json" "$(BROWSER_RES_DIR)/BundledPacks/weread-export/manifest.json"
	cp "$(BROWSER_SRC_DIR)/PagePack/BundledPacks/weread-export/weread-export.js" "$(BROWSER_RES_DIR)/BundledPacks/weread-export/weread-export.js"
	@touch "$@"

$(BROWSER_BINARY): $(BROWSER_OBJECTS) $(BROWSER_RES_STAMP) $(BROWSER_ENTITLEMENTS) Makefile
	mkdir -p $(BROWSER_BUNDLE)/Contents/MacOS
	$(CC) $(BROWSER_OBJECTS) $(BROWSER_LDFLAGS) -o $(BROWSER_BINARY)
	@$(MAKE) meo-scrape-runner
	@if [ -n "$(CODESIGN_IDENTITY)" ]; then \
		echo "Signing $(BROWSER_BUNDLE) with identity: $(CODESIGN_IDENTITY)"; \
		codesign --force --sign "$(CODESIGN_IDENTITY)" --entitlements "$(BROWSER_ENTITLEMENTS)" --timestamp "$(BROWSER_BUNDLE)"; \
	else \
		echo "Ad-hoc signing $(BROWSER_BUNDLE) without restricted entitlements (local dev)"; \
		codesign --force --sign - "$(BROWSER_BUNDLE)"; \
	fi

# 定时爬虫 helper：复用 Scraper 运行时对象，独立入口
SCRAPE_RUNNER_OBJECTS := \
	$(BROWSER_OBJ_DIR)/tools/MeoScrapeRunner/main.o \
	$(BROWSER_OBJ_DIR)/$(BROWSER_SRC_DIR)/Scraper/BrowserScraperModels.o \
	$(BROWSER_OBJ_DIR)/$(BROWSER_SRC_DIR)/Scraper/BrowserScraperSettings.o \
	$(BROWSER_OBJ_DIR)/$(BROWSER_SRC_DIR)/Scraper/BrowserScraperRecipeStore.o \
	$(BROWSER_OBJ_DIR)/$(BROWSER_SRC_DIR)/Scraper/BrowserScraperDetector.o \
	$(BROWSER_OBJ_DIR)/$(BROWSER_SRC_DIR)/Scraper/BrowserScraperValueTransform.o \
	$(BROWSER_OBJ_DIR)/$(BROWSER_SRC_DIR)/Scraper/BrowserScraperPaginationDriver.o \
	$(BROWSER_OBJ_DIR)/$(BROWSER_SRC_DIR)/Scraper/BrowserScraperExcelWriter.o \
	$(BROWSER_OBJ_DIR)/$(BROWSER_SRC_DIR)/Scraper/BrowserScraperMySQLWriter.o \
	$(BROWSER_OBJ_DIR)/$(BROWSER_SRC_DIR)/Scraper/BrowserScraperEngine.o

meo-scrape-runner: $(SCRAPE_RUNNER_OBJECTS)
	mkdir -p $(BROWSER_BUNDLE)/Contents/MacOS
	$(CC) $(SCRAPE_RUNNER_OBJECTS) $(BROWSER_LDFLAGS) -o $(BROWSER_BUNDLE)/Contents/MacOS/MeoScrapeRunner

$(BROWSER_OBJ_DIR)/tools/MeoScrapeRunner/main.o: tools/MeoScrapeRunner/main.m
	@mkdir -p $(dir $@)
	$(CC) $(BROWSER_CFLAGS) -MMD -MP -MF $(@:.o=.d) -isysroot $(SDK_PATH) -c $< -o $@

-include $(BROWSER_DEPFILES)

$(NIB_OUT): $(XIB_SRC) | $(RES_DIR)
ifeq ($(IBTOOL_APP),)
	@echo "Compiling XIB with open-source ibtool..."
	PYTHONPATH=$(IBTOOL_PY) python3 -m ibtool --compile $(NIB_OUT) $(XIB_SRC)
else
	@echo "Compiling XIB with Apple ibtool..."
	$(IBTOOL_APP) --compile $(NIB_OUT) $(XIB_SRC) --sdk $(SDK_PATH)
endif

$(BUILD_DIR):
	mkdir -p $(BUILD_DIR)

$(RES_DIR):
	mkdir -p $(RES_DIR)

setup-tools:
	@if [ ! -d tools/ibtool/.git ]; then \
		export http_proxy=http://127.0.0.1:7890 https_proxy=http://127.0.0.1:7890; \
		git clone --depth 1 https://github.com/viraptor/ibtool.git tools/ibtool; \
	fi

run: all
	open $(APP_BUNDLE)

run-browser: browser
	open $(BROWSER_BUNDLE)

# 安装到 ~/Applications（无需 sudo）；覆盖路径：make install-browser INSTALL_DIR=/Applications
INSTALL_DIR ?= $(HOME)/Applications
install-browser: browser
	mkdir -p "$(INSTALL_DIR)"
	ditto "$(BROWSER_BUNDLE)" "$(INSTALL_DIR)/MeoBrowser.app"
	@echo "Installed to $(INSTALL_DIR)/MeoBrowser.app"

# 保存 .m/.h 后自动 make browser 并重启 App（见 tools/watch-browser.sh）
watch-browser:
	./tools/watch-browser.sh

# 增量编译 + InjectionIII（有则热替换）/ 否则快速重启（见 tools/live-browser.sh）
live-browser:
	./tools/live-browser.sh

stats: all
	@echo "Launching $(APP_NAME) and sampling memory..."
	@open $(APP_BUNDLE)
	@sleep 2
	@PID=$$(pgrep -n $(APP_NAME) 2>/dev/null); \
	if [ -n "$$PID" ]; then \
		echo "PID: $$PID"; \
		ps -o pid,rss,vsz,cpu,comm -p $$PID; \
		echo ""; \
		echo "RSS = resident memory (KB). Lower is leaner."; \
	else \
		echo "Process not found."; \
	fi

stats-browser: browser
	@echo "Launching $(BROWSER_DISPLAY_NAME) and sampling memory..."
	@open $(BROWSER_BUNDLE)
	@sleep 3
	@PID=$$(pgrep -n $(BROWSER_EXECUTABLE) 2>/dev/null); \
	if [ -n "$$PID" ]; then \
		echo "PID: $$PID"; \
		ps -o pid,rss,vsz,cpu,comm -p $$PID; \
		echo ""; \
		echo "RSS = resident memory (KB). WebKit adds overhead vs SimpleWindow."; \
	else \
		echo "Process not found."; \
	fi

stats-all: stats stats-browser
	@echo ""
	@echo "Memory baseline recorded for both apps."

verify: all browser
	@test -x $(BINARY)
	@test -x $(BROWSER_BINARY)
	@test -f $(APP_BUNDLE)/Contents/Info.plist
	@test -f $(BROWSER_BUNDLE)/Contents/Info.plist
	@test -f $(BROWSER_RES_DIR)/$(BROWSER_ICON_NAME).icns
	@echo "verify OK: SimpleWindow + MeoBrowser binaries, Info.plist, AppIcon"

# AI Bridge tools/tool_calls 解析单测（不依赖完整浏览器）
test-ai-bridge-tools:
	@mkdir -p $(BUILD_DIR)
	$(CC) -Wall -Wextra -O0 -fobjc-arc \
		-I$(BROWSER_SRC_DIR)/AIBridge \
		-isysroot $$(xcrun --sdk macosx --show-sdk-path) \
		$(BROWSER_SRC_DIR)/AIBridge/AIBridgeToolSimulator.m \
		Tests/ai_bridge_tool_sim_parse.m \
		-framework Foundation \
		-o $(BUILD_DIR)/ai_bridge_tool_sim_parse
	$(BUILD_DIR)/ai_bridge_tool_sim_parse

clean:
	rm -rf $(BUILD_DIR)
