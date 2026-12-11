#import "BrowserNetworkEntry.h"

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

BrowserNetworkResourceType BrowserNetworkResourceTypeFromInitiator(NSString *initiator, NSString *mime, NSString *urlString) {
    NSString *ini = BN_Lower(initiator);
    NSString *m = BN_Lower(mime);
    NSString *u = BN_Lower(urlString);
    NSURL *url = urlString.length ? [NSURL URLWithString:urlString] : nil;
    NSString *ext = BN_Lower(url.pathExtension);

    if ([ini isEqualToString:@"navigation"] || [ini isEqualToString:@"document"] || [m containsString:@"text/html"]) {
        return BrowserNetworkResourceTypeDocument;
    }
    if ([ini isEqualToString:@"xmlhttprequest"] || [ini isEqualToString:@"fetch"] || [ini isEqualToString:@"beacon"]) {
        return BrowserNetworkResourceTypeXHR;
    }
    if ([ini isEqualToString:@"css"] || [ini isEqualToString:@"link"] || [m containsString:@"text/css"] || [ext isEqualToString:@"css"]) {
        return BrowserNetworkResourceTypeStylesheet;
    }
    if ([ini isEqualToString:@"script"] || [m containsString:@"javascript"] || [m containsString:@"ecmascript"]
        || [ext isEqualToString:@"js"] || [ext isEqualToString:@"mjs"]) {
        return BrowserNetworkResourceTypeScript;
    }
    if ([ini isEqualToString:@"img"] || [ini isEqualToString:@"image"]
        || [m hasPrefix:@"image/"]
        || [@[ @"png", @"jpg", @"jpeg", @"gif", @"webp", @"svg", @"ico", @"avif", @"bmp" ] containsObject:ext]) {
        return BrowserNetworkResourceTypeImage;
    }
    if ([m hasPrefix:@"font/"] || [ini isEqualToString:@"css"] || [@[ @"woff", @"woff2", @"ttf", @"otf", @"eot" ] containsObject:ext]) {
        if ([@[ @"woff", @"woff2", @"ttf", @"otf", @"eot" ] containsObject:ext] || [m hasPrefix:@"font/"] || [m containsString:@"font"]) {
            return BrowserNetworkResourceTypeFont;
        }
    }
    if ([m hasPrefix:@"video/"] || [m hasPrefix:@"audio/"] || [@[ @"mp4", @"webm", @"mp3", @"m4a", @"wav" ] containsObject:ext]) {
        return BrowserNetworkResourceTypeMedia;
    }
    if ([m containsString:@"json"] || [ext isEqualToString:@"json"]) {
        return BrowserNetworkResourceTypeXHR;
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
    if (url.query.length > 0) {
        path = [path stringByAppendingFormat:@"?%@", url.query];
    }
    // 无 host 时仍尽量给出可辨路径
    if ([path isEqualToString:@"/"] && url.host.length) {
        return [NSString stringWithFormat:@"%@/", url.host];
    }
    return path;
}

- (NSString *)host {
    NSURL *url = self.urlString.length ? [NSURL URLWithString:self.urlString] : nil;
    return url.host ?: @"";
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
    if (self.resourceType == BrowserNetworkResourceTypeOther || inferred != BrowserNetworkResourceTypeOther) {
        if (self.resourceType == BrowserNetworkResourceTypeOther) {
            self.resourceType = inferred;
        }
    }
    if (durationMs > 0 || transferSize >= 0 || encodedBodySize >= 0) {
        // Timing 完成态：锁定，避免缓冲重拉或同 URL 再请求改写本行。
        [self lockSnapshot];
    }
}

@end
