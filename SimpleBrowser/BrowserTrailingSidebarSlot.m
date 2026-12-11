#import "BrowserTrailingSidebarSlot.h"
#import "PhoneNotificationSidebarController.h"
#import "AssistSidebarController.h"
#import "BrowserHistorySidebarController.h"
#import "PagePackSidebarController.h"
#import "BrowserScraperSidebarController.h"
#import "AIBridgeSidebarController.h"
#import "BrowserAIAssistantSidebarController.h"
#import "BrowserNetworkMonitorController.h"

@implementation BrowserTrailingSidebarSlot

- (BrowserTrailingSidebarKind)activeKind {
    if (self.notificationSidebar.visible) {
        return BrowserTrailingSidebarKindNotification;
    }
    if (self.assistSidebar.visible) {
        return BrowserTrailingSidebarKindAssist;
    }
    if (self.historySidebar.visible) {
        return BrowserTrailingSidebarKindHistory;
    }
    if (self.pagePackSidebar.visible) {
        return BrowserTrailingSidebarKindPagePack;
    }
    if (self.scraperSidebar.visible) {
        return BrowserTrailingSidebarKindScraper;
    }
    if (self.aiBridgeSidebar.visible) {
        return BrowserTrailingSidebarKindAIBridge;
    }
    if (self.aiAssistantSidebar.visible) {
        return BrowserTrailingSidebarKindAIAssistant;
    }
    if (self.networkSidebar.visible) {
        return BrowserTrailingSidebarKindNetwork;
    }
    return BrowserTrailingSidebarKindNone;
}

- (void)hideOthersExcept:(BrowserTrailingSidebarKind)kind animated:(BOOL)animated {
    if (kind != BrowserTrailingSidebarKindNotification && self.notificationSidebar.visible) {
        [self.notificationSidebar setVisible:NO animated:animated];
    }
    if (kind != BrowserTrailingSidebarKindAssist && self.assistSidebar.visible) {
        [self.assistSidebar setVisible:NO animated:animated];
    }
    if (kind != BrowserTrailingSidebarKindHistory && self.historySidebar.visible) {
        [self.historySidebar setVisible:NO animated:animated];
    }
    if (kind != BrowserTrailingSidebarKindPagePack && self.pagePackSidebar.visible) {
        [self.pagePackSidebar setVisible:NO animated:animated];
    }
    if (kind != BrowserTrailingSidebarKindScraper && self.scraperSidebar.visible) {
        [self.scraperSidebar setVisible:NO animated:animated];
    }
    if (kind != BrowserTrailingSidebarKindAIBridge && self.aiBridgeSidebar.visible) {
        [self.aiBridgeSidebar setVisible:NO animated:animated];
    }
    if (kind != BrowserTrailingSidebarKindAIAssistant && self.aiAssistantSidebar.visible) {
        [self.aiAssistantSidebar setVisible:NO animated:animated];
    }
    if (kind != BrowserTrailingSidebarKindNetwork && self.networkSidebar.visible) {
        [self.networkSidebar setVisible:NO animated:animated];
    }
}

- (void)setNotificationVisible:(BOOL)visible animated:(BOOL)animated {
    if (visible) {
        [self hideOthersExcept:BrowserTrailingSidebarKindNotification animated:animated];
        [self.notificationSidebar setVisible:YES animated:animated];
    } else {
        [self.notificationSidebar setVisible:NO animated:animated];
    }
}

- (void)setAssistVisible:(BOOL)visible animated:(BOOL)animated {
    if (visible) {
        [self hideOthersExcept:BrowserTrailingSidebarKindAssist animated:animated];
        [self.assistSidebar setVisible:YES animated:animated];
    } else {
        [self.assistSidebar setVisible:NO animated:animated];
    }
}

- (void)setHistoryVisible:(BOOL)visible animated:(BOOL)animated {
    if (visible) {
        [self hideOthersExcept:BrowserTrailingSidebarKindHistory animated:animated];
        [self.historySidebar setVisible:YES animated:animated];
    } else {
        [self.historySidebar setVisible:NO animated:animated];
    }
}

- (void)setPagePackVisible:(BOOL)visible animated:(BOOL)animated {
    if (visible) {
        [self hideOthersExcept:BrowserTrailingSidebarKindPagePack animated:animated];
        [self.pagePackSidebar setVisible:YES animated:animated];
    } else {
        [self.pagePackSidebar setVisible:NO animated:animated];
    }
}

- (void)setScraperVisible:(BOOL)visible animated:(BOOL)animated {
    if (visible) {
        [self hideOthersExcept:BrowserTrailingSidebarKindScraper animated:animated];
        [self.scraperSidebar setVisible:YES animated:animated];
    } else {
        [self.scraperSidebar setVisible:NO animated:animated];
    }
}

- (void)setAIBridgeVisible:(BOOL)visible animated:(BOOL)animated {
    if (visible) {
        [self hideOthersExcept:BrowserTrailingSidebarKindAIBridge animated:animated];
        [self.aiBridgeSidebar setVisible:YES animated:animated];
    } else {
        [self.aiBridgeSidebar setVisible:NO animated:animated];
    }
}

- (void)setAIAssistantVisible:(BOOL)visible animated:(BOOL)animated {
    if (visible) {
        [self hideOthersExcept:BrowserTrailingSidebarKindAIAssistant animated:animated];
        [self.aiAssistantSidebar setVisible:YES animated:animated];
    } else {
        [self.aiAssistantSidebar setVisible:NO animated:animated];
    }
}

- (void)setNetworkVisible:(BOOL)visible animated:(BOOL)animated {
    if (visible) {
        [self hideOthersExcept:BrowserTrailingSidebarKindNetwork animated:animated];
        [self.networkSidebar setVisible:YES animated:animated];
    } else {
        [self.networkSidebar setVisible:NO animated:animated];
    }
}

- (void)hideAllAnimated:(BOOL)animated {
    if (self.notificationSidebar.visible) {
        [self.notificationSidebar setVisible:NO animated:animated];
    }
    if (self.assistSidebar.visible) {
        [self.assistSidebar setVisible:NO animated:animated];
    }
    if (self.historySidebar.visible) {
        [self.historySidebar setVisible:NO animated:animated];
    }
    if (self.pagePackSidebar.visible) {
        [self.pagePackSidebar setVisible:NO animated:animated];
    }
    if (self.scraperSidebar.visible) {
        [self.scraperSidebar setVisible:NO animated:animated];
    }
    if (self.aiBridgeSidebar.visible) {
        [self.aiBridgeSidebar setVisible:NO animated:animated];
    }
    if (self.aiAssistantSidebar.visible) {
        [self.aiAssistantSidebar setVisible:NO animated:animated];
    }
    if (self.networkSidebar.visible) {
        [self.networkSidebar setVisible:NO animated:animated];
    }
}

@end
