#import "MeoSkillZIPExtractor.h"

@implementation MeoSkillZIPExtractor

+ (NSURL *)extractZipAtURL:(NSURL *)zipURL
               toDirectory:(NSURL *)destDirectory
                     error:(NSError *__autoreleasing *)error {
    if (!zipURL.path.length || !destDirectory.path.length) {
        if (error) {
            *error = [NSError errorWithDomain:@"MeoSkillZIP" code:1
                                     userInfo:@{ NSLocalizedDescriptionKey: @"无效的 ZIP 路径" }];
        }
        return nil;
    }
    NSFileManager *fm = NSFileManager.defaultManager;
    [fm createDirectoryAtURL:destDirectory withIntermediateDirectories:YES attributes:nil error:nil];

    NSTask *task = [[NSTask alloc] init];
    task.executableURL = [NSURL fileURLWithPath:@"/usr/bin/ditto"];
    task.arguments = @[ @"-x", @"-k", zipURL.path, destDirectory.path ];
    task.standardOutput = [NSPipe pipe];
    task.standardError = [NSPipe pipe];
    NSError *launchErr = nil;
    if (![task launchAndReturnError:&launchErr]) {
        if (error) *error = launchErr;
        return nil;
    }
    [task waitUntilExit];
    if (task.terminationStatus != 0) {
        if (error) {
            *error = [NSError errorWithDomain:@"MeoSkillZIP" code:2
                                     userInfo:@{ NSLocalizedDescriptionKey: @"ZIP 解压失败" }];
        }
        return nil;
    }

    NSString *root = destDirectory.path;
    NSString *direct = [root stringByAppendingPathComponent:@"SKILL.md"];
    if ([fm fileExistsAtPath:direct]) {
        return destDirectory;
    }

    NSArray *children = [fm contentsOfDirectoryAtPath:root error:nil];
    for (NSString *name in children) {
        if ([name hasPrefix:@"."]) continue;
        if ([name containsString:@".."]) continue;
        NSString *child = [root stringByAppendingPathComponent:name];
        BOOL isDir = NO;
        if (![fm fileExistsAtPath:child isDirectory:&isDir] || !isDir) continue;
        NSString *md = [child stringByAppendingPathComponent:@"SKILL.md"];
        if ([fm fileExistsAtPath:md]) {
            return [NSURL fileURLWithPath:child];
        }
    }

    if (error) {
        *error = [NSError errorWithDomain:@"MeoSkillZIP" code:3
                                 userInfo:@{ NSLocalizedDescriptionKey: @"ZIP 内未找到 SKILL.md" }];
    }
    return nil;
}

@end
