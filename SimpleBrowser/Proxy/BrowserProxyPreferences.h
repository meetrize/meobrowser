#import <Foundation/Foundation.h>

NS_ASSUME_NONNULL_BEGIN

@interface BrowserProxyPreferences : NSObject

+ (instancetype)sharedPreferences;

/// 退出 App 时若由 Meo 托管系统代理，是否恢复快照。默认 YES。
@property (nonatomic, assign) BOOL restoreSystemProxyOnQuit;

/// 空字符串 = 自动选择主网络服务（通常为 Wi-Fi）。
@property (nonatomic, copy) NSString *networkServiceName;

@end

NS_ASSUME_NONNULL_END
