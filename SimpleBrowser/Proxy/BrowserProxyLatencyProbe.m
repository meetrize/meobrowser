#import "BrowserProxyLatencyProbe.h"
#import <Network/Network.h>

@implementation BrowserProxyLatencyProbe

+ (void)probeHost:(NSString *)host
             port:(uint16_t)port
       completion:(void (^)(NSInteger, NSError * _Nullable))completion {
    if (host.length == 0 || port == 0) {
        if (completion) {
            completion(-1, [NSError errorWithDomain:@"MeoBrowserProxy" code:60
                                           userInfo:@{NSLocalizedDescriptionKey: @"无效主机或端口"}]);
        }
        return;
    }
    nw_endpoint_t endpoint = nw_endpoint_create_host(host.UTF8String, [[NSString stringWithFormat:@"%u", port] UTF8String]);
    nw_parameters_t params = nw_parameters_create_secure_tcp(NW_PARAMETERS_DISABLE_PROTOCOL,
                                                           NW_PARAMETERS_DEFAULT_CONFIGURATION);
    nw_connection_t conn = nw_connection_create(endpoint, params);
    CFAbsoluteTime start = CFAbsoluteTimeGetCurrent();
    __block BOOL finished = NO;
    void (^finish)(NSInteger, NSError *) = ^(NSInteger ms, NSError *err) {
        if (finished) {
            return;
        }
        finished = YES;
        nw_connection_cancel(conn);
        dispatch_async(dispatch_get_main_queue(), ^{
            if (completion) {
                completion(ms, err);
            }
        });
    };

    nw_connection_set_queue(conn, dispatch_get_global_queue(QOS_CLASS_USER_INITIATED, 0));
    nw_connection_set_state_changed_handler(conn, ^(nw_connection_state_t state, nw_error_t error) {
        if (state == nw_connection_state_ready) {
            NSInteger ms = (NSInteger)llround((CFAbsoluteTimeGetCurrent() - start) * 1000.0);
            finish(ms, nil);
        } else if (state == nw_connection_state_failed || state == nw_connection_state_cancelled) {
            NSError *nserr = nil;
            if (error) {
                nserr = [NSError errorWithDomain:@"MeoBrowserProxy" code:61
                                        userInfo:@{NSLocalizedDescriptionKey: @"连接失败"}];
            }
            finish(-1, nserr);
        }
    });
    nw_connection_start(conn);
    dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(2.5 * NSEC_PER_SEC)),
                   dispatch_get_global_queue(QOS_CLASS_USER_INITIATED, 0), ^{
        finish(-1, [NSError errorWithDomain:@"MeoBrowserProxy" code:62
                                   userInfo:@{NSLocalizedDescriptionKey: @"探测超时"}]);
    });
}

+ (void)probeProfile:(BrowserProxyProfile *)profile
          completion:(void (^)(NSInteger, NSError * _Nullable))completion {
    if (profile.mode == BrowserProxyProfileModePACURL) {
        // PAC：尝试解析 URL host:80/443 粗测
        NSURL *url = [NSURL URLWithString:profile.pacURL ?: @""];
        NSString *host = url.host;
        uint16_t port = url.port != nil ? url.port.unsignedShortValue : ([url.scheme isEqualToString:@"https"] ? 443 : 80);
        [self probeHost:host port:port completion:completion];
        return;
    }
    if (profile.socks.enabled && profile.socks.host.length) {
        [self probeHost:profile.socks.host port:(uint16_t)profile.socks.port completion:completion];
        return;
    }
    if (profile.http.enabled && profile.http.host.length) {
        [self probeHost:profile.http.host port:(uint16_t)profile.http.port completion:completion];
        return;
    }
    if (profile.https.enabled && profile.https.host.length) {
        [self probeHost:profile.https.host port:(uint16_t)profile.https.port completion:completion];
        return;
    }
    if (completion) {
        completion(-1, [NSError errorWithDomain:@"MeoBrowserProxy" code:63
                                       userInfo:@{NSLocalizedDescriptionKey: @"档案无可探测主机"}]);
    }
}

@end
