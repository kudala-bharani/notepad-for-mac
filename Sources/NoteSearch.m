#import "NoteSearch.h"
#import "SessionStore.h"

@interface NPNoteSearchMatch ()
@property (nonatomic, readwrite) NSRange range;
@property (nonatomic, copy, readwrite) NSString *excerpt;
@end

@implementation NPNoteSearchMatch
@end

@interface NPNoteSearchGroup ()
@property (nonatomic, strong, readwrite) NPNote *note;
@property (nonatomic, copy, readwrite) NSString *title;
@property (nonatomic, readwrite) BOOL titleMatched;
@property (nonatomic, copy, readwrite) NSArray<NPNoteSearchMatch *> *matches;
@end

@implementation NPNoteSearchGroup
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

static NSString *MatchExcerpt(NSString *text, NSRange match) {
    const NSUInteger context = 32;
    const NSUInteger maxMatchLength = 64;
    NSUInteger start = match.location - MIN(match.location, context);
    NSUInteger end = match.location + MIN(match.length, maxMatchLength);
    end += MIN(text.length - end, context);
    NSRange excerptRange = [text rangeOfComposedCharacterSequencesForRange:NSMakeRange(start, end - start)];

    NSString *excerpt = [text substringWithRange:excerptRange];
    NSArray<NSString *> *words = [excerpt componentsSeparatedByCharactersInSet:NSCharacterSet.whitespaceAndNewlineCharacterSet];
    NSMutableArray<NSString *> *nonempty = [NSMutableArray array];
    for (NSString *word in words) {
        if (word.length) [nonempty addObject:word];
    }
    NSString *prefix = excerptRange.location > 0 ? @"…" : @"";
    NSString *suffix = NSMaxRange(excerptRange) < text.length ? @"…" : @"";
    return [NSString stringWithFormat:@"%@%@%@", prefix, [nonempty componentsJoinedByString:@" "], suffix];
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
        BOOL titleMatched = [title rangeOfString:needle options:NSCaseInsensitiveSearch].location != NSNotFound;
        NSMutableArray<NPNoteSearchMatch *> *matches = [NSMutableArray array];
        for (NSUInteger start = 0; start < text.length;) {
            NSRange remaining = NSMakeRange(start, text.length - start);
            NSRange range = [text rangeOfString:needle options:NSCaseInsensitiveSearch range:remaining];
            if (range.location == NSNotFound || range.length == 0) break;
            NPNoteSearchMatch *match = [[NPNoteSearchMatch alloc] init];
            match.range = range;
            match.excerpt = MatchExcerpt(text, range);
            [matches addObject:match];
            // Advance one character so overlapping occurrences can be found too.
            start = NSMaxRange([text rangeOfComposedCharacterSequenceAtIndex:range.location]);
        }
        if (!titleMatched && !matches.count) continue;

        NPNoteSearchGroup *group = [[NPNoteSearchGroup alloc] init];
        group.note = note;
        group.title = title;
        group.titleMatched = titleMatched;
        group.matches = matches;
        [groups addObject:group];
    }
    return groups;
}
