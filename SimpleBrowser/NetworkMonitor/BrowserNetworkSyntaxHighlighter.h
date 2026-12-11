#import <AppKit/AppKit.h>

NS_ASSUME_NONNULL_BEGIN

typedef NS_ENUM(NSInteger, BrowserNetworkSyntaxKind) {
    BrowserNetworkSyntaxKindNone = 0,
    BrowserNetworkSyntaxKindJSON,
    BrowserNetworkSyntaxKindJavaScript,
    BrowserNetworkSyntaxKindCSS,
};

/// 轻量语法着色（自研正则，无第三方依赖；大文本请调用方自行跳过）。
@interface BrowserNetworkSyntaxHighlighter : NSObject

+ (NSAttributedString *)attributedStringFromText:(NSString *)text
                                            kind:(BrowserNetworkSyntaxKind)kind
                                            font:(NSFont *)font;

@end

NS_ASSUME_NONNULL_END
