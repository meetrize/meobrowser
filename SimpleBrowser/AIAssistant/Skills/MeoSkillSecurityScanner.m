#import "MeoSkillSecurityScanner.h"
#import "MeoSkill.h"

NSString * const MeoSkillSecurityErrorDomain = @"MeoSkillSecurity";

static const unsigned long long kDefaultMaxBytes = 2ULL * 1024ULL * 1024ULL;

@implementation MeoSkillSecurityScanner

+ (instancetype)sharedScanner {
    static MeoSkillSecurityScanner *s;
    static dispatch_once_t once;
    dispatch_once(&once, ^{
        s = [[MeoSkillSecurityScanner alloc] init];
        s.maxPackageBytes = kDefaultMaxBytes;
    });
    return s;
}

- (NSError *)errorCode:(MeoSkillSecurityErrorCode)code message:(NSString *)msg {
    return [NSError errorWithDomain:MeoSkillSecurityErrorDomain code:code
                           userInfo:@{ NSLocalizedDescriptionKey: msg ?: @"安全检查未通过" }];
}

- (BOOL)isAllowedExtension:(NSString *)ext {
    static NSSet *ok;
    static dispatch_once_t once;
    dispatch_once(&once, ^{
        ok = [NSSet setWithArray:@[ @"", @"md", @"txt", @"json", @"yaml", @"yml", @"toml" ]];
    });
    return [ok containsObject:ext.lowercaseString];
}

- (BOOL)pathLooksDangerous:(NSString *)rel {
    NSString *n = rel.lowercaseString;
    if ([n containsString:@"../"] || [n hasPrefix:@"/"] || [n containsString:@"..\\"]) return YES;
    if ([n hasPrefix:@"scripts/"] || [n containsString:@"/scripts/"]) return YES;
    if ([n hasSuffix:@".sh"] || [n hasSuffix:@".bash"] || [n hasSuffix:@".zsh"] ||
        [n hasSuffix:@".py"] || [n hasSuffix:@".js"] || [n hasSuffix:@".mjs"] ||
        [n hasSuffix:@".command"] || [n hasSuffix:@".exe"] || [n hasSuffix:@".dylib"]) {
        return YES;
    }
    return NO;
}

- (BOOL)contentLooksSuspicious:(NSString *)text {
    if (text.length == 0) return NO;
    NSString *lower = text.lowercaseString;
    NSArray *patterns = @[
        @"#!/bin/",
        @"#!/usr/bin/",
        @"curl | bash",
        @"curl|bash",
        @"wget | sh",
        @"wget|sh",
        @"| bash",
        @"|bash",
        @"rm -rf /",
        @"osascript",
        @"nsapplescript",
        @"eval(",
        @"base64 -d",
        @"base64 --decode",
        @"subprocess.",
        @"popen(",
        @"system(",
        @"nsworkspace",
        @"launchctl",
    ];
    for (NSString *p in patterns) {
        if ([lower containsString:p]) return YES;
    }
    // 简单密钥泄漏形态
    if ([lower containsString:@"-----begin private key-----"]) return YES;
    if ([lower containsString:@"aws_secret_access_key"]) return YES;
    return NO;
}

- (BOOL)scanSkillMarkdown:(NSString *)markdown error:(NSError *__autoreleasing *)error {
    if (markdown.length == 0) {
        if (error) *error = [self errorCode:MeoSkillSecurityErrorMissingSkillMD message:@"缺少 SKILL.md 内容"];
        return NO;
    }
    if ((unsigned long long)[markdown lengthOfBytesUsingEncoding:NSUTF8StringEncoding] > self.maxPackageBytes) {
        if (error) *error = [self errorCode:MeoSkillSecurityErrorTooLarge message:@"技能内容超过 2MB 上限"];
        return NO;
    }
    if ([self contentLooksSuspicious:markdown]) {
        if (error) *error = [self errorCode:MeoSkillSecurityErrorSuspiciousContent
                                    message:@"技能正文含可疑指令或可执行痕迹，已拒绝安装"];
        return NO;
    }
    NSError *parseErr = nil;
    MeoSkill *skill = [MeoSkill skillByParsingSKILLMarkdown:markdown packagePath:nil error:&parseErr];
    if (!skill) {
        if (error) {
            *error = [self errorCode:MeoSkillSecurityErrorInvalidSkillMD
                             message:parseErr.localizedDescription ?: @"SKILL.md 无法解析"];
        }
        return NO;
    }
    return YES;
}

- (BOOL)scanPackageAtPath:(NSString *)packagePath error:(NSError *__autoreleasing *)error {
    if (packagePath.length == 0) {
        if (error) *error = [self errorCode:MeoSkillSecurityErrorMissingSkillMD message:@"无效包路径"];
        return NO;
    }
    NSFileManager *fm = NSFileManager.defaultManager;
    BOOL isDir = NO;
    if (![fm fileExistsAtPath:packagePath isDirectory:&isDir] || !isDir) {
        if (error) *error = [self errorCode:MeoSkillSecurityErrorMissingSkillMD message:@"技能包目录不存在"];
        return NO;
    }

    NSString *skillMD = [packagePath stringByAppendingPathComponent:@"SKILL.md"];
    if (![fm fileExistsAtPath:skillMD]) {
        if (error) *error = [self errorCode:MeoSkillSecurityErrorMissingSkillMD message:@"包内缺少 SKILL.md"];
        return NO;
    }

    unsigned long long total = 0;
    NSDirectoryEnumerator *en = [fm enumeratorAtPath:packagePath];
    for (NSString *rel in en) {
        if ([self pathLooksDangerous:rel]) {
            if (error) {
                *error = [self errorCode:MeoSkillSecurityErrorForbiddenFile
                                 message:[NSString stringWithFormat:@"拒绝危险文件：%@", rel]];
            }
            return NO;
        }
        NSString *ext = rel.pathExtension;
        if (![self isAllowedExtension:ext] && ![rel.lastPathComponent isEqualToString:@"SKILL.md"]) {
            // 无扩展名的非 SKILL 也挡一下可执行感
            NSDictionary *attrs = [fm attributesOfItemAtPath:[packagePath stringByAppendingPathComponent:rel] error:nil];
            if ([attrs[NSFileType] isEqual:NSFileTypeSymbolicLink]) {
                if (error) *error = [self errorCode:MeoSkillSecurityErrorPathTraversal message:@"拒绝符号链接"];
                return NO;
            }
            if (ext.length && ![self isAllowedExtension:ext]) {
                if (error) {
                    *error = [self errorCode:MeoSkillSecurityErrorForbiddenFile
                                     message:[NSString stringWithFormat:@"不允许的文件类型：%@", rel]];
                }
                return NO;
            }
        }
        NSDictionary *attrs = [fm attributesOfItemAtPath:[packagePath stringByAppendingPathComponent:rel] error:nil];
        if ([attrs[NSFileType] isEqual:NSFileTypeSymbolicLink]) {
            if (error) *error = [self errorCode:MeoSkillSecurityErrorPathTraversal message:@"拒绝符号链接"];
            return NO;
        }
        total += [attrs[NSFileSize] unsignedLongLongValue];
        if (total > self.maxPackageBytes) {
            if (error) *error = [self errorCode:MeoSkillSecurityErrorTooLarge message:@"技能包超过 2MB 上限"];
            return NO;
        }
        // 文本文件内容扫描
        if ([self isAllowedExtension:ext] || [rel.lastPathComponent.lowercaseString hasSuffix:@".md"]) {
            NSString *full = [packagePath stringByAppendingPathComponent:rel];
            NSString *text = [NSString stringWithContentsOfFile:full encoding:NSUTF8StringEncoding error:nil];
            if (text && [self contentLooksSuspicious:text]) {
                if (error) {
                    *error = [self errorCode:MeoSkillSecurityErrorSuspiciousContent
                                     message:[NSString stringWithFormat:@"文件含可疑内容：%@", rel]];
                }
                return NO;
            }
        }
    }

    NSString *md = [NSString stringWithContentsOfFile:skillMD encoding:NSUTF8StringEncoding error:nil];
    return [self scanSkillMarkdown:md error:error];
}

@end
