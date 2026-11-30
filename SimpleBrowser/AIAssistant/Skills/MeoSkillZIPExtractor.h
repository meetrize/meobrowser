#import <Foundation/Foundation.h>

NS_ASSUME_NONNULL_BEGIN

@interface MeoSkillZIPExtractor : NSObject

/// 解压 ZIP 到目标目录，返回包含 SKILL.md 的包根（可能是解压目录或其一级子目录）
+ (nullable NSURL *)extractZipAtURL:(NSURL *)zipURL
                      toDirectory:(NSURL *)destDirectory
                            error:(NSError *_Nullable *_Nullable)error;

@end

NS_ASSUME_NONNULL_END
