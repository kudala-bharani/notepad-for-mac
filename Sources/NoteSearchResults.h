#import <AppKit/AppKit.h>
#import "NoteSearch.h"

NS_ASSUME_NONNULL_BEGIN

@interface NPNoteSearchResults : NSViewController
- (instancetype)initWithOpenResult:(void (^)(NPNote *note, NPNoteSearchMatch * _Nullable match))openResult;
- (void)showGroups:(NSArray<NPNoteSearchGroup *> *)groups;
- (void)showGroups:(NSArray<NPNoteSearchGroup *> *)groups previousPage:(nullable void (^)(void))previousPage
           nextPage:(nullable void (^)(void))nextPage;
- (void)showSearching;
- (void)moveSelectionBy:(NSInteger)offset;
- (void)openSelectedResult;
@end

NS_ASSUME_NONNULL_END
