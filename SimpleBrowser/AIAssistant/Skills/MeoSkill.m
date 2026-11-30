#import "MeoSkill.h"

@implementation MeoSkill

static NSString *MeoTrim(NSString *s) {
    return [s stringByTrimmingCharactersInSet:NSCharacterSet.whitespaceAndNewlineCharacterSet];
}

static NSString *MeoUnquote(NSString *s) {
    NSString *t = MeoTrim(s);
    if (t.length >= 2) {
        unichar a = [t characterAtIndex:0];
        unichar b = [t characterAtIndex:t.length - 1];
        if ((a == '"' && b == '"') || (a == '\'' && b == '\'')) {
            return [t substringWithRange:NSMakeRange(1, t.length - 2)];
        }
    }
    return t;
}

static BOOL MeoValidSkillId(NSString *name) {
    if (name.length == 0 || name.length > 64) return NO;
    if ([name hasPrefix:@"-"] || [name hasSuffix:@"-"]) return NO;
    if ([name containsString:@"--"]) return NO;
    NSCharacterSet *ok = [NSCharacterSet characterSetWithCharactersInString:
                          @"abcdefghijklmnopqrstuvwxyz0123456789-"];
    return [name rangeOfCharacterFromSet:ok.invertedSet].location == NSNotFound;
}

+ (nullable instancetype)skillByParsingSKILLMarkdown:(NSString *)markdown
                                         packagePath:(NSString *)packagePath
                                               error:(NSError *__autoreleasing *)error {
    NSString *raw = markdown ?: @"";
    if (raw.length == 0) {
        if (error) {
            *error = [NSError errorWithDomain:@"MeoSkill" code:1
                                     userInfo:@{ NSLocalizedDescriptionKey: @"空的 SKILL.md" }];
        }
        return nil;
    }

    NSString *front = nil;
    NSString *body = raw;
    if ([raw hasPrefix:@"---"]) {
        NSRange rest = NSMakeRange(3, raw.length - 3);
        // 跳过首行后的换行
        if (rest.length && ([raw characterAtIndex:3] == '\n' || [raw characterAtIndex:3] == '\r')) {
            NSUInteger i = 3;
            while (i < raw.length && ([raw characterAtIndex:i] == '\n' || [raw characterAtIndex:i] == '\r')) i++;
            rest = NSMakeRange(i, raw.length - i);
        }
        NSRange end = [raw rangeOfString:@"\n---" options:0 range:rest];
        if (end.location == NSNotFound) {
            end = [raw rangeOfString:@"\r\n---" options:0 range:rest];
        }
        if (end.location != NSNotFound) {
            front = [raw substringWithRange:NSMakeRange(rest.location, end.location - rest.location)];
            NSUInteger bodyStart = end.location + end.length;
            while (bodyStart < raw.length &&
                   ([raw characterAtIndex:bodyStart] == '\n' || [raw characterAtIndex:bodyStart] == '\r')) {
                bodyStart++;
            }
            body = [raw substringFromIndex:bodyStart];
        }
    }

    NSMutableDictionary *fields = [NSMutableDictionary dictionary];
    NSMutableDictionary *meta = [NSMutableDictionary dictionary];
    BOOL inMeta = NO;
    for (NSString *line in [front ?: @"" componentsSeparatedByCharactersInSet:
                            [NSCharacterSet newlineCharacterSet]]) {
        NSString *t = MeoTrim(line);
        if (t.length == 0 || [t hasPrefix:@"#"]) continue;
        if ([t isEqualToString:@"metadata:"] || [t hasPrefix:@"metadata:"]) {
            inMeta = YES;
            continue;
        }
        NSRange colon = [t rangeOfString:@":"];
        if (colon.location == NSNotFound) continue;
        NSString *key = MeoTrim([t substringToIndex:colon.location]);
        NSString *val = MeoUnquote([t substringFromIndex:colon.location + 1]);
        if (inMeta) {
            if ([key hasPrefix:@"meo."] || [key containsString:@"."]) {
                meta[key] = val;
            } else if ([t hasPrefix:@" "] || [t hasPrefix:@"\t"] || [key hasPrefix:@"meo"]) {
                meta[key] = val;
            } else {
                inMeta = NO;
                fields[key] = val;
            }
        } else {
            fields[key] = val;
        }
    }

    NSString *name = MeoTrim(fields[@"name"] ?: @"");
    NSString *desc = MeoTrim(fields[@"description"] ?: @"");
    if (!MeoValidSkillId(name)) {
        if (error) {
            *error = [NSError errorWithDomain:@"MeoSkill" code:2
                                     userInfo:@{ NSLocalizedDescriptionKey: @"无效的 skill name" }];
        }
        return nil;
    }
    if (desc.length == 0) {
        if (error) {
            *error = [NSError errorWithDomain:@"MeoSkill" code:3
                                     userInfo:@{ NSLocalizedDescriptionKey: @"缺少 description" }];
        }
        return nil;
    }

    MeoSkill *s = [[MeoSkill alloc] init];
    s.skillId = name;
    s.skillDescription = desc;
    s.body = body ?: @"";
    s.license = fields[@"license"];
    s.packagePath = packagePath;
    s.version = meta[@"meo.version"] ?: meta[@"version"];
    s.source = meta[@"meo.source"] ?: meta[@"source"];
    s.recipeId = meta[@"meo.recipeId"] ?: meta[@"meo.recipe-id"];
    s.userPrompt = meta[@"meo.userPrompt"] ?: meta[@"meo.user-prompt"];
    NSString *attach = meta[@"meo.autoAttach"] ?: meta[@"meo.auto-attach"] ?: @"";
    if (attach.length) {
        NSMutableArray *layers = [NSMutableArray array];
        for (NSString *p in [attach componentsSeparatedByString:@","]) {
            NSString *x = MeoTrim(p);
            if (x.length) [layers addObject:x];
        }
        s.autoAttachLayers = layers;
    } else {
        s.autoAttachLayers = @[];
    }
    NSString *autoSendRaw = meta[@"meo.autoSend"] ?: meta[@"meo.auto-send"] ?: @"true";
    if (![autoSendRaw isKindOfClass:[NSString class]]) autoSendRaw = @"true";
    NSString *autoSend = autoSendRaw.lowercaseString;
    s.autoSend = ![autoSend isEqualToString:@"false"] && ![autoSend isEqualToString:@"0"] && ![autoSend isEqualToString:@"no"];
    NSString *showRaw = meta[@"meo.showInSidebar"] ?: meta[@"meo.show-in-sidebar"] ?: @"false";
    if (![showRaw isKindOfClass:[NSString class]]) showRaw = @"false";
    NSString *show = showRaw.lowercaseString;
    s.showInSidebar = [show isEqualToString:@"true"] || [show isEqualToString:@"1"] || [show isEqualToString:@"yes"];
    s.enabled = YES;

    // 标题：正文首个 # 标题，否则用 name
    NSString *title = name;
    for (NSString *line in [body componentsSeparatedByCharactersInSet:[NSCharacterSet newlineCharacterSet]]) {
        NSString *lt = MeoTrim(line);
        if ([lt hasPrefix:@"# "]) {
            title = MeoTrim([lt substringFromIndex:2]);
            break;
        }
    }
    s.title = title.length ? title : name;
    return s;
}

- (NSDictionary *)indexEntry {
    NSMutableDictionary *d = [@{
        @"id": self.skillId ?: @"",
        @"title": self.title ?: @"",
        @"description": self.skillDescription ?: @"",
        @"starred": @(self.starred),
        @"bundled": @(self.bundled),
        @"enabled": @(self.enabled),
        @"autoSend": @(self.autoSend),
        @"showInSidebar": @(self.showInSidebar),
    } mutableCopy];
    if (self.version.length) d[@"version"] = self.version;
    if (self.recipeId.length) d[@"recipeId"] = self.recipeId;
    if (self.source.length) d[@"source"] = self.source;
    if (self.packagePath.length) d[@"packagePath"] = self.packagePath;
    if (self.lastUsedAt) d[@"lastUsedAt"] = @([self.lastUsedAt timeIntervalSince1970]);
    if (self.userPrompt.length) d[@"userPrompt"] = self.userPrompt;
    if (self.autoAttachLayers.count) d[@"autoAttach"] = self.autoAttachLayers;
    return d;
}

+ (instancetype)skillFromIndexEntry:(NSDictionary *)entry {
    MeoSkill *s = [[MeoSkill alloc] init];
    s.skillId = [entry[@"id"] isKindOfClass:[NSString class]] ? entry[@"id"] : @"";
    s.title = [entry[@"title"] isKindOfClass:[NSString class]] ? entry[@"title"] : s.skillId;
    s.skillDescription = [entry[@"description"] isKindOfClass:[NSString class]] ? entry[@"description"] : @"";
    s.starred = [entry[@"starred"] boolValue];
    s.bundled = [entry[@"bundled"] boolValue];
    s.enabled = entry[@"enabled"] ? [entry[@"enabled"] boolValue] : YES;
    s.autoSend = entry[@"autoSend"] ? [entry[@"autoSend"] boolValue] : YES;
    s.showInSidebar = [entry[@"showInSidebar"] boolValue];
    s.version = [entry[@"version"] isKindOfClass:[NSString class]] ? entry[@"version"] : nil;
    s.recipeId = [entry[@"recipeId"] isKindOfClass:[NSString class]] ? entry[@"recipeId"] : nil;
    s.source = [entry[@"source"] isKindOfClass:[NSString class]] ? entry[@"source"] : nil;
    s.packagePath = [entry[@"packagePath"] isKindOfClass:[NSString class]] ? entry[@"packagePath"] : nil;
    s.userPrompt = [entry[@"userPrompt"] isKindOfClass:[NSString class]] ? entry[@"userPrompt"] : nil;
    if ([entry[@"autoAttach"] isKindOfClass:[NSArray class]]) {
        s.autoAttachLayers = entry[@"autoAttach"];
    } else {
        s.autoAttachLayers = @[];
    }
    if ([entry[@"lastUsedAt"] respondsToSelector:@selector(doubleValue)]) {
        s.lastUsedAt = [NSDate dateWithTimeIntervalSince1970:[entry[@"lastUsedAt"] doubleValue]];
    }
    s.body = @"";
    return s;
}

@end
