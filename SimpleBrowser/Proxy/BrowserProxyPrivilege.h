#import <Foundation/Foundation.h>

NS_ASSUME_NONNULL_BEGIN

/// 会话内缓存管理员授权，避免每次改系统代理都弹密码。
@interface BrowserProxyPrivilege : NSObject

+ (instancetype)sharedPrivilege;

/// 首次调用可能弹出系统授权框；成功后本进程内复用。
- (BOOL)authorizeIfNeeded:(NSError * _Nullable * _Nullable)error;

/// 以已缓存授权执行 shell（通常为多条 networksetup）。
- (BOOL)runPrivilegedShell:(NSString *)shellScript error:(NSError * _Nullable * _Nullable)error;

- (void)invalidate;

@end

NS_ASSUME_NONNULL_END
