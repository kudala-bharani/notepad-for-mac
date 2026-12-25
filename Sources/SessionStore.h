#import <Foundation/Foundation.h>
#import "LiveMarkdown.h"

NS_ASSUME_NONNULL_BEGIN

typedef NS_ENUM(NSInteger, NPFileReadResult) {
    NPFileReadFailed,
    NPFileReadUnchanged,
    NPFileReadUpdated,
};

@interface NPNote : NSObject

@property (nonatomic, copy) NSString *identifier;
@property (nonatomic, copy) NSString *text;
@property (nonatomic, copy, nullable) NSString *filePath;
@property (nonatomic, copy, nullable) NSDate *fileModificationDate;
@property (nonatomic, copy, readonly, nullable) NSData *fileContentDigest;
@property (nonatomic) NSStringEncoding fileEncoding;
@property (nonatomic) BOOL needsFileRefresh;
@property (nonatomic) BOOL dirty;
@property (nonatomic) BOOL pinned;
@property (nonatomic, readonly, getter=isPinnable) BOOL pinnable;
@property (nonatomic, readonly) BOOL usesMarkdownFileFormat;
@property (nonatomic) NPMarkdownTextMode markdownMode;
@property (nonatomic, copy, nullable) NSString *markdownSource;
@property (nonatomic, copy, nullable) NSDictionary *formatting;
@property (nonatomic) NSRange selection;

- (void)recordFileSnapshotWithContents:(NSData *)contents modificationDate:(nullable NSDate *)date;
- (BOOL)matchesFileSnapshotWithContents:(nullable NSData *)contents modificationDate:(nullable NSDate *)date;
- (NPFileReadResult)readFileFromURL:(NSURL *)url error:(NSError * _Nullable * _Nullable)error;
- (BOOL)refreshFileIfNeeded;
- (nullable NSString *)textFromFileSnapshot;
// Returns nil for a draft, or when no file remains at the saved path.
- (nullable NSURL *)existingFileURL;
- (void)adoptFileTextFormatIfNeededFromContents:(NSData *)contents;
- (nullable NSData *)encodedFileContentsForText:(NSString *)text
                                 normalizedText:(NSString * _Nullable * _Nullable)normalizedText;
- (nullable NSString *)originalMarkdownSource;
- (NPMarkdownTextMode)fileMarkdownModeWithPreferredMode:(NPMarkdownTextMode)preferredMode;
// Encodes the note as saving to this URL would, without changing the note.
- (nullable NSData *)fileContentsForURL:(NSURL *)url preferredMode:(NPMarkdownTextMode)preferredMode
                              savedText:(NSString * _Nullable * _Nullable)savedText
                                  error:(NSError * _Nullable * _Nullable)error;

- (BOOL)useMarkdownRepresentation:(NPMarkdownTextMode)mode
              readOriginalSource:(NSString * _Nullable (^ _Nullable)(void))readOriginalSource;

@end

@interface NPSession : NSObject

@property (nonatomic, strong) NSMutableArray<NPNote *> *notes;
@property (nonatomic, strong) NSMutableArray<NPNote *> *closedNotes;
@property (nonatomic, copy, readonly) NSArray<NPNote *> *savedNotes;
@property (nonatomic, copy, nullable) NSString *selectedID;
@property (nonatomic) BOOL wrapsLines;

- (NPNote *)noteForNewTab;
// Adds an unsaved draft with the same content. The copy has no file or pin.
- (NPNote *)duplicateNote:(NPNote *)note;
// Resolve the chosen path, returning nil if another open tab already owns it.
- (nullable NSURL *)saveDestinationForNote:(NPNote *)note proposedURL:(NSURL *)url;
- (void)recordClosedNote:(NPNote *)note;
- (nullable NPNote *)reopenLastClosedNote;
- (NSArray<NPNote *> *)notesInTabOrderWithPinning:(BOOL)pinning;
- (void)deferOpenNotes;
- (nullable NPNote *)restoreSavedNotes;
// The insertion index is a gap in the original order, including the gap after the last note.
- (BOOL)moveNote:(NPNote *)note toInsertionIndex:(NSUInteger)index;
// When keeping pins in place, the index counts only ordinary tabs.
- (BOOL)moveNote:(NPNote *)note toInsertionIndex:(NSUInteger)index keepingPinnedPositions:(BOOL)keepingPinnedPositions;
// The gap one place earlier or later, or NSNotFound when the note can't move that way.
- (NSUInteger)insertionIndexForMovingNote:(NPNote *)note later:(BOOL)later keepingPinnedPositions:(BOOL)keepingPinnedPositions;

+ (nullable instancetype)loadFromURL:(NSURL *)url error:(NSError * _Nullable * _Nullable)error;
- (BOOL)writeToURL:(NSURL *)url error:(NSError * _Nullable * _Nullable)error;
+ (NSURL *)defaultURLForBundleIdentifier:(nullable NSString *)bundleIdentifier;

@end

BOOL NPPathUsesMarkdown(NSString * _Nullable path);
NSDate * _Nullable NPFileModificationDate(NSURL *url);

NS_ASSUME_NONNULL_END
