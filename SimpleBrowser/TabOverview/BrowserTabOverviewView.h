#import <Cocoa/Cocoa.h>

@class BrowserTabOverviewCardView;
@class SBTextField;

NS_ASSUME_NONNULL_BEGIN

@protocol BrowserTabOverviewViewDelegate <NSObject>
- (void)tabOverviewViewDidRequestClose:(id)sender;
- (void)tabOverviewViewDidRequestNewTab:(id)sender;
- (void)tabOverviewView:(id)sender searchQueryDidChange:(NSString *)query;
- (void)tabOverviewViewDidClickBackground:(id)sender;
/// 搜索框内方向键 / 回车；返回 YES 表示已处理。
- (BOOL)tabOverviewView:(id)sender handleSearchCommand:(SEL)command;
@end

@interface BrowserTabOverviewView : NSView

@property (nonatomic, weak, nullable) id<BrowserTabOverviewViewDelegate> delegate;
@property (nonatomic, strong, readonly) SBTextField *searchField;
@property (nonatomic, strong, readonly) NSScrollView *scrollView;
@property (nonatomic, strong, readonly) NSView *gridDocumentView;
@property (nonatomic, strong, readonly) NSTextField *titleLabel;
@property (nonatomic, strong, readonly) NSTextField *emptyLabel;
/// 最近一次布局使用的列数（供键盘导航对齐）。
@property (nonatomic, assign, readonly) NSUInteger currentColumnCount;
@property (nonatomic, assign, getter=isNewTabTileFocused) BOOL newTabTileFocused;

- (void)setTabCount:(NSUInteger)count;
- (void)setEmptyVisible:(BOOL)visible;
- (void)focusSearchField;
- (NSArray<BrowserTabOverviewCardView *> *)cardViews;
- (void)setCardViews:(NSArray<BrowserTabOverviewCardView *> *)cards;
- (void)relayoutGrid;
/// 网格末尾的「＋」瓦片是否可见（过滤为空时隐藏）。
- (void)setNewTabTileVisible:(BOOL)visible;

@end

NS_ASSUME_NONNULL_END
