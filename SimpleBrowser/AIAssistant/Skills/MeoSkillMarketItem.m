#import "MeoSkillMarketItem.h"

@implementation MeoSkillMarketItem

+ (instancetype)itemFromDictionary:(NSDictionary *)dict {
    if (![dict isKindOfClass:[NSDictionary class]]) return nil;
    NSString *sid = dict[@"id"] ?: dict[@"skillId"] ?: dict[@"name"];
    if (![sid isKindOfClass:[NSString class]] || sid.length == 0) return nil;

    MeoSkillMarketItem *item = [[MeoSkillMarketItem alloc] init];
    item.skillId = sid;
    item.title = [dict[@"title"] isKindOfClass:[NSString class]] ? dict[@"title"] : sid;
    NSString *desc = dict[@"description"] ?: dict[@"skillDescription"];
    item.skillDescription = [desc isKindOfClass:[NSString class]] ? desc : @"";
    item.version = [dict[@"version"] isKindOfClass:[NSString class]] ? dict[@"version"] : nil;
    item.license = [dict[@"license"] isKindOfClass:[NSString class]] ? dict[@"license"] : nil;
    item.locale = [dict[@"locale"] isKindOfClass:[NSString class]] ? dict[@"locale"] : nil;
    item.sourceLabel = [dict[@"source"] isKindOfClass:[NSString class]] ? dict[@"source"] : nil;
    item.author = [dict[@"author"] isKindOfClass:[NSString class]] ? dict[@"author"] : nil;
    item.downloadURL = [dict[@"downloadURL"] isKindOfClass:[NSString class]] ? dict[@"downloadURL"] : nil;
    item.skillMarkdown = [dict[@"skillMarkdown"] isKindOfClass:[NSString class]] ? dict[@"skillMarkdown"] : nil;
    if ([dict[@"tags"] isKindOfClass:[NSArray class]]) {
        NSMutableArray *tags = [NSMutableArray array];
        for (id t in dict[@"tags"]) {
            if ([t isKindOfClass:[NSString class]] && [t length]) [tags addObject:t];
        }
        item.tags = tags;
    }
    return item;
}

- (NSDictionary *)dictionaryRepresentation {
    NSMutableDictionary *d = [@{
        @"id": self.skillId ?: @"",
        @"title": self.title ?: @"",
        @"description": self.skillDescription ?: @"",
    } mutableCopy];
    if (self.version.length) d[@"version"] = self.version;
    if (self.license.length) d[@"license"] = self.license;
    if (self.locale.length) d[@"locale"] = self.locale;
    if (self.sourceLabel.length) d[@"source"] = self.sourceLabel;
    if (self.author.length) d[@"author"] = self.author;
    if (self.downloadURL.length) d[@"downloadURL"] = self.downloadURL;
    if (self.skillMarkdown.length) d[@"skillMarkdown"] = self.skillMarkdown;
    if (self.tags.count) d[@"tags"] = self.tags;
    return d;
}

- (BOOL)matchesQuery:(NSString *)query {
    if (query.length == 0) return YES;
    NSString *q = query.lowercaseString;
    NSMutableArray *parts = [NSMutableArray arrayWithObjects:
                             self.title ?: @"",
                             self.skillDescription ?: @"",
                             self.skillId ?: @"",
                             self.author ?: @"",
                             self.sourceLabel ?: @"", nil];
    for (NSString *t in self.tags) [parts addObject:t];
    NSString *hay = [[parts componentsJoinedByString:@" "] lowercaseString];
    return [hay containsString:q];
}

@end
