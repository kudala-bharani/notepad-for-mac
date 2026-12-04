#import "ReleaseNotes.h"

@interface NPReleaseHighlight ()
@property (nonatomic, copy, readwrite) NSString *title;
@property (nonatomic, copy, readwrite) NSString *detail;
@property (nonatomic, copy, readwrite) NSArray<NSString *> *settingNames;
@end

@implementation NPReleaseHighlight
@end

@interface NPReleaseNotesSection ()
@property (nonatomic, copy, readwrite) NSString *title;
@property (nonatomic, copy, readwrite) NSArray<NPReleaseHighlight *> *highlights;
@end

@implementation NPReleaseNotesSection
@end

@interface NPReleaseNotes ()
@property (nonatomic, copy, readwrite, nullable) NSString *summary;
@property (nonatomic, copy, readwrite) NSArray<NPReleaseNotesSection *> *sections;
@end

static NSString *TrimmedNotesText(NSString *text) {
    return [text stringByTrimmingCharactersInSet:NSCharacterSet.whitespaceAndNewlineCharacterSet];
}

static NSAttributedString *InlineNotesText(NSString *markdown, NSAttributedStringMarkdownParsingOptions *options) {
    return [[NSAttributedString alloc] initWithMarkdownString:markdown options:options baseURL:nil error:nil] ?:
        [[NSAttributedString alloc] initWithString:markdown];
}

static NPReleaseHighlight *ReleaseHighlight(NSString *markdown, NSAttributedStringMarkdownParsingOptions *options) {
    NSAttributedString *parsed = InlineNotesText(markdown, options);
    NSString *plain = TrimmedNotesText(parsed.string);
    if (!plain.length) return nil;

    NSString *title = plain;
    NSString *detail = @"";
    NSRange opening = NSMakeRange(0, 0);
    NSNumber *openingIntent = [parsed attribute:NSInlinePresentationIntentAttributeName atIndex:0 effectiveRange:&opening];
    BOOL hasStrongTitle = (openingIntent.unsignedIntegerValue & NSInlinePresentationIntentStronglyEmphasized) != 0;
    if (hasStrongTitle) {
        NSString *strongTitle = TrimmedNotesText([parsed.string substringWithRange:opening]);
        if (strongTitle.length > 1 && [strongTitle hasSuffix:@"."]) strongTitle = [strongTitle substringToIndex:strongTitle.length - 1];
        if (strongTitle.length) {
            title = strongTitle;
            detail = TrimmedNotesText([parsed.string substringFromIndex:NSMaxRange(opening)]);
        }
    }

    NSMutableOrderedSet<NSString *> *settingNames = [NSMutableOrderedSet orderedSet];
    [parsed enumerateAttribute:NSInlinePresentationIntentAttributeName inRange:NSMakeRange(0, parsed.length) options:0
                     usingBlock:^(NSNumber *intent, NSRange range, BOOL *stop) {
        NSUInteger emphasis = NSInlinePresentationIntentEmphasized | NSInlinePresentationIntentStronglyEmphasized;
        if (intent.unsignedIntegerValue & emphasis) {
            NSString *name = hasStrongTitle && NSEqualRanges(range, opening) ? title :
                TrimmedNotesText([parsed.string substringWithRange:range]);
            if (name.length) [settingNames addObject:name];
        }
    }];

    NPReleaseHighlight *highlight = [[NPReleaseHighlight alloc] init];
    highlight.title = title;
    highlight.detail = detail;
    highlight.settingNames = settingNames.array;
    return highlight;
}

static NSString *ReleaseHeading(NSString *line) {
    NSUInteger index = 0;
    while (index < line.length && [line characterAtIndex:index] == '#') index++;
    if (!index || index > 6 || index == line.length ||
        ![NSCharacterSet.whitespaceCharacterSet characterIsMember:[line characterAtIndex:index]]) return nil;
    return TrimmedNotesText([line substringFromIndex:index]);
}

static NSString *NotesSectionTitle(NSString *heading) {
    NSString *title = TrimmedNotesText([heading stringByTrimmingCharactersInSet:[NSCharacterSet characterSetWithCharactersInString:@"#"]]);
    for (NSString *known in @[@"Added", @"Changed", @"Fixed"]) {
        if ([title caseInsensitiveCompare:known] == NSOrderedSame) return known;
    }
    return @"Highlights";
}

static NSString *ReleaseBullet(NSString *line) {
    if (line.length < 3) return nil;
    unichar marker = [line characterAtIndex:0];
    if ((marker != '-' && marker != '*' && marker != '+') ||
        ![NSCharacterSet.whitespaceCharacterSet characterIsMember:[line characterAtIndex:1]]) return nil;
    return TrimmedNotesText([line substringFromIndex:2]);
}

static void AppendNotesSection(NSMutableArray<NPReleaseNotesSection *> *sections, NSString *heading,
                               NSArray<NSMutableString *> *entries, NSAttributedStringMarkdownParsingOptions *options) {
    if (!entries.count) return;
    NSMutableArray<NPReleaseHighlight *> *highlights = [NSMutableArray arrayWithCapacity:entries.count];
    for (NSString *entry in entries) {
        NPReleaseHighlight *highlight = ReleaseHighlight(entry, options);
        if (highlight) [highlights addObject:highlight];
    }
    if (!highlights.count) return;
    NPReleaseNotesSection *section = [[NPReleaseNotesSection alloc] init];
    section.title = NotesSectionTitle(heading);
    section.highlights = highlights;
    [sections addObject:section];
}

@implementation NPReleaseNotes
+ (instancetype)notesFromMarkdown:(NSString *)markdown {
    NSAttributedStringMarkdownParsingOptions *options = [[NSAttributedStringMarkdownParsingOptions alloc] init];
    options.interpretedSyntax = NSAttributedStringMarkdownInterpretedSyntaxInlineOnly;
    NSMutableArray<NPReleaseNotesSection *> *sections = [NSMutableArray array];
    NSMutableArray<NSString *> *summaryLines = [NSMutableArray array];
    NSMutableArray<NSMutableString *> *entries = [NSMutableArray array];
    __block NSString *heading = @"Highlights";
    __block NSMutableString *entry = nil;
    __block BOOL sawBullet = NO;

    [markdown enumerateLinesUsingBlock:^(NSString *sourceLine, BOOL *stop) {
        NSString *line = TrimmedNotesText(sourceLine);
        if (!line.length) {
            entry = nil;
            return;
        }
        NSString *nextHeading = ReleaseHeading(line);
        if (nextHeading) {
            AppendNotesSection(sections, heading, entries, options);
            [entries removeAllObjects];
            heading = nextHeading;
            entry = nil;
            return;
        }
        NSString *bullet = ReleaseBullet(line);
        if (bullet) {
            entry = [bullet mutableCopy];
            [entries addObject:entry];
            sawBullet = YES;
        } else if (entry) {
            [entry appendFormat:@" %@", line];
        } else if (!sawBullet) {
            [summaryLines addObject:line];
        }
    }];
    AppendNotesSection(sections, heading, entries, options);
    NSString *summary = TrimmedNotesText(InlineNotesText([summaryLines componentsJoinedByString:@" "], options).string);
    if (!summary.length && !sections.count) return nil;
    NPReleaseNotes *notes = [[self alloc] init];
    notes.summary = summary.length ? summary : nil;
    notes.sections = sections;
    return notes;
}

+ (instancetype)notesInBundle:(NSBundle *)bundle {
    NSURL *url = [bundle URLForResource:@"ReleaseNotes" withExtension:@"md"];
    if (!url) return nil;
    NSString *markdown = [NSString stringWithContentsOfURL:url encoding:NSUTF8StringEncoding error:nil];
    return markdown ? [self notesFromMarkdown:markdown] : nil;
}
@end
