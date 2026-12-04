#import <AppKit/AppKit.h>

NS_ASSUME_NONNULL_BEGIN

@interface NPFeatureOverview : NSViewController
@property (nonatomic, strong, readonly) NSButton *startWritingButton;

- (instancetype)initWithStartWriting:(void (^)(void))startWriting;
@end

NS_ASSUME_NONNULL_END
