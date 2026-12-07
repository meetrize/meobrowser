#import <Foundation/Foundation.h>
#import "BrowserProxyProfile.h"

NS_ASSUME_NONNULL_BEGIN

FOUNDATION_EXPORT NSNotificationName const MeoBrowserProxyStoreDidChangeNotification;

@interface BrowserProxyStore : NSObject

+ (instancetype)sharedStore;

@property (nonatomic, copy, readonly) NSArray<BrowserProxyProfile *> *profiles;
/// 用户选中的默认档案；开关启用时应用此档案。
@property (nonatomic, copy, nullable) NSString *defaultProfileID;
/// 当前已应用到系统代理的档案（托管开启时通常等于 default）。
@property (nonatomic, copy, nullable) NSString *activeProfileID;
@property (nonatomic, assign) BOOL managedByMeo;

- (void)reload;
- (BOOL)save:(NSError * _Nullable * _Nullable)error;

- (nullable BrowserProxyProfile *)profileWithID:(NSString *)profileID;
- (void)upsertProfile:(BrowserProxyProfile *)profile;
- (void)deleteProfileWithID:(NSString *)profileID;
- (void)replaceProfiles:(NSArray<BrowserProxyProfile *> *)profiles;

- (BOOL)exportProfilesToURL:(NSURL *)url error:(NSError * _Nullable * _Nullable)error;
- (nullable NSArray<BrowserProxyProfile *> *)importProfilesFromURL:(NSURL *)url error:(NSError * _Nullable * _Nullable)error;

/// 从剪贴板文本解析草稿档案（可能为 nil）。
+ (nullable BrowserProxyProfile *)profileDraftFromClipboardString:(NSString *)text;

@end

NS_ASSUME_NONNULL_END
