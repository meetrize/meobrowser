#import "MeoTaskUIBridge.h"

@implementation MeoTaskUIBridge

+ (MeoTaskUIBridge *)sharedBridge {
    static MeoTaskUIBridge *b;
    static dispatch_once_t once;
    dispatch_once(&once, ^{
        b = [[MeoTaskUIBridge alloc] init];
    });
    return b;
}

- (void)fail:(void (^)(BOOL, NSString *, NSError *))completion message:(NSString *)msg {
    if (!completion) return;
    dispatch_async(dispatch_get_main_queue(), ^{
        completion(NO, nil, [NSError errorWithDomain:@"MeoTaskUIBridge" code:1
                                           userInfo:@{ NSLocalizedDescriptionKey: msg ?: @"UI 未就绪" }]);
    });
}

- (void)runSkillId:(NSString *)skillId
          autoSend:(BOOL)autoSend
        completion:(void (^)(BOOL, NSString *, NSError *))completion {
    id<MeoTaskUIHost> host = self.host;
    if (!host) {
        [self fail:completion message:@"AI 助手未就绪，无法运行技能"];
        return;
    }
    dispatch_async(dispatch_get_main_queue(), ^{
        [host taskUIHostRunSkillId:skillId autoSend:autoSend completion:completion];
    });
}

- (void)runRecipeId:(NSString *)recipeId
           autoSend:(BOOL)autoSend
         completion:(void (^)(BOOL, NSString *, NSError *))completion {
    id<MeoTaskUIHost> host = self.host;
    if (!host) {
        [self fail:completion message:@"AI 助手未就绪，无法运行配方"];
        return;
    }
    dispatch_async(dispatch_get_main_queue(), ^{
        [host taskUIHostRunRecipeId:recipeId autoSend:autoSend completion:completion];
    });
}

- (void)openURLString:(NSString *)urlString
           foreground:(BOOL)foreground
           completion:(void (^)(BOOL, NSString *, NSError *))completion {
    id<MeoTaskUIHost> host = self.host;
    if (!host) {
        [self fail:completion message:@"浏览器窗口未就绪"];
        return;
    }
    dispatch_async(dispatch_get_main_queue(), ^{
        [host taskUIHostOpenURLString:urlString foreground:foreground completion:completion];
    });
}

- (void)revealTasksPanel {
    id<MeoTaskUIHost> host = self.host;
    if (!host) return;
    dispatch_async(dispatch_get_main_queue(), ^{
        [host taskUIHostRevealTasksPanel];
    });
}

@end
