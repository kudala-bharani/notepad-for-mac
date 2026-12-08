#import "NoteSearch.h"
#import "SessionStore.h"

@interface NPNoteSearchMatch ()
@property (nonatomic, readwrite) NSRange range;
@property (nonatomic, copy, readwrite) NSString *excerpt;
@property (nonatomic, readwrite) NSRange excerptMatchRange;
@end

@implementation NPNoteSearchMatch
@end

@interface NPNoteSearchGroup ()
@property (nonatomic, strong, readwrite) NPNote *note;
@property (nonatomic, copy, readwrite) NSString *title;
@property (nonatomic, readwrite) NSRange titleMatchRange;
@property (nonatomic, strong, readwrite, nullable) NPNoteSearchMatch *titleEditorMatch;
@property (nonatomic, copy, readwrite) NSArray<NPNoteSearchMatch *> *matches;
@end

@implementation NPNoteSearchGroup

- (BOOL)titleMatched { return self.titleMatchRange.length != 0; }

@end

@interface NPNoteSearchSource ()
@property (nonatomic, strong, readonly) NPNote *note;
@property (nonatomic, copy, readonly, nullable) NSString *fileName;
@property (nonatomic, copy, readonly) NSString *text;
@end

@implementation NPNoteSearchSource

- (instancetype)initWithNote:(NPNote *)note text:(NSString *)text {
    self = [super init];
    if (self) {
        // The retained note is only an identity used when the result is opened.
        _note = note;
        _fileName = [note.filePath.lastPathComponent copy];
        _text = [text copy];
    }
    return self;
}

@end

@interface NPNoteSearchCursor ()
@property (nonatomic) NSUInteger noteIndex;
@property (nonatomic) NSUInteger offset;
@property (nonatomic) BOOL skipTitle;
@end

@implementation NPNoteSearchCursor
@end

@interface NPNoteSearchPage ()
@property (nonatomic, copy, readwrite) NSArray<NPNoteSearchGroup *> *groups;
@property (nonatomic, strong, readwrite, nullable) NPNoteSearchCursor *nextCursor;
@end

@implementation NPNoteSearchPage
@end

static NSString *TitleForText(NSString *text, NSString *fileName, NSRange *sourceRange) {
    if (sourceRange) *sourceRange = NSMakeRange(NSNotFound, 0);
    if (fileName) return fileName;
    __block NSRange titleRange = NSMakeRange(NSNotFound, 0);

    __block NSString *title = @"Untitled";
    [text enumerateSubstringsInRange:NSMakeRange(0, text.length)
                                 options:NSStringEnumerationByLines
                              usingBlock:^(NSString *line, NSRange range, __unused NSRange enclosingRange, BOOL *stop) {
        NSString *trimmed = [line stringByTrimmingCharactersInSet:NSCharacterSet.whitespaceAndNewlineCharacterSet];
        if (trimmed.length == 0) return;
        if (sourceRange) {
            NSRange withinLine = [line rangeOfString:trimmed options:NSLiteralSearch];
            titleRange = NSMakeRange(range.location + withinLine.location, withinLine.length);
        }
        if (trimmed.length > 64) {
            NSRange prefix = [trimmed rangeOfComposedCharacterSequencesForRange:NSMakeRange(0, 64)];
            titleRange.length = MIN(titleRange.length, prefix.length);
            trimmed = [[trimmed substringWithRange:prefix] stringByAppendingString:@"…"];
        }
        title = trimmed;
        *stop = YES;
    }];
    if (sourceRange) *sourceRange = titleRange;
    return title;
}

NSString *NPNoteTitle(NPNote *note) {
    return TitleForText(note.text, note.filePath.lastPathComponent, NULL);
}

static NSRange TrimmedSentenceRange(NSString *text, NSRange sentence) {
    NSCharacterSet *whitespace = NSCharacterSet.whitespaceAndNewlineCharacterSet;
    NSUInteger start = sentence.location;
    NSUInteger end = NSMaxRange(sentence);
    while (start < end && [whitespace characterIsMember:[text characterAtIndex:start]]) start++;
    while (end > start && [whitespace characterIsMember:[text characterAtIndex:end - 1]]) end--;
    return NSMakeRange(start, end - start);
}

static void SetMatchExcerpt(NPNoteSearchMatch *match, NSString *text, NSRange sentence) {
    // Include the whole match when it crosses the end of its starting sentence.
    NSRange context = NSUnionRange(sentence, match.range);
    NSRange excerptRange = context;
    const NSUInteger maximumLength = 136;
    if (context.length > maximumLength) {
        NSUInteger length = MIN(match.range.length, maximumLength);
        NSUInteger extra = maximumLength - length;
        NSUInteger availableBefore = match.range.location - context.location;
        NSUInteger availableAfter = NSMaxRange(context) - match.range.location - length;
        NSUInteger before = MIN(availableBefore, extra / 2);
        NSUInteger after = MIN(availableAfter, extra - before);
        before = MIN(availableBefore, extra - after);
        NSRange clip = NSMakeRange(match.range.location - before, before + length + after);
        excerptRange = [text rangeOfComposedCharacterSequencesForRange:clip];
    }

    BOOL clippedStart = excerptRange.location > context.location;
    BOOL clippedEnd = NSMaxRange(excerptRange) < NSMaxRange(context);
    NSMutableString *excerpt = [[text substringWithRange:excerptRange] mutableCopy];
    NSCharacterSet *lineBreaks = NSCharacterSet.newlineCharacterSet;
    for (NSUInteger i = 0; i < excerpt.length; i++) {
        // Replace each layout character with one space to preserve UTF-16 offsets.
        unichar character = [excerpt characterAtIndex:i];
        if (character == '\t' || [lineBreaks characterIsMember:character]) {
            [excerpt replaceCharactersInRange:NSMakeRange(i, 1) withString:@" "];
        }
    }
    if (clippedStart) [excerpt insertString:@"…" atIndex:0];
    if (clippedEnd) [excerpt appendString:@"…"];
    match.excerpt = excerpt;
    NSRange visible = NSIntersectionRange(excerptRange, match.range);
    match.excerptMatchRange = NSMakeRange(visible.location - excerptRange.location + clippedStart, visible.length);
}

static void SetMatchExcerpts(NSArray<NPNoteSearchMatch *> *matches, NSString *text, BOOL (^cancelled)(void)) {
    if (!matches.count) return;
    // A later page can start near the end of the note. Read the paragraphs around its matches.
    NSRange covered = NSUnionRange(matches.firstObject.range, matches.lastObject.range);
    NSRange paragraphs = [text paragraphRangeForRange:covered];
    __block NSUInteger index = 0;
    [text enumerateSubstringsInRange:paragraphs
                             options:NSStringEnumerationBySentences | NSStringEnumerationSubstringNotRequired
                          usingBlock:^(__unused NSString *substring, NSRange sentence, __unused NSRange enclosing, BOOL *stop) {
        if (cancelled && cancelled()) {
            *stop = YES;
            return;
        }
        if (matches[index].range.location >= NSMaxRange(sentence)) return;
        NSRange trimmed = TrimmedSentenceRange(text, sentence);
        while (index < matches.count && matches[index].range.location < NSMaxRange(sentence)) {
            NPNoteSearchMatch *match = matches[index++];
            SetMatchExcerpt(match, text, match.range.location >= sentence.location ? trimmed : match.range);
        }
        *stop = index == matches.count;
    }];
    for (; index < matches.count; index++) {
        if (cancelled && cancelled()) return;
        NPNoteSearchMatch *match = matches[index];
        SetMatchExcerpt(match, text, match.range);
    }
}

static NPNoteSearchCursor *CursorAt(NSUInteger noteIndex, NSUInteger offset, BOOL skipTitle) {
    NPNoteSearchCursor *cursor = [NPNoteSearchCursor new];
    cursor.noteIndex = noteIndex;
    cursor.offset = offset;
    cursor.skipTitle = skipTitle;
    return cursor;
}

NPNoteSearchPage *NPSearchNotesPage(NSArray<NPNoteSearchSource *> *sources, NSString *query,
                                   NPNoteSearchCursor *cursor, NSUInteger limit, BOOL (^cancelled)(void)) {
    NPNoteSearchPage *page = [NPNoteSearchPage new];
    page.groups = @[];
    NSString *needle = [query stringByTrimmingCharactersInSet:NSCharacterSet.whitespaceAndNewlineCharacterSet];
    if (!needle.length || !limit) return page;

    NSMutableArray<NPNoteSearchGroup *> *groups = [NSMutableArray array];
    NSUInteger remaining = limit;
    for (NSUInteger index = cursor.noteIndex; index < sources.count; index++) {
        if (cancelled && cancelled()) return nil;
        NPNoteSearchSource *source = sources[index];
        NSString *text = source.text;
        if (cancelled && cancelled()) return nil;
        NSRange titleSourceRange;
        NSString *title = TitleForText(text, source.fileName, &titleSourceRange);
        BOOL continuingNote = index == cursor.noteIndex && cursor.skipTitle;
        NSRange titleMatch = continuingNote ? NSMakeRange(NSNotFound, 0) :
            [title rangeOfString:needle options:NSCaseInsensitiveSearch];
        if (titleMatch.location != NSNotFound) {
            if (!remaining) {
                page.nextCursor = CursorAt(index, 0, NO);
                break;
            }
            remaining--;
        }

        NSMutableArray<NPNoteSearchMatch *> *matches = [NSMutableArray array];
        NSUInteger start = continuingNote ? cursor.offset : 0;
        while (start < text.length) {
            if (cancelled && cancelled()) return nil;
            NSRange range = [text rangeOfString:needle options:NSCaseInsensitiveSearch
                                          range:NSMakeRange(start, text.length - start)];
            if (range.location == NSNotFound || !range.length) break;
            if (!remaining) {
                page.nextCursor = CursorAt(index, range.location, YES);
                break;
            }
            NPNoteSearchMatch *match = [NPNoteSearchMatch new];
            match.range = range;
            [matches addObject:match];
            remaining--;
            // Advance one character so overlapping occurrences can be found too.
            start = NSMaxRange([text rangeOfComposedCharacterSequenceAtIndex:range.location]);
        }
        if (titleMatch.location != NSNotFound || matches.count) {
            SetMatchExcerpts(matches, text, cancelled);
            if (cancelled && cancelled()) return nil;
            NPNoteSearchGroup *group = [NPNoteSearchGroup new];
            group.note = source.note;
            group.title = title;
            group.titleMatchRange = titleMatch;
            // Filenames and generated title suffixes do not have a location in the note body.
            if (titleSourceRange.location != NSNotFound && titleMatch.location != NSNotFound &&
                NSMaxRange(titleMatch) <= MIN(titleSourceRange.length, title.length)) {
                NPNoteSearchMatch *editorMatch = [NPNoteSearchMatch new];
                editorMatch.range = NSMakeRange(titleSourceRange.location + titleMatch.location, titleMatch.length);
                editorMatch.excerpt = title;
                editorMatch.excerptMatchRange = titleMatch;
                group.titleEditorMatch = editorMatch;
            }
            group.matches = matches;
            [groups addObject:group];
        }
        if (page.nextCursor) break;
    }
    page.groups = groups;
    return page;
}

NSArray<NPNoteSearchGroup *> *NPSearchNotes(NSArray<NPNote *> *notes, NSString *query) {
    return NPSearchNotesWithText(notes, query, ^NSString *(NPNote *note) { return note.text; });
}

NSArray<NPNoteSearchGroup *> *NPSearchNotesWithText(NSArray<NPNote *> *notes, NSString *query,
                                                 NSString * (^textForNote)(NPNote *note)) {
    NSMutableArray<NPNoteSearchSource *> *sources = [NSMutableArray arrayWithCapacity:notes.count];
    for (NPNote *note in notes) {
        [sources addObject:[[NPNoteSearchSource alloc] initWithNote:note text:textForNote(note)]];
    }
    return NPSearchNotesPage(sources, query, [NPNoteSearchCursor new], NSUIntegerMax, nil).groups;
}
