#import <Foundation/Foundation.h>

NS_ASSUME_NONNULL_BEGIN

/// 市场货架上的一条技能（可尚未安装）
@interface MeoSkillMarketItem : NSObject

@property (nonatomic, copy) NSString *skillId;
@property (nonatomic, copy) NSString *title;
@property (nonatomic, copy) NSString *skillDescription;
@property (nonatomic, copy, nullable) NSString *version;
@property (nonatomic, copy, nullable) NSString *license;
@property (nonatomic, copy, nullable) NSString *locale;
@property (nonatomic, copy, nullable) NSString *sourceLabel;
@property (nonatomic, copy, nullable) NSString *author;
/// raw SKILL.md URL（有网时优先）
@property (nonatomic, copy, nullable) NSString *downloadURL;
/// 内嵌全文，断网可装
@property (nonatomic, copy, nullable) NSString *skillMarkdown;
@property (nonatomic, copy, nullable) NSArray<NSString *> *tags;

+ (nullable instancetype)itemFromDictionary:(NSDictionary *)dict;
- (NSDictionary *)dictionaryRepresentation;

- (BOOL)matchesQuery:(NSString *)query;

@end

NS_ASSUME_NONNULL_END
