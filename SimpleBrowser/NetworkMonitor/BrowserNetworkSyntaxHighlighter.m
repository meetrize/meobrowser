#import "BrowserNetworkSyntaxHighlighter.h"

@implementation BrowserNetworkSyntaxHighlighter

+ (NSColor *)baseColor {
    return [NSColor labelColor];
}
+ (NSColor *)commentColor {
    return [NSColor tertiaryLabelColor];
}
+ (NSColor *)stringColor {
    return [NSColor systemGreenColor];
}
+ (NSColor *)numberColor {
    return [NSColor systemPurpleColor];
}
+ (NSColor *)keywordColor {
    return [NSColor systemBlueColor];
}
+ (NSColor *)keyColor {
    return [NSColor systemTealColor];
}
+ (NSColor *)selectorColor {
    return [NSColor systemOrangeColor];
}

+ (void)paintRegex:(NSString *)pattern
             flags:(NSRegularExpressionOptions)flags
              text:(NSString *)text
              attr:(NSMutableAttributedString *)attr
             color:(NSColor *)color {
    if (pattern.length == 0 || text.length == 0) return;
    NSError *err = nil;
    NSRegularExpression *re = [NSRegularExpression regularExpressionWithPattern:pattern
                                                                        options:flags
                                                                          error:&err];
    if (!re || err) return;
    [re enumerateMatchesInString:text
                         options:0
                           range:NSMakeRange(0, text.length)
                      usingBlock:^(NSTextCheckingResult *result, NSMatchingFlags matchingFlags, BOOL *stop) {
        (void)matchingFlags;
        (void)stop;
        if (!result || result.range.location == NSNotFound || result.range.length == 0) return;
        [attr addAttribute:NSForegroundColorAttributeName value:color range:result.range];
    }];
}

+ (void)paintKeywords:(NSArray<NSString *> *)words
                 text:(NSString *)text
                 attr:(NSMutableAttributedString *)attr
                color:(NSColor *)color {
    if (words.count == 0) return;
    // 用词边界，避免命中标识符子串。
    NSString *alt = [[words componentsJoinedByString:@"|"] stringByReplacingOccurrencesOfString:@"$" withString:@"\\$"];
    NSString *pattern = [NSString stringWithFormat:@"\\b(?:%@)\\b", alt];
    [self paintRegex:pattern flags:0 text:text attr:attr color:color];
}

+ (NSAttributedString *)attributedStringFromText:(NSString *)text
                                            kind:(BrowserNetworkSyntaxKind)kind
                                            font:(NSFont *)font {
    if (text.length == 0) {
        return [[NSAttributedString alloc] initWithString:@""];
    }
    NSDictionary *base = @{
        NSFontAttributeName: font ?: [NSFont monospacedSystemFontOfSize:11 weight:NSFontWeightRegular],
        NSForegroundColorAttributeName: [self baseColor],
    };
    if (kind == BrowserNetworkSyntaxKindNone) {
        return [[NSAttributedString alloc] initWithString:text attributes:base];
    }

    NSMutableAttributedString *attr = [[NSMutableAttributedString alloc] initWithString:text attributes:base];

    switch (kind) {
        case BrowserNetworkSyntaxKindJSON: {
            // 先统一刷字符串，再把「键名」盖成 key 色
            [self paintRegex:@"\"(?:\\\\.|[^\"\\\\])*\""
                       flags:0
                        text:text
                        attr:attr
                       color:[self stringColor]];
            [self paintRegex:@"\"(?:\\\\.|[^\"\\\\])*\"\\s*(?=:)"
                       flags:0
                        text:text
                        attr:attr
                       color:[self keyColor]];
            [self paintRegex:@"(?<![\\w.])-?\\d+(?:\\.\\d+)?(?:[eE][+-]?\\d+)?"
                       flags:0
                        text:text
                        attr:attr
                       color:[self numberColor]];
            [self paintKeywords:@[ @"true", @"false", @"null" ] text:text attr:attr color:[self keywordColor]];
            break;
        }
        case BrowserNetworkSyntaxKindJavaScript: {
            // 注释先上色，避免注释里的关键字再被刷
            [self paintRegex:@"//[^\\n]*" flags:0 text:text attr:attr color:[self commentColor]];
            [self paintRegex:@"/\\*[\\s\\S]*?\\*/" flags:0 text:text attr:attr color:[self commentColor]];
            [self paintRegex:@"`(?:\\\\.|[^`\\\\])*`" flags:0 text:text attr:attr color:[self stringColor]];
            [self paintRegex:@"'(?:\\\\.|[^'\\\\])*'" flags:0 text:text attr:attr color:[self stringColor]];
            [self paintRegex:@"\"(?:\\\\.|[^\"\\\\])*\"" flags:0 text:text attr:attr color:[self stringColor]];
            [self paintRegex:@"(?<![\\w.])-?\\d+(?:\\.\\d+)?(?:[eE][+-]?\\d+)?"
                       flags:0
                        text:text
                        attr:attr
                       color:[self numberColor]];
            [self paintKeywords:@[
                @"async", @"await", @"break", @"case", @"catch", @"class", @"const", @"continue",
                @"debugger", @"default", @"delete", @"do", @"else", @"export", @"extends", @"false",
                @"finally", @"for", @"function", @"if", @"import", @"in", @"instanceof", @"let",
                @"new", @"null", @"of", @"return", @"static", @"super", @"switch", @"this",
                @"throw", @"true", @"try", @"typeof", @"undefined", @"var", @"void", @"while",
                @"with", @"yield"
            ] text:text attr:attr color:[self keywordColor]];
            break;
        }
        case BrowserNetworkSyntaxKindCSS: {
            [self paintRegex:@"/\\*[\\s\\S]*?\\*/" flags:0 text:text attr:attr color:[self commentColor]];
            [self paintRegex:@"'(?:\\\\.|[^'\\\\])*'" flags:0 text:text attr:attr color:[self stringColor]];
            [self paintRegex:@"\"(?:\\\\.|[^\"\\\\])*\"" flags:0 text:text attr:attr color:[self stringColor]];
            // 属性名 foo:
            [self paintRegex:@"(?m)^\\s*[\\w-]+\\s*(?=:)"
                       flags:0
                        text:text
                        attr:attr
                       color:[self keyColor]];
            // 选择器粗略：行首非空白、非 { } 的标识
            [self paintRegex:@"(?m)^\\s*[.#]?[\\w-]+(?:\\s*[>+~]\\s*[.#]?[\\w-]+)*\\s*(?=\\{)"
                       flags:0
                        text:text
                        attr:attr
                       color:[self selectorColor]];
            [self paintRegex:@"#[0-9A-Fa-f]{3,8}\\b"
                       flags:0
                        text:text
                        attr:attr
                       color:[self numberColor]];
            [self paintRegex:@"(?<![\\w.-])-?\\d+(?:\\.\\d+)?(?:px|em|rem|%|vh|vw|s|ms|deg)?\\b"
                       flags:0
                        text:text
                        attr:attr
                       color:[self numberColor]];
            [self paintKeywords:@[
                @"important", @"from", @"to", @"and", @"or", @"not", @"only",
                @"url", @"var", @"rgb", @"rgba", @"hsl", @"hsla"
            ] text:text attr:attr color:[self keywordColor]];
            break;
        }
        case BrowserNetworkSyntaxKindNone:
            break;
    }

    return attr;
}

@end
