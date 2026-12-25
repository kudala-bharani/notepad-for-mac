#import <AppKit/AppKit.h>
#import "LiveFormatting.h"

NS_ASSUME_NONNULL_BEGIN

@interface NPLiveEditor : NSTextView
@property (nonatomic, strong) NSUndoManager *tabUndoManager;
@property (nonatomic, readonly) BOOL markdownEnabled;
@property (nonatomic, readonly) BOOL checkboxesEnabled;
- (void)configureMarkdownEnabled:(BOOL)markdownEnabled checkboxesEnabled:(BOOL)checkboxesEnabled
               sortCompletedTasks:(BOOL)sortCompletedTasks;
- (void)configureClickablePastedURLs:(BOOL)enabled;
- (void)configureSpellChecking:(BOOL)enabled;
- (void)configureChecklistReordering:(BOOL)enabled;
- (void)loadDocument:(NSAttributedString *)document trailingBlock:(NPBlockStyle)trailingBlock
          listLevel:(NSUInteger)listLevel;
- (NSDictionary *)formattingSnapshot;
- (void)refreshTypingAttributes;
- (CGFloat)effectiveTextSize;
- (NSFont *)trailingBlockFont;
- (NSRect)trailingListLine;
- (void)applyBlockStyle:(NPBlockStyle)style;
- (void)toggleInlineStyle:(NPInlineStyle)style;
- (BOOL)hasTaskAtSelection;
- (void)toggleTaskAtSelection;
- (void)configureTextSize:(CGFloat)size fontName:(nullable NSString *)fontName;
- (void)pasteAsMarkdown:(id)sender;
@end

NS_ASSUME_NONNULL_END
