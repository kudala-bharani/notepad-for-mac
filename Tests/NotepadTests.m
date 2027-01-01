#import <AppKit/AppKit.h>
#import <QuartzCore/CALayer.h>
#import "EditorTypography.h"
#import "FeatureOverview.h"
#import "KanbanBoard.h"
#import "KanbanView.h"
#import "LiveEditor.h"
#import "LiveMarkdown.h"
#import "NoteSearch.h"
#import "NoteSearchPopup.h"
#import "NoteSearchResults.h"
#import "NotepadChrome-Swift.h"
#import "NotepadSettings.h"
#import "LineNumberView.h"
#import "NotepadShortcuts.h"
#import "ReleaseNotes.h"
#import "SessionStore.h"
#import "NoteExport.h"
#import "SuggestedFilename.h"
#import "TabStrip.h"
#import "TaskListEditing.h"
#import "TextCount.h"
#import "Timestamp.h"
#import "WindowCursor.h"

#include <signal.h>
#include <stdio.h>
#include <stdlib.h>
#include <sys/resource.h>

static NSUInteger assertionCount;

static void Expect(BOOL condition, NSString *message) {
    assertionCount++;
    if (condition) return;
    fprintf(stderr, "FAIL: %s\n", message.UTF8String);
    exit(EXIT_FAILURE);
}

@interface NPLiveEditor (CheckboxHitTesting)
- (NPBlockStyle)blockForParagraph:(NSRange)paragraph;
- (NSUInteger)numberForListItemAtPosition:(NSUInteger)position;
- (BOOL)checkboxHitRectContainsPoint:(NSPoint)point;
- (BOOL)toggleTaskAtPoint:(NSPoint)point origin:(NSPoint)origin;
- (NSRect)taskDragHandleForParagraph:(NSRange)paragraph origin:(NSPoint)origin;
- (BOOL)shouldAnimateTaskMoves;
- (NSRect)taskDragBand;
- (NSRect)taskMotionBand;
@end

@interface NPLiveEditor (PasteTests)
- (void)pasteFromPasteboard:(NSPasteboard *)pasteboard;
- (void)copyMarkdownToPasteboard:(NSPasteboard *)pasteboard;
@end

@interface NPSettingsViewController (FontPickerTests)
@property (nonatomic, readonly) NSPopUpButton *fontPopup;
@end

@interface NPSettingsViewController (TabSidebarTests)
@property (nonatomic, readonly) NSPopUpButton *categoryPicker;
@property (nonatomic, readonly) NSTableView *categoryList;
@end

@interface NPNoteSearchResults (ResultTests)
@property (nonatomic, readonly) NSTableView *table;
@end

@interface SearchCursorTestWindow : NPWindow
@end

@implementation SearchCursorTestWindow
- (BOOL)isKeyWindow { return YES; }
@end

@interface NPTabStrip (TabReorderingTests)
- (NSUInteger)insertionIndexAtPoint:(NSPoint)point;
- (NSMenu *)allTabsMenu;
- (void)beginTabDrag:(NSView *)tab atPoint:(NSPoint)point;
- (void)updateTabDragAtPoint:(NSPoint)point;
- (void)finishTabDragAtPoint:(NSPoint)point;
- (BOOL)usesReducedTabMotion;
@end

@interface TabHoverTestWindow : NSWindow
@property (nonatomic) NSPoint testPointer;
@property (nonatomic) BOOL testKeyWindow;
@end

@implementation TabHoverTestWindow
- (BOOL)isKeyWindow { return self.testKeyWindow; }
- (NSPoint)mouseLocationOutsideOfEventStream { return self.testPointer; }
@end

@interface TabWindowDragTestWindow : TabHoverTestWindow
@property (nonatomic, strong) NSEvent *windowDragPress;
@property (nonatomic) BOOL simulatesFullScreen;
@end

@implementation TabWindowDragTestWindow
- (void)performWindowDragWithEvent:(NSEvent *)event { self.windowDragPress = event; }
- (NSWindowStyleMask)styleMask {
    return [super styleMask] | (self.simulatesFullScreen ? NSWindowStyleMaskFullScreen : 0);
}
@end

@interface MotionTestTabStrip : NPTabStrip
@property (nonatomic) BOOL reducedMotion;
@property (nonatomic) NSUInteger tabClicks;
@property (nonatomic, weak) NSMenuItem *lastDuplicateItem;
- (void)duplicateTestTab:(NSMenuItem *)item;
- (void)recordTabClick:(NSButton *)button;
- (void)closeTestTab:(NSButton *)button;
@end

@implementation MotionTestTabStrip
- (BOOL)usesReducedTabMotion { return self.reducedMotion; }
- (void)recordTabClick:(NSButton *)button { self.tabClicks++; }
- (void)duplicateTestTab:(NSMenuItem *)item {
    self.tabClicks++;
    self.lastDuplicateItem = item;
}
- (void)closeTestTab:(NSButton *)button {
    self.tabClicks++;
    [button.superview removeFromSuperview];
}
@end

@interface CheckboxCursorTestEditor : NPLiveEditor
@property (nonatomic) NSUInteger paragraphReads;
@property (nonatomic, strong) NSMutableArray<NSValue *> *capturedArrowRects;
@property (nonatomic) BOOL animatesChecklist;
- (NSArray<NSValue *> *)checkboxCursorRects;
@end

@implementation CheckboxCursorTestEditor
- (BOOL)shouldAnimateTaskMoves { return self.animatesChecklist; }

- (NPBlockStyle)blockForParagraph:(NSRange)paragraph {
    self.paragraphReads++;
    return [super blockForParagraph:paragraph];
}

- (void)addCursorRect:(NSRect)rect cursor:(NSCursor *)cursor {
    if (cursor == NSCursor.arrowCursor) [self.capturedArrowRects addObject:[NSValue valueWithRect:rect]];
    [super addCursorRect:rect cursor:cursor];
}

- (NSArray<NSValue *> *)checkboxCursorRects {
    NSMutableArray<NSValue *> *rects = [NSMutableArray array];
    self.capturedArrowRects = rects;
    [self resetCursorRects];
    self.capturedArrowRects = nil;
    return rects;
}
@end

@interface SpellCheckingTestEditor : NPLiveEditor
@property (nonatomic) NSUInteger spellingChecks;
@property (nonatomic) NSRange checkedRange;
@property (nonatomic) NSTextCheckingTypes checkingTypes;
@end

@implementation SpellCheckingTestEditor
- (void)checkTextInRange:(NSRange)range types:(NSTextCheckingTypes)types
                 options:(NSDictionary<NSTextCheckingOptionKey, id> *)options {
    self.spellingChecks++;
    self.checkedRange = range;
    self.checkingTypes = types;
}
@end

@interface EditorDelegate : NSObject <NSTextViewDelegate>
@property (nonatomic, strong) NSUndoManager *manager;
@end

@implementation EditorDelegate
- (NSUndoManager *)undoManagerForTextView:(NSTextView *)view {
    return self.manager;
}

- (void)textViewDidChangeSelection:(NSNotification *)notification {
    [(NPLiveEditor *)notification.object refreshTypingAttributes];
}
@end

static void Perform(NPLiveEditor *editor, void (^operation)(void)) {
    [editor.tabUndoManager beginUndoGrouping];
    operation();
    [editor.tabUndoManager endUndoGrouping];
}

static void Select(NPLiveEditor *editor, NSUInteger location) {
    [editor setSelectedRange:NSMakeRange(location, 0)];
    [editor refreshTypingAttributes];
}

static NPBlockStyle BlockAt(NSAttributedString *document, NSUInteger position) {
    return [[document attribute:NPBlockStyleAttribute atIndex:position effectiveRange:NULL] unsignedIntegerValue];
}

static NPInlineStyle InlineAt(NSAttributedString *document, NSUInteger position) {
    return [[document attribute:NPInlineStyleAttribute atIndex:position effectiveRange:NULL] unsignedIntegerValue];
}

static NPBlockStyle TrailingBlock(NPLiveEditor *editor) {
    return [[[editor formattingSnapshot] objectForKey:@"trailingBlock"] unsignedIntegerValue];
}

static NSUInteger TrailingLevel(NPLiveEditor *editor) {
    return [[[editor formattingSnapshot] objectForKey:@"trailingListLevel"] unsignedIntegerValue];
}

static void Load(NPLiveEditor *editor, NSString *text, NPBlockStyle block, NSUInteger level) {
    NSMutableAttributedString *document = [[NSMutableAttributedString alloc] initWithString:text];
    if (document.length && block != NPBlockBody) {
        [document addAttribute:NPBlockStyleAttribute value:@(block) range:NSMakeRange(0, document.length)];
    }
    if (document.length && level) {
        [document addAttribute:NPListLevelAttribute value:@(level) range:NSMakeRange(0, document.length)];
    }
    [editor loadDocument:document trailingBlock:block listLevel:level];
    Select(editor, text.length);
    [editor.tabUndoManager removeAllActions];
}

static void Type(NPLiveEditor *editor, NSString *text) {
    [text enumerateSubstringsInRange:NSMakeRange(0, text.length)
                            options:NSStringEnumerationByComposedCharacterSequences
                         usingBlock:^(NSString *character, NSRange range, NSRange enclosingRange, BOOL *stop) {
        Perform(editor, ^{
            [editor insertText:character replacementRange:NSMakeRange(NSNotFound, 0)];
        });
    }];
}

static void TestSpellCheckingLifecycle(void) {
    NSWindow *window = [[NSWindow alloc] initWithContentRect:NSMakeRect(0, 0, 480, 240)
                                                   styleMask:NSWindowStyleMaskTitled
                                                     backing:NSBackingStoreBuffered defer:NO];
    window.releasedWhenClosed = NO;
    SpellCheckingTestEditor *editor = [[SpellCheckingTestEditor alloc] initWithFrame:window.contentView.bounds];
    (void)editor.layoutManager;
    [editor configureSpellChecking:NO];
    [window.contentView addSubview:editor];
    NSString *sample = @"First is definately. Next is recieve.";
    Load(editor, sample, NPBlockBody, 0);
    NSRange selectedWord = [sample rangeOfString:@"definately"];
    [editor setSelectedRange:selectedWord];

    Expect(!editor.continuousSpellCheckingEnabled && editor.spellingChecks == 0,
           @"An existing note stays unchecked while spell checking is off.");
    [editor configureSpellChecking:YES];
    Expect(editor.continuousSpellCheckingEnabled && !editor.automaticSpellingCorrectionEnabled &&
           editor.spellingChecks == 1 && NSEqualRanges(editor.checkedRange, NSMakeRange(0, sample.length)) &&
           editor.checkingTypes == NSTextCheckingTypeSpelling,
           @"Enabling spell checking checks the full existing note for spelling only.");
    Expect([editor.string isEqualToString:sample] && NSEqualRanges(editor.selectedRange, selectedWord),
           @"Enabling spelling leaves the note text and selection as typed.");
    [editor configureSpellChecking:YES];
    Expect(editor.spellingChecks == 1, @"Applying unchanged settings does not recheck the note.");

    [editor removeFromSuperview];
    [editor configureMarkdownEnabled:YES checkboxesEnabled:NO sortCompletedTasks:NO];
    [window.contentView addSubview:editor];
    Expect(editor.spellingChecks == 2 && editor.checkingTypes == NSTextCheckingTypeSpelling &&
           NSEqualRanges(editor.checkedRange, NSMakeRange(0, sample.length)),
           @"Returning to an existing tab checks its spelling with Markdown enabled.");
    [editor setSpellingState:NSSpellingStateSpellingFlag range:selectedWord];
    NSNumber *spellingState = [editor.layoutManager temporaryAttribute:NSSpellingStateAttributeName
                                                     atCharacterIndex:selectedWord.location effectiveRange:NULL];
    Expect(spellingState.integerValue & NSSpellingStateSpellingFlag,
           @"A spelling result marks the word while checking is enabled.");
    [editor configureSpellChecking:NO];
    spellingState = [editor.layoutManager temporaryAttribute:NSSpellingStateAttributeName
                                             atCharacterIndex:selectedWord.location effectiveRange:NULL];
    Expect(!editor.continuousSpellCheckingEnabled && !editor.automaticSpellingCorrectionEnabled &&
           !(spellingState.integerValue & NSSpellingStateSpellingFlag),
           @"Turning spelling off clears the spelling indicators.");
    [editor setSpellingState:NSSpellingStateSpellingFlag range:selectedWord];
    spellingState = [editor.layoutManager temporaryAttribute:NSSpellingStateAttributeName
                                             atCharacterIndex:selectedWord.location effectiveRange:NULL];
    Expect(!(spellingState.integerValue & NSSpellingStateSpellingFlag),
           @"A late spelling result cannot mark a word after checking is disabled.");
    [editor removeFromSuperview];
    [window.contentView addSubview:editor];
    Expect(editor.spellingChecks == 2, @"Reopening a tab skips the check when the preference is off.");
    [window close];
    puts("PASS spell checking lifecycle");
}

static void TestOptionalEditorFeatures(NPLiveEditor *editor) {
    Expect(!editor.markdownEnabled && !editor.checkboxesEnabled, @"New editors start in plain text.");
    Load(editor, @"", NPBlockBody, 0);
    Type(editor, @"# Heading **bold**");
    Perform(editor, ^{ [editor insertNewline:nil]; });
    Type(editor, @"[] Literal");
    Expect([editor.string isEqualToString:@"# Heading **bold**\n[] Literal"],
           @"Typing Markdown and checkbox shortcuts in a fresh editor keeps them literal.");
    Expect(editor.formattingSnapshot.count == 0, @"Plain typing adds no formatting.");

    [editor configureMarkdownEnabled:NO checkboxesEnabled:YES sortCompletedTasks:NO];
    Load(editor, @"", NPBlockBody, 0);
    Type(editor, @"[]First");
    Expect([editor.string isEqualToString:@"First"] && BlockAt(editor.textStorage, 0) == NPBlockTaskUnchecked,
           @"Checkboxes can be used without Markdown.");
    Perform(editor, ^{ [editor insertNewline:nil]; });
    Type(editor, @"Second");
    Select(editor, 0);
    Perform(editor, ^{ [editor toggleTaskAtSelection]; });
    Expect([editor.string isEqualToString:@"First\nSecond"] && BlockAt(editor.textStorage, 0) == NPBlockTaskChecked,
           @"Completing a checkbox in place works with sorting off.");
    NSDictionary *checked = editor.formattingSnapshot;
    NSRange selection = editor.selectedRange;
    [editor configureMarkdownEnabled:NO checkboxesEnabled:NO sortCompletedTasks:YES];
    Expect(![editor hasTaskAtSelection], @"Disabled checkboxes cannot be toggled.");
    Expect([editor.formattingSnapshot isEqual:checked] && NSEqualRanges(editor.selectedRange, selection),
           @"Turning a feature off preserves draft formatting and selection.");
    Expect(![editor.textStorage attribute:NSStrikethroughStyleAttributeName atIndex:0 effectiveRange:NULL],
           @"Disabled checkbox presentation hides the completed-task strikethrough.");
    [editor configureMarkdownEnabled:NO checkboxesEnabled:YES sortCompletedTasks:NO];
    Expect([editor hasTaskAtSelection] &&
           [editor.textStorage attribute:NSStrikethroughStyleAttributeName atIndex:0 effectiveRange:NULL],
           @"Re-enabling checkboxes restores their presentation and interaction.");
    [editor.tabUndoManager undo];
    Expect(BlockAt(editor.textStorage, 0) == NPBlockTaskUnchecked, @"Changing preferences preserves the tab's undo history.");

    [editor configureMarkdownEnabled:YES checkboxesEnabled:NO sortCompletedTasks:NO];
    Load(editor, @"", NPBlockBody, 0);
    Type(editor, @"# ");
    Expect(TrailingBlock(editor) == NPBlockHeading1, @"Markdown can be enabled by itself.");
    Type(editor, @"Heading");
    Perform(editor, ^{ [editor insertNewline:nil]; });
    Type(editor, @"[] Literal");
    Expect([editor.string isEqualToString:@"Heading\n[] Literal"],
           @"Enabling Markdown keeps checkbox shortcuts literal when checkboxes are off.");
    [editor configureMarkdownEnabled:NO checkboxesEnabled:NO sortCompletedTasks:NO];
    NSFont *font = [editor.textStorage attribute:NSFontAttributeName atIndex:0 effectiveRange:NULL];
    Expect(font.pointSize == 14 && BlockAt(editor.textStorage, 0) == NPBlockHeading1,
           @"Disabling Markdown hides heading presentation without changing the saved style.");
    puts("PASS optional editor features");
}

static void PasteText(NPLiveEditor *editor, NSPasteboard *pasteboard, NSString *text) {
    [pasteboard clearContents];
    Expect([pasteboard setString:text forType:NSPasteboardTypeString], @"The private pasteboard contains the test text.");
    Perform(editor, ^{ [editor pasteFromPasteboard:pasteboard]; });
}

static NSURL *LinkAt(NPLiveEditor *editor, NSUInteger position) {
    return [editor.textStorage attribute:NSLinkAttributeName atIndex:position effectiveRange:NULL];
}

static void TestPastedURLs(NPLiveEditor *editor) {
    NSPasteboard *pasteboard = [NSPasteboard pasteboardWithUniqueName];
    NSString *address = @"https://example.com/a%20b?value=one%2Ftwo#part";
    [editor configureMarkdownEnabled:NO checkboxesEnabled:NO sortCompletedTasks:NO];
    Load(editor, @"", NPBlockBody, 0);
    PasteText(editor, pasteboard, address);
    Expect([editor.string isEqualToString:address] && !LinkAt(editor, 0) && editor.formattingSnapshot.count == 0,
           @"A pasted URL starts as literal text with the default setting.");

    [editor configureClickablePastedURLs:YES];
    for (NSString *plain in @[@"A plain note.", @"See https://example.com", @"ftp://example.com/file", @"https:///path"]) {
        Load(editor, @"", NPBlockBody, 0);
        PasteText(editor, pasteboard, plain);
        Expect([editor.string isEqualToString:plain] && editor.formattingSnapshot.count == 0 && !LinkAt(editor, 0),
               @"Ordinary text and unsupported addresses still paste literally.");
    }

    NSString *before = @"Open ADDRESS today";
    Load(editor, before, NPBlockBody, 0);
    NSRange selection = [before rangeOfString:@"ADDRESS"];
    editor.selectedRange = selection;
    NSString *after = [before stringByReplacingCharactersInRange:selection withString:address];
    PasteText(editor, pasteboard, address);
    Expect([editor.string isEqualToString:after] &&
           [LinkAt(editor, selection.location).absoluteString isEqualToString:address],
           @"Replacing selected text pastes the exact URL as a link even with Markdown off.");
    Expect(!LinkAt(editor, selection.location - 1) && !LinkAt(editor, selection.location + address.length),
           @"Only the pasted URL is linked.");
    [editor.tabUndoManager undo];
    Expect([editor.string isEqualToString:before] && !LinkAt(editor, selection.location) && !editor.tabUndoManager.canUndo,
           @"A single undo restores the replaced text and removes the link.");
    [editor.tabUndoManager redo];
    Expect([editor.string isEqualToString:after] && [LinkAt(editor, selection.location).absoluteString isEqualToString:address],
           @"Redo restores both the pasted text and its link.");

    NSDictionary *snapshot = editor.formattingSnapshot;
    NSMutableDictionary *mixedFormatting = [snapshot mutableCopy];
    mixedFormatting[@"inlines"] = @[@[@0, @1, @(NPInlineBold)]];
    Expect(!NPHasMarkdownFormatting(snapshot) && NPHasMarkdownFormatting(mixedFormatting),
           @"Pasted links alone do not mark the note as Markdown.");
    NSRange caret = editor.selectedRange;
    [editor configureClickablePastedURLs:NO];
    Expect([editor.string isEqualToString:after] && !LinkAt(editor, selection.location) &&
           NSEqualRanges(editor.selectedRange, caret) && [editor.formattingSnapshot isEqual:snapshot],
           @"Disabling pasted links hides their presentation and retains the saved link and selection.");
    [editor configureClickablePastedURLs:YES];
    Expect([LinkAt(editor, selection.location).absoluteString isEqualToString:address],
           @"Re-enabling pasted links restores their presentation.");

    NSString *directory = [NSTemporaryDirectory() stringByAppendingPathComponent:NSUUID.UUID.UUIDString];
    NSURL *file = [[NSURL fileURLWithPath:directory isDirectory:YES] URLByAppendingPathComponent:@"session.json"];
    NPSession *session = [[NPSession alloc] init];
    NPNote *note = [[NPNote alloc] init];
    note.text = editor.string;
    note.formatting = snapshot;
    [session.notes addObject:note];
    NSError *error = nil;
    Expect([session writeToURL:file error:&error], [NSString stringWithFormat:@"A draft with a pasted link can be saved (%@).", error]);
    NPNote *saved = [NPSession loadFromURL:file error:&error].notes.firstObject;
    [NSFileManager.defaultManager removeItemAtPath:directory error:NULL];
    Expect(saved != nil && [saved.formatting isEqual:snapshot], @"The draft session preserves pasted link metadata.");
    NPBlockStyle trailing;
    NSAttributedString *restored = NPTextWithFormatting(saved.text, saved.formatting, &trailing);
    [editor loadDocument:restored trailingBlock:trailing listLevel:0];
    Expect([editor.string isEqualToString:after] && [LinkAt(editor, selection.location).absoluteString isEqualToString:address],
           @"A saved draft restores its exact pasted link without Markdown.");

    [editor configureMarkdownEnabled:YES checkboxesEnabled:NO sortCompletedTasks:NO];
    Load(editor, @"", NPBlockBody, 0);
    NSString *http = @"http://example.com:8080/a";
    [pasteboard clearContents];
    Expect([pasteboard setString:http forType:NSPasteboardTypeURL], @"The private pasteboard can contain a URL without plain text.");
    Perform(editor, ^{ [editor pasteFromPasteboard:pasteboard]; });
    Expect([editor.string isEqualToString:http] && [LinkAt(editor, 0).absoluteString isEqualToString:http],
           @"Pasting an HTTP address from the URL-only pasteboard type works with Markdown enabled.");
    Type(editor, @" next");
    Expect(!LinkAt(editor, http.length), @"Text typed after the pasted URL stays outside the link.");
    [editor configureClickablePastedURLs:NO];
    [editor configureMarkdownEnabled:NO checkboxesEnabled:NO sortCompletedTasks:NO];
    [pasteboard releaseGlobally];
    puts("PASS pasted URLs");
}

static void TestHeadingEditing(NPLiveEditor *editor) {
    Load(editor, @"", NPBlockBody, 0);
    Type(editor, @"# ");
    Expect(editor.string.length == 0, @"The heading prefix is consumed immediately.");
    Expect(TrailingBlock(editor) == NPBlockHeading1, @"An empty heading retains its level.");
    Type(editor, @"Title");
    Expect(BlockAt(editor.textStorage, 0) == NPBlockHeading1, @"Typing after the prefix creates a Heading 1.");

    Select(editor, 0);
    Type(editor, @"## ");
    Expect([editor.string isEqualToString:@"Title"], @"Changing an existing heading removes its new prefix.");
    Expect(BlockAt(editor.textStorage, 0) == NPBlockHeading2, @"A new prefix changes an existing heading level.");

    Select(editor, 0);
    Perform(editor, ^{ [editor insertNewline:nil]; });
    Expect([editor.string isEqualToString:@"\nTitle"], @"Return at heading start inserts a blank line above it.");
    Expect(BlockAt(editor.textStorage, 0) == NPBlockBody, @"The blank line above a heading has body style.");
    Expect(BlockAt(editor.textStorage, 1) == NPBlockHeading2, @"The moved heading keeps its style.");
    [editor.tabUndoManager undo];
    Expect([editor.string isEqualToString:@"Title"], @"Undo restores the heading before the inserted blank line.");
    Expect(BlockAt(editor.textStorage, 0) == NPBlockHeading2, @"Undo preserves the original heading style.");

    Select(editor, editor.string.length);
    Perform(editor, ^{ [editor insertNewline:nil]; });
    Type(editor, @"Body");
    Expect([editor.string isEqualToString:@"Title\nBody"], @"Return at heading end begins a new paragraph.");
    Expect(BlockAt(editor.textStorage, 6) == NPBlockBody, @"Text after the heading uses body style.");
    puts("PASS heading editing");
}

static void ToggleStrikethrough(NPLiveEditor *editor) {
    [editor.tabUndoManager beginUndoGrouping];
    [editor toggleInlineStyle:NPInlineStrike];
    [editor.tabUndoManager endUndoGrouping];
}

static void TestInlineFormatting(NPLiveEditor *editor) {
    Load(editor, @"**", NPBlockBody, 0);
    Select(editor, 1);
    Type(editor, @"Bold");
    Expect([editor.string isEqualToString:@"Bold"], @"Typing inside paired stars consumes both markers.");
    Expect((InlineAt(editor.textStorage, 0) & NPInlineBold) != 0, @"Paired stars apply bold styling.");
    Expect((InlineAt(editor.textStorage, 3) & NPInlineBold) != 0, @"Bold styling continues while typing.");
    [editor cancelOperation:nil];
    Type(editor, @" normal");
    Expect(InlineAt(editor.textStorage, 5) == 0, @"Escape exits the paired typing style.");

    Load(editor, @"__", NPBlockBody, 0);
    Select(editor, 1);
    Type(editor, @"Italic");
    Expect([editor.string isEqualToString:@"Italic"], @"Typing inside paired underscores consumes both markers.");
    Expect((InlineAt(editor.textStorage, 5) & NPInlineItalic) != 0, @"Paired underscores keep italic style across typed characters.");

    Load(editor, @"", NPBlockBody, 0);
    Type(editor, @"**bold** and ~~done~~");
    Expect([editor.string isEqualToString:@"bold and done"], @"Completed Markdown emphasis is rendered in place.");
    Expect((InlineAt(editor.textStorage, 0) & NPInlineBold) != 0, @"Completed double stars apply bold styling.");
    Expect((InlineAt(editor.textStorage, 9) & NPInlineStrike) != 0, @"Completed double tildes apply strikethrough.");

    [editor configureMarkdownEnabled:YES checkboxesEnabled:NO sortCompletedTasks:NO];
    for (NSString *source in @[@"**Buy oat milk today**", @"***Buy oat milk today***", @"Buy oat milk today", @"# Buy oat milk today"]) {
        NPBlockStyle trailing;
        NSAttributedString *document = NPDecodeMarkdown(source, &trailing);
        for (NSString *passage in @[@"oat", @"at mil", @"oat milk ", document.string]) {
            [editor loadDocument:document trailingBlock:trailing listLevel:0];
            [editor.tabUndoManager removeAllActions];
            NSRange selection = [editor.string rangeOfString:passage];
            NPInlineStyle original = InlineAt(editor.textStorage, selection.location);
            editor.selectedRange = selection;
            ToggleStrikethrough(editor);
            NSString *struck = NPEncodeMarkdown(editor.textStorage, trailing);
            NSAttributedString *reopened = NPDecodeMarkdown(struck, NULL);
            BOOL kept = [reopened.string isEqualToString:document.string];
            for (NSUInteger index = 0; kept && index < document.length; index++) {
                NPInlineStyle expected = original | (NSLocationInRange(index, selection) ? NPInlineStrike : 0);
                BOOL space = [document.string characterAtIndex:index] == ' ';
                kept = InlineAt(editor.textStorage, index) == expected && (space || InlineAt(reopened, index) == expected);
            }
            Expect(kept && NSEqualRanges(editor.selectedRange, selection),
                   [NSString stringWithFormat:@"Striking “%@” in “%@” keeps the other styles and survives saving as “%@”.", passage, source, struck]);

            [editor.tabUndoManager undo];
            Expect(InlineAt(editor.textStorage, selection.location) == original, @"Undo removes the strikethrough.");
            [editor.tabUndoManager redo];
            Expect(InlineAt(editor.textStorage, selection.location) == (original | NPInlineStrike), @"Redo puts it back.");
            ToggleStrikethrough(editor);
            Expect([NPEncodeMarkdown(editor.textStorage, trailing) isEqualToString:source] &&
                   NSEqualRanges(editor.selectedRange, selection), @"Choosing it again restores the original text.");
        }
    }

    for (NSString *line in @[@"~10 minutes", @"10~ minutes", @"~10~", @"~~10~~ minutes", @"about ~10"]) {
        NSString *note = [line stringByAppendingString:@"\nNext line"];
        NSRange number = [note rangeOfString:@"10"];
        Load(editor, note, NPBlockBody, 0);
        editor.selectedRange = number;
        ToggleStrikethrough(editor);
        for (NSNumber *mode in @[@(NPMarkdownFormatted), @(NPMarkdownLiteralText)]) {
            NSString *saved = NPEncodeMarkdownWithOptions(editor.textStorage, NPBlockBody, 0, mode.unsignedIntegerValue);
            NSAttributedString *reopened = NPDecodeMarkdown(saved, NULL);
            BOOL kept = [reopened.string isEqualToString:note];
            for (NSUInteger index = 0; kept && index < note.length; index++) {
                kept = BlockAt(reopened, index) == NPBlockBody &&
                       InlineAt(reopened, index) == (NSLocationInRange(index, number) ? NPInlineStrike : 0);
            }
            Expect(kept, [NSString stringWithFormat:@"Striking “10” in “%@” survives saving as “%@”.", line, saved]);
        }
    }
    NSAttributedString *bold = NPDecodeMarkdown(@"\\***bold**", NULL);
    Expect([bold.string isEqualToString:@"*bold"] && InlineAt(bold, 0) == 0 && InlineAt(bold, 1) == NPInlineBold,
           @"An escaped marker can touch the style after it.");

    [editor configureMarkdownEnabled:NO checkboxesEnabled:NO sortCompletedTasks:NO];
    Load(editor, @"Plain", NPBlockBody, 0);
    editor.selectedRange = NSMakeRange(0, 5);
    [editor toggleInlineStyle:NPInlineStrike];
    Expect(!InlineAt(editor.textStorage, 0) && !editor.tabUndoManager.canUndo, @"Strikethrough needs Markdown formatting.");
    [editor configureMarkdownEnabled:YES checkboxesEnabled:YES sortCompletedTasks:NO];
    puts("PASS inline formatting");
}

static void TestNumberedListShortcuts(NPLiveEditor *editor) {
    for (NSString *marker in @[@"1.", @"1)"]) {
        Load(editor, @"", NPBlockBody, 0);
        Type(editor, marker);
        Type(editor, @" ");
        Expect(!editor.string.length && TrailingBlock(editor) == NPBlockNumbered,
               @"Space after either numbered marker starts a list.");
        [editor.tabUndoManager undo];
        Expect([editor.string isEqualToString:marker] && BlockAt(editor.textStorage, 0) == NPBlockBody,
               @"Undo restores the typed marker in a normal paragraph.");
        [editor.tabUndoManager redo];
        Type(editor, @"Buy milk");
        Perform(editor, ^{ [editor insertNewline:nil]; });
        Expect(BlockAt(editor.textStorage, 0) == NPBlockNumbered && TrailingBlock(editor) == NPBlockNumbered,
               @"Return continues the numbered list after Redo.");
        Perform(editor, ^{ [editor insertNewline:nil]; });
        Expect(TrailingBlock(editor) == NPBlockBody, @"Return on the empty item ends the list.");
    }

    Load(editor, @"See ", NPBlockBody, 0);
    Type(editor, @"1) ");
    Expect([editor.string isEqualToString:@"See 1) "], @"A marker mid-sentence stays literal.");
    Load(editor, @"", NPBlockCode, 0);
    Type(editor, @"1) ");
    Expect([editor.string isEqualToString:@"1) "] && BlockAt(editor.textStorage, 0) == NPBlockCode,
           @"A marker in a code block stays literal.");
    [editor configureMarkdownEnabled:NO checkboxesEnabled:YES sortCompletedTasks:YES];
    Load(editor, @"", NPBlockBody, 0);
    Type(editor, @"1) ");
    Expect([editor.string isEqualToString:@"1) "], @"Checkboxes alone do not enable numbered lists.");
    [editor configureMarkdownEnabled:YES checkboxesEnabled:YES sortCompletedTasks:YES];
    puts("PASS numbered list shortcuts");
}

static void TestListNesting(NPLiveEditor *editor) {
    Load(editor, @"Parent", NPBlockNumbered, 0);
    Perform(editor, ^{ [editor insertNewline:nil]; });
    Expect([editor.string isEqualToString:@"Parent\n"], @"Return continues a numbered list.");
    Perform(editor, ^{ [editor insertTab:nil]; });
    Expect(TrailingLevel(editor) == 1, @"Tab nests a newly created list item.");
    Type(editor, @"Child");
    Expect(NPListLevelAt(editor.textStorage, 7) == 1, @"Typing keeps the child's list level.");
    Perform(editor, ^{ [editor insertNewline:nil]; });
    Expect(TrailingBlock(editor) == NPBlockNumbered && TrailingLevel(editor) == 1,
           @"Return continues the current nested level.");
    Perform(editor, ^{ [editor insertBacktab:nil]; });
    Expect(TrailingLevel(editor) == 0, @"Shift-Tab returns to the parent list level.");
    Perform(editor, ^{ [editor insertTab:nil]; });
    Perform(editor, ^{ [editor insertNewline:nil]; });
    Expect(TrailingLevel(editor) == 0 && TrailingBlock(editor) == NPBlockNumbered,
           @"Return on an empty nested item outdents before exiting.");
    Perform(editor, ^{ [editor insertNewline:nil]; });
    Expect(TrailingBlock(editor) == NPBlockBody, @"Return on an empty top-level item ends the list.");

    NSRange child = [editor.string rangeOfString:@"Child"];
    Select(editor, child.location);
    Perform(editor, ^{ [editor insertBacktab:nil]; });
    Expect(NPListLevelAt(editor.textStorage, child.location) == 0, @"A populated child can be outdented at its start.");
    [editor.tabUndoManager undo];
    Expect(NPListLevelAt(editor.textStorage, child.location) == 1, @"Undo restores list depth.");

    Load(editor, @"Parent\n   ", NPBlockNumbered, 1);
    Perform(editor, ^{ [editor insertNewline:nil]; });
    Expect(NPListLevelAt(editor.textStorage, 7) == 0, @"Whitespace-only nested items outdent on Return.");
    puts("PASS nested lists");
}

static void TestDeleteEntireChecklist(NPLiveEditor *editor) {
    [editor configureMarkdownEnabled:YES checkboxesEnabled:YES sortCompletedTasks:YES];
    NPBlockStyle trailing;
    NSUInteger level;
    NSAttributedString *document = NPDecodeMarkdownWithListLevel(@"# Heading\n- [ ] ", &trailing, &level);
    Expect(trailing == NPBlockTaskUnchecked, @"The fixture ends with an empty checkbox style.");
    for (NSNumber *forward in @[@NO, @YES]) {
        [editor loadDocument:document trailingBlock:trailing listLevel:level];
        [editor.tabUndoManager removeAllActions];
        editor.selectedRange = NSMakeRange(0, editor.string.length);
        Perform(editor, ^{
            if (forward.boolValue) [editor deleteForward:nil];
            else [editor deleteBackward:nil];
        });
        Expect(editor.string.length == 0, @"Deleting the whole selection makes the document empty.");
        [editor.tabUndoManager undo];
        Expect([editor.string isEqualToString:document.string] && BlockAt(editor.textStorage, 0) == NPBlockHeading1,
               @"Undo restores the document and its heading format.");
        [editor.tabUndoManager redo];
        Perform(editor, ^{ [editor insertText:@"Draft" replacementRange:editor.selectedRange]; });
        Expect([editor.string isEqualToString:@"Draft"] && BlockAt(editor.textStorage, 0) == NPBlockBody,
               @"Writing after clearing a document starts a plain paragraph.");
    }
    puts("PASS delete entire checklist");
}

static void TestCheckboxes(NPLiveEditor *editor) {
    Load(editor, @"", NPBlockBody, 0);
    Type(editor, @"[]");
    Expect(TrailingBlock(editor) == NPBlockTaskUnchecked && editor.string.length == 0,
           @"The empty bracket shortcut creates a checkbox.");

    Load(editor, @"First\nSecond\nThird", NPBlockTaskUnchecked, 0);
    Select(editor, 0);
    Perform(editor, ^{ [editor toggleTaskAtSelection]; });
    Expect([editor.string isEqualToString:@"Second\nThird\nFirst"], @"Completing a task moves it below open tasks.");
    NSUInteger first = [editor.string rangeOfString:@"First"].location;
    Expect(BlockAt(editor.textStorage, first) == NPBlockTaskChecked, @"The moved task remains checked.");
    Expect([[editor.textStorage attribute:NSStrikethroughStyleAttributeName atIndex:first effectiveRange:NULL] integerValue] != 0,
           @"Completed task text is struck through.");
    [editor.tabUndoManager undo];
    Expect([editor.string isEqualToString:@"First\nSecond\nThird"], @"Undo restores task order.");
    Expect(BlockAt(editor.textStorage, 0) == NPBlockTaskUnchecked, @"Undo restores checkbox state.");
    [editor.tabUndoManager redo];
    Expect([editor.string isEqualToString:@"Second\nThird\nFirst"], @"Redo restores completion sorting.");
    first = [editor.string rangeOfString:@"First"].location;
    Select(editor, first);
    Perform(editor, ^{ [editor toggleTaskAtSelection]; });
    Expect(BlockAt(editor.textStorage, first) == NPBlockTaskUnchecked, @"A completed task can be unchecked.");
    Expect([[editor.textStorage attribute:NSStrikethroughStyleAttributeName atIndex:first effectiveRange:NULL] integerValue] == 0,
           @"Unchecking removes automatic strikethrough.");
    puts("PASS checkboxes and undo");
}

static NSEvent *EditorPointerEvent(NPLiveEditor *editor, NSEventType type, NSPoint point) {
    return [NSEvent mouseEventWithType:type location:[editor convertPoint:point toView:nil] modifierFlags:0
                            timestamp:0 windowNumber:editor.window.windowNumber context:nil
                          eventNumber:0 clickCount:type == NSEventTypeLeftMouseDown ? 1 : 0 pressure:0];
}

@interface CursorOverlayTestView : NSView <NPArrowCursorRegion>
@end

@implementation CursorOverlayTestView
@end

static void TestCheckboxCursors(CheckboxCursorTestEditor *editor) {
    [editor configureMarkdownEnabled:NO checkboxesEnabled:YES sortCompletedTasks:NO];
    Load(editor, @"Buy milk", NPBlockTaskUnchecked, 0);
    [editor.layoutManager ensureLayoutForTextContainer:editor.textContainer];
    NSArray<NSValue *> *rects = [editor checkboxCursorRects];
    Expect(rects.count == 1, @"An enabled checkbox exposes one clickable area.");
    NSRect box = rects.firstObject.rectValue;
    Expect(NSWidth(box) > 0 && NSHeight(box) > 0, @"The checkbox hit area has a usable size.");
    Expect([editor checkboxHitRectContainsPoint:NSMakePoint(NSMidX(box), NSMidY(box))],
           @"The center of an unchecked box is treated as the checkbox.");
    Expect(![editor checkboxHitRectContainsPoint:NSMakePoint(NSMaxX(box) + 24, NSMidY(box))],
           @"Text to the right of a checkbox keeps the text insertion cursor.");

    NSCursor *originalCursor = NSCursor.currentCursor;
    NSPoint unchecked = NSMakePoint(NSMidX(box), NSMidY(box));
    NSView *content = editor.window.contentView;
    CursorOverlayTestView *overlay = [[CursorOverlayTestView alloc]
        initWithFrame:[editor convertRect:NSInsetRect(box, -2, -2) toView:content]];
    [content addSubview:overlay positioned:NSWindowAbove relativeTo:nil];
    NSEvent *coveredMouseMove = EditorPointerEvent(editor, NSEventTypeMouseMoved, unchecked);
    Expect(NPWindowPointUsesArrowCursor(editor.window, coveredMouseMove.locationInWindow),
           @"A foreground control owns the cursor above the editor.");
    [NSCursor.crosshairCursor set];
    [editor cursorUpdate:coveredMouseMove];
    [editor mouseMoved:coveredMouseMove];
    Expect(NSCursor.currentCursor == NSCursor.crosshairCursor, @"Late editor cursor events leave the foreground cursor alone.");
    [overlay removeFromSuperview];

    [NSCursor.IBeamCursor set];
    [editor mouseMoved:EditorPointerEvent(editor, NSEventTypeMouseMoved, unchecked)];
    Expect(NSCursor.currentCursor == NSCursor.arrowCursor, @"Moving over an unchecked box sets the arrow cursor.");
    [editor mouseMoved:EditorPointerEvent(editor, NSEventTypeMouseMoved, NSMakePoint(NSMaxX(box) + 24, NSMidY(box)))];
    Expect(NSCursor.currentCursor == NSCursor.IBeamCursor, @"Moving from a checkbox to its text restores the insertion cursor.");
    Perform(editor, ^{ [editor mouseDown:EditorPointerEvent(editor, NSEventTypeLeftMouseDown, unchecked)]; });
    Expect(BlockAt(editor.textStorage, 0) == NPBlockTaskChecked, @"Clicking the hovered checkbox checks it.");
    [editor.layoutManager ensureLayoutForTextContainer:editor.textContainer];
    rects = [editor checkboxCursorRects];
    Expect(rects.count == 1, @"A checked checkbox still exposes a clickable area.");
    box = rects.firstObject.rectValue;
    Expect([editor checkboxHitRectContainsPoint:NSMakePoint(NSMidX(box), NSMidY(box))],
           @"The center of a checked box is treated as the checkbox.");
    [NSCursor.IBeamCursor set];
    [editor mouseMoved:EditorPointerEvent(editor, NSEventTypeMouseMoved, NSMakePoint(NSMidX(box), NSMidY(box)))];
    Expect(NSCursor.currentCursor == NSCursor.arrowCursor, @"Moving over a checked box sets the arrow cursor.");
    [editor mouseMoved:EditorPointerEvent(editor, NSEventTypeMouseMoved, NSMakePoint(NSMaxX(box) + 24, NSMidY(box)))];
    Expect(NSCursor.currentCursor == NSCursor.IBeamCursor, @"Leaving a checked box restores the insertion cursor.");

    CGFloat boxWidth = NSWidth(box);
    [editor configureTextSize:22 fontName:@""];
    rects = [editor checkboxCursorRects];
    Expect(rects.count == 1 && NSWidth(rects.firstObject.rectValue) > boxWidth,
           @"Cursor rectangles follow checkbox size changes.");
    box = rects.firstObject.rectValue;
    [NSCursor.IBeamCursor set];
    [editor mouseMoved:EditorPointerEvent(editor, NSEventTypeMouseMoved, NSMakePoint(NSMidX(box), NSMidY(box)))];
    Expect(NSCursor.currentCursor == NSCursor.arrowCursor, @"Mouse motion follows checkbox size changes.");
    [editor configureTextSize:14 fontName:@""];

    Load(editor, @"Buy milk\n", NPBlockTaskUnchecked, 0);
    rects = [editor checkboxCursorRects];
    Expect(rects.count == 2, @"An empty trailing checkbox has a cursor rectangle.");
    NSRect trailingBox = rects.lastObject.rectValue;
    NSPoint trailingPoint = NSMakePoint(NSMidX(trailingBox), NSMidY(trailingBox));
    Expect([editor checkboxHitRectContainsPoint:trailingPoint], @"Hover finds the trailing checkbox.");
    Perform(editor, ^{ [editor mouseDown:EditorPointerEvent(editor, NSEventTypeLeftMouseDown, trailingPoint)]; });
    Expect(TrailingBlock(editor) == NPBlockTaskChecked, @"Clicking the trailing box toggles it.");

    NSMutableString *note = [NSMutableString string];
    for (NSUInteger i = 0; i < 1000; i++) [note appendString:@"A line of plain text\n"];
    Load(editor, note, NPBlockBody, 0);
    Select(editor, 0);
    NSPoint textPoint = NSMakePoint(80, 10);
    editor.paragraphReads = 0;
    Expect(![editor checkboxHitRectContainsPoint:textPoint] && editor.paragraphReads <= 1,
           @"Hovering ordinary text checks at most one paragraph.");
    editor.paragraphReads = 0;
    Expect(![editor toggleTaskAtPoint:textPoint origin:editor.textContainerOrigin] && editor.paragraphReads <= 1,
           @"Clicking ordinary text checks at most one paragraph.");
    editor.paragraphReads = 0;
    Expect([editor checkboxCursorRects].count == 0 && editor.paragraphReads < 100,
           @"Resetting checkbox cursors only inspects visible paragraphs.");

    [editor configureMarkdownEnabled:NO checkboxesEnabled:NO sortCompletedTasks:NO];
    Load(editor, @"Buy milk", NPBlockTaskUnchecked, 0);
    Expect([editor checkboxCursorRects].count == 0, @"Disabled checkboxes do not expose a cursor rectangle.");
    [originalCursor set];
    puts("PASS checkbox cursors");
}

static void TestScrolledCheckboxCursor(void) {
    NSWindow *window = [[NSWindow alloc] initWithContentRect:NSMakeRect(0, 0, 640, 300)
                                                   styleMask:NSWindowStyleMaskTitled | NSWindowStyleMaskResizable
                                                     backing:NSBackingStoreBuffered defer:NO];
    window.releasedWhenClosed = NO;
    NSScrollView *scroll = [[NSScrollView alloc] initWithFrame:window.contentView.bounds];
    scroll.autoresizingMask = NSViewWidthSizable | NSViewHeightSizable;
    [window.contentView addSubview:scroll];
    CheckboxCursorTestEditor *editor = [[CheckboxCursorTestEditor alloc] initWithFrame:NSMakeRect(0, 0, 640, 1200)];
    (void)editor.layoutManager;
    editor.autoresizingMask = NSViewWidthSizable;
    editor.textContainer.widthTracksTextView = YES;
    editor.textContainerInset = NSMakeSize(17, 14);
    scroll.documentView = editor;
    [editor configureMarkdownEnabled:NO checkboxesEnabled:YES sortCompletedTasks:NO];

    NSString *paragraph = @"A line of text\n";
    NSString *leading = [@"" stringByPaddingToLength:40 * paragraph.length withString:paragraph startingAtIndex:0];
    NSString *task = @"Buy milk";
    NSMutableAttributedString *note = [[NSMutableAttributedString alloc] initWithString:[leading stringByAppendingString:task]];
    [note addAttribute:NPBlockStyleAttribute value:@(NPBlockTaskUnchecked) range:NSMakeRange(leading.length, task.length)];
    [editor loadDocument:note trailingBlock:NPBlockTaskUnchecked listLevel:0];
    [editor.layoutManager ensureLayoutForTextContainer:editor.textContainer];
    Expect([editor checkboxCursorRects].count == 0, @"An offscreen checkbox has no cursor rectangle.");

    [window setContentSize:NSMakeSize(420, 240)];
    NSUInteger glyph = [editor.layoutManager glyphIndexForCharacterAtIndex:leading.length];
    NSRect line = [editor.layoutManager lineFragmentRectForGlyphAtIndex:glyph effectiveRange:NULL];
    [scroll.contentView scrollToPoint:NSMakePoint(0, NSMinY(line))];
    [scroll reflectScrolledClipView:scroll.contentView];
    NSArray<NSValue *> *rects = [editor checkboxCursorRects];
    Expect(rects.count == 1, @"Scrolling a resized editor exposes the checkbox cursor rectangle.");
    NSRect box = rects.firstObject.rectValue;
    NSPoint point = NSMakePoint(NSMidX(box), NSMidY(box));
    NSCursor *originalCursor = NSCursor.currentCursor;
    [NSCursor.IBeamCursor set];
    [editor mouseMoved:EditorPointerEvent(editor, NSEventTypeMouseMoved, point)];
    Expect(NSCursor.currentCursor == NSCursor.arrowCursor, @"Hovering a checkbox after scroll and resize sets the arrow cursor.");
    Expect([editor checkboxHitRectContainsPoint:point], @"The visible box is clickable after scroll and resize.");
    [editor mouseDown:EditorPointerEvent(editor, NSEventTypeLeftMouseDown, point)];
    Expect(BlockAt(editor.textStorage, leading.length) == NPBlockTaskChecked, @"Clicking the scrolled checkbox checks it.");
    [originalCursor set];
    [window close];
}

static void TestNewCheckboxSorting(NPLiveEditor *editor) {
    NSString *source = @"- [ ] Open\n- [x] Done";
    NPBlockStyle trailing;
    NSUInteger level;
    NSAttributedString *checklist = NPDecodeMarkdownWithListLevel(source, &trailing, &level);
    [editor loadDocument:checklist trailingBlock:trailing listLevel:level];
    Select(editor, editor.string.length);
    [editor.tabUndoManager removeAllActions];
    NSRange originalSelection = editor.selectedRange;
    NSDictionary *originalFormatting = editor.formattingSnapshot;

    Perform(editor, ^{ [editor insertNewline:nil]; });
    Expect([editor.string isEqualToString:@"Open\n\nDone"], @"Return after a completed item puts the new checkbox above it.");
    Expect(NSEqualRanges(editor.selectedRange, NSMakeRange(5, 0)) &&
           BlockAt(editor.textStorage, 5) == NPBlockTaskUnchecked &&
           BlockAt(editor.textStorage, 6) == NPBlockTaskChecked, @"The caret follows the new unchecked item.");
    [editor.tabUndoManager undo];
    Expect([editor.string isEqualToString:checklist.string] &&
           [editor.formattingSnapshot isEqual:originalFormatting] &&
           NSEqualRanges(editor.selectedRange, originalSelection), @"One Undo restores the list, formatting, and caret.");
    [editor.tabUndoManager redo];
    Expect([editor.string isEqualToString:@"Open\n\nDone"] &&
           NSEqualRanges(editor.selectedRange, NSMakeRange(5, 0)), @"One Redo restores the new checkbox and caret.");
    Type(editor, @"New");
    Expect([editor.string isEqualToString:@"Open\nNew\nDone"], @"Typing continues in the moved checkbox.");

    for (NSString *lineEnding in @[@"\r", @"\r\n"]) {
        source = [@[@"- [ ] Open", @"- [x] Done"] componentsJoinedByString:lineEnding];
        checklist = NPDecodeMarkdownWithListLevel(source, &trailing, &level);
        [editor loadDocument:checklist trailingBlock:trailing listLevel:level];
        Select(editor, editor.string.length);
        Perform(editor, ^{ [editor insertNewline:nil]; });
        NSString *expected = [@[@"Open", @"", @"Done"] componentsJoinedByString:lineEnding];
        Expect([editor.string isEqualToString:expected] &&
               NSEqualRanges(editor.selectedRange, NSMakeRange(4 + lineEnding.length, 0)) &&
               BlockAt(editor.textStorage, editor.selectedRange.location) == NPBlockTaskUnchecked,
               @"A sorted insertion keeps the existing line ending and a separate unchecked paragraph.");
    }

    source = @"- [ ] First\n- [x] \n    - [ ] Child\r- [x] Done\r- [ ] Open";
    checklist = NPDecodeMarkdownWithListLevel(source, &trailing, &level);
    [editor loadDocument:checklist trailingBlock:trailing listLevel:level];
    Select(editor, NSMaxRange([editor.string rangeOfString:@"Done"]));
    Perform(editor, ^{ [editor insertNewline:nil]; });
    Expect([editor.string isEqualToString:@"First\nOpen\r\r\n\nChild\rDone"] &&
           BlockAt(editor.textStorage, 11) == NPBlockTaskUnchecked &&
           BlockAt(editor.textStorage, 13) == NPBlockTaskChecked &&
           NPListLevelAt(editor.textStorage, 14) == 1, @"Mixed line endings keep the new checkbox separate from an empty parent.");

    source = @"Notes\r- [x] First\n- [x] Second\r\nAfter\n- [x] Other list";
    checklist = NPDecodeMarkdownWithListLevel(source, &trailing, &level);
    [editor loadDocument:checklist trailingBlock:trailing listLevel:level];
    Select(editor, NSMaxRange([editor.string rangeOfString:@"First"]));
    [editor.tabUndoManager removeAllActions];
    originalSelection = editor.selectedRange;

    Perform(editor, ^{ [editor insertNewline:nil]; });
    NSString *boundaryExpected = @"Notes\r- [ ] \r\n- [x] First\n- [x] Second\r\nAfter\n- [x] Other list";
    Expect([NPEncodeMarkdownWithListLevel(editor.textStorage, TrailingBlock(editor), TrailingLevel(editor))
           isEqualToString:boundaryExpected], @"A sorted insertion after a bare CR keeps the new item and the surrounding text.");
    Expect(NSEqualRanges(editor.selectedRange, NSMakeRange(6, 0)) &&
           BlockAt(editor.textStorage, editor.selectedRange.location) == NPBlockTaskUnchecked,
           @"The caret starts the new checkbox at the mixed line ending boundary.");
    [editor.tabUndoManager undo];
    Expect([NPEncodeMarkdownWithListLevel(editor.textStorage, TrailingBlock(editor), TrailingLevel(editor))
           isEqualToString:source] && NSEqualRanges(editor.selectedRange, originalSelection),
           @"Undo restores the surrounding line endings and the original caret.");

    source = @"- [x] Parent\n    - [x] Subtask\n        - [ ] Child\n\n- [x] Other list";
    checklist = NPDecodeMarkdownWithListLevel(source, &trailing, &level);
    [editor loadDocument:checklist trailingBlock:trailing listLevel:level];
    Select(editor, NSMaxRange([editor.string rangeOfString:@"Subtask"]));
    Perform(editor, ^{ [editor insertNewline:nil]; });
    NSString *expected = @"- [x] Parent\n    - [ ] \n    - [x] Subtask\n        - [ ] Child\n\n- [x] Other list";
    NSString *encoded = NPEncodeMarkdownWithListLevel(editor.textStorage, TrailingBlock(editor), TrailingLevel(editor));
    Expect([encoded isEqualToString:expected], @"A new checkbox keeps its level, leaves children with their parent, and stays in its own list.");
    Expect(NSEqualRanges(editor.selectedRange, NSMakeRange(7, 0)), @"The caret follows an inserted nested checkbox.");

    [editor configureMarkdownEnabled:YES checkboxesEnabled:YES sortCompletedTasks:NO];
    [editor loadDocument:checklist trailingBlock:trailing listLevel:level];
    Select(editor, editor.string.length);
    Perform(editor, ^{ [editor insertNewline:nil]; });
    Expect([editor.string isEqualToString:[checklist.string stringByAppendingString:@"\n"]] &&
           TrailingBlock(editor) == NPBlockTaskUnchecked, @"With sorting off, Return puts the new checkbox at the insertion point.");
    [editor configureMarkdownEnabled:YES checkboxesEnabled:YES sortCompletedTasks:YES];
    puts("PASS new checkbox sorting");
}

static void TestChecklistMoves(void) {
    NSString *source = @"Intro\n- [ ] **Alpha**\n    - [x] Child\n        - [ ] Grandchild\n"
                        "- [ ] Bravo\n    - [ ] Other child\n- [x] Done\n\n- [ ] Elsewhere";
    NPBlockStyle trailing;
    NSUInteger level;
    NSAttributedString *document = NPDecodeMarkdownWithListLevel(source, &trailing, &level);
    NSUInteger alpha = [document.string rangeOfString:@"Alpha"].location;
    NSUInteger bravo = [document.string rangeOfString:@"Bravo"].location;
    NSUInteger child = [document.string rangeOfString:@"Child"].location;
    NSUInteger otherChild = [document.string rangeOfString:@"Other child"].location;
    NSUInteger done = [document.string rangeOfString:@"Done"].location;
    NSUInteger elsewhere = [document.string rangeOfString:@"Elsewhere"].location;
    NSRange selection = NSMakeRange(child + 2, 3);
    NSRange replacementRange, newSelection;
    NPBlockStyle newTrailing;
    NSUInteger newLevel, insertion;
    NSAttributedString *replacement = NPTaskListByMoving(document, trailing, level, selection, alpha, bravo, YES, YES,
        &replacementRange, &newSelection, &newTrailing, &newLevel, &insertion);
    Expect(replacement != nil && insertion == done,
           @"Moving after a sibling points to the boundary after its entire subtree.");
    NSMutableAttributedString *moved = [document mutableCopy];
    [moved replaceCharactersInRange:replacementRange withAttributedString:replacement];
    NSString *expected = @"Intro\n- [ ] Bravo\n    - [ ] Other child\n- [ ] **Alpha**\n    - [x] Child\n"
                          "        - [ ] Grandchild\n- [x] Done\n\n- [ ] Elsewhere";
    Expect([NPEncodeMarkdownWithListLevel(moved, newTrailing, newLevel) isEqualToString:expected],
           @"Reordering keeps the whole subtree, inline formatting, checkbox states, and surrounding text.");
    NSUInteger movedChild = [moved.string rangeOfString:@"Child"].location;
    Expect(NSEqualRanges(newSelection, NSMakeRange(movedChild + 2, 3)),
           @"The selection follows the moved child.");

    Expect(!NPTaskListByMoving(document, trailing, level, selection, alpha, bravo, NO, YES,
                               &replacementRange, &newSelection, &newTrailing, &newLevel, NULL) &&
           !NPTaskListByMoving(document, trailing, level, selection, alpha, child, YES, YES,
                               &replacementRange, &newSelection, &newTrailing, &newLevel, NULL) &&
           !NPTaskListByMoving(document, trailing, level, selection, child, otherChild, NO, YES,
                               &replacementRange, &newSelection, &newTrailing, &newLevel, NULL) &&
           !NPTaskListByMoving(document, trailing, level, selection, alpha, elsewhere, YES, YES,
                               &replacementRange, &newSelection, &newTrailing, &newLevel, NULL),
           @"Dragging to the current slot, a child, another parent, or a separate list leaves the document intact.");
    Expect(!NPTaskListByMoving(document, trailing, level, selection, alpha, done, YES, YES,
                               &replacementRange, &newSelection, &newTrailing, &newLevel, &insertion) &&
           insertion == NSNotFound,
           @"Sorted checklists reject drag destinations in the opposite completion group.");
    replacement = NPTaskListByMoving(document, trailing, level, selection, done, alpha, NO, NO,
        &replacementRange, &newSelection, &newTrailing, &newLevel, &insertion);
    Expect(replacement != nil && insertion == alpha && [replacement.string hasPrefix:@"Done\nAlpha"] &&
           BlockAt(replacement, 0) == NPBlockTaskChecked,
           @"An upward drag can cross completion states when sorting is off and keeps the item's checked state.");

    source = @"- [x] Done one\n- [ ] Open one\n- [ ] Open two\n- [x] Done two\n- [ ] Open three";
    document = NPDecodeMarkdownWithListLevel(source, &trailing, &level);
    NSUInteger openTwo = [document.string rangeOfString:@"Open two"].location;
    NSUInteger openThree = [document.string rangeOfString:@"Open three"].location;
    replacement = NPTaskListByMoving(document, trailing, level, NSMakeRange(0, 0), openThree, openTwo, NO, YES,
        &replacementRange, &newSelection, &newTrailing, &newLevel, NULL);
    expected = @"- [ ] Open one\n- [ ] Open three\n- [ ] Open two\n- [x] Done one\n- [x] Done two";
    Expect(replacement != nil && [NPEncodeMarkdownWithListLevel(replacement, newTrailing, newLevel) isEqualToString:expected],
           @"Dragging within an unsorted group brings unfinished items above completed items and preserves the other group's order.");

    source = @"Intro\r- [ ] Top\n- [ ] \n    - [ ] Child\r\n- [x] Done";
    document = NPDecodeMarkdownWithListLevel(source, &trailing, &level);
    NSUInteger top = [document.string rangeOfString:@"Top"].location;
    NSUInteger emptyParent = top + [@"Top\n" length];
    replacement = NPTaskListByMoving(document, trailing, level, NSMakeRange(emptyParent, 0), emptyParent, top, NO, YES,
        &replacementRange, &newSelection, &newTrailing, &newLevel, NULL);
    Expect(replacement != nil, @"An empty task can move together with its child.");
    moved = [document mutableCopy];
    [moved replaceCharactersInRange:replacementRange withAttributedString:replacement];
    expected = @"Intro\r- [ ] \r\n    - [ ] Child\n- [ ] Top\r\n- [x] Done";
    Expect([NPEncodeMarkdownWithListLevel(moved, newTrailing, newLevel) isEqualToString:expected] &&
           NSEqualRanges(newSelection, NSMakeRange([@"Intro\r" length], 0)),
           @"Moving an empty parent after a bare CR preserves its paragraph and maps its caret.");
    puts("PASS checklist moves");
}

static void TestChecklistDragInteraction(CheckboxCursorTestEditor *editor) {
    NSString *source = @"- [ ] **Alpha**\n    - [x] Child\n- [ ] Bravo\n- [x] Done";
    NPBlockStyle trailing;
    NSUInteger level;
    NSAttributedString *document = NPDecodeMarkdownWithListLevel(source, &trailing, &level);
    [editor configureMarkdownEnabled:YES checkboxesEnabled:YES sortCompletedTasks:YES];
    [editor configureChecklistReordering:YES];
    editor.animatesChecklist = YES;
    [editor loadDocument:document trailingBlock:trailing listLevel:level];
    [editor.tabUndoManager removeAllActions];
    NSUInteger child = [editor.string rangeOfString:@"Child"].location;
    NSRange selection = NSMakeRange(child, 3);
    [editor setSelectedRange:selection];
    [editor.layoutManager ensureLayoutForTextContainer:editor.textContainer];
    NSPoint origin = editor.textContainerOrigin;
    NSRange alpha = [editor.string paragraphRangeForRange:[editor.string rangeOfString:@"Alpha"]];
    NSRange bravo = [editor.string paragraphRangeForRange:[editor.string rangeOfString:@"Bravo"]];
    NSRect alphaHandle = [editor taskDragHandleForParagraph:alpha origin:origin];
    NSRect bravoHandle = [editor taskDragHandleForParagraph:bravo origin:origin];
    Expect(!NSIsEmptyRect(alphaHandle) && !NSIsEmptyRect(bravoHandle), @"Both checklist drag handles are available.");
    NSPoint pickup = NSMakePoint(NSMidX(alphaHandle), NSMidY(alphaHandle));
    NSPoint drop = NSMakePoint(NSMidX(bravoHandle), NSMaxY(bravoHandle) - 3);
    NSPoint outside = NSMakePoint(NSMaxX(editor.visibleRect) + 30, drop.y);
    [editor mouseDown:EditorPointerEvent(editor, NSEventTypeLeftMouseDown, pickup)];
    [editor mouseDragged:EditorPointerEvent(editor, NSEventTypeLeftMouseDragged, drop)];
    Expect(!NSIsEmptyRect([editor taskDragBand]) && [editor.string isEqualToString:document.string] &&
           NSEqualRanges(editor.selectedRange, selection),
           @"Dragging a nested checklist group starts a preview and keeps the document and selection intact until drop.");
    [editor mouseUp:EditorPointerEvent(editor, NSEventTypeLeftMouseUp, outside)];
    Expect([editor.string isEqualToString:document.string] && !editor.tabUndoManager.canUndo,
           @"Dropping outside the editor leaves the checklist and undo history untouched.");

    [editor mouseDown:EditorPointerEvent(editor, NSEventTypeLeftMouseDown, pickup)];
    [editor mouseDragged:EditorPointerEvent(editor, NSEventTypeLeftMouseDragged, drop)];
    Perform(editor, ^{ [editor mouseUp:EditorPointerEvent(editor, NSEventTypeLeftMouseUp, drop)]; });
    NSString *moved = @"- [ ] Bravo\n- [ ] **Alpha**\n    - [x] Child\n- [x] Done";
    NSString *encoded = NPEncodeMarkdownWithListLevel(editor.textStorage, TrailingBlock(editor), TrailingLevel(editor));
    Expect([encoded isEqualToString:moved] &&
           editor.selectedRange.location == [editor.string rangeOfString:@"Child"].location,
           @"Dropping a checklist group moves its child and selection while keeping its formatting.");
    [editor.tabUndoManager undo];
    encoded = NPEncodeMarkdownWithListLevel(editor.textStorage, TrailingBlock(editor), TrailingLevel(editor));
    Expect([encoded isEqualToString:source] && NSEqualRanges(editor.selectedRange, selection),
           @"One undo restores the reordered checklist and selection.");

    NSString *sorted = @"- [ ] Bravo\n- [x] **Alpha**\n    - [x] Child\n- [x] Done";
    [editor setSelectedRange:NSMakeRange(alpha.location, 0)];
    Perform(editor, ^{ [editor toggleTaskAtSelection]; });
    encoded = NPEncodeMarkdownWithListLevel(editor.textStorage, TrailingBlock(editor), TrailingLevel(editor));
    Expect([encoded isEqualToString:sorted] && !NSIsEmptyRect([editor taskMotionBand]),
           @"Completing a checkbox animates the automatically sorted group into place.");
    [editor.tabUndoManager undo];

    editor.animatesChecklist = NO;
    Perform(editor, ^{ [editor toggleTaskAtSelection]; });
    encoded = NPEncodeMarkdownWithListLevel(editor.textStorage, TrailingBlock(editor), TrailingLevel(editor));
    Expect([encoded isEqualToString:sorted] && NSIsEmptyRect([editor taskMotionBand]),
           @"With Reduce Motion, the same sorted edit takes effect immediately.");
    [editor configureChecklistReordering:NO];
    puts("PASS checklist drag interaction");
}

static void TestMarkdownAndSnapshots(void) {
    NPBlockStyle trailing = NPBlockBody;
    NSUInteger trailingLevel = 0;
    NSString *source = @"1. Parent\r\n    1. Child\r\n    2. Other child\r\n2. Next\r\n    - [ ] Task\r\n    - [x] Done\r\n";
    NSMutableAttributedString *decoded = NPDecodeMarkdownWithListLevel(source, &trailing, &trailingLevel);
    NSUInteger child = [decoded.string rangeOfString:@"Child"].location;
    Expect(NPListLevelAt(decoded, child) == 1, @"Markdown imports nested list levels.");
    NSString *encoded = NPEncodeMarkdownWithListLevel(decoded, trailing, trailingLevel);
    Expect([encoded isEqualToString:source], @"Numbering, checkbox state, and CRLF round-trip through Markdown.");

    NSDictionary *snapshot = NPFormattingSnapshot(decoded, trailing);
    NPBlockStyle restoredTrailing = NPBlockBody;
    NSAttributedString *restored = NPTextWithFormatting(decoded.string, snapshot, &restoredTrailing);
    Expect([snapshot isEqual:NPFormattingSnapshot(restored, restoredTrailing)], @"Formatting snapshots preserve list metadata.");
    Expect([NPEncodeMarkdownWithListLevel(restored, restoredTrailing, trailingLevel) isEqualToString:source],
           @"Restoring draft metadata preserves Markdown output.");

    source = @"1. Parent\n    1. ";
    decoded = NPDecodeMarkdownWithListLevel(source, &trailing, &trailingLevel);
    Expect(trailing == NPBlockNumbered && trailingLevel == 1, @"An empty final nested item keeps its level.");
    Expect([NPEncodeMarkdownWithListLevel(decoded, trailing, trailingLevel) isEqualToString:source],
           @"Empty final nested items round-trip.");

    source = @"```python\n    value = '**literal**'\n```\n";
    decoded = NPDecodeMarkdownWithListLevel(source, &trailing, &trailingLevel);
    Expect([decoded.string isEqualToString:@"    value = '**literal**'\n"], @"Code preserves indentation and literal Markdown characters.");
    Expect(BlockAt(decoded, 0) == NPBlockCode, @"Fenced code imports as a code block.");
    Expect(InlineAt(decoded, 0) == 0, @"Code contents remain literal.");
    Expect([NPEncodeMarkdownWithListLevel(decoded, trailing, trailingLevel) isEqualToString:source],
           @"Code language and literal content round-trip.");

    source = @"# Heading\n- [x] Literal **task**\n";
    decoded = NPDecodeMarkdownWithOptions(source, &trailing, &trailingLevel, NO);
    Expect([decoded.string isEqualToString:@"Heading\n- [x] Literal **task**\n"],
           @"Pasting Markdown with checkboxes off preserves the task syntax as text.");
    Expect(BlockAt(decoded, 0) == NPBlockHeading1 && BlockAt(decoded, 8) == NPBlockBody,
           @"Checkbox import can be disabled independently of Markdown headings.");
    Expect([NPEncodeMarkdownWithOptions(decoded, trailing, trailingLevel, NPMarkdownLiteralText) isEqualToString:source],
           @"Saving mixed formatting can retain literal Markdown source.");
    puts("PASS Markdown and formatting snapshots");
}


static NSString *CopiedMarkdown(NPLiveEditor *editor, NSPasteboard *pasteboard, NSString *passage) {
    [editor setSelectedRange:[editor.string rangeOfString:passage]];
    [editor copyMarkdownToPasteboard:pasteboard];
    return [pasteboard stringForType:NSPasteboardTypeString];
}

static void TestCopyAsMarkdown(NPLiveEditor *editor) {
    NSView *container = editor.superview;
    TabHoverTestWindow *window = [[TabHoverTestWindow alloc] initWithContentRect:container.bounds styleMask:NSWindowStyleMaskTitled
                                                                         backing:NSBackingStoreBuffered defer:NO];
    window.releasedWhenClosed = NO;
    window.testKeyWindow = YES;
    [window.contentView addSubview:editor];
    [window makeFirstResponder:editor];
    [editor configureMarkdownEnabled:YES checkboxesEnabled:YES sortCompletedTasks:NO];
    NSPasteboard *pasteboard = [NSPasteboard pasteboardWithUniqueName];
    NSString *source = @"## Trip plan\n"
        "A **very important** note, ~~old~~ text and [the map](<https://example.com/a>).\n"
        "- [ ] Pack\n    - [x] Shoes\n        - [ ] Laces\n    - [ ] Coat\n- [ ] Leave\n\n"
        "3. Third\n4. Fourth\n    1. Inner\n    2. Outer\n5. Fifth\n"
        "> Quoted\n```sh\nnpm install\nnpm *test*\n```\nThe end";
    NPBlockStyle trailing;
    NSUInteger level;
    NSAttributedString *document = NPDecodeMarkdownWithListLevel(source, &trailing, &level);
    [editor loadDocument:document trailingBlock:trailing listLevel:level];
    [editor.tabUndoManager removeAllActions];
    NSAttributedString *before = [editor.textStorage copy];
    Expect([CopiedMarkdown(editor, pasteboard, editor.string) isEqualToString:source],
           @"Copying the whole note gives its Markdown source.");
    Expect(NSEqualRanges(editor.selectedRange, NSMakeRange(0, editor.string.length)) && !editor.tabUndoManager.canUndo &&
           [editor.textStorage isEqualToAttributedString:before],
           @"Copying keeps the note, the selection and the undo history.");

    NSArray<NSArray<NSString *> *> *passages = @[
        @[@"Trip plan", @"## Trip plan"],
        @[@"Trip", @"Trip"],
        @[@"plan\nA", @"plan\nA"],
        @[@"important note", @"**important** note"],
        @[@"map", @"[map](<https://example.com/a>)"],
        @[@"Pack\n", @"- [ ] Pack\n"],
        @[@"Pac", @"Pac"],
        @[@"Shoes\nLaces\nCoat", @"- [x] Shoes\n    - [ ] Laces\n- [ ] Coat"],
        @[@"Laces\nCoat\nLeave", @"- [ ] Laces\n- [ ] Coat\n- [ ] Leave"],
        @[@"hoes\nLaces", @"hoes\n- [ ] Laces"],
        @[@"Fourth\nInn", @"4. Fourth\n    1. Inn"],
        @[@"Outer\nFifth", @"2. Outer\n5. Fifth"],
        @[@"Inner\nOuter\nFifth", @"1. Inner\n2. Outer\n5. Fifth"],
        @[@"Quoted", @"> Quoted"],
        @[@"*test*", @"*test*"],
        @[@"npm *test*", @"```sh\nnpm *test*\n```"],
        @[@"install\nnpm", @"```sh\ninstall\nnpm\n```"],
    ];
    for (NSArray<NSString *> *passage in passages) {
        NSString *copied = CopiedMarkdown(editor, pasteboard, passage[0]);
        Expect([copied isEqualToString:passage[1]],
               [NSString stringWithFormat:@"Copying “%@” gives “%@”, not “%@”.", passage[0], passage[1], copied]);
    }

    NSRange first = [editor.string rangeOfString:@"Trip plan"];
    NSRange second = [editor.string rangeOfString:@"Quoted"];
    editor.selectedRanges = @[[NSValue valueWithRange:first], [NSValue valueWithRange:second]];
    [editor copyMarkdownToPasteboard:pasteboard];
    Expect([[pasteboard stringForType:NSPasteboardTypeString] isEqualToString:@"## Trip plan\n> Quoted"],
           @"Separate selections are copied on their own lines.");

    Select(editor, 3);
    [editor copyMarkdownToPasteboard:pasteboard];
    [editor setSelectedRange:first];
    [editor configureMarkdownEnabled:NO checkboxesEnabled:YES sortCompletedTasks:NO];
    [editor copyMarkdownToPasteboard:pasteboard];
    Expect([[pasteboard stringForType:NSPasteboardTypeString] isEqualToString:@"## Trip plan\n> Quoted"],
           @"An empty selection or disabled Markdown leaves the clipboard alone.");

    [editor configureMarkdownEnabled:YES checkboxesEnabled:NO sortCompletedTasks:NO];
    document = NPDecodeMarkdownWithOptions(@"# Tasks\n- [x] Literal **task**", &trailing, &level, NO);
    [editor loadDocument:document trailingBlock:trailing listLevel:level];
    Expect([CopiedMarkdown(editor, pasteboard, @"- [x] Literal **task**") isEqualToString:@"- [x] Literal **task**"],
           @"Task syntax stays as typed with checkboxes off.");

    [editor configureMarkdownEnabled:YES checkboxesEnabled:YES sortCompletedTasks:NO];
    Load(editor, @"One\r\nTwo\r\nThree", NPBlockNumbered, 0);
    Expect([CopiedMarkdown(editor, pasteboard, @"Two\r\nThree") isEqualToString:@"2. Two\r\n3. Three"],
           @"Numbered items keep the numbers shown in the note.");
    Load(editor, @"Sum: 2 * 3 * 4", NPBlockBody, 0);
    Expect([CopiedMarkdown(editor, pasteboard, @"2 * 3 * 4") isEqualToString:@"2 \\* 3 \\* 4"],
           @"Literal punctuation is escaped.");
    Load(editor, @"Use ``` for a fence\n~~~ also works\n```\n*code*\n```", NPBlockBody, 0);
    Expect([CopiedMarkdown(editor, pasteboard, @"```") isEqualToString:@"\\`\\`\\`"] &&
           [CopiedMarkdown(editor, pasteboard, @"``` for a fence\n~~~") isEqualToString:@"\\`\\`\\` for a fence\n\\~\\~\\~"],
           @"Part of a line doesn’t open a code fence.");
    Expect([CopiedMarkdown(editor, pasteboard, @"```\n*code*\n```") isEqualToString:@"```\n*code*\n```"],
           @"A fence typed as text is copied as it is.");

    Load(editor, @"Sample", NPBlockBody, 0);
    editor.selectedRange = NSMakeRange(0, 6);
    [pasteboard clearContents];
    [pasteboard setString:@"Kept" forType:NSPasteboardTypeString];
    NSSearchField *search = [[NSSearchField alloc] initWithFrame:NSMakeRect(0, 0, 200, 24)];
    [window.contentView addSubview:search];
    Expect(editor.canCopyMarkdown && [window makeFirstResponder:search] && !editor.canCopyMarkdown && editor.selectedRange.length == 6,
           @"Copying is unavailable while the search field has the cursor.");
    [editor copyMarkdownToPasteboard:pasteboard];
    Expect([[pasteboard stringForType:NSPasteboardTypeString] isEqualToString:@"Kept"], @"Searching leaves the clipboard alone.");
    [window makeFirstResponder:editor];
    window.testKeyWindow = NO;
    [editor copyMarkdownToPasteboard:pasteboard];
    Expect(!editor.canCopyMarkdown && [[pasteboard stringForType:NSPasteboardTypeString] isEqualToString:@"Kept"],
           @"Copying needs the note window to be key.");
    window.testKeyWindow = YES;
    [editor copyMarkdownToPasteboard:pasteboard];
    Expect([[pasteboard stringForType:NSPasteboardTypeString] isEqualToString:@"Sample"], @"Copying works again back in the note.");
    [container addSubview:editor];
    [container.window makeFirstResponder:editor];
    [pasteboard releaseGlobally];
    puts("PASS copy as Markdown");
}

static void TestImportedListNumbers(NPLiveEditor *editor) {
    [editor configureMarkdownEnabled:YES checkboxesEnabled:NO sortCompletedTasks:NO];
    NSString *source = @"10. Buy milk\n11. Buy bread\n";
    NPBlockStyle trailing;
    NSUInteger level;
    NSAttributedString *document = NPDecodeMarkdownWithListLevel(source, &trailing, &level);
    [editor loadDocument:document trailingBlock:trailing listLevel:level];
    [editor.tabUndoManager removeAllActions];
    Select(editor, @"Buy milk".length);
    Type(editor, @" today");
    Expect([editor numberForListItemAtPosition:0] == 10 &&
           [editor numberForListItemAtPosition:[editor.string rangeOfString:@"Buy bread"].location] == 11,
           @"The editor numbers imported items from the first marker.");
    NSDictionary *snapshot = editor.formattingSnapshot;
    NSAttributedString *restored = NPTextWithFormatting(editor.string, snapshot, &trailing);
    Expect([NPEncodeMarkdownPreservingSource(restored, trailing, level, NPMarkdownFormatted, source)
            isEqual:@"10. Buy milk today\n11. Buy bread\n"], @"Editing the first item keeps the file's starting number.");
    NPNote *legacy = [NPNote new];
    legacy.filePath = @"/tmp/list.md";
    legacy.markdownSource = source;
    legacy.text = editor.string;
    legacy.dirty = YES;
    NSMutableDictionary *oldFormatting = [snapshot mutableCopy];
    [oldFormatting removeObjectForKey:@"listMarkers"];
    legacy.formatting = oldFormatting;
    NPSession *session = [NPSession new];
    [session.notes addObject:legacy];
    NSURL *folder = [NSFileManager.defaultManager.temporaryDirectory URLByAppendingPathComponent:NSUUID.UUID.UUIDString];
    NSURL *url = [folder URLByAppendingPathComponent:@"session.json"];
    Expect([session writeToURL:url error:NULL], @"Write a draft from before marker storage.");
    NPNote *reopened = [NPSession loadFromURL:url error:NULL].notes.firstObject;
    Expect(reopened.dirty && [reopened.text isEqual:editor.string] && [reopened.formatting isEqual:snapshot],
           @"Older drafts recover their original markers without overwriting unsaved text.");
    [NSFileManager.defaultManager removeItemAtURL:folder error:NULL];

    [editor loadDocument:restored trailingBlock:trailing listLevel:level];
    Select(editor, 0);
    Type(editor, @"A");
    [editor.tabUndoManager undo];
    [editor.tabUndoManager redo];
    restored = NPTextWithFormatting(editor.string, editor.formattingSnapshot, &trailing);
    Expect([NPEncodeMarkdownWithListLevel(restored, trailing, level) isEqual:@"10. ABuy milk today\n11. Buy bread\n"],
           @"Typing at the start, undo and redo preserve the marker even without original source spans.");

    source = @"99. Parent\r\n    0) Child\r\n    1) Next\r\n100. Last\r\n\r\n7. Separate";
    document = NPDecodeMarkdownWithListLevel(source, &trailing, &level);
    [editor loadDocument:document trailingBlock:trailing listLevel:level];
    [editor.tabUndoManager removeAllActions];
    Select(editor, [editor.string rangeOfString:@"Child"].location);
    Type(editor, @"New ");
    Expect([editor numberForListItemAtPosition:[editor.string rangeOfString:@"New"].location] == 0 &&
           [editor numberForListItemAtPosition:[editor.string rangeOfString:@"Next"].location] == 1 &&
           [editor numberForListItemAtPosition:[editor.string rangeOfString:@"Last"].location] == 100 &&
           [editor numberForListItemAtPosition:[editor.string rangeOfString:@"Separate"].location] == 7,
           @"Nested lists, zero starts and independent lists each count from their own marker.");
    restored = NPTextWithFormatting(editor.string, editor.formattingSnapshot, &trailing);
    Expect([NPEncodeMarkdownPreservingSource(restored, trailing, level, NPMarkdownFormatted, source)
            isEqual:[source stringByReplacingOccurrencesOfString:@"Child" withString:@"New Child"]],
           @"Editing a nested first item preserves its parenthesis, indentation and line endings.");
    Select(editor, editor.string.length);
    Perform(editor, ^{ [editor insertNewline:nil]; });
    Type(editor, @"More");
    restored = NPTextWithFormatting(editor.string, editor.formattingSnapshot, &trailing);
    Expect([NPEncodeMarkdownPreservingSource(restored, trailing, level, NPMarkdownFormatted, source) hasSuffix:@"7. Separate\n8. More"],
           @"A new item continues the imported sequence.");
    source = @"10) One";
    document = NPDecodeMarkdownWithListLevel(source, &trailing, &level);
    [editor loadDocument:document trailingBlock:trailing listLevel:level];
    Select(editor, editor.string.length);
    Perform(editor, ^{ [editor insertNewline:nil]; });
    Type(editor, @"Two");
    restored = NPTextWithFormatting(editor.string, editor.formattingSnapshot, &trailing);
    Expect([NPEncodeMarkdownPreservingSource(restored, trailing, level, NPMarkdownFormatted, source) isEqual:@"10) One\n11) Two"],
           @"Return also keeps the closing parenthesis of an imported list.");
    puts("PASS imported Markdown list numbers");
}

static void TestMarkdownSourcePreservedOnSave(void) {
    NSString *original = @"# Heading\n\n***\n\n**bold with *italics***\n\n10. First\n11. Second\n\n"
                         @"```swift\nlet a = 1\n```\n```swift\nlet b = 2\n```\n\nClosing **line**";
    NPBlockStyle trailing;
    NSUInteger level;
    NSMutableAttributedString *edited = NPDecodeMarkdownWithListLevel(original, &trailing, &level);
    [edited appendAttributedString:[[NSAttributedString alloc] initWithString:@"\nAdded line.\n"]];
    Expect([NPEncodeMarkdownPreservingSource(edited, trailing, level, NPMarkdownFormatted, original)
            isEqualToString:[original stringByAppendingString:@"\nAdded line.\n"]],
           @"An appended paragraph preserves the original divider, emphasis, numbering, and adjacent fences.");

    NSRange heading = [edited.string rangeOfString:@"Heading"];
    NSRange numbered = [edited.string rangeOfString:@"Second"];
    [edited replaceCharactersInRange:numbered withString:@"Changed task"];
    [edited replaceCharactersInRange:heading withString:@"New heading"];
    NSString *expected = [original stringByReplacingOccurrencesOfString:@"Heading" withString:@"New heading"];
    expected = [expected stringByReplacingOccurrencesOfString:@"Second" withString:@"Changed task"];
    expected = [expected stringByAppendingString:@"\nAdded line.\n"];
    Expect([NPEncodeMarkdownPreservingSource(edited, trailing, level, NPMarkdownFormatted, original) isEqualToString:expected],
           @"Disjoint edits regenerate the affected paragraphs and preserve the original Markdown between them.");

    NSRange firstFence = [edited.string rangeOfString:@"let a = 1"];
    [edited replaceCharactersInRange:firstFence withString:@"let a = 3"];
    expected = [expected stringByReplacingOccurrencesOfString:@"let a = 1" withString:@"let a = 3"];
    Expect([NPEncodeMarkdownPreservingSource(edited, trailing, level, NPMarkdownFormatted, original) isEqualToString:expected],
           @"Regenerating one code block does not absorb a neighboring unchanged block in the same language.");

    NSString *fenceAtEnd = @"~~~\r\nexample\r\n~~~";
    edited = NPDecodeMarkdownWithListLevel(fenceAtEnd, &trailing, &level);
    [edited appendAttributedString:[[NSAttributedString alloc] initWithString:@"Another paragraph"]];
    Expect([NPEncodeMarkdownPreservingSource(edited, trailing, level, NPMarkdownFormatted, fenceAtEnd)
            isEqualToString:[fenceAtEnd stringByAppendingString:@"\r\nAnother paragraph"]],
           @"Preserving an end-of-file fence adds a separator before newly appended text.");

    NPSession *session = [NPSession new];
    NPNote *note = [NPNote new];
    note.filePath = @"/tmp/sample.md";
    note.text = edited.string;
    note.formatting = NPFormattingSnapshot(edited, trailing);
    note.markdownSource = fenceAtEnd;
    note.dirty = YES;
    [session.notes addObject:note];
    NSURL *directory = [NSURL fileURLWithPath:[NSTemporaryDirectory() stringByAppendingPathComponent:NSUUID.UUID.UUIDString]
                                 isDirectory:YES];
    NSURL *url = [directory URLByAppendingPathComponent:@"session.json"];
    Expect([session writeToURL:url error:NULL], @"The session saves an edited Markdown note.");
    NPNote *reopened = [NPSession loadFromURL:url error:NULL].notes.firstObject;
    Expect([reopened.markdownSource isEqualToString:fenceAtEnd],
           @"The exact original Markdown survives restarting with unsaved edits.");
    NSAttributedString *restored = NPTextWithFormatting(reopened.text, reopened.formatting, &trailing);
    Expect([NPEncodeMarkdownPreservingSource(restored, trailing, level, NPMarkdownFormatted, reopened.markdownSource)
            isEqualToString:[fenceAtEnd stringByAppendingString:@"\r\nAnother paragraph"]],
           @"Saving after restoring the draft preserves the original fence syntax.");
    [NSFileManager.defaultManager removeItemAtURL:directory error:NULL];
    puts("PASS Markdown source preservation");
}


static void TestMarkdownModeForFileNotes(void) {
    NSString *source = @"# Heading\n\nThis is an **invoice**.\n";
    NPNote *note = [NPNote new];
    note.filePath = @"/tmp/sample.md";
    note.text = source;
    note.markdownMode = NPMarkdownLiteralText;
    note.selection = NSMakeRange(source.length, 0);
    NPNoteSearchMatch *rawMatch = NPSearchNotes(@[note], @"invoice").firstObject.matches.firstObject;
    Expect(NSEqualRanges(rawMatch.range, [source rangeOfString:@"invoice"]), @"Search finds the raw Markdown offset.");

    Expect([note useMarkdownRepresentation:NPMarkdownFormatted readOriginalSource:nil] && note.markdownMode == NPMarkdownFormatted,
           @"Turning Markdown on converts the already-open raw document.");
    Expect([note.text isEqualToString:@"Heading\n\nThis is an invoice.\n"] && [note.markdownSource isEqualToString:source],
           @"The rendered text and exact source are retained separately.");
    Expect(!note.dirty && note.selection.location == note.text.length, @"Changing modes keeps a clean tab clean and preserves an end caret.");
    NPNoteSearchMatch *styledMatch = NPSearchNotes(@[note], @"invoice").firstObject.matches.firstObject;
    Expect(NSEqualRanges(styledMatch.range, [note.text rangeOfString:@"invoice"]) && !NSEqualRanges(styledMatch.range, rawMatch.range),
           @"Search matches the visible text after changing modes.");

    Expect([note useMarkdownRepresentation:NPMarkdownLiteralText readOriginalSource:nil] &&
           note.markdownMode == NPMarkdownLiteralText && [note.text isEqualToString:source] && !note.dirty,
           @"Turning Markdown off restores the original source without marking the file edited.");
    Expect(![note useMarkdownRepresentation:NPMarkdownLiteralText readOriginalSource:nil],
           @"Reapplying the current mode leaves the document alone.");

    [note useMarkdownRepresentation:NPMarkdownFormatted readOriginalSource:nil];
    NPBlockStyle trailing;
    NSMutableAttributedString *edited = NPTextWithFormatting(note.text, note.formatting, &trailing);
    [edited appendAttributedString:[[NSAttributedString alloc] initWithString:@"Additional draft text.\n"]];
    note.text = edited.string;
    note.formatting = NPFormattingSnapshot(edited, trailing);
    note.dirty = YES;
    // Older restored drafts did not include a source copy.
    note.markdownSource = nil;
    Expect([note useMarkdownRepresentation:NPMarkdownLiteralText readOriginalSource:^{ return source; }] &&
           [note.text isEqualToString:[source stringByAppendingString:@"Additional draft text.\n"]] && note.dirty,
           @"Switching off keeps edits in an older draft and preserves its unchanged source.");
    Expect([note useMarkdownRepresentation:NPMarkdownFormatted readOriginalSource:nil] &&
           [note.text hasSuffix:@"Additional draft text.\n"] && note.dirty,
           @"Switching back on keeps the same unsaved edits.");

    NPNote *plain = [NPNote new];
    plain.filePath = @"/tmp/plain.txt";
    plain.text = @"# Literal heading";
    Expect(![plain useMarkdownRepresentation:NPMarkdownFormatted readOriginalSource:nil] && [plain.text isEqualToString:@"# Literal heading"],
           @"Toggling Markdown does not reinterpret a plain text file.");
    puts("PASS switching Markdown representation");
}

static void TestMarkdownFileTaskMarkers(void) {
    NSString *source = @"- [x] Paid rent\n- [ ] Buy bread\n";
    NSURL *folder = [NSFileManager.defaultManager.temporaryDirectory URLByAppendingPathComponent:NSUUID.UUID.UUIDString];
    NSURL *file = [folder URLByAppendingPathComponent:@"tasks.md"];
    [NSFileManager.defaultManager createDirectoryAtURL:folder withIntermediateDirectories:YES attributes:nil error:NULL];
    NPNote *note = [NPNote new];
    Expect([source writeToURL:file atomically:YES encoding:NSUTF8StringEncoding error:NULL] &&
           [note readFileFromURL:file error:NULL] == NPFileReadUpdated, @"Read a Markdown file with both task states.");
    [note useMarkdownRepresentation:NPMarkdownLiteralTasks readOriginalSource:nil];
    Expect([note.text isEqual:source] && !NPHasMarkdownFormatting(note.formatting) && !note.dirty,
           @"Opening Markdown with checkboxes off leaves both task markers visible as text.");
    [note useMarkdownRepresentation:NPMarkdownFormatted readOriginalSource:nil];
    NSAttributedString *document = NPTextWithFormatting(note.text, note.formatting, NULL);
    Expect([note.text isEqual:@"Paid rent\nBuy bread\n"] && BlockAt(document, 0) == NPBlockTaskChecked &&
           BlockAt(document, 10) == NPBlockTaskUnchecked && !note.dirty,
           @"Enabling checkboxes makes both tasks interactive with their original states.");
    [note useMarkdownRepresentation:NPMarkdownLiteralTasks readOriginalSource:nil];
    Expect([note.text isEqual:source] && !note.dirty, @"Turning off checkboxes restores the exact markers.");

    note.text = @"- [x] Paid rent\n- [X] Buy milk\n";
    note.selection = [note.text rangeOfString:@"milk"];
    note.dirty = YES;
    NPSession *session = [NPSession new];
    [session.notes addObject:note];
    NSURL *url = [folder URLByAppendingPathComponent:@"session.json"];
    Expect([session writeToURL:url error:NULL], @"Save a draft containing edited literal markers.");
    NPNote *restored = [NPSession loadFromURL:url error:NULL].notes.firstObject;
    Expect(restored.markdownMode == NPMarkdownLiteralTasks && [restored.text isEqual:note.text] && restored.dirty,
           @"Restoring a dirty draft retains its checkbox representation.");
    [session.notes removeAllObjects];
    NPNote *owner = [NPNote new];
    [owner readFileFromURL:file error:NULL];
    [session.notes addObject:owner];
    [session recordClosedNote:restored];
    Expect([session reopenLastClosedNote] == restored && !restored.filePath && restored.usesMarkdownFileFormat,
           @"Recovering a conflicting draft as untitled keeps its Markdown interpretation.");
    [restored useMarkdownRepresentation:NPMarkdownFormatted readOriginalSource:nil];
    document = NPTextWithFormatting(restored.text, restored.formatting, NULL);
    Expect([restored.text isEqual:@"Paid rent\nBuy milk\n"] && BlockAt(document, 10) == NPBlockTaskChecked && restored.dirty,
           @"Switching on checkboxes honors edited markers and unsaved task text.");
    Expect(NSEqualRanges(restored.selection, [restored.text rangeOfString:@"milk"]),
           @"The selected word stays selected when the task prefixes disappear.");
    [restored useMarkdownRepresentation:NPMarkdownLiteralText readOriginalSource:nil];
    Expect([restored.text isEqual:note.text], @"Turning Markdown off preserves the edited uppercase marker.");
    Expect([[NSString stringWithContentsOfURL:file encoding:NSUTF8StringEncoding error:NULL] isEqual:source],
           @"Toggling the task display never writes draft edits to disk.");
    [NSFileManager.defaultManager removeItemAtURL:folder error:NULL];

    source = @"# Tasks\r\n    * [X] Pay **rent**\r\n~~~\r\n- [ ] Code\r\n~~~\r\n+ [ ]";
    note = [NPNote new];
    note.filePath = @"/tmp/nested.markdown";
    note.text = source;
    note.markdownMode = NPMarkdownLiteralText;
    [note useMarkdownRepresentation:NPMarkdownLiteralTasks readOriginalSource:nil];
    NPBlockStyle trailing;
    NSMutableAttributedString *mixed = NPTextWithFormatting(note.text, note.formatting, &trailing);
    Expect(BlockAt(mixed, 0) == NPBlockHeading1 && [mixed.string containsString:@"    * [X] Pay **rent**"] &&
           BlockAt(mixed, [mixed.string rangeOfString:@"- [ ] Code"].location) == NPBlockCode,
           @"Headings and fenced code still render while nested task lines stay literal.");
    [mixed replaceCharactersInRange:[mixed.string rangeOfString:@"rent"] withString:@"bills"];
    Expect([NPEncodeMarkdownPreservingSource(mixed, trailing, 0, note.markdownMode, source)
            isEqual:[source stringByReplacingOccurrencesOfString:@"rent" withString:@"bills"]],
           @"A task edit keeps indentation, inline syntax, fences, CRLF and an empty last task.");
    NSAttributedString *literal = [[NSAttributedString alloc] initWithString:@"- [ ] New\n# Literal\n"];
    Expect([NPEncodeMarkdownPreservingSource(literal, NPBlockBody, 0, NPMarkdownLiteralTasks, nil)
            isEqual:@"- [ ] New\n\\# Literal\n"], @"Literal tasks save as Markdown without unescaping unrelated text.");
    Expect(!NPMarkdownHasTasks(NPDecodeMarkdown(@"~~~\n- [x] Example\n~~~", NULL), NPBlockBody),
           @"A task example in code alone does not require a checkbox conversion.");
    puts("PASS Markdown file task markers");
}

static void TestLineStarts(void) {
    Expect([NPLineStarts(@"") isEqualToArray:@[@0]], @"A blank note has one line.");
    Expect([NPLineStarts(@"One") isEqualToArray:@[@0]], @"Text without a line break is one line.");
    Expect([NPLineStarts(@"One\n") isEqualToArray:(@[@0, @4])], @"A trailing newline starts an empty line.");
    Expect([NPLineStarts(@"\n\n\n") isEqualToArray:(@[@0, @1, @2, @3])], @"Blank lines are counted.");
    Expect([NPLineStarts(@"One\r\nTwo\r\n") isEqualToArray:(@[@0, @5, @10])], @"A Windows line ending counts once.");
    Expect([NPLineStarts(@"A\rB\n\rC\u2029D") isEqualToArray:(@[@0, @2, @4, @5, @7])], @"Mixed line endings are counted.");
    NSString *large = [@"" stringByPaddingToLength:300000 withString:@"ab\n" startingAtIndex:0];
    Expect(NPLineStarts(large).count == 100001, @"A large note is counted in full.");
    puts("PASS line starts");
}

static NSDictionary<NSNumber *, NSNumber *> *LineBaselines(NPLineNumberView *numbers, NSRect rect) {
    NSMutableDictionary *baselines = [NSMutableDictionary dictionary];
    [numbers enumerateLinesInRect:rect usingBlock:^(NSUInteger number, CGFloat baseline) {
        Expect(!baselines[@(number)], @"A line is numbered once.");
        baselines[@(number)] = @(baseline);
    }];
    return baselines;
}

static NSDictionary<NSNumber *, NSNumber *> *AllLineBaselines(NPLineNumberView *numbers, NSTextView *editor) {
    [editor.layoutManager ensureLayoutForTextContainer:editor.textContainer];
    return LineBaselines(numbers, NSMakeRect(0, 0, 100, 1000000));
}

static CGFloat BaselineAt(NSTextView *editor, NSUInteger position) {
    NSLayoutManager *layout = editor.layoutManager;
    NSUInteger glyph = [layout glyphIndexForCharacterAtIndex:position];
    return editor.textContainerOrigin.y + NSMinY([layout lineFragmentRectForGlyphAtIndex:glyph effectiveRange:NULL]) +
        [layout locationForGlyphAtIndex:glyph].y;
}

static void TestLineNumbers(void) {
    NSWindow *window = [[NSWindow alloc] initWithContentRect:NSMakeRect(0, 0, 320, 240) styleMask:NSWindowStyleMaskTitled
                                                     backing:NSBackingStoreBuffered defer:NO];
    window.releasedWhenClosed = NO;
    NPEditorScrollView *scroll = [[NPEditorScrollView alloc] initWithFrame:window.contentView.bounds];
    NPLiveEditor *editor = [[NPLiveEditor alloc] initWithFrame:scroll.bounds];
    (void)editor.layoutManager;
    editor.verticallyResizable = YES;
    editor.minSize = NSZeroSize;
    editor.maxSize = NSMakeSize(CGFLOAT_MAX, CGFLOAT_MAX);
    editor.autoresizingMask = NSViewWidthSizable;
    editor.textContainerInset = NSMakeSize(17, 14);
    [editor configureTextSize:14 fontName:nil];
    [editor configureMarkdownEnabled:YES checkboxesEnabled:NO sortCompletedTasks:NO];
    scroll.documentView = editor;
    scroll.showsLineNumbers = YES;
    NPLineNumberView *numbers = (NPLineNumberView *)scroll.verticalRulerView;
    [window.contentView addSubview:scroll];
    [window.contentView layoutSubtreeIfNeeded];

    NSDictionary *baselines = AllLineBaselines(numbers, editor);
    Expect(baselines.count == 1 && [baselines[@1] doubleValue] > 14, @"A blank note shows line 1.");
    [editor insertText:@"x" replacementRange:NSMakeRange(0, 0)];
    Expect(fabs([baselines[@1] doubleValue] - BaselineAt(editor, 0)) < 1, @"Line 1 stays put when typing starts.");

    NSString *wrapped = [@"" stringByPaddingToLength:300 withString:@"wrapping words " startingAtIndex:0];
    NSString *source = [NSString stringWithFormat:@"# Heading\n\n%@\nLast\n", wrapped];
    NPBlockStyle trailing;
    [editor loadDocument:NPDecodeMarkdown(source, &trailing) trailingBlock:trailing listLevel:0];
    [window.contentView layoutSubtreeIfNeeded];
    baselines = AllLineBaselines(numbers, editor);
    NSArray<NSNumber *> *starts = NPLineStarts(editor.string);
    Expect(starts.count == 5 && baselines.count == 5,
           [NSString stringWithFormat:@"Headings, blank lines, wrapped lines, and the last empty line are numbered. Got %@.", baselines]);
    for (NSUInteger line = 1; line < starts.count; line++) {
        if (line == 2) continue; // Blank
        Expect(fabs([baselines[@(line)] doubleValue] - BaselineAt(editor, starts[line - 1].unsignedIntegerValue)) < 0.01,
               @"A number sits on the baseline of its line.");
    }
    CGFloat lineHeight = [editor.layoutManager defaultLineHeightForFont:editor.typingAttributes[NSFontAttributeName]];
    Expect([baselines[@4] doubleValue] - [baselines[@3] doubleValue] > lineHeight * 3, @"A wrapped line has one number.");
    Expect(fabs([baselines[@5] doubleValue] - [baselines[@4] doubleValue] - lineHeight) < 1.5,
           @"The empty last line follows the line above it.");
    editor.selectedRange = NSMakeRange(1, 0);
    [editor refreshTypingAttributes];
    NSDictionary *inHeading = AllLineBaselines(numbers, editor);
    editor.selectedRange = NSMakeRange(editor.string.length, 0);
    [editor refreshTypingAttributes];
    NSDictionary *atEnd = AllLineBaselines(numbers, editor);
    Expect(fabs([inHeading[@5] doubleValue] - [atEnd[@5] doubleValue]) < 0.01,
           [NSString stringWithFormat:@"Moving into a heading keeps the last line number at %@, got %@.", atEnd[@5], inHeading[@5]]);

    [editor loadDocument:[[NSAttributedString alloc] initWithString:@"One\n\nThree\r\n\r\nFive"] trailingBlock:NPBlockBody listLevel:0];
    baselines = AllLineBaselines(numbers, editor);
    for (NSUInteger line = 2; line <= 5; line++) {
        Expect(fabs([baselines[@(line)] doubleValue] - [baselines[@(line - 1)] doubleValue] - lineHeight) < 0.01,
               @"Numbers beside blank lines are evenly spaced.");
    }

    CGFloat width = numbers.ruleThickness;
    NSString *large = [@"" stringByPaddingToLength:30000 withString:@"ab\n" startingAtIndex:0];
    [editor loadDocument:[[NSAttributedString alloc] initWithString:large] trailingBlock:NPBlockBody listLevel:0];
    [window.contentView layoutSubtreeIfNeeded];
    Expect(numbers.ruleThickness > width && fabs(NSWidth(scroll.contentView.frame) + numbers.ruleThickness - 320) < 20,
           @"The gutter makes room for longer numbers and the text moves with it.");
    NSRect rect = NSMakeRect(0, BaselineAt(editor, 15000) - 2, 100, 100);
    baselines = LineBaselines(numbers, rect);
    Expect(baselines[@5001] && baselines.count < 12, @"Scrolling numbers only the visible lines.");
    Expect(LineBaselines(numbers, NSOffsetRect(rect, 5000, 0)).count == baselines.count,
           @"Scrolling sideways keeps the numbers.");
    Expect(AllLineBaselines(numbers, editor).count == 10001, @"Every line of a large note has a number.");

    CGFloat before = numbers.ruleThickness;
    [editor configureTextSize:28 fontName:nil];
    [window.contentView layoutSubtreeIfNeeded];
    Expect(numbers.ruleThickness > before, @"The gutter grows with the text.");
    [editor insertText:@"" replacementRange:NSMakeRange(0, editor.string.length)];
    [window.contentView layoutSubtreeIfNeeded];
    baselines = AllLineBaselines(numbers, editor);
    Expect(baselines.count == 1 && baselines[@1] && editor.string.length == 0, @"Deleting everything leaves line 1.");

    editor.horizontallyResizable = YES;
    editor.autoresizingMask = NSViewNotSizable;
    editor.textContainer.widthTracksTextView = NO;
    editor.textContainer.containerSize = NSMakeSize(CGFLOAT_MAX, CGFLOAT_MAX);
    [editor insertText:[wrapped stringByAppendingString:@"\n"] replacementRange:NSMakeRange(0, 0)];
    [window.contentView layoutSubtreeIfNeeded];
    NSClipView *clip = scroll.contentView;
    scroll.hasVerticalScroller = YES;
    scroll.hasHorizontalScroller = YES;
    scroll.autohidesScrollers = YES;
    [editor.textStorage replaceCharactersInRange:NSMakeRange(0, editor.string.length) withString:@"Short"];
    [editor sizeToFit];
    [window.contentView layoutSubtreeIfNeeded];
    Expect(scroll.horizontalScroller.hidden && scroll.verticalScroller.hidden, @"A short note has no scroll bars beside the gutter.");
    [editor.textStorage replaceCharactersInRange:NSMakeRange(0, editor.string.length) withString:wrapped];
    [editor sizeToFit];
    [window.contentView layoutSubtreeIfNeeded];
    Expect(!scroll.horizontalScroller.hidden, @"A long unwrapped line can be scrolled.");
    for (NSNumber *offset in @[@0, @40]) {
        scroll.showsLineNumbers = NO;
        [clip scrollToPoint:NSMakePoint(offset.doubleValue, 0)];
        scroll.showsLineNumbers = YES;
        [window.contentView layoutSubtreeIfNeeded];
        Expect(NSMinX(clip.bounds) == offset.doubleValue && NSMinX(clip.frame) == scroll.verticalRulerView.ruleThickness,
               @"Showing the gutter doesn't cover the start of unwrapped lines.");
        before = scroll.verticalRulerView.ruleThickness;
        [editor.textStorage replaceCharactersInRange:NSMakeRange(editor.string.length, 0) withString:large];
        [window.contentView layoutSubtreeIfNeeded];
        Expect(scroll.verticalRulerView.ruleThickness > before &&
               NSMinX(clip.bounds) == offset.doubleValue && NSMinX(clip.frame) == scroll.verticalRulerView.ruleThickness,
               @"A wider gutter doesn't cover the start of unwrapped lines.");
        [editor.textStorage deleteCharactersInRange:NSMakeRange(editor.string.length - large.length, large.length)];
        [window.contentView layoutSubtreeIfNeeded];
    }
    [window close];
    puts("PASS line numbers");
}

static void TestTextCount(void) {
    NPTextCount empty = NPCountText(@"");
    Expect(empty.words == 0 && empty.characters == 0, @"An empty note has no words or characters.");
    NPTextCount plain = NPCountText(@"Hello world");
    Expect(plain.words == 2 && plain.characters == 11, @"Spaces count as characters and separate words.");
    NPTextCount punctuated = NPCountText(@"Don’t stop,\nplease.");
    Expect(punctuated.words == 3 && punctuated.characters == 19,
           @"Contractions stay whole, punctuation adds no words, and a line break is one character.");
    Expect(NPCountText(@"👩🏽‍💻").characters == 1 && NPCountText(@"🇮🇳").characters == 1 &&
           NPCountText(@"cafe\u0301").characters == 4, @"Composed characters count once.");
    NPTextCount japanese = NPCountText(@"私は学生です");
    Expect(japanese.words > 1 && japanese.characters == 6, @"Words are found in languages written without spaces.");
    NPTextCount pasted = NPCountText([@"" stringByPaddingToLength:500000 withString:@"word " startingAtIndex:0]);
    Expect(pasted.words == 100000 && pasted.characters == 500000, @"A long pasted note is counted in full.");

    Expect([NPTextCountDescription(plain, NO) isEqualToString:@"2 words, 11 characters"] &&
           [NPTextCountDescription(plain, YES) isEqualToString:@"Selection: 2 words, 11 characters"] &&
           [NPTextCountDescription(NPCountText(@"I"), NO) isEqualToString:@"1 word, 1 character"],
           @"The count names the selection and uses singular units for one.");
    puts("PASS word and character counts");
}

static void InsertTimestamp(NPLiveEditor *editor, NSString *timestamp) {
    [editor.tabUndoManager beginUndoGrouping];
    [editor insertTimestamp:timestamp];
    [editor.tabUndoManager endUndoGrouping];
}

static void TestTimestamp(NPLiveEditor *editor) {
    NSDate *date = [NSDate dateWithTimeIntervalSince1970:1798738500];
    NSTimeZone *utc = [NSTimeZone timeZoneForSecondsFromGMT:0];
    NSString *american = NPTimestamp(date, [NSLocale localeWithLocaleIdentifier:@"en_US"], utc);
    NSString *german = NPTimestamp(date, [NSLocale localeWithLocaleIdentifier:@"de_DE"], utc);
    Expect([american isEqualToString:@"12/31/26, 5:35 PM"] && [german isEqualToString:@"31.12.26, 17:35"],
           [NSString stringWithFormat:@"The date and time follow the locale. Got “%@” and “%@”.", american, german]);
    NSString *later = NPTimestamp(date, [NSLocale localeWithLocaleIdentifier:@"de_DE"], [NSTimeZone timeZoneForSecondsFromGMT:9 * 3600]);
    Expect([later isEqualToString:@"01.01.27, 02:35"], @"The date and time follow the time zone.");

    [editor configureMarkdownEnabled:NO checkboxesEnabled:NO sortCompletedTasks:NO];
    Load(editor, @"Call:  with Sam", NPBlockBody, 0);
    Select(editor, 6);
    InsertTimestamp(editor, american);
    NSString *inserted = [NSString stringWithFormat:@"Call: %@ with Sam", american];
    Expect([editor.string isEqualToString:inserted] && editor.formattingSnapshot.count == 0 &&
           NSEqualRanges(editor.selectedRange, NSMakeRange(6 + american.length, 0)),
           @"The date and time go in at the caret, which moves after them.");
    [editor.tabUndoManager undo];
    Expect([editor.string isEqualToString:@"Call:  with Sam"] && editor.selectedRange.location == 6 && !editor.tabUndoManager.canUndo,
           @"One Undo removes the date and time.");
    [editor.tabUndoManager redo];
    Expect([editor.string isEqualToString:inserted], @"Redo puts the same date and time back.");

    Load(editor, @"Met on DATE at noon", NPBlockBody, 0);
    editor.selectedRange = [editor.string rangeOfString:@"DATE"];
    InsertTimestamp(editor, german);
    Expect([editor.string isEqualToString:@"Met on 31.12.26, 17:35 at noon"] &&
           editor.selectedRange.location == NSMaxRange([editor.string rangeOfString:german]),
           @"The date and time replace the selection.");
    [editor.tabUndoManager undo];
    Expect([editor.string isEqualToString:@"Met on DATE at noon"] &&
           NSEqualRanges(editor.selectedRange, [editor.string rangeOfString:@"DATE"]),
           @"Undo restores the replaced text and its selection.");

    [editor configureMarkdownEnabled:YES checkboxesEnabled:YES sortCompletedTasks:NO];
    NSString *czech = NPTimestamp(date, [NSLocale localeWithLocaleIdentifier:@"cs_CZ"], utc);
    for (NSNumber *style in @[@(NPBlockBody), @(NPBlockHeading1), @(NPBlockBullet), @(NPBlockTaskUnchecked)]) {
        Load(editor, @"", style.unsignedIntegerValue, 0);
        InsertTimestamp(editor, czech);
        NSAttributedString *reopened = NPDecodeMarkdown(NPEncodeMarkdown(editor.textStorage, TrailingBlock(editor)), NULL);
        Expect([editor.string isEqualToString:czech] && BlockAt(editor.textStorage, 0) == style.unsignedIntegerValue &&
               [reopened.string isEqualToString:czech] && BlockAt(reopened, 0) == style.unsignedIntegerValue,
               [NSString stringWithFormat:@"“%@” keeps its line’s style and survives saving as Markdown.", czech]);
    }
    puts("PASS date and time");
}

static void ExpectFilename(NSString *text, NSString *extension, NSString *expected, NSString *message) {
    NSString *name = NPSuggestedFilename(text, extension);
    Expect([name isEqualToString:expected], [NSString stringWithFormat:@"%@ Got “%@”.", message, name]);
}

static void TestSuggestedFilename(void) {
    ExpectFilename(@"\n \t\r\n  Weekend plans  \nFind a café", @"txt", @"Weekend plans.txt",
                   @"The first nonblank line is trimmed and used as the name.");
    ExpectFilename(@"Weekend plans", @"md", @"Weekend plans.md", @"The name keeps the chosen extension.");
    ExpectFilename(@"Notes 12/25: draft", @"txt", @"Notes 12-25-draft.txt", @"Slashes and colons are replaced.");
    ExpectFilename(@"One\ttwo", @"txt", @"One-two.txt", @"Control characters are replaced.");
    ExpectFilename(@"...To be continued...", @"txt", @"To be continued.txt", @"Dots at either end are dropped.");
    ExpectFilename(@"Version 1.2", @"txt", @"Version 1.2.txt", @"Dots inside the name are kept.");
    ExpectFilename(@"todo.TXT", @"txt", @"todo.txt", @"A line ending in the extension doesn’t repeat it.");
    ExpectFilename(@"readme.md", @"txt", @"readme.txt", @"A different note extension is replaced.");
    ExpectFilename(@"report.txt.txt", @"txt", @"report.txt", @"Repeated extensions are collapsed.");
    ExpectFilename(@"notes.MD.markdown", @"md", @"notes.md", @"Repeated Markdown extensions are case insensitive.");
    for (NSString *blank in @[@"", @" \n\t\n", @"/ : /\nSecond line", @"..."]) {
        ExpectFilename(blank, @"txt", @"Untitled.txt", @"A line with no usable name falls back to Untitled.");
    }

    NSString *family = @"👨‍👩‍👧‍👦";
    NSString *start = [@"" stringByPaddingToLength:60 withString:@"a" startingAtIndex:0];
    ExpectFilename([start stringByAppendingString:@".txt extra"], @"txt", [start stringByAppendingString:@".txt"],
                   @"Shortening a line can expose an extension at the limit.");
    ExpectFilename([start stringByAppendingString:@".md more"], @"md", [start stringByAppendingString:@".md"],
                   @"Trimming a shortened line can expose a Markdown extension.");
    ExpectFilename([start stringByAppendingString:@"b.txt"], @"txt", [start stringByAppendingString:@"b.txt"],
                   @"An existing extension across the limit isn't cut in half.");
    ExpectFilename([NSString stringWithFormat:@"%@%@ picnic", start, family], @"txt", [start stringByAppendingString:@".txt"],
                   @"A long line is cut without splitting an emoji.");
    ExpectFilename([family stringByAppendingString:@" picnic"], @"md", [family stringByAppendingString:@" picnic.md"],
                   @"Emoji are kept in a short name.");
    puts("PASS suggested filenames");
}

static NSURL *ExportTestFolder(void) {
    NSFileManager *manager = NSFileManager.defaultManager;
    NSURL *folder = [manager.temporaryDirectory URLByAppendingPathComponent:NSUUID.UUID.UUIDString isDirectory:YES];
    Expect([manager createDirectoryAtURL:folder withIntermediateDirectories:YES attributes:nil error:NULL], @"Create a folder.");
    return folder;
}

static NPNote *DraftWithText(NSString *text) {
    NPNote *note = [NPNote new];
    note.text = text;
    note.dirty = YES;
    return note;
}

static NSString *ExportedText(NSURL *folder, NSString *name) {
    return [NSString stringWithContentsOfURL:[folder URLByAppendingPathComponent:name] encoding:NSUTF8StringEncoding error:NULL];
}

static NSArray<NSString *> *ExportedNames(NPNoteExport *result) {
    return [result.exportedFiles valueForKey:@"lastPathComponent"];
}

static void TestNoteExport(void) {
    NSFileManager *manager = NSFileManager.defaultManager;
    NSURL *source = ExportTestFolder(), *folder = ExportTestFolder();
    NSURL *file = [source URLByAppendingPathComponent:@"plan.txt"];
    NSURL *list = [source URLByAppendingPathComponent:@"list.md"];
    NSURL *unopened = [source URLByAppendingPathComponent:@"log.txt"];
    NSData *fileContents = [@"\uFEFFOne\r\nTwo\r\n" dataUsingEncoding:NSUTF8StringEncoding];
    NSString *listSource = @"* [ ] Milk\n* [x] Bread\n\n**Soon**";
    Expect([fileContents writeToURL:file atomically:YES] &&
           [[listSource dataUsingEncoding:NSUTF8StringEncoding] writeToURL:list atomically:YES] &&
           [[@"Old" dataUsingEncoding:NSUTF8StringEncoding] writeToURL:unopened atomically:YES], @"Create note files.");
    Expect([[@"Keep me" dataUsingEncoding:NSUTF8StringEncoding]
            writeToURL:[folder URLByAppendingPathComponent:@"Groceries.txt"] atomically:YES], @"Create a file in the way.");

    NPNote *edited = [NPNote new], *checklist = [NPNote new], *deferred = [NPNote new];
    Expect([edited readFileFromURL:file error:NULL] == NPFileReadUpdated &&
           [checklist readFileFromURL:list error:NULL] == NPFileReadUpdated &&
           [checklist useMarkdownRepresentation:NPMarkdownFormatted readOriginalSource:nil] &&
           [deferred readFileFromURL:unopened error:NULL] == NPFileReadUpdated, @"Open the files.");
    edited.text = [edited.text stringByAppendingString:@"Three\n"];
    edited.dirty = YES;
    deferred.needsFileRefresh = YES;
    Expect([[@"New" dataUsingEncoding:NSUTF8StringEncoding] writeToURL:unopened atomically:YES], @"Change an unopened file.");

    NPNote *pinned = DraftWithText(@"Groceries\nApples");
    pinned.pinned = YES;
    NPNote *styled = DraftWithText(@"");
    NSMutableAttributedString *document = NPDecodeMarkdown(@"# Trip\n\n- [x] Pack **light**", NULL);
    styled.text = document.string;
    styled.formatting = NPFormattingSnapshot(document, NPBlockBody);
    NPSession *session = [NPSession new];
    [session.notes addObjectsFromArray:@[edited, checklist, deferred, DraftWithText(@"Groceries\nPears"), styled, pinned]];
    session.selectedID = checklist.identifier;
    NSURL *sessionURL = [source URLByAppendingPathComponent:@"session.json"];
    Expect([session writeToURL:sessionURL error:NULL], @"Save the session before exporting.");
    NSData *savedSession = [NSData dataWithContentsOfURL:sessionURL];

    NPNoteExport *result = NPExportNotes([session notesInTabOrderWithPinning:YES], folder, NPMarkdownFormatted);
    NSArray *names = @[@"Groceries 2.txt", @"plan.txt", @"list.md", @"log.txt", @"Groceries 3.txt", @"Trip.md"];
    Expect([ExportedNames(result) isEqualToArray:names] && !result.skippedNotes.count,
           [NSString stringWithFormat:@"Every open note gets its own file. Got %@.", ExportedNames(result)]);
    Expect([ExportedText(folder, @"Groceries.txt") isEqualToString:@"Keep me"], @"A file already in the folder is left alone.");
    Expect([ExportedText(folder, @"Groceries 2.txt") isEqualToString:@"Groceries\nApples"] &&
           [ExportedText(folder, @"Groceries 3.txt") isEqualToString:@"Groceries\nPears"], @"Matching titles keep their own text.");
    Expect([[NSData dataWithContentsOfURL:[folder URLByAppendingPathComponent:@"plan.txt"]]
            isEqualToData:[@"\uFEFFOne\r\nTwo\r\nThree\r\n" dataUsingEncoding:NSUTF8StringEncoding]],
           @"The copy has unsaved edits and the file's line endings and byte-order mark.");
    Expect([ExportedText(folder, @"list.md") isEqualToString:listSource], @"An unedited Markdown file keeps its source.");
    Expect([ExportedText(folder, @"log.txt") isEqualToString:@"New"], @"An unopened tab exports the current file.");
    NSString *trip = ExportedText(folder, @"Trip.md");
    Expect([trip containsString:@"# Trip"] && [trip containsString:@"[x] Pack **light**"], @"A formatted draft is exported as Markdown.");

    Expect([[NSData dataWithContentsOfURL:file] isEqualToData:fileContents], @"The original file is unchanged.");
    Expect([session writeToURL:sessionURL error:NULL] &&
           [[NSJSONSerialization JSONObjectWithData:[NSData dataWithContentsOfURL:sessionURL] options:0 error:NULL]
            isEqual:[NSJSONSerialization JSONObjectWithData:savedSession options:0 error:NULL]] &&
           deferred.needsFileRefresh && [deferred.text isEqualToString:@"Old"], @"Exporting doesn't change the session.");

    result = NPExportNotes(@[edited], source, NPMarkdownFormatted);
    Expect([ExportedNames(result) isEqualToArray:@[@"plan 2.txt"]] &&
           [[NSData dataWithContentsOfURL:file] isEqualToData:fileContents], @"Exporting beside the original doesn't replace it.");
    [manager removeItemAtURL:source error:NULL];
    [manager removeItemAtURL:folder error:NULL];
    puts("PASS note export");
}

static void TestNoteExportFilenames(void) {
    NSFileManager *manager = NSFileManager.defaultManager;
    NSURL *folder = ExportTestFolder(), *source = ExportTestFolder();
    NSArray *drafts = @[DraftWithText(@""), DraftWithText(@" \n"), DraftWithText(@"../../etc: x"), DraftWithText(@"todo.txt"),
                        DraftWithText(@"todo"), DraftWithText(@"Caf\u00e9"), DraftWithText(@"Cafe\u0301")];
    NSArray *names = ExportedNames(NPExportNotes(drafts, folder, NPMarkdownFormatted));
    Expect([[names subarrayWithRange:NSMakeRange(0, 5)]
            isEqualToArray:@[@"Untitled.txt", @"Untitled 2.txt", @"-..-etc-x.txt", @"todo.txt", @"todo 2.txt"]] &&
           [names[6] hasSuffix:@" 2.txt"], [NSString stringWithFormat:@"Blank, unsafe, and matching titles are handled. Got %@.", names]);
    Expect([manager contentsOfDirectoryAtURL:folder includingPropertiesForKeys:nil options:0 error:NULL].count == drafts.count,
           @"Every draft is written inside the folder.");

    BOOL caseSensitive = ![manager fileExistsAtPath:[folder URLByAppendingPathComponent:@"TODO.txt"].path];
    NPNoteExport *variant = NPExportNotes(@[DraftWithText(@"TODO")], folder, NPMarkdownFormatted);
    Expect([variant.exportedFiles.firstObject.lastPathComponent isEqualToString:caseSensitive ? @"TODO.txt" : @"TODO 3.txt"] &&
           [ExportedText(folder, @"todo.txt") isEqualToString:@"todo.txt"],
           @"Case variants follow the destination volume's naming rules without overwriting a note.");

    NSURL *link = [folder URLByAppendingPathComponent:@"Linked.txt"];
    NSURL *target = [source URLByAppendingPathComponent:@"target.txt"];
    Expect([manager createSymbolicLinkAtURL:link withDestinationURL:target error:NULL] &&
           [manager createDirectoryAtURL:[folder URLByAppendingPathComponent:@"Folder.txt"]
             withIntermediateDirectories:NO attributes:nil error:NULL], @"Create a dangling link and a folder.");
    names = ExportedNames(NPExportNotes(@[DraftWithText(@"Linked"), DraftWithText(@"Folder")], folder, NPMarkdownFormatted));
    Expect([names isEqualToArray:@[@"Linked 2.txt", @"Folder 2.txt"]] && ![manager fileExistsAtPath:target.path],
           @"Links and folders with the same name are left alone.");

    NSString *stem = [@"" stringByPaddingToLength:251 withString:@"a" startingAtIndex:0];
    NSURL *file = [source URLByAppendingPathComponent:[stem stringByAppendingString:@".txt"]];
    NPNote *note = [NPNote new];
    Expect([[@"Long" dataUsingEncoding:NSUTF8StringEncoding] writeToURL:file atomically:NO] &&
           [note readFileFromURL:file error:NULL] == NPFileReadUpdated, @"Open a file with the longest name.");
    names = ExportedNames(NPExportNotes(@[note, note], folder, NPMarkdownFormatted));
    Expect([names isEqualToArray:@[file.lastPathComponent, [[stem substringToIndex:249] stringByAppendingString:@" 2.txt"]]],
           @"A number still fits when the name is as long as it can be.");

    NSMutableAttributedString *bold = NPDecodeMarkdown(@"**Bold**", NULL);
    note.filePath = [source URLByAppendingPathComponent:@"styled.v2.txt"].path;
    note.text = bold.string;
    note.formatting = NPFormattingSnapshot(bold, NPBlockBody);
    NPExportNotes(@[note], folder, NPMarkdownFormatted);
    Expect([ExportedText(folder, @"styled.v2.md") isEqualToString:@"**Bold**"],
           @"Formatting added to a plain-text file is kept in a Markdown copy.");
    NSString *longName = [stem stringByAppendingString:@"xxxx"];
    note.filePath = [source URLByAppendingPathComponent:longName].path;
    NPNoteExport *formatted = NPExportNotes(@[note], folder, NPMarkdownFormatted);
    Expect(formatted.exportedFiles.count == 1 &&
           [formatted.exportedFiles.firstObject.lastPathComponent isEqualToString:
               [[longName substringToIndex:252] stringByAppendingString:@".md"]] &&
           [ExportedText(folder, formatted.exportedFiles.firstObject.lastPathComponent) isEqualToString:@"**Bold**"],
           @"Make room for the Markdown extension even on the first copy.");
    [manager removeItemAtURL:folder error:NULL];
    [manager removeItemAtURL:source error:NULL];
    puts("PASS note export filenames");
}

static void TestExportMissingOriginal(void) {
    NSFileManager *manager = NSFileManager.defaultManager;
    NSURL *folder = ExportTestFolder();
    NSURL *original = [folder URLByAppendingPathComponent:@"Plan.txt"];
    NPNote *restored = [NPNote new];
    Expect([@"Original" writeToURL:original atomically:YES encoding:NSUTF8StringEncoding error:NULL] &&
           [restored readFileFromURL:original error:NULL] == NPFileReadUpdated &&
           [manager removeItemAtURL:original error:NULL], @"Remove a file after the session has read it.");
    restored.needsFileRefresh = YES;
    NPNoteExport *result = NPExportNotes(@[DraftWithText(@"Plan\nDraft"), restored], folder, NPMarkdownFormatted);
    Expect(![manager fileExistsAtPath:original.path] && !result.skippedNotes.count &&
           [ExportedText(folder, @"Plan 2.txt") isEqualToString:@"Plan\nDraft"] &&
           [ExportedText(folder, @"Plan 3.txt") isEqualToString:@"Original"],
           [NSString stringWithFormat:@"Reserve the missing original and keep both tabs' contents. Got %@ and %@.",
                                      ExportedNames(result), ExportedText(folder, @"Plan 2.txt")]);
    [manager removeItemAtURL:folder error:NULL];
}

static void TestNoteExportFailures(void) {
    NSFileManager *manager = NSFileManager.defaultManager;
    NSURL *folder = ExportTestFolder();
    unichar halfEmoji = 0xD83D;
    NSString *broken = [@"Broken\n" stringByAppendingString:[NSString stringWithCharacters:&halfEmoji length:1]];
    NSArray *notes = @[DraftWithText(@"First"), DraftWithText(broken), DraftWithText(@"Last")];
    NPNoteExport *result = NPExportNotes(notes, folder, NPMarkdownFormatted);
    Expect([ExportedNames(result) isEqualToArray:@[@"First.txt", @"Last.txt"]] && result.skippedNotes.count == 1 &&
           [result.skippedNotes.firstObject hasPrefix:@"Broken.txt: "], @"One failure doesn't stop the other notes.");
    Expect([result.summary containsString:@"2 of 3"] && [result.details containsString:@"Broken.txt"] &&
           [result.details containsString:@"First.txt"] && [result.details containsString:@"Last.txt"],
           @"The report names both skipped and exported notes.");

    NSURL *missing = [folder URLByAppendingPathComponent:@"missing" isDirectory:YES];
    result = NPExportNotes(notes, missing, NPMarkdownFormatted);
    Expect(!result.exportedFiles.count && result.skippedNotes.count == 3 && ![manager fileExistsAtPath:missing.path],
           @"A folder that has gone away is reported and not recreated.");

    // A file size limit stops the write partway, like a full disk.
    struct rlimit original, limited;
    getrlimit(RLIMIT_FSIZE, &original);
    limited = original;
    limited.rlim_cur = 1024;
    void (*handler)(int) = signal(SIGXFSZ, SIG_IGN);
    setrlimit(RLIMIT_FSIZE, &limited);
    NSString *large = [@"Large\n" stringByPaddingToLength:4096 withString:@"text " startingAtIndex:0];
    result = NPExportNotes(@[DraftWithText(large)], folder, NPMarkdownFormatted);
    setrlimit(RLIMIT_FSIZE, &original);
    signal(SIGXFSZ, handler);
    Expect(result.skippedNotes.count == 1 && ![manager fileExistsAtPath:[folder URLByAppendingPathComponent:@"Large.txt"].path],
           @"A write that stops partway doesn't leave a file behind.");
    [manager removeItemAtURL:folder error:NULL];
    puts("PASS note export failures");
}

static void TestSettingsDefaults(void) {
    NSString *suite = [@"org.example.notepad.defaults-tests." stringByAppendingString:NSUUID.UUID.UUIDString];
    NSUserDefaults *defaults = [[NSUserDefaults alloc] initWithSuiteName:suite];
    NPRegisterSettingsDefaults(defaults);
    Expect(![defaults boolForKey:NPMarkdownDefaultsKey] && ![defaults boolForKey:NPCheckboxesDefaultsKey] &&
           ![defaults boolForKey:NPSortCompletedDefaultsKey] &&
           ![defaults boolForKey:NPSpellCheckDefaultsKey] &&
           [[defaults objectForKey:NPReorderChecklistItemsDefaultsKey] isEqual:@NO] &&
           [[defaults objectForKey:NPSuggestFilenamesDefaultsKey] isEqual:@NO] &&
           [[defaults objectForKey:NPExportNotesDefaultsKey] isEqual:@NO] &&
           [[defaults objectForKey:NPShowTabsInSidebarDefaultsKey] isEqual:@NO] &&
           [[defaults objectForKey:NPAlwaysOnTopDefaultsKey] isEqual:@NO] &&
           [[defaults objectForKey:NPPinTabsDefaultsKey] isEqual:@NO] &&
           [[defaults objectForKey:NPDuplicateTabsDefaultsKey] isEqual:@NO] &&
           [[defaults objectForKey:NPRenameTabsDefaultsKey] isEqual:@NO] &&
           [[defaults objectForKey:NPSearchAcrossNotesDefaultsKey] isEqual:@NO] &&
           [[defaults objectForKey:NPClickablePastedURLsDefaultsKey] isEqual:@NO] &&
           [[defaults objectForKey:NPLineNumbersDefaultsKey] isEqual:@NO] &&
           [[defaults objectForKey:NPTextCountDefaultsKey] isEqual:@NO] &&
           [[defaults objectForKey:NPInsertDateTimeDefaultsKey] isEqual:@NO] &&
           [[defaults objectForKey:NPKanbanEnabledDefaultsKey] isEqual:@NO],
           @"Feature settings default to off.");
    Expect([defaults integerForKey:NPThemeDefaultsKey] == NPThemeSystem &&
           [defaults integerForKey:NPFontDefaultsKey] == NPFontSystem, @"Appearance defaults to the system.");
    Expect([NPSession new].wrapsLines, @"Word wrap is on for a new session.");
    Expect([defaults boolForKey:NPRestoreTabsDefaultsKey] &&
           ![defaults persistentDomainForName:suite][NPRestoreTabsDefaultsKey],
           @"Automatic tab restore is on when there is no saved preference.");
    Expect([defaults boolForKey:NPDragToReorderTabsDefaultsKey] &&
           ![defaults persistentDomainForName:suite][NPDragToReorderTabsDefaultsKey],
           @"Tab dragging is on when there is no saved preference.");

    [defaults setBool:NO forKey:NPRestoreTabsDefaultsKey];
    [defaults setBool:NO forKey:NPDragToReorderTabsDefaultsKey];
    NSUserDefaults *reopened = [[NSUserDefaults alloc] initWithSuiteName:suite];
    NPRegisterSettingsDefaults(reopened);
    Expect(![reopened boolForKey:NPRestoreTabsDefaultsKey] &&
           ![reopened boolForKey:NPDragToReorderTabsDefaultsKey],
           @"Registering the defaults on relaunch preserves explicit opt-outs.");
    [reopened removePersistentDomainForName:suite];
    Expect([reopened boolForKey:NPRestoreTabsDefaultsKey] &&
           [reopened boolForKey:NPDragToReorderTabsDefaultsKey],
           @"Removing saved preferences restores the defaults.");
    puts("PASS settings defaults");
}

static void TestNoteSearch(void) {
    NPNote *unrelated = [NPNote new];
    unrelated.text = @"Shopping\nCoffee and tea";
    NPNote *titleOnly = [NPNote new];
    titleOnly.filePath = @"/tmp/Invoice checklist.md";
    titleOnly.text = @"Paid in full.";
    NPNote *bodyOnly = [NPNote new];
    bodyOnly.filePath = @"/tmp/Accounts.txt";
    bodyOnly.text = @"📌 Cafe\u0301 invoice, INVOICE\nUnpaid InVoIcE today";
    NPNote *titleAndBody = [NPNote new];
    titleAndBody.text = @"\n  Invoice archive  \n🔖 Invoice sent";
    NSArray<NPNote *> *notes = @[unrelated, titleOnly, bodyOnly, titleAndBody];

    Expect(NPSearchNotes(notes, @" \n\t ").count == 0 && NPSearchNotes(notes, @"no such word").count == 0,
           @"Empty queries and queries without a match return no notes.");
    NSArray<NPNoteSearchGroup *> *groups = NPSearchNotes(notes, @"  iNvOiC \n");
    Expect([[groups valueForKey:@"note"] isEqualToArray:@[titleOnly, bodyOnly, titleAndBody]],
           @"Trimmed partial queries find matching notes in the order of their tabs.");
    NPNoteSearchGroup *titleGroup = groups[0];
    NPNoteSearchGroup *bodyGroup = groups[1];
    NPNoteSearchGroup *bothGroup = groups[2];
    Expect(titleGroup.titleMatched && [titleGroup.title isEqualToString:@"Invoice checklist.md"] &&
           NSEqualRanges(titleGroup.titleMatchRange, NSMakeRange(0, 6)) && !titleGroup.matches.count,
           @"A saved file name can match even when its body does not.");
    Expect(!bodyGroup.titleMatched && bodyGroup.titleMatchRange.location == NSNotFound &&
           [bodyGroup.title isEqualToString:@"Accounts.txt"] && bodyGroup.matches.count == 3,
           @"One group contains every body occurrence while identifying the note by its title.");
    Expect(bothGroup.titleMatched && [bothGroup.title isEqualToString:@"Invoice archive"] &&
           NSEqualRanges(bothGroup.titleMatchRange, NSMakeRange(0, 6)) && bothGroup.matches.count == 2,
           @"The first nonempty draft line supplies the title, and its body occurrences are still searchable.");
    NSArray<NSString *> *matchedText = @[@"invoic", @"INVOIC", @"InVoIc"];
    for (NSUInteger index = 0; index < matchedText.count; index++) {
        NPNoteSearchMatch *match = bodyGroup.matches[index];
        NSString *text = matchedText[index];
        Expect(NSEqualRanges(match.range, [bodyOnly.text rangeOfString:text]),
               @"Partial matches keep their exact UTF-16 range after emoji and combining characters.");
        Expect(match.excerptMatchRange.location != NSNotFound && NSMaxRange(match.excerptMatchRange) <= match.excerpt.length &&
               [[match.excerpt substringWithRange:match.excerptMatchRange] isEqualToString:text] &&
               [match.excerpt rangeOfCharacterFromSet:NSCharacterSet.newlineCharacterSet].location == NSNotFound,
               @"Each one-line excerpt has a range for its exact, case-preserving highlight.");
    }
    NSArray<NPNoteSearchMatch *> *phraseMatches = NPSearchNotes(@[bodyOnly], @"UNPAID INVOICE").firstObject.matches;
    Expect(phraseMatches.count == 1 && NSEqualRanges(phraseMatches.firstObject.range, [bodyOnly.text rangeOfString:@"Unpaid InVoIcE"]),
           @"A phrase matches and selects its full range, including the space between words.");

    NPNote *sentences = [NPNote new];
    sentences.text = @"Budget draft\nPrior sentence. One invoice and another invoice! Next sentence.";
    NSArray<NPNoteSearchMatch *> *sentenceMatches = NPSearchNotes(@[sentences], @"invoice").firstObject.matches;
    NSString *sentence = @"One invoice and another invoice!";
    Expect(sentenceMatches.count == 2 && [sentenceMatches[0].excerpt isEqualToString:sentence] &&
           [sentenceMatches[1].excerpt isEqualToString:sentence],
           @"Both occurrences use the containing sentence without the surrounding sentences.");
    Expect(NSEqualRanges(sentenceMatches[0].excerptMatchRange, [sentence rangeOfString:@"invoice"]) &&
           NSEqualRanges(sentenceMatches[1].excerptMatchRange, [sentence rangeOfString:@"invoice" options:NSBackwardsSearch]) &&
           NSEqualRanges(sentenceMatches[0].range, [sentences.text rangeOfString:@"invoice"]) &&
           NSEqualRanges(sentenceMatches[1].range, [sentences.text rangeOfString:@"invoice" options:NSBackwardsSearch]),
           @"Repeats in one sentence have distinct highlights and distinct jump destinations.");

    NPNoteSearchMatch *accent = NPSearchNotes(@[bodyOnly], @"CAFÉ").firstObject.matches.firstObject;
    Expect(accent && NSEqualRanges(accent.range, [bodyOnly.text rangeOfString:@"Cafe\u0301"]) &&
           accent.excerptMatchRange.location != NSNotFound && NSMaxRange(accent.excerptMatchRange) <= accent.excerpt.length &&
           [[accent.excerpt substringWithRange:accent.excerptMatchRange] isEqualToString:@"Cafe\u0301"],
           @"A composed query matches decomposed text and highlights the original UTF-16 sequence.");

    NPNoteSearchMatch *multiline = NPSearchNotes(@[bodyOnly], @"INVOICE\nUnpaid").firstObject.matches.firstObject;
    Expect(multiline && NSEqualRanges(multiline.range, [bodyOnly.text rangeOfString:@"INVOICE\nUnpaid"]) &&
           multiline.excerptMatchRange.location != NSNotFound &&
           NSMaxRange(multiline.excerptMatchRange) <= multiline.excerpt.length &&
           [[multiline.excerpt substringWithRange:multiline.excerptMatchRange] isEqualToString:@"INVOICE Unpaid"],
           @"A multiline phrase keeps the source range and a one-line highlight.");

    NPNote *overlap = [NPNote new];
    overlap.text = @"banana";
    NSArray<NPNoteSearchMatch *> *overlapping = NPSearchNotes(@[overlap], @"ana").firstObject.matches;
    Expect(overlapping.count == 2 && NSEqualRanges(overlapping[0].range, NSMakeRange(1, 3)) &&
           NSEqualRanges(overlapping[1].range, NSMakeRange(3, 3)), @"Overlapping matches are both found.");

    NPNote *markdown = [NPNote new];
    markdown.text = @"# Heading\n\n**invoice**";
    NPNoteSearchGroup *displayed = NPSearchNotesWithText(@[markdown], @"invoice", ^NSString *(NPNote *note) {
        return NPDecodeMarkdownWithListLevel(note.text, NULL, NULL).string;
    }).firstObject;
    Expect(displayed.note == markdown && displayed.matches.firstObject.range.location < [markdown.text rangeOfString:@"invoice"].location &&
           [markdown.text hasPrefix:@"#"], @"Search can use displayed Markdown offsets while preserving the source note.");

    NPNote *unicode = [NPNote new];
    NSString *emoji = @"👩🏽‍💻";
    unicode.text = [NSString stringWithFormat:@"%@ found it\n%@ again", emoji, emoji];
    NSArray<NPNoteSearchMatch *> *emojiMatches = NPSearchNotes(@[unicode], emoji).firstObject.matches;
    NSRange firstEmoji = [unicode.text rangeOfString:emoji];
    NSRange lastEmoji = [unicode.text rangeOfString:emoji options:NSBackwardsSearch];
    Expect(emojiMatches.count == 2 && NSEqualRanges(emojiMatches[0].range, firstEmoji) &&
           NSEqualRanges(emojiMatches[1].range, lastEmoji), @"Composed emoji matches span each complete character.");

    NPNote *longNote = [NPNote new];
    NSString *padding = [@"" stringByPaddingToLength:300 withString:@"x" startingAtIndex:0];
    longNote.text = [NSString stringWithFormat:@"%@ before marker after %@", padding, padding];
    NPNoteSearchMatch *trimmed = NPSearchNotes(@[longNote], @"marker").firstObject.matches.firstObject;
    Expect(trimmed.excerpt.length < 140 && [trimmed.excerpt containsString:@"before marker after"] &&
           [trimmed.excerpt hasPrefix:@"…"] && [trimmed.excerpt hasSuffix:@"…"] &&
           trimmed.excerptMatchRange.location != NSNotFound && NSMaxRange(trimmed.excerptMatchRange) <= trimmed.excerpt.length &&
           [[trimmed.excerpt substringWithRange:trimmed.excerptMatchRange] isEqualToString:@"marker"],
           @"Truncated sentences keep surrounding context and map the highlight past the ellipsis.");
    NPNote *empty = [NPNote new];
    NPNoteSearchGroup *untitled = NPSearchNotes(@[empty], @"untit").firstObject;
    Expect([NPNoteTitle(empty) isEqualToString:@"Untitled"] && untitled.titleMatched && !untitled.matches.count,
           @"Untitled notes can be found by the title shown in the tab.");
    puts("PASS note search");
}

static void TestNoteSearchPages(void) {
    NPNote *first = [NPNote new];
    first.filePath = @"/tmp/banana.txt";
    first.text = @"The banana and another banana are ripe.";
    NPNote *second = [NPNote new];
    second.filePath = @"/tmp/Other.md";
    second.text = @"# **banana**";
    second.markdownMode = NPMarkdownLiteralText;
    [second useMarkdownRepresentation:NPMarkdownFormatted readOriginalSource:nil];
    NSArray<NPNoteSearchSource *> *sources = @[
        [[NPNoteSearchSource alloc] initWithNote:first text:first.text],
        [[NPNoteSearchSource alloc] initWithNote:second text:second.text],
    ];
    NSArray<NPNoteSearchGroup *> *full = NPSearchNotes(@[first, second], @"ana");
    first.text = @"Changed after starting the search";
    first.filePath = @"/tmp/Changed.txt";
    second.text = @"Different text";

    NPNoteSearchCursor *initial = [NPNoteSearchCursor new];
    NPNoteSearchPage *page = NPSearchNotesPage(sources, @"ana", initial, 2, nil);
    Expect(page.groups.count == 1 && page.groups.firstObject.note == first && page.groups.firstObject.titleMatched &&
           [page.groups.firstObject.title isEqualToString:@"banana.txt"] && page.groups.firstObject.matches.count == 1,
           @"Search pages use captured text and file names and count selectable matches toward the page limit.");

    NSMutableArray<NPNoteSearchMatch *> *matches = [NSMutableArray array];
    NSUInteger pageCount = 0;
    for (; page && pageCount < 10; pageCount++) {
        for (NPNoteSearchGroup *group in page.groups) [matches addObjectsFromArray:group.matches];
        page = page.nextCursor ? NPSearchNotesPage(sources, @"ana", page.nextCursor, 2, nil) : nil;
    }
    NSMutableArray<NPNoteSearchMatch *> *allMatches = [NSMutableArray array];
    for (NPNoteSearchGroup *group in full) [allMatches addObjectsFromArray:group.matches];
    Expect(pageCount == 4 && matches.count == allMatches.count &&
           [[matches valueForKey:@"range"] isEqual:[allMatches valueForKey:@"range"]] &&
           [[matches valueForKey:@"excerpt"] isEqual:[allMatches valueForKey:@"excerpt"]],
           @"Paging preserves overlapping occurrences, Markdown display offsets, and sentence excerpts.");

    NPNoteSearchPage *previous = NPSearchNotesPage(sources, @"ana", initial, 2, nil);
    Expect(previous.nextCursor && previous.groups.firstObject.titleMatched &&
           NSEqualRanges(previous.groups.firstObject.matches.firstObject.range, allMatches.firstObject.range),
           @"A previous page can be loaded again from the same cursor.");

    NPNote *large = [NPNote new];
    large.filePath = @"/tmp/System log.txt";
    large.text = [@"" stringByPaddingToLength:8 * 1024 * 1024 withString:@"Audit entry. Next invoice.\n" startingAtIndex:0];
    NSArray<NPNoteSearchSource *> *largeSource = @[
        [[NPNoteSearchSource alloc] initWithNote:large text:large.text],
    ];
    NPNoteSearchPage *firstBatch = NPSearchNotesPage(largeSource, @"a", initial, 150, nil);
    Expect(firstBatch.groups.firstObject.matches.count == 150 && firstBatch.nextCursor,
           @"A frequent match in a large note produces a bounded first page with a continuation.");
    __block NSUInteger checks = 0;
    NPNoteSearchPage *cancelled = NPSearchNotesPage(largeSource, @"a", initial, 150, ^BOOL{
        return ++checks > 5;
    });
    Expect(!cancelled, @"Cancelling an active search abandons the page before it can be shown.");
    puts("PASS paged note search");
}

static void TestNoteSearchResults(void) {
    NPNote *file = [NPNote new];
    file.filePath = @"/tmp/Invoice register.txt";
    file.text = @"Quarterly totals.";
    NPNote *draft = [NPNote new];
    draft.text = @"Draft\nOne invoice and a second invoice. One more invoice in another sentence. Last invoice.";
    NSArray<NPNoteSearchGroup *> *groups = NPSearchNotes(@[file, draft], @"invoice");

    __block NPNote *openedNote;
    __block NPNoteSearchMatch *openedMatch;
    NPNoteSearchResults *results = [[NPNoteSearchResults alloc] initWithOpenResult:^(NPNote *note, NPNoteSearchMatch *match) {
        openedNote = note;
        openedMatch = match;
    }];
    NSWindow *window = [[NSWindow alloc] initWithContentRect:NSMakeRect(0, 0, 330, 86)
                                                   styleMask:NSWindowStyleMaskTitled
                                                     backing:NSBackingStoreBuffered defer:NO];
    window.releasedWhenClosed = NO;
    window.contentViewController = results;
    [window setContentSize:NSMakeSize(330, 86)];
    [results showGroups:groups];
    [window.contentView layoutSubtreeIfNeeded];

    NSTableView *table = results.table;
    NSTableColumn *column = table.tableColumns.firstObject;
    NSTableCellView *titleCell = (NSTableCellView *)[table.delegate tableView:table viewForTableColumn:column row:0];
    NSAttributedString *title = titleCell.textField.attributedStringValue;
    Expect([title.string isEqualToString:@"Invoice register.txt"] &&
           [title attribute:NSBackgroundColorAttributeName atIndex:0 effectiveRange:NULL],
           @"The matching filename is displayed with a highlighted title match.");

    for (NSUInteger index = 0; index < 2; index++) {
        NSTableCellView *cell = (NSTableCellView *)[table.delegate tableView:table viewForTableColumn:column row:2 + index];
        NSAttributedString *excerpt = cell.textField.attributedStringValue;
        NPNoteSearchMatch *match = groups[1].matches[index];
        NSRange highlight = NSMakeRange(NSNotFound, 0);
        Expect([excerpt.string isEqualToString:match.excerpt] &&
               [excerpt attribute:NSBackgroundColorAttributeName atIndex:match.excerptMatchRange.location effectiveRange:&highlight] &&
               NSEqualRanges(highlight, match.excerptMatchRange) &&
               ![excerpt attribute:NSBackgroundColorAttributeName
                            atIndex:groups[1].matches[1 - index].excerptMatchRange.location effectiveRange:NULL],
               @"Each repeated result highlights only the occurrence it opens.");
    }

    [results openSelectedResult];
    Expect(openedNote == file && openedMatch == nil, @"Return falls back to the first selectable result.");
    [results moveSelectionBy:1];
    Expect(table.selectedRow == 2, @"Down skips the nonmatching note heading.");
    [results moveSelectionBy:1];
    [results openSelectedResult];
    Expect(table.selectedRow == 3 && openedNote == draft && openedMatch == groups[1].matches[1],
           @"The next match in the same sentence opens its own editor occurrence.");
    [results moveSelectionBy:-1];
    [results moveSelectionBy:-1];
    Expect(table.selectedRow == 0, @"Up also skips the nonmatching note heading.");

    [results showGroups:groups];
    [results moveSelectionBy:-1];
    NSScrollView *scroll = table.enclosingScrollView;
    Expect(scroll.hasVerticalScroller && scroll.verticalScroller.controlSize == NSControlSizeSmall && scroll.autohidesScrollers,
           @"Search results use the same thin, automatically hidden scrollbar as the note editor.");
    NSRect selectedFrame = [table rectOfRow:table.selectedRow];
    Expect(table.selectedRow == 5 && NSMinY(scroll.documentVisibleRect) > 0 &&
           NSIntersectsRect(scroll.documentVisibleRect, selectedFrame),
           @"Arrow navigation scrolls the selected result into view.");

    __block NSUInteger previousActions = 0;
    __block NSUInteger nextActions = 0;
    [results showGroups:groups previousPage:^{ previousActions++; } nextPage:^{ nextActions++; }];
    [results moveSelectionBy:-1];
    [results openSelectedResult];
    [results moveSelectionBy:-1];
    [results openSelectedResult];
    Expect(nextActions == 1 && previousActions == 1, @"The keyboard can open both search page actions.");
    [results showSearching];
    [results openSelectedResult];
    NSTableCellView *pending = (NSTableCellView *)[table.delegate tableView:table viewForTableColumn:column row:0];
    Expect([pending.textField.stringValue isEqualToString:@"Searching notes…"] && nextActions == 1 && previousActions == 1,
           @"The search status clears stale rows and cannot be opened as a result.");

    NPNote *longDraft = [NPNote new];
    longDraft.text = @"Draft\nThe invoice includes the cost of repairs and the cost of restoring the items, plus a long and very useful set of notes.";
    [results showGroups:NPSearchNotes(@[longDraft], @"invoice")];
    [window setContentSize:NSMakeSize(280, 140)];
    [window.contentView layoutSubtreeIfNeeded];
    [results moveSelectionBy:1];
    NSTableCellView *wrapped = [table viewAtColumn:0 row:1 makeIfNecessary:YES];
    [wrapped layoutSubtreeIfNeeded];
    NSTextField *label = wrapped.textField;
    CGFloat labelWidth = NSWidth(label.bounds);
    NSSize needed = [label.cell cellSizeForBounds:NSMakeRect(0, 0, labelWidth, 1000)];
    Expect(labelWidth >= NSWidth(table.bounds) - 40 && needed.height > 20 && NSHeight(label.bounds) + 1 >= needed.height,
           @"A long sentence uses the narrow results width and wraps without clipping.");

    NPNote *titleDraft = [NPNote new];
    titleDraft.text = @"\n  Invoice checklist\nReview the invoice.\nUnrelated end.";
    NPNoteSearchSource *titleSource = [[NPNoteSearchSource alloc] initWithNote:titleDraft text:titleDraft.text];
    NPNoteSearchPage *titlePage = NPSearchNotesPage(@[titleSource], @"invoice", [NPNoteSearchCursor new], 1, nil);
    Expect(titlePage.nextCursor && !titlePage.groups.firstObject.matches.count,
           @"The title can be the last selectable result on a page.");
    [results showGroups:titlePage.groups];
    [results openSelectedResult];
    Expect(table.selectedRow == 0 && openedNote == titleDraft &&
           NSEqualRanges(openedMatch.range, [titleDraft.text rangeOfString:@"Invoice"]),
           @"Return on a matching draft title selects the actual text even when the excerpt is on the next page.");

    openedNote = nil;
    [results showGroups:@[]];
    [results moveSelectionBy:1];
    [results openSelectedResult];
    Expect(table.selectedRow == -1 && !openedNote, @"Empty results cannot be selected or opened.");
    [window close];
    puts("PASS note search results");
}

static NSFont *FontForWord(NPLiveEditor *editor, NSString *word) {
    NSRange range = [editor.string rangeOfString:word];
    return range.location == NSNotFound ? nil :
        [editor.textStorage attribute:NSFontAttributeName atIndex:range.location effectiveRange:NULL];
}

static void TestEditorFontChoice(NPLiveEditor *editor) {
    NSString *suite = NSUUID.UUID.UUIDString;
    NSUserDefaults *defaults = [[NSUserDefaults alloc] initWithSuiteName:suite];
    NPRegisterSettingsDefaults(defaults);
    NPSettingsViewController *settings = [[NPSettingsViewController alloc] initWithDefaults:defaults
        settingsChanged:^{ [editor configureTextSize:14 fontName:NPPreferredEditorFontName(defaults)]; }
        wordWrapChanged:^(BOOL wrap){}];
    [settings refreshWithWordWrap:NO];
    NSPopUpButton *picker = settings.fontPopup;
    Expect([picker.selectedItem.representedObject isEqual:@(NPFontSystem)] &&
           [NPPreferredEditorFontName(defaults) isEqual:@""], @"A fresh editor uses the System font.");
    NSString *family = @"Helvetica";
    NSInteger index = [picker indexOfItemWithRepresentedObject:family];
    Expect(index >= 0, @"The font picker offers the installed Helvetica family.");

    [editor configureMarkdownEnabled:YES checkboxesEnabled:NO sortCompletedTasks:NO];
    NPBlockStyle trailing;
    NSUInteger level;
    NSAttributedString *note = NPDecodeMarkdownWithListLevel(@"# Heading\nBody **bold** *italic* `code`", &trailing, &level);
    [editor loadDocument:note trailingBlock:trailing listLevel:level];
    NSRange selection = [editor.string rangeOfString:@"Body"];
    editor.selectedRange = selection;
    NSDictionary *snapshot = editor.formattingSnapshot;
    [picker selectItemAtIndex:index];
    [picker sendAction:picker.action to:picker.target];
    Expect([[defaults objectForKey:NPFontDefaultsKey] isEqual:family], @"Font choice persists by family name.");
    Expect([editor.string isEqual:note.string] && NSEqualRanges(editor.selectedRange, selection) &&
           [editor.formattingSnapshot isEqual:snapshot], @"Changing fonts preserves note text, selection and Markdown.");
    NSFont *body = FontForWord(editor, @"Body");
    NSFont *heading = FontForWord(editor, @"Heading");
    NSFontManager *manager = NSFontManager.sharedFontManager;
    Expect([body.familyName isEqual:family] && [heading.familyName isEqual:family] && heading.pointSize > body.pointSize,
           @"Body and heading adopt the chosen family and keep distinct sizes.");
    Expect(([manager traitsOfFont:FontForWord(editor, @"bold")] & NSBoldFontMask) != 0 &&
           ([manager traitsOfFont:FontForWord(editor, @"italic")] & NSItalicFontMask) != 0,
           @"Bold and italic remain distinct with the chosen font.");
    Expect([FontForWord(editor, @"code") isEqual:[NSFont monospacedSystemFontOfSize:14 weight:NSFontWeightRegular]],
           @"Inline code keeps its monospaced font.");

    NSUserDefaults *reopened = [[NSUserDefaults alloc] initWithSuiteName:suite];
    NPRegisterSettingsDefaults(reopened);
    NPSettingsViewController *restored = [[NPSettingsViewController alloc] initWithDefaults:reopened
        settingsChanged:^{} wordWrapChanged:^(BOOL wrap){}];
    [restored refreshWithWordWrap:NO];
    Expect([restored.fontPopup.selectedItem.representedObject isEqual:family] &&
           [[NSFont fontWithName:NPPreferredEditorFontName(reopened) size:14].familyName isEqual:family],
           @"Reopening Settings restores the editor's font family.");
    [reopened setInteger:NPFontMonospaced forKey:NPFontDefaultsKey];
    [restored refreshWithWordWrap:NO];
    Expect(NPPreferredEditorFontName(reopened) == nil &&
           [restored.fontPopup.selectedItem.representedObject isEqual:@(NPFontMonospaced)],
           @"The original numeric Monospaced preference still applies.");
    [reopened setInteger:NPFontComicSans forKey:NPFontDefaultsKey];
    [restored refreshWithWordWrap:NO];
    NSString *comic = NPComicSansFontName();
    id expected = comic ? [NSFont fontWithName:comic size:14].familyName : @(NPFontSystem);
    Expect([NPPreferredEditorFontName(reopened) isEqual:(comic ?: @"")] &&
           [restored.fontPopup.selectedItem.representedObject isEqual:expected],
           @"The original Comic Sans preference uses the font when installed and otherwise uses System.");
    for (id value in @[@"Missing font family for Notepad tests", @99]) {
        [reopened setObject:value forKey:NPFontDefaultsKey];
        [restored refreshWithWordWrap:NO];
        Expect([NPPreferredEditorFontName(reopened) isEqual:@""] &&
               [restored.fontPopup.selectedItem.representedObject isEqual:@(NPFontSystem)],
               @"An unavailable or unrecognized choice falls back to System in the editor and picker.");
    }
    [defaults removePersistentDomainForName:suite];
    [editor configureTextSize:14 fontName:@""];
    puts("PASS editor font choices");
}

static void TestBlankTabReuse(void) {
    NSString *directory = [NSTemporaryDirectory() stringByAppendingPathComponent:NSUUID.UUID.UUIDString];
    NSURL *url = [[NSURL fileURLWithPath:directory isDirectory:YES] URLByAppendingPathComponent:@"session.json"];
    NPSession *session = [NPSession new];
    NPNote *firstBlank = [NPNote new];
    NPNote *selectedBlank = [NPNote new];
    NPNote *emptyFile = [NPNote new];
    emptyFile.filePath = @"/tmp/empty.txt";
    NPNote *edited = [NPNote new];
    edited.dirty = YES;
    NPNote *draft = [NPNote new];
    draft.text = @"Keep this draft";
    [session.notes addObjectsFromArray:@[firstBlank, emptyFile, selectedBlank, edited, draft]];
    session.selectedID = selectedBlank.identifier;

    NSError *error = nil;
    Expect([session writeToURL:url error:&error], @"An older session with two spare tabs can be written.");
    NPSession *loaded = [NPSession loadFromURL:url error:&error];
    Expect(loaded != nil && loaded.notes.count == 4, @"Restoring a session coalesces untouched blank tabs.");
    NSArray *expected = @[emptyFile.identifier, selectedBlank.identifier, edited.identifier, draft.identifier];
    Expect([[loaded.notes valueForKey:@"identifier"] isEqualToArray:expected] &&
           [loaded.selectedID isEqualToString:selectedBlank.identifier],
           @"Restore retains the selected spare tab, saved files, and edited notes in their original order.");
    [NSFileManager.defaultManager removeItemAtPath:directory error:NULL];
    NPNote *spare = [loaded noteForNewTab];
    Expect([spare.identifier isEqualToString:selectedBlank.identifier] &&
           [loaded noteForNewTab] == spare && loaded.notes.count == 4,
           @"Repeated New Tab requests reuse the same blank note.");
    spare.text = @"Started writing";
    spare.dirty = YES;
    NPNote *next = [loaded noteForNewTab];
    Expect(next != spare && next.text.length == 0 && [loaded noteForNewTab] == next && loaded.notes.count == 5,
           @"After writing, a new spare tab is created without reusing an empty saved file or edited note.");
    puts("PASS blank tab reuse");
}

static void TestSessionLocations(void) {
    NSURL *standard = [NPSession defaultURLForBundleIdentifier:@"com.kudala.notepad"];
    NSURL *development = [NPSession defaultURLForBundleIdentifier:@"com.kudala.notepad.dev"];
    Expect([standard.path hasSuffix:@"/com.kudala.notepad/session.json"],
           @"The standard app keeps the existing draft location.");
    Expect([[NPSession defaultURLForBundleIdentifier:nil] isEqual:standard],
           @"An unbundled launch still resolves the original session.");
    Expect([development.path hasSuffix:@"/com.kudala.notepad.dev/session.json"] &&
           ![standard.URLByDeletingLastPathComponent isEqual:development.URLByDeletingLastPathComponent],
           @"Developer drafts, recovery files and Kanban cards live in a separate directory.");
    puts("PASS session locations");
}

static void TestSessionRoundTrip(void) {
    NSString *directory = [NSTemporaryDirectory() stringByAppendingPathComponent:NSUUID.UUID.UUIDString];
    NSURL *url = [[NSURL fileURLWithPath:directory isDirectory:YES] URLByAppendingPathComponent:@"session.json"];
    NPSession *session = [[NPSession alloc] init];
    NPNote *note = [[NPNote alloc] init];
    note.text = @"A draft with తెలుగు and emoji 🙂";
    note.dirty = YES;
    note.selection = NSMakeRange(4, 5);
    note.formatting = @{@"blocks": @[@[@0, @(note.text.length), @(NPBlockHeading1)]]};
    session.wrapsLines = NO;
    [session.notes addObject:note];
    session.selectedID = note.identifier;
    NSError *error = nil;
    Expect([session writeToURL:url error:&error], [NSString stringWithFormat:@"A draft session can be written atomically (%@).", error]);
    NPSession *loaded = [NPSession loadFromURL:url error:&error];
    Expect(loaded != nil && loaded.notes.count == 1, @"A written session can be restored.");
    Expect(!loaded.wrapsLines, @"Restoring a session preserves the saved choice to turn off word wrap.");
    NPNote *restored = loaded.notes.firstObject;
    Expect([restored.text isEqualToString:note.text], @"Session restore preserves Unicode draft text.");
    Expect([restored.formatting isEqual:note.formatting], @"Session restore preserves formatting metadata.");
    Expect(NSEqualRanges(restored.selection, note.selection), @"Session restore preserves the cursor selection.");
    Expect([loaded.selectedID isEqualToString:note.identifier], @"Session restore selects the original tab.");

    [loaded.notes addObject:[NPNote new]];
    [loaded deferOpenNotes];
    Expect(!loaded.notes.count && loaded.savedNotes.count == 1,
           @"Starting without automatic restore saves drafts and skips empty placeholders.");
    NPNote *current = [NPNote new];
    current.text = @"New note";
    [loaded.notes addObject:current];
    Expect([loaded writeToURL:url error:&error], @"Saved and current drafts persist together.");
    NPSession *reopened = [NPSession loadFromURL:url error:&error];
    restored = [reopened restoreSavedNotes];
    Expect([restored.text isEqual:note.text] && [restored.formatting isEqual:note.formatting] &&
           NSEqualRanges(restored.selection, note.selection), @"Restoring saved tabs preserves their contents and cursor.");
    Expect([reopened.notes.lastObject.text isEqual:current.text] && reopened.savedNotes.count == 0,
           @"Restoring saved tabs leaves current drafts intact and clears the saved list.");

    NSMutableDictionary *legacy = [NSJSONSerialization JSONObjectWithData:[NSData dataWithContentsOfURL:url]
                                                                    options:NSJSONReadingMutableContainers error:&error];
    legacy[@"version"] = @1;
    legacy[@"wrapsLines"] = @YES;
    [legacy[@"notes"][0] removeObjectForKey:@"pinned"];
    [legacy removeObjectsForKeys:@[@"savedNotes", @"savedSelectedID"]];
    NSData *legacyData = [NSJSONSerialization dataWithJSONObject:legacy options:0 error:&error];
    Expect([legacyData writeToURL:url options:NSDataWritingAtomic error:&error], @"A version 1 fixture can be written.");
    NPSession *legacySession = [NPSession loadFromURL:url error:&error];
    Expect([legacySession.notes.firstObject.text isEqual:current.text] && !legacySession.notes.firstObject.pinned &&
           legacySession.wrapsLines &&
           legacySession.savedNotes.count == 0, @"Old sessions keep their open notes and previous wrap choice.");
    [NSFileManager.defaultManager removeItemAtPath:directory error:NULL];
    puts("PASS session restore");
}

static void TestClosedDraftRetention(void) {
    NPSession *session = [NPSession new];
    NPNote *editedFile = [NPNote new];
    editedFile.filePath = @"/tmp/edited.txt";
    editedFile.text = @"An unsaved edit";
    editedFile.dirty = YES;
    [session recordClosedNote:editedFile];

    NPNote *draft = [NPNote new];
    draft.text = @"A note without a file";
    [session recordClosedNote:draft];
    [session recordClosedNote:[NPNote new]];
    for (NSUInteger index = 0; index < 25; index++) {
        NPNote *savedFile = [NPNote new];
        savedFile.filePath = [NSString stringWithFormat:@"/tmp/saved-%lu.txt", (unsigned long)index];
        [session recordClosedNote:savedFile];
    }
    Expect(session.closedNotes.count == 22 && session.closedNotes[0] == editedFile && session.closedNotes[1] == draft,
           @"Closing many saved files retains both kinds of draft and skips a blank tab.");
    Expect([session.closedNotes[2].filePath hasSuffix:@"saved-5.txt"] &&
           [session.closedNotes.lastObject.filePath hasSuffix:@"saved-24.txt"],
           @"Only the 20 newest unedited files remain in close order.");

    NSString *directory = [NSTemporaryDirectory() stringByAppendingPathComponent:NSUUID.UUID.UUIDString];
    NSURL *url = [[NSURL fileURLWithPath:directory isDirectory:YES] URLByAppendingPathComponent:@"session.json"];
    Expect([session writeToURL:url error:NULL], @"Extended close history can be saved.");
    NPSession *loaded = [NPSession loadFromURL:url error:NULL];
    Expect(loaded.closedNotes.count == 22 && [loaded.closedNotes[0].text isEqualToString:editedFile.text] &&
           loaded.closedNotes[0].dirty && [loaded.closedNotes[1].text isEqualToString:draft.text],
           @"Both drafts stay recoverable after quitting and reopening.");
    [NSFileManager.defaultManager removeItemAtPath:directory error:NULL];
    puts("PASS closed draft retention");
}

static void TestReopenFileAlreadyOpen(void) {
    NSFileManager *manager = NSFileManager.defaultManager;
    NSURL *root = [manager.temporaryDirectory URLByAppendingPathComponent:NSUUID.UUID.UUIDString isDirectory:YES];
    NSURL *file = [root URLByAppendingPathComponent:@"reopen.txt"];
    NSURL *alias = [root URLByAppendingPathComponent:@"alias.txt"];
    NSURL *sessionURL = [root URLByAppendingPathComponent:@"session.json"];
    NSData *original = [@"on disk" dataUsingEncoding:NSUTF8StringEncoding];
    Expect([manager createDirectoryAtURL:root withIntermediateDirectories:YES attributes:nil error:NULL] &&
           [original writeToURL:file atomically:YES] &&
           [manager createSymbolicLinkAtURL:alias withDestinationURL:file error:NULL], @"Create a file and an alias.");

    NPSession *session = [NPSession new];
    NPNote *closed = [NPNote new];
    NPNote *open = [NPNote new];
    Expect([closed readFileFromURL:file error:NULL] == NPFileReadUpdated &&
           [open readFileFromURL:file error:NULL] == NPFileReadUpdated, @"Both tabs start from the same file.");
    closed.text = @"first draft";
    closed.dirty = YES;
    closed.pinned = YES;
    closed.selection = NSMakeRange(2, 3);
    [session recordClosedNote:closed];
    open.text = @"second draft";
    open.dirty = YES;
    [session.notes addObject:open];
    NPNote *draft = [session reopenLastClosedNote];
    Expect(draft == closed && !draft.filePath && draft.dirty && !draft.fileContentDigest &&
           !draft.fileModificationDate && !draft.needsFileRefresh && session.notes.count == 2,
           @"Reopening detaches the old edit from the file and its snapshot.");
    Expect(![session saveDestinationForNote:draft proposedURL:file] && ![session reopenLastClosedNote],
           @"The current file is still protected and the history entry was consumed.");
    session.selectedID = draft.identifier;
    Expect([session writeToURL:sessionURL error:NULL], @"Save both drafts.");
    NPSession *restored = [NPSession loadFromURL:sessionURL error:NULL];
    NPNote *recovered = restored.notes.lastObject;
    Expect(restored.notes.count == 2 && [restored.selectedID isEqual:draft.identifier] &&
           [recovered.text isEqual:@"first draft"] && !recovered.filePath && recovered.dirty &&
           recovered.pinned && NSEqualRanges(recovered.selection, closed.selection) &&
           [restored.notes.firstObject.text isEqual:@"second draft"] && restored.notes.firstObject.dirty &&
           [restored.notes.firstObject.filePath isEqual:file.path] && [[NSData dataWithContentsOfURL:file] isEqual:original],
           @"Both edits survive relaunch, only the current one owns the path, and the file is unchanged.");

    NPNote *clean = [NPNote new];
    Expect([clean readFileFromURL:alias error:NULL] == NPFileReadUpdated, @"Open the same file through a symlink.");
    [session recordClosedNote:clean];
    Expect([session reopenLastClosedNote] == open && session.notes.count == 2 && !session.closedNotes.count &&
           [open.text isEqual:@"second draft"], @"A clean closed tab selects the open edit through an alias.");
    [session.notes removeObjectIdenticalTo:open];
    [session recordClosedNote:open];
    Expect([session reopenLastClosedNote] == open && [open.filePath isEqual:file.path] && open.dirty &&
           !open.needsFileRefresh, @"With no conflict, the edited file reopens normally.");
    [manager removeItemAtURL:root error:NULL];
    puts("PASS reopen file already open");
}

static void TestDuplicateNote(void) {
    NSFileManager *manager = NSFileManager.defaultManager;
    NSURL *root = [manager.temporaryDirectory URLByAppendingPathComponent:NSUUID.UUID.UUIDString isDirectory:YES];
    NSURL *file = [root URLByAppendingPathComponent:@"list.md"];
    NSURL *sessionURL = [root URLByAppendingPathComponent:@"session.json"];
    NSData *contents = [@"- [ ] Milk\n- [x] Bread" dataUsingEncoding:NSUTF8StringEncoding];
    Expect([manager createDirectoryAtURL:root withIntermediateDirectories:YES attributes:nil error:NULL] &&
           [contents writeToURL:file atomically:YES], @"Create a checklist file.");

    NPSession *session = [NPSession new];
    NPNote *original = [NPNote new];
    Expect([original readFileFromURL:file error:NULL] == NPFileReadUpdated &&
           [original useMarkdownRepresentation:NPMarkdownFormatted readOriginalSource:nil], @"Open it with formatting on.");
    NSMutableAttributedString *edited = NPTextWithFormatting(original.text, original.formatting, NULL);
    [edited replaceCharactersInRange:[edited.string rangeOfString:@"Milk"] withString:@"Oat milk"];
    original.text = edited.string;
    original.formatting = NPFormattingSnapshot(edited, NPBlockBody);
    original.dirty = YES;
    original.pinned = YES;
    original.selection = NSMakeRange(2, 3);
    [session.notes addObject:original];

    NPNote *duplicate = [session duplicateNote:original];
    Expect(session.notes.count == 2 && session.notes.lastObject == duplicate &&
           ![duplicate.identifier isEqualToString:original.identifier], @"The copy is a separate tab.");
    Expect([duplicate.text isEqualToString:original.text] && [duplicate.formatting isEqual:original.formatting] &&
           NSEqualRanges(duplicate.selection, original.selection),
           @"The copy includes unsaved edits, checkbox states and the cursor.");
    Expect(!duplicate.filePath && !duplicate.fileModificationDate && !duplicate.fileContentDigest &&
           !duplicate.pinned && duplicate.dirty, @"The copy is an unpinned draft with no file.");
    Expect(![session saveDestinationForNote:duplicate proposedURL:file],
           @"The copy can’t be saved over the original while it is open.");

    NSMutableAttributedString *checked = NPTextWithFormatting(duplicate.text, duplicate.formatting, NULL);
    [checked addAttribute:NPBlockStyleAttribute value:@(NPBlockTaskChecked)
                    range:[checked.string paragraphRangeForRange:NSMakeRange(0, 0)]];
    duplicate.formatting = NPFormattingSnapshot(checked, NPBlockBody);
    Expect(![duplicate.formatting isEqual:original.formatting], @"Checking an item in the copy leaves the original unchecked.");

    session.selectedID = duplicate.identifier;
    Expect([session writeToURL:sessionURL error:NULL], @"Save both tabs.");
    NPSession *restored = [NPSession loadFromURL:sessionURL error:NULL];
    NPNote *restoredCopy = restored.notes.lastObject;
    Expect(restored.notes.count == 2 && [restored.selectedID isEqualToString:duplicate.identifier] &&
           [restoredCopy.formatting isEqual:duplicate.formatting] && !restoredCopy.filePath && !restoredCopy.pinned &&
           [restored.notes.firstObject.formatting isEqual:original.formatting] &&
           [restored.notes.firstObject.filePath isEqualToString:file.path] && restored.notes.firstObject.pinned &&
           [[NSData dataWithContentsOfURL:file] isEqual:contents],
           @"Both tabs stay independent after relaunch, and the file is unchanged.");
    [manager removeItemAtURL:root error:NULL];

    NPNote *emptied = [NPNote new];
    emptied.dirty = YES;
    NPSession *blank = [NPSession new];
    [blank.notes addObject:emptied];
    NPNote *emptyCopy = [blank duplicateNote:emptied];
    NPNote *spare = [blank noteForNewTab];
    Expect(spare != emptyCopy && [blank noteForNewTab] == spare && blank.notes.count == 3,
           @"A copy of an emptied draft isn’t reused as the blank tab.");
    puts("PASS duplicate note");
}

static void TestSavedFileConflicts(void) {
    NSString *directory = [NSTemporaryDirectory() stringByAppendingPathComponent:NSUUID.UUID.UUIDString];
    NSURL *root = [NSURL fileURLWithPath:directory isDirectory:YES];
    NSURL *sessionURL = [root URLByAppendingPathComponent:@"session.json"];
    NSURL *file = [root URLByAppendingPathComponent:@"note.txt"];
    NSFileManager *manager = NSFileManager.defaultManager;
    Expect([manager createDirectoryAtURL:root withIntermediateDirectories:YES attributes:nil error:NULL],
           @"The file-conflict fixture can be created.");

    NSDate *date = [NSDate dateWithTimeIntervalSince1970:1700000000];
    NSDictionary *attributes = @{NSFileModificationDate: date};
    NSData *original = [@"Original" dataUsingEncoding:NSUTF8StringEncoding];
    NSData *external = [@"External" dataUsingEncoding:NSUTF8StringEncoding];
    Expect([original writeToURL:file options:NSDataWritingAtomic error:NULL] &&
           [manager setAttributes:attributes ofItemAtPath:file.path error:NULL],
           @"The original file has a known modification time.");

    NPNote *note = [NPNote new];
    note.filePath = file.path;
    [note recordFileSnapshotWithContents:[NSData dataWithContentsOfURL:file] modificationDate:date];
    note.text = @"Edited in Notepad";
    note.dirty = YES;
    NPSession *session = [NPSession new];
    [session.notes addObject:note];
    Expect([session writeToURL:sessionURL error:NULL], @"The file and its unsaved edits can be stored in the session.");
    NPSession *loaded = [NPSession loadFromURL:sessionURL error:NULL];
    NPNote *restored = loaded.notes.firstObject;
    Expect(restored.dirty && [restored.text isEqualToString:note.text] &&
           [restored matchesFileSnapshotWithContents:original modificationDate:date],
           @"Restoring an edited file preserves its original snapshot separately from the local edits.");
    Expect(![restored matchesFileSnapshotWithContents:original modificationDate:[date dateByAddingTimeInterval:1]] &&
           ![restored matchesFileSnapshotWithContents:nil modificationDate:nil],
           @"A newer modification time or a missing file still calls for confirmation.");

    Expect([external writeToURL:file options:NSDataWritingAtomic error:NULL] &&
           [manager setAttributes:attributes ofItemAtPath:file.path error:NULL],
           @"The external edit can retain the previous modification time and file size.");
    NSDate *diskDate = [manager attributesOfItemAtPath:file.path error:NULL][NSFileModificationDate];
    NSData *diskData = [NSData dataWithContentsOfURL:file];
    Expect([diskDate isEqualToDate:date] && diskData.length == original.length &&
           ![restored matchesFileSnapshotWithContents:diskData modificationDate:diskDate],
           @"Different bytes require confirmation even when the modification time and size match.");

    NSMutableDictionary *legacy = [NSJSONSerialization JSONObjectWithData:[NSData dataWithContentsOfURL:sessionURL]
                                                                    options:NSJSONReadingMutableContainers error:NULL];
    [legacy[@"notes"][0] removeObjectForKey:@"fileContentDigest"];
    NSData *legacyData = [NSJSONSerialization dataWithJSONObject:legacy options:0 error:NULL];
    Expect([legacyData writeToURL:sessionURL options:NSDataWritingAtomic error:NULL],
           @"A session recorded before file digests can be restored.");
    NPNote *legacyNote = [NPSession loadFromURL:sessionURL error:NULL].notes.firstObject;
    Expect(legacyNote.dirty && [legacyNote.text isEqualToString:note.text] &&
           ![legacyNote matchesFileSnapshotWithContents:original modificationDate:date],
           @"A legacy draft keeps its edits and asks before overwriting bytes it cannot verify.");
    [manager removeItemAtURL:root error:NULL];
    puts("PASS saved file conflicts");
}

static void TestSaveAsOpenNote(void) {
    NSFileManager *manager = NSFileManager.defaultManager;
    NSURL *root = [manager.temporaryDirectory URLByAppendingPathComponent:NSUUID.UUID.UUIDString isDirectory:YES];
    NSURL *a = [root URLByAppendingPathComponent:@"A.txt"];
    NSURL *b = [root URLByAppendingPathComponent:@"B.txt"];
    NSURL *alias = [root URLByAppendingPathComponent:@"Alias.txt"];
    NSURL *fresh = [root URLByAppendingPathComponent:@"New.txt"];
    NSURL *sessionURL = [root URLByAppendingPathComponent:@"session.json"];
    NSData *originalA = [@"from A" dataUsingEncoding:NSUTF8StringEncoding];
    NSData *originalB = [@"original B" dataUsingEncoding:NSUTF8StringEncoding];
    Expect([manager createDirectoryAtURL:root withIntermediateDirectories:YES attributes:nil error:NULL] &&
           [originalA writeToURL:a atomically:YES] && [originalB writeToURL:b atomically:YES] &&
           [manager createSymbolicLinkAtURL:alias withDestinationURL:b error:NULL],
           @"The Save As fixture has two files and a symlink to the second file.");

    for (NSNumber *edited in @[@NO, @YES]) {
        NPSession *session = [NPSession new];
        NPNote *source = [NPNote new];
        NPNote *target = [NPNote new];
        Expect([source readFileFromURL:a error:NULL] == NPFileReadUpdated &&
               [target readFileFromURL:b error:NULL] == NPFileReadUpdated, @"Both files open in separate tabs.");
        source.text = @"A draft";
        source.dirty = YES;
        if (edited.boolValue) {
            target.text = @"B draft";
            target.dirty = YES;
        }
        [session.notes addObjectsFromArray:@[source, target]];
        session.selectedID = source.identifier;
        Expect(![session saveDestinationForNote:source proposedURL:b] &&
               ![session saveDestinationForNote:source proposedURL:alias],
               @"Save As rejects another open tab's file through either path, even when clean.");
        Expect([[session saveDestinationForNote:source proposedURL:a] isEqual:a.URLByResolvingSymlinksInPath] &&
               [[session saveDestinationForNote:source proposedURL:fresh] isEqual:fresh.URLByResolvingSymlinksInPath],
               @"The current file and a new name are both valid destinations.");
        Expect([session writeToURL:sessionURL error:NULL], @"The canceled save can be followed by a session save.");
        NPSession *loaded = [NPSession loadFromURL:sessionURL error:NULL];
        Expect(loaded.notes.count == 2 && [loaded.selectedID isEqualToString:source.identifier] &&
               [loaded.notes[0].filePath isEqualToString:a.path] && [loaded.notes[0].text isEqualToString:@"A draft"] &&
               loaded.notes[0].dirty && [loaded.notes[1].filePath isEqualToString:b.path] &&
               [loaded.notes[1].text isEqualToString:edited.boolValue ? @"B draft" : @"original B"] &&
               loaded.notes[1].dirty == edited.boolValue, @"Both tabs retain their paths, edits and selection after reload.");
        Expect([[NSData dataWithContentsOfURL:a] isEqualToData:originalA] &&
               [[NSData dataWithContentsOfURL:b] isEqualToData:originalB] && ![manager fileExistsAtPath:fresh.path],
               @"Canceling leaves the original files alone and creates no new file.");
    }
    [manager removeItemAtURL:root error:NULL];
    puts("PASS Save As open note conflicts");
}

static void TestExistingFileURL(void) {
    NSFileManager *manager = NSFileManager.defaultManager;
    NSURL *root = [manager.temporaryDirectory URLByAppendingPathComponent:NSUUID.UUID.UUIDString isDirectory:YES];
    NSURL *file = [root URLByAppendingPathComponent:@"Note #1.txt"];
    NSURL *moved = [root URLByAppendingPathComponent:@"Moved.txt"];
    NSData *original = [@"Original" dataUsingEncoding:NSUTF8StringEncoding];
    Expect([manager createDirectoryAtURL:root withIntermediateDirectories:YES attributes:nil error:NULL] &&
           [original writeToURL:file atomically:YES], @"The saved-file fixture can be created.");

    NPNote *draft = [NPNote new];
    draft.text = @"Untitled draft";
    Expect(![draft existingFileURL], @"An untitled draft has no file to reveal.");

    NPNote *note = [NPNote new];
    Expect([note readFileFromURL:file error:NULL] == NPFileReadUpdated && !note.dirty &&
           [[note existingFileURL].path isEqualToString:file.path], @"A saved note resolves to its file.");
    note.text = @"Unsaved edit";
    note.dirty = YES;
    note.selection = NSMakeRange(2, 4);
    Expect([[note existingFileURL].path isEqualToString:file.path], @"A note with unsaved edits still resolves to its file.");
    Expect(note.dirty && [note.text isEqualToString:@"Unsaved edit"] && NSEqualRanges(note.selection, NSMakeRange(2, 4)) &&
           [[NSData dataWithContentsOfURL:file] isEqualToData:original],
           @"Locating the file leaves the edits, selection and saved contents alone.");

    Expect([manager moveItemAtURL:file toURL:moved error:NULL] && ![note existingFileURL] &&
           [note.filePath isEqualToString:file.path], @"A moved file is unavailable and the note keeps its saved path.");
    Expect([manager createDirectoryAtURL:file withIntermediateDirectories:NO attributes:nil error:NULL] &&
           ![note existingFileURL], @"A folder at the saved path is not mistaken for the note's file.");
    Expect([manager removeItemAtURL:file error:NULL] && [manager moveItemAtURL:moved toURL:file error:NULL] &&
           [[note existingFileURL].path isEqualToString:file.path], @"The file is available again after it is moved back.");
    [manager removeItemAtURL:root error:NULL];
    puts("PASS locating a saved note's file");
}

static void TestRestoredFileRefresh(void) {
    NSString *directory = [NSTemporaryDirectory() stringByAppendingPathComponent:NSUUID.UUID.UUIDString];
    NSURL *root = [NSURL fileURLWithPath:directory isDirectory:YES];
    NSURL *sessionURL = [root URLByAppendingPathComponent:@"session.json"];
    NSURL *file = [root URLByAppendingPathComponent:@"note.md"];
    NSURL *missing = [root URLByAppendingPathComponent:@"missing.txt"];
    NSFileManager *manager = NSFileManager.defaultManager;
    Expect([manager createDirectoryAtURL:root withIntermediateDirectories:YES attributes:nil error:NULL] &&
           [@"# Original" writeToURL:file atomically:YES encoding:NSUTF8StringEncoding error:NULL] &&
           [@"Saved snapshot" writeToURL:missing atomically:YES encoding:NSUTF8StringEncoding error:NULL],
           @"The restored-file fixtures can be written.");

    NPNote *clean = [NPNote new];
    NPNote *dirty = [NPNote new];
    NPNote *closed = [NPNote new];
    NPNote *unavailable = [NPNote new];
    Expect([clean readFileFromURL:file error:NULL] == NPFileReadUpdated &&
           [dirty readFileFromURL:file error:NULL] == NPFileReadUpdated &&
           [closed readFileFromURL:file error:NULL] == NPFileReadUpdated &&
           [unavailable readFileFromURL:missing error:NULL] == NPFileReadUpdated,
           @"All notes begin with the saved file snapshots.");
    clean.selection = NSMakeRange(clean.text.length, 0);
    clean.pinned = YES;
    dirty.text = @"Unsaved local edit";
    dirty.dirty = YES;
    NPSession *session = [NPSession new];
    [session.notes addObjectsFromArray:@[clean, dirty, unavailable]];
    [session.closedNotes addObject:closed];
    session.selectedID = clean.identifier;
    [session deferOpenNotes];
    Expect([session writeToURL:sessionURL error:NULL], @"Deferred and closed file-backed tabs persist.");
    Expect([@"# New" writeToURL:file atomically:YES encoding:NSUTF8StringEncoding error:NULL] &&
           [manager setAttributes:@{NSFileModificationDate: clean.fileModificationDate} ofItemAtPath:file.path error:NULL] &&
           [manager removeItemAtURL:missing error:NULL], @"The disk fixtures change while Notepad is closed.");

    NPSession *restored = [NPSession loadFromURL:sessionURL error:NULL];
    NPNote *first = [restored restoreSavedNotes];
    Expect([first refreshFileIfNeeded] && [first.text isEqualToString:@"# New"] && first.markdownMode == NPMarkdownLiteralText &&
           first.pinned && first.selection.location == first.text.length,
           @"A deferred clean file loads the newer contents and retains its pin with a valid caret.");
    Expect(![first refreshFileIfNeeded], @"The clean note refreshes only once when restored.");
    Expect(![restored.notes[1] refreshFileIfNeeded] && [restored.notes[1].text isEqualToString:dirty.text],
           @"A restored dirty file keeps its unsaved local edits.");
    Expect(![restored.notes[2] refreshFileIfNeeded] && [restored.notes[2].text isEqualToString:unavailable.text],
           @"A missing file leaves the saved snapshot intact.");
    NPNote *reopened = restored.closedNotes.lastObject;
    Expect([reopened refreshFileIfNeeded] && [reopened.text isEqualToString:@"# New"],
           @"A clean note in closed-tab history sees the updated file on reopening.");
    [manager removeItemAtURL:root error:NULL];
    puts("PASS restored files refresh before use");
}

static void TestFileTextFormatRoundTrip(void) {
    const unsigned char utf8[] = {0xef, 0xbb, 0xbf, 'A', '\r', '\n', 0xce, 0xa9};
    const unsigned char utf8Edited[] = {0xef, 0xbb, 0xbf, 'A', '\r', '\n', 'B', '\r', '\n', 0xce, 0xa9};
    const unsigned char utf16LE[] = {0xff, 0xfe, 'A', 0, '\r', 0, '\n', 0, 0xa9, 0x03};
    const unsigned char utf16LEEdited[] = {0xff, 0xfe, 'A', 0, '\r', 0, '\n', 0, 'B', 0, '\r', 0, '\n', 0, 0xa9, 0x03};
    const unsigned char utf16BE[] = {0xfe, 0xff, 0, 'A', 0, '\r', 0, '\n', 0x03, 0xa9};
    const unsigned char utf16BEEdited[] = {0xfe, 0xff, 0, 'A', 0, '\r', 0, '\n', 0, 'B', 0, '\r', 0, '\n', 0x03, 0xa9};
    NSArray<NSData *> *originals = @[[NSData dataWithBytes:utf8 length:sizeof(utf8)],
                                     [NSData dataWithBytes:utf16LE length:sizeof(utf16LE)],
                                     [NSData dataWithBytes:utf16BE length:sizeof(utf16BE)]];
    NSArray<NSData *> *edited = @[[NSData dataWithBytes:utf8Edited length:sizeof(utf8Edited)],
                                  [NSData dataWithBytes:utf16LEEdited length:sizeof(utf16LEEdited)],
                                  [NSData dataWithBytes:utf16BEEdited length:sizeof(utf16BEEdited)]];
    NSString *directory = [NSTemporaryDirectory() stringByAppendingPathComponent:NSUUID.UUID.UUIDString];
    NSFileManager *manager = NSFileManager.defaultManager;
    NSURL *root = [NSURL fileURLWithPath:directory isDirectory:YES];
    NSURL *file = [root URLByAppendingPathComponent:@"note.txt"];
    NSURL *sessionURL = [root URLByAppendingPathComponent:@"session.json"];
    Expect([manager createDirectoryAtURL:root withIntermediateDirectories:YES attributes:nil error:NULL],
           @"The file-format fixture directory can be created.");

    for (NSUInteger i = 0; i < originals.count; i++) {
        NPNote *note = [NPNote new];
        Expect([originals[i] writeToURL:file options:NSDataWritingAtomic error:NULL] &&
               [note readFileFromURL:file error:NULL] == NPFileReadUpdated &&
               [note.text isEqualToString:@"A\r\nΩ"],
               @"The byte-order mark is read as file metadata and Unicode text remains intact.");
        Expect([[note encodedFileContentsForText:note.text normalizedText:NULL] isEqualToData:originals[i]],
               @"Unchanged text re-encodes to the exact original bytes.");
        note.text = @"A\nB\r\nΩ";
        note.dirty = YES;
        NPSession *session = [NPSession new];
        [session.notes addObject:note];
        Expect([session writeToURL:sessionURL error:NULL], @"The edited note's file format can be saved in the session.");
        NPNote *restored = [NPSession loadFromURL:sessionURL error:NULL].notes.firstObject;
        NSString *normalizedText = nil;
        NSData *saved = [restored encodedFileContentsForText:restored.text normalizedText:&normalizedText];
        Expect([saved isEqualToData:edited[i]] && [normalizedText isEqualToString:@"A\r\nB\r\nΩ"],
               @"After restoring, an inserted LF is written as CRLF with the original byte-order mark and endianness.");
    }

    NSMutableDictionary *legacy = [NSJSONSerialization JSONObjectWithData:[NSData dataWithContentsOfURL:sessionURL]
                                                                    options:NSJSONReadingMutableContainers error:NULL];
    NSMutableDictionary *legacyNote = legacy[@"notes"][0];
    [legacyNote removeObjectForKey:@"fileTextOptions"];
    legacyNote[@"fileEncoding"] = @(NSUTF16StringEncoding);
    NSData *legacyData = [NSJSONSerialization dataWithJSONObject:legacy options:0 error:NULL];
    Expect([legacyData writeToURL:sessionURL options:NSDataWritingAtomic error:NULL], @"A pre-format session can be read.");
    NPNote *restored = [NPSession loadFromURL:sessionURL error:NULL].notes.firstObject;
    NSData *disk = [NSData dataWithContentsOfURL:file];
    Expect([restored matchesFileSnapshotWithContents:disk modificationDate:NPFileModificationDate(file)],
           @"A restored dirty legacy draft can verify the original disk bytes.");
    Expect([[restored textFromFileSnapshot] isEqualToString:@"A\r\nΩ"],
           @"The original Markdown lookup can read a legacy UTF-16BE snapshot without exposing its encoding marker.");
    [restored adoptFileTextFormatIfNeededFromContents:disk];
    Expect([[restored encodedFileContentsForText:restored.text normalizedText:NULL] isEqualToData:edited.lastObject],
           @"Verified bytes recover the older dirty draft's correct format without replacing its edits.");

    NPNote *mixed = [NPNote new];
    NSString *mixedText = @"A\r\nB\nC";
    NSString *mixedEdited = @"A\r\nB\nInserted\nC";
    Expect([mixedText writeToURL:file atomically:YES encoding:NSUTF8StringEncoding error:NULL] &&
           [mixed readFileFromURL:file error:NULL] == NPFileReadUpdated &&
           [[mixed encodedFileContentsForText:mixedEdited normalizedText:NULL]
            isEqualToData:[mixedEdited dataUsingEncoding:NSUTF8StringEncoding]],
           @"A file with intentionally mixed line endings keeps those line endings and gains no byte-order mark.");
    [manager removeItemAtURL:root error:NULL];
    puts("PASS file encoding and line endings");
}

static NSArray<NPNoteSearchGroup *> *SearchWithTitles(NSArray<NPNote *> *notes, NSString *query) {
    NSMutableArray<NPNoteSearchSource *> *sources = [NSMutableArray array];
    for (NPNote *note in notes) {
        [sources addObject:[[NPNoteSearchSource alloc] initWithNote:note text:note.text customTitle:note.customTitle]];
    }
    return NPSearchNotesPage(sources, query, [NPNoteSearchCursor new], 100, nil).groups;
}

static void TestCustomTitles(void) {
    NSFileManager *manager = NSFileManager.defaultManager;
    NSURL *root = [manager.temporaryDirectory URLByAppendingPathComponent:NSUUID.UUID.UUIDString isDirectory:YES];
    NSURL *url = [root URLByAppendingPathComponent:@"session.json"];
    Expect([manager createDirectoryAtURL:root withIntermediateDirectories:YES attributes:nil error:NULL], @"Create a session folder.");

    NPSession *session = [NPSession new];
    NPNote *trip = DraftWithText(@"Monday\nPack for Lisbon");
    NPNote *meeting = DraftWithText(@"Monday\nAgenda");
    trip.customTitle = @"  Travel\nplan ";
    meeting.customTitle = @"Team meeting";
    [session.notes addObjectsFromArray:@[trip, meeting]];
    Expect([trip.customTitle isEqualToString:@"Travel plan"] && [trip.text isEqualToString:@"Monday\nPack for Lisbon"],
           @"A title is kept on one line and leaves the text alone.");

    NSArray<NPNoteSearchGroup *> *groups = SearchWithTitles(session.notes, @"travel");
    NPNoteSearchGroup *group = groups.firstObject;
    Expect(groups.count == 1 && group.note == trip && [group.title isEqualToString:@"Travel plan"] &&
           NSEqualRanges(group.titleMatchRange, NSMakeRange(0, 6)) && !group.matches.count && !group.titleEditorMatch,
           @"A match on the title alone finds the note without a place in its text.");
    groups = SearchWithTitles(session.notes, @"monday");
    Expect(groups.count == 2 && !groups[0].titleMatched && groups[0].matches.count == 1 &&
           [groups[1].title isEqualToString:@"Team meeting"], @"The first line is still found as text.");
    trip.text = @"Travel light";
    group = SearchWithTitles(@[trip], @"travel").firstObject;
    Expect(group.titleMatched && !group.titleEditorMatch && group.matches.count == 1,
           @"A title that shares a word with the text doesn’t point at it.");
    group = NPSearchNotes(@[trip], @"travel").firstObject;
    Expect([group.title isEqualToString:@"Travel light"] && group.titleEditorMatch, @"Without the option, search uses the first line.");

    NPNote *copy = [session duplicateNote:trip];
    Expect([copy.customTitle isEqualToString:@"Travel plan"], @"A duplicate keeps the title.");
    [session.notes removeObject:copy];
    [session recordClosedNote:meeting];
    [session.notes removeObject:meeting];
    NPNote *blank = [NPNote new];
    blank.customTitle = @"Groceries";
    [session.notes addObject:blank];
    session.selectedID = blank.identifier;
    NPNote *added = [session noteForNewTab];
    Expect(added != blank, @"A new tab doesn’t reuse a blank draft that has a title.");
    [session.notes removeObject:added];

    Expect([session writeToURL:url error:NULL], @"Save the titles.");
    NPSession *restored = [NPSession loadFromURL:url error:NULL];
    Expect(restored.notes.count == 2 && [restored.notes[0].customTitle isEqualToString:@"Travel plan"] &&
           [restored.notes[1].customTitle isEqualToString:@"Groceries"], @"Titles survive a relaunch.");
    Expect([[restored reopenLastClosedNote].customTitle isEqualToString:@"Team meeting"], @"A reopened tab keeps its title.");
    [restored recordClosedNote:restored.notes[1]];
    Expect([restored.closedNotes.lastObject.customTitle isEqualToString:@"Groceries"], @"A blank draft with a title can be reopened.");
    [restored deferOpenNotes];
    Expect(restored.savedNotes.count == 3, @"Saved tabs include a blank draft with a title.");

    blank.pinned = YES;
    trip.pinned = YES;
    Expect([session writeToURL:url error:NULL] && [NPSession loadFromURL:url error:NULL].notes[1].pinned,
           @"A blank draft with a title stays pinned after a relaunch.");
    blank.customTitle = nil;
    trip.customTitle = @" \n ";
    Expect(!blank.pinned && trip.pinned, @"Clearing the title unpins a blank draft and leaves other pins alone.");
    blank.customTitle = @"Groceries";
    Expect(!trip.customTitle && [NPNoteTitle(trip) isEqualToString:@"Travel light"], @"Clearing the title restores the first line.");

    NSMutableDictionary *older = [NSJSONSerialization JSONObjectWithData:[NSData dataWithContentsOfURL:url]
                                                                 options:NSJSONReadingMutableContainers error:NULL];
    [older[@"notes"][0] removeObjectForKey:@"customTitle"];
    older[@"notes"][1][@"filePath"] = [root URLByAppendingPathComponent:@"groceries.txt"].path;
    Expect([[NSJSONSerialization dataWithJSONObject:older options:0 error:NULL] writeToURL:url atomically:YES],
           @"Write a session without titles.");
    restored = [NPSession loadFromURL:url error:NULL];
    Expect(restored.notes.count == 2 && !restored.notes[0].customTitle && [restored.notes[0].text isEqualToString:@"Travel light"],
           @"A draft from an older session loads without a title.");
    Expect(!restored.notes[1].customTitle && [NPNoteTitle(restored.notes[1]) isEqualToString:@"groceries.txt"],
           @"A saved file keeps its filename as the title.");
    [manager removeItemAtURL:root error:NULL];
    puts("PASS custom tab titles");
}

static void TestClearedTitlePlaceholders(void) {
    for (NSNumber *renamedIsSelected in @[@NO, @YES]) {
        NPSession *session = [NPSession new];
        NPNote *plan = [session noteForNewTab];
        plan.customTitle = @"Plan";
        session.selectedID = plan.identifier;
        NPNote *second = [session noteForNewTab];
        NPNote *written = DraftWithText(@"Shopping");
        NPNote *edited = [NPNote new];
        edited.dirty = YES;
        NPNote *titled = [NPNote new];
        titled.customTitle = @"Ideas";
        NPNote *formatted = [NPNote new];
        formatted.formatting = @{@"blocks": @[@[@0, @0, @(NPBlockHeading1)]]};
        [session.notes addObjectsFromArray:@[written, edited, titled, formatted]];
        Expect(second != plan && [session removeExtraPlaceholders].count == 0 && session.notes.count == 6,
               @"A blank tab with a title is kept next to a new one.");

        NPNote *kept = renamedIsSelected.boolValue ? plan : second;
        NPNote *extra = renamedIsSelected.boolValue ? second : plan;
        session.selectedID = kept.identifier;
        plan.customTitle = @"";
        Expect([[session removeExtraPlaceholders] isEqualToArray:@[extra]] &&
               [session.notes isEqualToArray:@[kept, written, edited, titled, formatted]],
               @"Clearing the title keeps the selected blank tab and every draft with content, edits or a title.");
        Expect([session noteForNewTab] == kept && session.notes.count == 5, @"The next new tab reuses the blank one.");
    }

    NPSession *session = [NPSession new];
    NPNote *written = DraftWithText(@"Shopping");
    NPNote *first = [NPNote new];
    [session.notes addObjectsFromArray:@[written, first, [NPNote new]]];
    session.selectedID = written.identifier;
    [session removeExtraPlaceholders];
    Expect([session.notes isEqualToArray:@[written, first]] && [session.selectedID isEqualToString:written.identifier],
           @"One blank tab stays when a draft is selected.");
    puts("PASS blank tabs after clearing a title");
}

static void TestPinnedNotes(void) {
    NPSession *session = [NPSession new];
    NPNote *first = [NPNote new];
    first.text = @"First draft";
    NPNote *namedPin = [NPNote new];
    namedPin.text = @"Read later";
    namedPin.pinned = YES;
    namedPin.selection = NSMakeRange(2, 3);
    namedPin.formatting = @{@"blocks": @[@[@0, @10, @(NPBlockHeading1)]]};
    NPNote *other = [NPNote new];
    other.text = @"Another draft";
    NPNote *emptyPin = [NPNote new];
    emptyPin.dirty = YES;
    emptyPin.pinned = YES;
    NPNote *placeholder = [NPNote new];
    [session.notes addObjectsFromArray:@[first, namedPin, other, emptyPin, placeholder]];
    session.selectedID = namedPin.identifier;

    Expect(!placeholder.pinnable && emptyPin.pinnable && namedPin.pinnable,
           @"A blank placeholder cannot be pinned, while edited drafts can.");
    Expect([[session notesInTabOrderWithPinning:YES] isEqualToArray:@[namedPin, emptyPin, first, other, placeholder]] &&
           [[session notesInTabOrderWithPinning:NO] isEqualToArray:@[first, namedPin, other, emptyPin, placeholder]],
           @"Pins lead the visible order while enabled and keep the original order available.");
    namedPin.pinned = NO;
    Expect([[session notesInTabOrderWithPinning:YES] isEqualToArray:@[emptyPin, first, namedPin, other, placeholder]],
           @"Unpinning returns a note to its ordinary position.");
    namedPin.pinned = YES;
    Expect([session moveNote:other toInsertionIndex:0 keepingPinnedPositions:YES] &&
           ![session moveNote:namedPin toInsertionIndex:0 keepingPinnedPositions:YES] &&
           [session.notes isEqualToArray:@[other, namedPin, first, emptyPin, placeholder]],
           @"An ordinary drag changes the ordinary order and leaves pin positions in the underlying session.");

    NSString *directory = [NSTemporaryDirectory() stringByAppendingPathComponent:NSUUID.UUID.UUIDString];
    NSURL *url = [[NSURL fileURLWithPath:directory isDirectory:YES] URLByAppendingPathComponent:@"session.json"];
    NPNote *closed = [NPNote new];
    closed.text = @"Closed pin";
    closed.pinned = YES;
    [session.closedNotes addObject:closed];
    Expect([session writeToURL:url error:NULL], @"Pinned notes can be written in a normal session.");
    NPSession *loaded = [NPSession loadFromURL:url error:NULL];
    Expect([[loaded.notes valueForKey:@"identifier"] isEqualToArray:[session.notes valueForKey:@"identifier"]] &&
           [loaded.selectedID isEqualToString:namedPin.identifier] && loaded.notes[1].pinned &&
           loaded.notes[3].pinned && !loaded.notes.lastObject.pinned && loaded.closedNotes.lastObject.pinned,
           @"Reopening restores the original note order, selection and both open and closed pins.");
    [loaded deferOpenNotes];
    Expect(loaded.savedNotes.count == 4 && loaded.savedNotes.lastObject.pinned && !loaded.savedNotes.lastObject.text.length,
           @"Deferring drafts preserves an empty edited pin and skips an untouched placeholder.");
    Expect([loaded writeToURL:url error:NULL], @"Deferred pins can be saved.");
    NPSession *reopened = [NPSession loadFromURL:url error:NULL];
    NPNote *restored = [reopened restoreSavedNotes];
    Expect(restored.pinned && [restored.identifier isEqualToString:namedPin.identifier] &&
           [restored.text isEqualToString:namedPin.text] && [restored.formatting isEqual:namedPin.formatting] &&
           NSEqualRanges(restored.selection, namedPin.selection) && reopened.notes.lastObject.pinned,
           @"Restoring a deferred pinned tab keeps its draft content, formatting and caret.");
    [NSFileManager.defaultManager removeItemAtPath:directory error:NULL];
    puts("PASS pinned note order and restore");
}

static void TestKanbanRoundTrip(void) {
    NSString *directory = [NSTemporaryDirectory() stringByAppendingPathComponent:NSUUID.UUID.UUIDString];
    NSURL *url = [[NSURL fileURLWithPath:directory isDirectory:YES] URLByAppendingPathComponent:@"kanban.json"];
    NSError *error = nil;
    NPKanbanBoard *board = [NPKanbanBoard loadFromURL:url error:&error];
    Expect(board && !error && ![board cardsInColumn:NPKanbanColumnToDo].count &&
           ![board cardsInColumn:NPKanbanColumnDoing].count && ![board cardsInColumn:NPKanbanColumnDone].count,
           @"An absent Kanban file starts with an empty board.");
    Expect(![board addCard:@" \t\n " toColumn:NPKanbanColumnToDo] &&
           ![board addCard:@"Invalid column" toColumn:NPKanbanColumnCount] &&
           ![board editCardAtIndex:1 inColumn:NPKanbanColumnDoing text:@"Invalid index"] &&
           ![board removeCardAtIndex:1 inColumn:NPKanbanColumnDoing],
           @"Blank cards and out-of-range mutations are rejected.");
    Expect([board addCard:@"Order parts" toColumn:NPKanbanColumnToDo] &&
           [board addCard:@"Read notes" toColumn:NPKanbanColumnToDo] &&
           [board addCard:@"Order parts" toColumn:NPKanbanColumnToDo] &&
           [board addCard:@"Pack supplies" toColumn:NPKanbanColumnDoing] &&
           [board addCard:@"Make plan" toColumn:NPKanbanColumnDone], @"Cards can be added in any column.");
    Expect(![board editCardAtIndex:1 inColumn:NPKanbanColumnToDo text:@" "] &&
           ![board moveCardAtIndex:1 fromColumn:NPKanbanColumnToDo toColumn:NPKanbanColumnToDo] &&
           ![board moveCardAtIndex:3 fromColumn:NPKanbanColumnToDo toColumn:NPKanbanColumnDone],
           @"Invalid edits and moves leave the cards alone.");
    NSString *unicodeText = @"Read the తెలుగు notes 📝";
    NPKanbanBoard *updated = [board copy];
    Expect([updated editCardAtIndex:1 inColumn:NPKanbanColumnToDo text:unicodeText] &&
           [updated moveCardAtIndex:1 fromColumn:NPKanbanColumnToDo toColumn:NPKanbanColumnDoing] &&
           [updated moveCardAtIndex:1 fromColumn:NPKanbanColumnDoing toColumn:NPKanbanColumnDone] &&
           [updated removeCardAtIndex:0 inColumn:NPKanbanColumnDoing],
           @"Cards can be edited, moved across columns, and removed.");
    Expect([[board cardsInColumn:NPKanbanColumnToDo] isEqual:@[@"Order parts", @"Read notes", @"Order parts"]] &&
           [[board cardsInColumn:NPKanbanColumnDoing] isEqual:@[@"Pack supplies"]],
           @"Uncommitted edits to a copied board leave the original intact.");
    Expect([updated writeToURL:url replacingBoard:[NPKanbanBoard new] conflictingBoard:NULL error:&error], @"The board can be saved in its own file.");
    NPKanbanBoard *reopened = [NPKanbanBoard loadFromURL:url error:&error];
    Expect(reopened && [[reopened cardsInColumn:NPKanbanColumnToDo] isEqual:@[@"Order parts", @"Order parts"]] &&
           ![reopened cardsInColumn:NPKanbanColumnDoing].count &&
           [[reopened cardsInColumn:NPKanbanColumnDone] isEqual:@[@"Make plan", unicodeText]],
           @"Reopening keeps card contents, column order, duplicate cards, and Unicode text.");
    NSURL *blockedURL = [url URLByAppendingPathComponent:@"kanban.json"];
    Expect(![updated writeToURL:blockedURL replacingBoard:[NPKanbanBoard new] conflictingBoard:NULL error:&error] && error &&
           [NPKanbanBoard loadFromURL:url error:NULL], @"A failed save surfaces an error and keeps the written board.");
    for (NSString *invalid in @[@"{", @"{\"version\":2,\"columns\":[[],[],[]]}",
                                @"{\"version\":true,\"columns\":[[],[],[]]}",
                                @"{\"version\":1,\"columns\":[[1],[],[]]}",
                                @"{\"version\":1,\"columns\":[[],[]]}"]) {
        NSData *data = [invalid dataUsingEncoding:NSUTF8StringEncoding];
        Expect([data writeToURL:url options:NSDataWritingAtomic error:NULL], @"A malformed fixture can be written.");
        error = nil;
        Expect(![NPKanbanBoard loadFromURL:url error:&error] && error &&
               [[NSData dataWithContentsOfURL:url] isEqual:data],
               @"Malformed or unsupported data is surfaced as an error and stays on disk.");
    }
    [NSFileManager.defaultManager removeItemAtPath:directory error:NULL];
    puts("PASS Kanban board persistence");
}

static void TestKanbanReordering(void) {
    NPKanbanBoard *board = [NPKanbanBoard new];
    NSArray<NSString *> *toDo = @[@"Repeat", @"Write", @"Repeat", @"Review"];
    NSArray<NSString *> *doing = @[@"Read", @"Plan"];
    for (NSString *card in toDo) [board addCard:card toColumn:NPKanbanColumnToDo];
    for (NSString *card in doing) [board addCard:card toColumn:NPKanbanColumnDoing];

    Expect(![board moveCardAtIndex:1 fromColumn:NPKanbanColumnToDo toColumn:NPKanbanColumnToDo insertionIndex:1] &&
           ![board moveCardAtIndex:1 fromColumn:NPKanbanColumnToDo toColumn:NPKanbanColumnToDo insertionIndex:2],
           @"Dropping on either side of a card's existing position does nothing.");
    Expect(![board moveCardAtIndex:4 fromColumn:NPKanbanColumnToDo toColumn:NPKanbanColumnDoing insertionIndex:0] &&
           ![board moveCardAtIndex:0 fromColumn:NPKanbanColumnToDo toColumn:NPKanbanColumnDoing insertionIndex:3] &&
           ![board moveCardAtIndex:0 fromColumn:NPKanbanColumnCount toColumn:NPKanbanColumnDoing insertionIndex:0] &&
           ![board moveCardAtIndex:0 fromColumn:NPKanbanColumnToDo toColumn:NPKanbanColumnCount insertionIndex:0] &&
           [[board cardsInColumn:NPKanbanColumnToDo] isEqual:toDo] &&
           [[board cardsInColumn:NPKanbanColumnDoing] isEqual:doing],
           @"Invalid card positions, columns, and destination gaps leave the board unchanged.");

    Expect([board moveCardAtIndex:2 fromColumn:NPKanbanColumnToDo toColumn:NPKanbanColumnToDo insertionIndex:0] &&
           [[board cardsInColumn:NPKanbanColumnToDo] isEqual:@[@"Repeat", @"Repeat", @"Write", @"Review"]],
           @"Dropping above the first card moves the selected duplicate by its index.");
    Expect([board moveCardAtIndex:1 fromColumn:NPKanbanColumnToDo toColumn:NPKanbanColumnToDo insertionIndex:4] &&
           [[board cardsInColumn:NPKanbanColumnToDo] isEqual:@[@"Repeat", @"Write", @"Review", @"Repeat"]],
           @"Dropping lower in the same column adjusts the destination for removal.");
    Expect([board moveCardAtIndex:1 fromColumn:NPKanbanColumnToDo toColumn:NPKanbanColumnDoing insertionIndex:1] &&
           [[board cardsInColumn:NPKanbanColumnToDo] isEqual:@[@"Repeat", @"Review", @"Repeat"]] &&
           [[board cardsInColumn:NPKanbanColumnDoing] isEqual:@[@"Read", @"Write", @"Plan"]],
           @"A cross-column drop inserts between the target cards without shifting the gap.");
    Expect([board moveCardAtIndex:2 fromColumn:NPKanbanColumnDoing toColumn:NPKanbanColumnDone insertionIndex:0] &&
           [[board cardsInColumn:NPKanbanColumnDone] isEqual:@[@"Plan"]],
           @"A card dropped into an empty column becomes its first card.");

    NSString *directory = [NSTemporaryDirectory() stringByAppendingPathComponent:NSUUID.UUID.UUIDString];
    NSURL *url = [[NSURL fileURLWithPath:directory isDirectory:YES] URLByAppendingPathComponent:@"kanban.json"];
    Expect([board writeToURL:url replacingBoard:[NPKanbanBoard new] conflictingBoard:NULL error:NULL],
           @"The reordered board can be saved.");
    NPKanbanBoard *reopened = [NPKanbanBoard loadFromURL:url error:NULL];
    [NSFileManager.defaultManager removeItemAtPath:directory error:NULL];
    Expect(reopened && [[reopened cardsInColumn:NPKanbanColumnToDo] isEqual:@[@"Repeat", @"Review", @"Repeat"]] &&
           [[reopened cardsInColumn:NPKanbanColumnDoing] isEqual:@[@"Read", @"Write"]] &&
           [[reopened cardsInColumn:NPKanbanColumnDone] isEqual:@[@"Plan"]],
           @"Reopening preserves the order after same-column and cross-column drops.");
    puts("PASS Kanban reordering");
}

static void TestKanbanConcurrentSaves(void) {
    NSString *directory = [NSTemporaryDirectory() stringByAppendingPathComponent:NSUUID.UUID.UUIDString];
    NSURL *url = [[NSURL fileURLWithPath:directory isDirectory:YES] URLByAppendingPathComponent:@"kanban.json"];
    NPKanbanBoard *first = [NPKanbanBoard loadFromURL:url error:NULL];
    NPKanbanBoard *second = [NPKanbanBoard loadFromURL:url error:NULL];
    NSArray<NSString *> *titles = @[@"First new card", @"Second new card"];
    dispatch_queue_t queue = dispatch_get_global_queue(QOS_CLASS_USER_INITIATED, 0);
    NSMutableArray<NSString *> *savedTitles = [NSMutableArray array];
    NSMutableArray<NPKanbanBoard *> *conflicts = [NSMutableArray array];

    dispatch_apply(titles.count, queue, ^(size_t index) {
        NPKanbanBoard *expected = index == 0 ? first : second;
        NPKanbanBoard *candidate = [expected copy];
        [candidate addCard:titles[index] toColumn:NPKanbanColumnToDo];
        NSError *error = nil;
        NPKanbanBoard *latest = nil;
        BOOL saved = [candidate writeToURL:url replacingBoard:expected conflictingBoard:&latest error:&error];
        @synchronized (savedTitles) {
            if (saved) [savedTitles addObject:titles[index]];
            if (latest && error) [conflicts addObject:latest];
        }
    });

    Expect(savedTitles.count == 1 && conflicts.count == 1,
           @"Only one writer can save a change based on the same original board.");
    NPKanbanBoard *latest = conflicts.firstObject;
    Expect([[latest cardsInColumn:NPKanbanColumnToDo] isEqual:savedTitles] &&
           [[[NPKanbanBoard loadFromURL:url error:NULL] cardsInColumn:NPKanbanColumnToDo] isEqual:savedTitles],
           @"The rejected writer receives the latest board and leaves the committed card on disk.");

    NSString *winner = savedTitles.firstObject;
    NSString *retryTitle = [winner isEqualToString:titles[0]] ? titles[1] : titles[0];
    NPKanbanBoard *retry = [latest copy];
    [retry addCard:retryTitle toColumn:NPKanbanColumnToDo];
    Expect([retry writeToURL:url replacingBoard:latest conflictingBoard:NULL error:NULL] &&
           [[[NPKanbanBoard loadFromURL:url error:NULL] cardsInColumn:NPKanbanColumnToDo] isEqual:@[winner, retryTitle]],
           @"Retrying after loading the latest board preserves both cards.");
    [NSFileManager.defaultManager removeItemAtPath:directory error:NULL];
    puts("PASS Kanban concurrent saves");
}

static BOOL TabIsVisible(NSView *tab, NSScrollView *scroller) {
    NSRect visible = scroller.documentVisibleRect;
    return NSMinX(tab.frame) >= NSMinX(visible) - 0.5 &&
           NSMaxX(tab.frame) <= NSMaxX(visible) + 0.5;
}

static NSButton *AllTabsButtonInStrip(NPTabStrip *strip) {
    for (NSView *view in strip.subviews) {
        if ([view.identifier isEqualToString:@"NotepadAllTabsButton"]) return (NSButton *)view;
    }
    return nil;
}

static NSView *AddTestTab(NSView *document, NSString *title) {
    NSView *tab = [NSView new];
    tab.accessibilityLabel = title;
    [document addSubview:tab];
    return tab;
}

static NSControl *SettingsControlInView(NSView *view, NSString *key) {
    if ([view isKindOfClass:NSControl.class] && [view.identifier isEqualToString:key]) {
        return (NSControl *)view;
    }
    for (NSView *subview in view.subviews) {
        NSControl *control = SettingsControlInView(subview, key);
        if (control) return control;
    }
    return nil;
}

static NSButton *SettingsSwitchInView(NSView *view, NSString *key) {
    NSControl *control = SettingsControlInView(view, key);
    return [control isKindOfClass:NSButton.class] ? (NSButton *)control : nil;
}

static NSView *ViewWithIdentifier(NSView *view, NSString *identifier) {
    if ([view.identifier isEqualToString:identifier]) return view;
    for (NSView *subview in view.subviews) {
        NSView *match = ViewWithIdentifier(subview, identifier);
        if (match) return match;
    }
    return nil;
}

static BOOL OverviewContainsText(NSView *view, NSString *text) {
    if ([view isKindOfClass:NSTextField.class] && [((NSTextField *)view).stringValue containsString:text]) return YES;
    for (NSView *subview in view.subviews) {
        if (OverviewContainsText(subview, text)) return YES;
    }
    return NO;
}

static void TestFeatureOverview(void) {
    NSWindow *window = [[NSWindow alloc] initWithContentRect:NSMakeRect(0, 0, 760, 530)
                                                   styleMask:NSWindowStyleMaskTitled
                                                     backing:NSBackingStoreBuffered defer:NO];
    window.releasedWhenClosed = NO;
    __block NSUInteger starts = 0;
    NPFeatureOverview *overview = [[NPFeatureOverview alloc] initWithStartWriting:^{ starts++; }];
    NSView *page = overview.view;
    NSView *content = window.contentView;
    page.frame = content.bounds;
    page.autoresizingMask = NSViewWidthSizable | NSViewHeightSizable;
    [content addSubview:page];
    [content layoutSubtreeIfNeeded];

    NSButton *start = overview.startWritingButton;
    NSView *scrollView = ViewWithIdentifier(page, @"NotepadFeatureOverviewScrollView");
    Expect([page.identifier isEqualToString:@"NotepadFeatureOverview"] &&
           [scrollView isKindOfClass:NSScrollView.class] &&
           [start.identifier isEqualToString:@"NotepadStartWritingButton"] && !start.enclosingScrollView,
           @"The feature overview has a scrollable body and a separate Start Writing control.");
    NSScrollView *scroll = (NSScrollView *)scrollView;
    NSView *document = scroll.documentView;
    Expect(OverviewContainsText(document, @"Welcome to Notepad") &&
           OverviewContainsText(document, @"⌘,") &&
           OverviewContainsText(document, @"Markdown") &&
           OverviewContainsText(document, @"Kanban") &&
           OverviewContainsText(document, @"Tabs & Drafts"),
           @"The overview introduces Notepad and gives Settings paths for optional features.");

    [window setContentSize:NSMakeSize(330, 240)];
    [content layoutSubtreeIfNeeded];
    NSRect startFrame = [start convertRect:start.bounds toView:page];
    Expect(fabs(NSWidth(page.bounds) - 330) < 1 && fabs(NSHeight(page.bounds) - 240) < 1 &&
           !start.hiddenOrHasHiddenAncestor && start.enabled && !NSIsEmptyRect(startFrame) &&
           NSContainsRect(NSInsetRect(page.bounds, -0.5, -0.5), startFrame),
           @"The full Start Writing control stays visible and enabled at the minimum window size.");
    Expect(scroll.hasVerticalScroller && NSHeight(scroll.documentVisibleRect) > 0 &&
           NSHeight(document.bounds) > NSHeight(scroll.documentVisibleRect) &&
           NSWidth(document.bounds) <= NSWidth(scroll.documentVisibleRect) + 1,
           @"At the minimum window size, feature text fits the available width and can scroll vertically.");

    NSRect body = document.bounds;
    CGFloat top = document.isFlipped ? NSMinY(body) : NSMaxY(body) - 1;
    CGFloat bottom = document.isFlipped ? NSMaxY(body) - 1 : NSMinY(body);
    [document scrollRectToVisible:NSMakeRect(NSMidX(body), top, 1, 1)];
    NSRect firstPage = scroll.documentVisibleRect;
    [document scrollRectToVisible:NSMakeRect(NSMidX(body), bottom, 1, 1)];
    Expect(fabs(NSMinY(firstPage) - NSMinY(scroll.documentVisibleRect)) > 1 &&
           NSEqualRects(startFrame, [start convertRect:start.bounds toView:page]),
           @"Scrolling the overview reaches more features without moving Start Writing.");

    [start performClick:nil];
    Expect(starts == 1, @"Activating Start Writing invokes the dismissal action.");
    NSEvent *enter = [NSEvent keyEventWithType:NSEventTypeKeyDown location:NSZeroPoint modifierFlags:0
                                    timestamp:NSProcessInfo.processInfo.systemUptime windowNumber:window.windowNumber
                                      context:nil characters:@"\r" charactersIgnoringModifiers:@"\r" isARepeat:NO keyCode:36];
    Expect([start.keyEquivalent isEqualToString:@"\r"] && [start performKeyEquivalent:enter] && starts == 2,
           @"Return invokes the same Start Writing action.");
    [window makeFirstResponder:nil];
    [window close];
    puts("PASS first-launch feature overview");
}

static void TestNoteSearchPopup(void) {
    NSWindow *window = [[SearchCursorTestWindow alloc] initWithContentRect:NSMakeRect(0, 0, 780, 540)
                                                                styleMask:NSWindowStyleMaskTitled
                                                                  backing:NSBackingStoreBuffered defer:NO];
    window.releasedWhenClosed = NO;
    window.acceptsMouseMovedEvents = YES;
    NSView *root = window.contentView;
    NPLiveEditor *noteEditor = [[NPLiveEditor alloc] initWithFrame:root.bounds];
    noteEditor.autoresizingMask = NSViewWidthSizable | NSViewHeightSizable;
    noteEditor.string = @"An editable note behind the search results.";
    [root addSubview:noteEditor];
    __block NPNoteSearchMatch *opened;
    NPNoteSearchPopup *popup = [[NPNoteSearchPopup alloc] initWithOpenResult:^(NPNote *note, NPNoteSearchMatch *match) {
        opened = match;
    }];
    NSView *panel = popup.view;
    panel.translatesAutoresizingMaskIntoConstraints = NO;
    [root addSubview:panel];
    NSLayoutConstraint *width = [panel.widthAnchor constraintEqualToConstant:540];
    width.priority = NSLayoutPriorityWindowSizeStayPut - 1;
    [NSLayoutConstraint activateConstraints:@[
        [panel.centerXAnchor constraintEqualToAnchor:root.centerXAnchor],
        [panel.centerYAnchor constraintEqualToAnchor:root.centerYAnchor],
        [panel.leadingAnchor constraintGreaterThanOrEqualToAnchor:root.leadingAnchor constant:16],
        [panel.trailingAnchor constraintLessThanOrEqualToAnchor:root.trailingAnchor constant:-16],
        [panel.topAnchor constraintGreaterThanOrEqualToAnchor:root.topAnchor constant:16],
        [panel.bottomAnchor constraintLessThanOrEqualToAnchor:root.bottomAnchor constant:-16],
        width,
    ]];
    [root layoutSubtreeIfNeeded];
    CGFloat collapsedHeight = NSHeight(panel.frame);
    Expect(popup.results.view.hidden && !popup.results.view.superview && collapsedHeight < 80,
           @"An empty note search popup shows only its search field.");
    Expect([window makeFirstResponder:popup.searchField] && popup.searchField.currentEditor != nil,
           @"The popup search field accepts keyboard focus.");
    Expect(popup.searchField.focusRingType == NSFocusRingTypeNone,
           @"The focused search field keeps the popup's single panel outline.");
    NSTextField *hint = (NSTextField *)ViewWithIdentifier(popup.searchField, @"NotepadNoteSearchShortcutHint");
    NSSearchFieldCell *searchCell = (NSSearchFieldCell *)popup.searchField.cell;
    NSRect input = [searchCell searchTextRectForBounds:popup.searchField.bounds];
    Expect([hint.stringValue isEqualToString:@"⌘F"] && !hint.hidden && !hint.isAccessibilityElement &&
           NSContainsRect(popup.searchField.bounds, hint.frame) && NSMaxX(input) <= NSMinX(hint.frame),
           @"The empty field shows its noninteractive shortcut hint clear of the field editor.");
    NSTextView *queryEditor = (NSTextView *)popup.searchField.currentEditor;
    [queryEditor insertText:@"result" replacementRange:NSMakeRange(0, 0)];
    Expect(hint.hidden && [queryEditor.string isEqualToString:@"result"], @"Typing hides the hint without consuming the query.");
    [queryEditor insertText:@"" replacementRange:NSMakeRange(0, queryEditor.string.length)];
    Expect(!hint.hidden && popup.searchField.currentEditor == queryEditor, @"Clearing the query restores the hint without moving focus.");

    NPNote *draft = [NPNote new];
    draft.text = [@"Draft\n" stringByPaddingToLength:1200 withString:@"One sentence with another result. " startingAtIndex:0];
    NSArray<NPNoteSearchGroup *> *groups = NPSearchNotes(@[draft], @"result");
    [popup showGroups:groups];
    [root layoutSubtreeIfNeeded];
    NSBox *separator = (NSBox *)ViewWithIdentifier(panel, @"NotepadNoteSearchSeparator");
    NSScrollView *resultsScroll = (NSScrollView *)popup.results.view;
    Expect(separator.boxType == NSBoxSeparator && separator.superview &&
           [resultsScroll isKindOfClass:NSScrollView.class] && !resultsScroll.drawsBackground &&
           !resultsScroll.hidden && NSHeight(resultsScroll.frame) > 260,
           @"Populated search uses a clear scrolling list with one divider under the search field.");

    NSTableView *resultsTable = popup.results.table;
    NSTableCellView *firstMatch = [resultsTable viewAtColumn:0 row:1 makeIfNecessary:YES];
    [firstMatch layoutSubtreeIfNeeded];
    NSRect resultLabelBounds = firstMatch.textField.bounds;
    NSPoint resultPoint = [firstMatch.textField convertPoint:NSMakePoint(NSMidX(resultLabelBounds), NSMidY(resultLabelBounds))
                                                     toView:nil];
    NSPoint resultHitPoint = [root.superview convertPoint:resultPoint fromView:nil];
    Expect([[root hitTest:resultHitPoint] isDescendantOf:resultsTable],
           @"Moving over a matching sentence reaches its table row above the editor.");
    Expect(!firstMatch.textField.isSelectable && firstMatch.textField.currentEditor == nil,
           @"A matching excerpt does not start its own text editor.");

    NSCursor *previousCursor = NSCursor.currentCursor;
    [NSCursor.IBeamCursor set];
    [window sendEvent:[NSEvent mouseEventWithType:NSEventTypeMouseMoved location:resultPoint modifierFlags:0
        timestamp:0 windowNumber:window.windowNumber context:nil eventNumber:0 clickCount:0 pressure:0]];
    BOOL resultMotionSetsArrow = NSCursor.currentCursor == NSCursor.arrowCursor;
    [previousCursor set];
    Expect(resultMotionSetsArrow, @"AppKit window dispatch replaces the field editor's I-beam when moving over a result.");

    NSPoint coverCenter = [root convertPoint:resultPoint fromView:nil];
    NSView *cover = [[NSView alloc] initWithFrame:NSMakeRect(coverCenter.x - 10, coverCenter.y - 10, 20, 20)];
    [root addSubview:cover positioned:NSWindowAbove relativeTo:panel];
    Expect(!NPWindowPointUsesArrowCursor(window, resultPoint), @"A covered result leaves cursor ownership with the foreground view.");
    [cover removeFromSuperview];

    NSRect queryEditorBounds = queryEditor.bounds;
    NSPoint queryPoint = [queryEditor convertPoint:NSMakePoint(NSMidX(queryEditorBounds), NSMidY(queryEditorBounds)) toView:nil];
    NSPoint queryHitPoint = [root.superview convertPoint:queryPoint fromView:nil];
    Expect(queryEditor && [[root hitTest:queryHitPoint] isDescendantOf:queryEditor],
           @"Moving back over the search text reaches its native field editor.");
    [NSCursor.IBeamCursor set];
    [window sendEvent:[NSEvent mouseEventWithType:NSEventTypeMouseMoved location:queryPoint modifierFlags:0
        timestamp:0 windowNumber:window.windowNumber context:nil eventNumber:0 clickCount:0 pressure:0]];
    BOOL fieldKeepsTextCursor = NSCursor.currentCursor == NSCursor.IBeamCursor;
    [previousCursor set];
    Expect(fieldKeepsTextCursor, @"Results leave the I-beam alone over the search input.");

    [popup.results moveSelectionBy:-1];
    [popup.results openSelectedResult];
    Expect(opened == groups.firstObject.matches.lastObject,
           @"The popup delivers the chosen search match.");

    NSSize narrow = NSMakeSize(330, 180);
    [window setContentSize:narrow];
    [root layoutSubtreeIfNeeded];
    Expect(NSEqualSizes(root.bounds.size, narrow) && NSContainsRect(NSInsetRect(root.bounds, 15, 15), panel.frame) &&
           fabs(NSMidX(panel.frame) - NSMidX(root.bounds)) < 1 && fabs(NSMidY(panel.frame) - NSMidY(root.bounds)) < 1,
           @"The search popup stays centered and within the narrow window.");
    Expect(NSHeight(popup.searchField.frame) == 36 && NSHeight(popup.results.view.frame) > 50 &&
           NSWidth(popup.results.view.frame) > 250,
           @"A short window keeps the full search field and a usable scroll viewport.");
    NSPoint narrowResult = [resultsScroll convertPoint:NSMakePoint(NSMidX(resultsScroll.bounds), NSMidY(resultsScroll.bounds))
                                                toView:root.superview];

    [popup.searchField selectText:nil];
    NSText *fieldEditor = popup.searchField.currentEditor;
    Expect(fieldEditor && window.firstResponder == fieldEditor,
           @"The resized popup accepts field editing before clearing the query.");
    [popup clearResults];
    Expect(!separator.superview, @"Clearing the query removes the result divider.");
    [root layoutSubtreeIfNeeded];
    CGFloat collapsedContentHeight = NSHeight(popup.searchField.superview.bounds);
    Expect(popup.results.view.hidden && !popup.results.view.superview && NSHeight(panel.frame) < 80 &&
           fabs(collapsedContentHeight - (NSHeight(popup.searchField.frame) + 16)) < 1,
           @"Clearing search detaches results and leaves only the field and its padding.");
    Expect(window.firstResponder == fieldEditor && popup.searchField.currentEditor == fieldEditor,
           @"Clearing search keeps focus in the same field editor.");
    [panel removeFromSuperview];
    [window makeFirstResponder:noteEditor];
    NSPoint dismissedResult = [root.superview convertPoint:narrowResult toView:nil];
    Expect([[root hitTest:narrowResult] isDescendantOf:noteEditor] && !NPWindowPointUsesArrowCursor(window, dismissedResult),
           @"Dismissing the popup restores the editable note at the former results position.");
    [window makeFirstResponder:nil];
    [window close];
    puts("PASS note search popup");
}

static void SelectSettingsCategory(NPSettingsViewController *settings, NSString *title) {
    NSPopUpButton *category = settings.categoryPicker;
    [category selectItemWithTitle:title];
    [category sendAction:category.action to:category.target];
}

static void TestKanbanSetting(void) {
    NSString *suite = NSUUID.UUID.UUIDString;
    NSUserDefaults *defaults = [[NSUserDefaults alloc] initWithSuiteName:suite];
    NPRegisterSettingsDefaults(defaults);
    __block NSUInteger changes = 0;
    NPSettingsViewController *settings = [[NPSettingsViewController alloc] initWithDefaults:defaults
        settingsChanged:^{ changes++; } wordWrapChanged:^(BOOL wrap) {}];
    [settings refreshWithWordWrap:NO];
    SelectSettingsCategory(settings, @"Editing");
    NSButton *toggle = SettingsSwitchInView(settings.view, NPKanbanEnabledDefaultsKey);
    Expect(toggle.enabled && toggle.state == NSControlStateValueOff,
           @"Editing settings offer the optional Kanban board switch with its default off.");
    toggle.state = NSControlStateValueOn;
    [toggle sendAction:toggle.action to:toggle.target];
    NSUserDefaults *reopened = [[NSUserDefaults alloc] initWithSuiteName:suite];
    Expect([reopened boolForKey:NPKanbanEnabledDefaultsKey] && changes == 1,
           @"Enabling the board persists the preference and applies the setting.");
    toggle.state = NSControlStateValueOff;
    [toggle sendAction:toggle.action to:toggle.target];
    Expect(![reopened boolForKey:NPKanbanEnabledDefaultsKey] && changes == 2,
           @"Disabling the board also persists and applies the setting.");
    [defaults removePersistentDomainForName:suite];
    puts("PASS Kanban board setting");
}

static void ShowAppearanceSettings(NPSettingsViewController *settings) {
    [settings refreshWithWordWrap:NO];
    SelectSettingsCategory(settings, @"Appearance");
}

static void TestAppearanceSettings(void) {
    NSString *suite = [@"org.example.notepad.theme-tests." stringByAppendingString:NSUUID.UUID.UUIDString];
    NSUserDefaults *defaults = [[NSUserDefaults alloc] initWithSuiteName:suite];
    NPRegisterSettingsDefaults(defaults);
    __block NSUInteger changes = 0;
    NPSettingsViewController *settings = [[NPSettingsViewController alloc] initWithDefaults:defaults
        settingsChanged:^{ changes++; } wordWrapChanged:^(BOOL wrap) {}];
    ShowAppearanceSettings(settings);
    NSPopUpButton *theme = (NSPopUpButton *)SettingsControlInView(settings.view, NPThemeDefaultsKey);
    NSSlider *transparency = (NSSlider *)SettingsControlInView(settings.view, NPEditorTransparencyDefaultsKey);
    Expect([theme.itemTitles isEqualToArray:@[@"System", @"Light", @"Dark"]] &&
           theme.indexOfSelectedItem == NPThemeSystem && NPPreferredTheme(defaults) == NPThemeSystem,
           @"Appearance defaults to System and offers Light and Dark.");
    Expect(!SettingsControlInView(settings.view, @"NotepadCustomThemeEnabled") &&
           !SettingsControlInView(settings.view, @"NotepadCustomThemeBackground") &&
           !SettingsControlInView(settings.view, @"NotepadCustomThemeText") &&
           transparency.enabled && transparency.doubleValue == 0 &&
           [transparency.accessibilityValueDescription isEqualToString:@"Opaque"],
           @"Appearance offers the independent transparency slider, opaque by default, without custom color controls.");

    [defaults setInteger:3 forKey:NPThemeDefaultsKey];
    ShowAppearanceSettings(settings);
    Expect(NPPreferredTheme(defaults) == NPThemeSystem && theme.indexOfSelectedItem == NPThemeSystem,
           @"A previously saved Paper theme falls back to System in the app and in Settings.");
    transparency.doubleValue = 0.35;
    [transparency sendAction:transparency.action to:transparency.target];
    Expect(fabs(NPEditorTransparency(defaults) - 0.35) < 0.001 && changes == 1,
           @"Changing transparency stores the preference and applies it immediately.");
    [theme selectItemAtIndex:NPThemeLight];
    [theme sendAction:theme.action to:theme.target];
    Expect(NPPreferredTheme(defaults) == NPThemeLight && changes == 2,
           @"Choosing Light saves and applies the appearance.");
    [theme selectItemAtIndex:NPThemeDark];
    [theme sendAction:theme.action to:theme.target];
    Expect(NPPreferredTheme(defaults) == NPThemeDark && changes == 3 && transparency.enabled &&
           fabs(NPEditorTransparency(defaults) - 0.35) < 0.001,
           @"Choosing Dark keeps the editor transparency preference.");

    NSUserDefaults *reopened = [[NSUserDefaults alloc] initWithSuiteName:suite];
    NPRegisterSettingsDefaults(reopened);
    NPSettingsViewController *restored = [[NPSettingsViewController alloc] initWithDefaults:reopened
        settingsChanged:^{} wordWrapChanged:^(BOOL wrap) {}];
    ShowAppearanceSettings(restored);
    NSPopUpButton *restoredTheme = (NSPopUpButton *)SettingsControlInView(restored.view, NPThemeDefaultsKey);
    NSSlider *restoredTransparency = (NSSlider *)SettingsControlInView(restored.view, NPEditorTransparencyDefaultsKey);
    Expect(restoredTheme.indexOfSelectedItem == NPThemeDark && restoredTransparency.enabled &&
           fabs(restoredTransparency.doubleValue - 0.35) < 0.001,
           @"Reopening Settings restores the selected theme and transparency level.");
    restoredTransparency.doubleValue = 0;
    [restoredTransparency sendAction:restoredTransparency.action to:restoredTransparency.target];
    Expect(NPEditorTransparency(reopened) == 0, @"The slider can return the editor background to opaque.");

    [reopened setObject:@"invalid" forKey:NPEditorTransparencyDefaultsKey];
    Expect(NPEditorTransparency(reopened) == 0, @"Malformed stored transparency uses the opaque default.");
    [reopened setDouble:-0.2 forKey:NPEditorTransparencyDefaultsKey];
    BOOL clampsLow = NPEditorTransparency(reopened) == 0;
    [reopened setDouble:1.2 forKey:NPEditorTransparencyDefaultsKey];
    Expect(clampsLow && fabs(NPEditorTransparency(reopened) - restoredTransparency.maxValue) < 0.001,
           @"Transparency outside the slider's range is clamped on read.");
    [defaults removePersistentDomainForName:suite];
    puts("PASS appearance settings");
}

static void TestEditorTransparencyMigration(void) {
    NSString *legacyTransparency = @"NotepadCustomThemeTransparency";
    NSString *legacyEnabled = @"NotepadCustomThemeEnabled";
    NSString *activeSuite = NSUUID.UUID.UUIDString;
    NSUserDefaults *active = [[NSUserDefaults alloc] initWithSuiteName:activeSuite];
    [active setBool:YES forKey:legacyEnabled];
    [active setDouble:0.4 forKey:legacyTransparency];
    NPRegisterSettingsDefaults(active);
    Expect(fabs(NPEditorTransparency(active) - 0.4) < 0.001,
           @"Migration retains transparency that was active with the old custom theme.");
    [active setDouble:0 forKey:NPEditorTransparencyDefaultsKey];
    NSUserDefaults *reopened = [[NSUserDefaults alloc] initWithSuiteName:activeSuite];
    NPRegisterSettingsDefaults(reopened);
    Expect(NPEditorTransparency(reopened) == 0,
           @"An explicit independent opaque setting wins over the legacy value on relaunch.");
    [active removePersistentDomainForName:activeSuite];

    NSString *inactiveSuite = NSUUID.UUID.UUIDString;
    NSUserDefaults *inactive = [[NSUserDefaults alloc] initWithSuiteName:inactiveSuite];
    [inactive setBool:NO forKey:legacyEnabled];
    [inactive setDouble:0.5 forKey:legacyTransparency];
    NPRegisterSettingsDefaults(inactive);
    Expect(NPEditorTransparency(inactive) == 0,
           @"Migration keeps the editor opaque when the old custom theme was off.");
    [inactive setBool:YES forKey:legacyEnabled];
    NPRegisterSettingsDefaults(inactive);
    Expect(NPEditorTransparency(inactive) == 0,
           @"A changed legacy flag cannot override the migrated inactive preference.");
    [inactive removePersistentDomainForName:inactiveSuite];

    NSString *savedSuite = NSUUID.UUID.UUIDString;
    NSUserDefaults *saved = [[NSUserDefaults alloc] initWithSuiteName:savedSuite];
    [saved setBool:YES forKey:legacyEnabled];
    [saved setDouble:0.5 forKey:legacyTransparency];
    [saved setDouble:0.2 forKey:NPEditorTransparencyDefaultsKey];
    NPRegisterSettingsDefaults(saved);
    Expect(fabs(NPEditorTransparency(saved) - 0.2) < 0.001,
           @"An existing independent level always takes precedence over the old preference.");
    [saved removePersistentDomainForName:savedSuite];
    puts("PASS editor transparency migration");
}

static void TestChecklistDragSetting(void) {
    NSString *suite = NSUUID.UUID.UUIDString;
    NSUserDefaults *defaults = [[NSUserDefaults alloc] initWithSuiteName:suite];
    NPRegisterSettingsDefaults(defaults);
    NPSettingsViewController *settings = [[NPSettingsViewController alloc] initWithDefaults:defaults
        settingsChanged:^{} wordWrapChanged:^(BOOL wrap){}];
    [settings refreshWithWordWrap:NO];
    SelectSettingsCategory(settings, @"Editing");
    NSButton *checkboxes = SettingsSwitchInView(settings.view, NPCheckboxesDefaultsKey);
    NSButton *reorder = SettingsSwitchInView(settings.view, NPReorderChecklistItemsDefaultsKey);
    Expect(checkboxes != nil && reorder != nil && !reorder.enabled && reorder.state == NSControlStateValueOff,
           @"Checklist reordering starts off and depends on Checkboxes.");

    checkboxes.state = NSControlStateValueOn;
    [checkboxes sendAction:checkboxes.action to:checkboxes.target];
    Expect(reorder.enabled, @"Enabling Checkboxes makes the drag setting available.");
    reorder.state = NSControlStateValueOn;
    [reorder sendAction:reorder.action to:reorder.target];
    checkboxes.state = NSControlStateValueOff;
    [checkboxes sendAction:checkboxes.action to:checkboxes.target];
    Expect(!reorder.enabled && [defaults boolForKey:NPReorderChecklistItemsDefaultsKey],
           @"Disabling Checkboxes deactivates reordering without discarding the preference.");
    [defaults removePersistentDomainForName:suite];
}

static NSString *KanbanTitles(NSView *view) {
    NSMutableArray<NSString *> *titles = [NSMutableArray array];
    for (NSUInteger column = 0; column < NPKanbanColumnCount; column++) {
        NSTextField *title = (NSTextField *)ViewWithIdentifier(view, [NSString stringWithFormat:@"NotepadKanbanColumnTitle%lu", (unsigned long)column]);
        NSView *add = ViewWithIdentifier(view, [NSString stringWithFormat:@"NotepadKanbanAddCard%lu", (unsigned long)column]);
        NSRect titleRect = [title alignmentRectForFrame:title.frame];
        NSRect addRect = [add alignmentRectForFrame:add.frame];
        Expect(NSWidth(titleRect) >= title.intrinsicContentSize.width - 1 && NSMaxX(titleRect) <= NSMinX(addRect),
               [NSString stringWithFormat:@"“%@” fits beside Add Card (%@, %@, needs %.1f).", title.stringValue,
                NSStringFromRect(titleRect), NSStringFromRect(addRect), title.intrinsicContentSize.width]);
        [titles addObject:title.stringValue];
    }
    return [titles componentsJoinedByString:@", "];
}

static void TestKanbanColumnLayout(void) {
    NPKanbanBoard *board = [NPKanbanBoard new];
    NPKanbanView *view = [[NPKanbanView alloc] initWithBoard:board update:^BOOL(BOOL (^change)(NPKanbanBoard *)) {
        return change(board);
    }];
    NSWindow *window = [[NSWindow alloc] initWithContentRect:NSMakeRect(0, 0, 1000, 600)
                                                   styleMask:NSWindowStyleMaskTitled
                                                     backing:NSBackingStoreBuffered defer:NO];
    window.releasedWhenClosed = NO;
    window.contentView = view;
    [view layoutSubtreeIfNeeded];

    NSView *todo = ViewWithIdentifier(view, @"NotepadKanbanColumn0");
    NSView *doing = ViewWithIdentifier(view, @"NotepadKanbanColumn1");
    NSView *done = ViewWithIdentifier(view, @"NotepadKanbanColumn2");
    CGFloat empty = NSHeight(todo.frame);
    Expect(empty > 0 && fabs(NSHeight(doing.frame) - empty) < 1 && fabs(NSHeight(done.frame) - empty) < 1,
           @"Empty Kanban panels show their headers and have equal heights.");
    Expect([KanbanTitles(view) isEqualToString:@"To Do (0), Doing (0), Done (0)"], @"Empty columns count zero cards.");

    for (NSUInteger index = 0; index < 6; index++) {
        [board addCard:[NSString stringWithFormat:@"Card %lu", (unsigned long)index] toColumn:NPKanbanColumnToDo];
    }
    [view refreshWithBoard:board];
    [view layoutSubtreeIfNeeded];
    CGFloat full = NSHeight(todo.frame);
    Expect(full > empty + 50 && fabs(NSHeight(doing.frame) - empty) < 1 && fabs(NSHeight(done.frame) - empty) < 1,
           @"Adding cards grows their own panel without stretching empty neighbors.");
    Expect([KanbanTitles(view) isEqualToString:@"To Do (6), Doing (0), Done (0)"], @"Added cards are counted.");
    Expect(fabs(NSMaxY([view convertRect:todo.bounds fromView:todo]) -
                NSMaxY([view convertRect:done.bounds fromView:done])) < 1,
           @"Different-height panels align at the top in the wide board.");

    [board moveCardAtIndex:0 fromColumn:NPKanbanColumnToDo toColumn:NPKanbanColumnDoing];
    [view refreshWithBoard:board];
    [view layoutSubtreeIfNeeded];
    Expect(NSHeight(todo.frame) < full && NSHeight(doing.frame) > empty && fabs(NSHeight(done.frame) - empty) < 1,
           @"Moving a card resizes both affected panels and leaves the third alone.");
    Expect([KanbanTitles(view) isEqualToString:@"To Do (5), Doing (1), Done (0)"], @"Moving a card updates both counts.");

    [board removeCardAtIndex:0 inColumn:NPKanbanColumnDoing];
    [view refreshWithBoard:board];
    [window setContentSize:NSMakeSize(500, 600)];
    [view layoutSubtreeIfNeeded];
    Expect(NSHeight(todo.frame) > empty && fabs(NSHeight(doing.frame) - empty) < 1 &&
           fabs(NSHeight(done.frame) - empty) < 1 && fabs(NSWidth(todo.frame) - NSWidth(done.frame)) < 1,
           @"Deleting cards and stacking the panels preserves their independent heights.");
    Expect([KanbanTitles(view) isEqualToString:@"To Do (5), Doing (0), Done (0)"], @"Deleting a card lowers its column’s count.");
    [window close];
    puts("PASS Kanban column layout");
}

static void TestTabAutoHide(void) {
    NSRect window = NSMakeRect(0, 0, 700, 500);
    NSRect top = NSMakeRect(0, 448, 700, 52);
    NSRect sidebar = NSMakeRect(0, 0, 240, 500);
    Expect(NPTabRevealContainsPoint(NSMakePoint(440, 495), window, top, NO, NO, NO, NO) &&
           !NPTabRevealContainsPoint(NSMakePoint(440, 490), window, top, NO, NO, NO, NO) &&
           NPTabRevealContainsPoint(NSMakePoint(440, 460), window, top, NO, YES, NO, NO),
           @"The top strip opens within six points of the edge and stays open across the bar.");
    Expect(NPTabRevealContainsPoint(NSMakePoint(24, 300), window, sidebar, YES, NO, NO, NO) &&
           !NPTabRevealContainsPoint(NSMakePoint(24, 300), window, sidebar, YES, NO, NO, YES) &&
           NPTabRevealContainsPoint(NSMakePoint(1, 300), window, sidebar, YES, NO, NO, YES),
           @"The sidebar edge is easier to reach except where the screen itself stops the pointer.");
    Expect(!NPTabRevealContainsPoint(NSMakePoint(1, 495), window, sidebar, YES, NO, YES, YES) &&
           NPTabRevealContainsPoint(NSMakePoint(1, 300), window, sidebar, YES, NO, YES, YES) &&
           NPTabRevealContainsPoint(NSMakePoint(235, 300), window, sidebar, YES, YES, NO, NO),
           @"The revealed sidebar includes the resize grip and leaves the fullscreen titlebar corner clear.");
    Expect(!NPTabRevealContainsPoint(NSMakePoint(300, 200), window, sidebar, YES, YES, NO, NO) &&
           !NPTabRevealContainsPoint(NSMakePoint(-1, 300), window, sidebar, YES, YES, NO, NO) &&
           !NPTabRevealContainsPoint(NSMakePoint(440, 501), window, top, NO, NO, NO, NO),
           @"The editor and positions outside the window do not reveal tabs.");

    NSString *suite = [@"org.example.notepad.auto-hide-tests." stringByAppendingString:NSUUID.UUID.UUIDString];
    NSUserDefaults *defaults = [[NSUserDefaults alloc] initWithSuiteName:suite];
    NPRegisterSettingsDefaults(defaults);
    __block NSUInteger changes = 0;
    NPSettingsViewController *settings = [[NPSettingsViewController alloc] initWithDefaults:defaults
        settingsChanged:^{ changes++; } wordWrapChanged:^(BOOL wrap) {}];
    [settings refreshWithWordWrap:NO];
    NSInteger tabsCategory = [settings.categoryPicker indexOfItemWithTitle:@"Tabs & Drafts"];
    [settings.categoryList selectRowIndexes:[NSIndexSet indexSetWithIndex:tabsCategory] byExtendingSelection:NO];
    NSButton *autoHide = SettingsSwitchInView(settings.view, NPAutoHideTabsDefaultsKey);
    Expect(autoHide && autoHide.state == NSControlStateValueOff &&
           !SettingsSwitchInView(settings.view, @"NotepadAlwaysShowTabs"),
           @"Auto-hide is available in Settings and defaults to off.");
    autoHide.state = NSControlStateValueOn;
    [autoHide sendAction:autoHide.action to:autoHide.target];
    Expect([defaults boolForKey:NPAutoHideTabsDefaultsKey] && changes == 1,
           @"Turning on auto-hide saves and applies the preference.");
    autoHide.state = NSControlStateValueOff;
    [autoHide sendAction:autoHide.action to:autoHide.target];
    Expect(![defaults boolForKey:NPAutoHideTabsDefaultsKey] && changes == 2,
           @"Turning off auto-hide saves and applies the preference.");
    [defaults removePersistentDomainForName:suite];
    puts("PASS tab auto-hide");
}

static void TestTabSidebarSettings(void) {
    NSString *suite = [@"org.example.notepad.sidebar-tests." stringByAppendingString:NSUUID.UUID.UUIDString];
    NSUserDefaults *defaults = [[NSUserDefaults alloc] initWithSuiteName:suite];
    NPRegisterSettingsDefaults(defaults);
    [defaults setBool:YES forKey:NPDragToReorderTabsDefaultsKey];
    __block NSUInteger changes = 0;
    NPSettingsViewController *settings = [[NPSettingsViewController alloc] initWithDefaults:defaults
        settingsChanged:^{ changes++; } wordWrapChanged:^(BOOL wrap) {}];
    NSWindow *window = [[NSWindow alloc] initWithContentRect:NSMakeRect(0, 0, 900, 480)
                                                   styleMask:NSWindowStyleMaskTitled
                                                     backing:NSBackingStoreBuffered defer:NO];
    window.releasedWhenClosed = NO;
    window.contentViewController = settings;
    [window setContentSize:NSMakeSize(900, 480)];
    [settings refreshWithWordWrap:NO];
    [window.contentView layoutSubtreeIfNeeded];
    NSPopUpButton *category = settings.categoryPicker;
    NSTableView *categoryList = settings.categoryList;
    NSInteger tabsCategory = [category indexOfItemWithTitle:@"Tabs & Drafts"];
    Expect(category.hidden && !categoryList.hiddenOrHasHiddenAncestor,
           @"Wide Settings shows its category sidebar when tabs use the top bar.");
    [categoryList selectRowIndexes:[NSIndexSet indexSetWithIndex:tabsCategory] byExtendingSelection:NO];
    [settings focusSelectedCategory];
    Expect(window.firstResponder == categoryList, @"Wide Settings focuses its category sidebar.");
    NSButton *sidebarSwitch = SettingsSwitchInView(settings.view, NPShowTabsInSidebarDefaultsKey);
    NSButton *reorder = SettingsSwitchInView(settings.view, NPDragToReorderTabsDefaultsKey);
    Expect(sidebarSwitch && sidebarSwitch.state == NSControlStateValueOff,
           @"Tabs & Drafts offers the sidebar switch and starts with it off.");
    Expect(reorder.enabled, @"Tab reordering is available in the top bar.");

    sidebarSwitch.state = NSControlStateValueOn;
    [sidebarSwitch sendAction:sidebarSwitch.action to:sidebarSwitch.target];
    NSUserDefaults *reopened = [[NSUserDefaults alloc] initWithSuiteName:suite];
    Expect([reopened boolForKey:NPShowTabsInSidebarDefaultsKey] && changes == 1,
           @"Selecting the sidebar saves the preference and applies the settings change.");
    Expect(reorder.enabled && [reopened boolForKey:NPDragToReorderTabsDefaultsKey],
           @"The sidebar keeps drag reordering available.");
    [window.contentView layoutSubtreeIfNeeded];
    [window setContentSize:NSMakeSize(723, 480)];
    [window.contentView layoutSubtreeIfNeeded];
    Expect(category.hidden && !categoryList.hiddenOrHasHiddenAncestor &&
           categoryList.selectedRow == tabsCategory && window.firstResponder == categoryList,
           @"Settings keeps its sidebar, selection, and keyboard focus beside the note sidebar when there is room.");

    [window setContentSize:NSMakeSize(480, 480)];
    [window.contentView layoutSubtreeIfNeeded];
    Expect(!category.hidden && categoryList.hiddenOrHasHiddenAncestor &&
           category.indexOfSelectedItem == tabsCategory && window.firstResponder == category,
           @"Narrow Settings moves its selection and keyboard focus to the picker.");
    // AppKit constrains the alignment rect, which can exclude the native bezel insets.
    NSRect pickerAlignmentRect = [category alignmentRectForFrame:category.frame];
    CGFloat pickerWidth = NSWidth(pickerAlignmentRect);
    CGFloat pickerCenterOffset = fabs(NSMidX(pickerAlignmentRect) - NSMidX(category.superview.bounds));
    Expect(pickerWidth > 0 && pickerWidth <= 552.5 && pickerCenterOffset < 1,
           [NSString stringWithFormat:@"Narrow Settings centers the picker within the content (width %.1f, offset %.1f).",
            pickerWidth, pickerCenterOffset]);
    [category selectItemWithTitle:@"Appearance"];
    [category sendAction:category.action to:category.target];
    Expect(SettingsControlInView(settings.view, NPThemeDefaultsKey) != nil,
           @"The compact picker opens other Settings categories beside the note sidebar.");
    [category selectItemAtIndex:tabsCategory];
    [category sendAction:category.action to:category.target];

    [window setContentSize:NSMakeSize(723, 480)];
    [window.contentView layoutSubtreeIfNeeded];
    Expect(category.hidden && !categoryList.hiddenOrHasHiddenAncestor &&
           categoryList.selectedRow == tabsCategory && window.firstResponder == categoryList,
           @"Widening Settings restores its category sidebar and focus with the note sidebar still enabled.");

    sidebarSwitch.state = NSControlStateValueOff;
    [sidebarSwitch sendAction:sidebarSwitch.action to:sidebarSwitch.target];
    Expect(![reopened boolForKey:NPShowTabsInSidebarDefaultsKey] && changes == 2,
           @"Switching back to the top bar saves the restored setting.");
    Expect(reorder.enabled && reorder.state == NSControlStateValueOn,
           @"Returning to the top bar preserves the tab reordering preference.");
    [window.contentView layoutSubtreeIfNeeded];
    Expect(category.hidden && !categoryList.hiddenOrHasHiddenAncestor &&
           categoryList.selectedRow == tabsCategory && window.firstResponder == categoryList,
           @"Switching back to top tabs restores the category sidebar and focus.");
    [window setContentSize:NSMakeSize(330, 240)];
    [window.contentView layoutSubtreeIfNeeded];
    Expect(!category.hidden && categoryList.hiddenOrHasHiddenAncestor && category.indexOfSelectedItem == tabsCategory,
           @"Narrow Settings keeps the category picker with top tabs.");
    NSButton *searchNotes = SettingsSwitchInView(settings.view, NPSearchAcrossNotesDefaultsKey);
    Expect(searchNotes.enabled && searchNotes.state == NSControlStateValueOff,
           @"Tabs & Drafts offers note search with its default off.");
    searchNotes.state = NSControlStateValueOn;
    [searchNotes sendAction:searchNotes.action to:searchNotes.target];
    Expect([reopened boolForKey:NPSearchAcrossNotesDefaultsKey] && changes == 3,
           @"Turning on search across notes saves and applies the preference.");
    sidebarSwitch.state = NSControlStateValueOn;
    [sidebarSwitch sendAction:sidebarSwitch.action to:sidebarSwitch.target];
    Expect(searchNotes.enabled && searchNotes.state == NSControlStateValueOn,
           @"Search across notes stays available with the note tab sidebar enabled.");
    searchNotes.state = NSControlStateValueOff;
    [searchNotes sendAction:searchNotes.action to:searchNotes.target];
    Expect(![reopened boolForKey:NPSearchAcrossNotesDefaultsKey] && changes == 5,
           @"Turning off search across notes saves and applies the preference from sidebar mode.");
    NSButton *pinTabs = SettingsSwitchInView(settings.view, NPPinTabsDefaultsKey);
    Expect(pinTabs.enabled && pinTabs.state == NSControlStateValueOff,
           @"Tabs & Drafts offers Pinned tabs in sidebar mode with a default of off.");
    pinTabs.state = NSControlStateValueOn;
    [pinTabs sendAction:pinTabs.action to:pinTabs.target];
    Expect([reopened boolForKey:NPPinTabsDefaultsKey] && changes == 6, @"Turning on Pinned tabs stores the preference.");
    pinTabs.state = NSControlStateValueOff;
    [pinTabs sendAction:pinTabs.action to:pinTabs.target];
    Expect(![reopened boolForKey:NPPinTabsDefaultsKey] && changes == 7, @"Pinned tabs can be turned off again.");

    window.contentViewController = nil;
    [window setContentSize:NSMakeSize(1113, 480)];
    NSView *host = window.contentView;
    NSView *noteSidebar = [[NSView alloc] initWithFrame:NSZeroRect];
    NSView *settingsPane = settings.view;
    for (NSView *view in @[noteSidebar, settingsPane]) {
        view.translatesAutoresizingMaskIntoConstraints = NO;
        [host addSubview:view];
    }
    NSLayoutConstraint *savedSidebarWidth = [noteSidebar.widthAnchor constraintEqualToConstant:315];
    savedSidebarWidth.priority = NSLayoutPriorityWindowSizeStayPut - 1;
    [NSLayoutConstraint activateConstraints:@[
        savedSidebarWidth,
        [noteSidebar.leadingAnchor constraintEqualToAnchor:host.leadingAnchor],
        [noteSidebar.topAnchor constraintEqualToAnchor:host.topAnchor],
        [noteSidebar.bottomAnchor constraintEqualToAnchor:host.bottomAnchor],
        [settingsPane.leadingAnchor constraintEqualToAnchor:noteSidebar.trailingAnchor],
        [settingsPane.trailingAnchor constraintEqualToAnchor:host.trailingAnchor constant:-8],
        [settingsPane.topAnchor constraintEqualToAnchor:host.topAnchor],
        [settingsPane.bottomAnchor constraintEqualToAnchor:host.bottomAnchor],
    ]];
    [host layoutSubtreeIfNeeded];
    Expect(fabs(NSWidth(noteSidebar.frame) - 315) < 0.5 &&
           fabs(NSWidth(settingsPane.frame) - 790) < 0.5 && category.hidden &&
           !categoryList.hiddenOrHasHiddenAncestor,
           @"Wide Settings fits within the editor and does not stretch the saved note sidebar width.");

    [window close];
    [defaults removePersistentDomainForName:suite];
    puts("PASS tab sidebar settings");
}

static NSButton *SettingsBreadcrumbInView(NSView *view, NSString *path) {
    if (view.hiddenOrHasHiddenAncestor) return nil;
    if ([view isKindOfClass:NSButton.class] && [view.identifier isEqualToString:@"NotepadSettingsSearchBreadcrumb"] &&
        [view.accessibilityLabel isEqualToString:path]) {
        return (NSButton *)view;
    }
    for (NSView *subview in view.subviews) {
        NSButton *breadcrumb = SettingsBreadcrumbInView(subview, path);
        if (breadcrumb) return breadcrumb;
    }
    return nil;
}

static NSTextField *SettingsVisibleLabel(NSView *view, NSString *label) {
    if (view.hiddenOrHasHiddenAncestor) return nil;
    if ([view isKindOfClass:NSTextField.class] && [((NSTextField *)view).stringValue isEqualToString:label]) return (NSTextField *)view;
    for (NSView *subview in view.subviews) {
        NSTextField *match = SettingsVisibleLabel(subview, label);
        if (match) return match;
    }
    return nil;
}

static BOOL SettingsHasVisibleLabel(NSView *view, NSString *label) {
    return SettingsVisibleLabel(view, label) != nil;
}

static CGFloat GrayLuminance(CGFloat srgb) {
    return srgb <= 0.04045 ? srgb / 12.92 : pow((srgb + 0.055) / 1.055, 2.4);
}

static CGFloat SettingsTextContrast(NSColor *foreground, CGFloat canvas) {
    NSColor *rgb = [foreground colorUsingColorSpace:NSColorSpace.sRGBColorSpace];
    if (!rgb) return 0;
    CGFloat channel = rgb.redComponent * rgb.alphaComponent + canvas * (1 - rgb.alphaComponent);
    CGFloat text = GrayLuminance(channel);
    CGFloat background = GrayLuminance(canvas);
    return (MAX(text, background) + 0.05) / (MIN(text, background) + 0.05);
}

static void TypeSettingsQuery(NSSearchField *field, NSString *query) {
    NSTextView *editor = (NSTextView *)field.currentEditor;
    if (editor) [editor insertText:query replacementRange:NSMakeRange(0, editor.string.length)];
    else field.stringValue = query;
    [field sendAction:field.action to:field.target];
    [field.window.contentView layoutSubtreeIfNeeded];
}

static BOOL SettingsHasHighlightedRow(NSView *control) {
    for (NSView *view = control; view; view = view.superview) {
        if ([view.identifier isEqualToString:@"NotepadSettingsHighlightedRow"]) return YES;
    }
    return NO;
}

static BOOL SettingsControlIsVisible(NSView *control) {
    NSScrollView *scroll = control.enclosingScrollView;
    if (!scroll || control.hiddenOrHasHiddenAncestor || NSIsEmptyRect(control.bounds)) return NO;
    NSRect frame = [control convertRect:control.bounds toView:scroll.documentView];
    return NSContainsRect(NSInsetRect(scroll.documentVisibleRect, -1, -1), frame);
}

static void TestReleaseNotes(void) {
    NPReleaseNotes *notes = [NPReleaseNotes notesFromMarkdown:
        @"## What's new in 2.0\n\n"
         "A **quicker** way to work.\n\n"
         "### Added\n\n"
         "- **Find notes.** Enable **Search across notes** in Settings.\n"
         "  Then press ⇧⌘F.\n"
         "- Keep quiet mode available.\n\n"
         "### Changed\n\n"
         "- **Drag to reorder tabs.** Start moving immediately.\n\n"
         "### Fixed\n\n"
         "- **Saved drafts.** Restore the last selected note.\n\n"
         "This disk image is signed and notarized.\n"];
    Expect([notes.summary isEqualToString:@"A quicker way to work."],
           @"Release notes display the opening summary without Markdown syntax.");
    Expect([[notes.sections valueForKey:@"title"] isEqualToArray:@[@"Added", @"Changed", @"Fixed"]] &&
           notes.sections.firstObject.highlights.count == 2,
           @"Release highlights retain their published groups and order.");
    NPReleaseHighlight *search = notes.sections.firstObject.highlights.firstObject;
    Expect([search.title isEqualToString:@"Find notes"] &&
           [search.detail isEqualToString:@"Enable Search across notes in Settings. Then press ⇧⌘F."] &&
           [search.settingNames containsObject:@"Search across notes"],
           @"An emphasized title, wrapped description, and setting name are distinguished.");
    NPReleaseHighlight *plain = notes.sections.firstObject.highlights.lastObject;
    Expect([plain.title isEqualToString:@"Keep quiet mode available."] && !plain.detail.length && !plain.settingNames.count,
           @"Plain bullets remain readable without implying a Settings link.");
    NPReleaseHighlight *drag = notes.sections[1].highlights.firstObject;
    NPReleaseHighlight *last = notes.sections.lastObject.highlights.lastObject;
    Expect([drag.settingNames containsObject:@"Drag to reorder tabs"] &&
           [last.detail isEqualToString:@"Restore the last selected note."],
           @"A setting can title a highlight, and installer text does not extend the last highlight.");

    NPReleaseNotes *ungrouped = [NPReleaseNotes notesFromMarkdown:@"## What's new\n\n- **Keep notes.** Preserve drafts.\n\nSigned installer."];
    Expect(ungrouped.summary == nil && ungrouped.sections.count == 1 &&
           [ungrouped.sections.firstObject.title isEqualToString:@"Highlights"],
           @"Ungrouped releases retain their highlights without using installer text as a summary.");
    Expect([NPReleaseNotes notesFromMarkdown:@"## What's new\n\n  "] == nil,
           @"Heading-only release notes carry no content.");
    puts("PASS release notes");
}

static void TestNarrowAppearanceSettings(void) {
    NSString *suite = NSUUID.UUID.UUIDString;
    NSUserDefaults *defaults = [[NSUserDefaults alloc] initWithSuiteName:suite];
    NPRegisterSettingsDefaults(defaults);
    NPSettingsViewController *settings = [[NPSettingsViewController alloc] initWithDefaults:defaults
        settingsChanged:^{} wordWrapChanged:^(BOOL wrap) {}];
    NSWindow *window = [[NSWindow alloc] initWithContentRect:NSMakeRect(0, 0, 216, 520)
        styleMask:NSWindowStyleMaskTitled backing:NSBackingStoreBuffered defer:NO];
    window.releasedWhenClosed = NO;
    window.contentViewController = settings;
    [window setContentSize:NSMakeSize(216, 520)];
    [settings refreshWithWordWrap:YES];
    [window.contentView layoutSubtreeIfNeeded];
    SelectSettingsCategory(settings, @"Appearance");
    [window.contentView layoutSubtreeIfNeeded];

    NSPopUpButton *theme = (NSPopUpButton *)SettingsControlInView(settings.view, NPThemeDefaultsKey);
    NSStackView *row = (NSStackView *)theme.superview;
    NSStackView *textGroup = row.arrangedSubviews.firstObject;
    NSStackView *labels = textGroup.arrangedSubviews.lastObject;
    NSTextField *title = labels.arrangedSubviews.firstObject;
    Expect([title isKindOfClass:NSTextField.class] && [title.stringValue isEqualToString:@"Theme"] &&
           NSWidth(title.frame) >= 80 && row.orientation == NSUserInterfaceLayoutOrientationVertical &&
           SettingsControlIsVisible(theme), @"At 216 points, Appearance gives the label room and moves the control underneath.");

    [window setContentSize:NSMakeSize(640, 520)];
    [window.contentView layoutSubtreeIfNeeded];
    Expect(row.orientation == NSUserInterfaceLayoutOrientationHorizontal && SettingsControlIsVisible(theme),
           [NSString stringWithFormat:@"Widening restores a horizontal row (row %@, orientation %ld, theme %@, visible %d, pane %@).",
                    NSStringFromRect(row.frame), (long)row.orientation, NSStringFromRect(theme.frame),
                    SettingsControlIsVisible(theme), NSStringFromRect(settings.view.bounds)]);
    [window close];
    [defaults removePersistentDomainForName:suite];
    puts("PASS narrow Appearance layout");
}

static NSButton *ButtonWithTitle(NSView *view, NSString *title) {
    if ([view isKindOfClass:NSButton.class] && [((NSButton *)view).title isEqualToString:title]) return (NSButton *)view;
    for (NSView *subview in view.subviews) {
        NSButton *button = ButtonWithTitle(subview, title);
        if (button) return button;
    }
    return nil;
}

static void AnswerSheet(NSWindow *window, NSButton *control, NSString *answer) {
    [control sendAction:control.action to:control.target];
    NSButton *button = ButtonWithTitle(window.attachedSheet.contentView, answer);
    Expect(button != nil, [NSString stringWithFormat:@"The sheet offers %@.", answer]);
    [button performClick:nil];
    NSDate *deadline = [NSDate dateWithTimeIntervalSinceNow:5];
    while (window.attachedSheet && deadline.timeIntervalSinceNow > 0) {
        [NSRunLoop.currentRunLoop runMode:NSDefaultRunLoopMode beforeDate:[NSDate dateWithTimeIntervalSinceNow:0.02]];
    }
    Expect(!window.attachedSheet, @"Answering closes the sheet.");
}

static void TestKeyboardShortcuts(void) {
    NSString *suite = [@"org.example.notepad.shortcut-tests." stringByAppendingString:NSUUID.UUID.UUIDString];
    NSUserDefaults *defaults = [[NSUserDefaults alloc] initWithSuiteName:suite];
    NPShortcut *newTab = NPShortcutWithIdentifier(@"new-tab");
    NPShortcut *find = NPShortcutWithIdentifier(@"find");
    Expect(newTab && newTab.customizable && find && find.customizable &&
           [NPShortcutDisplayString(newTab, defaults) containsString:@"⌘T"],
           @"Notepad lists New Tab and Find with their built-in shortcuts.");

    NSString *problem = nil;
    Expect(!NPSetShortcut(newTab, @"j", 0, defaults, &problem) && problem.length > 0,
           @"Plain letter keys cannot be assigned as global shortcuts.");
    Expect(!NPSetShortcut(newTab, @"f", NSEventModifierFlagCommand, defaults, &problem) &&
           !NPShortcutIsCustomized(newTab, defaults), @"A conflict leaves an existing shortcut unchanged.");

    NSEventModifierFlags modifiers = NSEventModifierFlagCommand | NSEventModifierFlagControl;
    Expect(NPSetShortcut(newTab, @"j", modifiers, defaults, &problem) &&
           NPShortcutIsCustomized(newTab, defaults), @"An unused shortcut can be assigned.");
    NSUserDefaults *reopened = [[NSUserDefaults alloc] initWithSuiteName:suite];
    Expect(NPShortcutIsCustomized(newTab, reopened) &&
           [NPShortcutDisplayString(newTab, reopened) containsString:@"J"],
           @"A fresh defaults instance reads the customized shortcut.");
    Expect(!NPSetShortcut(find, @"j", modifiers, reopened, &problem),
           @"A customized binding also blocks conflicting assignments.");

    Expect(NPResetShortcut(newTab, reopened, &problem) &&
           [NPShortcutDisplayString(newTab, reopened) containsString:@"⌘T"],
           @"Reset restores the built-in shortcut.");
    Expect(NPSetShortcut(newTab, @"j", modifiers, reopened, &problem) &&
           NPSetShortcut(find, @"k", modifiers, reopened, &problem),
           @"More than one shortcut can be customized.");
    NPResetAllShortcuts(reopened);
    Expect(!NPShortcutIsCustomized(newTab, reopened) && !NPShortcutIsCustomized(find, reopened),
           @"Reset All restores every default shortcut.");

    NPSettingsViewController *settings = [[NPSettingsViewController alloc] initWithDefaults:defaults
        settingsChanged:^{} wordWrapChanged:^(BOOL wrap) {}];
    NSWindow *window = [[NSWindow alloc] initWithContentRect:NSMakeRect(0, 0, 900, 520)
                                                   styleMask:NSWindowStyleMaskTitled
                                                     backing:NSBackingStoreBuffered defer:NO];
    window.releasedWhenClosed = NO;
    window.contentViewController = settings;
    [settings refreshWithWordWrap:YES];
    NSInteger category = [settings.categoryPicker indexOfItemWithTitle:@"Shortcuts"];
    Expect(category >= 0, @"Settings includes a Shortcuts category.");
    [settings.categoryList selectRowIndexes:[NSIndexSet indexSetWithIndex:category] byExtendingSelection:NO];
    [window.contentView layoutSubtreeIfNeeded];
    NSControl *recorder = SettingsControlInView(settings.view, @"NotepadShortcutRecorder-new-tab");
    Expect([recorder isKindOfClass:NSButton.class] && !recorder.hiddenOrHasHiddenAncestor &&
           [((NSButton *)recorder).title containsString:@"⌘T"],
           @"The Shortcuts page presents a native New Tab recorder with its default key.");
    Expect(NPSetShortcut(newTab, @"j", modifiers, defaults, &problem) &&
           [((NSButton *)recorder).title containsString:@"J"],
           @"The displayed binding refreshes when it changes.");
    NSControl *reset = SettingsControlInView(settings.view, @"NotepadResetShortcut-new-tab");
    Expect(reset != nil && !reset.hiddenOrHasHiddenAncestor, @"The customized binding offers a row reset.");
    [reset sendAction:reset.action to:reset.target];
    Expect(!NPShortcutIsCustomized(newTab, defaults) && [((NSButton *)recorder).title containsString:@"⌘T"],
           @"Resetting the row restores the saved binding and displayed shortcut.");

    NSButton *resetAll = (NSButton *)SettingsControlInView(settings.view, @"NotepadResetAllShortcuts");
    Expect(!resetAll.enabled, @"Reset All is unavailable when nothing is customized.");
    Expect(NPSetShortcut(newTab, @"j", modifiers, defaults, &problem) && NPSetShortcut(find, @"k", modifiers, defaults, &problem) &&
           resetAll.enabled, @"Customize two shortcuts.");
    AnswerSheet(window, resetAll, @"Cancel");
    Expect(NPShortcutIsCustomized(newTab, defaults) && NPShortcutIsCustomized(find, defaults) && resetAll.enabled &&
           [((NSButton *)recorder).title containsString:@"J"], @"Canceling keeps the saved and displayed shortcuts.");
    AnswerSheet(window, resetAll, @"Reset All Shortcuts");
    Expect(!NPShortcutIsCustomized(newTab, defaults) && !NPShortcutIsCustomized(find, defaults) && !resetAll.enabled &&
           [((NSButton *)recorder).title containsString:@"⌘T"], @"Confirming restores every shortcut and updates Settings.");
    [window close];
    [defaults removePersistentDomainForName:suite];
    puts("PASS keyboard shortcut defaults, conflicts, persistence, reset, and settings");
}

static void TestSettingsWhatsNew(void) {
    NSString *suite = [@"org.example.notepad.whats-new-tests." stringByAppendingString:NSUUID.UUID.UUIDString];
    NSUserDefaults *defaults = [[NSUserDefaults alloc] initWithSuiteName:suite];
    NPRegisterSettingsDefaults(defaults);
    NPSettingsViewController *settings = [[NPSettingsViewController alloc] initWithDefaults:defaults
        settingsChanged:^{} wordWrapChanged:^(BOOL wrap) {}];
    NSWindow *window = [[NSWindow alloc] initWithContentRect:NSMakeRect(0, 0, 900, 480)
                                                   styleMask:NSWindowStyleMaskTitled
                                                     backing:NSBackingStoreBuffered defer:NO];
    window.releasedWhenClosed = NO;
    window.contentViewController = settings;
    [window setContentSize:NSMakeSize(900, 480)];
    [settings refreshWithWordWrap:NO];
    [window.contentView layoutSubtreeIfNeeded];

    NSPopUpButton *picker = settings.categoryPicker;
    NSTableView *categoryList = settings.categoryList;
    NSInteger editing = [picker indexOfItemWithTitle:@"Editing"];
    NSInteger whatsNew = [picker indexOfItemWithTitle:@"What’s New"];
    Expect([picker.itemTitles isEqualToArray:@[@"What’s New", @"Editing", @"Tabs & Drafts", @"Appearance", @"Shortcuts", @"Updates"]] &&
           categoryList.selectedRow == whatsNew && picker.indexOfSelectedItem == whatsNew,
           @"What’s New comes first and initially opens in Settings, followed by Editing and the other categories.");
    NSView *page = ViewWithIdentifier(settings.view, @"NotepadWhatsNew");
    NSControl *version = SettingsControlInView(page, @"NotepadInstalledVersion");
    NSButton *history = (NSButton *)SettingsControlInView(page, @"NotepadReleaseHistory");
    Expect(picker.hidden && page && !page.hiddenOrHasHiddenAncestor &&
           [version.stringValue hasPrefix:@"Notepad"] && SettingsControlIsVisible(history),
           @"The wide What’s New section shows version information and the release history action.");
    Expect(SettingsHasVisibleLabel(page, @"Release notes are unavailable for this build.") &&
           [history.title isEqualToString:@"View release history"] &&
           !SettingsControlInView(page, @"NotepadReleaseSettingLink"),
           @"A build without bundled notes shows a useful fallback and retains release history.");

    [window setContentSize:NSMakeSize(330, 300)];
    [window.contentView layoutSubtreeIfNeeded];
    Expect(!picker.hidden && picker.indexOfSelectedItem == whatsNew && !page.hiddenOrHasHiddenAncestor,
           @"Resizing to compact Settings keeps the selected What’s New page.");
    [picker selectItemAtIndex:editing];
    [picker sendAction:picker.action to:picker.target];
    Expect(!ViewWithIdentifier(settings.view, @"NotepadWhatsNew"),
           @"The compact picker can leave the release notes section.");
    [picker selectItemAtIndex:whatsNew];
    [picker sendAction:picker.action to:picker.target];
    [window.contentView layoutSubtreeIfNeeded];
    Expect(ViewWithIdentifier(settings.view, @"NotepadWhatsNew") == page && !history.hiddenOrHasHiddenAncestor,
           @"The compact picker can reopen the same What’s New page and its history action.");
    [picker selectItemAtIndex:editing];
    [picker sendAction:picker.action to:picker.target];
    [window setContentSize:NSMakeSize(900, 480)];
    [window.contentView layoutSubtreeIfNeeded];
    Expect(picker.hidden && categoryList.selectedRow == editing &&
           SettingsSwitchInView(settings.view, NPSpellCheckDefaultsKey) != nil,
           @"Returning to the Settings sidebar keeps the Editing category selected.");

    [window makeFirstResponder:nil];
    [window close];
    [defaults removePersistentDomainForName:suite];
    puts("PASS Settings What's New");
}

static void TestSettingsSearch(void) {
    NSString *suite = [@"org.example.notepad.settings-search-tests." stringByAppendingString:NSUUID.UUID.UUIDString];
    NSUserDefaults *defaults = [[NSUserDefaults alloc] initWithSuiteName:suite];
    NPRegisterSettingsDefaults(defaults);
    NPSettingsViewController *settings = [[NPSettingsViewController alloc] initWithDefaults:defaults
        settingsChanged:^{} wordWrapChanged:^(BOOL wrap) {}];
    NSWindow *window = [[NSWindow alloc] initWithContentRect:NSMakeRect(0, 0, 900, 480)
                                                   styleMask:NSWindowStyleMaskTitled
                                                     backing:NSBackingStoreBuffered defer:NO];
    window.releasedWhenClosed = NO;
    window.contentViewController = settings;
    [window setContentSize:NSMakeSize(900, 480)];
    [settings refreshWithWordWrap:NO];
    [window.contentView layoutSubtreeIfNeeded];

    NSSearchField *search = (NSSearchField *)SettingsControlInView(settings.view, @"NotepadSettingsSearchField");
    Expect([search isKindOfClass:NSSearchField.class] && !search.hiddenOrHasHiddenAncestor &&
           fabs(NSHeight(search.bounds) - 28) < 0.5,
           @"Wide Settings exposes a 28-point search field beside the category list.");
    NSPopUpButton *picker = settings.categoryPicker;
    NSInteger tabs = [picker indexOfItemWithTitle:@"Tabs & Drafts"];
    NSInteger editing = [picker indexOfItemWithTitle:@"Editing"];
    [settings.categoryList selectRowIndexes:[NSIndexSet indexSetWithIndex:editing] byExtendingSelection:NO];
    NSButton *originalSpelling = SettingsSwitchInView(settings.view, NPSpellCheckDefaultsKey);
    Expect(originalSpelling && !originalSpelling.hiddenOrHasHiddenAncestor, @"Editing shows its spelling switch.");
    NSTextField *spellingHint = SettingsVisibleLabel(settings.view, @"Show spelling hints and keep your words as typed.");
    NSColor *placeholder = [search.placeholderAttributedString attribute:NSForegroundColorAttributeName
                                                                 atIndex:0 effectiveRange:NULL];
    for (NSAppearanceName name in @[NSAppearanceNameAqua, NSAppearanceNameDarkAqua,
                                   NSAppearanceNameAccessibilityHighContrastAqua,
                                   NSAppearanceNameAccessibilityHighContrastDarkAqua]) {
        NSAppearance *appearance = [NSAppearance appearanceNamed:name];
        [appearance performAsCurrentDrawingAppearance:^{
            CGFloat canvas = [name containsString:@"Dark"] ? 0.11 : 1;
            Expect(SettingsTextContrast(placeholder, canvas) >= 4.5 &&
                   SettingsTextContrast(spellingHint.textColor, canvas) >= 4.5,
                   [NSString stringWithFormat:@"Settings search and descriptions meet 4.5:1 contrast in %@.", name]);
        }];
    }
    [settings.categoryList selectRowIndexes:[NSIndexSet indexSetWithIndex:tabs] byExtendingSelection:NO];

    [settings focusSearch];
    NSTextView *editor = (NSTextView *)search.currentEditor;
    Expect([editor isKindOfClass:NSTextView.class] && window.firstResponder == editor,
           @"The Settings search action focuses the field editor.");
    [editor insertText:@"  SpElL  " replacementRange:NSMakeRange(0, 0)];
    NSString *resultsHeading = @"Settings matching “SpElL”";
    NSDate *deadline = [NSDate dateWithTimeIntervalSinceNow:2];
    while (!SettingsHasVisibleLabel(settings.view, resultsHeading) && deadline.timeIntervalSinceNow > 0) {
        [NSRunLoop.currentRunLoop runUntilDate:[NSDate dateWithTimeIntervalSinceNow:0.025]];
        [window.contentView layoutSubtreeIfNeeded];
    }
    NSButton *spelling = SettingsSwitchInView(settings.view, NPSpellCheckDefaultsKey);
    Expect(spelling == originalSpelling && !spelling.hiddenOrHasHiddenAncestor &&
           SettingsBreadcrumbInView(settings.view, @"Editing › Writing") &&
           SettingsHasVisibleLabel(settings.view, resultsHeading),
           [NSString stringWithFormat:@"Live search should show the spelling control and breadcrumb (field “%@”, editor “%@”).",
                                      search.stringValue, editor.string]);
    [editor doCommandBySelector:@selector(insertNewline:)];
    Expect(picker.indexOfSelectedItem == tabs && search.stringValue.length > 0 &&
           SettingsBreadcrumbInView(settings.view, @"Editing › Writing"),
           @"Return refreshes the matching rows without leaving the results.");

    TypeSettingsQuery(search, @"editing HINTS spell");
    spelling = SettingsSwitchInView(settings.view, NPSpellCheckDefaultsKey);
    NSButton *writing = SettingsBreadcrumbInView(settings.view, @"Editing › Writing");
    NSView *unmatched = SettingsSwitchInView(settings.view, NPClickablePastedURLsDefaultsKey);
    Expect(spelling == originalSpelling && !spelling.hiddenOrHasHiddenAncestor && writing &&
           (!unmatched || unmatched.hiddenOrHasHiddenAncestor),
           @"All words must match across the setting name, its description, and its section.");
    spelling.state = NSControlStateValueOn;
    [spelling sendAction:spelling.action to:spelling.target];
    Expect([defaults boolForKey:NPSpellCheckDefaultsKey], @"The control in the results changes the real setting.");
    [writing sendAction:writing.action to:writing.target];
    Expect(picker.indexOfSelectedItem == editing && settings.categoryList.selectedRow == editing &&
           search.stringValue.length == 0 && SettingsSwitchInView(settings.view, NPSpellCheckDefaultsKey) == originalSpelling &&
           !originalSpelling.hiddenOrHasHiddenAncestor && originalSpelling.state == NSControlStateValueOn &&
           SettingsHasHighlightedRow(originalSpelling),
           @"The breadcrumb clears search and highlights the same control with its updated state in its original section.");

    TypeSettingsQuery(search, @"reorder");
    Expect(SettingsBreadcrumbInView(settings.view, @"Editing › Checklists") &&
           SettingsBreadcrumbInView(settings.view, @"Tabs & Drafts › Window & startup"),
           @"Results keep their original section and group across categories.");
    TypeSettingsQuery(search, @"no such notepad setting");
    Expect(SettingsHasVisibleLabel(settings.view, @"Settings matching “no such notepad setting”") &&
           !SettingsBreadcrumbInView(settings.view, @"Tabs & Drafts › Window & startup"),
           @"A query with no matches clears the previous result groups.");
    TypeSettingsQuery(search, @"");
    NSView *spellingControl = SettingsSwitchInView(settings.view, NPSpellCheckDefaultsKey);
    Expect(settings.categoryList.selectedRow == editing && !settings.categoryList.hiddenOrHasHiddenAncestor &&
           spellingControl == originalSpelling && !spellingControl.hiddenOrHasHiddenAncestor,
           @"Clearing restores the current Settings section and its original controls.");

    [settings focusSearch];
    TypeSettingsQuery(search, @"spelling");
    editor = (NSTextView *)search.currentEditor;
    [editor doCommandBySelector:@selector(cancelOperation:)];
    Expect(search.stringValue.length == 0 && window.firstResponder == editor &&
           !SettingsBreadcrumbInView(settings.view, @"Editing › Writing"),
           @"Escape clears the query while keeping focus in the search field.");
    [editor doCommandBySelector:@selector(cancelOperation:)];
    Expect(window.firstResponder == settings.categoryList, @"Escape in an empty field returns focus to Settings navigation.");

    [window setContentSize:NSMakeSize(450, 280)];
    [window.contentView layoutSubtreeIfNeeded];
    Expect(!search.hiddenOrHasHiddenAncestor && !picker.hidden && settings.categoryList.hiddenOrHasHiddenAncestor &&
           fabs(NSHeight(search.bounds) - 28) < 0.5,
           @"Narrow Settings keeps the same field height with its compact category picker.");
    [picker selectItemWithTitle:@"Appearance"];
    [picker sendAction:picker.action to:picker.target];
    [window.contentView layoutSubtreeIfNeeded];
    NSControl *slider = SettingsControlInView(settings.view, NPEditorTransparencyDefaultsKey);
    Expect(slider && !SettingsControlIsVisible(slider), @"The transparency slider begins below the compact viewport.");
    TypeSettingsQuery(search, @"transpar");
    NSButton *transparency = SettingsBreadcrumbInView(settings.view, @"Appearance › Editor Transparency");
    Expect(transparency && SettingsControlInView(settings.view, NPEditorTransparencyDefaultsKey) == slider &&
           !slider.hiddenOrHasHiddenAncestor, @"Search presents the live transparency slider in compact mode.");
    [transparency sendAction:transparency.action to:transparency.target];
    [window.contentView layoutSubtreeIfNeeded];
    Expect([picker.titleOfSelectedItem isEqualToString:@"Appearance"] && search.stringValue.length == 0 &&
           SettingsControlIsVisible(slider) && SettingsHasHighlightedRow(slider),
           @"A breadcrumb in the current section scrolls to and highlights its setting control.");

    [defaults setBool:YES forKey:NPShowTabsInSidebarDefaultsKey];
    [window setContentSize:NSMakeSize(723, 480)];
    [settings refreshWithWordWrap:NO];
    [window.contentView layoutSubtreeIfNeeded];
    [settings focusSearch];
    TypeSettingsQuery(search, @"spell");
    editor = (NSTextView *)search.currentEditor;
    Expect(!search.hiddenOrHasHiddenAncestor && picker.hidden && !settings.categoryList.hiddenOrHasHiddenAncestor &&
           SettingsBreadcrumbInView(settings.view, @"Editing › Writing"),
           @"Settings search and its category sidebar remain visible beside the note sidebar at a wide size.");
    [window setContentSize:NSMakeSize(480, 480)];
    [window.contentView layoutSubtreeIfNeeded];
    Expect(!picker.hidden && [search.stringValue isEqualToString:@"spell"] && window.firstResponder == editor &&
           SettingsBreadcrumbInView(settings.view, @"Editing › Writing"),
           @"Resizing to the compact layout preserves the active search, focus, and results.");

    [window close];
    [defaults removePersistentDomainForName:suite];
    puts("PASS settings search");
}

static NSTrackingArea *SidebarCursorTrackingArea(NPTabStrip *strip) {
    NSTrackingAreaOptions options = NSTrackingCursorUpdate | NSTrackingActiveInKeyWindow | NSTrackingInVisibleRect;
    for (NSTrackingArea *area in strip.trackingAreas) {
        if (area.owner == strip && (area.options & options) == options) return area;
    }
    return nil;
}

static void TestTabSidebarLayout(void) {
    TabHoverTestWindow *window = [[TabHoverTestWindow alloc] initWithContentRect:NSMakeRect(0, 0, 680, 240)
                                                   styleMask:NSWindowStyleMaskTitled
                                                     backing:NSBackingStoreBuffered defer:NO];
    window.releasedWhenClosed = NO;
    window.testKeyWindow = YES;
    window.testPointer = NSMakePoint(-1, -1);
    NSButton *add = [NSButton buttonWithTitle:@"+" target:nil action:NULL];
    NPTabStrip *strip = [[NPTabStrip alloc] initWithNewTabButton:add];
    strip.leadingReservedWidth = 100;
    strip.frame = NSMakeRect(0, 0, 680, 40);
    [window.contentView addSubview:strip];
    NSView *document = strip.tabDocument;
    NSScrollView *scroller = document.enclosingScrollView;
    for (NSUInteger i = 0; i < 14; i++) [document addSubview:[NSView new]];
    NSView *settings = [NSView new];
    [document addSubview:settings];
    NSArray<NSView *> *tabs = document.subviews;
    NSView *first = tabs.firstObject;
    [strip updateLayoutWithUtilityTabs:@[settings] selectedTab:first];
    NSButton *allTabs = AllTabsButtonInStrip(strip);
    Expect(!strip.showsTabsInSidebar && !scroller.hasHorizontalScroller && !scroller.hasVerticalScroller &&
           allTabs && !allTabs.hidden,
           @"Crowded top tabs have an All Tabs button and no scrollbars.");

    strip.showsTabsInSidebar = YES;
    strip.frame = NSMakeRect(0, 0, 176, 240);
    [window.contentView layoutSubtreeIfNeeded];
    NSRect firstInWindow = [first convertRect:first.bounds toView:nil];
    NSRect nextInWindow = [tabs[1] convertRect:tabs[1].bounds toView:nil];
    Expect(NSMinY(firstInWindow) >= NSMaxY(nextInWindow) &&
           fabs(NSMinX(firstInWindow) - NSMinX(nextInWindow)) < 0.5,
           @"The sidebar displays the same note tabs in order from top to bottom.");
    Expect(scroller.hasVerticalScroller && !scroller.hasHorizontalScroller && allTabs.hidden &&
           NSHeight(document.frame) > NSHeight(scroller.documentVisibleRect),
           @"Long sidebar lists scroll vertically and hide the top bar overflow button.");
    NSRect addFrame = add.frame;
    Expect(!NSIsEmptyRect(addFrame) && NSContainsRect(strip.bounds, addFrame) &&
           NSMinY(addFrame) >= NSMaxY(scroller.frame), @"The New Tab button stays above the sidebar's scrolling list.");

    NSCursor *originalCursor = NSCursor.currentCursor;
    NSPoint tabCenter = NSMakePoint(NSMidX(firstInWindow), NSMidY(firstInWindow));
    [NSCursor.IBeamCursor set];
    [strip mouseMoved:[NSEvent mouseEventWithType:NSEventTypeMouseMoved location:tabCenter modifierFlags:0
        timestamp:0 windowNumber:window.windowNumber context:nil eventNumber:1 clickCount:0 pressure:0]];
    Expect(NSCursor.currentCursor == NSCursor.arrowCursor, @"Hovering a sidebar tab resets the editor's insertion cursor.");
    NPLiveEditor *editorBehindSidebar = [[NPLiveEditor alloc] initWithFrame:window.contentView.bounds];
    [window.contentView addSubview:editorBehindSidebar positioned:NSWindowBelow relativeTo:strip];
    NSEvent *cursorEvent = [NSEvent mouseEventWithType:NSEventTypeMouseMoved location:tabCenter modifierFlags:0
        timestamp:0 windowNumber:window.windowNumber context:nil eventNumber:3 clickCount:0 pressure:0];
    window.testPointer = tabCenter;
    strip.animatesPeek = YES;
    NSView *content = window.contentView;
    NSPoint hitPoint = [content.superview convertPoint:tabCenter fromView:nil];
    Expect([[content hitTest:hitPoint] isDescendantOf:editorBehindSidebar] && !SidebarCursorTrackingArea(strip),
           @"The editor owns the cursor below the moving sidebar.");
    [NSCursor.IBeamCursor set];
    strip.animatesPeek = NO;
    NSCursor *settledCursor = NSCursor.currentCursor;
    NSTrackingArea *sidebarCursor = SidebarCursorTrackingArea(strip);
    [NSCursor.IBeamCursor set];
    [sidebarCursor.owner cursorUpdate:cursorEvent];
    Expect(sidebarCursor && settledCursor == NSCursor.arrowCursor && NSCursor.currentCursor == NSCursor.arrowCursor,
           @"A settled sidebar claims the arrow for a stationary pointer and for AppKit cursor updates.");

    strip.hidden = YES;
    [NSCursor.IBeamCursor set];
    [strip cursorUpdate:cursorEvent];
    Expect(!SidebarCursorTrackingArea(strip) && NSCursor.currentCursor == NSCursor.IBeamCursor,
           @"Hidden sidebar tracking leaves the editor cursor alone.");
    strip.hidden = NO;
    Expect(SidebarCursorTrackingArea(strip) != nil, @"Showing the sidebar restores its cursor tracking.");
    [editorBehindSidebar removeFromSuperview];
    NSView *cover = [[NSView alloc] initWithFrame:[window.contentView convertRect:firstInWindow fromView:nil]];
    [window.contentView addSubview:cover positioned:NSWindowAbove relativeTo:strip];
    [NSCursor.IBeamCursor set];
    [strip mouseMoved:[NSEvent mouseEventWithType:NSEventTypeMouseMoved location:tabCenter modifierFlags:0
        timestamp:0 windowNumber:window.windowNumber context:nil eventNumber:2 clickCount:0 pressure:0]];
    [strip cursorUpdate:cursorEvent];
    Expect(NSCursor.currentCursor == NSCursor.IBeamCursor, @"A popup covering a sidebar tab keeps its own cursor.");
    [cover removeFromSuperview];
    [originalCursor set];

    NSRect startViewport = scroller.documentVisibleRect;
    Expect(NSContainsRect(NSInsetRect(startViewport, -0.5, -0.5), first.frame),
           @"The sidebar shows the selected note after switching layouts.");
    NSPoint firstLeading = NSMakePoint(NSMidX(first.frame), NSMaxY(first.frame) - 2);
    Expect([strip insertionIndexAtPoint:[strip convertPoint:firstLeading fromView:document]] == 0,
           @"Vertical reordering uses the tab's top edge as its leading edge.");
    [strip updateLayoutWithUtilityTabs:@[settings] selectedTab:settings];
    NSRect endViewport = scroller.documentVisibleRect;
    Expect(fabs(NSMinY(startViewport) - NSMinY(endViewport)) > 1 &&
           NSContainsRect(NSInsetRect(endViewport, -0.5, -0.5), settings.frame),
           @"Selecting the last sidebar tab scrolls it completely into view.");
    Expect(NSEqualRects(addFrame, add.frame) && [document.subviews isEqualToArray:tabs],
           @"Scrolling leaves New Tab pinned and keeps the original tab views in order.");

    strip.frame = NSMakeRect(0, 0, 680, 40);
    strip.showsTabsInSidebar = NO;
    [strip updateLayoutWithUtilityTabs:@[settings] selectedTab:first];
    NSPoint leading = NSMakePoint(NSMinX(first.frame) + 1, NSMidY(first.frame));
    Expect([document.subviews isEqualToArray:tabs] && !scroller.hasHorizontalScroller &&
           !scroller.hasVerticalScroller && !allTabs.hidden && NSMaxX(first.frame) <= NSMinX(tabs[1].frame) &&
           TabIsVisible(first, scroller) &&
           [strip insertionIndexAtPoint:[strip convertPoint:leading fromView:document]] == 0,
           @"Returning to the top bar restores horizontal layout and drop positions with the same tabs.");
    [window close];
    puts("PASS tab sidebar layout");
}

static void TestTabOrderRoundTrip(void) {
    NPSession *session = [[NPSession alloc] init];
    NPNote *first = [[NPNote alloc] init];
    first.text = @"First draft";
    first.selection = NSMakeRange(3, 2);
    first.formatting = @{@"inlines": @[@[@0, @5, @(NPInlineBold)]]};
    NPNote *second = [[NPNote alloc] init];
    second.text = @"Second draft";
    NPNote *third = [[NPNote alloc] init];
    third.text = @"Third draft";
    NSArray<NPNote *> *originalOrder = @[first, second, third];
    [session.notes addObjectsFromArray:originalOrder];
    session.selectedID = first.identifier;

    Expect(![session moveNote:first toInsertionIndex:0] && ![session moveNote:first toInsertionIndex:1] &&
           ![session moveNote:first toInsertionIndex:NSNotFound] &&
           ![session moveNote:[[NPNote alloc] init] toInsertionIndex:0] &&
           [session.notes isEqualToArray:originalOrder],
           @"Dropping beside the same tab, outside the bar, or without an open note leaves the order unchanged.");
    Expect([session moveNote:first toInsertionIndex:3] && [session.notes isEqualToArray:@[second, third, first]],
           @"Dragging to the end moves the same note object past the last tab.");
    Expect([session moveNote:third toInsertionIndex:0] && [session.notes isEqualToArray:@[third, second, first]],
           @"Dragging left can insert the same note before the first tab.");
    Expect([session.selectedID isEqualToString:first.identifier] && NSEqualRanges(first.selection, NSMakeRange(3, 2)),
           @"Moving tabs preserves the selected draft and its text selection.");

    NSString *directory = [NSTemporaryDirectory() stringByAppendingPathComponent:NSUUID.UUID.UUIDString];
    NSURL *url = [[NSURL fileURLWithPath:directory isDirectory:YES] URLByAppendingPathComponent:@"session.json"];
    NSError *error = nil;
    Expect([session writeToURL:url error:&error], [NSString stringWithFormat:@"The reordered draft session can be written (%@).", error]);
    NPSession *loaded = [NPSession loadFromURL:url error:&error];
    [NSFileManager.defaultManager removeItemAtPath:directory error:NULL];
    Expect([[loaded.notes valueForKey:@"identifier"] isEqualToArray:@[third.identifier, second.identifier, first.identifier]] &&
           [loaded.selectedID isEqualToString:first.identifier], @"Reopening restores the tab order and selection.");
    NPNote *restored = loaded.notes.lastObject;
    Expect([restored.text isEqualToString:first.text] && [restored.formatting isEqual:first.formatting] &&
           NSEqualRanges(restored.selection, first.selection), @"A moved draft keeps its text, formatting, and selection after reopening.");
    puts("PASS tab order restore");
}

static void TestTabOrderSteps(void) {
    NPSession *session = [NPSession new];
    NSMutableArray<NPNote *> *notes = [NSMutableArray array];
    for (NSString *text in @[@"A", @"P", @"B", @"C", @"Q"]) {
        NPNote *note = [NPNote new];
        note.text = text;
        note.pinned = [@[@"P", @"Q"] containsObject:text];
        [notes addObject:note];
    }
    [session.notes addObjectsFromArray:notes];
    NPNote *a = notes[0], *p = notes[1], *b = notes[2], *c = notes[3], *q = notes[4];

    Expect([session insertionIndexForMovingNote:a later:NO keepingPinnedPositions:YES] == NSNotFound &&
           [session insertionIndexForMovingNote:c later:YES keepingPinnedPositions:YES] == NSNotFound,
           @"Ordinary tabs stop at either end, even with pinned notes around them.");
    Expect([session insertionIndexForMovingNote:p later:YES keepingPinnedPositions:YES] == NSNotFound &&
           [session insertionIndexForMovingNote:q later:NO keepingPinnedPositions:YES] == NSNotFound, @"Pinned tabs stay put.");
    Expect([session insertionIndexForMovingNote:[NPNote new] later:YES keepingPinnedPositions:NO] == NSNotFound &&
           [[NPSession new] insertionIndexForMovingNote:a later:YES keepingPinnedPositions:YES] == NSNotFound,
           @"A closed note has nowhere to move.");

    NSUInteger index = [session insertionIndexForMovingNote:a later:YES keepingPinnedPositions:YES];
    Expect([session moveNote:a toInsertionIndex:index keepingPinnedPositions:YES] &&
           [session.notes isEqualToArray:(@[b, p, a, c, q])], @"Moving later passes one ordinary tab.");
    index = [session insertionIndexForMovingNote:c later:NO keepingPinnedPositions:YES];
    Expect([session moveNote:c toInsertionIndex:index keepingPinnedPositions:YES] &&
           [session.notes isEqualToArray:(@[b, p, c, a, q])], @"Moving earlier passes one ordinary tab.");
    index = [session insertionIndexForMovingNote:b later:YES keepingPinnedPositions:NO];
    Expect([session moveNote:b toInsertionIndex:index keepingPinnedPositions:NO] &&
           [session.notes isEqualToArray:(@[p, b, c, a, q])], @"With pinning off, every tab counts.");
    puts("PASS tab order steps");
}

static void TestNoteSearchLayout(void) {
    NSWindow *window = [[NSWindow alloc] initWithContentRect:NSMakeRect(0, 0, 330, 240)
                                                   styleMask:NSWindowStyleMaskTitled
                                                     backing:NSBackingStoreBuffered defer:NO];
    window.releasedWhenClosed = NO;
    NSImage *plus = [NSImage imageWithSystemSymbolName:@"plus" accessibilityDescription:@"New Tab"];
    NSButton *add = [NSButton buttonWithImage:plus target:nil action:NULL];
    add.bordered = NO;
    NSBezelStyle originalBezelStyle = add.bezelStyle;
    NPTabStrip *strip = [[NPTabStrip alloc] initWithNewTabButton:add];
    strip.leadingReservedWidth = 100;
    strip.trailingReservedWidth = 48;
    strip.frame = NSMakeRect(0, 0, 330, 40);
    [window.contentView addSubview:strip];
    NSView *document = strip.tabDocument;
    NSScrollView *scroller = document.enclosingScrollView;
    for (NSUInteger index = 0; index < 14; index++) {
        AddTestTab(document, [NSString stringWithFormat:@"Note %lu", (unsigned long)(index + 1)]);
    }
    NSView *selected = document.subviews.lastObject;
    [strip updateLayoutWithUtilityTabs:@[] selectedTab:selected];
    NSButton *search = strip.searchButton;
    NSButton *allTabs = AllTabsButtonInStrip(strip);
    Expect([search isKindOfClass:NSButton.class] && search.hidden && !strip.showsNoteSearch,
           @"The search button starts hidden until note search is enabled.");
    Expect(search.image && search.imagePosition == NSImageOnly &&
           [search.accessibilityLabel isEqualToString:@"Search across notes"] && [search.toolTip isEqualToString:@"Search across notes (⌘F)"],
           @"The magnifier is an icon-only button with an accessible label and keyboard shortcut.");
    NSSize topIcon = search.image.size;
    NSRect unreservedViewport = scroller.frame;

    strip.showsNoteSearch = YES;
    [window.contentView layoutSubtreeIfNeeded];
    NSRect searchFrame = [search convertRect:search.bounds toView:strip];
    Expect(!search.hidden && !NSIsEmptyRect(searchFrame) && NSContainsRect(strip.bounds, searchFrame) &&
           NSMinX(searchFrame) >= NSMaxX(allTabs.frame) && NSMinX(searchFrame) >= NSMaxX(add.frame) &&
           NSMinX(searchFrame) >= NSMaxX(scroller.frame) && !search.bordered &&
           fabs(NSWidth(searchFrame) - NSWidth(add.frame)) < 0.5 && fabs(NSMidY(searchFrame) - NSMidY(add.frame)) < 0.5,
           @"At minimum window width the compact search button stays to the right of the tabs, New Tab, and All Tabs.");
    Expect(!allTabs.hidden && TabIsVisible(selected, scroller) && !scroller.hasHorizontalScroller,
           @"With search and an update button, crowded tabs remain usable through the existing overflow behavior.");
    NSPoint searchCenter = NSMakePoint(NSMidX(searchFrame), NSMidY(searchFrame));
    Expect([strip insertionIndexAtPoint:searchCenter] == NSNotFound, @"Note search is not a tab drop target.");

    strip.showsNoteSearch = NO;
    [window.contentView layoutSubtreeIfNeeded];
    Expect(search.hidden && NSEqualRects(scroller.frame, unreservedViewport),
           @"Disabling search gives the top tab strip its original space back.");

    strip.showsTabsInSidebar = YES;
    strip.frame = NSMakeRect(0, 0, 176, 240);
    NSRect originalSidebarAddFrame = add.frame;
    strip.showsNoteSearch = YES;
    [window.contentView layoutSubtreeIfNeeded];
    searchFrame = [search convertRect:search.bounds toView:strip];
    Expect(!search.hidden && !NSIsEmptyRect(searchFrame) && NSContainsRect(strip.bounds, searchFrame) &&
           NSContainsRect(strip.bounds, add.frame) && fabs(NSWidth(searchFrame) - NSWidth(add.frame)) < 0.5 &&
           fabs(NSMidY(searchFrame) - NSMidY(add.frame)) < 0.5 &&
           NSMaxX(searchFrame) <= NSMinX(add.frame) &&
           NSMinY(searchFrame) >= NSMaxY(scroller.frame) && NSMaxY(searchFrame) <= NSHeight(strip.bounds) - 52 &&
           fabs(NSMinX(searchFrame) - NSMinX(originalSidebarAddFrame)) < 0.5 &&
           fabs(NSMaxX(add.frame) - NSMaxX(originalSidebarAddFrame)) < 0.5 &&
           allTabs.hidden && scroller.hasVerticalScroller,
           @"Search and New Tab share the width equally in a row above the sidebar tabs and below the window buttons.");
    NSRect sidebarAddFrame = add.frame;
    [strip updateLayoutWithUtilityTabs:@[] selectedTab:document.subviews.firstObject];
    Expect(NSEqualRects(sidebarAddFrame, add.frame) && NSEqualRects(searchFrame, search.frame),
           @"Scrolling between the first and last note keeps both sidebar controls pinned.");
    CGFloat betweenActions = (NSMaxX(searchFrame) + NSMinX(sidebarAddFrame)) / 2;
    Expect([strip insertionIndexAtPoint:NSMakePoint(NSMidX(searchFrame), NSMidY(searchFrame))] == NSNotFound &&
           [strip insertionIndexAtPoint:NSMakePoint(NSMidX(sidebarAddFrame), NSMidY(sidebarAddFrame))] == NSNotFound &&
           [strip insertionIndexAtPoint:NSMakePoint(betweenActions, NSMidY(sidebarAddFrame))] == NSNotFound,
           @"The sidebar toolbar is excluded from tab reorder targets.");
    NSSize sidebarIcon = search.image.size;
    Expect(topIcon.width > sidebarIcon.width && topIcon.height > sidebarIcon.height &&
           NSWidth(search.frame) >= sidebarIcon.width,
           @"The top magnifier is larger without growing the sidebar icon or its hit target.");
    Expect(!search.bordered && !add.bordered && search.image && add.image && !add.transparent,
           @"Both sidebar actions show their icons in the paired layout.");
    strip.showsNoteSearch = NO;
    Expect(search.hidden && NSEqualRects(add.frame, originalSidebarAddFrame) &&
           !add.bordered && add.transparent && add.bezelStyle == originalBezelStyle,
           @"Disabling search restores the full-width labelled New Tab control.");
    strip.showsTabsInSidebar = NO;
    Expect(NSEqualSizes(search.image.size, topIcon), @"Switching back restores the larger top magnifier.");
    [window close];
    puts("PASS note search layout");
}

static void TestTabStripLayout(void) {
    NSWindow *window = [[NSWindow alloc] initWithContentRect:NSMakeRect(0, 0, 680, 240)
                                                  styleMask:NSWindowStyleMaskTitled | NSWindowStyleMaskResizable
                                                    backing:NSBackingStoreBuffered defer:NO];
    window.releasedWhenClosed = NO;
    NSButton *add = [NSButton buttonWithTitle:@"+" target:nil action:NULL];
    NPTabStrip *strip = [[NPTabStrip alloc] initWithNewTabButton:add];
    strip.translatesAutoresizingMaskIntoConstraints = NO;
    [window.contentView addSubview:strip];
    [NSLayoutConstraint activateConstraints:@[
        [strip.topAnchor constraintEqualToAnchor:window.contentView.topAnchor],
        [strip.leadingAnchor constraintEqualToAnchor:window.contentView.leadingAnchor],
        [strip.trailingAnchor constraintEqualToAnchor:window.contentView.trailingAnchor],
    ]];
    [window.contentView layoutSubtreeIfNeeded];
    NSView *document = strip.tabDocument;
    NSScrollView *scroller = document.enclosingScrollView;
    NSView *first = AddTestTab(document, @"Note 1");
    [strip updateLayoutWithUtilityTabs:@[] selectedTab:first];
    [window.contentView layoutSubtreeIfNeeded];
    CGFloat preferred = NSWidth(first.frame);
    NSButton *allTabs = AllTabsButtonInStrip(strip);
    Expect(allTabs && allTabs.hidden && !scroller.hasHorizontalScroller,
           @"A single top tab shows neither a scrollbar nor the overflow button.");
    Expect(!add.hidden && add.alphaValue == 1 && !NSIsEmptyRect(add.frame) &&
           NSContainsRect(strip.bounds, add.frame) && NSMinX(add.frame) >= NSMaxX(scroller.frame),
           @"A single top tab keeps the New Tab button visible beside it without hovering.");

    for (NSUInteger i = 2; i <= 5; i++) {
        AddTestTab(document, [NSString stringWithFormat:@"Note %lu", (unsigned long)i]);
    }
    [strip updateLayoutWithUtilityTabs:@[] selectedTab:document.subviews.lastObject];
    [window.contentView layoutSubtreeIfNeeded];
    CGFloat compact = NSWidth(first.frame);
    Expect(compact > 0 && compact < preferred, @"Crowded tabs shrink before scrolling.");
    Expect(NSWidth(document.frame) <= NSWidth(scroller.documentVisibleRect) + 1 && allTabs.hidden,
           @"Five notes fit side by side without the overflow button in a 680-point window.");
    Expect(add.alphaValue == 0, @"A row of multiple top tabs still reveals the New Tab button on hover.");
    Expect(NSWidth(window.contentView.bounds) == 680, @"Opening notes preserves the window width.");
    [window setContentSize:NSMakeSize(920, 240)];
    [window.contentView layoutSubtreeIfNeeded];
    Expect(NSWidth(first.frame) > compact, @"Widening the window gives tabs more space.");

    NSView *last = document.subviews.lastObject;
    NSRect firstFrame = first.frame;
    NSRect lastFrame = last.frame;
    CGFloat tabCenterY = NSMidY(firstFrame);
    NSPoint atStart = [strip convertPoint:NSMakePoint(NSMinX(firstFrame) + 1, tabCenterY) fromView:document];
    NSPoint afterFirst = [strip convertPoint:NSMakePoint(NSMaxX(firstFrame) - 1, tabCenterY) fromView:document];
    NSPoint atEnd = [strip convertPoint:NSMakePoint(NSMaxX(lastFrame) - 1, tabCenterY) fromView:document];
    Expect([strip insertionIndexAtPoint:atStart] == 0 && [strip insertionIndexAtPoint:afterFirst] == 1 &&
           [strip insertionIndexAtPoint:atEnd] == 5, @"The drag destination follows tab midpoints and supports both ends.");
    NSPoint atAdd = [strip convertPoint:NSMakePoint(NSMidX(add.bounds), NSMidY(add.bounds)) fromView:add];
    Expect([strip insertionIndexAtPoint:atAdd] == NSNotFound &&
           [strip insertionIndexAtPoint:NSMakePoint(atStart.x, NSMaxY(strip.bounds) + 1)] == NSNotFound,
           @"The new-tab button and points outside the bar are not reorder targets.");

    [window setContentSize:NSMakeSize(370, 240)];
    [window.contentView layoutSubtreeIfNeeded];
    Expect(NSWidth(first.frame) > 0 && NSWidth(first.frame) < 80 && allTabs.hidden &&
           NSWidth(document.frame) <= NSWidth(scroller.documentVisibleRect) + 1,
           @"Tabs fit below the old 80-point minimum before the overflow button appears.");

    for (NSUInteger i = 6; i <= 12; i++) {
        AddTestTab(document, [NSString stringWithFormat:@"Note %lu", (unsigned long)i]);
    }
    NSView *settings = AddTestTab(document, @"Settings");
    NSView *board = AddTestTab(document, @"Kanban");
    NSArray<NSView *> *utilityTabs = @[settings, board];
    NSArray<NSView *> *tabOrder = document.subviews;
    [strip updateLayoutWithUtilityTabs:utilityTabs selectedTab:board];
    [window setContentSize:NSMakeSize(330, 240)];
    for (NSNumber *style in @[@(NSScrollerStyleLegacy), @(NSScrollerStyleOverlay)]) {
        scroller.scrollerStyle = style.integerValue;
        [strip updateLayoutWithUtilityTabs:utilityTabs selectedTab:board];
        [window.contentView layoutSubtreeIfNeeded];
        Expect(NSWidth(window.contentView.bounds) == 330 && !scroller.hasHorizontalScroller &&
               fabs(NSHeight(strip.frame) - 52) < 0.5 && NSWidth(document.frame) > NSWidth(scroller.documentVisibleRect),
               @"Overflow keeps the same 52-point height and no scrollbar in either macOS scroller style.");
        Expect(TabIsVisible(board, scroller) && !allTabs.hidden,
               @"The active Kanban tab and the overflow button stay visible at the minimum window width.");
    }

    NSPoint atBoard = [strip convertPoint:NSMakePoint(NSMidX(board.frame), NSMidY(board.frame)) fromView:document];
    Expect(NSMinX(scroller.documentVisibleRect) > 0 && [strip insertionIndexAtPoint:atBoard] == 12,
           @"A drop on the scrolled Kanban tab inserts the note before the utility tabs.");
    NSPoint atOverflow = [strip convertPoint:NSMakePoint(NSMidX(allTabs.bounds), NSMidY(allTabs.bounds)) fromView:allTabs];
    Expect([strip insertionIndexAtPoint:atOverflow] == NSNotFound, @"The overflow button is not a reorder target.");
    Expect(NSContainsRect(strip.bounds, add.frame) && NSContainsRect(strip.bounds, allTabs.frame) &&
           !NSIntersectsRect(add.frame, allTabs.frame) && !NSIntersectsRect(add.frame, scroller.frame) &&
           !NSIntersectsRect(allTabs.frame, scroller.frame),
           @"New Tab and All Tabs stay fully accessible beside the scrolled document.");

    __block NSView *selectedFromMenu = nil;
    __weak NPTabStrip *weakStrip = strip;
    strip.selectTab = ^(NSView *tab) {
        selectedFromMenu = tab;
        [weakStrip updateLayoutWithUtilityTabs:utilityTabs selectedTab:tab];
    };
    NSMenu *menu = [strip allTabsMenu];
    Expect([[menu.itemArray valueForKey:@"title"] isEqualToArray:[tabOrder valueForKey:@"accessibilityLabel"]],
           @"The All Tabs menu lists every note and utility tab in document order.");
    NSMenuItem *firstItem = [menu itemAtIndex:0];
    Expect([NSApp sendAction:firstItem.action to:firstItem.target from:firstItem] &&
           selectedFromMenu == first && TabIsVisible(first, scroller),
           @"The All Tabs menu selects and reveals a note outside the viewport.");
    NSMenuItem *settingsItem = [menu itemWithTitle:@"Settings"];
    Expect([NSApp sendAction:settingsItem.action to:settingsItem.target from:settingsItem] &&
           selectedFromMenu == settings && TabIsVisible(settings, scroller) && [document.subviews isEqualToArray:tabOrder],
           @"The menu also reveals Settings without changing tab order.");
    NSPoint atSettings = [strip convertPoint:NSMakePoint(NSMidX(settings.frame), NSMidY(settings.frame)) fromView:document];
    Expect([strip insertionIndexAtPoint:atSettings] == 12,
           @"Drops on Settings also insert the note before the utility tabs.");

    for (NSView *tab in document.subviews) {
        if (tab != first) [tab removeFromSuperview];
    }
    [strip updateLayoutWithUtilityTabs:@[] selectedTab:first];
    [window.contentView layoutSubtreeIfNeeded];
    Expect(NSWidth(first.frame) == preferred && NSWidth(window.contentView.bounds) == 330 &&
           allTabs.hidden && TabIsVisible(first, scroller),
           @"Closing tabs hides the overflow button and restores preferred tab width in the same window.");
    Expect(add.alphaValue == 1, @"Closing back to one tab makes the New Tab button visible again.");
    [window close];
    puts("PASS tab strip layout");
}

static NSPoint TabCenterInWindow(NSView *tab) {
    return [tab convertPoint:NSMakePoint(NSMidX(tab.bounds), NSMidY(tab.bounds)) toView:nil];
}

static void DrainTabAccessibilityActions(void) {
    __block BOOL drained = NO;
    dispatch_async(dispatch_get_main_queue(), ^{ drained = YES; });
    NSDate *deadline = [NSDate dateWithTimeIntervalSinceNow:2];
    while (!drained && deadline.timeIntervalSinceNow > 0) {
        [NSRunLoop.currentRunLoop runUntilDate:[NSDate dateWithTimeIntervalSinceNow:0.01]];
    }
    Expect(drained, @"The main queue delivered pending tab actions.");
}

static void TestTabCloseAccessibilityAction(void) {
    NSWindow *window = [[NSWindow alloc] initWithContentRect:NSMakeRect(0, 0, 640, 360)
        styleMask:NSWindowStyleMaskTitled backing:NSBackingStoreBuffered defer:NO];
    window.releasedWhenClosed = NO;
    MotionTestTabStrip *strip = [[MotionTestTabStrip alloc] initWithNewTabButton:[NSButton new]];
    [window.contentView addSubview:strip];
    NSView *tab = AddTestTab(strip.tabDocument, @"Groceries");
    NSButton *close = [NSButton buttonWithTitle:@"" target:strip action:@selector(closeTestTab:)];
    close.hidden = YES;
    close.accessibilityLabel = @"Close Groceries";
    [tab addSubview:close];
    NSAccessibilityCustomAction *action = NPTabCloseAccessibilityAction(close);
    close.enabled = NO;
    Expect(!action.handler(), @"A disabled close button rejects the accessibility request.");
    close.enabled = YES;
    Expect([action.name isEqualToString:@"Close Groceries"] && action.handler(),
           @"VoiceOver can close a tab without hovering over its close button.");
    Expect(tab.window == window && strip.tabClicks == 0,
           @"The tab stays accessible until the Close action has returned.");

    NSView *other = AddTestTab(strip.tabDocument, @"Other");
    NSButton *otherClose = [NSButton buttonWithTitle:@"" target:strip action:@selector(closeTestTab:)];
    otherClose.accessibilityLabel = @"Close Other";
    [other addSubview:otherClose];
    NSAccessibilityCustomAction *stale = NPTabCloseAccessibilityAction(otherClose);
    Expect(stale.handler(), @"An attached tab accepts a Close request.");
    [other removeFromSuperview];
    NSView *replacement = AddTestTab(strip.tabDocument, @"Other");

    DrainTabAccessibilityActions();
    Expect(!tab.superview && strip.tabClicks == 1 && replacement.window == window,
           @"Only the original tab closes. A request for a removed tab is discarded.");
    Expect(!action.handler() && !stale.handler(), @"Detached tabs reject further Close actions.");
    [window close];
    puts("PASS tab accessibility close action");
}

static void TestTabDuplicateAccessibilityAction(void) {
    NSWindow *window = [[NSWindow alloc] initWithContentRect:NSMakeRect(0, 0, 640, 360)
        styleMask:NSWindowStyleMaskTitled backing:NSBackingStoreBuffered defer:NO];
    window.releasedWhenClosed = NO;
    MotionTestTabStrip *strip = [[MotionTestTabStrip alloc] initWithNewTabButton:[NSButton new]];
    [window.contentView addSubview:strip];
    NSView *tab = AddTestTab(strip.tabDocument, @"Groceries");
    NSButton *button = [NSButton new];
    [tab addSubview:button];
    NSMenu *menu = [NSMenu new];
    NSMenuItem *item = [menu addItemWithTitle:@"Duplicate Tab" action:@selector(duplicateTestTab:) keyEquivalent:@""];
    item.target = strip;
    button.menu = menu;
    NSAccessibilityCustomAction *action = NPTabDuplicateAccessibilityAction(button, item);

    Expect([action.name isEqualToString:item.title] && action.handler(), @"Accept the Duplicate Tab action.");
    Expect(strip.tabClicks == 0, @"Return the accessibility result before the copy takes focus.");
    DrainTabAccessibilityActions();
    Expect(strip.tabClicks == 1 && strip.lastDuplicateItem == item, @"Dispatch the original menu item exactly once.");

    item.enabled = NO;
    Expect(!action.handler(), @"A disabled Duplicate Tab action is unavailable.");
    item.enabled = YES;
    item.hidden = YES;
    Expect(!action.handler(), @"A hidden Duplicate Tab action is unavailable.");
    item.hidden = NO;
    Expect(action.handler(), @"Queue a duplicate before the menu changes.");
    button.menu = nil;
    DrainTabAccessibilityActions();
    Expect(strip.tabClicks == 1 && !action.handler(), @"A removed menu item cannot duplicate a note.");

    button.menu = menu;
    Expect(action.handler(), @"Queue a duplicate before the tab closes.");
    [tab removeFromSuperview];
    DrainTabAccessibilityActions();
    Expect(strip.tabClicks == 1 && !action.handler(), @"A detached tab cannot deliver a pending duplicate request.");
    [window close];
    puts("PASS tab accessibility duplicate action");
}

static void TestTabHover(void) {
    TabHoverTestWindow *window = [[TabHoverTestWindow alloc] initWithContentRect:NSMakeRect(0, 0, 330, 350)
        styleMask:NSWindowStyleMaskTitled backing:NSBackingStoreBuffered defer:NO];
    window.releasedWhenClosed = NO;
    window.testKeyWindow = YES;
    window.testPointer = NSMakePoint(-1, -1);
    NSButton *add = [NSButton buttonWithTitle:@"+" target:nil action:NULL];
    NPTabStrip *strip = [[NPTabStrip alloc] initWithNewTabButton:add];
    strip.frame = NSMakeRect(0, 0, 330, 52);
    [window.contentView addSubview:strip];
    NSMutableSet<NSView *> *hovered = [NSMutableSet set];
    strip.tabHoverAppearance = ^(NSView *tab, BOOL on) {
        if (on) [hovered addObject:tab];
        else [hovered removeObject:tab];
    };

    NSView *document = strip.tabDocument;
    NSView *first = AddTestTab(document, @"First");
    NSView *second = AddTestTab(document, @"Second");
    [strip updateLayoutWithUtilityTabs:@[] selectedTab:first];
    for (NSUInteger i = 0; i < 10; i++) AddTestTab(document, @"Note");
    [strip updateLayoutWithUtilityTabs:@[] selectedTab:first];
    Expect(NSWidth(first.frame) < 104, @"Crowded top tabs use compact marks.");

    window.testPointer = TabCenterInWindow(first);
    [strip updateTrackingAreas];
    Expect([hovered isEqualToSet:[NSSet setWithObject:first]], @"Only the compact tab under the pointer is hovered.");
    window.testPointer = TabCenterInWindow(second);
    [strip mouseMoved:[NSEvent mouseEventWithType:NSEventTypeMouseMoved location:window.testPointer modifierFlags:0
        timestamp:0 windowNumber:window.windowNumber context:nil eventNumber:1 clickCount:0 pressure:0]];
    Expect([hovered isEqualToSet:[NSSet setWithObject:second]], @"Moving over a sibling clears the previous hover.");

    window.testPointer = TabCenterInWindow(first);
    [strip updateTrackingAreas];
    NSClipView *clip = document.enclosingScrollView.contentView;
    NSPoint shifted = NSMakePoint(NSMinX(second.frame), NSMinY(clip.bounds));
    [clip scrollToPoint:[clip constrainBoundsRect:NSMakeRect(shifted.x, shifted.y,
                                                            NSWidth(clip.bounds), NSHeight(clip.bounds))].origin];
    Expect([hovered isEqualToSet:[NSSet setWithObject:second]], @"Scrolling updates the hovered tab beneath a stationary pointer.");

    window.testKeyWindow = NO;
    [NSNotificationCenter.defaultCenter postNotificationName:NSWindowDidResignKeyNotification object:window];
    Expect(hovered.count == 0, @"Losing the key window clears hover.");
    window.testKeyWindow = YES;
    [NSNotificationCenter.defaultCenter postNotificationName:NSWindowDidBecomeKeyNotification object:window];
    Expect([hovered isEqualToSet:[NSSet setWithObject:second]], @"Key window activation restores only the current hover.");

    strip.showsTabsInSidebar = YES;
    strip.frame = NSMakeRect(0, 0, 232, 350);
    [strip updateLayoutWithUtilityTabs:@[] selectedTab:first];
    window.testPointer = TabCenterInWindow(first);
    [strip updateTrackingAreas];
    Expect([hovered isEqualToSet:[NSSet setWithObject:first]], @"Only one sidebar row is hovered.");
    [strip beginTabDrag:first atPoint:[strip convertPoint:window.testPointer fromView:nil]];
    Expect(hovered.count == 0, @"Lifting a tab clears the close affordance while it is carried.");
    [strip cancelTabDrag];
    Expect([hovered isEqualToSet:[NSSet setWithObject:first]], @"Canceling the drag restores the correct hover.");

    [first removeFromSuperview];
    [strip updateLayoutWithUtilityTabs:@[] selectedTab:second];
    Expect([hovered isEqualToSet:[NSSet setWithObject:second]], @"Rebuilding at a stationary pointer replaces the old hover.");
    [strip mouseExited:[NSEvent enterExitEventWithType:NSEventTypeMouseExited location:NSMakePoint(-1, -1)
        modifierFlags:0 timestamp:0 windowNumber:window.windowNumber context:nil eventNumber:2 trackingNumber:0 userData:NULL]];
    Expect(hovered.count == 0, @"Leaving the strip clears all tab hover.");
    NSButton *button = [NSButton buttonWithTitle:@"Second" target:nil action:NULL];
    NSClickGestureRecognizer *unrelated = [[NSClickGestureRecognizer alloc] initWithTarget:nil action:NULL];
    [button addGestureRecognizer:unrelated];
    [strip enableDraggingForTabButton:button];
    [strip enableDraggingForTabButton:button];
    Expect(button.gestureRecognizers.count == 2, @"Updating an existing tab leaves a single reorder recognizer.");
    [strip disableDraggingForTabButton:button];
    Expect([button.gestureRecognizers isEqualToArray:@[unrelated]], @"Disabling reorder preserves unrelated gestures.");
    [window close];
    puts("PASS exclusive tab hover");
}

static void TestTabDragMotion(void) {
    NSWindow *window = [[NSWindow alloc] initWithContentRect:NSMakeRect(0, 0, 680, 240)
                                                   styleMask:NSWindowStyleMaskTitled
                                                     backing:NSBackingStoreBuffered defer:NO];
    window.releasedWhenClosed = NO;
    NSButton *add = [NSButton buttonWithTitle:@"+" target:nil action:NULL];
    MotionTestTabStrip *strip = [[MotionTestTabStrip alloc] initWithNewTabButton:add];
    strip.frame = NSMakeRect(0, 0, 680, 40);
    [window.contentView addSubview:strip];
    NSView *document = strip.tabDocument;
    NSView *first = AddTestTab(document, @"First");
    NSView *second = AddTestTab(document, @"Second");
    NSView *third = AddTestTab(document, @"Third");
    NSView *settings = AddTestTab(document, @"Settings");
    NSArray *original = @[first, second, third, settings];
    [strip updateLayoutWithUtilityTabs:@[settings] selectedTab:first];
    [window.contentView layoutSubtreeIfNeeded];
    NSRect firstFrame = first.frame;
    NSRect secondFrame = second.frame;
    const CGFloat grabOffset = 10;
    CGFloat halfStep = (NSWidth(secondFrame) + 2) / 2;
    NSPoint pickup = [strip convertPoint:NSMakePoint(NSMinX(firstFrame) + grabOffset, NSMidY(firstFrame)) fromView:document];
    NSPoint movePastSecond = NSMakePoint(pickup.x + halfStep + 4, pickup.y);
    NSPoint moveBeforeSecond = NSMakePoint(movePastSecond.x - 8, movePastSecond.y);
    NSPoint drop = [strip convertPoint:NSMakePoint(NSMaxX(third.frame) - 4, NSMidY(third.frame)) fromView:document];
    __block NSUInteger edits = 0;
    __block NSUInteger insertion = NSNotFound;
    strip.reorderTab = ^BOOL(NSView *tab, NSUInteger index) {
        Expect(tab == first, @"The callback receives the original tab view.");
        edits++;
        insertion = index;
        return YES;
    };

    second.wantsLayer = YES;
    __block NSUInteger drawnCarry = 0;
    strip.tabDragAppearance = ^(NSView *tab, BOOL carried, BOOL rowCarrying) {
        if (tab == first && carried && rowCarrying) drawnCarry = 1;
        if (tab == first && !carried && !rowCarrying) drawnCarry = 0;
    };
    [strip beginTabDrag:first atPoint:pickup];
    [strip updateTabDragAtPoint:movePastSecond];
    CGFloat pointerX = [document convertPoint:movePastSecond fromView:strip].x;
    Expect(fabs(pointerX - NSMinX(first.frame) - grabOffset) < 0.01 &&
           [document.subviews isEqualToArray:original] && edits == 0,
           @"An off-center pickup follows the pointer without jumping or committing a reorder.");
    Expect([strip insertionIndexAtPoint:movePastSecond] == 2,
           @"The held tab's leading edge moves a neighbor aside after half its step.");
    Expect([second.layer animationForKey:@"position"] != nil && [first.layer animationForKey:@"position"] == nil,
           @"Only the neighbor springs into its new slot while the held tab stays with the pointer.");
    Expect(drawnCarry == 1, @"The carried appearance is active while the pointer holds the tab.");
    [strip updateTabDragAtPoint:moveBeforeSecond];
    Expect([strip insertionIndexAtPoint:moveBeforeSecond] == 0 && edits == 0,
           @"Reversing across the same midpoint previews the original slot.");
    [strip cancelTabDrag];
    Expect(NSEqualRects(first.frame, firstFrame) && NSEqualRects(second.frame, secondFrame) && edits == 0 && drawnCarry == 0,
           @"Cancel restores the tab frames and appearance without a reorder callback.");

    [strip beginTabDrag:first atPoint:pickup];
    [strip finishTabDragAtPoint:NSMakePoint(drop.x, NSMaxY(strip.bounds) + 10)];
    Expect([document.subviews isEqualToArray:original] && edits == 0,
           @"Releasing outside the strip leaves tab order unchanged.");
    [strip cancelTabDrag];

    strip.reducedMotion = YES;
    [strip beginTabDrag:first atPoint:pickup];
    [strip updateTabDragAtPoint:drop];
    [strip finishTabDragAtPoint:drop];
    Expect(edits == 1 && insertion == 3 && [document.subviews isEqualToArray:@[second, third, first, settings]],
           @"With Reduce Motion, a valid drop commits the logical insertion immediately and leaves Settings last.");
    [window close];
    puts("PASS tab drag motion");
}

static void TestPinnedTabStripLayout(void) {
    NSWindow *window = [[NSWindow alloc] initWithContentRect:NSMakeRect(0, 0, 760, 345)
                                                   styleMask:NSWindowStyleMaskTitled
                                                     backing:NSBackingStoreBuffered defer:NO];
    window.releasedWhenClosed = NO;
    NSButton *add = [NSButton buttonWithTitle:@"+" target:nil action:NULL];
    MotionTestTabStrip *strip = [[MotionTestTabStrip alloc] initWithNewTabButton:add];
    strip.reducedMotion = YES;
    strip.leadingReservedWidth = 96;
    strip.frame = NSMakeRect(0, 290, 760, 52);
    [window.contentView addSubview:strip];
    NSView *document = strip.tabDocument;
    NSScrollView *scroller = document.enclosingScrollView;
    NSView *firstPin = AddTestTab(document, @"An important pinned note");
    NSView *secondPin = AddTestTab(document, @"Second pin");
    NSView *thirdPin = AddTestTab(document, @"Third pin");
    NSView *first = AddTestTab(document, @"First ordinary note");
    NSView *second = AddTestTab(document, @"Second ordinary note");
    NSView *settings = AddTestTab(document, @"Settings");
    NSArray<NSView *> *pins = @[firstPin, secondPin, thirdPin];
    NSArray<NSView *> *original = @[firstPin, secondPin, thirdPin, first, second, settings];
    strip.pinnedTabs = pins;
    [strip updateLayoutWithUtilityTabs:@[settings] selectedTab:firstPin];

    NSRect firstPinInStrip = [strip convertRect:firstPin.frame fromView:document];
    Expect(NSMinX(firstPinInStrip) >= strip.leadingReservedWidth && NSWidth(firstPin.frame) < NSWidth(first.frame) &&
           NSMaxX(firstPin.frame) < NSMinX(secondPin.frame) && NSMaxX(thirdPin.frame) < NSMinX(first.frame),
           @"Compact top pins precede the ordinary tabs and leave the window controls clear.");
    NSMenuItem *pinMenuItem = [strip allTabsMenu].itemArray.firstObject;
    Expect([pinMenuItem.title isEqualToString:@"An important pinned note"] &&
           pinMenuItem.state == NSControlStateValueOn,
           @"A compact pin keeps its full accessible title and selection in the All Tabs menu.");

    __block NSUInteger reorders = 0, insertion = NSNotFound;
    strip.reorderTab = ^BOOL(NSView *tab, NSUInteger index) {
        reorders++;
        insertion = index;
        return YES;
    };
    NSPoint pinCenter = NSMakePoint(NSMidX(firstPinInStrip), NSMidY(firstPinInStrip));
    NSPoint pickup = [strip convertPoint:NSMakePoint(NSMinX(first.frame) + 8, NSMidY(first.frame)) fromView:document];
    NSPoint drop = [strip convertPoint:NSMakePoint(NSMaxX(second.frame) - 2, NSMidY(second.frame)) fromView:document];
    [strip beginTabDrag:firstPin atPoint:pinCenter];
    [strip finishTabDragAtPoint:drop];
    [strip beginTabDrag:first atPoint:pickup];
    [strip updateTabDragAtPoint:pinCenter];
    Expect(NSMinX(first.frame) > NSMaxX(thirdPin.frame), @"A dragged ordinary tab cannot cover the pins.");
    [strip finishTabDragAtPoint:pinCenter];
    Expect(reorders == 0 && [document.subviews isEqualToArray:original],
           @"Neither dragging a pin nor dropping an ordinary tab onto a pin changes their order.");

    [strip beginTabDrag:first atPoint:pickup];
    [strip updateTabDragAtPoint:drop];
    [strip finishTabDragAtPoint:drop];
    Expect(reorders == 1 && insertion == 2 &&
           [document.subviews isEqualToArray:@[firstPin, secondPin, thirdPin, second, first, settings]],
           @"Tab reordering counts only ordinary notes and keeps pinned and utility tabs in place.");

    strip.showsTabsInSidebar = YES;
    strip.frame = NSMakeRect(0, 0, 232, 345);
    [strip updateLayoutWithUtilityTabs:@[settings] selectedTab:firstPin];
    firstPinInStrip = [strip convertRect:firstPin.frame fromView:document];
    Expect(NSMinY(add.frame) - NSMaxY(firstPinInStrip) >= 6 &&
           NSMinY(firstPin.frame) == NSMinY(secondPin.frame) && NSMaxX(firstPin.frame) < NSMinX(secondPin.frame) &&
           NSMinY(firstPin.frame) > NSMaxY(thirdPin.frame) && NSMinY(thirdPin.frame) > NSMaxY(second.frame) &&
           NSHeight(firstPin.frame) < NSHeight(second.frame),
           @"The sidebar lays out compact pins below the actions, wrapping before the ordinary note list.");

    pickup = [strip convertPoint:NSMakePoint(NSMidX(second.frame), NSMaxY(second.frame) - 4) fromView:document];
    drop = [strip convertPoint:NSMakePoint(NSMidX(first.frame), NSMinY(first.frame) + 2) fromView:document];
    [strip beginTabDrag:second atPoint:pickup];
    [strip finishTabDragAtPoint:drop];
    Expect(reorders == 2 && insertion == 2 && [document.subviews isEqualToArray:original],
           @"The sidebar pin grid does not take part in ordinary vertical reordering.");

    strip.frame = NSMakeRect(0, 0, 128, 345);
    Expect(NSMinX(firstPin.frame) == NSMinX(secondPin.frame) && NSMinY(firstPin.frame) > NSMaxY(secondPin.frame),
           @"A narrow sidebar falls back to a single column for pinned notes.");

    for (NSUInteger i = 0; i < 12; i++) AddTestTab(document, @"Additional note");
    NSView *last = document.subviews.lastObject;
    [strip updateLayoutWithUtilityTabs:@[settings] selectedTab:last];
    Expect(scroller.hasVerticalScroller && NSHeight(document.frame) > NSHeight(scroller.documentVisibleRect) &&
           TabIsVisible(last, scroller), @"A crowded sidebar keeps its selected note reachable with pins enabled.");
    [strip updateLayoutWithUtilityTabs:@[settings] selectedTab:firstPin];
    Expect(TabIsVisible(firstPin, scroller), @"Selecting a pin scrolls it into view in a crowded sidebar.");

    strip.showsTabsInSidebar = NO;
    strip.frame = NSMakeRect(0, 290, 330, 52);
    [strip updateLayoutWithUtilityTabs:@[settings] selectedTab:thirdPin];
    Expect(!AllTabsButtonInStrip(strip).hidden && !scroller.hasHorizontalScroller && TabIsVisible(thirdPin, scroller) &&
           [strip allTabsMenu].numberOfItems == (NSInteger)document.subviews.count,
           @"The top overflow menu and keyboard selection can reach all tabs even when the pins exceed the viewport.");

    [window close];
    puts("PASS pinned tab strip layout");
}

static void TestAllTabsFolderNames(void) {
    NPTabStrip *strip = [[NPTabStrip alloc] initWithNewTabButton:[NSButton buttonWithTitle:@"+" target:nil action:NULL]];
    strip.frame = NSMakeRect(0, 0, 330, 52);
    NSView *document = strip.tabDocument;
    strip.filePathForTab = ^NSString *(NSView *tab) { return tab.identifier; };
    NSView *(^addFile)(NSString *) = ^NSView *(NSString *path) {
        NSView *tab = AddTestTab(document, path.lastPathComponent);
        tab.identifier = path;
        return tab;
    };
    NSArray<NSString *> *(^menuTitles)(void) = ^NSArray<NSString *> * {
        return [[strip allTabsMenu].itemArray valueForKey:@"title"];
    };

    NSView *work = addFile(@"/Users/me/Work/plan.txt");
    NSView *draft = AddTestTab(document, @"plan.txt");
    addFile(@"/Users/me/Work/budget.txt");
    NSView *home = addFile(@"/Users/me/Home/plan.txt");
    NSView *settings = AddTestTab(document, @"Settings");
    [strip updateLayoutWithUtilityTabs:@[settings] selectedTab:home];
    NSArray<NSString *> *expected = @[@"plan.txt — Work", @"plan.txt", @"budget.txt", @"plan.txt — Home", @"Settings"];
    Expect([menuTitles() isEqualToArray:expected],
           @"Only saved files with matching names show their folder, and the menu keeps the tab order.");
    Expect([work.accessibilityLabel isEqualToString:@"plan.txt"] && [home.accessibilityLabel isEqualToString:@"plan.txt"],
           @"Folder names in the menu leave the tab titles alone.");

    __block NSView *selected = nil;
    strip.selectTab = ^(NSView *tab) { selected = tab; };
    NSMenu *menu = [strip allTabsMenu];
    Expect([menu itemAtIndex:3].state == NSControlStateValueOn && [menu itemAtIndex:0].state == NSControlStateValueOff,
           @"The checkmark stays on the active file.");
    [menu performActionForItemAtIndex:0];
    Expect(selected == work, @"Choosing a file with a folder name opens its own tab.");
    [menu performActionForItemAtIndex:3];
    Expect(selected == home, @"The other matching file opens separately.");

    [home removeFromSuperview];
    Expect([menuTitles().firstObject isEqualToString:@"plan.txt"], @"The folder name goes away once the duplicate closes.");

    [work removeFromSuperview];
    [draft removeFromSuperview];
    addFile(@"/Users/me/Work/May/plan.txt");
    addFile(@"/Users/me/Home/May/plan.txt");
    addFile(@"/Users/me/Archive/plan.txt");
    addFile(@"/plan.txt");
    expected = @[@"budget.txt", @"Settings", @"plan.txt — Work/May", @"plan.txt — Home/May", @"plan.txt — Archive", @"plan.txt — /"];
    Expect([menuTitles() isEqualToArray:expected],
           @"Files in folders with the same name show just enough of the path to tell them apart.");
    puts("PASS All Tabs folder names");
}

static void SendTabPointerSequence(NSWindow *window, NSPoint start, NSPoint end, NSTimeInterval hold) {
    NSTimeInterval pressed = NSProcessInfo.processInfo.systemUptime;
    NSEventType types[] = { NSEventTypeLeftMouseDown, NSEventTypeLeftMouseDragged, NSEventTypeLeftMouseUp };
    for (NSUInteger i = 0; i < 3; i++) {
        NSEvent *event = [NSEvent mouseEventWithType:types[i] location:i == 0 ? start : end modifierFlags:0
                                          timestamp:i == 0 ? pressed : pressed + hold + (i - 1) * 0.02
                                       windowNumber:window.windowNumber context:nil eventNumber:1 clickCount:1 pressure:1];
        [NSApp postEvent:event atStart:NO];
    }
    // Use a marker to drain the sequence even if the first event takes longer on CI.
    const short endOfSequence = 130;
    [NSApp postEvent:[NSEvent otherEventWithType:NSEventTypeApplicationDefined location:NSZeroPoint
                                  modifierFlags:0 timestamp:pressed + hold + 0.03 windowNumber:window.windowNumber
                                        context:nil subtype:endOfSequence data1:0 data2:0] atStart:NO];
    NSDate *deadline = [NSDate dateWithTimeIntervalSinceNow:3];
    for (;;) {
        NSEvent *event = [NSApp nextEventMatchingMask:NSEventMaskAny untilDate:deadline inMode:NSDefaultRunLoopMode dequeue:YES];
        if (!event) Expect(NO, @"The queued pointer sequence was delivered to the test window.");
        if (event.type == NSEventTypeApplicationDefined && event.subtype == endOfSequence) break;
        if (event.windowNumber == window.windowNumber &&
            (event.type == NSEventTypeLeftMouseDown || event.type == NSEventTypeLeftMouseDragged ||
             event.type == NSEventTypeLeftMouseUp)) {
            [window sendEvent:event];
        } else {
            [NSApp sendEvent:event];
        }
    }
}

static void SendSidebarWindowDrag(NSWindow *window, NSView *view, NSPoint start, NSPoint end) {
    NSEventType types[] = { NSEventTypeLeftMouseDown, NSEventTypeLeftMouseDragged, NSEventTypeLeftMouseUp };
    SEL responses[] = { @selector(mouseDown:), @selector(mouseDragged:), @selector(mouseUp:) };
    for (NSUInteger index = 0; index < 3; index++) {
        NSEvent *event = [NSEvent mouseEventWithType:types[index] location:index ? end : start modifierFlags:0
            timestamp:NSProcessInfo.processInfo.systemUptime windowNumber:window.windowNumber context:nil
            eventNumber:1 clickCount:1 pressure:1];
        [view tryToPerform:responses[index] with:event];
    }
}

static NSTrackingArea *ResizeCursorTrackingArea(NSView *view) {
    [view updateTrackingAreas];
    NSTrackingAreaOptions options = NSTrackingMouseMoved | NSTrackingCursorUpdate;
    for (NSTrackingArea *area in view.trackingAreas) {
        if (area.owner == view && (area.options & options) == options) return area;
    }
    for (NSView *subview in view.subviews) {
        NSTrackingArea *area = ResizeCursorTrackingArea(subview);
        if (area) return area;
    }
    return nil;
}

static void TestSidebarWindowDragging(void) {
    TabWindowDragTestWindow *window = [[TabWindowDragTestWindow alloc] initWithContentRect:NSMakeRect(0, 0, 680, 280)
        styleMask:NSWindowStyleMaskTitled | NSWindowStyleMaskResizable | NSWindowStyleMaskFullSizeContentView
        backing:NSBackingStoreBuffered defer:NO];
    window.releasedWhenClosed = NO;
    window.movableByWindowBackground = NO;
    window.titlebarAppearsTransparent = YES;
    window.testKeyWindow = YES;
    window.alphaValue = 0;
    [window orderBack:nil];

    NSButton *add = [NSButton buttonWithTitle:@"+" target:nil action:NULL];
    NPTabStrip *strip = [[NPTabStrip alloc] initWithNewTabButton:add];
    strip.showsTabsInSidebar = YES;
    strip.showsNoteSearch = YES;
    strip.frame = NSMakeRect(0, 0, 232, NSHeight(window.contentView.bounds));
    [window.contentView addSubview:strip];
    NSView *document = strip.tabDocument;
    NSView *first = AddTestTab(document, @"First");
    NSView *second = AddTestTab(document, @"Second");
    [strip updateLayoutWithUtilityTabs:@[] selectedTab:first];

    NSPoint blank = [strip convertPoint:NSMakePoint(36, 20) toView:nil];
    NSView *blankHit = [window.contentView hitTest:[window.contentView.superview convertPoint:blank fromView:nil]];
    Expect(blankHit == strip, @"The fixture has empty space in the sidebar.");
    window.testPointer = blank;
    SendSidebarWindowDrag(window, blankHit, blank, NSMakePoint(blank.x + 2, blank.y));
    Expect(!window.windowDragPress, @"An empty sidebar click stays below the window drag threshold.");
    SendSidebarWindowDrag(window, blankHit, blank, NSMakePoint(blank.x + 16, blank.y - 6));
    Expect(window.windowDragPress.type == NSEventTypeLeftMouseDown &&
           NSEqualPoints(window.windowDragPress.locationInWindow, blank),
           @"Dragging empty sidebar space hands the original press to the native window drag.");

    window.windowDragPress = nil;
    NSPoint gap = [document convertPoint:NSMakePoint(NSMidX(first.frame),
        (NSMinY(first.frame) + NSMaxY(second.frame)) / 2) toView:nil];
    window.testPointer = gap;
    NSView *gapHit = [window.contentView hitTest:[window.contentView.superview convertPoint:gap fromView:nil]];
    Expect(gapHit && gapHit != strip && [gapHit isDescendantOf:strip] &&
           ![gapHit isDescendantOf:first] && ![gapHit isDescendantOf:second],
           @"The drag starts on bare scroll-document space between the tabs.");
    SendSidebarWindowDrag(window, gapHit, gap, NSMakePoint(gap.x + 16, gap.y));
    Expect(window.windowDragPress && NSEqualPoints(window.windowDragPress.locationInWindow, gap),
           @"An empty part of the scrolling document also starts a window drag.");

    window.windowDragPress = nil;
    NSArray<NSView *> *protectedViews = @[first, add, strip.searchButton];
    for (NSView *view in protectedViews) {
        NSPoint center = TabCenterInWindow(view);
        window.testPointer = center;
        SendSidebarWindowDrag(window, strip, center, NSMakePoint(center.x + 16, center.y));
    }
    Expect(!window.windowDragPress, @"Dragging tabs or the sidebar controls does not move the window.");

    NPSearchSidebarGrip *grip = [[NPSearchSidebarGrip alloc]
        initWithFrame:NSMakeRect(NSMaxX(strip.frame) - 12, 0, 12, NSHeight(strip.frame))];
    [window.contentView addSubview:grip positioned:NSWindowAbove relativeTo:strip];
    [grip layoutSubtreeIfNeeded];
    NSPoint resizePoint = [grip convertPoint:NSMakePoint(NSMidX(grip.bounds), 20) toView:nil];
    window.testPointer = resizePoint;
    SendSidebarWindowDrag(window, strip, resizePoint, NSMakePoint(resizePoint.x + 16, resizePoint.y));
    Expect(!window.windowDragPress, @"An overlapping resize grip keeps its own hit region.");

    NSCursor *cursorBeforeResize = NSCursor.currentCursor;
    NSTrackingArea *resizeArea = ResizeCursorTrackingArea(grip);
    NSView *resizeTracker = resizeArea.owner;
    Expect(resizeTracker != nil, @"The real divider registers a cursor tracker.");
    NSEvent *overGrip = [NSEvent mouseEventWithType:NSEventTypeMouseMoved location:resizePoint modifierFlags:0
        timestamp:0 windowNumber:window.windowNumber context:nil eventNumber:1 clickCount:0 pressure:0];
    [resizeTracker mouseMoved:overGrip];
    [strip mouseMoved:overGrip];
    Expect(NSCursor.currentCursor == NSCursor.resizeLeftRightCursor, @"The sidebar leaves the grip's resize cursor in place.");

    NSPoint besideGrip = [strip convertPoint:NSMakePoint(NSMaxX(strip.bounds) - 13, 20) toView:nil];
    NSPoint besideHit = [window.contentView.superview convertPoint:besideGrip fromView:nil];
    Expect([window.contentView hitTest:besideHit] == strip, @"One point past the grip is empty sidebar space.");
    NSRect tracked = [resizeTracker convertRect:resizeArea.rect toView:nil];
    Expect(NSPointInRect(resizePoint, tracked) && !NSPointInRect(besideGrip, tracked),
           @"The resize tracker covers the divider and stops at its edge.");
    NSEvent *overSidebar = [NSEvent mouseEventWithType:NSEventTypeMouseMoved location:besideGrip modifierFlags:0
        timestamp:0 windowNumber:window.windowNumber context:nil eventNumber:2 clickCount:0 pressure:0];
    [strip mouseMoved:overSidebar];
    Expect(NSCursor.currentCursor == NSCursor.arrowCursor, @"Moving past the resize grip into empty sidebar space restores the arrow.");
    [resizeTracker cursorUpdate:overSidebar];
    [resizeTracker mouseMoved:overSidebar];
    Expect(NSCursor.currentCursor == NSCursor.arrowCursor, @"A late divider event outside the grip leaves the arrow in place.");
    [cursorBeforeResize set];
    [grip removeFromSuperview];

    NSScrollView *scroller = document.enclosingScrollView;
    scroller.scrollerStyle = NSScrollerStyleLegacy;
    for (NSUInteger index = 0; index < 14; index++) AddTestTab(document, @"Another tab");
    [strip updateLayoutWithUtilityTabs:@[] selectedTab:first];
    NSScroller *scrollbar = scroller.verticalScroller;
    NSPoint scrollPoint = TabCenterInWindow(scrollbar);
    NSView *scrollHit = [window.contentView hitTest:[window.contentView.superview convertPoint:scrollPoint fromView:nil]];
    Expect(scrollbar && !scrollbar.isHiddenOrHasHiddenAncestor && [scrollHit isDescendantOf:scrollbar],
           @"The fixture places a native scrollbar beside the overflowing tabs.");
    window.testPointer = scrollPoint;
    SendSidebarWindowDrag(window, strip, scrollPoint, NSMakePoint(scrollPoint.x, scrollPoint.y - 18));
    Expect(!window.windowDragPress, @"Window dragging leaves the scrollbar's track and thumb alone.");

    window.testPointer = blank;
    strip.animatesPeek = YES;
    SendSidebarWindowDrag(window, strip, blank, NSMakePoint(blank.x + 16, blank.y));
    Expect(!window.windowDragPress, @"Sidebar chrome in motion does not capture a window drag.");
    strip.animatesPeek = NO;

    window.simulatesFullScreen = YES;
    SendSidebarWindowDrag(window, strip, blank, NSMakePoint(blank.x + 16, blank.y));
    Expect(!window.windowDragPress, @"Blank sidebar space does not start a native drag in full screen.");
    window.simulatesFullScreen = NO;
    window.movable = NO;
    SendSidebarWindowDrag(window, strip, blank, NSMakePoint(blank.x + 16, blank.y));
    Expect(!window.windowDragPress, @"An immovable window is not moved by a sidebar drag.");
    [window close];
    puts("PASS sidebar window dragging");
}

static void TestCompactTabCloseTarget(void) {
    NSRect tab = NSMakeRect(0, 0, 36, 28);
    NSPoint center = NSMakePoint(NSMidX(tab), NSMidY(tab));
    NSRect close = NPTabCloseButtonRect(tab, NO, YES);
    Expect(NSWidth(close) == 16 && NSMaxX(close) == NSMaxX(tab) && !NSPointInRect(center, close),
           @"A narrow top tab leaves its center available for selecting and dragging while the trailing edge closes it.");
    NSRect pinClose = NPTabCloseButtonRect(tab, YES, YES);
    Expect(NSMinX(pinClose) == NSMinX(tab) && !NSPointInRect(center, pinClose),
           @"A compact pinned tab keeps a separate center and leading-edge close target.");
}

static void TestTopTabWindowDragGuard(void) {
    TabHoverTestWindow *window = [[TabHoverTestWindow alloc] initWithContentRect:NSMakeRect(0, 0, 680, 240)
        styleMask:NSWindowStyleMaskTitled | NSWindowStyleMaskFullSizeContentView
        backing:NSBackingStoreBuffered defer:NO];
    window.releasedWhenClosed = NO;
    window.titlebarAppearsTransparent = YES;
    window.testPointer = NSMakePoint(-1, -1);
    [window orderFront:nil];

    NPTabStrip *strip = [[NPTabStrip alloc] initWithNewTabButton:[NSButton buttonWithTitle:@"+" target:nil action:NULL]];
    strip.leadingReservedWidth = 100;
    strip.frame = NSMakeRect(0, NSHeight(window.contentView.bounds) - 52, 680, 52);
    [window.contentView addSubview:strip];
    NSView *tab = AddTestTab(strip.tabDocument, @"First");
    [strip updateLayoutWithUtilityTabs:@[] selectedTab:tab];
    window.testPointer = TabCenterInWindow(tab);
    [strip updateTrackingAreas];
    Expect(!window.isMovable, @"A tab in an inactive window disarms native dragging before the press.");

    strip.showsNoteSearch = YES;
    window.testPointer = TabCenterInWindow(strip.searchButton);
    [strip updateTrackingAreas];
    Expect(!window.isMovable, @"A top-bar button also takes its own press.");

    window.testPointer = [strip convertPoint:NSMakePoint(500, 26) toView:nil];
    [strip updateTrackingAreas];
    Expect(window.isMovable, @"Empty title-bar space can still move the window.");

    window.testPointer = TabCenterInWindow(tab);
    [strip updateTrackingAreas];
    [strip mouseExited:[NSEvent enterExitEventWithType:NSEventTypeMouseExited location:NSMakePoint(-1, -1)
        modifierFlags:0 timestamp:0 windowNumber:window.windowNumber context:nil eventNumber:1 trackingNumber:0 userData:NULL]];
    Expect(window.isMovable, @"Leaving the title-bar controls restores window dragging.");

    [strip updateTrackingAreas];
    [strip removeFromSuperview];
    Expect(window.isMovable, @"Removing the tab strip restores window dragging.");

    window.movable = NO;
    [window.contentView addSubview:strip];
    [strip updateTrackingAreas];
    [strip removeFromSuperview];
    Expect(!window.isMovable, @"The tab strip does not change a window that was already immovable.");
    [window close];
    puts("PASS native title-bar drag guard");
}

static void TestTabClickAndDrag(BOOL vertical) {
    NSWindowStyleMask windowStyle = NSWindowStyleMaskTitled;
    if (!vertical) windowStyle |= NSWindowStyleMaskFullSizeContentView;
    TabHoverTestWindow *window = [[TabHoverTestWindow alloc] initWithContentRect:NSMakeRect(0, 0, 540, 140)
        styleMask:windowStyle backing:NSBackingStoreBuffered defer:NO];
    window.titlebarAppearsTransparent = !vertical;
    window.releasedWhenClosed = NO;
    window.testKeyWindow = YES;
    window.testPointer = NSMakePoint(-1, -1);
    [window makeKeyAndOrderFront:nil];
    NSButton *add = [NSButton buttonWithTitle:@"+" target:nil action:NULL];
    MotionTestTabStrip *strip = [[MotionTestTabStrip alloc] initWithNewTabButton:add];
    strip.reducedMotion = YES;
    strip.showsTabsInSidebar = vertical;
    strip.leadingReservedWidth = 100;
    strip.frame = vertical ? NSMakeRect(0, 0, 176, 140) :
        NSMakeRect(0, NSHeight(window.contentView.bounds) - 52, 540, 52);
    [window.contentView addSubview:strip];
    NSView *first = AddTestTab(strip.tabDocument, @"First");
    NSView *second = AddTestTab(strip.tabDocument, @"Second");
    NSArray *original = @[first, second];
    [strip updateLayoutWithUtilityTabs:@[] selectedTab:second];
    NSButton *button = [NSButton buttonWithTitle:@"First" target:strip action:@selector(recordTabClick:)];
    button.frame = first.bounds;
    [first addSubview:button];
    [strip enableDraggingForTabButton:button];
    __block NSUInteger reorders = 0;
    strip.reorderTab = ^BOOL(NSView *tab, NSUInteger index) {
        reorders++;
        return tab == first && index == 2;
    };

    NSPoint start = TabCenterInWindow(first);
    window.testPointer = start;
    [strip updateTrackingAreas];
    if (!vertical) Expect(!window.isMovable, @"Top-tab gestures run with native window dragging disabled.");
    NSPoint windowOrigin = window.frame.origin;
    NSPoint far = vertical ? [second convertPoint:NSMakePoint(NSMidX(second.bounds), NSMinY(second.bounds) + 4) toView:nil]
                           : [second convertPoint:NSMakePoint(NSMaxX(second.bounds) - 4, NSMidY(second.bounds)) toView:nil];
    NSPoint outside = vertical ? [strip convertPoint:NSMakePoint(NSMaxX(strip.bounds) + 12, NSMidY(strip.bounds)) toView:nil]
                               : [strip convertPoint:NSMakePoint(NSMidX(strip.bounds), NSMaxY(strip.bounds) + 12) toView:nil];
    SendTabPointerSequence(window, start, vertical ? NSMakePoint(start.x, start.y - 4) : NSMakePoint(start.x + 4, start.y), 0.03);
    Expect(strip.tabClicks == 1 && reorders == 0 && [strip.tabDocument.subviews isEqualToArray:original],
           [NSString stringWithFormat:@"A quick click with pointer movement selects once and leaves the tab order intact (%lu clicks, %lu reorders).",
                                     (unsigned long)strip.tabClicks, (unsigned long)reorders]);
    SendTabPointerSequence(window, start, vertical ? NSMakePoint(start.x + 12, start.y - 10) : NSMakePoint(start.x + 10, start.y + 12), 0.03);
    Expect(strip.tabClicks == 2 && reorders == 0, @"Movement mostly across the tab row still selects the note.");
    SendTabPointerSequence(window, start, NSMakePoint(start.x + 2, start.y), 0.6);
    Expect(strip.tabClicks == 3 && reorders == 0, @"A held press with only a small movement still selects the note.");
    SendTabPointerSequence(window, start, outside, 0.03);
    Expect(strip.tabClicks == 3 && reorders == 0 && [strip.tabDocument.subviews isEqualToArray:original],
           @"Dropping a quick drag outside the strip leaves selection and order intact.");
    SendTabPointerSequence(window, start, far, 0.03);
    Expect(strip.tabClicks == 3 && reorders == 1 && [strip.tabDocument.subviews isEqualToArray:@[second, first]],
           @"Moving along the row reorders the note once without requiring a hold or clicking it.");
    Expect(NSEqualPoints(window.frame.origin, windowOrigin), @"Reordering keeps the window at the same origin.");
    [window close];
    puts(vertical ? "PASS sidebar tab click and drag" : "PASS top tab click and drag");
}

int main(void) {
    @autoreleasepool {
        NSApplication *app = NSApplication.sharedApplication;
        [app setActivationPolicy:NSApplicationActivationPolicyProhibited];
        [app finishLaunching];

        NSWindow *window = [[NSWindow alloc] initWithContentRect:NSMakeRect(0, 0, 800, 500)
                                                     styleMask:NSWindowStyleMaskTitled
                                                       backing:NSBackingStoreBuffered defer:NO];
        window.releasedWhenClosed = NO;
        CheckboxCursorTestEditor *editor = [[CheckboxCursorTestEditor alloc] initWithFrame:window.contentView.bounds];
        (void)editor.layoutManager;
        editor.richText = YES;
        editor.editable = YES;
        editor.allowsUndo = YES;
        editor.tabUndoManager = [[NSUndoManager alloc] init];
        editor.tabUndoManager.groupsByEvent = NO;
        __attribute__((objc_precise_lifetime)) EditorDelegate *delegate = [[EditorDelegate alloc] init];
        delegate.manager = editor.tabUndoManager;
        editor.delegate = delegate;
        [editor configureTextSize:14 fontName:@""];
        [window.contentView addSubview:editor];
        [window makeFirstResponder:editor];

        TestSettingsDefaults();
        TestLineStarts();
        TestLineNumbers();
        TestTextCount();
        TestSuggestedFilename();
        TestNoteExport();
        TestNoteExportFilenames();
        TestExportMissingOriginal();
        TestNoteExportFailures();
        TestFeatureOverview();
        TestNoteSearch();
        TestNoteSearchPages();
        TestNoteSearchResults();
        TestNoteSearchPopup();
        TestKanbanSetting();
        TestAppearanceSettings();
        TestEditorTransparencyMigration();
        TestSpellCheckingLifecycle();
        TestChecklistDragSetting();
        TestTabAutoHide();
        TestTabSidebarSettings();
        TestSettingsSearch();
        TestKeyboardShortcuts();
        TestReleaseNotes();
        TestSettingsWhatsNew();
        TestNarrowAppearanceSettings();
        TestTabStripLayout();
        TestTabSidebarLayout();
        TestNoteSearchLayout();
        TestTabOrderRoundTrip();
        TestTabOrderSteps();
        TestTabCloseAccessibilityAction();
        TestTabDuplicateAccessibilityAction();
        TestTabHover();
        TestTabDragMotion();
        TestPinnedTabStripLayout();
        TestAllTabsFolderNames();
        TestCompactTabCloseTarget();
        TestTopTabWindowDragGuard();
        TestSidebarWindowDragging();
        TestTabClickAndDrag(NO);
        TestTabClickAndDrag(YES);
        TestOptionalEditorFeatures(editor);
        TestPastedURLs(editor);
        TestTimestamp(editor);
        TestEditorFontChoice(editor);
        [editor configureMarkdownEnabled:YES checkboxesEnabled:YES sortCompletedTasks:YES];
        TestHeadingEditing(editor);
        TestInlineFormatting(editor);
        TestNumberedListShortcuts(editor);
        TestListNesting(editor);
        TestCheckboxes(editor);
        TestDeleteEntireChecklist(editor);
        TestNewCheckboxSorting(editor);
        TestChecklistMoves();
        TestChecklistDragInteraction(editor);
        TestCheckboxCursors(editor);
        TestScrolledCheckboxCursor();
        TestMarkdownAndSnapshots();
        TestImportedListNumbers(editor);
        TestCopyAsMarkdown(editor);
        TestMarkdownSourcePreservedOnSave();
        TestMarkdownModeForFileNotes();
        TestMarkdownFileTaskMarkers();
        TestBlankTabReuse();
        TestSessionLocations();
        TestSessionRoundTrip();
        TestClosedDraftRetention();
        TestReopenFileAlreadyOpen();
        TestDuplicateNote();
        TestSavedFileConflicts();
        TestSaveAsOpenNote();
        TestExistingFileURL();
        TestRestoredFileRefresh();
        TestFileTextFormatRoundTrip();
        TestCustomTitles();
        TestClearedTitlePlaceholders();
        TestPinnedNotes();
        TestKanbanColumnLayout();
        TestKanbanRoundTrip();
        TestKanbanReordering();
        TestKanbanConcurrentSaves();
        printf("PASS %lu assertions\n", (unsigned long)assertionCount);
        [window close];
    }
    return EXIT_SUCCESS;
}
