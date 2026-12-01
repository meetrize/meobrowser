#import <Foundation/Foundation.h>

NS_ASSUME_NONNULL_BEGIN

@protocol MeoTaskUIHost <NSObject>
- (void)taskUIHostRunSkillId:(NSString *)skillId
                    autoSend:(BOOL)autoSend
                  completion:(void (^)(BOOL ok, NSString * _Nullable summary, NSError * _Nullable error))completion;
- (void)taskUIHostRunRecipeId:(NSString *)recipeId
                     autoSend:(BOOL)autoSend
                   completion:(void (^)(BOOL ok, NSString * _Nullable summary, NSError * _Nullable error))completion;
- (void)taskUIHostOpenURLString:(NSString *)urlString
                      foreground:(BOOL)foreground
                      completion:(void (^)(BOOL ok, NSString * _Nullable summary, NSError * _Nullable error))completion;
- (void)taskUIHostRevealTasksPanel;
@end

/// 计划任务 Handler 与前台 UI（AI 侧栏 / 窗口）之间的弱引用桥。
@interface MeoTaskUIBridge : NSObject

@property (class, readonly, strong) MeoTaskUIBridge *sharedBridge;
@property (nonatomic, weak, nullable) id<MeoTaskUIHost> host;

- (void)runSkillId:(NSString *)skillId
          autoSend:(BOOL)autoSend
        completion:(void (^)(BOOL ok, NSString * _Nullable summary, NSError * _Nullable error))completion;

- (void)runRecipeId:(NSString *)recipeId
           autoSend:(BOOL)autoSend
         completion:(void (^)(BOOL ok, NSString * _Nullable summary, NSError * _Nullable error))completion;

- (void)openURLString:(NSString *)urlString
           foreground:(BOOL)foreground
           completion:(void (^)(BOOL ok, NSString * _Nullable summary, NSError * _Nullable error))completion;

- (void)revealTasksPanel;

@end

NS_ASSUME_NONNULL_END
