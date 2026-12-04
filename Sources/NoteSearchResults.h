#import <AppKit/AppKit.h>
#import "NoteSearch.h"

NS_ASSUME_NONNULL_BEGIN

@interface NPNoteSearchResults : NSViewController
- (instancetype)initWithOpenResult:(void (^)(NPNote *note, NPNoteSearchMatch * _Nullable match))openResult;
- (void)showGroups:(NSArray<NPNoteSearchGroup *> *)groups;
- (void)moveSelectionBy:(NSInteger)offset;
- (void)openSelectedResult;
@end

NS_ASSUME_NONNULL_END
