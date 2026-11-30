#import <Foundation/Foundation.h>

NS_ASSUME_NONNULL_BEGIN

FOUNDATION_EXPORT NSString * const MeoSkillSecurityErrorDomain;

typedef NS_ENUM(NSInteger, MeoSkillSecurityErrorCode) {
    MeoSkillSecurityErrorTooLarge = 1,
    MeoSkillSecurityErrorForbiddenFile = 2,
    MeoSkillSecurityErrorPathTraversal = 3,
    MeoSkillSecurityErrorSuspiciousContent = 4,
    MeoSkillSecurityErrorMissingSkillMD = 5,
    MeoSkillSecurityErrorInvalidSkillMD = 6,
};

@interface MeoSkillSecurityScanner : NSObject

/// 包体总大小上限（字节），默认 2MB
@property (nonatomic, assign) unsigned long long maxPackageBytes;

+ (instancetype)sharedScanner;

/// 扫描包目录；通过返回 YES
- (BOOL)scanPackageAtPath:(NSString *)packagePath error:(NSError *_Nullable *_Nullable)error;

/// 仅扫描一段 SKILL.md 文本
- (BOOL)scanSkillMarkdown:(NSString *)markdown error:(NSError *_Nullable *_Nullable)error;

@end

NS_ASSUME_NONNULL_END
