#import "BrowserProxyController.h"
#import "BrowserProxyStore.h"
#import "BrowserProxyPreferences.h"
#import "BrowserSystemProxyApplier.h"
#import <AppKit/AppKit.h>

NSNotificationName const MeoBrowserProxyDidChangeNotification =
    @"MeoBrowserProxyDidChangeNotification";

@interface BrowserProxyController ()
@property (nonatomic, assign, readwrite) BrowserProxyRuntimeState runtimeState;
@property (nonatomic, copy, readwrite, nullable) NSString *activeProfileID;
@property (nonatomic, copy, readwrite) NSString *statusSummary;
@property (nonatomic, assign) BOOL didHandleLaunchResidue;
@property (nonatomic, assign) BOOL refreshingStatus;
@end

@implementation BrowserProxyController

+ (instancetype)sharedController {
    static BrowserProxyController *c;
    static dispatch_once_t onceToken;
    dispatch_once(&onceToken, ^{
        c = [[BrowserProxyController alloc] init];
        c.statusSummary = @"直连";
        [c refreshStatus];
    });
    return c;
}

- (nullable BrowserProxyProfile *)activeProfile {
    return [[BrowserProxyStore sharedStore] profileWithID:self.activeProfileID];
}

- (nullable BrowserProxyProfile *)defaultProfile {
    BrowserProxyStore *store = [BrowserProxyStore sharedStore];
    BrowserProxyProfile *p = [store profileWithID:store.defaultProfileID];
    if (p) {
        return p;
    }
    return store.profiles.firstObject;
}

- (BOOL)isSystemProxyEnabled {
    return self.runtimeState == BrowserProxyRuntimeStateManaged;
}

- (void)setDefaultProfileID:(NSString *)profileID
                 completion:(void (^)(BOOL, NSError * _Nullable))completion {
    BrowserProxyStore *store = [BrowserProxyStore sharedStore];
    if (profileID.length == 0 || ![store profileWithID:profileID]) {
        if (completion) {
            completion(NO, [NSError errorWithDomain:@"MeoBrowserProxy" code:52
                                           userInfo:@{NSLocalizedDescriptionKey: @"无效的默认档案"}]);
        }
        return;
    }
    store.defaultProfileID = profileID;
    [store save:nil];
    if (store.managedByMeo || self.runtimeState == BrowserProxyRuntimeStateManaged) {
        [self activateProfileID:profileID completion:completion];
        return;
    }
    [self refreshStatus];
    if (completion) {
        completion(YES, nil);
    }
}

- (void)setSystemProxyEnabled:(BOOL)enabled
                   completion:(void (^)(BOOL, NSError * _Nullable))completion {
    if (enabled) {
        BrowserProxyStore *store = [BrowserProxyStore sharedStore];
        NSString *profileID = store.defaultProfileID;
        if (profileID.length == 0 || ![store profileWithID:profileID]) {
            profileID = store.profiles.firstObject.profileID;
            store.defaultProfileID = profileID;
            [store save:nil];
        }
        if (profileID.length == 0) {
            if (completion) {
                completion(NO, [NSError errorWithDomain:@"MeoBrowserProxy" code:53
                                               userInfo:@{NSLocalizedDescriptionKey: @"请先添加代理档案"}]);
            }
            return;
        }
        [self activateProfileID:profileID completion:completion];
        return;
    }
    // 开关关闭 = 取消系统代理（直连），不是「恢复开启前快照」。
    // 快照仍保留，供「退出时恢复」偏好使用。
    [self clearSystemProxyKeepingSnapshotWithCompletion:completion];
}

- (void)clearSystemProxyKeepingSnapshotWithCompletion:(void (^)(BOOL, NSError * _Nullable))completion {
    dispatch_async(dispatch_get_global_queue(QOS_CLASS_USER_INITIATED, 0), ^{
        NSError *error = nil;
        BOOL ok = [BrowserSystemProxyApplier clearProxiesOnService:[BrowserSystemProxyApplier resolvedNetworkServiceName]
                                                             error:&error];
        dispatch_async(dispatch_get_main_queue(), ^{
            if (!ok) {
                if (completion) {
                    completion(NO, error);
                }
                return;
            }
            BrowserProxyStore *store = [BrowserProxyStore sharedStore];
            store.activeProfileID = nil;
            store.managedByMeo = NO;
            [store save:nil];
            [self refreshStatus];
            if (completion) {
                completion(YES, nil);
            }
        });
    });
}

- (BOOL)snapshotMatchesProfile:(BrowserProxyProfile *)profile
                      snapshot:(BrowserSystemProxySnapshot *)snap {
    if (profile.mode == BrowserProxyProfileModePACURL) {
        return snap.autoProxyEnabled && [snap.autoProxyURL isEqualToString:(profile.pacURL ?: @"")];
    }
    BOOL httpOK = YES;
    if (profile.http.enabled) {
        httpOK = snap.webEnabled
            && [snap.webHost isEqualToString:profile.http.host]
            && snap.webPort == profile.http.port;
    }
    BrowserProxyEndpoint *https = profile.syncHTTPToHTTPS ? profile.http : profile.https;
    BOOL httpsOK = YES;
    if (https.enabled) {
        httpsOK = snap.secureWebEnabled
            && [snap.secureWebHost isEqualToString:https.host]
            && snap.secureWebPort == https.port;
    }
    BOOL socksOK = YES;
    if (profile.socks.enabled) {
        socksOK = snap.socksEnabled
            && [snap.socksHost isEqualToString:profile.socks.host]
            && snap.socksPort == profile.socks.port;
    }
    return httpOK && httpsOK && socksOK;
}

- (BOOL)systemHasAnyProxy:(BrowserSystemProxySnapshot *)snap {
    return snap.webEnabled || snap.secureWebEnabled || snap.socksEnabled || snap.autoProxyEnabled;
}

- (void)applyStatus:(BrowserProxyRuntimeState)state
     activeProfileID:(nullable NSString *)profileID
             summary:(NSString *)summary {
    BOOL changed = (self.runtimeState != state)
        || ((self.activeProfileID != nil) != (profileID != nil))
        || (profileID && ![self.activeProfileID isEqualToString:profileID])
        || ![self.statusSummary isEqualToString:(summary ?: @"")];
    self.runtimeState = state;
    self.activeProfileID = profileID;
    self.statusSummary = summary ?: @"";
    if (changed) {
        [self postChange];
    }
}

- (void)refreshStatus {
    if (self.refreshingStatus) {
        return;
    }
    self.refreshingStatus = YES;
    @try {
        BrowserProxyStore *store = [BrowserProxyStore sharedStore];
        NSString *service = [BrowserSystemProxyApplier resolvedNetworkServiceName];
        BrowserSystemProxySnapshot *snap = [BrowserSystemProxyApplier readSnapshotForService:service];

        if (store.managedByMeo && store.activeProfileID.length > 0) {
            BrowserProxyProfile *p = [store profileWithID:store.activeProfileID];
            if (p && [self snapshotMatchesProfile:p snapshot:snap]) {
                [self applyStatus:BrowserProxyRuntimeStateManaged
                   activeProfileID:p.profileID
                           summary:[NSString stringWithFormat:@"已开启 · %@ · %@", p.name, service]];
                return;
            }
            // 标记托管但系统已被外部改动
            if ([self systemHasAnyProxy:snap]) {
                [self applyStatus:BrowserProxyRuntimeStateExternal
                   activeProfileID:store.activeProfileID
                           summary:[NSString stringWithFormat:@"外部代理 · %@", service]];
                return;
            }
        }

        if ([self systemHasAnyProxy:snap]) {
            for (BrowserProxyProfile *p in store.profiles) {
                if ([self snapshotMatchesProfile:p snapshot:snap]) {
                    [self applyStatus:BrowserProxyRuntimeStateExternal
                       activeProfileID:p.profileID
                               summary:[NSString stringWithFormat:@"系统代理匹配「%@」· %@", p.name, service]];
                    return;
                }
            }
            NSMutableArray *bits = [NSMutableArray array];
            if (snap.socksEnabled) {
                [bits addObject:[NSString stringWithFormat:@"SOCKS %@:%ld", snap.socksHost, (long)snap.socksPort]];
            }
            if (snap.webEnabled) {
                [bits addObject:[NSString stringWithFormat:@"HTTP %@:%ld", snap.webHost, (long)snap.webPort]];
            }
            if (snap.autoProxyEnabled) {
                [bits addObject:@"PAC"];
            }
            [self applyStatus:BrowserProxyRuntimeStateExternal
               activeProfileID:nil
                       summary:[NSString stringWithFormat:@"外部代理 · %@ · %@", service,
                                bits.count ? [bits componentsJoinedByString:@", "] : @"已启用"]];
            return;
        }

        [self applyStatus:BrowserProxyRuntimeStateDirect
           activeProfileID:nil
                   summary:[NSString stringWithFormat:@"直连（系统代理已关）· %@", service]];
    } @finally {
        self.refreshingStatus = NO;
    }
}

- (void)postChange {
    [[NSNotificationCenter defaultCenter] postNotificationName:MeoBrowserProxyDidChangeNotification object:self];
}

- (void)handleLaunchResidueIfNeeded {
    if (self.didHandleLaunchResidue) {
        return;
    }
    self.didHandleLaunchResidue = YES;
    BrowserProxyStore *store = [BrowserProxyStore sharedStore];
    if (!store.managedByMeo) {
        return;
    }
    // 启动时仍标记托管：可能上次异常退出且「退出恢复」未执行
    dispatch_async(dispatch_get_main_queue(), ^{
        NSAlert *alert = [[NSAlert alloc] init];
        alert.messageText = @"代理可能仍为上次配置";
        alert.informativeText = @"上次退出时 MeoBrowser 正托管系统代理。可恢复开启前的系统设置，或保持当前代理。";
        [alert addButtonWithTitle:@"恢复快照"];
        [alert addButtonWithTitle:@"保持"];
        NSModalResponse resp = [alert runModal];
        if (resp == NSAlertFirstButtonReturn) {
            [self restoreLastSnapshotWithCompletion:^(BOOL ok, NSError *error) {
                if (!ok && error) {
                    NSAlert *errAlert = [[NSAlert alloc] init];
                    errAlert.messageText = @"恢复失败";
                    errAlert.informativeText = error.localizedDescription;
                    [errAlert runModal];
                }
            }];
        } else {
            [self refreshStatus];
        }
    });
}

- (void)activateProfileID:(NSString *)profileID
               completion:(void (^)(BOOL, NSError * _Nullable))completion {
    BrowserProxyStore *store = [BrowserProxyStore sharedStore];
    BrowserProxyProfile *profile = [store profileWithID:profileID];
    if (!profile) {
        if (completion) {
            completion(NO, [NSError errorWithDomain:@"MeoBrowserProxy" code:50
                                           userInfo:@{NSLocalizedDescriptionKey: @"找不到该代理档案"}]);
        }
        return;
    }
    NSError *validError = nil;
    if (![profile isValid:&validError]) {
        if (completion) {
            completion(NO, validError);
        }
        return;
    }

    dispatch_async(dispatch_get_global_queue(QOS_CLASS_USER_INITIATED, 0), ^{
        NSString *service = [BrowserSystemProxyApplier resolvedNetworkServiceName];
        BrowserSystemProxySnapshot *before = nil;
        if (!store.managedByMeo) {
            before = [BrowserSystemProxyApplier readSnapshotForService:service];
            before.sourceProfileID = profile.profileID;
            [before saveToDisk:nil];
        }

        NSError *applyError = nil;
        BOOL ok = [BrowserSystemProxyApplier applyProfile:profile toService:service error:&applyError];
        dispatch_async(dispatch_get_main_queue(), ^{
            if (!ok) {
                if (completion) {
                    completion(NO, applyError);
                }
                return;
            }
            store.defaultProfileID = profile.profileID;
            store.activeProfileID = profile.profileID;
            store.managedByMeo = YES;
            [store save:nil];
            [self refreshStatus];
            if (completion) {
                completion(YES, nil);
            }
        });
    });
}

- (void)deactivateToDirect:(BOOL)clearSystemProxy
                completion:(void (^)(BOOL, NSError * _Nullable))completion {
    dispatch_async(dispatch_get_global_queue(QOS_CLASS_USER_INITIATED, 0), ^{
        NSError *error = nil;
        BOOL ok = YES;
        BrowserProxyStore *store = [BrowserProxyStore sharedStore];
        if (clearSystemProxy) {
            // 优先恢复快照；无快照则清空
            BrowserSystemProxySnapshot *snap = [BrowserSystemProxySnapshot loadFromDisk];
            if (snap) {
                ok = [BrowserSystemProxyApplier restoreSnapshot:snap error:&error];
            } else {
                ok = [BrowserSystemProxyApplier clearProxiesOnService:[BrowserSystemProxyApplier resolvedNetworkServiceName]
                                                                error:&error];
            }
        } else if (store.managedByMeo) {
            BrowserSystemProxySnapshot *snap = [BrowserSystemProxySnapshot loadFromDisk];
            if (snap) {
                ok = [BrowserSystemProxyApplier restoreSnapshot:snap error:&error];
            }
        }
        dispatch_async(dispatch_get_main_queue(), ^{
            if (!ok) {
                if (completion) {
                    completion(NO, error);
                }
                return;
            }
            store.activeProfileID = nil;
            store.managedByMeo = NO;
            [store save:nil];
            [BrowserSystemProxySnapshot clearDiskSnapshot];
            [self refreshStatus];
            if (completion) {
                completion(YES, nil);
            }
        });
    });
}

- (void)restoreLastSnapshotWithCompletion:(void (^)(BOOL, NSError * _Nullable))completion {
    BrowserSystemProxySnapshot *snap = [BrowserSystemProxySnapshot loadFromDisk];
    if (!snap) {
        if (completion) {
            completion(NO, [NSError errorWithDomain:@"MeoBrowserProxy" code:51
                                           userInfo:@{NSLocalizedDescriptionKey: @"没有可恢复的快照"}]);
        }
        return;
    }
    dispatch_async(dispatch_get_global_queue(QOS_CLASS_USER_INITIATED, 0), ^{
        NSError *error = nil;
        BOOL ok = [BrowserSystemProxyApplier restoreSnapshot:snap error:&error];
        dispatch_async(dispatch_get_main_queue(), ^{
            if (ok) {
                BrowserProxyStore *store = [BrowserProxyStore sharedStore];
                store.activeProfileID = nil;
                store.managedByMeo = NO;
                [store save:nil];
                [BrowserSystemProxySnapshot clearDiskSnapshot];
                [self refreshStatus];
            }
            if (completion) {
                completion(ok, error);
            }
        });
    });
}

- (void)restoreOnQuitIfNeeded {
    if (![BrowserProxyPreferences sharedPreferences].restoreSystemProxyOnQuit) {
        return;
    }
    BrowserProxyStore *store = [BrowserProxyStore sharedStore];
    if (!store.managedByMeo) {
        return;
    }
    BrowserSystemProxySnapshot *snap = [BrowserSystemProxySnapshot loadFromDisk];
    if (!snap) {
        return;
    }
    // 退出路径同步执行；若用户取消授权则保留托管标记供下次启动提示
    NSError *error = nil;
    if ([BrowserSystemProxyApplier restoreSnapshot:snap error:&error]) {
        store.activeProfileID = nil;
        store.managedByMeo = NO;
        [store save:nil];
        [BrowserSystemProxySnapshot clearDiskSnapshot];
    }
}

@end
