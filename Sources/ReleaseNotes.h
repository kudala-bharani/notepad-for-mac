#import <Foundation/Foundation.h>

NS_ASSUME_NONNULL_BEGIN

@interface NPReleaseHighlight : NSObject
@property (nonatomic, copy, readonly) NSString *title;
@property (nonatomic, copy, readonly) NSString *detail;
// Emphasized names are candidates for links to existing Settings controls.
@property (nonatomic, copy, readonly) NSArray<NSString *> *settingNames;
@end

@interface NPReleaseNotesSection : NSObject
@property (nonatomic, copy, readonly) NSString *title;
@property (nonatomic, copy, readonly) NSArray<NPReleaseHighlight *> *highlights;
@end

@interface NPReleaseNotes : NSObject
@property (nonatomic, copy, readonly, nullable) NSString *summary;
@property (nonatomic, copy, readonly) NSArray<NPReleaseNotesSection *> *sections;

+ (nullable instancetype)notesFromMarkdown:(NSString *)markdown;
+ (nullable instancetype)notesInBundle:(NSBundle *)bundle;
@end

NS_ASSUME_NONNULL_END
