#import "SessionStore.h"

NS_ASSUME_NONNULL_BEGIN

@interface NPNoteExport : NSObject
@property (nonatomic, copy, readonly) NSArray<NSURL *> *exportedFiles;
// Each entry has the filename and the reason it couldn't be written.
@property (nonatomic, copy, readonly) NSArray<NSString *> *skippedNotes;
@property (nonatomic, copy, readonly) NSString *summary;
@property (nonatomic, copy, readonly) NSString *details;
@end

// Writes copies without changing the notes or replacing anything in the folder.
NPNoteExport *NPExportNotes(NSArray<NPNote *> *notes, NSURL *folder, NPMarkdownTextMode preferredMode);

NS_ASSUME_NONNULL_END
