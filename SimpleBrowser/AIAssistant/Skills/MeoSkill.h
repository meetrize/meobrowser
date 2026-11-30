#import <Foundation/Foundation.h>

NS_ASSUME_NONNULL_BEGIN

/// Agent Skills（SKILL.md）在 Meo 助手中的本地表示。
@interface MeoSkill : NSObject

@property (nonatomic, copy) NSString *skillId;
@property (nonatomic, copy) NSString *title;
@property (nonatomic, copy) NSString *skillDescription;
@property (nonatomic, copy) NSString *body;
@property (nonatomic, copy, nullable) NSString *version;
@property (nonatomic, copy, nullable) NSString *license;
@property (nonatomic, copy, nullable) NSString *source;
/// 若有：运行时走现有 Page Context Recipe 路径
@property (nonatomic, copy, nullable) NSString *recipeId;
@property (nonatomic, copy, nullable) NSString *userPrompt;
@property (nonatomic, copy) NSArray<NSString *> *autoAttachLayers;
@property (nonatomic, assign) BOOL autoSend;
@property (nonatomic, assign) BOOL showInSidebar;
@property (nonatomic, assign) BOOL bundled;
@property (nonatomic, assign) BOOL starred;
/// 禁用后不出现在侧栏快捷行，面板中仍可见并可重新启用
@property (nonatomic, assign) BOOL enabled;
@property (nonatomic, strong, nullable) NSDate *lastUsedAt;
@property (nonatomic, copy, nullable) NSString *packagePath;

+ (nullable instancetype)skillByParsingSKILLMarkdown:(NSString *)markdown
                                         packagePath:(nullable NSString *)packagePath
                                               error:(NSError *_Nullable *_Nullable)error;

- (NSDictionary *)indexEntry;
+ (instancetype)skillFromIndexEntry:(NSDictionary *)entry;

@end

NS_ASSUME_NONNULL_END
