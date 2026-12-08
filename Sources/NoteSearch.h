#import <Foundation/Foundation.h>

NS_ASSUME_NONNULL_BEGIN

@class NPNote;

@interface NPNoteSearchMatch : NSObject
// The full match in the editor text and the visible portion in the excerpt.
@property (nonatomic, readonly) NSRange range;
@property (nonatomic, copy, readonly) NSString *excerpt;
@property (nonatomic, readonly) NSRange excerptMatchRange;
@end

@interface NPNoteSearchGroup : NSObject
@property (nonatomic, strong, readonly) NPNote *note;
@property (nonatomic, copy, readonly) NSString *title;
@property (nonatomic, readonly) BOOL titleMatched;
@property (nonatomic, readonly) NSRange titleMatchRange;
@property (nonatomic, strong, readonly, nullable) NPNoteSearchMatch *titleEditorMatch;
@property (nonatomic, copy, readonly) NSArray<NPNoteSearchMatch *> *matches;
@end

// Capture the note's text and title metadata on the main thread before scheduling a search.
@interface NPNoteSearchSource : NSObject
- (instancetype)initWithNote:(NPNote *)note text:(NSString *)text;
@end

@interface NPNoteSearchCursor : NSObject
@end

@interface NPNoteSearchPage : NSObject
@property (nonatomic, copy, readonly) NSArray<NPNoteSearchGroup *> *groups;
@property (nonatomic, strong, readonly, nullable) NPNoteSearchCursor *nextCursor;
@end

// Pages count selectable results and may additionally contain nonselectable headings.
FOUNDATION_EXPORT NPNoteSearchPage * _Nullable NPSearchNotesPage(NSArray<NPNoteSearchSource *> *sources, NSString *query,
    NPNoteSearchCursor *cursor, NSUInteger limit, BOOL (^ _Nullable cancelled)(void));

FOUNDATION_EXPORT NSString *NPNoteTitle(NPNote *note);
FOUNDATION_EXPORT NSArray<NPNoteSearchGroup *> *NPSearchNotes(NSArray<NPNote *> *notes, NSString *query);
// Supply the text the editor will display when it still needs to be decoded.
FOUNDATION_EXPORT NSArray<NPNoteSearchGroup *> *NPSearchNotesWithText(NSArray<NPNote *> *notes, NSString *query,
                                                                    NSString * (^textForNote)(NPNote *note));

NS_ASSUME_NONNULL_END
