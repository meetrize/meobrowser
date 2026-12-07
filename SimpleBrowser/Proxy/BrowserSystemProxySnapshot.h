#import <Foundation/Foundation.h>

NS_ASSUME_NONNULL_BEGIN

@interface BrowserSystemProxySnapshot : NSObject

@property (nonatomic, copy) NSString *networkServiceName;
@property (nonatomic, assign) BOOL webEnabled;
@property (nonatomic, copy) NSString *webHost;
@property (nonatomic, assign) NSInteger webPort;
@property (nonatomic, assign) BOOL secureWebEnabled;
@property (nonatomic, copy) NSString *secureWebHost;
@property (nonatomic, assign) NSInteger secureWebPort;
@property (nonatomic, assign) BOOL socksEnabled;
@property (nonatomic, copy) NSString *socksHost;
@property (nonatomic, assign) NSInteger socksPort;
@property (nonatomic, assign) BOOL autoProxyEnabled;
@property (nonatomic, copy) NSString *autoProxyURL;
@property (nonatomic, copy) NSArray<NSString *> *bypassDomains;
@property (nonatomic, assign) NSTimeInterval capturedAt;
@property (nonatomic, copy, nullable) NSString *sourceProfileID;

+ (instancetype)snapshotWithDictionary:(NSDictionary *)dict;
- (NSDictionary *)dictionaryRepresentation;

+ (NSString *)snapshotFilePath;
+ (nullable BrowserSystemProxySnapshot *)loadFromDisk;
- (BOOL)saveToDisk:(NSError * _Nullable * _Nullable)error;
+ (void)clearDiskSnapshot;

@end

NS_ASSUME_NONNULL_END
