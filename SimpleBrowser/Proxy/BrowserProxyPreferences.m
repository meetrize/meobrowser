#import "BrowserProxyPreferences.h"

static NSString * const kRestoreOnQuitKey = @"MeoBrowserProxyRestoreOnQuit";
static NSString * const kNetworkServiceKey = @"MeoBrowserProxyNetworkService";

@implementation BrowserProxyPreferences

+ (instancetype)sharedPreferences {
    static BrowserProxyPreferences *prefs;
    static dispatch_once_t onceToken;
    dispatch_once(&onceToken, ^{
        prefs = [[BrowserProxyPreferences alloc] init];
    });
    return prefs;
}

- (BOOL)restoreSystemProxyOnQuit {
    NSUserDefaults *ud = NSUserDefaults.standardUserDefaults;
    if ([ud objectForKey:kRestoreOnQuitKey] == nil) {
        return YES;
    }
    return [ud boolForKey:kRestoreOnQuitKey];
}

- (void)setRestoreSystemProxyOnQuit:(BOOL)restoreSystemProxyOnQuit {
    [NSUserDefaults.standardUserDefaults setBool:restoreSystemProxyOnQuit forKey:kRestoreOnQuitKey];
}

- (NSString *)networkServiceName {
    NSString *name = [NSUserDefaults.standardUserDefaults stringForKey:kNetworkServiceKey];
    return name ?: @"";
}

- (void)setNetworkServiceName:(NSString *)networkServiceName {
    [NSUserDefaults.standardUserDefaults setObject:(networkServiceName ?: @"") forKey:kNetworkServiceKey];
}

@end
