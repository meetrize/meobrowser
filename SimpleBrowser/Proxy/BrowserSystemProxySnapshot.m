#import "BrowserSystemProxySnapshot.h"

@implementation BrowserSystemProxySnapshot

+ (instancetype)snapshotWithDictionary:(NSDictionary *)dict {
    BrowserSystemProxySnapshot *s = [[BrowserSystemProxySnapshot alloc] init];
    if (![dict isKindOfClass:[NSDictionary class]]) {
        return s;
    }
    s.networkServiceName = [dict[@"networkServiceName"] isKindOfClass:[NSString class]] ? dict[@"networkServiceName"] : @"";
    s.webEnabled = [dict[@"webEnabled"] boolValue];
    s.webHost = [dict[@"webHost"] isKindOfClass:[NSString class]] ? dict[@"webHost"] : @"";
    s.webPort = [dict[@"webPort"] integerValue];
    s.secureWebEnabled = [dict[@"secureWebEnabled"] boolValue];
    s.secureWebHost = [dict[@"secureWebHost"] isKindOfClass:[NSString class]] ? dict[@"secureWebHost"] : @"";
    s.secureWebPort = [dict[@"secureWebPort"] integerValue];
    s.socksEnabled = [dict[@"socksEnabled"] boolValue];
    s.socksHost = [dict[@"socksHost"] isKindOfClass:[NSString class]] ? dict[@"socksHost"] : @"";
    s.socksPort = [dict[@"socksPort"] integerValue];
    s.autoProxyEnabled = [dict[@"autoProxyEnabled"] boolValue];
    s.autoProxyURL = [dict[@"autoProxyURL"] isKindOfClass:[NSString class]] ? dict[@"autoProxyURL"] : @"";
    if ([dict[@"bypassDomains"] isKindOfClass:[NSArray class]]) {
        s.bypassDomains = dict[@"bypassDomains"];
    } else {
        s.bypassDomains = @[];
    }
    s.capturedAt = [dict[@"capturedAt"] doubleValue];
    if ([dict[@"sourceProfileID"] isKindOfClass:[NSString class]]) {
        s.sourceProfileID = dict[@"sourceProfileID"];
    }
    return s;
}

- (instancetype)init {
    self = [super init];
    if (self) {
        _networkServiceName = @"";
        _webHost = @"";
        _secureWebHost = @"";
        _socksHost = @"";
        _autoProxyURL = @"";
        _bypassDomains = @[];
    }
    return self;
}

- (NSDictionary *)dictionaryRepresentation {
    return @{
        @"networkServiceName": self.networkServiceName ?: @"",
        @"webEnabled": @(self.webEnabled),
        @"webHost": self.webHost ?: @"",
        @"webPort": @(self.webPort),
        @"secureWebEnabled": @(self.secureWebEnabled),
        @"secureWebHost": self.secureWebHost ?: @"",
        @"secureWebPort": @(self.secureWebPort),
        @"socksEnabled": @(self.socksEnabled),
        @"socksHost": self.socksHost ?: @"",
        @"socksPort": @(self.socksPort),
        @"autoProxyEnabled": @(self.autoProxyEnabled),
        @"autoProxyURL": self.autoProxyURL ?: @"",
        @"bypassDomains": self.bypassDomains ?: @[],
        @"capturedAt": @(self.capturedAt),
        @"sourceProfileID": self.sourceProfileID ?: [NSNull null],
    };
}

+ (NSString *)snapshotFilePath {
    NSArray<NSString *> *paths = NSSearchPathForDirectoriesInDomains(NSApplicationSupportDirectory, NSUserDomainMask, YES);
    NSString *root = paths.firstObject ?: NSTemporaryDirectory();
    NSString *dir = [[root stringByAppendingPathComponent:@"MeoBrowser"] stringByAppendingPathComponent:@"Proxy"];
    [[NSFileManager defaultManager] createDirectoryAtPath:dir withIntermediateDirectories:YES attributes:nil error:nil];
    return [dir stringByAppendingPathComponent:@"last-snapshot.json"];
}

+ (nullable BrowserSystemProxySnapshot *)loadFromDisk {
    NSData *data = [NSData dataWithContentsOfFile:[self snapshotFilePath]];
    if (data.length == 0) {
        return nil;
    }
    NSDictionary *dict = [NSJSONSerialization JSONObjectWithData:data options:0 error:nil];
    if (![dict isKindOfClass:[NSDictionary class]]) {
        return nil;
    }
    return [self snapshotWithDictionary:dict];
}

- (BOOL)saveToDisk:(NSError **)error {
    NSData *data = [NSJSONSerialization dataWithJSONObject:[self dictionaryRepresentation]
                                                   options:NSJSONWritingPrettyPrinted
                                                     error:error];
    if (!data) {
        return NO;
    }
    return [data writeToFile:[[self class] snapshotFilePath] options:NSDataWritingAtomic error:error];
}

+ (void)clearDiskSnapshot {
    [[NSFileManager defaultManager] removeItemAtPath:[self snapshotFilePath] error:nil];
}

@end
