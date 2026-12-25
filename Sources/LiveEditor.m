#import "LiveEditor.h"
#import "EditorTypography.h"
#import "LiveMarkdown.h"
#import "TaskListEditing.h"
#import "WindowCursor.h"

static NSRange ParagraphAt(NSString *text, NSUInteger position) {
    position = MIN(position, text.length);
    if (position == text.length && (!position || [NSCharacterSet.newlineCharacterSet characterIsMember:[text characterAtIndex:position - 1]])) {
        return NSMakeRange(position, 0);
    }
    return [text paragraphRangeForRange:NSMakeRange(position, 0)];
}

static BOOL IsHeading(NPBlockStyle style) {
    return style >= NPBlockHeading1 && style <= NPBlockHeading6;
}

static BOOL IsTask(NPBlockStyle style) {
    return style == NPBlockTaskUnchecked || style == NPBlockTaskChecked;
}

static BOOL IsList(NPBlockStyle style) {
    return style == NPBlockBullet || style == NPBlockNumbered || IsTask(style);
}

static const CGFloat TaskHandleGutter = 16;
static const NSTimeInterval TaskGapDuration = 0.12;
static const NSTimeInterval TaskSettleDuration = 0.20;

typedef struct {
    NSRect band;
    CGFloat offset;
} NPTaskMotionSlice;

static CGFloat TaskEaseOut(NSTimeInterval start, NSTimeInterval duration) {
    if (!start) return 1;
    CGFloat time = MIN(1, (NSProcessInfo.processInfo.systemUptime - start) / duration);
    CGFloat remaining = 1 - time;
    return 1 - remaining * remaining * remaining;
}

// Gap slices always touch the dragged band. Their overlap consumes one end of each slice.
static NSRect TaskBandWithoutOverlap(NSRect band, NSRect overlap) {
    if (NSIsEmptyRect(overlap)) return band;
    if (NSMinY(overlap) == NSMinY(band)) {
        return NSMakeRect(NSMinX(band), NSMaxY(overlap), NSWidth(band), NSMaxY(band) - NSMaxY(overlap));
    }
    return NSMakeRect(NSMinX(band), NSMinY(band), NSWidth(band), NSMinY(overlap) - NSMinY(band));
}

static NSRect TaskHandleRect(NSRect box) {
    return NSMakeRect(NSMinX(box) - TaskHandleGutter, NSMinY(box), 13, NSHeight(box));
}

static NSRect TaskBoxRect(NSRect line, NSPoint origin, CGFloat size) {
    return NSMakeRect(origin.x + 4, origin.y + NSMidY(line) - size / 2, size, size);
}

static NSURL *WebURL(NSString *text) {
    if (!text.length ||
        [text rangeOfCharacterFromSet:NSCharacterSet.whitespaceAndNewlineCharacterSet].location != NSNotFound ||
        [text rangeOfCharacterFromSet:NSCharacterSet.controlCharacterSet].location != NSNotFound) return nil;
    NSURLComponents *components = [NSURLComponents componentsWithString:text];
    NSString *scheme = components.scheme.lowercaseString;
    if (([scheme isEqualToString:@"http"] || [scheme isEqualToString:@"https"]) && components.host.length) {
        return components.URL;
    }
    return nil;
}

static void SetLinkPresentation(NSMutableDictionary *attributes, NSURL *url) {
    attributes[NSLinkAttributeName] = url;
    attributes[NSForegroundColorAttributeName] = NSColor.linkColor;
    attributes[NSUnderlineStyleAttributeName] = @(NSUnderlineStyleSingle);
}

static void RemoveSpellingToggles(NSMenu *menu) {
    for (NSMenuItem *item in menu.itemArray) {
        if (item.action == @selector(toggleContinuousSpellChecking:) ||
            item.action == @selector(toggleAutomaticSpellingCorrection:)) {
            [menu removeItem:item];
        } else if (item.submenu) {
            RemoveSpellingToggles(item.submenu);
        }
    }
}

static void SetBlock(NSMutableAttributedString *text, NPBlockStyle style) {
    NSRange range = NSMakeRange(0, text.length);
    if (style != NPBlockCode) [text removeAttribute:NPCodeInfoAttribute range:range];
    if (style != NPBlockNumbered) [text removeAttribute:NPListMarkerAttribute range:range];
    if (!IsList(style)) [text removeAttribute:NPListLevelAttribute range:range];
    if (style == NPBlockBody) [text removeAttribute:NPBlockStyleAttribute range:range];
    else [text addAttribute:NPBlockStyleAttribute value:@(style) range:range];
}

static void SetListLevel(NSMutableAttributedString *text, NSUInteger level) {
    NSRange range = NSMakeRange(0, text.length);
    if (level) [text addAttribute:NPListLevelAttribute value:@(MIN(level, NPMaxListLevel)) range:range];
    else [text removeAttribute:NPListLevelAttribute range:range];
}

static void CopyListMarker(NSAttributedString *source, NSUInteger position,
                           NSMutableAttributedString *target, NSRange range) {
    NSString *marker = NPListMarkerAt(source, position);
    if (marker) [target addAttribute:NPListMarkerAttribute value:marker range:range];
}

@interface NPLiveEditor ()
@property (nonatomic, readwrite) BOOL markdownEnabled;
@property (nonatomic, readwrite) BOOL checkboxesEnabled;
@property (nonatomic) BOOL clickablePastedURLs;
@property (nonatomic) BOOL checklistReorderingEnabled;
@property (nonatomic, strong) NSNumber *draggedTaskLocation;
@property (nonatomic) NSUInteger taskDropParagraph;
@property (nonatomic) BOOL taskDropAfter;
@property (nonatomic) NSRect taskDropIndicator;
@property (nonatomic) CGFloat taskDragStart;
@property (nonatomic) NSRect taskDragBand;
@property (nonatomic) CGFloat taskDragOffset;
@property (nonatomic) NSRect taskGapBand;
@property (nonatomic) NSRect previousTaskGapBand;
@property (nonatomic) NSTimeInterval taskGapStarted;
@property (nonatomic) NSRect taskMotionBand;
@property (nonatomic) CGFloat taskMotionOffset;
@property (nonatomic) NSRect taskMotionNeighborBand;
@property (nonatomic) CGFloat taskMotionNeighborOffset;
@property (nonatomic) NSTimeInterval taskMotionStarted;
@property (nonatomic, strong) NSTimer *taskAnimationTimer;
@property (nonatomic) BOOL sortCompletedTasks;
@property (nonatomic) NPBlockStyle trailingBlock;
@property (nonatomic) NSUInteger trailingListLevel;
@property (nonatomic) CGFloat listMarkerWidth;
@property (nonatomic) CGFloat editorTextSize;
@property (nonatomic, copy) NSString *preferredFontName;
@property (nonatomic) NPInlineStyle pairedTypingStyle;
@property (nonatomic) NSUInteger pairedTypingCaret;
@property (nonatomic) BOOL insertingPairedText;
@property (nonatomic) BOOL showingTaskControlCursor;
@end

@implementation NPLiveEditor

@synthesize tabUndoManager = _tabUndoManager;

- (void)setTabUndoManager:(NSUndoManager *)manager {
    NSNotificationCenter *center = NSNotificationCenter.defaultCenter;
    if (_tabUndoManager) {
        [center removeObserver:self name:NSUndoManagerDidUndoChangeNotification object:_tabUndoManager];
        [center removeObserver:self name:NSUndoManagerDidRedoChangeNotification object:_tabUndoManager];
    }
    _tabUndoManager = manager;
    if (manager) {
        [center addObserver:self selector:@selector(restyleAfterUndo:) name:NSUndoManagerDidUndoChangeNotification object:manager];
        [center addObserver:self selector:@selector(restyleAfterUndo:) name:NSUndoManagerDidRedoChangeNotification object:manager];
    }
}

- (CGFloat)effectiveTextSize {
    return NPConstrainEditorTextSize(self.editorTextSize);
}

- (void)configureTextSize:(CGFloat)size fontName:(NSString *)fontName {
    CGFloat newSize = NPConstrainEditorTextSize(size);
    if (self.editorTextSize == newSize && (self.preferredFontName == fontName || [self.preferredFontName isEqualToString:fontName])) return;
    self.editorTextSize = newSize;
    self.preferredFontName = fontName;
    [self restyleDocument];
}

- (void)configureMarkdownEnabled:(BOOL)markdownEnabled checkboxesEnabled:(BOOL)checkboxesEnabled
               sortCompletedTasks:(BOOL)sortCompletedTasks {
    BOOL sortsTasks = checkboxesEnabled && sortCompletedTasks;
    if (self.markdownEnabled == markdownEnabled && self.checkboxesEnabled == checkboxesEnabled &&
        self.sortCompletedTasks == sortsTasks) return;
    BOOL presentationChanged = self.markdownEnabled != markdownEnabled || self.checkboxesEnabled != checkboxesEnabled;
    self.markdownEnabled = markdownEnabled;
    self.checkboxesEnabled = checkboxesEnabled;
    self.sortCompletedTasks = sortsTasks;
    if (!checkboxesEnabled) [self clearTaskDrag];
    if (presentationChanged) {
        self.pairedTypingStyle = 0;
        [self restyleDocument];
        if (!self.checkboxesEnabled) [self.window invalidateCursorRectsForView:self];
    }
}

- (NPBlockStyle)enabledBlockStyle:(NPBlockStyle)style {
    if (IsTask(style)) return self.checkboxesEnabled ? style : NPBlockBody;
    return self.markdownEnabled ? style : NPBlockBody;
}

- (void)configureClickablePastedURLs:(BOOL)enabled {
    if (self.clickablePastedURLs == enabled) return;
    self.clickablePastedURLs = enabled;
    [self restyleDocument];
}

- (void)configureSpellChecking:(BOOL)enabled {
    self.automaticSpellingCorrectionEnabled = NO;
    if (self.continuousSpellCheckingEnabled == enabled) return;
    self.continuousSpellCheckingEnabled = enabled;
    if (enabled) {
        [self checkOpenNoteSpelling];
    } else if (self.string.length) {
        [self.layoutManager removeTemporaryAttribute:NSSpellingStateAttributeName
                                   forCharacterRange:NSMakeRange(0, self.string.length)];
    }
}

- (void)checkOpenNoteSpelling {
    if (!self.window || !self.continuousSpellCheckingEnabled || !self.string.length) return;
    // Explicitly check the loaded text. Native continuous checking handles subsequent edits.
    [self checkTextInRange:NSMakeRange(0, self.string.length) types:NSTextCheckingTypeSpelling options:@{}];
}

- (void)setSpellingState:(NSInteger)value range:(NSRange)range {
    // A result already in flight can arrive after Settings turns continuous checking off.
    if (!self.continuousSpellCheckingEnabled) value &= ~NSSpellingStateSpellingFlag;
    [super setSpellingState:value range:range];
}

- (void)configureChecklistReordering:(BOOL)enabled {
    enabled = enabled && self.checkboxesEnabled;
    if (self.checklistReorderingEnabled == enabled) return;
    self.checklistReorderingEnabled = enabled;
    if (!enabled) [self clearTaskDrag];
    [self restyleDocument];
}

- (void)restyleAfterUndo:(NSNotification *)notification {
    [self restyleDocument];
}

- (void)restyleDocument {
    NSTextStorage *storage = self.textStorage;
    NSAttributedString *styled = [self styledText:storage];
    [storage beginEditing];
    [styled enumerateAttributesInRange:NSMakeRange(0, styled.length) options:0 usingBlock:^(NSDictionary *attributes, NSRange range, BOOL *stop) {
        NSRange currentRange;
        NSDictionary *current = [storage attributesAtIndex:range.location longestEffectiveRange:&currentRange inRange:range];
        // Reapplying identical formatting invalidates otherwise unchanged text layout.
        if (NSEqualRanges(currentRange, range) && [current isEqualToDictionary:attributes]) return;
        [storage setAttributes:attributes range:range];
    }];
    [storage endEditing];
    [self refreshTypingAttributes];
    [self setNeedsDisplay:YES];
    if (self.checkboxesEnabled) [self.window invalidateCursorRectsForView:self];
}

- (CGFloat)listMarkerGap {
    return [self effectiveTextSize] * 0.5;
}

- (CGFloat)listTextIndentAtLevel:(NSUInteger)level block:(NPBlockStyle)block {
    CGFloat depth = MIN(level, NPMaxListLevel) * [self effectiveTextSize] * 2;
    CGFloat grip = self.checklistReorderingEnabled && IsTask(block) ? TaskHandleGutter : 0;
    return 4 + depth + grip + self.listMarkerWidth + [self listMarkerGap];
}

- (CGFloat)markerWidthForDocument:(NSAttributedString *)document {
    __block NSUInteger upperBound = 0;
    if (self.markdownEnabled) {
        // Only numbered paragraphs can change the width. Plain text can span thousands of lines in a single run.
        NSString *text = document.string;
        [document enumerateAttribute:NPBlockStyleAttribute inRange:NSMakeRange(0, document.length) options:0
                          usingBlock:^(NSNumber *style, NSRange range, BOOL *stop) {
            if (style.unsignedIntegerValue != NPBlockNumbered) return;
            NSUInteger paragraphEnd = NSMaxRange(range);
            NSRange first = ParagraphAt(text, range.location);
            NSUInteger position = first.location == range.location ? range.location : NSMaxRange(first);
            while (position < paragraphEnd) {
                upperBound = MAX(upperBound + 1, (NSUInteger)NPListMarkerAt(document, position).integerValue);
                position = NSMaxRange(ParagraphAt(text, position));
            }
        }];
    }
    NSFont *font = NPEditorFont(NPBlockBody, 0, [self effectiveTextSize], self.preferredFontName);
    if ([self enabledBlockStyle:self.trailingBlock] == NPBlockNumbered) upperBound++;
    NSDictionary *attributes = @{NSFontAttributeName:font};
    CGFloat digitWidth = 0;
    for (NSUInteger digit = 0; digit <= 9; digit++) {
        NSString *symbol = [NSString stringWithFormat:@"%lu", (unsigned long)digit];
        digitWidth = MAX(digitWidth, [symbol sizeWithAttributes:attributes].width);
    }
    NSUInteger digits = 1;
    while (upperBound >= 10) {
        upperBound /= 10;
        digits++;
    }
    CGFloat numberWidth = digitWidth * digits + [@"." sizeWithAttributes:attributes].width;
    return MAX([self checkboxSize], numberWidth);
}

- (NSDictionary<NSAttributedStringKey, id> *)textAttributesForBlock:(NPBlockStyle)block
                                                     inlineStyle:(NPInlineStyle)inlineStyle link:(NSString *)link
                                                        codeInfo:(NSString *)codeInfo {
    NPBlockStyle enabledBlock = [self enabledBlockStyle:block];
    NPInlineStyle enabledInline = self.markdownEnabled ? inlineStyle : 0;
    NSMutableParagraphStyle *paragraph = [[NSMutableParagraphStyle alloc] init];
    if (IsHeading(enabledBlock)) {
        paragraph.paragraphSpacing = enabledBlock <= NPBlockHeading2 ? 6 : 4;
    }
    if (IsList(enabledBlock)) {
        paragraph.headIndent = [self listTextIndentAtLevel:0 block:enabledBlock];
        paragraph.firstLineHeadIndent = paragraph.headIndent;
    }
    if (enabledBlock == NPBlockQuote || enabledBlock == NPBlockCode) {
        paragraph.headIndent = MAX(14, [self effectiveTextSize] * 1.1);
        paragraph.firstLineHeadIndent = paragraph.headIndent;
    }
    NSMutableDictionary<NSAttributedStringKey, id> *attributes = [@{
        NSFontAttributeName: NPEditorFont(enabledBlock, enabledInline, [self effectiveTextSize], self.preferredFontName),
        NSForegroundColorAttributeName: NSColor.textColor,
        NSParagraphStyleAttributeName: paragraph,
    } mutableCopy];
    if (block != NPBlockBody) attributes[NPBlockStyleAttribute] = @(block);
    if (inlineStyle) attributes[NPInlineStyleAttribute] = @(inlineStyle);
    if ((enabledInline & NPInlineStrike) || enabledBlock == NPBlockTaskChecked) attributes[NSStrikethroughStyleAttributeName] = @(NSUnderlineStyleSingle);
    if (block == NPBlockCode && codeInfo.length) attributes[NPCodeInfoAttribute] = codeInfo;
    if (enabledBlock == NPBlockCode || (enabledInline & NPInlineCode)) {
        attributes[NSBackgroundColorAttributeName] = [NSColor.textColor colorWithAlphaComponent:0.07];
    }
    if (link.length) attributes[NPLinkDestinationAttribute] = link;
    if (self.markdownEnabled && link.length) {
        NSURL *url = [NSURL URLWithString:link];
        NSString *scheme = url.scheme.lowercaseString;
        BOOL web = [scheme isEqualToString:@"https"] || [scheme isEqualToString:@"http"];
        SetLinkPresentation(attributes, (web && url.host.length) || [scheme isEqualToString:@"mailto"] ? url : nil);
    }
    return attributes;
}

- (NSAttributedString *)styledText:(NSAttributedString *)semantic {
    self.listMarkerWidth = [self markerWidthForDocument:semantic];
    NSMutableAttributedString *result = [[NSMutableAttributedString alloc] initWithString:semantic.string];
    [semantic enumerateAttributesInRange:NSMakeRange(0, semantic.length) options:0
                           usingBlock:^(NSDictionary<NSAttributedStringKey, id> *attrs, NSRange range, BOOL *stop) {
        NPBlockStyle block = [attrs[NPBlockStyleAttribute] unsignedIntegerValue];
        NSMutableDictionary *presentation = [[self textAttributesForBlock:block
                                                       inlineStyle:[attrs[NPInlineStyleAttribute] unsignedIntegerValue]
                                                              link:attrs[NPLinkDestinationAttribute]
                                                          codeInfo:attrs[NPCodeInfoAttribute]] mutableCopy];
        NSString *pastedLink = attrs[NPPastedLinkDestinationAttribute];
        if (pastedLink.length) {
            presentation[NPPastedLinkDestinationAttribute] = pastedLink;
            NSURL *url = self.clickablePastedURLs ? WebURL(pastedLink) : nil;
            if (url) SetLinkPresentation(presentation, url);
        }
        if (IsList(block)) {
            if (attrs[NPListMarkerAttribute]) presentation[NPListMarkerAttribute] = attrs[NPListMarkerAttribute];
            NSUInteger level = NPListLevelAt(semantic, range.location);
            if (level) presentation[NPListLevelAttribute] = @(level);
            if (IsList([self enabledBlockStyle:block])) {
                NSMutableParagraphStyle *paragraph = [presentation[NSParagraphStyleAttributeName] mutableCopy];
                paragraph.firstLineHeadIndent = [self listTextIndentAtLevel:level block:block];
                paragraph.headIndent = paragraph.firstLineHeadIndent;
                presentation[NSParagraphStyleAttributeName] = paragraph;
            }
        }
        [result setAttributes:presentation range:range];
    }];
    return result;
}


- (void)loadDocument:(NSAttributedString *)document trailingBlock:(NPBlockStyle)trailingBlock listLevel:(NSUInteger)listLevel {
    self.trailingBlock = trailingBlock;
    self.trailingListLevel = IsList(trailingBlock) ? MIN(NPMaxListLevel, listLevel) : 0;
    self.pairedTypingStyle = 0;
    [self.textStorage setAttributedString:[self styledText:document]];
    [self refreshTypingAttributes];
}

- (NSDictionary *)formattingSnapshot {
    NSMutableDictionary *snapshot = [NPFormattingSnapshot(self.textStorage, self.trailingBlock) mutableCopy];
    if (self.trailingListLevel && IsList(self.trailingBlock)) snapshot[@"trailingListLevel"] = @(self.trailingListLevel);
    return snapshot;
}

- (NPBlockStyle)semanticBlockForParagraph:(NSRange)paragraph {
    if (!paragraph.length) return self.trailingBlock;
    return [[self.textStorage attribute:NPBlockStyleAttribute atIndex:paragraph.location effectiveRange:NULL] unsignedIntegerValue];
}

- (NPBlockStyle)blockForParagraph:(NSRange)paragraph {
    return [self enabledBlockStyle:[self semanticBlockForParagraph:paragraph]];
}

- (NSUInteger)listLevelForParagraph:(NSRange)paragraph {
    if (!IsList([self blockForParagraph:paragraph])) return 0;
    return paragraph.length ? NPListLevelAt(self.textStorage, paragraph.location) : self.trailingListLevel;
}

- (NSString *)codeInfoForParagraph:(NSRange)paragraph {
    if ([self semanticBlockForParagraph:paragraph] != NPBlockCode) return nil;
    if (paragraph.length) return [self.textStorage attribute:NPCodeInfoAttribute atIndex:paragraph.location effectiveRange:NULL];
    if (!paragraph.location) return nil;
    return [self.textStorage attribute:NPCodeInfoAttribute atIndex:paragraph.location - 1 effectiveRange:NULL];
}

- (void)refreshTypingAttributes {
    if (self.hasMarkedText) return;
    NSRange selection = self.selectedRange;
    if (!self.insertingPairedText && (selection.length || selection.location != self.pairedTypingCaret)) {
        self.pairedTypingStyle = 0;
    }
    NSString *text = self.string;
    NSUInteger location = MIN(selection.location, text.length);
    NSRange paragraph = ParagraphAt(text, location);
    NPInlineStyle inlineStyle = 0;
    NSString *link = nil;
    if (self.markdownEnabled && location > paragraph.location && location < NSMaxRange(paragraph)) {
        NSDictionary *before = [self.textStorage attributesAtIndex:location - 1 effectiveRange:NULL];
        NSDictionary *after = [self.textStorage attributesAtIndex:location effectiveRange:NULL];
        inlineStyle = [before[NPInlineStyleAttribute] unsignedIntegerValue] & [after[NPInlineStyleAttribute] unsignedIntegerValue];
        if ([before[NPLinkDestinationAttribute] isEqual:after[NPLinkDestinationAttribute]]) link = after[NPLinkDestinationAttribute];
    }
    NPBlockStyle block = paragraph.length ? [self semanticBlockForParagraph:paragraph] : [self blockForParagraph:paragraph];
    NSMutableDictionary *attributes = [[self textAttributesForBlock:block inlineStyle:inlineStyle | self.pairedTypingStyle link:link codeInfo:[self codeInfoForParagraph:paragraph]] mutableCopy];
    if (IsList(block)) {
        NSString *marker = NPListMarkerAt(self.textStorage, paragraph.location);
        if (marker) attributes[NPListMarkerAttribute] = marker;
        NSUInteger level = paragraph.length ? NPListLevelAt(self.textStorage, paragraph.location) : self.trailingListLevel;
        if (level) attributes[NPListLevelAttribute] = @(level);
        if (IsList([self enabledBlockStyle:block])) {
            NSMutableParagraphStyle *style = [attributes[NSParagraphStyleAttributeName] mutableCopy];
            style.firstLineHeadIndent = [self listTextIndentAtLevel:level block:block];
            style.headIndent = style.firstLineHeadIndent;
            attributes[NSParagraphStyleAttributeName] = style;
        }
    }
    self.typingAttributes = attributes;
}

- (BOOL)replaceRange:(NSRange)range withAttributedText:(NSAttributedString *)replacement
       trailingBlock:(NPBlockStyle)trailing selection:(NSRange)selection actionName:(NSString *)name {
    NSUInteger level = IsList(trailing) ? self.trailingListLevel : 0;
    return [self replaceRange:range withAttributedText:replacement trailingBlock:trailing listLevel:level selection:selection actionName:name];
}

- (BOOL)replaceRange:(NSRange)range withAttributedText:(NSAttributedString *)replacement
       trailingBlock:(NPBlockStyle)trailing listLevel:(NSUInteger)level selection:(NSRange)selection actionName:(NSString *)name {
    NSUndoManager *undo = self.tabUndoManager;
    [self breakUndoCoalescing];
    [undo disableUndoRegistration];
    BOOL allowed = [self shouldChangeTextInRange:range replacementString:replacement.string];
    [undo enableUndoRegistration];
    if (!allowed) return NO;

    NSAttributedString *previous = [self.textStorage attributedSubstringFromRange:range];
    NSRange previousSelection = self.selectedRange;
    NPBlockStyle previousTrailing = self.trailingBlock;
    NSUInteger previousLevel = self.trailingListLevel;
    NSRange insertedRange = NSMakeRange(range.location, replacement.length);
    [undo registerUndoWithTarget:self handler:^(NPLiveEditor *editor) {
        [editor replaceRange:insertedRange withAttributedText:previous
               trailingBlock:previousTrailing listLevel:previousLevel selection:previousSelection actionName:name];
    }];
    [undo setActionName:name];

    self.pairedTypingStyle = 0;
    [self.textStorage replaceCharactersInRange:range withAttributedString:replacement];
    self.trailingBlock = trailing;
    self.trailingListLevel = IsList(trailing) ? MIN(NPMaxListLevel, level) : 0;
    [self setSelectedRange:selection];
    [self didChangeText];
    [self refreshTypingAttributes];
    [self scrollRangeToVisible:selection];
    [self setNeedsDisplay:YES];
    return YES;
}

- (void)didChangeText {
    if (self.draggedTaskLocation) [self clearTaskDrag];
    [self clearTaskMotion];
    [self restyleDocument];
    [super didChangeText];
}

- (void)applyBlockStyle:(NPBlockStyle)style {
    if (style == NPBlockBody) {
        if (!self.markdownEnabled && ![self hasTaskAtSelection]) return;
    } else if ([self enabledBlockStyle:style] != style) {
        return;
    }
    NSRange selection = self.selectedRange;
    if (selection.location == NSNotFound) return;
    NSRange first = ParagraphAt(self.string, selection.location);
    NSRange last = ParagraphAt(self.string, selection.length ? NSMaxRange(selection) - 1 : selection.location);
    [self setBlockStyle:style inRange:NSUnionRange(first, last) selection:selection actionName:@"Paragraph Style"];
}

- (void)setBlockStyle:(NPBlockStyle)style inRange:(NSRange)affected selection:(NSRange)selection actionName:(NSString *)name {
    NSMutableAttributedString *replacement = [[self.textStorage attributedSubstringFromRange:affected] mutableCopy];
    SetBlock(replacement, style);
    NSRange finalParagraph = ParagraphAt(self.string, self.string.length);
    BOOL includesFinal = NSMaxRange(affected) == self.string.length && (finalParagraph.length || !affected.length);
    NPBlockStyle trailing = includesFinal ? style : self.trailingBlock;
    [self replaceRange:affected withAttributedText:replacement trailingBlock:trailing selection:selection actionName:name];
}

- (BOOL)hasTaskAtSelection {
    NSUInteger caret = self.selectedRange.location;
    return self.checkboxesEnabled && caret != NSNotFound && IsTask([self blockForParagraph:ParagraphAt(self.string, caret)]);
}

- (void)toggleTaskInParagraph:(NSRange)paragraph {
    if (!self.checkboxesEnabled) return;
    NSRange replacementRange;
    NSRange selection;
    NPBlockStyle trailing;
    NSUInteger level;
    NSUInteger toggledLocation;
    NSAttributedString *replacement = NPTaskListByToggling(self.textStorage, self.trailingBlock, self.trailingListLevel,
        self.selectedRange, paragraph.location, self.sortCompletedTasks, &replacementRange, &selection, &trailing, &level,
        &toggledLocation);
    if (!replacement) return;
    NSRect originalBand = NSZeroRect;
    if (self.sortCompletedTasks && toggledLocation != NSNotFound && toggledLocation != paragraph.location &&
        [self shouldAnimateTaskMoves]) {
        originalBand = [self taskUnitBandAtLocation:paragraph.location];
    }
    if ([self replaceRange:replacementRange withAttributedText:replacement trailingBlock:trailing listLevel:level
                 selection:selection actionName:@"Toggle Checkbox"] && !NSIsEmptyRect(originalBand)) {
        [self animateTaskAtLocation:toggledLocation fromBand:originalBand moveNeighbors:YES];
    }
}

- (void)toggleTaskAtSelection {
    if ([self hasTaskAtSelection]) [self toggleTaskInParagraph:ParagraphAt(self.string, self.selectedRange.location)];
}

- (void)toggleInlineStyle:(NPInlineStyle)style {
    if (!self.markdownEnabled) return;
    NSRange selection = self.selectedRange;
    if (!selection.length || selection.location == NSNotFound) return;
    NSAttributedString *selected = [self.textStorage attributedSubstringFromRange:selection];
    NSMutableAttributedString *replacement = [selected mutableCopy];
    NSRange all = NSMakeRange(0, replacement.length);
    BOOL remove = ([[selected attribute:NPInlineStyleAttribute atIndex:0 effectiveRange:NULL] unsignedIntegerValue] & style) == style;
    [selected enumerateAttribute:NPInlineStyleAttribute inRange:all options:0 usingBlock:^(NSNumber *value, NSRange range, BOOL *stop) {
        NPInlineStyle existing = value.unsignedIntegerValue;
        NPInlineStyle next = remove ? (existing & ~style) : (existing | style);
        if (next) [replacement addAttribute:NPInlineStyleAttribute value:@(next) range:range];
        else [replacement removeAttribute:NPInlineStyleAttribute range:range];
    }];
    [self replaceRange:selection withAttributedText:replacement trailingBlock:self.trailingBlock
              selection:selection actionName:style == NPInlineBold ? @"Bold" : @"Italic"];
}

- (BOOL)changeListLevelBy:(NSInteger)delta {
    NSRange selection = self.selectedRange;
    if (selection.location == NSNotFound || selection.length || self.hasMarkedText) return NO;
    NSRange paragraph = ParagraphAt(self.string, selection.location);
    if (!IsList([self blockForParagraph:paragraph])) return NO;
    NSString *content = [self.string substringWithRange:paragraph];
    BOOL empty = ![content stringByTrimmingCharactersInSet:NSCharacterSet.whitespaceAndNewlineCharacterSet].length;
    if (selection.location != paragraph.location && !empty) return NO;
    NSUInteger level = [self listLevelForParagraph:paragraph];
    if (delta < 0 && !level) return YES;
    if (delta > 0) {
        if (level >= NPMaxListLevel || !paragraph.location) return YES;
        NSRange previous = ParagraphAt(self.string, paragraph.location - 1);
        if (!IsList([self blockForParagraph:previous]) || [self listLevelForParagraph:previous] < level) return YES;
    }

    NSUInteger end = NSMaxRange(paragraph);
    while (end < self.string.length) {
        NSRange child = ParagraphAt(self.string, end);
        if (!IsList([self blockForParagraph:child]) || [self listLevelForParagraph:child] <= level) break;
        if (delta > 0 && [self listLevelForParagraph:child] >= NPMaxListLevel) return YES;
        end = NSMaxRange(child);
    }
    NSRange affected = NSMakeRange(paragraph.location, end - paragraph.location);
    NSMutableAttributedString *replacement = [[self.textStorage attributedSubstringFromRange:affected] mutableCopy];
    NSUInteger position = 0;
    while (position < replacement.length) {
        NSRange child = ParagraphAt(replacement.string, position);
        NSUInteger childLevel = NPListLevelAt(replacement, position);
        NSUInteger next = delta > 0 ? MIN(NPMaxListLevel, childLevel + 1) : childLevel - 1;
        if (next) [replacement addAttribute:NPListLevelAttribute value:@(next) range:child];
        else [replacement removeAttribute:NPListLevelAttribute range:child];
        position = NSMaxRange(child);
    }
    NSUInteger trailing = self.trailingListLevel;
    NSRange finalParagraph = ParagraphAt(self.string, self.string.length);
    if (end == self.string.length && (finalParagraph.length || !paragraph.length ||
        (IsList([self enabledBlockStyle:self.trailingBlock]) && self.trailingListLevel > level))) {
        trailing = delta > 0 ? MIN(NPMaxListLevel, trailing + 1) : (trailing ? trailing - 1 : 0);
    }
    [self replaceRange:affected withAttributedText:replacement trailingBlock:self.trailingBlock listLevel:trailing
              selection:selection actionName:delta > 0 ? @"Indent List" : @"Outdent List"];
    return YES;
}

- (void)insertTab:(id)sender {
    if (![self changeListLevelBy:1]) [super insertTab:sender];
}

- (void)insertBacktab:(id)sender {
    if (![self changeListLevelBy:-1]) [super insertBacktab:sender];
}

- (BOOL)applyBlockShortcutAt:(NSUInteger)caret {
    NSRange paragraph = ParagraphAt(self.string, caret);
    if (caret <= paragraph.location || caret - paragraph.location > 6) return NO;
    NPBlockStyle currentStyle = [self blockForParagraph:paragraph];
    if (currentStyle != NPBlockBody && !IsHeading(currentStyle)) return NO;
    NSUInteger prefixLength = caret - paragraph.location;
    NSString *marker = [self.string substringWithRange:NSMakeRange(paragraph.location, prefixLength)];
    NPBlockStyle style = NPBlockBody;
    if ([marker rangeOfCharacterFromSet:[NSCharacterSet characterSetWithCharactersInString:@"#"].invertedSet].location == NSNotFound) {
        style = (NPBlockStyle)marker.length;
    } else if (currentStyle != NPBlockBody) {
        return NO;
    } else if ([marker isEqualToString:@"-"] || [marker isEqualToString:@"+"] || [marker isEqualToString:@"*"]) {
        style = NPBlockBullet;
    } else if ([marker isEqualToString:@"1."] || [marker isEqualToString:@"1)"]) {
        style = NPBlockNumbered;
    } else if ([marker isEqualToString:@">"]) {
        style = NPBlockQuote;
    }
    if (style == NPBlockBody) return NO;

    return [self replaceBlockPrefixInParagraph:paragraph through:caret withStyle:style];
}

- (BOOL)applyTaskShortcut:(NSString *)character at:(NSUInteger)caret {
    NSRange paragraph = ParagraphAt(self.string, caret);
    NPBlockStyle block = [self blockForParagraph:paragraph];
    if ((block != NPBlockBody && block != NPBlockBullet) || caret <= paragraph.location || caret - paragraph.location > 3) return NO;
    NSString *prefix = [self.string substringWithRange:NSMakeRange(paragraph.location, caret - paragraph.location)];
    if ([character isEqualToString:@"]"] && ([prefix isEqualToString:@"["] || [prefix isEqualToString:@"[ "])) {
        return [self replaceBlockPrefixInParagraph:paragraph through:caret withStyle:NPBlockTaskUnchecked];
    }
    if ([character isEqualToString:@" "] && [prefix.lowercaseString isEqualToString:@"[x]"]) {
        return [self replaceBlockPrefixInParagraph:paragraph through:caret withStyle:NPBlockTaskChecked];
    }
    return NO;
}

- (BOOL)replaceBlockPrefixInParagraph:(NSRange)paragraph through:(NSUInteger)caret withStyle:(NPBlockStyle)style {
    NSRange remainder = NSMakeRange(caret, NSMaxRange(paragraph) - caret);
    NSMutableAttributedString *replacement = [[self.textStorage attributedSubstringFromRange:remainder] mutableCopy];
    SetBlock(replacement, style);
    NPBlockStyle trailing = NSMaxRange(paragraph) == self.string.length && ParagraphAt(self.string, self.string.length).length
        ? style : self.trailingBlock;
    return [self replaceRange:paragraph withAttributedText:replacement trailingBlock:trailing
                       selection:NSMakeRange(paragraph.location, 0) actionName:@"Markdown Formatting"];
}

- (BOOL)applyInlineShortcut:(NSString *)character at:(NSUInteger)caret {
    if (![@"*_`)~" containsString:character]) return NO;
    NSNumber *inlineStyle = self.typingAttributes[NPInlineStyleAttribute];
    if (inlineStyle.unsignedIntegerValue & NPInlineCode) return NO;
    NSRange paragraph = ParagraphAt(self.string, caret);
    if (caret < paragraph.location) return NO;
    NSString *beforeCaret = [self.string substringWithRange:NSMakeRange(paragraph.location, caret - paragraph.location)];
    NSString *candidate = [beforeCaret stringByAppendingString:character];
    NPInlineMatch *match = NPMarkdownInlineEndingAt(candidate, candidate.length);
    if (!match || !match.contentRange.length) return NO;
    NSRange replaced = NSMakeRange(paragraph.location + match.sourceRange.location, match.sourceRange.length - 1);
    NSRange contentRange = NSMakeRange(paragraph.location + match.contentRange.location, match.contentRange.length);
    NPInlineStyle style = match.style;
    NSUInteger delimiterLength = match.contentRange.location - match.sourceRange.location;
    if (style == NPInlineBold && delimiterLength == 2 && [candidate characterAtIndex:match.sourceRange.location] == '_') style = NPInlineItalic;
    NSAttributedString *content = [self.textStorage attributedSubstringFromRange:contentRange];
    NSMutableAttributedString *replacement = [content mutableCopy];
    NSRange all = NSMakeRange(0, content.length);
    SetBlock(replacement, [self semanticBlockForParagraph:paragraph]);
    if (style) {
        [content enumerateAttribute:NPInlineStyleAttribute inRange:all options:0 usingBlock:^(NSNumber *value, NSRange range, BOOL *stop) {
            NPInlineStyle existing = style == NPInlineCode ? 0 : value.unsignedIntegerValue;
            [replacement addAttribute:NPInlineStyleAttribute value:@(style | existing) range:range];
        }];
    }
    if (style == NPInlineCode) [replacement removeAttribute:NPLinkDestinationAttribute range:all];
    if (match.destination) [replacement addAttribute:NPLinkDestinationAttribute value:match.destination range:all];
    return [self replaceRange:replaced withAttributedText:replacement trailingBlock:self.trailingBlock
                       selection:NSMakeRange(replaced.location + replacement.length, 0) actionName:@"Markdown Formatting"];
}

- (BOOL)startPairedTypingWith:(NSString *)input at:(NSUInteger)caret {
    NSString *text = self.string;
    if (!caret || caret >= text.length || [@"*_" containsString:input] ||
        ![input stringByTrimmingCharactersInSet:NSCharacterSet.whitespaceAndNewlineCharacterSet].length ||
        ([self.typingAttributes[NPInlineStyleAttribute] unsignedIntegerValue] & NPInlineCode)) return NO;
    unichar marker = [text characterAtIndex:caret - 1];
    if ((marker != '*' && marker != '_') || [text characterAtIndex:caret] != marker) return NO;

    NSUInteger start = caret;
    NSUInteger end = caret;
    while (start > 0 && [text characterAtIndex:start - 1] == marker) start--;
    while (end < text.length && [text characterAtIndex:end] == marker) end++;
    if (caret - start != end - caret || caret - start > 2) return NO;
    NSUInteger escapeStart = start;
    while (escapeStart > 0 && [text characterAtIndex:escapeStart - 1] == '\\') escapeStart--;
    if ((start - escapeStart) % 2) return NO;

    NPInlineStyle style = (marker == '*' ? NPInlineBold : NPInlineItalic) | [self.typingAttributes[NPInlineStyleAttribute] unsignedIntegerValue];
    NSRange paragraph = ParagraphAt(text, caret);
    NPBlockStyle block = [self semanticBlockForParagraph:paragraph];
    NSMutableAttributedString *replacement = [[NSMutableAttributedString alloc] initWithString:input attributes:[self textAttributesForBlock:block inlineStyle:style link:nil codeInfo:nil]];
    if (IsList(block)) SetListLevel(replacement, NPListLevelAt(self.textStorage, paragraph.location));
    CopyListMarker(self.textStorage, paragraph.location, replacement, NSMakeRange(0, replacement.length));
    NSRange selection = NSMakeRange(start + input.length, 0);
    if (![self replaceRange:NSMakeRange(start, end - start) withAttributedText:replacement trailingBlock:self.trailingBlock
                  selection:selection actionName:@"Markdown Formatting"]) return NO;
    self.pairedTypingStyle = style;
    self.pairedTypingCaret = selection.location;
    [self refreshTypingAttributes];
    return YES;
}

- (BOOL)endPairedTyping {
    if (!self.pairedTypingStyle) return NO;
    self.pairedTypingStyle = 0;
    [self refreshTypingAttributes];
    return YES;
}

- (void)insertText:(id)value replacementRange:(NSRange)replacementRange {
    NSRange target = replacementRange.location == NSNotFound ? self.selectedRange : replacementRange;
    NSString *input = [value isKindOfClass:NSAttributedString.class] ? [value string] : value;
    if ((self.markdownEnabled || self.checkboxesEnabled) && !self.hasMarkedText && [input isKindOfClass:NSString.class] && input.length &&
        [input rangeOfCharacterFromSet:NSCharacterSet.newlineCharacterSet].location == NSNotFound &&
        target.location != NSNotFound && target.location <= self.string.length && target.length == 0 &&
        [self blockForParagraph:ParagraphAt(self.string, target.location)] != NPBlockCode) {
        if (self.markdownEnabled && self.pairedTypingStyle && target.location == self.pairedTypingCaret) {
            [self refreshTypingAttributes];
            self.insertingPairedText = YES;
            [super insertText:input replacementRange:replacementRange];
            self.insertingPairedText = NO;
            self.pairedTypingCaret = target.location + input.length;
            [self refreshTypingAttributes];
            return;
        }
        if (self.markdownEnabled && [self startPairedTypingWith:input at:target.location]) return;
        if (input.length == 1) {
            if (self.checkboxesEnabled && [@"] " containsString:input] && [self applyTaskShortcut:input at:target.location]) return;
            if (self.markdownEnabled) {
                if ([input isEqualToString:@" "] && [self applyBlockShortcutAt:target.location]) return;
                if ([self applyInlineShortcut:input at:target.location]) return;
            }
        }
    }
    [self refreshTypingAttributes];
    [super insertText:value replacementRange:replacementRange];
}

- (void)moveRight:(id)sender {
    if (![self endPairedTyping]) [super moveRight:sender];
}

- (void)moveForward:(id)sender {
    if (![self endPairedTyping]) [super moveForward:sender];
}

- (void)cancelOperation:(id)sender {
    if (self.draggedTaskLocation) {
        NSUInteger source = self.draggedTaskLocation.unsignedIntegerValue;
        NSRect lifted = NSOffsetRect(self.taskDragBand, 0, self.taskDragOffset);
        [self clearTaskDrag];
        [self animateTaskAtLocation:source fromBand:lifted moveNeighbors:NO];
        [NSCursor.openHandCursor set];
        return;
    }
    if (![self endPairedTyping]) [super cancelOperation:sender];
}

- (BOOL)applyCodeFenceToParagraph:(NSRange)paragraph style:(NPBlockStyle)style caret:(NSUInteger)caret {
    if (style != NPBlockBody && style != NPBlockCode) return NO;
    NSUInteger contentEnd = [self contentEndOfParagraph:paragraph];
    if (caret != contentEnd || contentEnd - paragraph.location < 3) return NO;
    NSString *line = [self.string substringWithRange:NSMakeRange(paragraph.location, contentEnd - paragraph.location)];
    if (![line hasPrefix:@"```"] || [line hasPrefix:@"````"]) return NO;
    NSString *info = [[line substringFromIndex:3] stringByTrimmingCharactersInSet:NSCharacterSet.whitespaceCharacterSet];
    if ((style == NPBlockCode && info.length) || [info containsString:@"`"]) return NO;

    NPBlockStyle newStyle = style == NPBlockBody ? NPBlockCode : NPBlockBody;
    NSString *ending = [self.string substringWithRange:NSMakeRange(contentEnd, NSMaxRange(paragraph) - contentEnd)];
    BOOL needsInfoLine = newStyle == NPBlockCode && info.length && !ending.length;
    if (needsInfoLine) ending = @"\n";
    NSDictionary *attributes = [self textAttributesForBlock:newStyle inlineStyle:0 link:nil codeInfo:info];
    NSAttributedString *replacement = [[NSAttributedString alloc] initWithString:ending attributes:attributes];
    BOOL atEnd = NSEqualRanges(paragraph, ParagraphAt(self.string, self.string.length));
    NPBlockStyle trailing = atEnd ? (needsInfoLine ? NPBlockBody : newStyle) : self.trailingBlock;
    return [self replaceRange:paragraph withAttributedText:replacement trailingBlock:trailing
                    selection:NSMakeRange(paragraph.location, 0) actionName:@"Code Block"];
}

- (void)insertNewline:(id)sender {
    [self endPairedTyping];
    NSRange selection = self.selectedRange;
    if (selection.location == NSNotFound || selection.length || self.hasMarkedText) {
        [super insertNewline:sender];
        return;
    }
    NSUInteger caret = selection.location;
    NSRange paragraph = ParagraphAt(self.string, caret);
    NPBlockStyle style = [self blockForParagraph:paragraph];
    if (self.markdownEnabled && [self applyCodeFenceToParagraph:paragraph style:style caret:caret]) return;
    if (style == NPBlockBody) {
        if (caret == self.string.length && [self semanticBlockForParagraph:paragraph] != NPBlockBody) {
            NSAttributedString *newline = [[NSAttributedString alloc] initWithString:@"\n" attributes:self.typingAttributes];
            [self replaceRange:NSMakeRange(caret, 0) withAttributedText:newline trailingBlock:NPBlockBody
                      selection:NSMakeRange(caret + 1, 0) actionName:@"Insert New Line"];
            return;
        }
        [super insertNewline:sender];
        return;
    }
    if (IsHeading(style) && caret == paragraph.location && caret < [self contentEndOfParagraph:paragraph]) {
        NSAttributedString *blankLine = [[NSAttributedString alloc] initWithString:@"\n"];
        [self replaceRange:NSMakeRange(caret, 0) withAttributedText:blankLine trailingBlock:self.trailingBlock
                  selection:NSMakeRange(caret + 1, 0) actionName:@"Insert New Line"];
        return;
    }
    NSAttributedString *current = [self.textStorage attributedSubstringFromRange:paragraph];
    if ((IsList(style) || style == NPBlockQuote) && ![current.string stringByTrimmingCharactersInSet:NSCharacterSet.whitespaceAndNewlineCharacterSet].length) {
        if (IsList(style) && [self listLevelForParagraph:paragraph] > 0) {
            [self changeListLevelBy:-1];
            return;
        }
        [self applyBlockStyle:NPBlockBody];
        return;
    }
    if (self.sortCompletedTasks && IsTask(style) && caret == [self contentEndOfParagraph:paragraph]) {
        NSRange replacementRange;
        NSRange newSelection;
        NPBlockStyle trailing;
        NSUInteger level;
        NSAttributedString *sorted = NPTaskListByInsertingUnchecked(self.textStorage, self.trailingBlock,
            self.trailingListLevel, paragraph.location, &replacementRange, &newSelection, &trailing, &level);
        if (sorted) {
            [self replaceRange:replacementRange withAttributedText:sorted trailingBlock:trailing listLevel:level
                      selection:newSelection actionName:@"Insert New Line"];
            return;
        }
    }
    NPBlockStyle nextStyle = IsTask(style) ? NPBlockTaskUnchecked : (IsList(style) || style == NPBlockCode || style == NPBlockQuote) ? style : NPBlockBody;
    NSUInteger offset = caret - paragraph.location;
    NSMutableAttributedString *replacement = [[current attributedSubstringFromRange:NSMakeRange(0, offset)] mutableCopy];
    NSMutableAttributedString *newline = [[NSMutableAttributedString alloc] initWithString:@"\n" attributes:[self textAttributesForBlock:style inlineStyle:0 link:nil codeInfo:[self codeInfoForParagraph:paragraph]]];
    NSUInteger currentLevel = [self listLevelForParagraph:paragraph];
    if (IsList(style)) SetListLevel(newline, currentLevel);
    CopyListMarker(self.textStorage, paragraph.location, newline, NSMakeRange(0, 1));
    [replacement appendAttributedString:newline];
    NSMutableAttributedString *rest = [[current attributedSubstringFromRange:NSMakeRange(offset, current.length - offset)] mutableCopy];
    SetBlock(rest, nextStyle);
    [replacement appendAttributedString:rest];
    NSRange end = ParagraphAt(self.string, self.string.length);
    NPBlockStyle trailing = (!paragraph.length || NSEqualRanges(paragraph, end)) ? nextStyle : self.trailingBlock;
    NSUInteger trailingLevel = (!paragraph.length || NSEqualRanges(paragraph, end)) ? currentLevel : self.trailingListLevel;
    [self replaceRange:paragraph withAttributedText:replacement trailingBlock:trailing listLevel:trailingLevel
              selection:NSMakeRange(caret + 1, 0) actionName:@"Insert New Line"];
}

- (NSUInteger)contentEndOfParagraph:(NSRange)paragraph {
    if (!paragraph.length) return paragraph.location;
    NSUInteger end;
    [self.string getParagraphStart:NULL end:NULL contentsEnd:&end forRange:NSMakeRange(paragraph.location, 0)];
    return end;
}

- (BOOL)joinParagraph:(NSRange)left withFollowing:(NSRange)right {
    NPBlockStyle style = [self blockForParagraph:left];
    NSUInteger leftLevel = [self listLevelForParagraph:left];
    if (style == [self blockForParagraph:right] && leftLevel == [self listLevelForParagraph:right]) return NO;
    NSUInteger caret = [self contentEndOfParagraph:left];
    NSRange removed = NSMakeRange(caret, NSMaxRange(right) - caret);
    NSMutableAttributedString *replacement = [[self.textStorage attributedSubstringFromRange:right] mutableCopy];
    SetBlock(replacement, style);
    if (IsList(style)) SetListLevel(replacement, leftLevel);
    NSRange last = ParagraphAt(self.string, self.string.length);
    NPBlockStyle trailing = NSEqualRanges(right, last) ? style : self.trailingBlock;
    NSUInteger trailingLevel = NSEqualRanges(right, last) ? leftLevel : self.trailingListLevel;
    return [self replaceRange:removed withAttributedText:replacement trailingBlock:trailing listLevel:trailingLevel
                       selection:NSMakeRange(caret, 0) actionName:@"Delete New Line"];
}

- (BOOL)deleteSelectedDocument {
    NSRange selection = self.selectedRange;
    if (self.hasMarkedText || !selection.length || selection.location != 0 ||
        selection.length != self.string.length || self.trailingBlock == NPBlockBody) return NO;
    NSAttributedString *empty = [[NSAttributedString alloc] initWithString:@""];
    [self replaceRange:selection withAttributedText:empty trailingBlock:NPBlockBody listLevel:0
             selection:NSMakeRange(0, 0) actionName:@"Delete"];
    return YES;
}

- (void)deleteBackward:(id)sender {
    if ([self deleteSelectedDocument]) return;
    NSRange selection = self.selectedRange;
    if (selection.location != NSNotFound && !selection.length && !self.hasMarkedText) {
        NSRange paragraph = ParagraphAt(self.string, selection.location);
        if (paragraph.location == selection.location) {
            if ([self blockForParagraph:paragraph] != NPBlockBody) {
                if (IsList([self blockForParagraph:paragraph]) && [self listLevelForParagraph:paragraph]) {
                    [self changeListLevelBy:-1];
                    return;
                }
                [self applyBlockStyle:NPBlockBody];
                return;
            }
            if (paragraph.location && [self joinParagraph:ParagraphAt(self.string, paragraph.location - 1) withFollowing:paragraph]) return;
        }
    }
    [super deleteBackward:sender];
}

- (void)deleteForward:(id)sender {
    if ([self deleteSelectedDocument]) return;
    NSRange selection = self.selectedRange;
    if (selection.location != NSNotFound && !selection.length && !self.hasMarkedText) {
        NSRange paragraph = ParagraphAt(self.string, selection.location);
        NSUInteger end = NSMaxRange(paragraph);
        if (selection.location < end && selection.location == [self contentEndOfParagraph:paragraph] &&
            [self joinParagraph:paragraph withFollowing:ParagraphAt(self.string, end)]) return;
    }
    [super deleteForward:sender];
}

- (void)paste:(id)sender {
    [self pasteFromPasteboard:NSPasteboard.generalPasteboard];
}

- (void)pasteFromPasteboard:(NSPasteboard *)pasteboard {
    NSString *plain = [pasteboard stringForType:NSPasteboardTypeString];
    if (!plain) {
        NSString *address = [pasteboard stringForType:NSPasteboardTypeURL];
        if (WebURL(address)) plain = address;
    }
    if (!plain.length) return;
    NSRange selection = self.selectedRange;
    if (selection.location == NSNotFound) return;
    if (!self.clickablePastedURLs || self.hasMarkedText || !WebURL(plain)) {
        [self pasteLiteralText:plain];
        return;
    }

    [self refreshTypingAttributes];
    NSMutableDictionary *attributes = [self.typingAttributes mutableCopy];
    [attributes removeObjectForKey:NPLinkDestinationAttribute];
    attributes[NPPastedLinkDestinationAttribute] = plain;
    NSAttributedString *replacement = [[NSAttributedString alloc] initWithString:plain attributes:attributes];
    [self replaceRange:selection withAttributedText:replacement trailingBlock:self.trailingBlock listLevel:self.trailingListLevel
              selection:NSMakeRange(selection.location + replacement.length, 0) actionName:@"Paste"];
}

- (void)pasteLiteralText:(NSString *)plain {
    if ([plain rangeOfCharacterFromSet:NSCharacterSet.newlineCharacterSet].location == NSNotFound) {
        [self refreshTypingAttributes];
        [super insertText:plain replacementRange:self.selectedRange];
        return;
    }
    NSRange selection = self.selectedRange;
    if (selection.location == NSNotFound) return;
    NSRange first = ParagraphAt(plain, 0);
    NSRange initialParagraph = ParagraphAt(self.string, selection.location);
    NPBlockStyle initial = initialParagraph.length ? [self semanticBlockForParagraph:initialParagraph]
                                                   : [self blockForParagraph:initialParagraph];
    NSMutableAttributedString *replacement = [[NSMutableAttributedString alloc] initWithString:plain];
    if (initial == NPBlockCode && self.markdownEnabled) {
        SetBlock(replacement, NPBlockCode);
        NSString *info = [self codeInfoForParagraph:initialParagraph];
        if (info.length) [replacement addAttribute:NPCodeInfoAttribute value:info range:NSMakeRange(0, replacement.length)];
        NPBlockStyle trailing = NSMaxRange(selection) == self.string.length ? NPBlockCode : self.trailingBlock;
        [self replaceRange:selection withAttributedText:replacement trailingBlock:trailing
                  selection:NSMakeRange(selection.location + plain.length, 0) actionName:@"Paste"];
        return;
    }
    if (initial != NPBlockBody) [replacement addAttribute:NPBlockStyleAttribute value:@(initial) range:first];
    NSUInteger initialLevel = initialParagraph.length ? NPListLevelAt(self.textStorage, initialParagraph.location)
                                                      : [self listLevelForParagraph:initialParagraph];
    if (initialLevel) [replacement addAttribute:NPListLevelAttribute value:@(initialLevel) range:first];
    CopyListMarker(self.textStorage, initialParagraph.location, replacement, first);

    // The suffix of a paragraph split by pasted lines belongs to the new body line.
    NSRange last = ParagraphAt(self.string, NSMaxRange(selection));
    if (last.length && [self blockForParagraph:last] != NPBlockBody && NSMaxRange(selection) < NSMaxRange(last)) {
        NSRange suffix = NSMakeRange(NSMaxRange(selection), NSMaxRange(last) - NSMaxRange(selection));
        NSMutableAttributedString *rest = [[self.textStorage attributedSubstringFromRange:suffix] mutableCopy];
        SetBlock(rest, NPBlockBody);
        [replacement appendAttributedString:rest];
        selection.length += suffix.length;
    }
    NPBlockStyle trailing = NSMaxRange(selection) == self.string.length ? NPBlockBody : self.trailingBlock;
    [self replaceRange:selection withAttributedText:replacement trailingBlock:trailing
              selection:NSMakeRange(selection.location + plain.length, 0) actionName:@"Paste"];
}

- (void)pasteAsMarkdown:(id)sender {
    if (!self.markdownEnabled) return;
    NSString *source = [NSPasteboard.generalPasteboard stringForType:NSPasteboardTypeString];
    NSRange selection = self.selectedRange;
    if (!source.length || selection.location == NSNotFound) return;
    NSRange left = ParagraphAt(self.string, selection.location);
    NPBlockStyle leftStyle = [self blockForParagraph:left];
    if (leftStyle == NPBlockCode) {
        [self pasteLiteralText:source];
        return;
    }

    NPBlockStyle decodedTrailing = NPBlockBody;
    NSUInteger decodedTrailingLevel = 0;
    NSMutableAttributedString *decoded = NPDecodeMarkdownWithOptions(source, &decodedTrailing, &decodedTrailingLevel, self.checkboxesEnabled);
    if (!decoded.length && decodedTrailing == NPBlockBody) return;
    NPBlockStyle firstStyle = decoded.length ? [[decoded attribute:NPBlockStyleAttribute atIndex:0 effectiveRange:NULL] unsignedIntegerValue] : decodedTrailing;
    NPBlockStyle lastStyle = decoded.length ? [[decoded attribute:NPBlockStyleAttribute atIndex:decoded.length - 1 effectiveRange:NULL] unsignedIntegerValue] : decodedTrailing;
    NSUInteger lastLevel = decoded.length ? NPListLevelAt(decoded, decoded.length - 1) : decodedTrailingLevel;
    BOOL endsWithNewline = decoded.length && [NSCharacterSet.newlineCharacterSet characterIsMember:[decoded.string characterAtIndex:decoded.length - 1]];
    NSMutableAttributedString *replacement = [[NSMutableAttributedString alloc] initWithString:@""];
    if (firstStyle != NPBlockBody && selection.location > left.location) {
        NSDictionary *attributes = [self textAttributesForBlock:leftStyle inlineStyle:0 link:nil codeInfo:nil];
        NSMutableAttributedString *newline = [[NSMutableAttributedString alloc] initWithString:@"\n" attributes:attributes];
        if (IsList(leftStyle)) SetListLevel(newline, [self listLevelForParagraph:left]);
        [replacement appendAttributedString:newline];
    } else if (decoded.length && firstStyle == NPBlockBody && leftStyle != NPBlockBody) {
        NSRange insertedFirst = ParagraphAt(decoded.string, 0);
        [decoded addAttribute:NPBlockStyleAttribute value:@(leftStyle) range:insertedFirst];
        NSUInteger level = [self listLevelForParagraph:left];
        if (level) [decoded addAttribute:NPListLevelAttribute value:@(level) range:insertedFirst];
        CopyListMarker(self.textStorage, left.location, decoded, insertedFirst);
        if (NSMaxRange(insertedFirst) == decoded.length) lastStyle = leftStyle;
        if (NSMaxRange(insertedFirst) == decoded.length) lastLevel = level;
    }
    [replacement appendAttributedString:decoded];

    BOOL atEnd = NSMaxRange(selection) == self.string.length;
    NSRange right = ParagraphAt(self.string, NSMaxRange(selection));
    BOOL hasSuffix = NSMaxRange(selection) < [self contentEndOfParagraph:right];
    if (!atEnd && (decodedTrailing != NPBlockBody || (!endsWithNewline && hasSuffix && lastStyle != [self blockForParagraph:right]))) {
        NPBlockStyle lineStyle = decodedTrailing != NPBlockBody ? decodedTrailing : lastStyle;
        NSString *info = decoded.length ? [decoded attribute:NPCodeInfoAttribute atIndex:decoded.length - 1 effectiveRange:NULL] : nil;
        NSDictionary *attributes = [self textAttributesForBlock:lineStyle inlineStyle:0 link:nil codeInfo:info];
        NSMutableAttributedString *newline = [[NSMutableAttributedString alloc] initWithString:@"\n" attributes:attributes];
        NSUInteger level = decodedTrailing != NPBlockBody ? decodedTrailingLevel : lastLevel;
        if (IsList(lineStyle)) SetListLevel(newline, level);
        [replacement appendAttributedString:newline];
    }
    NPBlockStyle trailing = atEnd ? (endsWithNewline || !decoded.length ? decodedTrailing : lastStyle) : self.trailingBlock;
    NSUInteger trailingLevel = atEnd ? (endsWithNewline || !decoded.length ? decodedTrailingLevel : lastLevel) : self.trailingListLevel;
    [self replaceRange:selection withAttributedText:replacement trailingBlock:trailing listLevel:trailingLevel
              selection:NSMakeRange(selection.location + replacement.length, 0) actionName:@"Paste as Markdown"];
}

- (void)drawRect:(NSRect)dirtyRect {
    if (NSIsEmptyRect(self.taskDragBand) && NSIsEmptyRect(self.taskMotionBand)) {
        [self drawEditorContentInRect:dirtyRect];
    } else {
        [self drawTaskMotionInRect:dirtyRect];
    }
    if (NSIntersectsRect(self.taskDropIndicator, dirtyRect)) {
        [NSColor.controlAccentColor setFill];
        NSRectFill(self.taskDropIndicator);
    }
}

- (void)drawEditorContentInRect:(NSRect)dirtyRect {
    [super drawRect:dirtyRect];
    if (!self.markdownEnabled && !self.checkboxesEnabled) return;
    NSLayoutManager *layout = self.layoutManager;
    NSPoint origin = self.textContainerOrigin;
    NSString *text = self.string;
    NSRect containerRect = NSOffsetRect(dirtyRect, -origin.x, -origin.y);
    NSRange glyphs = [layout glyphRangeForBoundingRect:containerRect inTextContainer:self.textContainer];
    NSRange characters = [layout characterRangeForGlyphRange:glyphs actualGlyphRange:NULL];
    NSUInteger position = ParagraphAt(text, characters.location).location;
    while (position < text.length && position < NSMaxRange(characters)) {
        NSRange paragraph = ParagraphAt(text, position);
        NPBlockStyle block = [self blockForParagraph:paragraph];
        if (IsList(block) || block == NPBlockQuote) {
            NSUInteger glyph = [layout glyphIndexForCharacterAtIndex:position];
            NSRect line = [layout lineFragmentUsedRectForGlyphAtIndex:glyph effectiveRange:NULL];
            if (block == NPBlockQuote) {
                NSUInteger lastGlyph = [layout glyphIndexForCharacterAtIndex:NSMaxRange(paragraph) - 1];
                NSRect endLine = [layout lineFragmentUsedRectForGlyphAtIndex:lastGlyph effectiveRange:NULL];
                [self drawQuoteRuleFrom:NSMinY(line) to:NSMaxY(endLine) origin:origin];
            } else {
                [self drawListMarker:block inLine:line atPosition:position origin:origin];
            }
        }
        position = NSMaxRange(paragraph);
    }
    NPBlockStyle trailing = [self enabledBlockStyle:self.trailingBlock];
    if (!ParagraphAt(text, text.length).length && (IsList(trailing) || trailing == NPBlockQuote)) {
        NSRect line = [self trailingListLine];
        if (NSIntersectsRect(dirtyRect, NSOffsetRect(line, origin.x, origin.y))) {
            if (trailing == NPBlockQuote) [self drawQuoteRuleFrom:NSMinY(line) to:NSMaxY(line) origin:origin];
            else [self drawListMarker:trailing inLine:line atPosition:text.length origin:origin];
        }
    }
}

- (void)drawTaskSlice:(NPTaskMotionSlice)slice dirtyRect:(NSRect)dirtyRect lifted:(BOOL)lifted {
    NSRect frame = NSOffsetRect(slice.band, 0, slice.offset);
    NSRect display = NSIntersectionRect(frame, dirtyRect);
    if (NSIsEmptyRect(display)) return;
    [NSGraphicsContext saveGraphicsState];
    NSRectClip(display);
    // Give the lifted row a surface even when the editor uses a clear background.
    if (lifted && !self.drawsBackground) {
        NSColor *canvas = self.backgroundColor;
        if (canvas.alphaComponent == 0) canvas = NSColor.textBackgroundColor;
        [[canvas colorWithAlphaComponent:0.94] setFill];
        NSRectFillUsingOperation(display, NSCompositingOperationSourceOver);
    }
    NSAffineTransform *translation = [NSAffineTransform transform];
    [translation translateXBy:0 yBy:slice.offset];
    [translation concat];
    [self drawEditorContentInRect:NSOffsetRect(display, 0, -slice.offset)];
    if (lifted) {
        [[NSColor.controlAccentColor colorWithAlphaComponent:0.65] setFill];
        NSRectFill(NSMakeRect(NSMinX(slice.band), NSMinY(slice.band), 2, NSHeight(slice.band)));
    }
    [NSGraphicsContext restoreGraphicsState];
}

- (void)drawTaskMotionInRect:(NSRect)dirtyRect {
    dirtyRect = NSIntersectionRect(dirtyRect, self.visibleRect);
    if (NSIsEmptyRect(dirtyRect)) return;
    if (self.drawsBackground) {
        [self.backgroundColor setFill];
        NSRectFill(dirtyRect);
    }

    NPTaskMotionSlice neighbors[3];
    NSUInteger count = 0;
    BOOL dragging = !NSIsEmptyRect(self.taskDragBand);
    NPTaskMotionSlice item;
    if (dragging) {
        NSRect previous = self.previousTaskGapBand;
        NSRect next = self.taskGapBand;
        NSRect common = NSIntersectionRect(previous, next);
        CGFloat height = NSHeight(self.taskDragBand);
        CGFloat previousOffset = NSMinY(previous) < NSMinY(self.taskDragBand) ? height : -height;
        CGFloat nextOffset = NSMinY(next) < NSMinY(self.taskDragBand) ? height : -height;
        CGFloat progress = TaskEaseOut(self.taskGapStarted, TaskGapDuration);
        neighbors[count++] = (NPTaskMotionSlice){common, nextOffset};
        neighbors[count++] = (NPTaskMotionSlice){TaskBandWithoutOverlap(previous, common), previousOffset * (1 - progress)};
        neighbors[count++] = (NPTaskMotionSlice){TaskBandWithoutOverlap(next, common), nextOffset * progress};
        item = (NPTaskMotionSlice){self.taskDragBand, self.taskDragOffset};
    } else {
        CGFloat remaining = 1 - TaskEaseOut(self.taskMotionStarted, TaskSettleDuration);
        neighbors[count++] = (NPTaskMotionSlice){self.taskMotionNeighborBand, self.taskMotionNeighborOffset * remaining};
        item = (NPTaskMotionSlice){self.taskMotionBand, self.taskMotionOffset * remaining};
    }

    NSBezierPath *stationary = [NSBezierPath bezierPathWithRect:dirtyRect];
    stationary.windingRule = NSWindingRuleEvenOdd;
    [stationary appendBezierPathWithRect:NSIntersectionRect(dirtyRect, item.band)];
    for (NSUInteger i = 0; i < count; i++) {
        [stationary appendBezierPathWithRect:NSIntersectionRect(dirtyRect, neighbors[i].band)];
    }
    [NSGraphicsContext saveGraphicsState];
    [stationary addClip];
    [self drawEditorContentInRect:dirtyRect];
    [NSGraphicsContext restoreGraphicsState];
    for (NSUInteger i = 0; i < count; i++) {
        [self drawTaskSlice:neighbors[i] dirtyRect:dirtyRect lifted:NO];
    }
    [self drawTaskSlice:item dirtyRect:dirtyRect lifted:dragging];
}

- (void)drawQuoteRuleFrom:(CGFloat)top to:(CGFloat)bottom origin:(NSPoint)origin {
    [NSColor.tertiaryLabelColor setFill];
    NSRectFill(NSMakeRect(origin.x + 4, origin.y + top + 1, 2, MAX(1, bottom - top - 2)));
}

- (CGFloat)checkboxSize {
    return MAX(10, [self effectiveTextSize] * 0.93);
}

- (NSFont *)trailingBlockFont {
    return NPEditorFont([self enabledBlockStyle:self.trailingBlock], 0, [self effectiveTextSize], self.preferredFontName);
}

- (NSRect)trailingListLine {
    NSLayoutManager *layout = self.layoutManager;
    NSRect extra = layout.extraLineFragmentRect;
    if (layout.extraLineFragmentTextContainer == self.textContainer && NSHeight(extra) > 0 && NSWidth(extra) > 0) return extra;
    NSUInteger count = layout.numberOfGlyphs;
    CGFloat top = count ? NSMaxY([layout lineFragmentRectForGlyphAtIndex:count - 1 effectiveRange:NULL]) : 0;
    return NSMakeRect(0, top, 26, [layout defaultLineHeightForFont:NPEditorFont(NPBlockBody, 0, [self effectiveTextSize], self.preferredFontName)]);
}

- (NSUInteger)numberForListItemAtPosition:(NSUInteger)position {
    NSString *text = self.string;
    NSUInteger level = [self listLevelForParagraph:ParagraphAt(text, position)];
    NSUInteger first = position;
    NSUInteger offset = 0;
    NSUInteger scan = position;
    while (scan > 0) {
        NSRange previous = ParagraphAt(text, scan - 1);
        NPBlockStyle previousStyle = [self blockForParagraph:previous];
        NSUInteger previousLevel = [self listLevelForParagraph:previous];
        if (previous.location >= scan || !IsList(previousStyle) || previousLevel < level) break;
        if (previousLevel == level) {
            if (previousStyle != NPBlockNumbered) break;
            first = previous.location;
            offset++;
        }
        scan = previous.location;
    }
    NSString *marker = NPListMarkerAt(self.textStorage, first);
    return (marker ? marker.integerValue : 1) + offset;
}

- (void)drawListMarker:(NPBlockStyle)style inLine:(NSRect)line atPosition:(NSUInteger)position origin:(NSPoint)origin {
    if (IsTask(style)) {
        NSRect box = [self taskBoxInLine:line atPosition:position origin:origin];
        [self drawTaskBox:box checked:style == NPBlockTaskChecked];
        if (self.checklistReorderingEnabled) {
            NSRect handle = TaskHandleRect(box);
            [NSColor.secondaryLabelColor setFill];
            for (NSInteger row = -1; row <= 1; row++) {
                NSRect dot = NSMakeRect(NSMidX(handle) - 3, NSMidY(handle) + row * 3 - 1, 2, 2);
                [[NSBezierPath bezierPathWithOvalInRect:dot] fill];
                [[NSBezierPath bezierPathWithOvalInRect:NSOffsetRect(dot, 4, 0)] fill];
            }
        }
        return;
    }
    NSString *marker = @"•";
    if (style == NPBlockNumbered) {
        NSUInteger number = [self numberForListItemAtPosition:position];
        marker = [NSString stringWithFormat:@"%lu.", (unsigned long)number];
    }
    NSDictionary *attributes = @{
        NSFontAttributeName: NPEditorFont(NPBlockBody, 0, [self effectiveTextSize], self.preferredFontName),
        NSForegroundColorAttributeName: NSColor.textColor,
    };
    NSSize size = [marker sizeWithAttributes:attributes];
    CGFloat right = [self listMarkerRightAtPosition:position origin:origin];
    [marker drawAtPoint:NSMakePoint(right - size.width, origin.y + NSMidY(line) - size.height / 2) withAttributes:attributes];
}

- (CGFloat)listMarkerRightAtPosition:(NSUInteger)position origin:(NSPoint)origin {
    if (position < self.string.length) {
        NSLayoutManager *layout = self.layoutManager;
        NSUInteger glyph = [layout glyphIndexForCharacterAtIndex:position];
        NSRect fragment = [layout lineFragmentRectForGlyphAtIndex:glyph effectiveRange:NULL];
        NSPoint location = [layout locationForGlyphAtIndex:glyph];
        return origin.x + NSMinX(fragment) + location.x - [self listMarkerGap];
    }
    return origin.x + self.textContainer.lineFragmentPadding +
        [self listTextIndentAtLevel:self.trailingListLevel block:self.trailingBlock] - [self listMarkerGap];
}

- (NSRect)taskBoxInLine:(NSRect)line atPosition:(NSUInteger)position origin:(NSPoint)origin {
    CGFloat right = [self listMarkerRightAtPosition:position origin:origin];
    NSPoint markerOrigin = NSMakePoint(right - [self checkboxSize] - 4, origin.y);
    return TaskBoxRect(line, markerOrigin, [self checkboxSize]);
}

- (void)drawTaskBox:(NSRect)box checked:(BOOL)checked {
    NSBezierPath *outline = [NSBezierPath bezierPathWithRoundedRect:NSInsetRect(box, 0.6, 0.6) xRadius:2.5 yRadius:2.5];
    NSColor *color = checked ? NSColor.controlAccentColor : NSColor.secondaryLabelColor;
    [color setStroke];
    outline.lineWidth = 1.2;
    [outline stroke];
    if (!checked) return;

    NSBezierPath *tick = [NSBezierPath bezierPath];
    CGFloat size = NSWidth(box);
    [tick moveToPoint:NSMakePoint(NSMinX(box) + size * 0.23, NSMinY(box) + size * 0.54)];
    [tick lineToPoint:NSMakePoint(NSMinX(box) + size * 0.42, NSMinY(box) + size * 0.73)];
    [tick lineToPoint:NSMakePoint(NSMinX(box) + size * 0.77, NSMinY(box) + size * 0.31)];
    tick.lineWidth = 1.5;
    [tick stroke];
}

- (NSRect)taskHitBoxForParagraph:(NSRange)paragraph origin:(NSPoint)origin {
    if (!IsTask([self blockForParagraph:paragraph])) return NSZeroRect;
    NSLayoutManager *layout = self.layoutManager;
    NSRect line;
    if (paragraph.length) {
        NSUInteger glyph = [layout glyphIndexForCharacterAtIndex:paragraph.location];
        line = [layout lineFragmentUsedRectForGlyphAtIndex:glyph effectiveRange:NULL];
    } else {
        // An offscreen trailing box shouldn't force layout to the end of the note.
        if (layout.firstUnlaidCharacterIndex < paragraph.location) return NSZeroRect;
        line = [self trailingListLine];
    }
    return NSInsetRect([self taskBoxInLine:line atPosition:paragraph.location origin:origin], -2, -2);
}

- (NSRange)taskParagraphAtPoint:(NSPoint)point origin:(NSPoint)origin {
    NSRange noTask = NSMakeRange(NSNotFound, 0);
    NSLayoutManager *layout = self.layoutManager;
    NSTextContainer *container = self.textContainer;
    if (!self.checkboxesEnabled || !layout || !container) return noTask;

    NSString *text = self.string;
    NSPoint containerPoint = NSMakePoint(point.x - origin.x, point.y - origin.y);
    NSUInteger glyph = text.length ? [layout glyphIndexForPoint:containerPoint inTextContainer:container] : NSNotFound;
    if (IsTask(self.trailingBlock)) {
        NSRange last = ParagraphAt(text, text.length);
        if (!last.length && NSPointInRect(point, [self taskHitBoxForParagraph:last origin:origin])) return last;
    }

    if (glyph == NSNotFound || ![layout isValidGlyphIndex:glyph]) return noTask;
    NSRange paragraph = ParagraphAt(text, [layout characterIndexForGlyphAtIndex:glyph]);
    if (paragraph.length && NSPointInRect(point, [self taskHitBoxForParagraph:paragraph origin:origin])) return paragraph;
    return noTask;
}

- (BOOL)checkboxHitRectContainsPoint:(NSPoint)point {
    return [self taskParagraphAtPoint:point origin:self.textContainerOrigin].location != NSNotFound;
}

- (NSRect)taskDragHandleForParagraph:(NSRange)paragraph origin:(NSPoint)origin {
    if (!self.checkboxesEnabled || !self.checklistReorderingEnabled) return NSZeroRect;
    NSRect hitBox = [self taskHitBoxForParagraph:paragraph origin:origin];
    return NSIsEmptyRect(hitBox) ? NSZeroRect : NSInsetRect(TaskHandleRect(NSInsetRect(hitBox, 2, 2)), 0, -2);
}

- (NSRange)taskDragParagraphNearPoint:(NSPoint)point {
    if (!self.checkboxesEnabled || !self.checklistReorderingEnabled) return NSMakeRange(NSNotFound, 0);
    NSLayoutManager *layout = self.layoutManager;
    NSPoint origin = self.textContainerOrigin;
    NSPoint local = NSMakePoint(point.x - origin.x, point.y - origin.y);
    NSUInteger length = self.string.length;
    if (IsTask(self.trailingBlock) && layout.firstUnlaidCharacterIndex >= length) {
        NSRange trailing = ParagraphAt(self.string, length);
        if (!trailing.length) {
            NSRect line = [self trailingListLine];
            if (local.y >= NSMinY(line) && local.y < NSMaxY(line)) return trailing;
        }
    }
    if (!length) return NSMakeRange(NSNotFound, 0);
    // Use the y coordinate to identify the line, independently of its indentation.
    NSUInteger glyph = [layout glyphIndexForPoint:local inTextContainer:self.textContainer];
    if (![layout isValidGlyphIndex:glyph]) return NSMakeRange(NSNotFound, 0);
    NSRect line = [layout lineFragmentRectForGlyphAtIndex:glyph effectiveRange:NULL];
    if (local.y < NSMinY(line) || local.y >= NSMaxY(line)) return NSMakeRange(NSNotFound, 0);
    return ParagraphAt(self.string, [layout characterIndexForGlyphAtIndex:glyph]);
}

- (NSUInteger)taskDragSourceAtPoint:(NSPoint)point {
    NSRange paragraph = [self taskDragParagraphNearPoint:point];
    if (paragraph.location != NSNotFound &&
        NSPointInRect(point, [self taskDragHandleForParagraph:paragraph origin:self.textContainerOrigin])) {
        return paragraph.location;
    }
    return NSNotFound;
}

- (NSUInteger)taskDropTargetAtPoint:(NSPoint)point insertAfter:(BOOL *)insertAfter {
    if (!NSPointInRect(point, self.visibleRect)) return NSNotFound;
    NSRange target = [self taskDragParagraphNearPoint:point];
    if (target.location == NSNotFound) return NSNotFound;

    NSRange source = ParagraphAt(self.string, self.draggedTaskLocation.unsignedIntegerValue);
    NSUInteger sourceLevel = [self listLevelForParagraph:source];
    // A drop over a descendant is a drop after its ancestor at the source item's level.
    BOOL overDescendant = NO;
    while (target.location > 0 &&
           (target.length ? NPListLevelAt(self.textStorage, target.location) : self.trailingListLevel) > sourceLevel) {
        target = ParagraphAt(self.string, target.location - 1);
        overDescendant = YES;
    }
    NSRect box = [self taskHitBoxForParagraph:target origin:self.textContainerOrigin];
    if (NSIsEmptyRect(box)) return NSNotFound;
    *insertAfter = overDescendant || point.y >= NSMidY(box);
    return target.location;
}

- (void)setTaskDropIndicator:(NSRect)line {
    if (NSEqualRects(line, _taskDropIndicator)) return;
    [self setNeedsDisplayInRect:_taskDropIndicator];
    _taskDropIndicator = line;
    [self setNeedsDisplayInRect:line];
}

- (BOOL)shouldAnimateTaskMoves {
    return self.window && !NSWorkspace.sharedWorkspace.accessibilityDisplayShouldReduceMotion;
}

- (NSRect)taskUnitBandAtLocation:(NSUInteger)location {
    NSString *text = self.string;
    NSRange paragraph = ParagraphAt(text, location);
    NSUInteger level = [self listLevelForParagraph:paragraph];
    NSUInteger end = NSMaxRange(paragraph);
    while (end < text.length) {
        NSRange child = ParagraphAt(text, end);
        if (!IsList([self semanticBlockForParagraph:child]) || [self listLevelForParagraph:child] <= level) break;
        end = NSMaxRange(child);
    }

    NSLayoutManager *layout = self.layoutManager;
    [layout ensureLayoutForCharacterRange:NSMakeRange(paragraph.location, end - paragraph.location)];
    NSRect first = paragraph.length ? [layout lineFragmentRectForGlyphAtIndex:[layout glyphIndexForCharacterAtIndex:paragraph.location]
                                                             effectiveRange:NULL] : [self trailingListLine];
    NSRect last = paragraph.length ? [layout lineFragmentRectForGlyphAtIndex:[layout glyphIndexForCharacterAtIndex:end - 1]
                                                            effectiveRange:NULL] : first;
    if (end == text.length && !ParagraphAt(text, end).length && IsList(self.trailingBlock) && self.trailingListLevel > level) {
        last = [self trailingListLine];
    }
    NSRect visible = self.visibleRect;
    return NSMakeRect(NSMinX(visible), self.textContainerOrigin.y + NSMinY(first), NSWidth(visible),
                      NSMaxY(last) - NSMinY(first));
}

- (void)stopIdleTaskTimer {
    if (self.taskGapStarted || self.taskMotionStarted) return;
    [self.taskAnimationTimer invalidate];
    self.taskAnimationTimer = nil;
}

- (void)startTaskTimer {
    if (self.taskAnimationTimer) return;
    __weak NPLiveEditor *editor = self;
    self.taskAnimationTimer = [NSTimer timerWithTimeInterval:1.0 / 60 repeats:YES block:^(NSTimer *timer) {
        NPLiveEditor *view = editor;
        if (!view) {
            [timer invalidate];
            return;
        }
        if (TaskEaseOut(view.taskGapStarted, TaskGapDuration) == 1) {
            view.previousTaskGapBand = view.taskGapBand;
            view.taskGapStarted = 0;
        }
        if (view.taskMotionStarted && TaskEaseOut(view.taskMotionStarted, TaskSettleDuration) == 1) {
            [view clearTaskMotion];
        }
        [view setNeedsDisplayInRect:view.visibleRect];
        [view stopIdleTaskTimer];
    }];
    [NSRunLoop.mainRunLoop addTimer:self.taskAnimationTimer forMode:NSRunLoopCommonModes];
}

- (void)clearTaskMotion {
    if (NSIsEmptyRect(self.taskMotionBand)) return;
    self.taskMotionBand = NSZeroRect;
    self.taskMotionNeighborBand = NSZeroRect;
    self.taskMotionOffset = 0;
    self.taskMotionNeighborOffset = 0;
    self.taskMotionStarted = 0;
    [self stopIdleTaskTimer];
    [self setNeedsDisplayInRect:self.visibleRect];
}

- (void)animateTaskAtLocation:(NSUInteger)location fromBand:(NSRect)original moveNeighbors:(BOOL)moveNeighbors {
    if (NSIsEmptyRect(original) || ![self shouldAnimateTaskMoves]) return;
    NSRect destination = [self taskUnitBandAtLocation:location];
    CGFloat offset = NSMinY(original) - NSMinY(destination);
    CGFloat visibleHeight = NSHeight(self.visibleRect);
    if (fabs(offset) < 0.5 || visibleHeight <= 0 || NSIsEmptyRect(destination)) return;
    self.taskMotionBand = destination;
    self.taskMotionOffset = MAX(-visibleHeight, MIN(visibleHeight, offset));
    if (moveNeighbors) {
        CGFloat start = offset > 0 ? NSMaxY(destination) : NSMinY(original);
        CGFloat end = offset > 0 ? NSMaxY(original) : NSMinY(destination);
        self.taskMotionNeighborBand = NSMakeRect(NSMinX(destination), start, NSWidth(destination), MAX(0, end - start));
        CGFloat rowHeight = MIN(visibleHeight, NSHeight(original));
        self.taskMotionNeighborOffset = offset > 0 ? -rowHeight : rowHeight;
    }
    self.taskMotionStarted = NSProcessInfo.processInfo.systemUptime;
    [self setNeedsDisplayInRect:self.visibleRect];
    [self startTaskTimer];
}

- (void)updateTaskGap:(NSRect)band {
    if (NSEqualRects(self.taskGapBand, band)) return;
    self.previousTaskGapBand = self.taskGapBand;
    self.taskGapBand = band;
    self.taskGapStarted = NSProcessInfo.processInfo.systemUptime;
    [self startTaskTimer];
}

- (void)clearTaskDrag {
    if (!NSIsEmptyRect(self.taskDragBand)) [self setNeedsDisplayInRect:self.visibleRect];
    self.draggedTaskLocation = nil;
    self.taskDropParagraph = NSNotFound;
    self.taskDropIndicator = NSZeroRect;
    self.taskDragBand = NSZeroRect;
    self.taskDragOffset = 0;
    self.taskGapBand = NSZeroRect;
    self.previousTaskGapBand = NSZeroRect;
    self.taskGapStarted = 0;
    [self stopIdleTaskTimer];
}

- (void)showTaskDropAtPoint:(NSPoint)point {
    BOOL after = NO;
    NSUInteger target = [self taskDropTargetAtPoint:point insertAfter:&after];
    if (target == self.taskDropParagraph && after == self.taskDropAfter) return;
    self.taskDropParagraph = target;
    self.taskDropAfter = after;
    self.taskDropIndicator = NSZeroRect;
    if (target == NSNotFound) {
        [self updateTaskGap:NSZeroRect];
        return;
    }

    NSUInteger source = self.draggedTaskLocation.unsignedIntegerValue;
    NSUInteger boundary = NSNotFound;
    NSRange range, selection;
    NPBlockStyle trailing;
    NSUInteger level;
    NPTaskListByMoving(self.textStorage, self.trailingBlock, self.trailingListLevel, self.selectedRange,
                       source, target, after, self.sortCompletedTasks, &range, &selection, &trailing, &level, &boundary);
    if (boundary == NSNotFound) {
        [self updateTaskGap:NSZeroRect];
        return;
    }
    NSLayoutManager *layout = self.layoutManager;
    NSRect fragment;
    if (target == self.string.length) {
        fragment = [self trailingListLine];
    } else {
        NSUInteger glyph = [layout glyphIndexForCharacterAtIndex:after ? boundary - 1 : boundary];
        fragment = [layout lineFragmentRectForGlyphAtIndex:glyph effectiveRange:NULL];
    }
    CGFloat y = self.textContainerOrigin.y + (after ? NSMaxY(fragment) : NSMinY(fragment));
    NSRect dragged = self.taskDragBand;
    if (!NSIsEmptyRect(dragged)) {
        CGFloat start = MIN(y, NSMaxY(dragged));
        CGFloat end = MAX(y, NSMinY(dragged));
        [self updateTaskGap:NSMakeRect(NSMinX(dragged), start, NSWidth(dragged), MAX(0, end - start))];
        return;
    }
    NSRect handle = [self taskDragHandleForParagraph:ParagraphAt(self.string, source) origin:self.textContainerOrigin];
    CGFloat left = MAX(NSMinX(self.visibleRect), NSMinX(handle));
    CGFloat width = MAX(0, NSMaxX(self.visibleRect) - left - 10);
    self.taskDropIndicator = NSMakeRect(left, y - 1, width, 2);
}

- (void)addTaskCursorRectForParagraph:(NSRange)paragraph origin:(NSPoint)origin visibleRect:(NSRect)visible {
    NSRect box = NSIntersectionRect(visible, [self taskHitBoxForParagraph:paragraph origin:origin]);
    if (!NSIsEmptyRect(box)) [self addCursorRect:box cursor:NSCursor.arrowCursor];
    NSRect handle = NSIntersectionRect(visible, [self taskDragHandleForParagraph:paragraph origin:origin]);
    if (!NSIsEmptyRect(handle)) [self addCursorRect:handle cursor:NSCursor.openHandCursor];
}

- (void)resetCursorRects {
    [super resetCursorRects];
    NSLayoutManager *layout = self.layoutManager;
    NSTextContainer *container = self.textContainer;
    NSRect visible = self.visibleRect;
    if (!self.checkboxesEnabled || !layout || !container || NSIsEmptyRect(visible)) return;

    NSPoint origin = self.textContainerOrigin;
    NSString *text = self.string;
    // Markers sit beside the text, so use the full line width for the visible vertical band.
    NSRect band = NSMakeRect(0, NSMinY(visible) - origin.y - 2, NSWidth(self.bounds), NSHeight(visible) + 4);
    NSRange glyphs = [layout glyphRangeForBoundingRect:band inTextContainer:container];
    if (glyphs.length) {
        NSRange characters = [layout characterRangeForGlyphRange:glyphs actualGlyphRange:NULL];
        NSUInteger position = ParagraphAt(text, characters.location).location;
        while (position < text.length && position < NSMaxRange(characters)) {
            NSRange paragraph = ParagraphAt(text, position);
            [self addTaskCursorRectForParagraph:paragraph origin:origin visibleRect:visible];
            position = NSMaxRange(paragraph);
        }
    }
    NSRange trailing = ParagraphAt(text, text.length);
    if (!trailing.length) [self addTaskCursorRectForParagraph:trailing origin:origin visibleRect:visible];
}

- (BOOL)setTaskControlCursorAtPoint:(NSPoint)point {
    NSCursor *cursor = nil;
    if (self.checkboxesEnabled && [self checkboxHitRectContainsPoint:point]) cursor = NSCursor.arrowCursor;
    else if ([self taskDragSourceAtPoint:point] != NSNotFound) cursor = NSCursor.openHandCursor;
    self.showingTaskControlCursor = cursor != nil;
    [cursor set];
    return self.showingTaskControlCursor;
}

- (BOOL)ignoresCoveredCursorEvent:(NSEvent *)event {
    if (!NPWindowPointUsesArrowCursor(self.window, event.locationInWindow)) return NO;
    self.showingTaskControlCursor = NO;
    return YES;
}

- (void)cursorUpdate:(NSEvent *)event {
    if ([self ignoresCoveredCursorEvent:event]) return;
    NSPoint point = [self convertPoint:event.locationInWindow fromView:nil];
    if (![self setTaskControlCursorAtPoint:point]) [super cursorUpdate:event];
}

- (void)mouseMoved:(NSEvent *)event {
    if ([self ignoresCoveredCursorEvent:event]) return;
    BOOL wasOverTaskControl = self.showingTaskControlCursor;
    [super mouseMoved:event];
    // Cursor-update events can skip transitions inside the text view's tracking area.
    NSPoint point = [self convertPoint:event.locationInWindow fromView:nil];
    if (![self setTaskControlCursorAtPoint:point] && wasOverTaskControl &&
        (NSCursor.currentCursor == NSCursor.arrowCursor || NSCursor.currentCursor == NSCursor.openHandCursor) &&
        NSPointInRect(point, self.visibleRect)) {
        [NSCursor.IBeamCursor set];
    }
}

- (void)setFrameSize:(NSSize)newSize {
    NSSize previous = self.frame.size;
    BOOL sizeChanged = !NSEqualSizes(previous, newSize);
    if (previous.width != newSize.width) {
        [self clearTaskDrag];
        [self clearTaskMotion];
    }
    [super setFrameSize:newSize];
    if (sizeChanged && self.checkboxesEnabled) [self.window invalidateCursorRectsForView:self];
}

- (void)viewDidMoveToWindow {
    [super viewDidMoveToWindow];
    if (!self.window) {
        [self clearTaskDrag];
        [self clearTaskMotion];
    }
    [self checkOpenNoteSpelling];
}

- (NSMenu *)menuForEvent:(NSEvent *)event {
    NSMenu *menu = [super menuForEvent:event];
    // Notepad's setting applies to every tab. Keep native suggestions and explicit corrections.
    RemoveSpellingToggles(menu);
    return menu;
}

- (void)mouseDown:(NSEvent *)event {
    [self clearTaskMotion];
    NSPoint point = [self convertPoint:event.locationInWindow fromView:nil];
    NSUInteger grip = [self taskDragSourceAtPoint:point];
    if (grip != NSNotFound && self.isEditable && !self.hasMarkedText && event.clickCount == 1) {
        [self clearTaskDrag];
        self.draggedTaskLocation = @(grip);
        self.taskDragStart = point.y;
        [NSCursor.closedHandCursor set];
        return;
    }
    NSPoint origin = self.textContainerOrigin;
    if (self.checkboxesEnabled && event.clickCount == 1 && [self toggleTaskAtPoint:point origin:origin]) return;
    [super mouseDown:event];
}

- (void)mouseDragged:(NSEvent *)event {
    if (!self.draggedTaskLocation) {
        [super mouseDragged:event];
        return;
    }
    [self autoscroll:event];
    if (!self.draggedTaskLocation) return;
    NSPoint point = [self convertPoint:event.locationInWindow fromView:nil];
    if ([self shouldAnimateTaskMoves]) {
        if (NSIsEmptyRect(self.taskDragBand)) {
            self.taskDragBand = [self taskUnitBandAtLocation:self.draggedTaskLocation.unsignedIntegerValue];
        }
        self.taskDragOffset = point.y - self.taskDragStart;
        [self setNeedsDisplayInRect:self.visibleRect];
    }
    [self showTaskDropAtPoint:point];
}

- (void)mouseUp:(NSEvent *)event {
    if (!self.draggedTaskLocation) {
        [super mouseUp:event];
        return;
    }
    NSPoint point = [self convertPoint:event.locationInWindow fromView:nil];
    BOOL after = NO;
    NSUInteger target = [self taskDropTargetAtPoint:point insertAfter:&after];
    NSUInteger source = self.draggedTaskLocation.unsignedIntegerValue;
    NSRect lifted = NSOffsetRect(self.taskDragBand, 0, self.taskDragOffset);
    [self clearTaskDrag];
    if (![self setTaskControlCursorAtPoint:point]) {
        NSCursor *cursor = NSPointInRect(point, self.visibleRect) ? NSCursor.IBeamCursor : NSCursor.arrowCursor;
        [cursor set];
    }

    NSUInteger destination = source;
    if (target != NSNotFound) {
        NPBlockStyle trailing = self.trailingBlock;
        NSUInteger level = self.trailingListLevel;
        NSRange selection = self.selectedRange;
        NSRange range = NSMakeRange(0, 0);
        NSUInteger movedLocation;
        NSAttributedString *replacement = NPTaskListByMovingWithLocation(self.textStorage, trailing, level, selection,
            source, target, after, self.sortCompletedTasks, &range, &selection, &trailing, &level, NULL, &movedLocation);
        if (replacement && [self replaceRange:range withAttributedText:replacement trailingBlock:trailing listLevel:level
                                    selection:selection actionName:@"Reorder Checklist Item"]) {
            destination = movedLocation;
        }
    }
    [self animateTaskAtLocation:destination fromBand:lifted moveNeighbors:NO];
}

- (BOOL)toggleTaskAtPoint:(NSPoint)point origin:(NSPoint)origin {
    NSRange paragraph = [self taskParagraphAtPoint:point origin:origin];
    if (paragraph.location == NSNotFound) return NO;
    [self toggleTaskInParagraph:paragraph];
    return YES;
}

@end
