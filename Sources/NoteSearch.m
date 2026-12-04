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
@property (nonatomic, copy, readwrite) NSArray<NPNoteSearchMatch *> *matches;
@end

@implementation NPNoteSearchGroup

- (BOOL)titleMatched { return self.titleMatchRange.length != 0; }

@end

static NSString *TitleForNote(NPNote *note, NSString *text) {
    if (note.filePath) return note.filePath.lastPathComponent;

    __block NSString *title = @"Untitled";
    [text enumerateSubstringsInRange:NSMakeRange(0, text.length)
                                 options:NSStringEnumerationByLines
                              usingBlock:^(NSString *line, __unused NSRange range, __unused NSRange enclosingRange, BOOL *stop) {
        NSString *trimmed = [line stringByTrimmingCharactersInSet:NSCharacterSet.whitespaceAndNewlineCharacterSet];
        if (trimmed.length == 0) return;
        if (trimmed.length > 64) {
            NSRange prefix = [trimmed rangeOfComposedCharacterSequencesForRange:NSMakeRange(0, 64)];
            trimmed = [[trimmed substringWithRange:prefix] stringByAppendingString:@"…"];
        }
        title = trimmed;
        *stop = YES;
    }];
    return title;
}

NSString *NPNoteTitle(NPNote *note) {
    return TitleForNote(note, note.text);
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

static void SetMatchExcerpts(NSArray<NPNoteSearchMatch *> *matches, NSString *text) {
    if (!matches.count) return;
    __block NSUInteger index = 0;
    [text enumerateSubstringsInRange:NSMakeRange(0, text.length)
                             options:NSStringEnumerationBySentences | NSStringEnumerationSubstringNotRequired
                          usingBlock:^(__unused NSString *substring, NSRange sentence, __unused NSRange enclosing, BOOL *stop) {
        if (matches[index].range.location >= NSMaxRange(sentence)) return;
        NSRange trimmed = TrimmedSentenceRange(text, sentence);
        while (index < matches.count && matches[index].range.location < NSMaxRange(sentence)) {
            NPNoteSearchMatch *match = matches[index++];
            SetMatchExcerpt(match, text, match.range.location >= sentence.location ? trimmed : match.range);
        }
        *stop = index == matches.count;
    }];
    for (; index < matches.count; index++) {
        NPNoteSearchMatch *match = matches[index];
        SetMatchExcerpt(match, text, match.range);
    }
}

NSArray<NPNoteSearchGroup *> *NPSearchNotes(NSArray<NPNote *> *notes, NSString *query) {
    return NPSearchNotesWithText(notes, query, ^NSString *(NPNote *note) { return note.text; });
}

NSArray<NPNoteSearchGroup *> *NPSearchNotesWithText(NSArray<NPNote *> *notes, NSString *query,
                                                 NSString * (^textForNote)(NPNote *note)) {
    NSString *needle = [query stringByTrimmingCharactersInSet:NSCharacterSet.whitespaceAndNewlineCharacterSet];
    if (!needle.length) return @[];

    NSMutableArray<NPNoteSearchGroup *> *groups = [NSMutableArray array];
    for (NPNote *note in notes) {
        NSString *text = textForNote(note);
        NSString *title = TitleForNote(note, text);
        NSRange titleMatch = [title rangeOfString:needle options:NSCaseInsensitiveSearch];
        NSMutableArray<NPNoteSearchMatch *> *matches = [NSMutableArray array];
        for (NSUInteger start = 0; start < text.length;) {
            NSRange remaining = NSMakeRange(start, text.length - start);
            NSRange range = [text rangeOfString:needle options:NSCaseInsensitiveSearch range:remaining];
            if (range.location == NSNotFound || range.length == 0) break;
            NPNoteSearchMatch *match = [[NPNoteSearchMatch alloc] init];
            match.range = range;
            [matches addObject:match];
            // Advance one character so overlapping occurrences can be found too.
            start = NSMaxRange([text rangeOfComposedCharacterSequenceAtIndex:range.location]);
        }
        if (titleMatch.location == NSNotFound && !matches.count) continue;
        SetMatchExcerpts(matches, text);

        NPNoteSearchGroup *group = [[NPNoteSearchGroup alloc] init];
        group.note = note;
        group.title = title;
        group.titleMatchRange = titleMatch;
        group.matches = matches;
        [groups addObject:group];
    }
    return groups;
}
