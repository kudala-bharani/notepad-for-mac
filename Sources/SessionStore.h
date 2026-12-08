#import <Foundation/Foundation.h>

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
@property (nonatomic) BOOL needsMarkdownImport;
@property (nonatomic, copy, nullable) NSString *markdownSource;
@property (nonatomic, copy, nullable) NSDictionary *formatting;
@property (nonatomic) NSRange selection;

- (void)recordFileSnapshotWithContents:(NSData *)contents modificationDate:(nullable NSDate *)date;
- (BOOL)matchesFileSnapshotWithContents:(nullable NSData *)contents modificationDate:(nullable NSDate *)date;
- (NPFileReadResult)readFileFromURL:(NSURL *)url error:(NSError * _Nullable * _Nullable)error;
- (BOOL)refreshFileIfNeeded;
- (nullable NSString *)textFromFileSnapshot;
- (void)adoptFileTextFormatIfNeededFromContents:(NSData *)contents;
- (nullable NSData *)encodedFileContentsForText:(NSString *)text
                                 normalizedText:(NSString * _Nullable * _Nullable)normalizedText;

- (BOOL)useMarkdownRepresentation:(BOOL)enabled
              readOriginalSource:(NSString * _Nullable (^ _Nullable)(void))readOriginalSource;

@end

@interface NPSession : NSObject

@property (nonatomic, strong) NSMutableArray<NPNote *> *notes;
@property (nonatomic, strong) NSMutableArray<NPNote *> *closedNotes;
@property (nonatomic, copy, readonly) NSArray<NPNote *> *savedNotes;
@property (nonatomic, copy, nullable) NSString *selectedID;
@property (nonatomic) BOOL wrapsLines;

- (NPNote *)noteForNewTab;
- (void)recordClosedNote:(NPNote *)note;
- (NSArray<NPNote *> *)notesInTabOrderWithPinning:(BOOL)pinning;
- (void)deferOpenNotes;
- (nullable NPNote *)restoreSavedNotes;
// The insertion index is a gap in the original order, including the gap after the last note.
- (BOOL)moveNote:(NPNote *)note toInsertionIndex:(NSUInteger)index;
// When keeping pins in place, the index counts only ordinary tabs.
- (BOOL)moveNote:(NPNote *)note toInsertionIndex:(NSUInteger)index keepingPinnedPositions:(BOOL)keepingPinnedPositions;

+ (nullable instancetype)loadFromURL:(NSURL *)url error:(NSError * _Nullable * _Nullable)error;
- (BOOL)writeToURL:(NSURL *)url error:(NSError * _Nullable * _Nullable)error;
+ (NSURL *)defaultURL;

@end

BOOL NPPathUsesMarkdown(NSString * _Nullable path);
NSDate * _Nullable NPFileModificationDate(NSURL *url);

NS_ASSUME_NONNULL_END
