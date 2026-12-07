#import <Foundation/Foundation.h>

NS_ASSUME_NONNULL_BEGIN

typedef NS_ENUM(NSInteger, BrowserProxyProfileMode) {
    BrowserProxyProfileModeManual = 0,
    BrowserProxyProfileModePACURL = 1,
};

@interface BrowserProxyEndpoint : NSObject <NSCopying>
@property (nonatomic, assign) BOOL enabled;
@property (nonatomic, copy) NSString *host;
@property (nonatomic, assign) NSInteger port;
@property (nonatomic, assign) BOOL authEnabled;
@property (nonatomic, copy, nullable) NSString *username;
/// 密码只经钥匙串；此字段仅编辑态临时持有，不落盘。
@property (nonatomic, copy, nullable) NSString *passwordTransient;
- (NSDictionary *)dictionaryRepresentation;
+ (instancetype)endpointWithDictionary:(NSDictionary *)dict;
+ (instancetype)disabledEndpoint;
@end

@interface BrowserProxyProfile : NSObject <NSCopying>
@property (nonatomic, copy) NSString *profileID;
@property (nonatomic, copy) NSString *name;
@property (nonatomic, assign) BrowserProxyProfileMode mode;
@property (nonatomic, strong) BrowserProxyEndpoint *http;
@property (nonatomic, strong) BrowserProxyEndpoint *https;
@property (nonatomic, strong) BrowserProxyEndpoint *socks;
@property (nonatomic, copy, nullable) NSString *pacURL;
@property (nonatomic, copy) NSArray<NSString *> *bypass;
@property (nonatomic, assign) BOOL syncHTTPToHTTPS;
@property (nonatomic, assign) NSTimeInterval createdAt;
@property (nonatomic, assign) NSTimeInterval updatedAt;

+ (instancetype)profileWithDictionary:(NSDictionary *)dict;
- (NSDictionary *)dictionaryRepresentation;
+ (NSArray<NSString *> *)defaultBypassList;
+ (NSArray<BrowserProxyProfile *> *)builtinTemplateProfiles;
- (nullable NSString *)summaryLine;
- (BOOL)isValid:(NSError * _Nullable * _Nullable)error;
@end

NS_ASSUME_NONNULL_END
