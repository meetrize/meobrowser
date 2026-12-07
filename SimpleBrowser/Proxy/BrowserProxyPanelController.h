#import <Cocoa/Cocoa.h>

NS_ASSUME_NONNULL_BEGIN

@protocol BrowserProxyPanelControllerDelegate <NSObject>
- (void)proxyPanelDidRequestManageAll;
@optional
- (void)proxyPanelDidChangeState;
@end

@interface BrowserProxyPanelController : NSObject

@property (nonatomic, weak, nullable) id<BrowserProxyPanelControllerDelegate> delegate;

- (void)toggleRelativeToView:(NSView *)view;
- (void)dismiss;
- (BOOL)isVisible;

@end

NS_ASSUME_NONNULL_END
