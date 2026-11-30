#import "MeoSkillRecipeBridge.h"
#import "MeoSkill.h"
#import "MeoSkillStore.h"
#import "AIPageContextRecipe.h"
#import "AIPageContextRecipeStore.h"
#import "AIPageContextBundle.h"

@implementation MeoSkillRecipeBridge

+ (NSString *)sanitizedSkillIdFromRecipeId:(NSString *)recipeId {
    NSString *raw = recipeId.lowercaseString ?: @"imported-recipe";
    NSMutableString *out = [NSMutableString string];
    for (NSUInteger i = 0; i < raw.length; i++) {
        unichar c = [raw characterAtIndex:i];
        if ((c >= 'a' && c <= 'z') || (c >= '0' && c <= '9') || c == '-') {
            [out appendFormat:@"%C", c];
        } else if (c == '_' || c == '.' || c == ' ') {
            [out appendString:@"-"];
        }
    }
    while ([out containsString:@"--"]) {
        [out replaceOccurrencesOfString:@"--" withString:@"-" options:0 range:NSMakeRange(0, out.length)];
    }
    if ([out hasPrefix:@"-"]) [out deleteCharactersInRange:NSMakeRange(0, 1)];
    if ([out hasSuffix:@"-"] && out.length > 1) [out deleteCharactersInRange:NSMakeRange(out.length - 1, 1)];
    if (out.length == 0) return @"imported-recipe";
    if (out.length > 64) return [out substringToIndex:64];
    return out;
}

+ (AIPageContextRecipe *)recipeFromSkill:(MeoSkill *)skill {
    AIPageContextRecipe *r = [[AIPageContextRecipe alloc] init];
    NSString *rid = skill.recipeId.length ? skill.recipeId
        : [NSString stringWithFormat:@"skill-%@", skill.skillId ?: @"unnamed"];
    r.recipeId = rid;
    r.title = skill.title.length ? skill.title : rid;
    r.userPrompt = skill.userPrompt.length ? skill.userPrompt : @"请按技能说明，结合当前引用处理。";
    r.systemHint = skill.body.length ? skill.body : @"";
    r.autoAttachLayers = skill.autoAttachLayers.count
        ? skill.autoAttachLayers
        : @[ AIPageContextLayerMeta, AIPageContextLayerArticle ];
    r.maxArticleChars = 50000;
    r.maxHtmlChars = 100000;
    r.userDefined = YES;
    r.showInSidebar = skill.showInSidebar || skill.starred;
    r.showInContextMenu = YES;
    r.contextMenuTopLevel = NO;
    r.autoSend = skill.autoSend;
    r.sortOrder = 400;
    return r;
}

+ (NSString *)skillMarkdownFromRecipe:(AIPageContextRecipe *)recipe {
    NSString *sid = [self sanitizedSkillIdFromRecipeId:recipe.recipeId];
    NSString *desc = recipe.title.length
        ? [NSString stringWithFormat:@"由 Recipe「%@」导出的技能。", recipe.title]
        : @"由 Recipe 导出的技能。";
    NSArray *layers = recipe.autoAttachLayers.count
        ? recipe.autoAttachLayers
        : @[ AIPageContextLayerMeta, AIPageContextLayerArticle ];
    NSString *attach = [layers componentsJoinedByString:@","];
    NSMutableString *md = [NSMutableString string];
    [md appendString:@"---\n"];
    [md appendFormat:@"name: %@\n", sid];
    [md appendFormat:@"description: %@\n", desc];
    [md appendString:@"license: MIT\n"];
    [md appendString:@"metadata:\n"];
    [md appendString:@"  meo.version: \"1.0.0\"\n"];
    [md appendString:@"  meo.locale: \"zh-Hans\"\n"];
    [md appendString:@"  meo.source: \"recipe-import\"\n"];
    if (recipe.recipeId.length) [md appendFormat:@"  meo.recipeId: %@\n", recipe.recipeId];
    if (attach.length) [md appendFormat:@"  meo.autoAttach: %@\n", attach];
    [md appendFormat:@"  meo.autoSend: \"%@\"\n", recipe.autoSend ? @"true" : @"false"];
    [md appendFormat:@"  meo.showInSidebar: \"%@\"\n", recipe.showInSidebar ? @"true" : @"false"];
    if (recipe.userPrompt.length) {
        NSString *up = [recipe.userPrompt stringByReplacingOccurrencesOfString:@"\"" withString:@"'"];
        // 多行 prompt 用简单转义写在一行
        up = [[up componentsSeparatedByCharactersInSet:[NSCharacterSet newlineCharacterSet]]
              componentsJoinedByString:@" "];
        [md appendFormat:@"  meo.userPrompt: \"%@\"\n", up];
    }
    [md appendString:@"---\n\n"];
    [md appendFormat:@"# %@\n\n", recipe.title ?: sid];
    if (recipe.systemHint.length) {
        [md appendString:recipe.systemHint];
        if (![recipe.systemHint hasSuffix:@"\n"]) [md appendString:@"\n"];
    } else {
        [md appendString:@"请依据用户引用与提示完成任务。\n"];
    }
    return md;
}

+ (NSString *)exportSkillToUserRecipe:(MeoSkill *)skill error:(NSError *__autoreleasing *)error {
    if (!skill) {
        if (error) {
            *error = [NSError errorWithDomain:@"MeoSkillRecipeBridge" code:1
                                     userInfo:@{ NSLocalizedDescriptionKey: @"无效技能" }];
        }
        return nil;
    }
    AIPageContextRecipe *r = [self recipeFromSkill:skill];
    if (![AIPageContextRecipeStore.sharedStore saveUserRecipe:r error:error]) return nil;
    return r.recipeId;
}

+ (MeoSkill *)importRecipeAsSkill:(AIPageContextRecipe *)recipe error:(NSError *__autoreleasing *)error {
    if (!recipe.recipeId.length) {
        if (error) {
            *error = [NSError errorWithDomain:@"MeoSkillRecipeBridge" code:2
                                     userInfo:@{ NSLocalizedDescriptionKey: @"Recipe 无效" }];
        }
        return nil;
    }
    NSString *md = [self skillMarkdownFromRecipe:recipe];
    NSString *sid = [self sanitizedSkillIdFromRecipeId:recipe.recipeId];
    NSString *tmp = [NSTemporaryDirectory() stringByAppendingPathComponent:
                     [NSString stringWithFormat:@"meo-skill-recipe-%@-%@", sid, NSUUID.UUID.UUIDString]];
    NSError *io = nil;
    if (![[NSFileManager defaultManager] createDirectoryAtPath:tmp withIntermediateDirectories:YES attributes:nil error:&io]) {
        if (error) *error = io;
        return nil;
    }
    NSString *mdPath = [tmp stringByAppendingPathComponent:@"SKILL.md"];
    if (![md writeToFile:mdPath atomically:YES encoding:NSUTF8StringEncoding error:&io]) {
        if (error) *error = io;
        return nil;
    }
    if (![MeoSkillStore.sharedStore installPackageAtPath:tmp preferredId:sid error:error]) {
        [[NSFileManager defaultManager] removeItemAtPath:tmp error:nil];
        return nil;
    }
    [[NSFileManager defaultManager] removeItemAtPath:tmp error:nil];
    return [MeoSkillStore.sharedStore skillWithId:sid];
}

@end
