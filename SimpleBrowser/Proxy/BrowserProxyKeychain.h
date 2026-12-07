#import <Foundation/Foundation.h>

NS_ASSUME_NONNULL_BEGIN

@interface BrowserProxyKeychain : NSObject

+ (nullable NSString *)passwordForProfileID:(NSString *)profileID
                                      kind:(NSString *)kind; // http | https | socks

+ (BOOL)setPassword:(nullable NSString *)password
       forProfileID:(NSString *)profileID
               kind:(NSString *)kind
              error:(NSError * _Nullable * _Nullable)error;

+ (void)deleteAllPasswordsForProfileID:(NSString *)profileID;

@end

NS_ASSUME_NONNULL_END
