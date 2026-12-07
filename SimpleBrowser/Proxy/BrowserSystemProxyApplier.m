#import "BrowserSystemProxyApplier.h"
#import "BrowserProxyKeychain.h"
#import "BrowserProxyPreferences.h"
#import "BrowserProxyPrivilege.h"
#import <AppKit/AppKit.h>

@implementation BrowserSystemProxyApplier

+ (NSString *)runNetworksetup:(NSArray<NSString *> *)arguments error:(NSError **)error {
    NSTask *task = [[NSTask alloc] init];
    task.executableURL = [NSURL fileURLWithPath:@"/usr/sbin/networksetup"];
    task.arguments = arguments;
    NSPipe *outPipe = [NSPipe pipe];
    NSPipe *errPipe = [NSPipe pipe];
    task.standardOutput = outPipe;
    task.standardError = errPipe;
    NSError *launchError = nil;
    if (![task launchAndReturnError:&launchError]) {
        if (error) {
            *error = launchError;
        }
        return nil;
    }
    [task waitUntilExit];
    NSData *outData = [outPipe.fileHandleForReading readDataToEndOfFile];
    NSData *errData = [errPipe.fileHandleForReading readDataToEndOfFile];
    NSString *outStr = [[NSString alloc] initWithData:outData encoding:NSUTF8StringEncoding] ?: @"";
    NSString *errStr = [[NSString alloc] initWithData:errData encoding:NSUTF8StringEncoding] ?: @"";
    if (task.terminationStatus != 0) {
        if (error) {
            NSString *msg = errStr.length ? errStr : outStr;
            if (msg.length == 0) {
                msg = [NSString stringWithFormat:@"networksetup 失败（状态 %d）", task.terminationStatus];
            }
            *error = [NSError errorWithDomain:@"MeoBrowserProxy" code:task.terminationStatus
                                     userInfo:@{NSLocalizedDescriptionKey: [msg stringByTrimmingCharactersInSet:NSCharacterSet.whitespaceAndNewlineCharacterSet]}];
        }
        return nil;
    }
    return outStr;
}

+ (BOOL)runPrivilegedShell:(NSString *)shellScript error:(NSError **)error {
    // 优先走会话内缓存的 Authorization，避免每次弹密码。
    NSError *authError = nil;
    if ([[BrowserProxyPrivilege sharedPrivilege] runPrivilegedShell:shellScript error:&authError]) {
        return YES;
    }
    // 回退 AppleScript（部分系统上 AuthorizationExecuteWithPrivileges 不可用）。
    NSString *escaped = [[shellScript stringByReplacingOccurrencesOfString:@"\\" withString:@"\\\\"]
                         stringByReplacingOccurrencesOfString:@"\"" withString:@"\\\""];
    NSString *source = [NSString stringWithFormat:@"do shell script \"%@\" with administrator privileges", escaped];
    NSAppleScript *script = [[NSAppleScript alloc] initWithSource:source];
    NSDictionary *errInfo = nil;
    NSAppleEventDescriptor *result = [script executeAndReturnError:&errInfo];
    if (!result) {
        if (error) {
            NSString *msg = errInfo[NSAppleScriptErrorMessage]
                ?: (authError.localizedDescription ?: @"管理员授权失败或已取消");
            *error = [NSError errorWithDomain:@"MeoBrowserProxy" code:40
                                     userInfo:@{NSLocalizedDescriptionKey: msg}];
        }
        return NO;
    }
    return YES;
}

+ (NSString *)shellEscape:(NSString *)value {
    if (value.length == 0) {
        return @"''";
    }
    NSString *escaped = [value stringByReplacingOccurrencesOfString:@"'" withString:@"'\\''"];
    return [NSString stringWithFormat:@"'%@'", escaped];
}

+ (NSArray<NSString *> *)availableNetworkServiceNames {
    NSError *error = nil;
    NSString *out = [self runNetworksetup:@[ @"-listallnetworkservices" ] error:&error];
    if (!out) {
        return @[];
    }
    NSMutableArray<NSString *> *names = [NSMutableArray array];
    for (NSString *line in [out componentsSeparatedByCharactersInSet:NSCharacterSet.newlineCharacterSet]) {
        NSString *trimmed = [line stringByTrimmingCharactersInSet:NSCharacterSet.whitespaceAndNewlineCharacterSet];
        if (trimmed.length == 0) {
            continue;
        }
        if ([trimmed hasPrefix:@"An asterisk"]) {
            continue;
        }
        if ([trimmed hasPrefix:@"*"]) {
            continue; // disabled
        }
        [names addObject:trimmed];
    }
    return names;
}

+ (NSString *)resolvedNetworkServiceName {
    NSString *preferred = [BrowserProxyPreferences sharedPreferences].networkServiceName;
    NSArray<NSString *> *names = [self availableNetworkServiceNames];
    if (preferred.length > 0 && [names containsObject:preferred]) {
        return preferred;
    }
    if ([names containsObject:@"Wi-Fi"]) {
        return @"Wi-Fi";
    }
    return names.firstObject ?: @"Wi-Fi";
}

+ (NSDictionary *)parseProxyGetOutput:(NSString *)output {
    NSMutableDictionary *info = [NSMutableDictionary dictionary];
    for (NSString *line in [output componentsSeparatedByCharactersInSet:NSCharacterSet.newlineCharacterSet]) {
        NSRange colon = [line rangeOfString:@":"];
        if (colon.location == NSNotFound) {
            continue;
        }
        NSString *key = [[line substringToIndex:colon.location] stringByTrimmingCharactersInSet:NSCharacterSet.whitespaceCharacterSet];
        NSString *value = [[line substringFromIndex:colon.location + 1] stringByTrimmingCharactersInSet:NSCharacterSet.whitespaceCharacterSet];
        info[key] = value;
    }
    return info;
}

+ (BrowserSystemProxySnapshot *)readSnapshotForService:(NSString *)serviceName {
    BrowserSystemProxySnapshot *snap = [[BrowserSystemProxySnapshot alloc] init];
    snap.networkServiceName = serviceName;
    snap.capturedAt = [NSDate date].timeIntervalSince1970;

    NSDictionary *web = [self parseProxyGetOutput:[self runNetworksetup:@[ @"-getwebproxy", serviceName ] error:nil] ?: @""];
    snap.webEnabled = [web[@"Enabled"] isEqualToString:@"Yes"];
    snap.webHost = web[@"Server"] ?: @"";
    snap.webPort = [web[@"Port"] integerValue];

    NSDictionary *secure = [self parseProxyGetOutput:[self runNetworksetup:@[ @"-getsecurewebproxy", serviceName ] error:nil] ?: @""];
    snap.secureWebEnabled = [secure[@"Enabled"] isEqualToString:@"Yes"];
    snap.secureWebHost = secure[@"Server"] ?: @"";
    snap.secureWebPort = [secure[@"Port"] integerValue];

    NSDictionary *socks = [self parseProxyGetOutput:[self runNetworksetup:@[ @"-getsocksfirewallproxy", serviceName ] error:nil] ?: @""];
    snap.socksEnabled = [socks[@"Enabled"] isEqualToString:@"Yes"];
    snap.socksHost = socks[@"Server"] ?: @"";
    snap.socksPort = [socks[@"Port"] integerValue];

    NSDictionary *autoProxy = [self parseProxyGetOutput:[self runNetworksetup:@[ @"-getautoproxyurl", serviceName ] error:nil] ?: @""];
    snap.autoProxyURL = autoProxy[@"URL"] ?: @"";
    // Enabled 行在 getautoproxyurl 里可能是 URL / Enabled
    snap.autoProxyEnabled = [autoProxy[@"Enabled"] isEqualToString:@"Yes"];

    NSString *bypassOut = [self runNetworksetup:@[ @"-getproxybypassdomains", serviceName ] error:nil] ?: @"";
    NSMutableArray<NSString *> *bypass = [NSMutableArray array];
    for (NSString *line in [bypassOut componentsSeparatedByCharactersInSet:NSCharacterSet.newlineCharacterSet]) {
        NSString *t = [line stringByTrimmingCharactersInSet:NSCharacterSet.whitespaceAndNewlineCharacterSet];
        if (t.length == 0) {
            continue;
        }
        if ([t.lowercaseString containsString:@"there aren't any"] || [t.lowercaseString containsString:@"empty"]) {
            continue;
        }
        [bypass addObject:t];
    }
    snap.bypassDomains = bypass;
    return snap;
}

+ (NSString *)buildApplyShellForProfile:(BrowserProxyProfile *)profile service:(NSString *)service {
    NSMutableArray<NSString *> *cmds = [NSMutableArray array];
    NSString *svc = [self shellEscape:service];

    // 先清再设，避免残留
    [cmds addObject:[NSString stringWithFormat:@"/usr/sbin/networksetup -setwebproxystate %@ off", svc]];
    [cmds addObject:[NSString stringWithFormat:@"/usr/sbin/networksetup -setsecurewebproxystate %@ off", svc]];
    [cmds addObject:[NSString stringWithFormat:@"/usr/sbin/networksetup -setsocksfirewallproxystate %@ off", svc]];
    [cmds addObject:[NSString stringWithFormat:@"/usr/sbin/networksetup -setautoproxystate %@ off", svc]];

    if (profile.mode == BrowserProxyProfileModePACURL) {
        [cmds addObject:[NSString stringWithFormat:@"/usr/sbin/networksetup -setautoproxyurl %@ %@",
                         svc, [self shellEscape:profile.pacURL ?: @""]]];
        [cmds addObject:[NSString stringWithFormat:@"/usr/sbin/networksetup -setautoproxystate %@ on", svc]];
    } else {
        BrowserProxyEndpoint *http = profile.http;
        BrowserProxyEndpoint *https = profile.syncHTTPToHTTPS ? profile.http : profile.https;
        BrowserProxyEndpoint *socks = profile.socks;

        void (^setWeb)(NSString *flag, BrowserProxyEndpoint *ep, NSString *kind) =
        ^(NSString *setCmd, BrowserProxyEndpoint *ep, NSString *kind) {
            if (!ep.enabled || ep.host.length == 0 || ep.port <= 0) {
                return;
            }
            NSString *host = [self shellEscape:ep.host];
            NSString *port = [NSString stringWithFormat:@"%ld", (long)ep.port];
            if (ep.authEnabled && ep.username.length > 0) {
                NSString *pass = [BrowserProxyKeychain passwordForProfileID:profile.profileID kind:kind]
                    ?: (ep.passwordTransient ?: @"");
                [cmds addObject:[NSString stringWithFormat:
                                 @"/usr/sbin/networksetup %@ %@ %@ %@ on %@ %@",
                                 setCmd, svc, host, port,
                                 [self shellEscape:ep.username],
                                 [self shellEscape:pass]]];
            } else {
                [cmds addObject:[NSString stringWithFormat:
                                 @"/usr/sbin/networksetup %@ %@ %@ %@ off",
                                 setCmd, svc, host, port]];
            }
        };

        setWeb(@"-setwebproxy", http, @"http");
        if (http.enabled) {
            [cmds addObject:[NSString stringWithFormat:@"/usr/sbin/networksetup -setwebproxystate %@ on", svc]];
        }
        setWeb(@"-setsecurewebproxy", https, @"https");
        if (https.enabled || (profile.syncHTTPToHTTPS && http.enabled)) {
            [cmds addObject:[NSString stringWithFormat:@"/usr/sbin/networksetup -setsecurewebproxystate %@ on", svc]];
        }
        setWeb(@"-setsocksfirewallproxy", socks, @"socks");
        if (socks.enabled) {
            [cmds addObject:[NSString stringWithFormat:@"/usr/sbin/networksetup -setsocksfirewallproxystate %@ on", svc]];
        }
    }

    NSArray<NSString *> *bypass = profile.bypass.count ? profile.bypass : [BrowserProxyProfile defaultBypassList];
    NSMutableArray<NSString *> *escapedBypass = [NSMutableArray array];
    for (NSString *item in bypass) {
        [escapedBypass addObject:[self shellEscape:item]];
    }
    if (escapedBypass.count > 0) {
        [cmds addObject:[NSString stringWithFormat:@"/usr/sbin/networksetup -setproxybypassdomains %@ %@",
                         svc, [escapedBypass componentsJoinedByString:@" "]]];
    }

    return [cmds componentsJoinedByString:@"; "];
}

+ (NSString *)buildRestoreShellForSnapshot:(BrowserSystemProxySnapshot *)snapshot {
    NSString *svc = [self shellEscape:snapshot.networkServiceName];
    NSMutableArray<NSString *> *cmds = [NSMutableArray array];

    [cmds addObject:[NSString stringWithFormat:@"/usr/sbin/networksetup -setwebproxystate %@ off", svc]];
    [cmds addObject:[NSString stringWithFormat:@"/usr/sbin/networksetup -setsecurewebproxystate %@ off", svc]];
    [cmds addObject:[NSString stringWithFormat:@"/usr/sbin/networksetup -setsocksfirewallproxystate %@ off", svc]];
    [cmds addObject:[NSString stringWithFormat:@"/usr/sbin/networksetup -setautoproxystate %@ off", svc]];

    if (snapshot.webEnabled && snapshot.webHost.length && snapshot.webPort > 0) {
        [cmds addObject:[NSString stringWithFormat:@"/usr/sbin/networksetup -setwebproxy %@ %@ %ld off",
                         svc, [self shellEscape:snapshot.webHost], (long)snapshot.webPort]];
        [cmds addObject:[NSString stringWithFormat:@"/usr/sbin/networksetup -setwebproxystate %@ on", svc]];
    }
    if (snapshot.secureWebEnabled && snapshot.secureWebHost.length && snapshot.secureWebPort > 0) {
        [cmds addObject:[NSString stringWithFormat:@"/usr/sbin/networksetup -setsecurewebproxy %@ %@ %ld off",
                         svc, [self shellEscape:snapshot.secureWebHost], (long)snapshot.secureWebPort]];
        [cmds addObject:[NSString stringWithFormat:@"/usr/sbin/networksetup -setsecurewebproxystate %@ on", svc]];
    }
    if (snapshot.socksEnabled && snapshot.socksHost.length && snapshot.socksPort > 0) {
        [cmds addObject:[NSString stringWithFormat:@"/usr/sbin/networksetup -setsocksfirewallproxy %@ %@ %ld off",
                         svc, [self shellEscape:snapshot.socksHost], (long)snapshot.socksPort]];
        [cmds addObject:[NSString stringWithFormat:@"/usr/sbin/networksetup -setsocksfirewallproxystate %@ on", svc]];
    }
    if (snapshot.autoProxyEnabled && snapshot.autoProxyURL.length > 0) {
        [cmds addObject:[NSString stringWithFormat:@"/usr/sbin/networksetup -setautoproxyurl %@ %@",
                         svc, [self shellEscape:snapshot.autoProxyURL]]];
        [cmds addObject:[NSString stringWithFormat:@"/usr/sbin/networksetup -setautoproxystate %@ on", svc]];
    }
    if (snapshot.bypassDomains.count > 0) {
        NSMutableArray *escaped = [NSMutableArray array];
        for (NSString *item in snapshot.bypassDomains) {
            [escaped addObject:[self shellEscape:item]];
        }
        [cmds addObject:[NSString stringWithFormat:@"/usr/sbin/networksetup -setproxybypassdomains %@ %@",
                         svc, [escaped componentsJoinedByString:@" "]]];
    } else {
        [cmds addObject:[NSString stringWithFormat:@"/usr/sbin/networksetup -setproxybypassdomains %@ Empty", svc]];
    }
    return [cmds componentsJoinedByString:@"; "];
}

+ (BOOL)applyProfile:(BrowserProxyProfile *)profile
           toService:(NSString *)serviceName
               error:(NSError **)error {
    NSError *validError = nil;
    if (![profile isValid:&validError]) {
        if (error) {
            *error = validError;
        }
        return NO;
    }
    NSString *shell = [self buildApplyShellForProfile:profile service:serviceName];
    return [self runPrivilegedShell:shell error:error];
}

+ (BOOL)restoreSnapshot:(BrowserSystemProxySnapshot *)snapshot error:(NSError **)error {
    if (snapshot.networkServiceName.length == 0) {
        if (error) {
            *error = [NSError errorWithDomain:@"MeoBrowserProxy" code:41
                                     userInfo:@{NSLocalizedDescriptionKey: @"快照缺少网络服务名"}];
        }
        return NO;
    }
    NSString *shell = [self buildRestoreShellForSnapshot:snapshot];
    return [self runPrivilegedShell:shell error:error];
}

+ (BOOL)clearProxiesOnService:(NSString *)serviceName error:(NSError **)error {
    NSString *svc = [self shellEscape:serviceName];
    NSString *shell = [NSString stringWithFormat:
                       @"/usr/sbin/networksetup -setwebproxystate %@ off; "
                       @"/usr/sbin/networksetup -setsecurewebproxystate %@ off; "
                       @"/usr/sbin/networksetup -setsocksfirewallproxystate %@ off; "
                       @"/usr/sbin/networksetup -setautoproxystate %@ off",
                       svc, svc, svc, svc];
    return [self runPrivilegedShell:shell error:error];
}

+ (void)openSystemNetworkSettings {
    NSURL *url = [NSURL URLWithString:@"x-apple.systempreferences:com.apple.Network-Settings.extension"];
    if (url) {
        [[NSWorkspace sharedWorkspace] openURL:url];
        return;
    }
    [[NSWorkspace sharedWorkspace] openURL:[NSURL URLWithString:@"x-apple.systempreferences:com.apple.preference.network"]];
}

@end
