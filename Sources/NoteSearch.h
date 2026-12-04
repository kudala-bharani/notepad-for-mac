#import <Foundation/Foundation.h>

NS_ASSUME_NONNULL_BEGIN

@class NPNote;

@interface NPNoteSearchMatch : NSObject
@property (nonatomic, readonly) NSRange range;
@property (nonatomic, copy, readonly) NSString *excerpt;
@end

@interface NPNoteSearchGroup : NSObject
@property (nonatomic, strong, readonly) NPNote *note;
@property (nonatomic, copy, readonly) NSString *title;
@property (nonatomic, readonly) BOOL titleMatched;
@property (nonatomic, copy, readonly) NSArray<NPNoteSearchMatch *> *matches;
@end

FOUNDATION_EXPORT NSString *NPNoteTitle(NPNote *note);
FOUNDATION_EXPORT NSArray<NPNoteSearchGroup *> *NPSearchNotes(NSArray<NPNote *> *notes, NSString *query);
// Supply the text the editor will display when it still needs to be decoded.
FOUNDATION_EXPORT NSArray<NPNoteSearchGroup *> *NPSearchNotesWithText(NSArray<NPNote *> *notes, NSString *query,
                                                                    NSString * (^textForNote)(NPNote *note));

NS_ASSUME_NONNULL_END
