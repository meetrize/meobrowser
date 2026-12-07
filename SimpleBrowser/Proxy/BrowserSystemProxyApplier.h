#import <Foundation/Foundation.h>
#import "BrowserProxyProfile.h"
#import "BrowserSystemProxySnapshot.h"

NS_ASSUME_NONNULL_BEGIN

@interface BrowserSystemProxyApplier : NSObject

/// 列出可用网络服务名（去掉 Disabled 标记行）。
+ (NSArray<NSString *> *)availableNetworkServiceNames;

/// 解析当前应操作的服务：偏好名 → 否则优先 Wi-Fi → 否则第一个启用服务。
+ (NSString *)resolvedNetworkServiceName;

+ (BrowserSystemProxySnapshot *)readSnapshotForService:(NSString *)serviceName;

/// 将档案写入系统代理（需管理员授权，可能弹出系统密码框）。
+ (BOOL)applyProfile:(BrowserProxyProfile *)profile
           toService:(NSString *)serviceName
               error:(NSError * _Nullable * _Nullable)error;

/// 按快照恢复系统代理。
+ (BOOL)restoreSnapshot:(BrowserSystemProxySnapshot *)snapshot
                  error:(NSError * _Nullable * _Nullable)error;

/// 关闭手动代理与 PAC（直连）。
+ (BOOL)clearProxiesOnService:(NSString *)serviceName
                        error:(NSError * _Nullable * _Nullable)error;

/// 打开系统「网络」设置。
+ (void)openSystemNetworkSettings;

@end

NS_ASSUME_NONNULL_END
