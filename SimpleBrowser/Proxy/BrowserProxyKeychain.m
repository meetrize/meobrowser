#import "BrowserProxyKeychain.h"
#import <Security/Security.h>

static NSString * const kService = @"com.meobrowser.proxy";

@implementation BrowserProxyKeychain

+ (NSString *)accountForProfileID:(NSString *)profileID kind:(NSString *)kind {
    return [NSString stringWithFormat:@"%@.%@", profileID ?: @"", kind ?: @"http"];
}

+ (nullable NSString *)passwordForProfileID:(NSString *)profileID kind:(NSString *)kind {
    if (profileID.length == 0 || kind.length == 0) {
        return nil;
    }
    NSDictionary *query = @{
        (__bridge id)kSecClass: (__bridge id)kSecClassGenericPassword,
        (__bridge id)kSecAttrService: kService,
        (__bridge id)kSecAttrAccount: [self accountForProfileID:profileID kind:kind],
        (__bridge id)kSecReturnData: @YES,
        (__bridge id)kSecMatchLimit: (__bridge id)kSecMatchLimitOne,
    };
    CFTypeRef result = NULL;
    OSStatus status = SecItemCopyMatching((__bridge CFDictionaryRef)query, &result);
    if (status != errSecSuccess || !result) {
        return nil;
    }
    NSData *data = (__bridge_transfer NSData *)result;
    return [[NSString alloc] initWithData:data encoding:NSUTF8StringEncoding];
}

+ (BOOL)setPassword:(NSString *)password
       forProfileID:(NSString *)profileID
               kind:(NSString *)kind
              error:(NSError **)error {
    if (profileID.length == 0 || kind.length == 0) {
        if (error) {
            *error = [NSError errorWithDomain:@"MeoBrowserProxy" code:10
                                     userInfo:@{NSLocalizedDescriptionKey: @"无效的代理密码键"}];
        }
        return NO;
    }
    NSString *account = [self accountForProfileID:profileID kind:kind];
    NSDictionary *query = @{
        (__bridge id)kSecClass: (__bridge id)kSecClassGenericPassword,
        (__bridge id)kSecAttrService: kService,
        (__bridge id)kSecAttrAccount: account,
    };
    SecItemDelete((__bridge CFDictionaryRef)query);
    if (password.length == 0) {
        return YES;
    }
    NSData *data = [password dataUsingEncoding:NSUTF8StringEncoding] ?: [NSData data];
    NSDictionary *add = @{
        (__bridge id)kSecClass: (__bridge id)kSecClassGenericPassword,
        (__bridge id)kSecAttrService: kService,
        (__bridge id)kSecAttrAccount: account,
        (__bridge id)kSecValueData: data,
    };
    OSStatus status = SecItemAdd((__bridge CFDictionaryRef)add, NULL);
    if (status != errSecSuccess) {
        if (error) {
            *error = [NSError errorWithDomain:@"MeoBrowserProxy" code:status
                                     userInfo:@{NSLocalizedDescriptionKey: @"保存代理密码到钥匙串失败"}];
        }
        return NO;
    }
    return YES;
}

+ (void)deleteAllPasswordsForProfileID:(NSString *)profileID {
    for (NSString *kind in @[ @"http", @"https", @"socks" ]) {
        [self setPassword:nil forProfileID:profileID kind:kind error:nil];
    }
}

@end
