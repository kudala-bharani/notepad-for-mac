#import <AppKit/AppKit.h>
#import "NoteSearchResults.h"

NS_ASSUME_NONNULL_BEGIN

@interface NPNoteSearchPopup : NSViewController
@property (nonatomic, strong, readonly) NSSearchField *searchField;
@property (nonatomic, strong, readonly) NPNoteSearchResults *results;

- (instancetype)initWithOpenResult:(void (^)(NPNote *note, NPNoteSearchMatch * _Nullable match))openResult;
- (void)showGroups:(NSArray<NPNoteSearchGroup *> *)groups;
- (void)showGroups:(NSArray<NPNoteSearchGroup *> *)groups previousPage:(nullable void (^)(void))previousPage
           nextPage:(nullable void (^)(void))nextPage;
- (void)showSearching;
- (void)clearResults;
@end

NS_ASSUME_NONNULL_END
