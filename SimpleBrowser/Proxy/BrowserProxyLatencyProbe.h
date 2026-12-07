#import <Foundation/Foundation.h>
#import "BrowserProxyProfile.h"

NS_ASSUME_NONNULL_BEGIN

@interface BrowserProxyLatencyProbe : NSObject

/// 对档案主机关联端口做 TCP 连通探测；completion 在主线程，ms < 0 表示失败。
+ (void)probeProfile:(BrowserProxyProfile *)profile
          completion:(void (^)(NSInteger milliseconds, NSError * _Nullable error))completion;

@end

NS_ASSUME_NONNULL_END
