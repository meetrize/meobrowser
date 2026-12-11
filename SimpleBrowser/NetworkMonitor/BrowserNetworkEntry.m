#import "BrowserNetworkEntry.h"
#import <QuartzCore/QuartzCore.h>

NSString *BrowserNetworkResourceTypeDisplayName(BrowserNetworkResourceType type) {
    switch (type) {
        case BrowserNetworkResourceTypeDocument: return @"文档";
        case BrowserNetworkResourceTypeStylesheet: return @"CSS";
        case BrowserNetworkResourceTypeImage: return @"图片";
        case BrowserNetworkResourceTypeFont: return @"字体";
        case BrowserNetworkResourceTypeScript: return @"JS";
        case BrowserNetworkResourceTypeXHR: return @"XHR";
        case BrowserNetworkResourceTypeMedia: return @"媒体";
        case BrowserNetworkResourceTypeOther: return @"其他";
    }
    return @"其他";
}

static NSString *BN_Lower(NSString *s) {
    return s.lowercaseString ?: @"";
}

static NSString *BN_PathExtension(NSString *urlString) {
    if (urlString.length == 0) return @"";
    NSURL *url = [NSURL URLWithString:urlString];
    NSString *ext = BN_Lower(url.pathExtension);
    if (ext.length) return ext;
    // 无合法 NSURL 或无扩展名时，从 path 末段兜底（去掉 query/fragment）
    NSString *path = url.path.length ? url.path : urlString;
    NSRange q = [path rangeOfString:@"?"];
    if (q.location != NSNotFound) path = [path substringToIndex:q.location];
    NSRange h = [path rangeOfString:@"#"];
    if (h.location != NSNotFound) path = [path substringToIndex:h.location];
    return BN_Lower(path.pathExtension);
}

BrowserNetworkResourceType BrowserNetworkResourceTypeFromInitiator(NSString *initiator, NSString *mime, NSString *urlString) {
    NSString *ini = BN_Lower(initiator);
    NSString *m = BN_Lower(mime);
    NSString *ext = BN_PathExtension(urlString);

    // 1) MIME / 扩展名优先：Performance 的 initiatorType=link 会覆盖 stylesheet、
    //    preload/modulepreload（含 JS）、icon 等，不能仅凭 link/css 就标成 CSS。
    if ([m containsString:@"text/html"] || [m containsString:@"application/xhtml"]
        || [ext isEqualToString:@"html"] || [ext isEqualToString:@"htm"]) {
        return BrowserNetworkResourceTypeDocument;
    }
    if ([m containsString:@"text/css"] || [ext isEqualToString:@"css"]) {
        return BrowserNetworkResourceTypeStylesheet;
    }
    if ([m containsString:@"javascript"] || [m containsString:@"ecmascript"]
        || [ext isEqualToString:@"js"] || [ext isEqualToString:@"mjs"] || [ext isEqualToString:@"cjs"]) {
        return BrowserNetworkResourceTypeScript;
    }
    if ([m hasPrefix:@"image/"] || [m containsString:@"svg"]
        || [@[ @"png", @"jpg", @"jpeg", @"gif", @"webp", @"svg", @"ico", @"avif", @"bmp" ] containsObject:ext]) {
        return BrowserNetworkResourceTypeImage;
    }
    if ([m hasPrefix:@"font/"] || [m containsString:@"font-woff"] || [m containsString:@"sfnt"]
        || [@[ @"woff", @"woff2", @"ttf", @"otf", @"eot" ] containsObject:ext]) {
        return BrowserNetworkResourceTypeFont;
    }
    if ([m hasPrefix:@"video/"] || [m hasPrefix:@"audio/"]
        || [@[ @"mp4", @"webm", @"mp3", @"m4a", @"wav" ] containsObject:ext]) {
        return BrowserNetworkResourceTypeMedia;
    }
    if ([m containsString:@"json"] || [ext isEqualToString:@"json"]) {
        return BrowserNetworkResourceTypeXHR;
    }

    // 2) 明确的 initiator（不含 link/css：二者语义过宽）
    if ([ini isEqualToString:@"navigation"] || [ini isEqualToString:@"document"]) {
        return BrowserNetworkResourceTypeDocument;
    }
    if ([ini isEqualToString:@"xmlhttprequest"] || [ini isEqualToString:@"fetch"] || [ini isEqualToString:@"beacon"]) {
        return BrowserNetworkResourceTypeXHR;
    }
    if ([ini isEqualToString:@"script"]) {
        return BrowserNetworkResourceTypeScript;
    }
    if ([ini isEqualToString:@"img"] || [ini isEqualToString:@"image"] || [ini isEqualToString:@"icon"]) {
        return BrowserNetworkResourceTypeImage;
    }
    if ([ini isEqualToString:@"video"] || [ini isEqualToString:@"audio"] || [ini isEqualToString:@"media"]) {
        return BrowserNetworkResourceTypeMedia;
    }

    // 3) 弱 initiator：无 MIME/扩展名时再回退
    //    - link：典型是 <link rel=stylesheet>，也用于 preload；无其它线索时归 CSS
    //    - css：表示「由样式表触发的子资源」（@font-face / background / @import）；
    //      @import 的 CSS 已由扩展名/MIME 覆盖；裸 css 更可能是字体/图，归「其他」避免污染 CSS 桶
    if ([ini isEqualToString:@"link"]) {
        return BrowserNetworkResourceTypeStylesheet;
    }
    return BrowserNetworkResourceTypeOther;
}

@implementation BrowserNetworkEntry

- (instancetype)init {
    self = [super init];
    if (self) {
        _entryID = [[NSUUID UUID] UUIDString];
        _method = @"GET";
        _resourceType = BrowserNetworkResourceTypeOther;
        _statusCode = 0;
        _transferSize = -1;
        _encodedBodySize = -1;
        _bodyState = BrowserNetworkBodyStateNone;
        _bodySource = BrowserNetworkBodySourceNone;
        _bodyOriginalCharCount = 0;
        _bodyPreviewExpanded = NO;
        _snapshotLocked = NO;
        _bodySealed = NO;
    }
    return self;
}

- (void)lockSnapshot {
    self.snapshotLocked = YES;
}

- (void)sealBody {
    if (self.bodyState == BrowserNetworkBodyStateReady
        || self.bodyState == BrowserNetworkBodyStateTruncated) {
        self.bodySealed = YES;
        // 有正文的条目视为一次完整快照。
        self.snapshotLocked = YES;
    }
}

- (void)unsealBodyForExplicitRefetch {
    self.bodySealed = NO;
    self.bodyPreviewExpanded = NO;
    self.bodyOriginalCharCount = 0;
    // 元数据仍锁定；仅允许替换正文。
}

- (NSString *)shortName {
    NSURL *url = self.urlString.length ? [NSURL URLWithString:self.urlString] : nil;
    NSString *path = url.path.length ? url.path : (self.urlString ?: @"—");
    if ([path isEqualToString:@"/"] || path.length == 0) {
        path = url.host.length ? url.host : (self.urlString ?: @"—");
    } else {
        NSString *last = path.lastPathComponent;
        if (last.length > 0 && ![last isEqualToString:@"/"]) {
            path = last;
        }
    }
    if (url.query.length > 0) {
        path = [path stringByAppendingString:@"?…"];
    }
    return path;
}

- (NSString *)pathForList {
    NSURL *url = self.urlString.length ? [NSURL URLWithString:self.urlString] : nil;
    if (!url) return self.urlString.length ? self.urlString : @"—";
    NSString *path = url.path.length ? url.path : @"/";
    if (![path hasPrefix:@"/"]) {
        path = [@"/" stringByAppendingString:path];
    }
    if (url.query.length > 0) {
        path = [path stringByAppendingFormat:@"?%@", url.query];
    }
    return path;
}

- (NSString *)relativePathForList {
    NSURL *url = self.urlString.length ? [NSURL URLWithString:self.urlString] : nil;
    if (!url) {
        // 非标准 URL：尽量剥掉 scheme://host 前缀
        NSString *raw = self.urlString ?: @"—";
        NSRange scheme = [raw rangeOfString:@"://"];
        if (scheme.location != NSNotFound) {
            NSUInteger hostStart = NSMaxRange(scheme);
            NSRange slash = [raw rangeOfString:@"/" options:0 range:NSMakeRange(hostStart, raw.length - hostStart)];
            if (slash.location != NSNotFound) {
                return [raw substringFromIndex:slash.location];
            }
            return @"/";
        }
        return raw.length ? raw : @"—";
    }
    NSString *path = url.path.length ? url.path : @"/";
    if (![path hasPrefix:@"/"]) {
        path = [@"/" stringByAppendingString:path];
    }
    return path;
}

- (NSString *)host {
    NSURL *url = self.urlString.length ? [NSURL URLWithString:self.urlString] : nil;
    return url.host ?: @"";
}

- (NSString *)methodLetter {
    NSString *m = self.method.uppercaseString ?: @"GET";
    if ([m isEqualToString:@"GET"]) return @"G";
    if ([m isEqualToString:@"POST"]) return @"P";
    if ([m isEqualToString:@"PUT"]) return @"U";
    if ([m isEqualToString:@"DELETE"]) return @"D";
    if ([m isEqualToString:@"HEAD"]) return @"H";
    if ([m isEqualToString:@"OPTIONS"]) return @"O";
    if ([m isEqualToString:@"PATCH"]) return @"A";
    if ([m isEqualToString:@"CONNECT"]) return @"C";
    if ([m isEqualToString:@"TRACE"]) return @"T";
    return m.length ? [m substringToIndex:1] : @"?";
}

- (NSColor *)methodBadgeColor {
    if (self.failed) {
        return [NSColor systemRedColor];
    }
    NSInteger code = self.statusCode;
    if (code <= 0) {
        // 尚无状态 / 进行中
        return [NSColor systemGrayColor];
    }
    if (code >= 200 && code < 300) {
        return [NSColor systemGreenColor];
    }
    if (code >= 300 && code < 400) {
        return [NSColor systemBlueColor];
    }
    if (code >= 400 && code < 500) {
        // 404 等客户端错误
        return [NSColor systemOrangeColor];
    }
    if (code >= 500) {
        return [NSColor systemRedColor];
    }
    return [NSColor systemGrayColor];
}

- (NSString *)displayStatus {
    if (self.failed) {
        return self.errorMessage.length ? self.errorMessage : @"失败";
    }
    if (self.statusCode > 0) {
        return [NSString stringWithFormat:@"%ld", (long)self.statusCode];
    }
    return @"—";
}

- (NSString *)displaySize {
    long long bytes = self.encodedBodySize >= 0 ? self.encodedBodySize : self.transferSize;
    if (bytes < 0) {
        return @"—";
    }
    if (bytes < 1024) {
        return [NSString stringWithFormat:@"%lld B", bytes];
    }
    if (bytes < 1024 * 1024) {
        return [NSString stringWithFormat:@"%.1f KB", bytes / 1024.0];
    }
    return [NSString stringWithFormat:@"%.2f MB", bytes / (1024.0 * 1024.0)];
}

- (NSString *)displayDuration {
    if (self.durationMs <= 0) {
        return @"—";
    }
    if (self.durationMs < 1000) {
        return [NSString stringWithFormat:@"%.0f ms", self.durationMs];
    }
    return [NSString stringWithFormat:@"%.2f s", self.durationMs / 1000.0];
}

- (NSString *)clockTimeHM {
    if (self.startTime <= 0) {
        return @"";
    }
    NSTimeInterval age = CACurrentMediaTime() - self.startTime;
    NSDate *when = [NSDate dateWithTimeIntervalSinceNow:-age];
    static NSDateFormatter *fmt;
    static dispatch_once_t once;
    dispatch_once(&once, ^{
        fmt = [[NSDateFormatter alloc] init];
        fmt.locale = [NSLocale localeWithLocaleIdentifier:@"en_US_POSIX"];
        fmt.dateFormat = @"HH:mm:ss";
    });
    return [fmt stringFromDate:when] ?: @"";
}

- (BOOL)isTextLike {
    NSString *m = BN_Lower(self.mimeType);
    if ([m hasPrefix:@"text/"] || [m containsString:@"json"] || [m containsString:@"javascript"]
        || [m containsString:@"xml"] || [m containsString:@"svg"]) {
        return YES;
    }
    NSString *ext = BN_Lower([NSURL URLWithString:self.urlString ?: @""].pathExtension);
    return [@[ @"js", @"mjs", @"css", @"html", @"htm", @"json", @"svg", @"txt", @"xml", @"map" ] containsObject:ext];
}

- (BOOL)isImageLike {
    return self.resourceType == BrowserNetworkResourceTypeImage
        || [BN_Lower(self.mimeType) hasPrefix:@"image/"];
}

- (BOOL)isHTMLLike {
    return self.resourceType == BrowserNetworkResourceTypeDocument
        || [BN_Lower(self.mimeType) containsString:@"html"];
}

- (BOOL)isJSONLike {
    if ([BN_Lower(self.mimeType) containsString:@"json"]) {
        return YES;
    }
    NSString *ext = BN_Lower([NSURL URLWithString:self.urlString ?: @""].pathExtension);
    if ([ext isEqualToString:@"json"] || [ext isEqualToString:@"map"]) {
        return YES;
    }
    NSString *t = self.bodyText;
    if (t.length == 0) {
        return NO;
    }
    NSString *trim = [t stringByTrimmingCharactersInSet:[NSCharacterSet whitespaceAndNewlineCharacterSet]];
    return [trim hasPrefix:@"{"] || [trim hasPrefix:@"["];
}

- (void)mergeFromTimingName:(NSString *)name
              initiatorType:(NSString *)initiator
                 durationMs:(NSTimeInterval)durationMs
               transferSize:(long long)transferSize
            encodedBodySize:(long long)encodedBodySize {
    // 已锁定：只允许填补空缺字段，绝不覆盖已有快照值。
    if (self.snapshotLocked) {
        if (self.durationMs <= 0 && durationMs > 0) self.durationMs = durationMs;
        if (self.transferSize < 0 && transferSize >= 0) self.transferSize = transferSize;
        if (self.encodedBodySize < 0 && encodedBodySize >= 0) self.encodedBodySize = encodedBodySize;
        return;
    }
    if (name.length && self.urlString.length == 0) {
        self.urlString = name;
    }
    if (durationMs > 0) {
        self.durationMs = durationMs;
    }
    if (transferSize >= 0) {
        self.transferSize = transferSize;
    }
    if (encodedBodySize >= 0) {
        self.encodedBodySize = encodedBodySize;
    }
    BrowserNetworkResourceType inferred = BrowserNetworkResourceTypeFromInitiator(initiator, self.mimeType, self.urlString ?: name);
    if (self.resourceType == BrowserNetworkResourceTypeOther) {
        self.resourceType = inferred;
    } else if (inferred != BrowserNetworkResourceTypeOther
               && inferred != self.resourceType
               && (self.mimeType.length > 0 || BN_PathExtension(self.urlString ?: name).length > 0)) {
        // 已有 MIME/扩展名时，用更准确的推断纠正（例如 link 预加载的 .js 曾被标成 CSS）
        self.resourceType = inferred;
    }
    if (durationMs > 0 || transferSize >= 0 || encodedBodySize >= 0) {
        // Timing 完成态：锁定，避免缓冲重拉或同 URL 再请求改写本行。
        [self lockSnapshot];
    }
}

@end
