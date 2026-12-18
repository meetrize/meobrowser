#import "BrowserNetworkSession.h"
#import "BrowserNetworkPreferences.h"

NSNotificationName const BrowserNetworkSessionDidChangeNotification =
    @"BrowserNetworkSessionDidChangeNotification";

static const NSUInteger kMaxEntries = 2000;

@implementation BrowserNetworkSession {
    NSMutableDictionary<NSString *, BrowserNetworkEntry *> *_byLoadKey;
    NSMutableDictionary<NSString *, BrowserNetworkEntry *> *_byURL;
    BOOL _notifyScheduled;
}

- (instancetype)initWithTabID:(NSUUID *)tabID {
    self = [super init];
    if (self) {
        _tabID = [tabID copy];
        _entries = [NSMutableArray array];
        _byLoadKey = [NSMutableDictionary dictionary];
        _byURL = [NSMutableDictionary dictionary];
        _filterQuery = @"";
        _pageLoadID = 0;
        _recording = NO;
        _paused = NO;
        _notifyScheduled = NO;
    }
    return self;
}

- (void)postChange {
    // 合并刷新：加载期每条资源都通知会卡死主线程。
    if (_notifyScheduled) {
        return;
    }
    _notifyScheduled = YES;
    __weak typeof(self) weakSelf = self;
    dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(0.12 * NSEC_PER_SEC)),
                   dispatch_get_main_queue(), ^{
        __strong typeof(weakSelf) strongSelf = weakSelf;
        if (!strongSelf) {
            return;
        }
        strongSelf->_notifyScheduled = NO;
        [[NSNotificationCenter defaultCenter] postNotificationName:BrowserNetworkSessionDidChangeNotification
                                                            object:strongSelf];
    });
}

- (void)beginPageLoadClearingIfNeeded {
    self.pageLoadID += 1;
    if (![BrowserNetworkPreferences sharedPreferences].preserveHistoryOnNavigation) {
        [self clear];
    } else {
        [self postChange];
    }
}

- (void)clear {
    [self.entries removeAllObjects];
    [_byLoadKey removeAllObjects];
    [_byURL removeAllObjects];
    self.selectedEntry = nil;
    [self postChange];
}

- (void)trimIfNeeded {
    // 「保留历史」：不丢弃任何已记录请求。
    if ([BrowserNetworkPreferences sharedPreferences].preserveHistoryOnNavigation) {
        return;
    }
    while (self.entries.count > kMaxEntries) {
        BrowserNetworkEntry *old = self.entries.firstObject;
        [self.entries removeObjectAtIndex:0];
        if (old.resourceLoadKey.length) {
            [_byLoadKey removeObjectForKey:old.resourceLoadKey];
        }
        if (old.urlString.length && _byURL[old.urlString] == old) {
            [_byURL removeObjectForKey:old.urlString];
        }
        if (self.selectedEntry == old) {
            self.selectedEntry = nil;
        }
    }
}

- (void)mergeFieldsFrom:(BrowserNetworkEntry *)entry into:(BrowserNetworkEntry *)existing {
    if (existing.snapshotLocked) {
        // 快照已锁定：只填空缺，不改写已有字段；正文封存后绝不碰。
        if (existing.durationMs <= 0 && entry.durationMs > 0) existing.durationMs = entry.durationMs;
        if (existing.transferSize < 0 && entry.transferSize >= 0) existing.transferSize = entry.transferSize;
        if (existing.encodedBodySize < 0 && entry.encodedBodySize >= 0) existing.encodedBodySize = entry.encodedBodySize;
        if (existing.statusCode <= 0 && entry.statusCode > 0) existing.statusCode = entry.statusCode;
        if (existing.mimeType.length == 0 && entry.mimeType.length) existing.mimeType = entry.mimeType;
        if (!existing.bodySealed && (entry.bodyText.length || entry.bodyData.length)
            && existing.bodyText.length == 0 && existing.bodyData.length == 0) {
            existing.bodyText = entry.bodyText;
            existing.bodyData = entry.bodyData;
            existing.bodyState = entry.bodyState;
            existing.bodySource = entry.bodySource;
            existing.bodyError = entry.bodyError;
            [existing sealBody];
        }
        return;
    }
    if (entry.urlString.length) existing.urlString = entry.urlString;
    if (entry.method.length) existing.method = entry.method;
    if (entry.statusCode > 0) existing.statusCode = entry.statusCode;
    if (entry.mimeType.length) existing.mimeType = entry.mimeType;
    if (entry.statusText.length) existing.statusText = entry.statusText;
    if (entry.requestHeaders.count) existing.requestHeaders = entry.requestHeaders;
    if (entry.responseHeaders.count) existing.responseHeaders = entry.responseHeaders;
    if (entry.durationMs > 0) existing.durationMs = entry.durationMs;
    if (entry.transferSize >= 0) existing.transferSize = entry.transferSize;
    if (entry.encodedBodySize >= 0) existing.encodedBodySize = entry.encodedBodySize;
    if (entry.failed) {
        existing.failed = YES;
        existing.errorMessage = entry.errorMessage;
    }
    if (entry.fromCache) existing.fromCache = YES;
    if (entry.resourceType != BrowserNetworkResourceTypeOther) {
        existing.resourceType = entry.resourceType;
    }
    // 正文：已封存则跳过；否则仅在空正文时写入（钩子正文可填空壳）。
    if (!existing.bodySealed && (entry.bodyText.length || entry.bodyData.length)) {
        BOOL existingHasBody = (existing.bodyText.length > 0 || existing.bodyData.length > 0)
            && (existing.bodyState == BrowserNetworkBodyStateReady
                || existing.bodyState == BrowserNetworkBodyStateTruncated);
        if (!existingHasBody) {
            existing.bodyText = entry.bodyText;
            existing.bodyData = entry.bodyData;
            existing.bodyState = entry.bodyState;
            existing.bodySource = entry.bodySource;
            existing.bodyError = entry.bodyError;
            [existing sealBody];
        }
    }
    if (entry.snapshotLocked) {
        [existing lockSnapshot];
    }
    if (entry.bodySealed) {
        existing.bodySealed = YES;
        [existing lockSnapshot];
    }
}

- (void)removeEntry:(BrowserNetworkEntry *)entry {
    if (!entry) return;
    NSUInteger idx = [self.entries indexOfObjectIdenticalTo:entry];
    if (idx != NSNotFound) {
        [self.entries removeObjectAtIndex:idx];
    }
    if (entry.resourceLoadKey.length && _byLoadKey[entry.resourceLoadKey] == entry) {
        [_byLoadKey removeObjectForKey:entry.resourceLoadKey];
    }
    // 清掉可能登记过的别名 key
    NSArray<NSString *> *aliasKeys = _byLoadKey.allKeys;
    for (NSString *k in aliasKeys) {
        if (_byLoadKey[k] == entry) {
            [_byLoadKey removeObjectForKey:k];
        }
    }
    if (entry.urlString.length && _byURL[entry.urlString] == entry) {
        [_byURL removeObjectForKey:entry.urlString];
    }
    if (self.selectedEntry == entry) {
        self.selectedEntry = nil;
    }
    [self postChange];
}

- (void)upsertEntry:(BrowserNetworkEntry *)entry {
    if (!entry) return;
    // 已在列表中的对象再次 upsert：只更新索引，绝不按 URL 并到别的行。
    if ([self.entries containsObject:entry]) {
        if (entry.urlString.length == 0) {
            // 幽灵空壳：无 URL 不留在列表里
            [self removeEntry:entry];
            return;
        }
        // 禁止把历史行的 pageLoadID「抬」到当前世代。
        if (!entry.snapshotLocked) {
            entry.pageLoadID = self.pageLoadID;
        }
        if (entry.resourceLoadKey.length) {
            _byLoadKey[entry.resourceLoadKey] = entry;
        }
        if (entry.urlString.length) {
            _byURL[entry.urlString] = entry;
        }
        [self postChange];
        return;
    }

    BrowserNetworkEntry *existing = nil;
    if (entry.resourceLoadKey.length) {
        existing = _byLoadKey[entry.resourceLoadKey];
    }
    // 禁止「同 URL 只留一行」。仅同 resourceLoadKey（同一次网络加载生命周期）合并补全。
    // Timing ↔ ResourceLoad 双源补全由调用方用 nearStartTime 匹配后再 upsert 同一对象/同一 key。

    if (existing) {
        [self mergeFieldsFrom:entry into:existing];
        if (entry.resourceLoadKey.length) {
            existing.resourceLoadKey = entry.resourceLoadKey;
            _byLoadKey[entry.resourceLoadKey] = existing;
        }
        if (existing.urlString.length) {
            _byURL[existing.urlString] = existing;
        } else {
            [self removeEntry:existing];
            return;
        }
        // 不改写已落盘历史条目的 pageLoadID（避免导航后 Timing 回填把旧行「挪」到新世代）。
    } else {
        // 新建行必须有 URL；WebKit ResourceLoad 偶发 complete-only 空壳不入库。
        if (entry.urlString.length == 0) {
            return;
        }
        entry.pageLoadID = self.pageLoadID;
        [self.entries addObject:entry];
        if (entry.resourceLoadKey.length) {
            _byLoadKey[entry.resourceLoadKey] = entry;
        }
        if (entry.urlString.length) {
            _byURL[entry.urlString] = entry;
        }
        [self trimIfNeeded];
    }
    [self postChange];
}

- (void)registerAliasKey:(NSString *)key forEntry:(BrowserNetworkEntry *)entry {
    if (key.length == 0 || !entry) return;
    _byLoadKey[key] = entry;
}

- (BrowserNetworkEntry *)entryWithResourceLoadKey:(NSString *)key {
    if (key.length == 0) return nil;
    return _byLoadKey[key];
}

- (BrowserNetworkEntry *)entryMatchingURL:(NSString *)urlString {
    if (urlString.length == 0) return nil;
    return _byURL[urlString];
}

- (BrowserNetworkEntry *)entryMatchingURL:(NSString *)urlString
                                   method:(NSString *)method
                            nearStartTime:(NSTimeInterval)startTime
                                tolerance:(NSTimeInterval)toleranceSeconds {
    if (urlString.length == 0) return nil;
    NSString *wantMethod = method.length ? method.uppercaseString : nil;
    BrowserNetworkEntry *best = nil;
    NSTimeInterval bestDelta = DBL_MAX;
    // 从尾部扫：同 URL 重复请求时优先命中最近一次。
    for (NSInteger i = (NSInteger)self.entries.count - 1; i >= 0; i--) {
        BrowserNetworkEntry *e = self.entries[(NSUInteger)i];
        if (![e.urlString isEqualToString:urlString]) continue;
        if (wantMethod.length && e.method.length
            && ![e.method.uppercaseString isEqualToString:wantMethod]) {
            continue;
        }
        NSTimeInterval delta = fabs(e.startTime - startTime);
        if (delta > toleranceSeconds) continue;
        if (delta < bestDelta) {
            bestDelta = delta;
            best = e;
            if (delta < 0.001) break;
        }
    }
    return best;
}

- (BOOL)entry:(BrowserNetworkEntry *)e matchesFilterType:(BrowserNetworkFilterType)type {
    switch (type) {
        case BrowserNetworkFilterTypeAll: return YES;
        case BrowserNetworkFilterTypeDocument: return e.resourceType == BrowserNetworkResourceTypeDocument;
        case BrowserNetworkFilterTypeStylesheet: return e.resourceType == BrowserNetworkResourceTypeStylesheet;
        case BrowserNetworkFilterTypeImage: return e.resourceType == BrowserNetworkResourceTypeImage;
        case BrowserNetworkFilterTypeFont: return e.resourceType == BrowserNetworkResourceTypeFont;
        case BrowserNetworkFilterTypeScript: return e.resourceType == BrowserNetworkResourceTypeScript;
        case BrowserNetworkFilterTypeXHR: return e.resourceType == BrowserNetworkResourceTypeXHR;
        case BrowserNetworkFilterTypeOther:
            return e.resourceType == BrowserNetworkResourceTypeOther
                || e.resourceType == BrowserNetworkResourceTypeMedia;
    }
    return YES;
}

- (NSArray<BrowserNetworkEntry *> *)filteredEntries {
    NSString *q = self.filterQuery.lowercaseString ?: @"";
    BrowserNetworkPreferences *prefs = [BrowserNetworkPreferences sharedPreferences];
    NSTimeInterval slow = prefs.slowRequestThresholdMs;
    NSMutableArray<BrowserNetworkEntry *> *out = [NSMutableArray array];
    for (BrowserNetworkEntry *e in self.entries) {
        // 无 URL 的幽灵行不展示（防御：正常不应再入库）
        if (e.urlString.length == 0) continue;
        if ([prefs urlStringIsExcluded:e.urlString]) continue;
        if (![self entry:e matchesFilterType:self.filterType]) continue;
        if (self.filterFailuresOnly && !(e.failed || e.statusCode >= 400)) continue;
        if (self.filterThirdPartyOnly) {
            NSString *docHost = self.documentHost.lowercaseString ?: @"";
            NSString *host = e.host.lowercaseString ?: @"";
            if (docHost.length == 0 || host.length == 0 || [host isEqualToString:docHost]) continue;
        }
        if (self.filterSlowOnly && e.durationMs < slow) continue;
        if (self.filterCachedOnly && !e.fromCache) continue;
        if (self.filterRedirectsOnly
            && !(e.statusCode >= 300 && e.statusCode < 400)) continue;
        if (self.filterMutatingOnly) {
            NSString *m = e.method.uppercaseString ?: @"GET";
            if ([m isEqualToString:@"GET"] || [m isEqualToString:@"HEAD"] || [m isEqualToString:@"OPTIONS"]) {
                continue;
            }
        }
        if (q.length > 0) {
            NSString *hay = [[NSString stringWithFormat:@"%@ %@ %@", e.urlString ?: @"", e.host ?: @"", e.shortName ?: @""] lowercaseString];
            if (q.length && [q containsString:@"*"]) {
                NSString *pattern = [NSString stringWithFormat:@"*%@*", [[q stringByReplacingOccurrencesOfString:@"*" withString:@""] lowercaseString]];
                (void)pattern;
                // simple: treat * as wildcard by splitting
                NSArray *parts = [q componentsSeparatedByString:@"*"];
                NSUInteger pos = 0;
                BOOL ok = YES;
                for (NSString *part in parts) {
                    if (part.length == 0) continue;
                    NSRange r = [hay rangeOfString:part options:0 range:NSMakeRange(pos, hay.length - pos)];
                    if (r.location == NSNotFound) { ok = NO; break; }
                    pos = NSMaxRange(r);
                }
                if (!ok) continue;
            } else if (![hay containsString:q]) {
                continue;
            }
        }
        [out addObject:e];
    }
    if (out.count <= 1) {
        return out;
    }
    if (prefs.listSortByDuration) {
        BOOL asc = prefs.listDurationAscending;
        [out sortUsingComparator:^NSComparisonResult(BrowserNetworkEntry *a, BrowserNetworkEntry *b) {
            NSTimeInterval da = a.durationMs;
            NSTimeInterval db = b.durationMs;
            // 未知耗时沉底（正序）或沉顶（倒序时仍靠后，便于先看有数据的慢请求）
            BOOL aUnknown = (da <= 0);
            BOOL bUnknown = (db <= 0);
            if (aUnknown != bUnknown) {
                return aUnknown ? NSOrderedDescending : NSOrderedAscending;
            }
            if (da < db) return asc ? NSOrderedAscending : NSOrderedDescending;
            if (da > db) return asc ? NSOrderedDescending : NSOrderedAscending;
            // 同耗时：较新在前
            if (a.startTime < b.startTime) return NSOrderedDescending;
            if (a.startTime > b.startTime) return NSOrderedAscending;
            return NSOrderedSame;
        }];
        return out;
    }
    // 存储仍按追加顺序（旧→新）；展示默认倒序，最新在上。
    if (prefs.listNewestFirst) {
        return [[out reverseObjectEnumerator] allObjects];
    }
    return out;
}

- (NSDictionary<NSNumber *, NSNumber *> *)countsByType {
    NSMutableDictionary<NSNumber *, NSNumber *> *d = [NSMutableDictionary dictionary];
    d[@(BrowserNetworkFilterTypeAll)] = @(self.entries.count);
    NSInteger doc = 0, css = 0, img = 0, font = 0, js = 0, xhr = 0, other = 0;
    for (BrowserNetworkEntry *e in self.entries) {
        switch (e.resourceType) {
            case BrowserNetworkResourceTypeDocument: doc++; break;
            case BrowserNetworkResourceTypeStylesheet: css++; break;
            case BrowserNetworkResourceTypeImage: img++; break;
            case BrowserNetworkResourceTypeFont: font++; break;
            case BrowserNetworkResourceTypeScript: js++; break;
            case BrowserNetworkResourceTypeXHR: xhr++; break;
            default: other++; break;
        }
    }
    d[@(BrowserNetworkFilterTypeDocument)] = @(doc);
    d[@(BrowserNetworkFilterTypeStylesheet)] = @(css);
    d[@(BrowserNetworkFilterTypeImage)] = @(img);
    d[@(BrowserNetworkFilterTypeFont)] = @(font);
    d[@(BrowserNetworkFilterTypeScript)] = @(js);
    d[@(BrowserNetworkFilterTypeXHR)] = @(xhr);
    d[@(BrowserNetworkFilterTypeOther)] = @(other);
    return d;
}

@end
