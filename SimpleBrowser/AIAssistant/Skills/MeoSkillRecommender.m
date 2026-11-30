#import "MeoSkillRecommender.h"
#import "MeoSkill.h"

@implementation MeoSkillRecommender

+ (NSInteger)scoreSkill:(MeoSkill *)skill haystack:(NSString *)hay {
    if (hay.length == 0 || !skill.enabled) return 0;
    NSInteger score = 0;
    NSString *title = (skill.title ?: @"").lowercaseString;
    NSString *desc = (skill.skillDescription ?: @"").lowercaseString;
    NSString *sid = (skill.skillId ?: @"").lowercaseString;
    NSString *bodyHead = skill.body.length > 400
        ? [[skill.body substringToIndex:400] lowercaseString]
        : (skill.body ?: @"").lowercaseString;

    NSArray *tokens = [hay componentsSeparatedByCharactersInSet:
                       [NSCharacterSet characterSetWithCharactersInString:@" ./?&=_+#%-"]];
    for (NSString *raw in tokens) {
        NSString *t = raw.lowercaseString;
        if (t.length < 2) continue;
        if ([title containsString:t]) score += 6;
        if ([desc containsString:t]) score += 4;
        if ([sid containsString:t]) score += 5;
        if ([bodyHead containsString:t]) score += 2;
    }

    // 站点启发式
    if ([hay containsString:@"mp.weixin"] || [hay containsString:@"weixin.qq"]) {
        if ([sid containsString:@"wechat"] || [title containsString:@"公众号"] || [desc containsString:@"公众号"]) score += 12;
    }
    if ([hay containsString:@"xiaohongshu"] || [hay containsString:@"xhslink"] || [hay containsString:@"小红书"]) {
        if ([sid containsString:@"xhs"] || [title containsString:@"小红书"] || [desc containsString:@"小红书"]) score += 12;
    }
    if ([hay containsString:@"meeting"] || [hay containsString:@"纪要"] || [hay containsString:@"会议"]) {
        if ([sid containsString:@"meeting"] || [title containsString:@"纪要"] || [desc containsString:@"会议"]) score += 10;
    }
    if ([hay containsString:@"invest"] || [hay containsString:@"stock"] || [hay containsString:@"研报"] ||
        [hay containsString:@"eastmoney"] || [hay containsString:@"雪球"]) {
        if ([sid containsString:@"invest"] || [title containsString:@"投研"] || [desc containsString:@"投资"]) score += 10;
    }
    if (skill.starred) score += 2;
    return score;
}

+ (NSArray<MeoSkill *> *)recommendFromSkills:(NSArray<MeoSkill *> *)skills
                                    pageURL:(NSString *)pageURL
                              selectedText:(NSString *)selectedText
                                     limit:(NSUInteger)limit {
    NSMutableString *hay = [NSMutableString string];
    if (pageURL.length) [hay appendString:pageURL.lowercaseString];
    if (selectedText.length) {
        [hay appendString:@" "];
        NSString *sel = selectedText.length > 500 ? [selectedText substringToIndex:500] : selectedText;
        [hay appendString:sel.lowercaseString];
    }
    if (hay.length == 0) return @[];

    NSMutableArray *scored = [NSMutableArray array];
    for (MeoSkill *s in skills) {
        if (!s.enabled) continue;
        NSInteger sc = [self scoreSkill:s haystack:hay];
        if (sc < 6) continue;
        [scored addObject:@{ @"skill": s, @"score": @(sc) }];
    }
    [scored sortUsingComparator:^NSComparisonResult(NSDictionary *a, NSDictionary *b) {
        return [b[@"score"] compare:a[@"score"]];
    }];
    NSMutableArray *out = [NSMutableArray array];
    for (NSDictionary *row in scored) {
        [out addObject:row[@"skill"]];
        if (limit > 0 && out.count >= limit) break;
    }
    return out;
}

@end
