#import <AppKit/AppKit.h>

NS_ASSUME_NONNULL_BEGIN

@interface BrowserAIAssistantTasksPanel : NSView

@property (nonatomic, copy, nullable) void (^onPreferredSizeChanged)(NSSize size);
@property (nonatomic, copy, nullable) void (^onStatusTip)(NSString *tip);

- (NSSize)preferredPopoverSize;
- (void)reload;

@end

NS_ASSUME_NONNULL_END
