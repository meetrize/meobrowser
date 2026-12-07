#import "BrowserProxyPrivilege.h"
#import <Security/Authorization.h>
#import <Security/AuthorizationTags.h>

@interface BrowserProxyPrivilege ()
@property (nonatomic, assign) AuthorizationRef authRef;
@property (nonatomic, assign) BOOL authorized;
@end

@implementation BrowserProxyPrivilege

+ (instancetype)sharedPrivilege {
    static BrowserProxyPrivilege *priv;
    static dispatch_once_t onceToken;
    dispatch_once(&onceToken, ^{
        priv = [[BrowserProxyPrivilege alloc] init];
    });
    return priv;
}

- (void)dealloc {
    [self invalidate];
}

- (void)invalidate {
    if (self.authRef) {
        AuthorizationFree(self.authRef, kAuthorizationFlagDestroyRights);
        self.authRef = NULL;
    }
    self.authorized = NO;
}

- (BOOL)authorizeIfNeeded:(NSError **)error {
    if (self.authorized && self.authRef) {
        return YES;
    }
    AuthorizationRef ref = NULL;
    OSStatus status = AuthorizationCreate(NULL, kAuthorizationEmptyEnvironment, kAuthorizationFlagDefaults, &ref);
    if (status != errAuthorizationSuccess || !ref) {
        if (error) {
            *error = [NSError errorWithDomain:@"MeoBrowserProxy" code:status
                                     userInfo:@{NSLocalizedDescriptionKey: @"无法创建管理员授权会话"}];
        }
        return NO;
    }

    AuthorizationItem items = { kAuthorizationRightExecute, 0, NULL, 0 };
    AuthorizationRights rights = { 1, &items };
    AuthorizationFlags flags = kAuthorizationFlagDefaults
        | kAuthorizationFlagInteractionAllowed
        | kAuthorizationFlagPreAuthorize
        | kAuthorizationFlagExtendRights;
    status = AuthorizationCopyRights(ref, &rights, kAuthorizationEmptyEnvironment, flags, NULL);
    if (status != errAuthorizationSuccess) {
        AuthorizationFree(ref, kAuthorizationFlagDefaults);
        if (error) {
            NSString *msg = (status == errAuthorizationCanceled)
                ? @"已取消管理员授权"
                : @"管理员授权失败";
            *error = [NSError errorWithDomain:@"MeoBrowserProxy" code:status
                                     userInfo:@{NSLocalizedDescriptionKey: msg}];
        }
        return NO;
    }

    if (self.authRef) {
        AuthorizationFree(self.authRef, kAuthorizationFlagDestroyRights);
    }
    self.authRef = ref;
    self.authorized = YES;
    return YES;
}

- (BOOL)runPrivilegedShell:(NSString *)shellScript error:(NSError **)error {
    if (shellScript.length == 0) {
        if (error) {
            *error = [NSError errorWithDomain:@"MeoBrowserProxy" code:42
                                     userInfo:@{NSLocalizedDescriptionKey: @"空的代理命令"}];
        }
        return NO;
    }
    if (![self authorizeIfNeeded:error]) {
        return NO;
    }

    // AuthorizationExecuteWithPrivileges 参数必须是可写的 C 字符串数组。
    const char *scriptUTF8 = shellScript.UTF8String;
    char *argv[3];
    argv[0] = strdup("-c");
    argv[1] = strdup(scriptUTF8 ?: "");
    argv[2] = NULL;

    FILE *pipe = NULL;
    OSStatus status = errAuthorizationSuccess;
#pragma clang diagnostic push
#pragma clang diagnostic ignored "-Wdeprecated-declarations"
    status = AuthorizationExecuteWithPrivileges(self.authRef,
                                                "/bin/sh",
                                                kAuthorizationFlagDefaults,
                                                argv,
                                                &pipe);
#pragma clang diagnostic pop

    free(argv[0]);
    free(argv[1]);

    if (status != errAuthorizationSuccess) {
        // 授权可能过期，清掉后让下次重试弹窗
        [self invalidate];
        if (error) {
            *error = [NSError errorWithDomain:@"MeoBrowserProxy" code:status
                                     userInfo:@{NSLocalizedDescriptionKey: @"提权执行失败，请再试一次"}];
        }
        return NO;
    }

    if (pipe) {
        // 读干输出，避免子进程阻塞
        char buf[512];
        while (fread(buf, 1, sizeof(buf), pipe) > 0) {
        }
        fclose(pipe);
    }

    // AuthorizationExecuteWithPrivileges 不直接给 exit code；再读一次系统代理由上层校验。
    return YES;
}

@end
