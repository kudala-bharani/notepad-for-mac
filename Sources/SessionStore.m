#import "SessionStore.h"
#import <CommonCrypto/CommonDigest.h>
#include <math.h>
#include <string.h>

static NSString *const NPSessionErrorDomain = @"com.kudala.notepad.session";

typedef NS_OPTIONS(NSUInteger, NPFileTextOptions) {
    NPFileTextHasByteOrderMark = 1 << 0,
    NPFileTextUsesCRLF = 1 << 1,
};

static const unsigned char NPUTF8BOM[] = {0xef, 0xbb, 0xbf};
static const unsigned char NPUTF16LEBOM[] = {0xff, 0xfe};
static const unsigned char NPUTF16BEBOM[] = {0xfe, 0xff};

BOOL NPPathUsesMarkdown(NSString *path) {
    NSString *extension = path.pathExtension.lowercaseString;
    return [extension isEqualToString:@"md"] || [extension isEqualToString:@"markdown"];
}

NSDate *NPFileModificationDate(NSURL *url) {
    id value = nil;
    [url removeCachedResourceValueForKey:NSURLContentModificationDateKey];
    [url getResourceValue:&value forKey:NSURLContentModificationDateKey error:NULL];
    return [value isKindOfClass:NSDate.class] ? value : nil;
}

static NSError *NPInvalidSessionError(void) {
    return [NSError errorWithDomain:NPSessionErrorDomain
                               code:1
                           userInfo:@{NSLocalizedDescriptionKey: @"The saved Notepad session could not be read."}];
}

static BOOL NPIsBoolean(id value) {
    return [value isKindOfClass:NSNumber.class] && CFGetTypeID((__bridge CFTypeRef)value) == CFBooleanGetTypeID();
}

static BOOL NPReadUnsigned(id value, NSUInteger *result) {
    if (![value isKindOfClass:NSNumber.class] || NPIsBoolean(value)) {
        return NO;
    }

    NSNumber *number = value;
    if ([number compare:@0] == NSOrderedAscending ||
        [number compare:@(NSUIntegerMax)] == NSOrderedDescending) {
        return NO;
    }

    NSUInteger integer = number.unsignedIntegerValue;
    if (![number isEqualToNumber:@(integer)]) {
        return NO;
    }

    *result = integer;
    return YES;
}

static NSData *NPFileContentDigest(NSData *contents) {
    CC_SHA256_CTX context;
    CC_SHA256_Init(&context);
    const unsigned char *bytes = contents.bytes;
    for (NSUInteger offset = 0; offset < contents.length;) {
        CC_LONG count = (CC_LONG)MIN(contents.length - offset, UINT32_MAX);
        CC_SHA256_Update(&context, bytes + offset, count);
        offset += count;
    }
    unsigned char digest[CC_SHA256_DIGEST_LENGTH];
    CC_SHA256_Final(digest, &context);
    return [NSData dataWithBytes:digest length:sizeof(digest)];
}

static BOOL NPTextUsesCRLF(NSString *text) {
    NSCharacterSet *newlines = NSCharacterSet.newlineCharacterSet;
    BOOL found = NO;
    for (NSUInteger offset = 0; offset < text.length;) {
        NSRange newline = [text rangeOfCharacterFromSet:newlines options:0 range:NSMakeRange(offset, text.length - offset)];
        if (newline.location == NSNotFound) break;
        NSUInteger index = newline.location;
        if (index + 1 >= text.length || [text characterAtIndex:index] != '\r' ||
            [text characterAtIndex:index + 1] != '\n') return NO;
        found = YES;
        offset = index + 2;
    }
    return found;
}

static NSString *NPDecodeFileContents(NSData *contents, NSStringEncoding *encoding, NPFileTextOptions *options) {
    const unsigned char *bytes = contents.bytes;
    NSUInteger prefixLength = 0;
    NSStringEncoding detectedEncoding = NSUTF8StringEncoding;
    if (contents.length >= sizeof(NPUTF8BOM) && memcmp(bytes, NPUTF8BOM, sizeof(NPUTF8BOM)) == 0) {
        prefixLength = sizeof(NPUTF8BOM);
    } else if (contents.length >= sizeof(NPUTF16LEBOM) && memcmp(bytes, NPUTF16LEBOM, sizeof(NPUTF16LEBOM)) == 0) {
        prefixLength = sizeof(NPUTF16LEBOM);
        detectedEncoding = NSUTF16LittleEndianStringEncoding;
    } else if (contents.length >= sizeof(NPUTF16BEBOM) && memcmp(bytes, NPUTF16BEBOM, sizeof(NPUTF16BEBOM)) == 0) {
        prefixLength = sizeof(NPUTF16BEBOM);
        detectedEncoding = NSUTF16BigEndianStringEncoding;
    }

    NSString *text = [[NSString alloc] initWithBytes:prefixLength ? bytes + prefixLength : bytes
                                            length:contents.length - prefixLength encoding:detectedEncoding];
    unichar nullCharacter = 0;
    NSString *nullString = [NSString stringWithCharacters:&nullCharacter length:1];
    if (!text || [text rangeOfString:nullString].location != NSNotFound) return nil;

    if (encoding) *encoding = detectedEncoding;
    if (options) {
        *options = prefixLength ? NPFileTextHasByteOrderMark : 0;
        if (NPTextUsesCRLF(text)) *options |= NPFileTextUsesCRLF;
    }
    return text;
}

@interface NPNote ()
@property (nonatomic, copy, readwrite, nullable) NSData *fileContentDigest;
@property (nonatomic, copy, nullable) NSNumber *fileTextOptions;
@end

@implementation NPNote

- (instancetype)init {
    self = [super init];
    if (self) {
        _identifier = NSUUID.UUID.UUIDString;
        _text = @"";
        _fileEncoding = NSUTF8StringEncoding;
        _selection = NSMakeRange(0, 0);
    }
    return self;
}

- (BOOL)isPinnable {
    return self.dirty || self.filePath != nil || self.text.length > 0 || self.formatting.count > 0;
}

- (BOOL)usesMarkdownFileFormat {
    if (self.filePath) return NPPathUsesMarkdown(self.filePath);
    // A recovered draft can lose its file path when another tab owns the file.
    return self.markdownSource != nil || self.markdownMode != NPMarkdownFormatted;
}

- (void)recordFileSnapshotWithContents:(NSData *)contents modificationDate:(NSDate *)date {
    self.fileModificationDate = date;
    self.fileContentDigest = NPFileContentDigest(contents);
    self.needsFileRefresh = NO;
    [self adoptFileTextFormatIfNeededFromContents:contents];
}

- (BOOL)matchesFileSnapshotWithContents:(NSData *)contents modificationDate:(NSDate *)date {
    return contents && date && self.fileContentDigest && [self.fileModificationDate isEqualToDate:date] &&
        [self.fileContentDigest isEqualToData:NPFileContentDigest(contents)];
}

- (NPFileReadResult)readFileFromURL:(NSURL *)url error:(NSError **)error {
    NSDate *date = NPFileModificationDate(url);
    NSData *contents = [NSData dataWithContentsOfURL:url options:0 error:error];
    if (!contents) return NPFileReadFailed;

    NSData *digest = NPFileContentDigest(contents);
    BOOL unchanged = [self.filePath isEqualToString:url.path] && [self.fileContentDigest isEqualToData:digest];
    NSString *text = nil;
    if (!unchanged || !self.fileTextOptions) {
        NSStringEncoding encoding;
        NPFileTextOptions options;
        text = NPDecodeFileContents(contents, &encoding, &options);
        if (!text) {
            if (error) *error = [NSError errorWithDomain:@"Notepad" code:1 userInfo:@{
                NSLocalizedDescriptionKey: @"Choose a UTF-8 plain-text file or a UTF-16 text file with a byte-order mark."
            }];
            return NPFileReadFailed;
        }
        self.fileEncoding = encoding;
        self.fileTextOptions = @(options);
    }

    self.filePath = url.path;
    self.fileModificationDate = date;
    self.fileContentDigest = digest;
    self.needsFileRefresh = NO;
    if (unchanged) return NPFileReadUnchanged;

    self.text = text;
    self.formatting = nil;
    self.markdownMode = NPPathUsesMarkdown(self.filePath) ? NPMarkdownLiteralText : NPMarkdownFormatted;
    self.markdownSource = nil;
    self.selection = NSMakeRange(MIN(self.selection.location, text.length), 0);
    return NPFileReadUpdated;
}

- (BOOL)refreshFileIfNeeded {
    if (!self.needsFileRefresh) return NO;
    self.needsFileRefresh = NO;
    if (self.dirty || !self.filePath) return NO;
    NSURL *url = [NSURL fileURLWithPath:self.filePath];
    return [self readFileFromURL:url error:NULL] == NPFileReadUpdated;
}

- (NSString *)textFromFileSnapshot {
    if (!self.filePath) return nil;
    NSURL *url = [NSURL fileURLWithPath:self.filePath];
    NSDate *date = NPFileModificationDate(url);
    if (![self.fileModificationDate isEqualToDate:date]) return nil;
    NSData *contents = [NSData dataWithContentsOfURL:url];
    if (!contents || (self.fileContentDigest && ![self matchesFileSnapshotWithContents:contents modificationDate:date])) return nil;
    return NPDecodeFileContents(contents, NULL, NULL);
}

- (NSURL *)existingFileURL {
    if (!self.filePath) return nil;
    BOOL directory = NO;
    if (![NSFileManager.defaultManager fileExistsAtPath:self.filePath isDirectory:&directory] || directory) return nil;
    return [NSURL fileURLWithPath:self.filePath isDirectory:NO];
}

- (void)adoptFileTextFormatIfNeededFromContents:(NSData *)contents {
    if (self.fileTextOptions) return;
    NSStringEncoding encoding;
    NPFileTextOptions options;
    if (NPDecodeFileContents(contents, &encoding, &options)) {
        self.fileEncoding = encoding;
        self.fileTextOptions = @(options);
    }
}

- (NSData *)encodedFileContentsForText:(NSString *)text normalizedText:(NSString **)normalizedText {
    NPFileTextOptions options = self.fileTextOptions.unsignedIntegerValue;
    if (options & NPFileTextUsesCRLF) {
        text = [text stringByReplacingOccurrencesOfString:@"\r\n" withString:@"\n"];
        text = [text stringByReplacingOccurrencesOfString:@"\n" withString:@"\r\n"];
    }
    if (normalizedText) *normalizedText = text;
    NSData *contents = [text dataUsingEncoding:self.fileEncoding];
    if (!contents || !(options & NPFileTextHasByteOrderMark)) return contents;

    const unsigned char *prefix;
    NSUInteger prefixLength;
    switch (self.fileEncoding) {
        case NSUTF8StringEncoding:
            prefix = NPUTF8BOM;
            prefixLength = sizeof(NPUTF8BOM);
            break;
        case NSUTF16LittleEndianStringEncoding:
            prefix = NPUTF16LEBOM;
            prefixLength = sizeof(NPUTF16LEBOM);
            break;
        case NSUTF16BigEndianStringEncoding:
            prefix = NPUTF16BEBOM;
            prefixLength = sizeof(NPUTF16BEBOM);
            break;
        default:
            return contents;
    }
    NSMutableData *encoded = [NSMutableData dataWithCapacity:prefixLength + contents.length];
    [encoded appendBytes:prefix length:prefixLength];
    [encoded appendData:contents];
    return encoded;
}

- (NSString *)originalMarkdownSource {
    if (self.markdownSource || !NPPathUsesMarkdown(self.filePath)) return self.markdownSource;
    // Older sessions have no saved source. Only borrow it from the file version recorded by the session.
    return [self textFromFileSnapshot];
}

- (NPMarkdownTextMode)fileMarkdownModeWithPreferredMode:(NPMarkdownTextMode)preferredMode {
    return self.usesMarkdownFileFormat ? self.markdownMode : preferredMode;
}

- (NSData *)fileContentsForURL:(NSURL *)url preferredMode:(NPMarkdownTextMode)preferredMode
                     savedText:(NSString **)savedText error:(NSError **)error {
    NSString *content = self.text;
    NPMarkdownTextMode mode = [self fileMarkdownModeWithPreferredMode:preferredMode];
    BOOL preservesMarkdownSource = mode == NPMarkdownLiteralText;
    if (NPPathUsesMarkdown(url.path) && (NPHasMarkdownFormatting(self.formatting) || !preservesMarkdownSource)) {
        NPBlockStyle trailing = NPBlockBody;
        NSAttributedString *document = NPTextWithFormatting(self.text, self.formatting, &trailing);
        content = NPEncodeMarkdownPreservingSource(document, trailing, NPTrailingListLevelFromSnapshot(self.formatting),
                                                   mode, preservesMarkdownSource ? nil : [self originalMarkdownSource]);
    }
    NSData *data = [self encodedFileContentsForText:content normalizedText:savedText];
    if (!data && error) {
        *error = [NSError errorWithDomain:NSCocoaErrorDomain code:NSFileWriteInapplicableStringEncodingError
                                 userInfo:@{NSURLErrorKey: url, NSStringEncodingErrorKey: @(self.fileEncoding)}];
    }
    return data;
}


// Toggling checkboxes adds or removes prefixes. Anchor the caret relative to the
// end of the same line so prefixes on earlier tasks don't move it to another task.
static NSUInteger TaskModeOffset(NSString *before, NSString *after, NSUInteger offset) {
    if (offset >= before.length) return after.length;
    NSUInteger oldStart = 0, newStart = 0;
    while (newStart < after.length) {
        NSUInteger oldEnd, newEnd;
        [before getLineStart:NULL end:&oldEnd contentsEnd:NULL forRange:NSMakeRange(oldStart, 0)];
        [after getLineStart:NULL end:&newEnd contentsEnd:NULL forRange:NSMakeRange(newStart, 0)];
        if (offset < oldEnd) return newEnd - MIN(oldEnd - offset, newEnd - newStart);
        oldStart = oldEnd;
        newStart = newEnd;
    }
    return after.length;
}

- (BOOL)useMarkdownRepresentation:(NPMarkdownTextMode)mode
              readOriginalSource:(NSString *(^)(void))readOriginalSource {
    if (!self.usesMarkdownFileFormat || mode == self.markdownMode) return NO;

    NSString *previousText = self.text;
    BOOL changingTasks = self.markdownMode != NPMarkdownLiteralText && mode != NPMarkdownLiteralText;
    NSString *source = previousText;
    NPBlockStyle trailing;
    NSUInteger level = NPTrailingListLevelFromSnapshot(self.formatting);
    if (self.markdownMode == NPMarkdownLiteralText) {
        if (NPHasMarkdownFormatting(self.formatting)) {
            // Combine literal Markdown with formatting created in the plain editor, such as checklist items.
            NSAttributedString *mixed = NPTextWithFormatting(self.text, self.formatting, &trailing);
            source = NPEncodeMarkdownWithOptions(mixed, trailing, level, NPMarkdownLiteralText);
        }
    } else {
        NSAttributedString *document = NPTextWithFormatting(self.text, self.formatting, &trailing);
        // A checkbox preference change should leave unrelated drafts and their undo history alone.
        if (changingTasks && !NPMarkdownHasTasks(document, trailing)) {
            self.markdownMode = mode;
            return YES;
        }
        NSString *original = self.markdownSource;
        if (!original && readOriginalSource) original = readOriginalSource();
        source = NPEncodeMarkdownPreservingSource(document, trailing, level, self.markdownMode, original);
    }

    self.markdownMode = mode;
    if (mode != NPMarkdownLiteralText) {
        NSAttributedString *decoded = NPDecodeMarkdownWithOptions(source, &trailing, &level, mode == NPMarkdownFormatted);
        self.markdownSource = source;
        self.text = decoded.string;
        NSMutableDictionary *formatting = [NPFormattingSnapshot(decoded, trailing) mutableCopy];
        if (level) formatting[@"trailingListLevel"] = @(level);
        self.formatting = formatting;
    } else {
        self.text = source;
        self.markdownSource = nil;
        self.formatting = nil;
    }

    NSRange selection = self.selection;
    if (changingTasks) {
        NSUInteger start = TaskModeOffset(previousText, self.text, selection.location);
        NSUInteger end = selection.length ? TaskModeOffset(previousText, self.text, NSMaxRange(selection)) : start;
        self.selection = NSMakeRange(start, end - start);
    } else {
        NSUInteger location = selection.location == previousText.length ? self.text.length : MIN(selection.location, self.text.length);
        self.selection = NSMakeRange(location, MIN(selection.length, self.text.length - location));
    }
    return YES;
}

@end

static NSDictionary *NPEncodeNote(NPNote *note) {
    NSUInteger location = MIN(note.selection.location, note.text.length);
    NSUInteger length = MIN(note.selection.length, note.text.length - location);
    id modificationDate = note.fileModificationDate
        ? (id)@(note.fileModificationDate.timeIntervalSinceReferenceDate)
        : NSNull.null;
    return @{
        @"id": note.identifier,
        @"text": note.text,
        @"filePath": (id)note.filePath ?: NSNull.null,
        @"fileModificationDate": modificationDate,
        @"fileContentDigest": (id)[note.fileContentDigest base64EncodedStringWithOptions:0] ?: NSNull.null,
        @"fileEncoding": @(note.fileEncoding),
        @"fileTextOptions": (id)note.fileTextOptions ?: NSNull.null,
        @"dirty": @(note.dirty),
        @"pinned": @(note.pinned),
        @"markdownEnabled": note.markdownMode == NPMarkdownLiteralText ? @YES : @NO,
        @"literalMarkdownTasks": note.markdownMode == NPMarkdownLiteralTasks ? @YES : @NO,
        @"markdownSource": (id)note.markdownSource ?: NSNull.null,
        @"formatting": (id)note.formatting ?: NSNull.null,
        @"selectionLocation": @(location),
        @"selectionLength": @(length),
    };
}

// Older sessions kept the Markdown source but not the numbered markers. Copy only
// markers, using the draft's paragraph ranges so unsaved edits keep their offsets.
static void RestoreListMarkers(NPNote *note) {
    if (!note.markdownSource.length || note.markdownMode == NPMarkdownLiteralText || !note.formatting[@"blocks"] ||
        note.formatting[@"listMarkers"]) return;
    NSArray *blocks = note.formatting[@"blocks"];
    if (![blocks isKindOfClass:NSArray.class] || [blocks indexOfObjectPassingTest:^BOOL(id run, NSUInteger idx, BOOL *stop) {
        return [run isKindOfClass:NSArray.class] && [[run lastObject] isEqual:@(NPBlockNumbered)];
    }] == NSNotFound) return;
    NSAttributedString *draft = NPTextWithFormatting(note.text, note.formatting, NULL);
    NSAttributedString *original = NPDecodeMarkdownWithOptions(note.markdownSource, NULL, NULL, note.markdownMode == NPMarkdownFormatted);
    NSMutableArray *markers = [NSMutableArray array];
    NSUInteger old = 0, current = 0;
    while (old < original.length && current < draft.length) {
        NSRange from = [original.string paragraphRangeForRange:NSMakeRange(old, 0)];
        NSRange to = [draft.string paragraphRangeForRange:NSMakeRange(current, 0)];
        NSString *marker = NPListMarkerAt(original, old);
        BOOL numbered = [[draft attribute:NPBlockStyleAttribute atIndex:current effectiveRange:NULL]
                          unsignedIntegerValue] == NPBlockNumbered;
        if ((marker != nil) != numbered || NPListLevelAt(original, old) != NPListLevelAt(draft, current)) return;
        if (marker) [markers addObject:@[@(to.location), @(to.length), marker]];
        old = NSMaxRange(from);
        current = NSMaxRange(to);
    }
    if (old != original.length || current != draft.length) return;
    if (markers.count) {
        NSMutableDictionary *formatting = [note.formatting mutableCopy];
        formatting[@"listMarkers"] = markers;
        note.formatting = formatting;
    }
}

static NPNote *NPDecodeNote(id value) {
    if (![value isKindOfClass:NSDictionary.class]) {
        return nil;
    }

    id identifier = value[@"id"];
    id text = value[@"text"];
    id filePath = value[@"filePath"];
    id modificationDate = value[@"fileModificationDate"];
    id fileContentDigest = value[@"fileContentDigest"];
    id fileEncoding = value[@"fileEncoding"];
    NSUInteger fileTextOptions;
    id dirty = value[@"dirty"];
    id pinned = value[@"pinned"];
    id markdownEnabled = value[@"markdownEnabled"];
    id formatting = value[@"formatting"];
    NSUInteger location;
    NSUInteger length;
    NSUInteger encoding = NSUTF8StringEncoding;

    if (![identifier isKindOfClass:NSString.class] || [identifier length] == 0 ||
        ![text isKindOfClass:NSString.class] ||
        (filePath != NSNull.null &&
         !([filePath isKindOfClass:NSString.class] && [filePath isAbsolutePath])) ||
        (modificationDate && modificationDate != NSNull.null &&
         (![modificationDate isKindOfClass:NSNumber.class] || NPIsBoolean(modificationDate) ||
          !isfinite([modificationDate doubleValue]))) ||
        (fileEncoding && (!NPReadUnsigned(fileEncoding, &encoding) || encoding == 0)) ||
        !NPIsBoolean(dirty) ||
        (markdownEnabled && !NPIsBoolean(markdownEnabled)) ||
        !NPReadUnsigned(value[@"selectionLocation"], &location) ||
        !NPReadUnsigned(value[@"selectionLength"], &length)) {
        return nil;
    }

    NPNote *note = [NPNote new];
    note.identifier = identifier;
    note.text = text;
    note.filePath = filePath == NSNull.null ? nil : filePath;
    if (modificationDate && modificationDate != NSNull.null) {
        note.fileModificationDate = [NSDate dateWithTimeIntervalSinceReferenceDate:[modificationDate doubleValue]];
    }
    if (note.filePath && [fileContentDigest isKindOfClass:NSString.class]) {
        NSData *digest = [[NSData alloc] initWithBase64EncodedString:fileContentDigest options:0];
        if (digest.length == CC_SHA256_DIGEST_LENGTH) note.fileContentDigest = digest;
    }
    note.fileEncoding = encoding;
    if (note.filePath && NPReadUnsigned(value[@"fileTextOptions"], &fileTextOptions) &&
        fileTextOptions <= (NPFileTextHasByteOrderMark | NPFileTextUsesCRLF)) {
        note.fileTextOptions = @(fileTextOptions);
    }
    note.dirty = [dirty boolValue];
    note.needsFileRefresh = note.filePath != nil && !note.dirty;
    // Older sessions used "markdownEnabled" to indicate raw source awaiting import.
    BOOL raw = markdownEnabled ? [markdownEnabled boolValue] : NPPathUsesMarkdown(note.filePath);
    if (raw) note.markdownMode = NPMarkdownLiteralText;
    else if (NPIsBoolean(value[@"literalMarkdownTasks"]) && [value[@"literalMarkdownTasks"] boolValue]) {
        note.markdownMode = NPMarkdownLiteralTasks;
    }
    if ([value[@"markdownSource"] isKindOfClass:NSString.class]) note.markdownSource = value[@"markdownSource"];
    if ([formatting isKindOfClass:NSDictionary.class]) note.formatting = formatting;
    RestoreListMarkers(note);
    note.pinned = note.pinnable && NPIsBoolean(pinned) && [pinned boolValue];
    location = MIN(location, note.text.length);
    note.selection = NSMakeRange(location, MIN(length, note.text.length - location));
    return note;
}

static BOOL NPDecodeNotes(id value, NSMutableArray<NPNote *> *notes, NSMutableSet<NSString *> *identifiers) {
    if (![value isKindOfClass:NSArray.class]) {
        return NO;
    }

    for (id item in (NSArray *)value) {
        NPNote *note = NPDecodeNote(item);
        if (!note || [identifiers containsObject:note.identifier]) {
            return NO;
        }
        [identifiers addObject:note.identifier];
        [notes addObject:note];
    }
    return YES;
}

static NSArray<NSDictionary *> *NPEncodeNotes(NSArray<NPNote *> *notes, NSMutableSet<NSString *> *identifiers) {
    NSMutableArray<NSDictionary *> *result = [NSMutableArray arrayWithCapacity:notes.count];
    for (NPNote *note in notes) {
        if ([identifiers containsObject:note.identifier]) return nil;
        [identifiers addObject:note.identifier];
        [result addObject:NPEncodeNote(note)];
    }
    return result;
}

static NPNote *NPNoteWithID(NSArray<NPNote *> *notes, NSString *identifier) {
    for (NPNote *note in notes) {
        if ([note.identifier isEqualToString:identifier]) return note;
    }
    return nil;
}

static BOOL NPNoteIsBlankPlaceholder(NPNote *note) {
    return note && !note.pinnable;
}

static NPNote *NPBlankPlaceholder(NSArray<NPNote *> *notes, NSString *selectedID) {
    NPNote *selected = NPNoteWithID(notes, selectedID);
    if (NPNoteIsBlankPlaceholder(selected)) return selected;
    for (NPNote *note in notes) {
        if (NPNoteIsBlankPlaceholder(note)) return note;
    }
    return nil;
}

@interface NPSession ()
@property (nonatomic, copy, readwrite) NSArray<NPNote *> *savedNotes;
@property (nonatomic, copy, nullable) NSString *savedSelectedID;
@end

@implementation NPSession

static BOOL MoveNote(NSMutableArray<NPNote *> *notes, NPNote *note, NSUInteger index) {
    NSUInteger source = [notes indexOfObjectIdenticalTo:note];
    if (source == NSNotFound || index > notes.count) return NO;
    NSUInteger destination = index > source ? index - 1 : index;
    if (source == destination) return NO;
    [notes removeObjectAtIndex:source];
    [notes insertObject:note atIndex:destination];
    return YES;
}

- (BOOL)moveNote:(NPNote *)note toInsertionIndex:(NSUInteger)index {
    return MoveNote(self.notes, note, index);
}

- (BOOL)moveNote:(NPNote *)note toInsertionIndex:(NSUInteger)index keepingPinnedPositions:(BOOL)keepingPinnedPositions {
    if (!keepingPinnedPositions) return [self moveNote:note toInsertionIndex:index];
    if (note.pinned) return NO;

    NSMutableArray<NPNote *> *ordinary = [NSMutableArray array];
    NSMutableIndexSet *slots = [NSMutableIndexSet indexSet];
    [self.notes enumerateObjectsUsingBlock:^(NPNote *candidate, NSUInteger position, BOOL *stop) {
        if (!candidate.pinned) {
            [ordinary addObject:candidate];
            [slots addIndex:position];
        }
    }];
    if (!MoveNote(ordinary, note, index)) return NO;
    [self.notes replaceObjectsAtIndexes:slots withObjects:ordinary];
    return YES;
}

- (NSUInteger)insertionIndexForMovingNote:(NPNote *)note later:(BOOL)later keepingPinnedPositions:(BOOL)keepingPinnedPositions {
    NSArray<NPNote *> *movable = self.notes;
    if (keepingPinnedPositions) {
        movable = [movable filteredArrayUsingPredicate:[NSPredicate predicateWithFormat:@"pinned == NO"]];
    }
    NSUInteger index = [movable indexOfObjectIdenticalTo:note];
    if (index == NSNotFound || index == (later ? movable.count - 1 : 0)) return NSNotFound;
    return later ? index + 2 : index - 1;
}

- (NSArray<NPNote *> *)notesInTabOrderWithPinning:(BOOL)pinning {
    if (!pinning) return [self.notes copy];
    NSMutableArray<NPNote *> *ordered = [NSMutableArray arrayWithCapacity:self.notes.count];
    for (NPNote *note in self.notes) if (note.pinned) [ordered addObject:note];
    for (NPNote *note in self.notes) if (!note.pinned) [ordered addObject:note];
    return ordered;
}

- (instancetype)init {
    self = [super init];
    if (self) {
        _notes = [NSMutableArray array];
        _closedNotes = [NSMutableArray array];
        _savedNotes = @[];
        _wrapsLines = YES;
    }
    return self;
}

- (NPNote *)noteForNewTab {
    NPNote *note = NPBlankPlaceholder(self.notes, self.selectedID);
    if (!note) {
        note = [NPNote new];
        [self.notes addObject:note];
    }
    return note;
}

- (NPNote *)duplicateNote:(NPNote *)note {
    NPNote *duplicate = [NPNote new];
    duplicate.text = note.text;
    duplicate.formatting = note.formatting;
    duplicate.markdownMode = note.markdownMode;
    duplicate.markdownSource = note.markdownSource;
    duplicate.selection = note.selection;
    duplicate.dirty = YES;
    [self.notes addObject:duplicate];
    return duplicate;
}

- (NPNote *)openNoteForResolvedPath:(NSString *)path excluding:(NPNote *)note {
    for (NPNote *other in self.notes) {
        if (other == note || !other.filePath) continue;
        if ([other.filePath isEqualToString:path] ||
            [other.filePath.stringByResolvingSymlinksInPath isEqualToString:path]) return other;
    }
    return nil;
}

- (NSURL *)saveDestinationForNote:(NPNote *)note proposedURL:(NSURL *)url {
    NSURL *destination = url.URLByResolvingSymlinksInPath;
    return [self openNoteForResolvedPath:destination.path excluding:note] ? nil : destination;
}

- (void)recordClosedNote:(NPNote *)note {
    if (!note.filePath && !note.text.length && !note.formatting.count && !note.pinned) return;
    [self.closedNotes addObject:note];

    // Keep every draft that cannot be recovered by reopening its file.
    const NSUInteger savedFileHistoryLimit = 20;
    NSUInteger savedFiles = 0;
    NSMutableIndexSet *expired = [NSMutableIndexSet indexSet];
    for (NSUInteger index = self.closedNotes.count; index > 0; index--) {
        NPNote *entry = self.closedNotes[index - 1];
        if (!entry.filePath || entry.dirty) continue;
        if (++savedFiles > savedFileHistoryLimit) [expired addIndex:index - 1];
    }
    [self.closedNotes removeObjectsAtIndexes:expired];
}

- (NPNote *)reopenLastClosedNote {
    NPNote *note = self.closedNotes.lastObject;
    if (!note) return nil;
    [self.closedNotes removeLastObject];

    if (note.filePath) {
        NSString *path = [NSURL fileURLWithPath:note.filePath].URLByResolvingSymlinksInPath.path;
        NPNote *open = [self openNoteForResolvedPath:path excluding:note];
        if (open) {
            if (!note.dirty) return open;
            // Recover the edits as a draft. Only the existing tab can save back to this file.
            note.filePath = nil;
            note.fileModificationDate = nil;
            note.fileContentDigest = nil;
            note.fileTextOptions = nil;
            note.fileEncoding = NSUTF8StringEncoding;
        }
    }
    note.needsFileRefresh = note.filePath != nil && !note.dirty;
    [self.notes addObject:note];
    return note;
}

- (void)deferOpenNotes {
    NSMutableArray<NPNote *> *savedNotes = [self.savedNotes mutableCopy];
    for (NPNote *note in self.notes) {
        if (!note.text.length && !note.formatting.count && !note.filePath && !note.pinned) continue;
        [savedNotes addObject:note];
        if ([note.identifier isEqualToString:self.selectedID]) self.savedSelectedID = note.identifier;
    }
    self.savedNotes = savedNotes;
    [self.notes removeAllObjects];
    self.selectedID = nil;
}

- (NPNote *)restoreSavedNotes {
    NPNote *selectedNote = NPNoteWithID(self.savedNotes, self.savedSelectedID) ?: self.savedNotes.firstObject;
    if (!selectedNote) return nil;
    NSIndexSet *indexes = [NSIndexSet indexSetWithIndexesInRange:NSMakeRange(0, self.savedNotes.count)];
    [self.notes insertObjects:self.savedNotes atIndexes:indexes];
    self.savedNotes = @[];
    self.savedSelectedID = nil;
    self.selectedID = selectedNote.identifier;
    return selectedNote;
}

+ (NSURL *)defaultURLForBundleIdentifier:(NSString *)bundleIdentifier {
    NSURL *support = [[NSFileManager.defaultManager URLsForDirectory:NSApplicationSupportDirectory
                                                          inDomains:NSUserDomainMask] firstObject];
    if (!support) {
        NSString *path = [NSHomeDirectory() stringByAppendingPathComponent:@"Library/Application Support"];
        support = [NSURL fileURLWithPath:path isDirectory:YES];
    }
    NSString *folder = bundleIdentifier.length ? bundleIdentifier : @"com.kudala.notepad";
    NSURL *directory = [support URLByAppendingPathComponent:folder isDirectory:YES];
    return [directory URLByAppendingPathComponent:@"session.json" isDirectory:NO];
}

+ (instancetype)loadFromURL:(NSURL *)url error:(NSError **)error {
    NSError *readError = nil;
    NSData *data = [NSData dataWithContentsOfURL:url options:0 error:&readError];
    if (!data) {
        if ([readError.domain isEqualToString:NSCocoaErrorDomain] &&
            (readError.code == NSFileReadNoSuchFileError || readError.code == NSFileNoSuchFileError)) {
            return [self new];
        }
        if (error) {
            *error = readError;
        }
        return nil;
    }

    id root = [NSJSONSerialization JSONObjectWithData:data options:0 error:&readError];
    if (!root) {
        if (error) {
            *error = readError;
        }
        return nil;
    }

    if (![root isKindOfClass:NSDictionary.class]) {
        if (error) {
            *error = NPInvalidSessionError();
        }
        return nil;
    }

    NSUInteger version = 0;
    id selectedID = root[@"selectedID"];
    id wrapsLines = root[@"wrapsLines"];
    id savedSelectedID = root[@"savedSelectedID"];
    NPSession *session = [self new];
    NSMutableSet<NSString *> *identifiers = [NSMutableSet set];
    NSMutableArray<NPNote *> *savedNotes = [NSMutableArray array];
    if (!NPReadUnsigned(root[@"version"], &version) || (version != 1 && version != 2) ||
        (selectedID != NSNull.null && ![selectedID isKindOfClass:NSString.class]) ||
        !NPIsBoolean(wrapsLines) ||
        !NPDecodeNotes(root[@"notes"], session.notes, identifiers) ||
        !NPDecodeNotes(root[@"closedNotes"], session.closedNotes, identifiers) ||
        (version == 2 &&
         ((savedSelectedID != NSNull.null && ![savedSelectedID isKindOfClass:NSString.class]) ||
          !NPDecodeNotes(root[@"savedNotes"], savedNotes, identifiers)))) {
        if (error) {
            *error = NPInvalidSessionError();
        }
        return nil;
    }

    session.selectedID = NPNoteWithID(session.notes, selectedID == NSNull.null ? nil : selectedID).identifier;
    NPNote *placeholder = NPBlankPlaceholder(session.notes, session.selectedID);
    if (placeholder) {
        NSIndexSet *duplicates = [session.notes indexesOfObjectsPassingTest:^BOOL(NPNote *note, NSUInteger index, BOOL *stop) {
            return note != placeholder && NPNoteIsBlankPlaceholder(note);
        }];
        [session.notes removeObjectsAtIndexes:duplicates];
    }
    if (version == 2) {
        session.savedNotes = savedNotes;
        session.savedSelectedID = NPNoteWithID(savedNotes, savedSelectedID == NSNull.null ? nil : savedSelectedID).identifier;
    }
    session.wrapsLines = [wrapsLines boolValue];
    return session;
}

- (BOOL)writeToURL:(NSURL *)url error:(NSError **)error {
    NSMutableSet<NSString *> *identifiers = [NSMutableSet set];
    NSArray<NSDictionary *> *notes = NPEncodeNotes(self.notes, identifiers);
    NSArray<NSDictionary *> *closedNotes = NPEncodeNotes(self.closedNotes, identifiers);
    NSArray<NSDictionary *> *savedNotes = NPEncodeNotes(self.savedNotes, identifiers);
    if (!notes || !closedNotes || !savedNotes) {
        if (error) {
            *error = [NSError errorWithDomain:NPSessionErrorDomain code:2
                                     userInfo:@{NSLocalizedDescriptionKey: @"The same Notepad tab cannot be saved twice."}];
        }
        return NO;
    }
    NSDictionary *archive = @{
        @"version": @2,
        @"notes": notes,
        @"closedNotes": closedNotes,
        @"savedNotes": savedNotes,
        @"selectedID": (id)self.selectedID ?: NSNull.null,
        @"savedSelectedID": (id)self.savedSelectedID ?: NSNull.null,
        @"wrapsLines": @(self.wrapsLines),
    };
    NSData *data = [NSJSONSerialization dataWithJSONObject:archive options:0 error:error];
    if (!data) {
        return NO;
    }

    NSURL *directory = [url URLByDeletingLastPathComponent];
    if (![NSFileManager.defaultManager createDirectoryAtURL:directory
                                withIntermediateDirectories:YES
                                                 attributes:@{NSFilePosixPermissions: @0700}
                                                      error:error]) {
        return NO;
    }

    return [data writeToURL:url options:NSDataWritingAtomic error:error];
}

@end
