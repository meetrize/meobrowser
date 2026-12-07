#import <Foundation/Foundation.h>
#import "BrowserProxyProfile.h"
#import "BrowserSystemProxySnapshot.h"

NS_ASSUME_NONNULL_BEGIN

typedef NS_ENUM(NSInteger, BrowserProxyRuntimeState) {
    BrowserProxyRuntimeStateDirect = 0,       // Meo 未托管 / 直连
    BrowserProxyRuntimeStateManaged,          // Meo 正托管某档案
    BrowserProxyRuntimeStateExternal,         // 系统有代理但非 Meo 当前档案
};

FOUNDATION_EXPORT NSNotificationName const MeoBrowserProxyDidChangeNotification;

@interface BrowserProxyController : NSObject

+ (instancetype)sharedController;

@property (nonatomic, assign, readonly) BrowserProxyRuntimeState runtimeState;
@property (nonatomic, copy, readonly, nullable) NSString *activeProfileID;
@property (nonatomic, copy, readonly) NSString *statusSummary;

/// 开关是否打开（Meo 正在把默认档案写成系统代理）。
@property (nonatomic, assign, readonly, getter=isSystemProxyEnabled) BOOL systemProxyEnabled;

- (void)refreshStatus;
- (void)handleLaunchResidueIfNeeded;

/// 设为默认档案；若开关已开则立刻应用到系统代理。
- (void)setDefaultProfileID:(NSString *)profileID
                 completion:(nullable void (^)(BOOL ok, NSError * _Nullable error))completion;

/// 总开关：开=应用默认档案到系统代理；关=取消系统代理（优先恢复快照）。
- (void)setSystemProxyEnabled:(BOOL)enabled
                   completion:(nullable void (^)(BOOL ok, NSError * _Nullable error))completion;

- (void)activateProfileID:(NSString *)profileID
               completion:(void (^)(BOOL ok, NSError * _Nullable error))completion;

- (void)deactivateToDirect:(BOOL)clearSystemProxy
                completion:(void (^)(BOOL ok, NSError * _Nullable error))completion;

- (void)restoreLastSnapshotWithCompletion:(void (^)(BOOL ok, NSError * _Nullable error))completion;

/// 退出时按偏好恢复。
- (void)restoreOnQuitIfNeeded;

- (nullable BrowserProxyProfile *)activeProfile;
- (nullable BrowserProxyProfile *)defaultProfile;

@end

NS_ASSUME_NONNULL_END
