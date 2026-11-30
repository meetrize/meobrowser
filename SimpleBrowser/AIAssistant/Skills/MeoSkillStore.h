#import <Foundation/Foundation.h>

@class MeoSkill;

NS_ASSUME_NONNULL_BEGIN

FOUNDATION_EXPORT NSNotificationName const MeoSkillStoreDidChangeNotification;

@interface MeoSkillStore : NSObject

@property (class, readonly, strong) MeoSkillStore *sharedStore;

- (void)reloadFromDisk;
/// 首次确保内置 Skill 写入 packages/
- (void)ensureBundledSkillsInstalled;

- (NSArray<MeoSkill *> *)allSkills;
/// 仅启用中的技能
- (NSArray<MeoSkill *> *)enabledSkills;
- (NSArray<MeoSkill *> *)starredSkills;
/// 启用且星标，供侧栏快捷行
- (NSArray<MeoSkill *> *)starredEnabledSkills;
- (NSArray<MeoSkill *> *)recentSkillsLimit:(NSUInteger)limit;
- (nullable MeoSkill *)skillWithId:(NSString *)skillId;
/// 读取完整 SKILL.md 正文（运行时需要）
- (nullable MeoSkill *)loadFullSkillWithId:(NSString *)skillId;

- (void)setStarred:(BOOL)starred forSkillId:(NSString *)skillId;
- (void)setEnabled:(BOOL)enabled forSkillId:(NSString *)skillId;
/// 卸载：内置技能仅禁用；其它删除包目录并移出索引
- (BOOL)uninstallSkillId:(NSString *)skillId error:(NSError *_Nullable *_Nullable)error;
- (void)touchLastUsedForSkillId:(NSString *)skillId;

/// 从已扫描的临时包目录安装（复制到 packages/ 并写入索引）
- (BOOL)installPackageAtPath:(NSString *)packagePath
                 preferredId:(nullable NSString *)preferredId
                       error:(NSError *_Nullable *_Nullable)error;

/// 导入本地 ZIP 或含 SKILL.md 的文件夹（含安全扫描）
- (nullable MeoSkill *)importLocalPackageAtURL:(NSURL *)url
                                        error:(NSError *_Nullable *_Nullable)error;

/// 懒加载 packages/<id>/references/ 下只读文本，拼进上下文；受 maxChars 限制
- (NSString *)referencesMarkdownForSkillId:(NSString *)skillId
                                  maxChars:(NSUInteger)maxChars;

@end

NS_ASSUME_NONNULL_END
