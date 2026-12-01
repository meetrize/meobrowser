#import <Foundation/Foundation.h>

NS_ASSUME_NONNULL_BEGIN

typedef NS_ENUM(NSInteger, CompanionChannelState) {
    CompanionChannelStateStopped = 0,
    CompanionChannelStateAdvertising,
    CompanionChannelStateConnected,
};

extern NSNotificationName const CompanionChannelStateDidChangeNotification;
/// Mac 发起的通知补拉完成（userInfo: requestId / pushed / mode / error）。
extern NSNotificationName const CompanionPhoneNotificationPullDidFinishNotification;
extern NSString * const CompanionPhoneNotificationPullRequestIDKey;
extern NSString * const CompanionPhoneNotificationPullPushedKey;
extern NSString * const CompanionPhoneNotificationPullModeKey;
extern NSString * const CompanionPhoneNotificationPullErrorKey;

/// 微信回复完成（userInfo: requestId / ok / contact / code / message / elapsedMs）。
extern NSNotificationName const CompanionWeChatReplyDidFinishNotification;
extern NSString * const CompanionWeChatReplyRequestIDKey;
extern NSString * const CompanionWeChatReplyOKKey;
extern NSString * const CompanionWeChatReplyContactKey;
extern NSString * const CompanionWeChatReplyCodeKey;
extern NSString * const CompanionWeChatReplyMessageKey;
extern NSString * const CompanionWeChatReplyElapsedMsKey;

/// Mac → 手机 open_url 确认（userInfo: url 可选）。
extern NSNotificationName const CompanionOpenURLToPhoneDidFinishNotification;
extern NSString * const CompanionOpenURLToPhoneURLKey;

/// Bonjour 收码通道：hello 配对 → otp / phone_notification → OTPInbox / 系统通知。
@interface CompanionChannel : NSObject

@property (nonatomic, assign, readonly) CompanionChannelState state;
@property (nonatomic, copy, readonly, nullable) NSString *statusText;
@property (nonatomic, assign, readonly) NSInteger listeningPort;
@property (nonatomic, copy, readonly, nullable) NSString *lastConnectedDeviceId;
/// 首选端口被占用时临时落到其他端口，此时为 YES（需用户确认是否更换固定端口）。
@property (nonatomic, assign, readonly) BOOL usingTemporaryPort;

+ (instancetype)sharedChannel;

- (void)start;
- (void)stop;

/// 停止后按 sticky 端口重新启动；若 clearSticky=YES 则先清 sticky，由系统重新分配并写入 sticky。
- (void)restartListeningClearingStickyPort:(BOOL)clearSticky;

/// 确保有可用配对码；已配对时不会自动刷新。安全码模式下返回固定安全码。
- (NSString *)ensurePairingCode;
/// 用户主动刷新配对码（新设备配对）。安全码模式下无效，返回当前安全码。
- (NSString *)refreshPairingCodeForNewDevice;

/// 本机局域网 IPv4（优先 en0/en1 Wi‑Fi），不含端口。
- (NSArray<NSString *> *)localLANIPv4Addresses;
/// 首选 `IP:端口`，无端口时仅 IP；都没有则 nil。
- (nullable NSString *)preferredLANEndpoint;

/// 请求手机把当前通知栏仍可见的通知补推到 Mac（侧栏「同步通知」）。未连接返回 NO。
- (BOOL)requestPhoneNotificationPullWithRequestID:(NSString *)requestID;

/// 请求手机打开微信并回复（WR）。`contact` 为通知 title；未连接或参数非法返回 NO。
- (BOOL)requestWeChatReplyWithRequestID:(NSString *)requestID
                                contact:(NSString *)contact
                                   text:(NSString *)text
                         notificationId:(nullable NSString *)notificationId;

/// 将当前页 URL 推到已连接手机新开标签。仅允许 http/https；未连接或参数非法返回 NO。
- (BOOL)sendOpenURLToPhone:(NSURL *)url title:(nullable NSString *)title;

/// 向已连接手机推送一条本地通知（计划任务等）。未连接或未授权返回 NO。
- (BOOL)sendMacNotificationTitle:(NSString *)title
                            body:(nullable NSString *)body
                          taskId:(nullable NSString *)taskId;

/// 已配对且未连接时：浏览 `_meocompanion._tcp` 并向手机发 `invite`。
- (void)invitePairedPhones;

/// 按实际存活连接校正状态（设置页打开 / 定时刷新时调用）。
- (void)reconcileConnectionState;

@end

NS_ASSUME_NONNULL_END
