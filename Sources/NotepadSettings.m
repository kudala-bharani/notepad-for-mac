#import "NotepadSettings.h"
#import "EditorTypography.h"
#import "NotepadShortcuts.h"
#import "ReleaseNotes.h"
#import "SettingsSearchField.h"
#include <math.h>

NSString *const NPThemeDefaultsKey = @"NotepadTheme";
NSString *const NPEditorTransparencyDefaultsKey = @"NotepadEditorTransparency";
NSString *const NPTextSizeDefaultsKey = @"NotepadTextSize";
NSString *const NPFontDefaultsKey = @"NotepadFont";
NSString *const NPMarkdownDefaultsKey = @"NotepadMarkdown";
NSString *const NPCheckboxesDefaultsKey = @"NotepadCheckboxes";
NSString *const NPSortCompletedDefaultsKey = @"NotepadSortCompleted";
NSString *const NPReorderChecklistItemsDefaultsKey = @"NotepadReorderChecklistItems";
NSString *const NPRestoreTabsDefaultsKey = @"NotepadRestoreTabs";
NSString *const NPSuggestFilenamesDefaultsKey = @"NotepadSuggestFilenames";
NSString *const NPExportNotesDefaultsKey = @"NotepadExportNotes";
NSString *const NPAutoHideTabsDefaultsKey = @"NotepadAutoHideTabs";
NSString *const NPAlwaysOnTopDefaultsKey = @"NotepadAlwaysOnTop";
NSString *const NPShowTabsInSidebarDefaultsKey = @"NotepadShowTabsInSidebar";
NSString *const NPDragToReorderTabsDefaultsKey = @"NotepadDragToReorderTabs";
NSString *const NPPinTabsDefaultsKey = @"NotepadPinTabs";
NSString *const NPDuplicateTabsDefaultsKey = @"NotepadDuplicateTabs";
NSString *const NPRenameTabsDefaultsKey = @"NotepadRenameTabs";
NSString *const NPSearchAcrossNotesDefaultsKey = @"NotepadSearchAcrossNotes";
NSString *const NPSpellCheckDefaultsKey = @"NotepadSpellCheck";
NSString *const NPClickablePastedURLsDefaultsKey = @"NotepadClickablePastedURLs";
NSString *const NPLineNumbersDefaultsKey = @"NotepadLineNumbers";
NSString *const NPTextCountDefaultsKey = @"NotepadTextCount";
NSString *const NPInsertDateTimeDefaultsKey = @"NotepadInsertDateTime";
NSString *const NPKanbanEnabledDefaultsKey = @"NotepadKanbanEnabled";

static NSString *const NPLegacyCustomThemeEnabledDefaultsKey = @"NotepadCustomThemeEnabled";
static NSString *const NPLegacyCustomThemeTransparencyDefaultsKey = @"NotepadCustomThemeTransparency";
static const CGFloat NPEditorMaximumTransparency = 0.65;

NPTheme NPPreferredTheme(NSUserDefaults *defaults) {
    NSInteger theme = [defaults integerForKey:NPThemeDefaultsKey];
    // Value 3 was the former Paper theme. It now uses the system appearance.
    return theme >= NPThemeSystem && theme <= NPThemeDark ? (NPTheme)theme : NPThemeSystem;
}

static CGFloat ConstrainEditorTransparency(CGFloat value) {
    return isfinite(value) ? MAX(0, MIN(value, NPEditorMaximumTransparency)) : 0;
}

static CGFloat EditorTransparencyFromPreference(id stored) {
    return [stored isKindOfClass:NSNumber.class] ? ConstrainEditorTransparency([stored doubleValue]) : 0;
}

CGFloat NPEditorTransparency(NSUserDefaults *defaults) {
    return EditorTransparencyFromPreference([defaults objectForKey:NPEditorTransparencyDefaultsKey]);
}

static id StoredFontChoice(NSUserDefaults *defaults) {
    id choice = [defaults objectForKey:NPFontDefaultsKey];
    if ([choice isEqual:@(NPFontComicSans)]) {
        // Earlier versions stored Comic Sans as a number instead of its family name.
        NSString *name = NPComicSansFontName();
        NSFont *font = name ? [NSFont fontWithName:name size:NPDefaultEditorTextSize()] : nil;
        return font.familyName ?: @(NPFontSystem);
    }
    return choice ?: @(NPFontSystem);
}

NSString *NPPreferredEditorFontName(NSUserDefaults *defaults) {
    id choice = StoredFontChoice(defaults);
    if ([choice isEqual:@(NPFontMonospaced)]) return nil;
    if (![choice isKindOfClass:NSString.class]) return @"";
    NSFont *font = [NSFontManager.sharedFontManager fontWithFamily:choice traits:0 weight:5 size:NPDefaultEditorTextSize()];
    return font.fontName ?: @"";
}

void NPRegisterSettingsDefaults(NSUserDefaults *defaults) {
    id legacyTransparency = [defaults objectForKey:NPLegacyCustomThemeTransparencyDefaultsKey];
    if (legacyTransparency && ![defaults objectForKey:NPEditorTransparencyDefaultsKey]) {
        // The old setting only affected the editor when the custom theme was on.
        CGFloat value = [defaults boolForKey:NPLegacyCustomThemeEnabledDefaultsKey] ?
            EditorTransparencyFromPreference(legacyTransparency) : 0;
        [defaults setDouble:value forKey:NPEditorTransparencyDefaultsKey];
    }

    [defaults registerDefaults:@{
        NPThemeDefaultsKey: @(NPThemeSystem),
        NPTextSizeDefaultsKey: @(NPDefaultEditorTextSize()),
        NPFontDefaultsKey: @(NPFontSystem),
        NPMarkdownDefaultsKey: @NO,
        NPCheckboxesDefaultsKey: @NO,
        NPSortCompletedDefaultsKey: @NO,
        NPReorderChecklistItemsDefaultsKey: @NO,
        NPRestoreTabsDefaultsKey: @YES,
        NPSuggestFilenamesDefaultsKey: @NO,
        NPExportNotesDefaultsKey: @NO,
        NPAutoHideTabsDefaultsKey: @NO,
        NPAlwaysOnTopDefaultsKey: @NO,
        NPShowTabsInSidebarDefaultsKey: @NO,
        NPDragToReorderTabsDefaultsKey: @YES,
        NPPinTabsDefaultsKey: @NO,
        NPDuplicateTabsDefaultsKey: @NO,
        NPRenameTabsDefaultsKey: @NO,
        NPSearchAcrossNotesDefaultsKey: @NO,
        NPSpellCheckDefaultsKey: @NO,
        NPClickablePastedURLsDefaultsKey: @NO,
        NPLineNumbersDefaultsKey: @NO,
        NPTextCountDefaultsKey: @NO,
        NPInsertDateTimeDefaultsKey: @NO,
        NPKanbanEnabledDefaultsKey: @NO,
    }];
}

static void FillView(NSView *view, NSView *container) {
    view.translatesAutoresizingMaskIntoConstraints = NO;
    [NSLayoutConstraint activateConstraints:@[
        [view.topAnchor constraintEqualToAnchor:container.topAnchor],
        [view.leadingAnchor constraintEqualToAnchor:container.leadingAnchor],
        [view.bottomAnchor constraintEqualToAnchor:container.bottomAnchor],
        [view.trailingAnchor constraintEqualToAnchor:container.trailingAnchor],
    ]];
}

// Neutral tones match the native appearance used by the tab and window chrome.
static NSColor *SettingsColor(CGFloat light, CGFloat dark) {
    return [NSColor colorWithName:nil dynamicProvider:^NSColor *(NSAppearance *appearance) {
        NSString *match = [appearance bestMatchFromAppearancesWithNames:@[NSAppearanceNameAqua, NSAppearanceNameDarkAqua]];
        return [NSColor colorWithWhite:[match isEqualToString:NSAppearanceNameDarkAqua] ? dark : light alpha:1];
    }];
}

static NSColor *SettingsCanvasColor(void) {
    return SettingsColor(1, 0.11);
}

static NSColor *SettingsInkColor(void) {
    return SettingsColor(0.09, 0.93);
}

static NSColor *SettingsMutedColor(void) {
    return SettingsColor(0.41, 0.63);
}

static NSColor *SettingsDividerColor(void) {
    return SettingsColor(0.91, 0.20);
}

static NSColor *SettingsHoverColor(void) {
    return SettingsColor(0.965, 0.15);
}

static NSBox *SettingsSurface(NSColor *color, CGFloat radius) {
    NSBox *box = [[NSBox alloc] initWithFrame:NSZeroRect];
    box.boxType = NSBoxCustom;
    box.borderWidth = 0;
    box.contentViewMargins = NSZeroSize;
    box.fillColor = color;
    box.cornerRadius = radius;
    return box;
}

static NSImageView *SettingsSymbol(NSString *name, CGFloat size) {
    NSImage *image = [NSImage imageWithSystemSymbolName:name accessibilityDescription:nil];
    NSImageSymbolConfiguration *configuration = [NSImageSymbolConfiguration configurationWithPointSize:size
                                                                                                 weight:NSFontWeightMedium];
    NSImageView *icon = [NSImageView imageViewWithImage:[image imageWithSymbolConfiguration:configuration]];
    icon.contentTintColor = SettingsMutedColor();
    icon.accessibilityElement = NO;
    return icon;
}

static NSView *SettingsSymbolTile(NSString *name) {
    NSBox *tile = SettingsSurface(SettingsColor(0.937, 0.175), 7);
    NSImageView *icon = SettingsSymbol(name, 12);
    icon.contentTintColor = [SettingsInkColor() colorWithAlphaComponent:0.78];
    icon.translatesAutoresizingMaskIntoConstraints = NO;
    [tile.contentView addSubview:icon];
    [NSLayoutConstraint activateConstraints:@[
        [tile.widthAnchor constraintEqualToConstant:26],
        [tile.heightAnchor constraintEqualToConstant:26],
        [icon.centerXAnchor constraintEqualToAnchor:tile.contentView.centerXAnchor],
        [icon.centerYAnchor constraintEqualToAnchor:tile.contentView.centerYAnchor],
    ]];
    return tile;
}

@interface NPSettingsToggle : NSButton
@end

@implementation NPSettingsToggle
- (instancetype)initWithFrame:(NSRect)frame {
    self = [super initWithFrame:frame];
    if (self) {
        [self setButtonType:NSButtonTypePushOnPushOff];
        self.bordered = NO;
        self.title = @"";
        self.focusRingType = NSFocusRingTypeExterior;
    }
    return self;
}

- (NSSize)intrinsicContentSize { return NSMakeSize(30, 26); }

- (void)setState:(NSControlStateValue)state {
    BOOL changed = state != self.state;
    [super setState:state];
    [self setNeedsDisplay:YES];
    if (changed) NSAccessibilityPostNotification(self, NSAccessibilityValueChangedNotification);
}

- (NSRect)trackRect {
    return NSMakeRect(NSMidX(self.bounds) - 15, NSMidY(self.bounds) - 9, 30, 18);
}

- (void)drawRect:(NSRect)dirtyRect {
    NSRect track = [self trackRect];
    BOOL on = self.state == NSControlStateValueOn;
    CGFloat opacity = self.enabled ? 1 : 0.5;
    NSColor *fill = on ? SettingsInkColor() : SettingsColor(0.83, 0.32);
    [[fill colorWithAlphaComponent:opacity] setFill];
    [[NSBezierPath bezierPathWithRoundedRect:track xRadius:9 yRadius:9] fill];

    CGFloat edge = on ? NSMaxX(track) - 16 : NSMinX(track) + 2;
    [NSGraphicsContext saveGraphicsState];
    NSShadow *shadow = [[NSShadow alloc] init];
    shadow.shadowColor = [NSColor.blackColor colorWithAlphaComponent:0.18 * opacity];
    shadow.shadowOffset = NSMakeSize(0, -1);
    shadow.shadowBlurRadius = 1.5;
    [shadow set];
    [[SettingsCanvasColor() colorWithAlphaComponent:opacity] setFill];
    [[NSBezierPath bezierPathWithOvalInRect:NSMakeRect(edge, NSMinY(track) + 2, 14, 14)] fill];
    [NSGraphicsContext restoreGraphicsState];
}

- (void)drawFocusRingMask {
    [[NSBezierPath bezierPathWithRoundedRect:[self trackRect] xRadius:9 yRadius:9] fill];
}

- (NSRect)focusRingMaskBounds { return [self trackRect]; }
- (NSString *)accessibilityRole { return NSAccessibilityCheckBoxRole; }
- (NSString *)accessibilitySubrole { return NSAccessibilitySwitchSubrole; }
- (id)accessibilityValue { return @(self.state == NSControlStateValueOn); }
@end

@interface NPSettingsRow : NSStackView
@property (nonatomic, copy) NSString *settingTitle;
@property (nonatomic, copy) NSString *settingDetail;
@property (nonatomic, weak) NSTextField *detailLabel;
@property (nonatomic, weak) NSView *home;
@property (nonatomic) BOOL highlighted;
@property (nonatomic) BOOL alignsControlTrailing;
@property (nonatomic, strong) NSLayoutConstraint *compactLabelWidth;
- (void)setUsesStackedLayout:(BOOL)stacked;
@end

@implementation NPSettingsRow
- (void)setUsesStackedLayout:(BOOL)stacked {
    self.compactLabelWidth.active = NO;
    self.orientation = stacked ? NSUserInterfaceLayoutOrientationVertical : NSUserInterfaceLayoutOrientationHorizontal;
    NSLayoutAttribute stackedAlignment = self.alignsControlTrailing ? NSLayoutAttributeTrailing : NSLayoutAttributeLeading;
    self.alignment = stacked ? stackedAlignment : NSLayoutAttributeCenterY;
    self.compactLabelWidth.active = stacked;
}

- (void)setHighlighted:(BOOL)highlighted {
    _highlighted = highlighted;
    self.identifier = highlighted ? @"NotepadSettingsHighlightedRow" : nil;
    self.needsDisplay = YES;
}

- (void)drawRect:(NSRect)dirtyRect {
    [super drawRect:dirtyRect];
    if (!self.highlighted) return;
    [SettingsHoverColor() setFill];
    [[NSBezierPath bezierPathWithRoundedRect:NSInsetRect(self.bounds, 2, 2) xRadius:8 yRadius:8] fill];
}
@end

static NPSettingsRow *SettingsRow(NSString *symbol, NSString *title, NSString *detail, NSView *control) {
    NSTextField *label = [NSTextField wrappingLabelWithString:title];
    label.font = [NSFont systemFontOfSize:13];
    label.textColor = SettingsInkColor();
    label.accessibilityElement = NO;
    NSTextField *description = [NSTextField wrappingLabelWithString:detail];
    description.font = [NSFont systemFontOfSize:11.5];
    description.textColor = SettingsMutedColor();
    description.accessibilityElement = NO;
    description.hidden = !detail.length;

    NSStackView *labels = [NSStackView stackViewWithViews:@[label, description]];
    labels.orientation = NSUserInterfaceLayoutOrientationVertical;
    labels.alignment = NSLayoutAttributeLeading;
    labels.spacing = 2;
    for (NSView *text in labels.arrangedSubviews) {
        [text setContentCompressionResistancePriority:NSLayoutPriorityDefaultLow
                                      forOrientation:NSLayoutConstraintOrientationHorizontal];
        [text.widthAnchor constraintEqualToAnchor:labels.widthAnchor].active = YES;
    }
    [control setContentCompressionResistancePriority:NSLayoutPriorityRequired
                                      forOrientation:NSLayoutConstraintOrientationHorizontal];
    [control setContentHuggingPriority:NSLayoutPriorityDefaultHigh
                        forOrientation:NSLayoutConstraintOrientationHorizontal];
    control.accessibilityLabel = title;
    control.accessibilityHelp = detail;
    if ([control isKindOfClass:NSControl.class]) ((NSControl *)control).controlSize = NSControlSizeSmall;

    NSStackView *textGroup = [NSStackView stackViewWithViews:symbol.length ? @[SettingsSymbolTile(symbol), labels] : @[labels]];
    textGroup.alignment = NSLayoutAttributeCenterY;
    textGroup.spacing = 12;

    NPSettingsRow *row = [NPSettingsRow stackViewWithViews:@[textGroup, control]];
    row.compactLabelWidth = [textGroup.widthAnchor constraintEqualToAnchor:row.widthAnchor constant:-28];
    row.settingTitle = title;
    row.settingDetail = detail;
    row.detailLabel = description;
    row.alignment = NSLayoutAttributeCenterY;
    row.distribution = NSStackViewDistributionFill;
    row.edgeInsets = NSEdgeInsetsMake(10, 14, 10, 14);
    row.spacing = 12;
    [row.heightAnchor constraintGreaterThanOrEqualToConstant:52].active = YES;
    return row;
}

@interface NPShortcutRecorder : NSButton
@property (nonatomic, copy) void (^focusEnded)(NPShortcutRecorder *recorder);
@end

@implementation NPShortcutRecorder
- (BOOL)acceptsFirstResponder { return self.enabled; }

- (BOOL)resignFirstResponder {
    BOOL resigned = [super resignFirstResponder];
    if (resigned && self.focusEnded) self.focusEnded(self);
    return resigned;
}

- (void)viewWillMoveToWindow:(NSWindow *)newWindow {
    if (self.window && self.window != newWindow && self.focusEnded) self.focusEnded(self);
    [super viewWillMoveToWindow:newWindow];
}
@end

@interface NPSettingsShortcutControls : NSStackView
@property (nonatomic, strong) NPShortcut *shortcut;
@property (nonatomic, strong) NPShortcutRecorder *recorder;
@property (nonatomic, strong) NSButton *restoreButton;
@property (nonatomic, strong) NSTextField *readOnlyBinding;
@property (nonatomic, weak) NPSettingsRow *row;
@end

@implementation NPSettingsShortcutControls
@end

static NSView *SettingsRowSlot(NPSettingsRow *row) {
    NSView *slot = [[NSView alloc] initWithFrame:NSZeroRect];
    [slot addSubview:row];
    FillView(row, slot);
    return slot;
}

static NSBox *SettingsCard(NSArray<NSView *> *rows) {
    NSStackView *stack = [NSStackView stackViewWithViews:@[]];
    stack.orientation = NSUserInterfaceLayoutOrientationVertical;
    stack.distribution = NSStackViewDistributionFill;
    stack.spacing = 0;
    for (NSView *row in rows) {
        if (stack.arrangedSubviews.count) {
            NSBox *line = SettingsSurface(SettingsDividerColor(), 0);
            [stack addArrangedSubview:line];
            [line.heightAnchor constraintEqualToConstant:1].active = YES;
        }
        [stack addArrangedSubview:row];
    }
    for (NSView *view in stack.arrangedSubviews) {
        [view.widthAnchor constraintEqualToAnchor:stack.widthAnchor].active = YES;
    }

    NSBox *group = SettingsSurface(SettingsCanvasColor(), 11);
    group.borderWidth = 1;
    group.borderColor = SettingsDividerColor();
    NSView *content = group.contentView;
    FillView(content, group);
    [content addSubview:stack];
    FillView(stack, content);
    return group;
}

@interface NPSettingsGroup : NSStackView
@property (nonatomic, copy) NSString *title;
@property (nonatomic, copy) NSString *symbol;
@property (nonatomic, copy) NSArray<NPSettingsRow *> *rows;
@end

@implementation NPSettingsGroup
@end

static NSView *SettingsGroupCaption(NSString *title, NSString *symbol) {
    NSTextField *heading = [NSTextField labelWithString:title.uppercaseString];
    heading.attributedStringValue = [[NSAttributedString alloc] initWithString:title.uppercaseString attributes:@{
        NSFontAttributeName: [NSFont systemFontOfSize:10.5 weight:NSFontWeightSemibold],
        NSForegroundColorAttributeName: [SettingsInkColor() colorWithAlphaComponent:0.62],
        NSKernAttributeName: @0.5,
    }];
    heading.accessibilityLabel = title;
    NSImageView *icon = SettingsSymbol(symbol, 10.5);
    icon.symbolConfiguration = [NSImageSymbolConfiguration configurationWithPointSize:10.5 weight:NSFontWeightSemibold];
    icon.contentTintColor = [SettingsInkColor() colorWithAlphaComponent:0.62];
    NSStackView *caption = [NSStackView stackViewWithViews:@[icon, heading]];
    caption.alignment = NSLayoutAttributeCenterY;
    caption.edgeInsets = NSEdgeInsetsMake(0, 2, 0, 0);
    caption.spacing = 6;
    return caption;
}

static NPSettingsGroup *SettingsGroup(NSString *title, NSString *symbol, NSArray<NPSettingsRow *> *rows) {
    NSMutableArray<NSView *> *slots = [NSMutableArray arrayWithCapacity:rows.count];
    for (NPSettingsRow *row in rows) {
        NSView *slot = SettingsRowSlot(row);
        row.home = slot;
        [slots addObject:slot];
    }
    NSBox *card = SettingsCard(slots);

    NSView *caption = SettingsGroupCaption(title, symbol);
    NPSettingsGroup *section = [NPSettingsGroup stackViewWithViews:@[caption, card]];
    section.title = title;
    section.symbol = symbol;
    section.rows = rows;
    section.orientation = NSUserInterfaceLayoutOrientationVertical;
    section.alignment = NSLayoutAttributeLeading;
    section.spacing = 8;
    [card.widthAnchor constraintEqualToAnchor:section.widthAnchor].active = YES;
    return section;
}

static void StyleSettingsCategory(NSTableCellView *cell, BOOL selected, BOOL hovered) {
    NSColor *color = selected ? SettingsInkColor() :
        hovered ? [SettingsInkColor() colorWithAlphaComponent:0.75] : SettingsMutedColor();
    cell.textField.font = [NSFont systemFontOfSize:13 weight:selected ? NSFontWeightMedium : NSFontWeightRegular];
    cell.textField.textColor = color;
    cell.imageView.contentTintColor = color;
}

@interface NPSettingsCategoryRow : NSTableRowView
@property (nonatomic) BOOL showingSearchCounts;
@property (nonatomic, readonly) BOOL hovered;
@end

@implementation NPSettingsCategoryRow {
    NSTrackingArea *_hoverArea;
}

- (void)updateTrackingAreas {
    [super updateTrackingAreas];
    if (_hoverArea) [self removeTrackingArea:_hoverArea];
    _hoverArea = [[NSTrackingArea alloc] initWithRect:NSZeroRect
                                           options:NSTrackingMouseEnteredAndExited | NSTrackingActiveInKeyWindow |
                                                   NSTrackingInVisibleRect
                                             owner:self userInfo:nil];
    [self addTrackingArea:_hoverArea];
}

- (void)updateHover:(BOOL)hovered {
    _hovered = hovered;
    NSTableCellView *cell = [self viewAtColumn:0];
    if (cell) StyleSettingsCategory(cell, self.selected && !self.showingSearchCounts, hovered);
    self.needsDisplay = YES;
}

- (void)mouseEntered:(NSEvent *)event { [self updateHover:YES]; }
- (void)mouseExited:(NSEvent *)event { [self updateHover:NO]; }

- (void)drawBackgroundInRect:(NSRect)dirtyRect {
    [super drawBackgroundInRect:dirtyRect];
    if (!self.hovered || (self.selected && !self.showingSearchCounts)) return;
    NSRect row = NSInsetRect(self.bounds, 8, 0);
    [SettingsHoverColor() setFill];
    [[NSBezierPath bezierPathWithRoundedRect:row xRadius:8 yRadius:8] fill];
}

- (void)drawSelectionInRect:(NSRect)dirtyRect {
    if (self.showingSearchCounts) return;
    NSRect selection = NSInsetRect(self.bounds, 8, 0);
    [SettingsCanvasColor() setFill];
    [[NSBezierPath bezierPathWithRoundedRect:selection xRadius:8 yRadius:8] fill];
}

- (NSBackgroundStyle)interiorBackgroundStyle { return NSBackgroundStyleNormal; }
@end

@interface NPSettingsDocumentView : NSView
@end

@implementation NPSettingsDocumentView
- (BOOL)isFlipped { return YES; }
@end

static void CenterSettingsColumn(NSView *column, NSView *container) {
    NSLayoutConstraint *preferredWidth = [column.widthAnchor constraintEqualToAnchor:container.widthAnchor constant:-48];
    // Fit inside the space left by the window and its note sidebar.
    preferredWidth.priority = NSLayoutPriorityWindowSizeStayPut - 2;
    [NSLayoutConstraint activateConstraints:@[
        [column.centerXAnchor constraintEqualToAnchor:container.centerXAnchor],
        [column.widthAnchor constraintLessThanOrEqualToConstant:552],
        preferredWidth,
    ]];
}

static NSScrollView *SettingsColumnScrollView(NSArray<NSView *> *groups) {
    NSScrollView *scroll = [[NSScrollView alloc] initWithFrame:NSZeroRect];
    scroll.hasVerticalScroller = YES;
    scroll.scrollerStyle = NSScrollerStyleOverlay;
    scroll.autohidesScrollers = YES;
    scroll.backgroundColor = SettingsCanvasColor();
    NSView *document = [[NPSettingsDocumentView alloc] initWithFrame:NSZeroRect];
    document.translatesAutoresizingMaskIntoConstraints = NO;
    scroll.documentView = document;
    NSStackView *body = [NSStackView stackViewWithViews:groups];
    body.orientation = NSUserInterfaceLayoutOrientationVertical;
    body.alignment = NSLayoutAttributeLeading;
    body.distribution = NSStackViewDistributionFill;
    body.spacing = 22;
    [document addSubview:body];
    CenterSettingsColumn(body, document);
    [NSLayoutConstraint activateConstraints:@[
        [document.widthAnchor constraintEqualToAnchor:scroll.contentView.widthAnchor],
        [body.topAnchor constraintEqualToAnchor:document.topAnchor],
        [body.bottomAnchor constraintEqualToAnchor:document.bottomAnchor constant:-24],
    ]];
    for (NSView *group in groups) [group.widthAnchor constraintEqualToAnchor:body.widthAnchor].active = YES;
    return scroll;
}

static const CGFloat SettingsWideHeadingInset = 44;
static const CGFloat SettingsCompactHeadingInset = 18;

static NSView *SettingsPage(NSView *heading, NSScrollView *scroll, NSLayoutConstraint **headingTop) {
    NSView *page = [[NSView alloc] initWithFrame:NSZeroRect];
    for (NSView *view in @[heading, scroll]) {
        view.translatesAutoresizingMaskIntoConstraints = NO;
        [page addSubview:view];
    }
    CenterSettingsColumn(heading, page);
    *headingTop = [heading.topAnchor constraintEqualToAnchor:page.topAnchor constant:SettingsWideHeadingInset];
    [NSLayoutConstraint activateConstraints:@[
        *headingTop,
        [scroll.topAnchor constraintEqualToAnchor:heading.bottomAnchor constant:18],
        [scroll.leadingAnchor constraintEqualToAnchor:page.leadingAnchor],
        [scroll.trailingAnchor constraintEqualToAnchor:page.trailingAnchor],
        [scroll.bottomAnchor constraintEqualToAnchor:page.bottomAnchor],
    ]];
    return page;
}

// Each category owns its controls and scroll position for the life of the Settings tab.
@interface NPSettingsSection : NSObject
@property (nonatomic, copy) NSString *title;
@property (nonatomic, copy) NSString *symbol;
@property (nonatomic, strong) NSView *view;
@property (nonatomic, strong) NSScrollView *scroll;
@property (nonatomic, strong) NSLayoutConstraint *headingTop;
@property (nonatomic, copy) NSArray<NPSettingsGroup *> *groups;
+ (instancetype)sectionWithTitle:(NSString *)title symbol:(NSString *)symbol groups:(NSArray<NPSettingsGroup *> *)groups;
+ (instancetype)sectionWithTitle:(NSString *)title symbol:(NSString *)symbol content:(NSArray<NSView *> *)content;
@end

@implementation NPSettingsSection
+ (instancetype)sectionWithTitle:(NSString *)title symbol:(NSString *)symbol groups:(NSArray<NPSettingsGroup *> *)groups {
    NPSettingsSection *section = [self sectionWithTitle:title symbol:symbol content:groups];
    section.groups = groups;
    return section;
}

+ (instancetype)sectionWithTitle:(NSString *)title symbol:(NSString *)symbol content:(NSArray<NSView *> *)content {
    NPSettingsSection *section = [[self alloc] init];
    section.title = title;
    section.symbol = symbol;
    section.groups = @[];
    NSTextField *heading = [NSTextField labelWithString:title];
    heading.font = [NSFont systemFontOfSize:17 weight:NSFontWeightSemibold];
    heading.textColor = SettingsInkColor();
    NSImageView *headerIcon = SettingsSymbol(symbol, 15);
    headerIcon.contentTintColor = SettingsInkColor();
    NSStackView *header = [NSStackView stackViewWithViews:@[headerIcon, heading, [NSView new]]];
    header.alignment = NSLayoutAttributeCenterY;
    header.spacing = 10;
    section.scroll = SettingsColumnScrollView(content);
    NSLayoutConstraint *headingTop;
    section.view = SettingsPage(header, section.scroll, &headingTop);
    section.headingTop = headingTop;
    return section;
}
@end

@interface NPSettingsRowLink : NSButton
@property (nonatomic, strong) NPSettingsRow *settingRow;
@property (nonatomic, weak) NPSettingsSection *section;
@end

@implementation NPSettingsRowLink
@end

static BOOL SettingsRowMatches(NPSettingsRow *row, NPSettingsGroup *group, NPSettingsSection *section,
                               NSArray<NSString *> *words) {
    NSString *searchable = [@[row.settingTitle, row.settingDetail, group.title, section.title]
        componentsJoinedByString:@" "].lowercaseString;
    for (NSString *word in words) {
        if (!word.length) continue;
        if (word.length > 1) {
            if (![searchable localizedStandardContainsString:word]) return NO;
            continue;
        }
        BOOL prefix = NO;
        for (NSString *token in [searchable componentsSeparatedByCharactersInSet:NSCharacterSet.alphanumericCharacterSet.invertedSet]) {
            if ([token hasPrefix:word]) {
                prefix = YES;
                break;
            }
        }
        if (!prefix) return NO;
    }
    return YES;
}

@interface NPSettingsViewController () <NSTableViewDataSource, NSTableViewDelegate, NSSearchFieldDelegate>
@property (nonatomic, strong) NSUserDefaults *defaults;
@property (nonatomic, copy) void (^settingsChanged)(void);
@property (nonatomic, copy) void (^wordWrapChanged)(BOOL);
@property (nonatomic, strong) NSArray<NPSettingsToggle *> *featureSwitches;
@property (nonatomic, strong) NPSettingsToggle *sortCompletedSwitch;
@property (nonatomic, strong) NPSettingsToggle *reorderChecklistsSwitch;
@property (nonatomic, strong) NPSettingsToggle *wrapSwitch;
@property (nonatomic, strong) NPSettingsToggle *automaticUpdateChecksSwitch;
@property (nonatomic, strong) NSPopUpButton *themePopup;
@property (nonatomic, strong) NSSlider *editorTransparencySlider;
@property (nonatomic, strong) NSTextField *editorTransparencyLabel;
@property (nonatomic, strong) NSPopUpButton *fontPopup;
@property (nonatomic, copy) NSArray<NSString *> *fontFamilies;
@property (nonatomic, strong) NSTextField *textSizeLabel;
@property (nonatomic, strong) NSStepper *textSizeStepper;
@property (nonatomic, copy) NSArray<NPSettingsShortcutControls *> *shortcutControls;
@property (nonatomic, strong) NSButton *resetShortcutsButton;
@property (nonatomic, weak) NPSettingsShortcutControls *recordingShortcut;
@property (nonatomic, strong) id shortcutEventMonitor;
@property (nonatomic, strong) NSArray<NPSettingsSection *> *sections;
@property (nonatomic, strong) NSView *sidebar;
@property (nonatomic, strong) NSTextField *sidebarTitle;
@property (nonatomic, strong) NSScrollView *categoryScroll;
@property (nonatomic, strong) NSTableView *categoryList;
@property (nonatomic, strong) NSPopUpButton *categoryPicker;
@property (nonatomic, strong) NPSettingsSearchField *searchField;
@property (nonatomic, strong) NSView *searchResults;
@property (nonatomic, copy) NSArray<NPSettingsRow *> *searchRows;
@property (nonatomic, copy) NSArray<NSNumber *> *searchCounts;
@property (nonatomic, strong) NSTimer *searchTimer;
@property (nonatomic, strong) NSTimer *highlightTimer;
@property (nonatomic, weak) NPSettingsRow *highlightedRow;
@property (nonatomic, strong) NSLayoutConstraint *searchHeadingTop;
@property (nonatomic, strong) NSView *detailHost;
@property (nonatomic, strong) NPSettingsSection *currentSection;
@property (nonatomic, strong) NSArray<NSLayoutConstraint *> *wideConstraints;
@property (nonatomic, strong) NSArray<NSLayoutConstraint *> *compactConstraints;
@property (nonatomic) BOOL compact;
@property (nonatomic) BOOL stacksSettingRows;
@end

@implementation NPSettingsViewController

- (instancetype)initWithDefaults:(NSUserDefaults *)defaults
                 settingsChanged:(void (^)(void))settingsChanged
                 wordWrapChanged:(void (^)(BOOL))wordWrapChanged {
    self = [super initWithNibName:nil bundle:nil];
    if (self) {
        _defaults = defaults;
        _settingsChanged = [settingsChanged copy];
        _wordWrapChanged = [wordWrapChanged copy];
        [NSNotificationCenter.defaultCenter addObserver:self selector:@selector(shortcutsDidChange:)
            name:NPShortcutsDidChangeNotification object:defaults];
        [NSNotificationCenter.defaultCenter addObserver:self selector:@selector(shortcutWindowResignedKey:)
            name:NSWindowDidResignKeyNotification object:nil];
    }
    return self;
}

- (void)loadView {
    self.sections = [self buildSections];
    self.sidebar = [self buildSidebar];
    self.searchField = [[NPSettingsSearchField alloc] initWithFrame:NSZeroRect];
    self.searchField.identifier = @"NotepadSettingsSearchField";
    self.searchField.delegate = self;
    self.searchField.target = self;
    self.searchField.action = @selector(submitSearch:);
    self.searchField.sendsWholeSearchString = YES;
    self.categoryPicker = [[NSPopUpButton alloc] initWithFrame:NSZeroRect pullsDown:NO];
    self.categoryPicker.identifier = @"NotepadSettingsCategoryPicker";
    self.categoryPicker.accessibilityLabel = @"Settings category";
    [self.categoryPicker addItemsWithTitles:[self.sections valueForKey:@"title"]];
    self.categoryPicker.target = self;
    self.categoryPicker.action = @selector(selectCategory:);
    self.categoryPicker.hidden = YES;

    NSBox *background = SettingsSurface(SettingsCanvasColor(), 0);
    NSView *root = background.contentView;
    self.detailHost = [[NSView alloc] initWithFrame:NSZeroRect];
    for (NSView *view in @[self.sidebar, self.categoryPicker, self.detailHost, self.searchField]) {
        view.translatesAutoresizingMaskIntoConstraints = NO;
        [root addSubview:view];
    }
    self.wideConstraints = @[
        [self.detailHost.leadingAnchor constraintEqualToAnchor:self.sidebar.trailingAnchor],
        [self.detailHost.topAnchor constraintEqualToAnchor:root.topAnchor],
        [self.searchField.topAnchor constraintEqualToAnchor:self.sidebarTitle.bottomAnchor constant:12],
        [self.searchField.leadingAnchor constraintEqualToAnchor:self.sidebar.leadingAnchor constant:8],
        [self.searchField.trailingAnchor constraintEqualToAnchor:self.sidebar.trailingAnchor constant:-9],
        [self.categoryScroll.topAnchor constraintEqualToAnchor:self.searchField.bottomAnchor constant:12],
    ];
    NSLayoutConstraint *preferredPickerWidth = [self.categoryPicker.widthAnchor constraintEqualToAnchor:root.widthAnchor constant:-40];
    preferredPickerWidth.priority = NSLayoutPriorityWindowSizeStayPut - 2;
    self.compactConstraints = @[
        preferredPickerWidth,
        [self.detailHost.leadingAnchor constraintEqualToAnchor:root.leadingAnchor],
        [self.detailHost.topAnchor constraintEqualToAnchor:self.categoryPicker.bottomAnchor constant:4],
        [self.searchField.topAnchor constraintEqualToAnchor:root.topAnchor constant:10],
        [self.searchField.widthAnchor constraintEqualToAnchor:self.categoryPicker.widthAnchor],
        [self.searchField.centerXAnchor constraintEqualToAnchor:root.centerXAnchor],
        [self.categoryScroll.topAnchor constraintEqualToAnchor:self.sidebarTitle.bottomAnchor constant:12],
    ];
    [NSLayoutConstraint activateConstraints:@[
        [self.searchField.heightAnchor constraintEqualToConstant:28],
        [self.sidebar.topAnchor constraintEqualToAnchor:root.topAnchor],
        [self.sidebar.bottomAnchor constraintEqualToAnchor:root.bottomAnchor],
        [self.sidebar.leadingAnchor constraintEqualToAnchor:root.leadingAnchor],
        [self.sidebar.widthAnchor constraintEqualToConstant:197],
        [self.categoryPicker.topAnchor constraintEqualToAnchor:self.searchField.bottomAnchor constant:6],
        [self.categoryPicker.centerXAnchor constraintEqualToAnchor:root.centerXAnchor],
        [self.categoryPicker.widthAnchor constraintLessThanOrEqualToConstant:552],
        [self.detailHost.trailingAnchor constraintEqualToAnchor:root.trailingAnchor],
        [self.detailHost.bottomAnchor constraintEqualToAnchor:root.bottomAnchor],
    ]];
    [NSLayoutConstraint activateConstraints:self.wideConstraints];
    self.view = background;
    [self showSectionAtIndex:0];
    [self.categoryList selectRowIndexes:[NSIndexSet indexSetWithIndex:0] byExtendingSelection:NO];
}

- (void)viewWillLayout {
    [super viewWillLayout];
    CGFloat width = NSWidth(self.view.bounds);
    BOOL compact = width < 528;
    BOOL stacksRows = width > 0 && width < 288;
    if (stacksRows != self.stacksSettingRows) {
        self.stacksSettingRows = stacksRows;
        for (NPSettingsSection *section in self.sections) {
            for (NPSettingsGroup *group in section.groups) {
                for (NPSettingsRow *row in group.rows) [row setUsesStackedLayout:stacksRows];
            }
        }
    }
    if (compact == self.compact) return;
    NSWindow *window = self.view.window;
    BOOL categoryHasFocus = window.firstResponder == self.categoryList || window.firstResponder == self.categoryPicker;
    [NSLayoutConstraint deactivateConstraints:self.compact ? self.compactConstraints : self.wideConstraints];
    self.compact = compact;
    self.sidebar.hidden = compact;
    self.categoryPicker.hidden = !compact;
    [NSLayoutConstraint activateConstraints:compact ? self.compactConstraints : self.wideConstraints];
    CGFloat headingInset = compact ? SettingsCompactHeadingInset : SettingsWideHeadingInset;
    for (NPSettingsSection *section in self.sections) section.headingTop.constant = headingInset;
    self.searchHeadingTop.constant = headingInset;
    if (categoryHasFocus) [self focusSelectedCategory];
}

- (void)focusSelectedCategory {
    NSView *category = self.compact ? (NSView *)self.categoryPicker : self.categoryList;
    [self.view.window makeFirstResponder:category];
}

- (void)focusSearch {
    (void)self.view;
    [self.view.window makeFirstResponder:self.searchField];
}

- (NSView *)buildSidebar {
    NSBox *background = SettingsSurface([SettingsColor(0.937, 0.175) colorWithAlphaComponent:0.45], 0);
    NSView *sidebar = background.contentView;

    NSTextField *title = [NSTextField labelWithString:@"Settings"];
    title.font = [NSFont systemFontOfSize:13 weight:NSFontWeightSemibold];
    title.textColor = SettingsInkColor();
    title.translatesAutoresizingMaskIntoConstraints = NO;
    [sidebar addSubview:title];
    self.sidebarTitle = title;

    self.categoryList = [[NSTableView alloc] initWithFrame:NSZeroRect];
    self.categoryList.identifier = @"NotepadSettingsCategories";
    self.categoryList.accessibilityLabel = @"Settings categories";
    self.categoryList.style = NSTableViewStylePlain;
    self.categoryList.selectionHighlightStyle = NSTableViewSelectionHighlightStyleRegular;
    self.categoryList.headerView = nil;
    self.categoryList.backgroundColor = NSColor.clearColor;
    self.categoryList.allowsEmptySelection = NO;
    self.categoryList.rowHeight = 30;
    self.categoryList.intercellSpacing = NSMakeSize(0, 2);
    self.categoryList.columnAutoresizingStyle = NSTableViewUniformColumnAutoresizingStyle;
    [self.categoryList addTableColumn:[[NSTableColumn alloc] initWithIdentifier:@"Category"]];
    self.categoryList.dataSource = self;
    self.categoryList.delegate = self;
    self.categoryList.target = self;
    self.categoryList.action = @selector(clickedCategory:);

    NSScrollView *scroll = [[NSScrollView alloc] initWithFrame:NSZeroRect];
    scroll.translatesAutoresizingMaskIntoConstraints = NO;
    scroll.drawsBackground = NO;
    scroll.hasVerticalScroller = YES;
    scroll.scrollerStyle = NSScrollerStyleOverlay;
    scroll.autohidesScrollers = YES;
    scroll.documentView = self.categoryList;
    [sidebar addSubview:scroll];
    self.categoryScroll = scroll;

    NSBox *divider = SettingsSurface(SettingsDividerColor(), 0);
    divider.translatesAutoresizingMaskIntoConstraints = NO;
    [sidebar addSubview:divider];
    [NSLayoutConstraint activateConstraints:@[
        [title.topAnchor constraintEqualToAnchor:sidebar.topAnchor constant:22],
        [title.leadingAnchor constraintEqualToAnchor:sidebar.leadingAnchor constant:18],
        [scroll.leadingAnchor constraintEqualToAnchor:sidebar.leadingAnchor],
        [scroll.trailingAnchor constraintEqualToAnchor:divider.leadingAnchor],
        [scroll.bottomAnchor constraintEqualToAnchor:sidebar.bottomAnchor],
        [divider.widthAnchor constraintEqualToConstant:1],
        [divider.topAnchor constraintEqualToAnchor:sidebar.topAnchor],
        [divider.bottomAnchor constraintEqualToAnchor:sidebar.bottomAnchor],
        [divider.trailingAnchor constraintEqualToAnchor:sidebar.trailingAnchor],
    ]];
    return background;
}

- (NSInteger)numberOfRowsInTableView:(NSTableView *)tableView {
    return (NSInteger)self.sections.count;
}

- (NSTableRowView *)tableView:(NSTableView *)tableView rowViewForRow:(NSInteger)row {
    NPSettingsCategoryRow *view = [[NPSettingsCategoryRow alloc] initWithFrame:NSZeroRect];
    view.showingSearchCounts = self.searchCounts != nil;
    return view;
}

- (NSView *)tableView:(NSTableView *)tableView viewForTableColumn:(NSTableColumn *)column row:(NSInteger)row {
    NPSettingsSection *section = self.sections[row];
    NSTableCellView *cell = [[NSTableCellView alloc] initWithFrame:NSZeroRect];
    NSImageView *icon = SettingsSymbol(section.symbol, 12);
    NSTextField *label = [NSTextField labelWithString:section.title];
    cell.textField = label;
    cell.imageView = icon;
    NPSettingsCategoryRow *category = (NPSettingsCategoryRow *)[tableView rowViewAtRow:row makeIfNecessary:NO];
    StyleSettingsCategory(cell, !self.searchCounts && tableView.selectedRow == row, category.hovered);
    NSMutableArray<NSView *> *contents = [NSMutableArray arrayWithArray:@[icon, label]];
    [label setContentHuggingPriority:NSLayoutPriorityDefaultLow forOrientation:NSLayoutConstraintOrientationHorizontal];
    NSNumber *count = self.searchCounts[row];
    NSInteger matches = count.integerValue;
    if (matches > 0) {
        NSBox *badge = SettingsSurface(SettingsCanvasColor(), 8.5);
        NSTextField *number = [NSTextField labelWithString:count.stringValue];
        number.font = [NSFont monospacedDigitSystemFontOfSize:10.5 weight:NSFontWeightMedium];
        number.textColor = SettingsInkColor();
        number.identifier = @"NotepadSettingsSearchCount";
        number.accessibilityLabel = [NSString stringWithFormat:@"%@ matching settings", count];
        number.translatesAutoresizingMaskIntoConstraints = NO;
        [badge.contentView addSubview:number];
        [NSLayoutConstraint activateConstraints:@[
            [badge.heightAnchor constraintEqualToConstant:17],
            [number.leadingAnchor constraintEqualToAnchor:badge.contentView.leadingAnchor constant:6],
            [number.trailingAnchor constraintEqualToAnchor:badge.contentView.trailingAnchor constant:-6],
            [number.centerYAnchor constraintEqualToAnchor:badge.contentView.centerYAnchor],
        ]];
        [contents addObject:badge];
    } else if (count) {
        icon.alphaValue = label.alphaValue = 0.4;
    }
    NSStackView *items = [NSStackView stackViewWithViews:contents];
    items.alignment = NSLayoutAttributeCenterY;
    items.spacing = 9;
    items.edgeInsets = NSEdgeInsetsMake(0, 18, 0, 18);
    [cell addSubview:items];
    FillView(items, cell);
    [icon.widthAnchor constraintEqualToConstant:16].active = YES;
    return cell;
}

- (void)tableViewSelectionDidChange:(NSNotification *)notification {
    NSInteger index = self.categoryList.selectedRow;
    for (NSInteger row = 0; row < self.categoryList.numberOfRows; row++) {
        NSTableCellView *cell = [self.categoryList viewAtColumn:0 row:row makeIfNecessary:NO];
        NPSettingsCategoryRow *category = (NPSettingsCategoryRow *)[self.categoryList rowViewAtRow:row makeIfNecessary:NO];
        if (cell) StyleSettingsCategory(cell, !self.searchCounts && row == index, category.hovered);
    }
    if (index >= 0) [self showSectionAtIndex:index];
}

- (void)clickedCategory:(NSTableView *)sender {
    if (self.searchResults && sender.clickedRow >= 0) [self showSectionAtIndex:sender.clickedRow];
}

- (void)selectCategory:(NSPopUpButton *)sender {
    NSInteger index = sender.indexOfSelectedItem;
    [self.categoryList selectRowIndexes:[NSIndexSet indexSetWithIndex:index] byExtendingSelection:NO];
    [self showSectionAtIndex:index];
}

- (void)showSectionAtIndex:(NSInteger)index {
    if (index < 0 || index >= (NSInteger)self.sections.count) return;
    [self clearSearch];
    NPSettingsSection *section = self.sections[index];
    [self.categoryPicker selectItemAtIndex:index];
    if (self.currentSection == section) return;
    [self.currentSection.view removeFromSuperview];
    self.currentSection = section;
    [self.detailHost addSubview:section.view];
    FillView(section.view, self.detailHost);
}

- (void)removeSearchResults {
    // Return the live controls to their original cards, including any Sparkle bindings.
    for (NPSettingsRow *row in self.searchRows) {
        NSView *slot = row.home;
        [row removeFromSuperview];
        [slot addSubview:row];
        FillView(row, slot);
    }
    self.searchRows = nil;
    [self.searchResults removeFromSuperview];
    self.searchResults = nil;
    self.searchHeadingTop = nil;
    self.currentSection.view.hidden = NO;
}

- (void)showSearchCounts:(NSArray<NSNumber *> *)counts {
    if (self.searchCounts == counts || [self.searchCounts isEqualToArray:counts]) return;
    self.searchCounts = counts;
    NSIndexSet *rows = [NSIndexSet indexSetWithIndexesInRange:NSMakeRange(0, self.sections.count)];
    for (NSUInteger i = 0; i < self.sections.count; i++) {
        NPSettingsCategoryRow *row = (NPSettingsCategoryRow *)[self.categoryList rowViewAtRow:i makeIfNecessary:NO];
        row.showingSearchCounts = counts != nil;
        row.needsDisplay = YES;
    }
    [self.categoryList reloadDataForRowIndexes:rows columnIndexes:[NSIndexSet indexSetWithIndex:0]];
}

- (void)clearSearch {
    self.searchField.stringValue = @"";
    NSText *editor = self.searchField.currentEditor;
    if (editor.string.length) editor.string = @"";
    [self updateSearchResults];
}

- (NSString *)searchQuery {
    return [self.searchField.stringValue stringByTrimmingCharactersInSet:NSCharacterSet.whitespaceAndNewlineCharacterSet];
}

- (void)controlTextDidChange:(NSNotification *)notification {
    [self.searchTimer invalidate];
    if (![self searchQuery].length) {
        [self updateSearchResults];
        return;
    }
    __weak NPSettingsViewController *settings = self;
    self.searchTimer = [NSTimer timerWithTimeInterval:0.12 repeats:NO block:^(NSTimer *timer) {
        [settings updateSearchResults];
    }];
    [NSRunLoop.mainRunLoop addTimer:self.searchTimer forMode:NSRunLoopCommonModes];
}

- (BOOL)control:(NSControl *)control textView:(NSTextView *)editor doCommandBySelector:(SEL)command {
    if (control != self.searchField || command != @selector(cancelOperation:) || editor.hasMarkedText) return NO;
    if (self.searchField.stringValue.length) [self clearSearch];
    else [self focusSelectedCategory];
    return YES;
}

- (void)submitSearch:(NSSearchField *)sender {
    [self updateSearchResults];
}

- (NSView *)searchGroup:(NPSettingsGroup *)group section:(NPSettingsSection *)section rows:(NSArray<NPSettingsRow *> *)rows {
    NSString *breadcrumb = [NSString stringWithFormat:@"%@ › %@", section.title, group.title];
    NSImageSymbolConfiguration *style = [NSImageSymbolConfiguration configurationWithPointSize:10.5 weight:NSFontWeightMedium];
    NSImage *icon = [[NSImage imageWithSystemSymbolName:group.symbol accessibilityDescription:nil] imageWithSymbolConfiguration:style];
    NPSettingsRowLink *button = [NPSettingsRowLink buttonWithTitle:@"" image:icon target:self action:@selector(openSettingLink:)];
    button.bordered = NO;
    button.alignment = NSTextAlignmentLeft;
    button.contentTintColor = SettingsMutedColor();
    button.identifier = @"NotepadSettingsSearchBreadcrumb";
    button.accessibilityLabel = breadcrumb;
    button.toolTip = [NSString stringWithFormat:@"Open %@", breadcrumb];
    button.section = section;
    button.settingRow = rows.firstObject;
    NSMutableAttributedString *title = [[NSMutableAttributedString alloc] initWithString:breadcrumb.uppercaseString attributes:@{
        NSFontAttributeName: [NSFont systemFontOfSize:10.5 weight:NSFontWeightSemibold],
        NSForegroundColorAttributeName: SettingsMutedColor(),
        NSKernAttributeName: @0.4,
    }];
    [title appendAttributedString:[[NSAttributedString alloc] initWithString:@"  →" attributes:@{
        NSFontAttributeName: [NSFont systemFontOfSize:9 weight:NSFontWeightSemibold],
        NSForegroundColorAttributeName: [SettingsMutedColor() colorWithAlphaComponent:0.6],
    }]];
    button.attributedTitle = title;
    NSStackView *caption = [NSStackView stackViewWithViews:@[button]];
    caption.edgeInsets = NSEdgeInsetsMake(0, 2, 0, 0);

    NSMutableArray<NSView *> *slots = [NSMutableArray arrayWithCapacity:rows.count];
    for (NPSettingsRow *row in rows) {
        [row removeFromSuperview];
        [slots addObject:SettingsRowSlot(row)];
    }
    NSBox *card = SettingsCard(slots);
    NSStackView *result = [NSStackView stackViewWithViews:@[caption, card]];
    result.orientation = NSUserInterfaceLayoutOrientationVertical;
    result.alignment = NSLayoutAttributeLeading;
    result.spacing = 8;
    [card.widthAnchor constraintEqualToAnchor:result.widthAnchor].active = YES;
    return result;
}

- (void)showSearchPage:(NSString *)query groups:(NSArray<NSView *> *)groups {
    NSTextField *heading = [NSTextField labelWithString:[NSString stringWithFormat:@"Settings matching “%@”", query]];
    heading.font = [NSFont systemFontOfSize:17 weight:NSFontWeightSemibold];
    heading.textColor = SettingsInkColor();
    heading.lineBreakMode = NSLineBreakByTruncatingTail;
    heading.maximumNumberOfLines = 1;
    [heading setContentCompressionResistancePriority:NSLayoutPriorityDefaultLow forOrientation:NSLayoutConstraintOrientationHorizontal];
    NSLayoutConstraint *headingTop;
    NSView *page = SettingsPage(heading, SettingsColumnScrollView(groups), &headingTop);
    if (self.compact) headingTop.constant = SettingsCompactHeadingInset;
    self.searchHeadingTop = headingTop;
    self.currentSection.view.hidden = YES;
    self.searchResults = page;
    [self.detailHost addSubview:page];
    FillView(page, self.detailHost);
}

- (void)updateSearchResults {
    [self finishRecordingShortcut];
    [self.searchTimer invalidate];
    self.searchTimer = nil;
    [self removeSearchResults];
    NSString *query = [self searchQuery];
    if (!query.length) {
        [self showSearchCounts:nil];
        return;
    }

    NSArray<NSString *> *words = [query.lowercaseString componentsSeparatedByCharactersInSet:NSCharacterSet.whitespaceAndNewlineCharacterSet];
    NSMutableArray<NSView *> *groups = [NSMutableArray array];
    NSMutableArray<NPSettingsRow *> *shownRows = [NSMutableArray array];
    NSMutableArray<NSNumber *> *counts = [NSMutableArray array];
    for (NSUInteger index = 0; index < self.sections.count; index++) {
        NPSettingsSection *section = self.sections[index];
        NSUInteger count = 0;
        for (NPSettingsGroup *group in section.groups) {
            NSMutableArray<NPSettingsRow *> *matches = [NSMutableArray array];
            for (NPSettingsRow *row in group.rows) {
                if (SettingsRowMatches(row, group, section, words)) [matches addObject:row];
            }
            if (!matches.count) continue;
            [groups addObject:[self searchGroup:group section:section rows:matches]];
            [shownRows addObjectsFromArray:matches];
            count += matches.count;
        }
        [counts addObject:@(count)];
    }
    if (!groups.count) {
        NSTextField *empty = [NSTextField wrappingLabelWithString:@"No setting called that. Try other words, like font, tabs or spelling."];
        empty.font = [NSFont systemFontOfSize:13];
        empty.textColor = SettingsMutedColor();
        NSStackView *entry = [NSStackView stackViewWithViews:@[empty]];
        entry.edgeInsets = NSEdgeInsetsMake(12, 14, 12, 14);
        [groups addObject:SettingsCard(@[entry])];
    }
    self.searchRows = shownRows;
    [self showSearchPage:query groups:groups];
    [self showSearchCounts:counts];
}

- (void)openSettingLink:(NPSettingsRowLink *)sender {
    NSUInteger index = [self.sections indexOfObjectIdenticalTo:sender.section];
    NPSettingsRow *row = sender.settingRow;
    if (index == NSNotFound || !row) return;
    [self focusSelectedCategory];
    [self.categoryList selectRowIndexes:[NSIndexSet indexSetWithIndex:index] byExtendingSelection:NO];
    [self showSectionAtIndex:index];
    [self.view layoutSubtreeIfNeeded];
    NSClipView *clip = self.currentSection.scroll.contentView;
    NSRect target = clip.bounds;
    NSRect rowInDocument = [row convertRect:row.bounds toView:self.currentSection.scroll.documentView];
    target.origin.y = NSMidY(rowInDocument) - NSHeight(target) / 2;
    [clip scrollToPoint:[clip constrainBoundsRect:target].origin];
    [self.currentSection.scroll reflectScrolledClipView:clip];
    self.highlightedRow.highlighted = NO;
    self.highlightedRow = row;
    row.highlighted = YES;
    [self.highlightTimer invalidate];
    __weak NPSettingsViewController *settings = self;
    self.highlightTimer = [NSTimer scheduledTimerWithTimeInterval:1.4 repeats:NO block:^(NSTimer *timer) {
        settings.highlightedRow.highlighted = NO;
        settings.highlightedRow = nil;
        settings.highlightTimer = nil;
    }];
}

- (NPSettingsToggle *)switchWithKey:(NSString *)key {
    NPSettingsToggle *control = [[NPSettingsToggle alloc] initWithFrame:NSZeroRect];
    control.target = self;
    control.action = @selector(changeFeature:);
    control.identifier = key;
    return control;
}

static NSTextField *ReleaseLabel(NSString *text, CGFloat size, NSFontWeight weight, NSColor *color) {
    NSTextField *label = [NSTextField wrappingLabelWithString:text];
    label.font = [NSFont systemFontOfSize:size weight:weight];
    label.textColor = color;
    [label setContentCompressionResistancePriority:NSLayoutPriorityDefaultLow
                                    forOrientation:NSLayoutConstraintOrientationHorizontal];
    return label;
}

- (NSView *)releaseHighlight:(NPReleaseHighlight *)highlight inSettings:(NSArray<NPSettingsSection *> *)sections {
    NSTextField *title = ReleaseLabel(highlight.title, 13, NSFontWeightSemibold, SettingsInkColor());
    NSMutableArray<NSView *> *items = [NSMutableArray arrayWithObject:title];
    if (highlight.detail.length) {
        [items addObject:ReleaseLabel(highlight.detail, 12, NSFontWeightRegular, SettingsMutedColor())];
    }
    for (NPSettingsSection *section in sections) {
        for (NPSettingsGroup *group in section.groups) {
            for (NPSettingsRow *row in group.rows) {
                if (![highlight.settingNames containsObject:row.settingTitle]) continue;
                NSString *name = [NSString stringWithFormat:@"Open %@ in Settings", row.settingTitle];
                NPSettingsRowLink *link = [NPSettingsRowLink buttonWithTitle:row.settingTitle
                    target:self action:@selector(openSettingLink:)];
                link.identifier = @"NotepadReleaseSettingLink";
                link.accessibilityLabel = name;
                link.toolTip = name;
                link.bezelStyle = NSBezelStyleInline;
                link.controlSize = NSControlSizeSmall;
                link.cell.lineBreakMode = NSLineBreakByTruncatingTail;
                link.section = section;
                link.settingRow = row;
                [link setContentCompressionResistancePriority:NSLayoutPriorityDefaultLow
                                               forOrientation:NSLayoutConstraintOrientationHorizontal];
                [items addObject:link];
            }
        }
    }

    NSStackView *column = [NSStackView stackViewWithViews:items];
    column.orientation = NSUserInterfaceLayoutOrientationVertical;
    column.alignment = NSLayoutAttributeLeading;
    column.spacing = 4;
    column.edgeInsets = NSEdgeInsetsMake(10, 14, 10, 14);
    for (NSView *view in items) {
        if ([view isKindOfClass:NSButton.class]) {
            [view.widthAnchor constraintLessThanOrEqualToAnchor:column.widthAnchor constant:-28].active = YES;
        } else {
            [view.widthAnchor constraintEqualToAnchor:column.widthAnchor constant:-28].active = YES;
        }
    }
    return column;
}

- (NPSettingsSection *)whatsNewSectionForSettings:(NSArray<NPSettingsSection *> *)sections {
    NSBundle *bundle = NSBundle.mainBundle;
    NSString *version = [bundle objectForInfoDictionaryKey:@"CFBundleShortVersionString"];
    NSString *versionTitle = version.length ? [@"Notepad " stringByAppendingString:version] : @"Notepad";
    NPReleaseNotes *notes = [NPReleaseNotes notesInBundle:bundle];
    NSString *summary = notes.summary;
    if (!summary.length) {
        NSUInteger count = 0;
        for (NPReleaseNotesSection *section in notes.sections) count += section.highlights.count;
        if (!notes) summary = @"Release notes are unavailable for this build.";
        else if (count == 1) summary = @"1 release highlight";
        else summary = [NSString stringWithFormat:@"%lu release highlights", (unsigned long)count];
    }

    NSTextField *versionLabel = ReleaseLabel(versionTitle, 13, NSFontWeightSemibold, SettingsInkColor());
    versionLabel.identifier = @"NotepadInstalledVersion";
    NSTextField *summaryLabel = ReleaseLabel(summary, 12, NSFontWeightRegular, SettingsMutedColor());
    NSStackView *intro = [NSStackView stackViewWithViews:@[versionLabel, summaryLabel]];
    intro.orientation = NSUserInterfaceLayoutOrientationVertical;
    intro.alignment = NSLayoutAttributeLeading;
    intro.spacing = 4;
    [versionLabel.widthAnchor constraintEqualToAnchor:intro.widthAnchor].active = YES;
    [summaryLabel.widthAnchor constraintEqualToAnchor:intro.widthAnchor].active = YES;
    NSMutableArray<NSView *> *content = [NSMutableArray arrayWithObject:intro];

    for (NPReleaseNotesSection *section in notes.sections) {
        NSMutableArray<NSView *> *rows = [NSMutableArray arrayWithCapacity:section.highlights.count];
        for (NPReleaseHighlight *highlight in section.highlights) {
            [rows addObject:[self releaseHighlight:highlight inSettings:sections]];
        }
        NSBox *card = SettingsCard(rows);
        NSView *caption = SettingsGroupCaption(section.title, @"list.bullet");
        NSStackView *group = [NSStackView stackViewWithViews:@[caption, card]];
        group.orientation = NSUserInterfaceLayoutOrientationVertical;
        group.alignment = NSLayoutAttributeLeading;
        group.spacing = 8;
        [card.widthAnchor constraintEqualToAnchor:group.widthAnchor].active = YES;
        [content addObject:group];
    }
    NSButton *history = [NSButton buttonWithTitle:@"View release history"
        target:self action:@selector(openReleaseHistory:)];
    history.identifier = @"NotepadReleaseHistory";
    history.bezelStyle = NSBezelStyleInline;
    NSStackView *footer = [NSStackView stackViewWithViews:@[history]];
    [history.leadingAnchor constraintEqualToAnchor:footer.leadingAnchor].active = YES;
    [content addObject:footer];

    NPSettingsSection *page = [NPSettingsSection sectionWithTitle:@"What’s New" symbol:@"sparkles" content:content];
    page.view.identifier = @"NotepadWhatsNew";
    return page;
}

- (void)openReleaseHistory:(id)sender {
    [NSWorkspace.sharedWorkspace openURL:[NSURL URLWithString:@"https://github.com/kudala-bharani/notepad-for-mac/releases"]];
}

- (NPSettingsShortcutControls *)controlsForShortcut:(NPShortcut *)shortcut {
    NPSettingsShortcutControls *controls = [NPSettingsShortcutControls stackViewWithViews:@[]];
    controls.shortcut = shortcut;
    controls.alignment = NSLayoutAttributeCenterY;
    controls.spacing = 6;
    controls.detachesHiddenViews = YES;
    if (shortcut.customizable) {
        NPShortcutRecorder *recorder = [[NPShortcutRecorder alloc] initWithFrame:NSZeroRect];
        recorder.identifier = [@"NotepadShortcutRecorder-" stringByAppendingString:shortcut.identifier];
        recorder.target = self;
        recorder.action = @selector(recordShortcut:);
        recorder.controlSize = NSControlSizeSmall;
        recorder.bezelStyle = NSBezelStyleRounded;
        recorder.font = [NSFont systemFontOfSize:12 weight:NSFontWeightMedium];
        [recorder.widthAnchor constraintGreaterThanOrEqualToConstant:76].active = YES;
        __weak NPSettingsViewController *settings = self;
        recorder.focusEnded = ^(NPShortcutRecorder *button) {
            NPSettingsViewController *current = settings;
            if (current.recordingShortcut.recorder == button) [current finishRecordingShortcut];
        };
        controls.recorder = recorder;

        NSImage *resetImage = [NSImage imageWithSystemSymbolName:@"arrow.counterclockwise" accessibilityDescription:nil];
        NSButton *restore = [NSButton buttonWithImage:resetImage target:self action:@selector(restoreShortcut:)];
        restore.identifier = [@"NotepadResetShortcut-" stringByAppendingString:shortcut.identifier];
        restore.bezelStyle = NSBezelStyleRounded;
        restore.controlSize = NSControlSizeSmall;
        restore.toolTip = @"Restore the default shortcut";
        restore.accessibilityLabel = [NSString stringWithFormat:@"Restore default shortcut for %@", shortcut.title];
        [restore.widthAnchor constraintGreaterThanOrEqualToConstant:26].active = YES;
        controls.restoreButton = restore;
        [controls addArrangedSubview:restore];
        [controls addArrangedSubview:recorder];
    } else {
        NSTextField *binding = [NSTextField labelWithString:@""];
        binding.identifier = [@"NotepadShortcutBinding-" stringByAppendingString:shortcut.identifier];
        binding.font = [NSFont systemFontOfSize:12 weight:NSFontWeightMedium];
        binding.textColor = SettingsMutedColor();
        binding.accessibilityHelp = @"This shortcut is fixed.";
        controls.readOnlyBinding = binding;
        [controls addArrangedSubview:binding];
    }
    return controls;
}

- (NPSettingsSection *)shortcutsSection {
    NSArray<NPShortcut *> *shortcuts = NPShortcuts();
    NSMutableArray<NSString *> *groupNames = [NSMutableArray array];
    NSMutableDictionary<NSString *, NSMutableArray<NPSettingsRow *> *> *groupRows = [NSMutableDictionary dictionary];
    NSMutableArray<NPSettingsShortcutControls *> *controls = [NSMutableArray arrayWithCapacity:shortcuts.count];
    for (NPShortcut *shortcut in shortcuts) {
        NSMutableArray<NPSettingsRow *> *rows = groupRows[shortcut.group];
        if (!rows) {
            rows = [NSMutableArray array];
            groupRows[shortcut.group] = rows;
            [groupNames addObject:shortcut.group];
        }
        NPSettingsShortcutControls *editor = [self controlsForShortcut:shortcut];
        NPSettingsRow *row = SettingsRow(@"", shortcut.title, @"", editor);
        row.alignsControlTrailing = YES;
        [editor.trailingAnchor constraintEqualToAnchor:row.trailingAnchor constant:-row.edgeInsets.right].active = YES;
        editor.row = row;
        [rows addObject:row];
        [controls addObject:editor];
    }
    self.shortcutControls = controls;

    NSTextField *hint = ReleaseLabel(@"Choose a shortcut and press a new key combination. Press Escape to cancel.",
                                     12, NSFontWeightRegular, SettingsMutedColor());
    self.resetShortcutsButton = [NSButton buttonWithTitle:@"Reset All Shortcuts"
        target:self action:@selector(resetAllShortcuts:)];
    self.resetShortcutsButton.identifier = @"NotepadResetAllShortcuts";
    self.resetShortcutsButton.bezelStyle = NSBezelStyleInline;
    self.resetShortcutsButton.controlSize = NSControlSizeSmall;
    NSStackView *intro = [NSStackView stackViewWithViews:@[hint, self.resetShortcutsButton]];
    intro.orientation = NSUserInterfaceLayoutOrientationVertical;
    intro.alignment = NSLayoutAttributeLeading;
    intro.spacing = 6;
    [hint.widthAnchor constraintEqualToAnchor:intro.widthAnchor].active = YES;

    NSMutableArray<NPSettingsGroup *> *groups = [NSMutableArray arrayWithCapacity:groupNames.count];
    NSMutableArray<NSView *> *content = [NSMutableArray arrayWithObject:intro];
    for (NSString *name in groupNames) {
        NPSettingsGroup *group = SettingsGroup(name, @"command", groupRows[name]);
        [groups addObject:group];
        [content addObject:group];
    }
    NPSettingsSection *section = [NPSettingsSection sectionWithTitle:@"Shortcuts" symbol:@"keyboard" content:content];
    section.groups = groups;
    section.view.identifier = @"NotepadShortcuts";
    [self refreshShortcutControls];
    return section;
}

- (void)refreshShortcutControls {
    BOOL customized = NO;
    for (NPSettingsShortcutControls *controls in self.shortcutControls) {
        NPShortcut *shortcut = controls.shortcut;
        NSString *binding = NPShortcutDisplayString(shortcut, self.defaults);
        if (!binding.length) binding = @"Unassigned";
        controls.row.settingDetail = binding;
        NSString *label = [NSString stringWithFormat:@"%@ shortcut, %@", shortcut.title, binding];
        if (controls.recorder) {
            BOOL recording = self.recordingShortcut == controls;
            controls.recorder.title = recording ? @"Press keys…" : binding;
            controls.recorder.accessibilityLabel = recording ?
                [NSString stringWithFormat:@"Recording shortcut for %@", shortcut.title] : label;
            controls.recorder.accessibilityHelp = recording ? @"Press Escape to cancel." : @"Choose to record a new shortcut.";
            BOOL hasOverride = NPShortcutIsCustomized(shortcut, self.defaults);
            controls.restoreButton.hidden = !hasOverride;
            customized |= hasOverride;
        } else {
            controls.readOnlyBinding.stringValue = binding;
            controls.readOnlyBinding.accessibilityLabel = label;
        }
    }
    self.resetShortcutsButton.enabled = customized;
}

- (void)setShortcutProblem:(NSString *)problem forControls:(NPSettingsShortcutControls *)controls {
    NSTextField *detail = controls.row.detailLabel;
    detail.stringValue = problem ?: @"";
    detail.hidden = !problem.length;
    if (problem.length) {
        NSAccessibilityPostNotificationWithUserInfo(controls, NSAccessibilityAnnouncementRequestedNotification,
            @{NSAccessibilityAnnouncementKey:problem, NSAccessibilityPriorityKey:@(NSAccessibilityPriorityHigh)});
    }
}

- (void)shortcutsDidChange:(NSNotification *)notification {
    for (NPSettingsShortcutControls *controls in self.shortcutControls) [self setShortcutProblem:nil forControls:controls];
    [self refreshShortcutControls];
}

- (void)shortcutWindowResignedKey:(NSNotification *)notification {
    if (notification.object == self.recordingShortcut.recorder.window) [self finishRecordingShortcut];
}

- (void)finishRecordingShortcut {
    NPSettingsShortcutControls *controls = self.recordingShortcut;
    self.recordingShortcut = nil;
    if (self.shortcutEventMonitor) {
        [NSEvent removeMonitor:self.shortcutEventMonitor];
        self.shortcutEventMonitor = nil;
    }
    if (controls) {
        [self setShortcutProblem:nil forControls:controls];
        [self refreshShortcutControls];
    }
}

- (NSEvent *)handleShortcutEvent:(NSEvent *)event {
    NPSettingsShortcutControls *controls = self.recordingShortcut;
    NPShortcutRecorder *recorder = controls.recorder;
    NSWindow *window = recorder.window;
    if (!window || (event.window && event.window != window) || recorder.hiddenOrHasHiddenAncestor ||
        window.firstResponder != recorder) {
        [self finishRecordingShortcut];
        return event;
    }
    if (event.type != NSEventTypeKeyDown) {
        NSPoint point = [recorder convertPoint:event.locationInWindow fromView:nil];
        if (!NSPointInRect(point, recorder.bounds)) [self finishRecordingShortcut];
        return event;
    }
    if (event.keyCode == 53) { // Escape
        [self finishRecordingShortcut];
        return nil;
    }
    NSEventModifierFlags modifiers = NSEventModifierFlagControl | NSEventModifierFlagOption | NSEventModifierFlagCommand;
    if (event.keyCode == 48 && !(event.modifierFlags & modifiers)) { // Tab or Shift-Tab
        [self finishRecordingShortcut];
        return event;
    }
    if (event.isARepeat) return nil;
    NSString *problem = nil;
    if (NPSetShortcutFromEvent(controls.shortcut, event, self.defaults, &problem)) [self finishRecordingShortcut];
    else [self setShortcutProblem:problem forControls:controls];
    return nil;
}

- (void)recordShortcut:(NPShortcutRecorder *)sender {
    NPSettingsShortcutControls *controls = (NPSettingsShortcutControls *)sender.superview;
    BOOL wasRecording = self.recordingShortcut == controls;
    [self finishRecordingShortcut];
    if (wasRecording || ![sender.window makeFirstResponder:sender]) return;
    [self setShortcutProblem:nil forControls:controls];
    self.recordingShortcut = controls;
    [self refreshShortcutControls];
    __weak NPSettingsViewController *settings = self;
    self.shortcutEventMonitor = [NSEvent addLocalMonitorForEventsMatchingMask:
        NSEventMaskKeyDown | NSEventMaskLeftMouseDown | NSEventMaskRightMouseDown | NSEventMaskOtherMouseDown
        handler:^NSEvent *(NSEvent *event) {
            NPSettingsViewController *current = settings;
            return current ? [current handleShortcutEvent:event] : event;
        }];
}

- (void)restoreShortcut:(NSButton *)sender {
    [self finishRecordingShortcut];
    NPSettingsShortcutControls *controls = (NPSettingsShortcutControls *)sender.superview;
    NSString *problem = nil;
    if (!NPResetShortcut(controls.shortcut, self.defaults, &problem)) {
        [self setShortcutProblem:problem forControls:controls];
    } else {
        [controls.recorder.window makeFirstResponder:controls.recorder];
    }
}

- (void)resetAllShortcuts:(NSButton *)sender {
    [self finishRecordingShortcut];
    NSAlert *alert = [[NSAlert alloc] init];
    alert.messageText = @"Reset all keyboard shortcuts?";
    alert.informativeText = @"This restores all default key combinations.";
    [alert addButtonWithTitle:@"Cancel"];
    [alert addButtonWithTitle:@"Reset All Shortcuts"];
    [alert beginSheetModalForWindow:self.view.window completionHandler:^(NSModalResponse response) {
        if (response == NSAlertSecondButtonReturn) NPResetAllShortcuts(self.defaults);
    }];
}

- (NSArray<NPSettingsSection *> *)buildSections {
    NPSettingsToggle *markdown = [self switchWithKey:NPMarkdownDefaultsKey];
    NPSettingsToggle *checkboxes = [self switchWithKey:NPCheckboxesDefaultsKey];
    self.sortCompletedSwitch = [self switchWithKey:NPSortCompletedDefaultsKey];
    self.sortCompletedSwitch.toolTip = @"Turn on Checkboxes to use this setting.";
    self.reorderChecklistsSwitch = [self switchWithKey:NPReorderChecklistItemsDefaultsKey];
    self.reorderChecklistsSwitch.toolTip = @"Turn on Checkboxes to use this setting.";
    self.wrapSwitch = [[NPSettingsToggle alloc] initWithFrame:NSZeroRect];
    self.wrapSwitch.target = self;
    self.wrapSwitch.action = @selector(changeWrap:);
    NPSettingsToggle *spellCheck = [self switchWithKey:NPSpellCheckDefaultsKey];
    NPSettingsToggle *pastedURLs = [self switchWithKey:NPClickablePastedURLsDefaultsKey];
    NPSettingsToggle *lineNumbers = [self switchWithKey:NPLineNumbersDefaultsKey];
    NPSettingsToggle *textCount = [self switchWithKey:NPTextCountDefaultsKey];
    NPSettingsToggle *insertDateTime = [self switchWithKey:NPInsertDateTimeDefaultsKey];
    NPSettingsToggle *restore = [self switchWithKey:NPRestoreTabsDefaultsKey];
    restore.toolTip = @"Saved drafts can still be recovered from the File menu.";
    NPSettingsToggle *suggestFilenames = [self switchWithKey:NPSuggestFilenamesDefaultsKey];
    NPSettingsToggle *exportNotes = [self switchWithKey:NPExportNotesDefaultsKey];
    NPSettingsToggle *autoHideTabs = [self switchWithKey:NPAutoHideTabsDefaultsKey];
    NPSettingsToggle *alwaysOnTop = [self switchWithKey:NPAlwaysOnTopDefaultsKey];
    NPSettingsToggle *reorderTabs = [self switchWithKey:NPDragToReorderTabsDefaultsKey];
    NPSettingsToggle *pinTabs = [self switchWithKey:NPPinTabsDefaultsKey];
    NPSettingsToggle *duplicateTabs = [self switchWithKey:NPDuplicateTabsDefaultsKey];
    NPSettingsToggle *renameTabs = [self switchWithKey:NPRenameTabsDefaultsKey];
    NPSettingsToggle *sidebarTabs = [self switchWithKey:NPShowTabsInSidebarDefaultsKey];
    NPSettingsToggle *searchNotes = [self switchWithKey:NPSearchAcrossNotesDefaultsKey];
    NPSettingsToggle *kanban = [self switchWithKey:NPKanbanEnabledDefaultsKey];
    self.featureSwitches = @[markdown, lineNumbers, insertDateTime, checkboxes, self.sortCompletedSwitch, self.reorderChecklistsSwitch, suggestFilenames,
                             spellCheck, pastedURLs, textCount, restore, autoHideTabs, alwaysOnTop, reorderTabs, pinTabs,
                             duplicateTabs, renameTabs, sidebarTabs, searchNotes, kanban, exportNotes];
    self.automaticUpdateChecksSwitch = [[NPSettingsToggle alloc] initWithFrame:NSZeroRect];
    self.automaticUpdateChecksSwitch.identifier = @"NotepadAutomaticUpdates";
    self.automaticUpdateChecksSwitch.enabled = NO;

    NSMutableArray<NPSettingsSection *> *sections = [@[
        [NPSettingsSection sectionWithTitle:@"Editing" symbol:@"square.and.pencil" groups:@[
            SettingsGroup(@"Writing", @"text.alignleft", @[
                SettingsRow(@"text.alignleft", @"Markdown formatting", @"Use headings, emphasis, and lists in your notes.", markdown),
                SettingsRow(@"arrow.turn.down.left", @"Wrap long lines", @"Read long lines without scrolling sideways.", self.wrapSwitch),
                SettingsRow(@"list.number", @"Show line numbers", @"Number each line beside the editor.", lineNumbers),
                SettingsRow(@"text.badge.checkmark", @"Check spelling as you type", @"Show spelling hints and keep your words as typed.", spellCheck),
                SettingsRow(@"link", @"Make pasted URLs clickable", @"Turn pasted web addresses into links.", pastedURLs),
                SettingsRow(@"textformat.123", @"Show word and character count",
                            @"Count the current note or selection at the bottom of the editor.", textCount),
                SettingsRow(@"calendar.badge.clock", @"Insert date and time", @"Use the Edit menu to add the current date and time to a note.", insertDateTime),
            ]),
            SettingsGroup(@"Checklists", @"checkmark.square", @[
                SettingsRow(@"checkmark.square", @"Checkboxes", @"Turn checklist markers into clickable tasks.", checkboxes),
                SettingsRow(@"arrow.down.to.line", @"Move completed checkboxes to the bottom",
                            @"Move an item below unfinished tasks when you check it.", self.sortCompletedSwitch),
                SettingsRow(@"line.3.horizontal", @"Drag to reorder checklist items",
                            @"Drag the handle beside a checkbox to move the item with its children.", self.reorderChecklistsSwitch),
            ]),
            SettingsGroup(@"Organization", @"rectangle.split.3x1", @[
                SettingsRow(@"rectangle.split.3x1", @"Kanban board",
                            @"Open a board from the View menu to organize cards into To Do, Doing, and Done.", kanban),
            ]),
        ]],
        [NPSettingsSection sectionWithTitle:@"Tabs & Drafts" symbol:@"square.on.square" groups:@[
            SettingsGroup(@"Window & startup", @"rectangle.on.rectangle", @[
                SettingsRow(@"sidebar.left", @"Show tabs in a sidebar", @"List tabs down the left side of the editor.", sidebarTabs),
                SettingsRow(@"rectangle.dashed", @"Automatically hide tabs",
                            @"Rest the pointer at the window edge to peek. Use Keep Tabs Visible to pin or hide tabs.", autoHideTabs),
                SettingsRow(@"macwindow.on.rectangle", @"Always on top", @"Keep Notepad above other apps’ windows while you work in them.", alwaysOnTop),
                SettingsRow(@"arrow.up.and.down.and.arrow.left.and.right", @"Drag to reorder tabs", @"Drag a note tab to move it in the tab bar or sidebar.", reorderTabs),
                SettingsRow(@"pin", @"Pinned tabs", @"Keep pinned notes at the start of the tab bar or sidebar.", pinTabs),
                SettingsRow(@"plus.square.on.square", @"Duplicate tabs", @"Right-click a note tab to copy it into a new draft.", duplicateTabs),
                SettingsRow(@"pencil", @"Rename tabs", @"Right-click an unsaved draft’s tab to give it a title.", renameTabs),
                SettingsRow(@"magnifyingglass", @"Search across notes", @"Use Find to search titles and text across open notes.", searchNotes),
                SettingsRow(@"arrow.counterclockwise", @"Restore tabs and drafts on launch", @"You can also restore saved drafts from the File menu.", restore),
                SettingsRow(@"doc.text", @"Suggest filenames for new drafts", @"Use the first line of a draft as its filename when you first save it.", suggestFilenames),
                SettingsRow(@"square.and.arrow.up.on.square", @"Export all open notes", @"Use the File menu to save copies of your open notes in a folder.", exportNotes),
            ]),
        ]],
        [NPSettingsSection sectionWithTitle:@"Appearance" symbol:@"circle.lefthalf.filled" groups:@[
            SettingsGroup(@"Window & editor", @"textformat", [self appearanceRows]),
            SettingsGroup(@"Editor Transparency", @"circle.dotted", @[[self editorTransparencyRow]]),
        ]],
        [self shortcutsSection],
        [NPSettingsSection sectionWithTitle:@"Updates" symbol:@"arrow.down.circle" groups:@[
            SettingsGroup(@"Update checks", @"arrow.clockwise", @[
                SettingsRow(@"arrow.clockwise", @"Automatically check for updates",
                            @"Look for new versions when Notepad opens and while it runs.", self.automaticUpdateChecksSwitch),
            ]),
        ]],
    ] mutableCopy];
    [sections insertObject:[self whatsNewSectionForSettings:sections] atIndex:0];
    return sections;
}

- (NSArray<NPSettingsRow *> *)appearanceRows {
    self.themePopup = [[NSPopUpButton alloc] initWithFrame:NSZeroRect pullsDown:NO];
    self.themePopup.identifier = NPThemeDefaultsKey;
    [self.themePopup addItemsWithTitles:@[@"System", @"Light", @"Dark"]];
    self.themePopup.target = self;
    self.themePopup.action = @selector(changeTheme:);

    self.fontPopup = [[NSPopUpButton alloc] initWithFrame:NSZeroRect pullsDown:NO];
    self.fontPopup.autoenablesItems = NO;
    self.fontPopup.target = self;
    self.fontPopup.action = @selector(changeFont:);
    self.fontPopup.cell.lineBreakMode = NSLineBreakByTruncatingTail;
    NPSettingsRow *fontRow = SettingsRow(@"textformat", @"Font", @"Choose the typeface for your notes.", self.fontPopup);
    [self.fontPopup setContentCompressionResistancePriority:NSLayoutPriorityDefaultHigh
                                             forOrientation:NSLayoutConstraintOrientationHorizontal];
    [self.fontPopup.widthAnchor constraintLessThanOrEqualToConstant:150].active = YES;

    self.textSizeLabel = [NSTextField labelWithString:@""];
    self.textSizeLabel.alignment = NSTextAlignmentRight;
    self.textSizeStepper = [[NSStepper alloc] initWithFrame:NSZeroRect];
    self.textSizeStepper.controlSize = NSControlSizeSmall;
    self.textSizeStepper.minValue = NPConstrainEditorTextSize(1);
    self.textSizeStepper.maxValue = NPConstrainEditorTextSize(100);
    self.textSizeStepper.increment = 1;
    self.textSizeStepper.valueWraps = NO;
    self.textSizeStepper.target = self;
    self.textSizeStepper.action = @selector(changeTextSize:);
    self.textSizeStepper.accessibilityLabel = @"Text size";

    NSStackView *textSize = [NSStackView stackViewWithViews:@[self.textSizeLabel, self.textSizeStepper]];
    textSize.alignment = NSLayoutAttributeCenterY;
    textSize.spacing = 6;
    [textSize setHuggingPriority:NSLayoutPriorityRequired forOrientation:NSLayoutConstraintOrientationHorizontal];
    [self.textSizeLabel.widthAnchor constraintGreaterThanOrEqualToConstant:42].active = YES;

    return @[
        SettingsRow(@"circle.lefthalf.filled", @"Theme", @"Choose a window and editor appearance.", self.themePopup),
        fontRow,
        SettingsRow(@"textformat.size", @"Text size", @"Set the size of text in the editor.", textSize),
    ];
}

- (NPSettingsRow *)editorTransparencyRow {
    self.editorTransparencySlider = [NSSlider sliderWithValue:0 minValue:0 maxValue:NPEditorMaximumTransparency
                                                           target:self action:@selector(changeEditorTransparency:)];
    self.editorTransparencySlider.identifier = NPEditorTransparencyDefaultsKey;
    self.editorTransparencySlider.continuous = YES;
    self.editorTransparencySlider.controlSize = NSControlSizeSmall;
    self.editorTransparencySlider.accessibilityLabel = @"Background transparency";
    self.editorTransparencySlider.accessibilityHelp = @"Zero keeps the editor background opaque.";
    self.editorTransparencyLabel = [NSTextField labelWithString:@""];
    self.editorTransparencyLabel.font = [NSFont monospacedDigitSystemFontOfSize:11 weight:NSFontWeightRegular];
    self.editorTransparencyLabel.textColor = SettingsMutedColor();

    NPSettingsRow *transparencySummary = SettingsRow(@"circle.dotted", @"Background transparency",
                                              @"Adjust the matte backdrop behind your notes.", self.editorTransparencyLabel);
    self.editorTransparencyLabel.accessibilityElement = NO;

    // The slider gets its own line so it remains usable beside the tab sidebar.
    NSView *sliderRow = [[NSView alloc] initWithFrame:NSZeroRect];
    NSSlider *slider = self.editorTransparencySlider;
    slider.translatesAutoresizingMaskIntoConstraints = NO;
    [sliderRow addSubview:slider];
    [NSLayoutConstraint activateConstraints:@[
        [slider.leadingAnchor constraintEqualToAnchor:sliderRow.leadingAnchor constant:52],
        [slider.trailingAnchor constraintEqualToAnchor:sliderRow.trailingAnchor constant:-14],
        [slider.topAnchor constraintEqualToAnchor:sliderRow.topAnchor],
        [slider.bottomAnchor constraintEqualToAnchor:sliderRow.bottomAnchor constant:-12],
    ]];
    NPSettingsRow *transparencyRow = [NPSettingsRow stackViewWithViews:@[transparencySummary, sliderRow]];
    transparencyRow.settingTitle = transparencySummary.settingTitle;
    transparencyRow.settingDetail = transparencySummary.settingDetail;
    transparencyRow.orientation = NSUserInterfaceLayoutOrientationVertical;
    transparencyRow.alignment = NSLayoutAttributeLeading;
    transparencyRow.spacing = 0;
    [transparencySummary.widthAnchor constraintEqualToAnchor:transparencyRow.widthAnchor].active = YES;
    [sliderRow.widthAnchor constraintEqualToAnchor:transparencyRow.widthAnchor].active = YES;

    return transparencyRow;
}

- (void)bindAutomaticUpdateChecksToUpdater:(SPUUpdater *)updater {
    (void)self.view;
    self.automaticUpdateChecksSwitch.enabled = YES;
    [self.automaticUpdateChecksSwitch bind:NSValueBinding toObject:updater
                               withKeyPath:@"automaticallyChecksForUpdates" options:nil];
}

- (void)dealloc {
    [_searchTimer invalidate];
    [_highlightTimer invalidate];
    if (_shortcutEventMonitor) [NSEvent removeMonitor:_shortcutEventMonitor];
    if ([self.automaticUpdateChecksSwitch infoForBinding:NSValueBinding]) {
        [self.automaticUpdateChecksSwitch unbind:NSValueBinding];
    }
}

- (void)refreshWithWordWrap:(BOOL)wordWrap {
    (void)self.view;
    for (NPSettingsToggle *control in self.featureSwitches) {
        control.state = [self.defaults boolForKey:control.identifier] ? NSControlStateValueOn : NSControlStateValueOff;
    }
    [self updateFeatureAvailability];
    self.wrapSwitch.state = wordWrap ? NSControlStateValueOn : NSControlStateValueOff;

    [self.themePopup selectItemAtIndex:NPPreferredTheme(self.defaults)];
    [self displayEditorTransparency:NPEditorTransparency(self.defaults)];

    [self refreshFontPicker];

    [self displayTextSize:NPConstrainEditorTextSize([self.defaults doubleForKey:NPTextSizeDefaultsKey])];
    self.view.needsLayout = YES;
}

- (void)refreshFontPicker {
    NSArray<NSString *> *families = NSFontManager.sharedFontManager.availableFontFamilies;
    if (![self.fontFamilies isEqualToArray:families]) {
        self.fontFamilies = families;
        [self.fontPopup removeAllItems];
        [self.fontPopup addItemWithTitle:@"System"];
        self.fontPopup.lastItem.representedObject = @(NPFontSystem);
        [self.fontPopup addItemWithTitle:@"Monospaced"];
        self.fontPopup.lastItem.representedObject = @(NPFontMonospaced);
        [self.fontPopup.menu addItem:NSMenuItem.separatorItem];
        for (NSString *family in [families sortedArrayUsingSelector:@selector(localizedStandardCompare:)]) {
            NSMenuItem *item = [self.fontPopup.menu addItemWithTitle:family action:nil keyEquivalent:@""];
            item.representedObject = family;
        }
    }
    NSInteger index = [self.fontPopup indexOfItemWithRepresentedObject:StoredFontChoice(self.defaults)];
    [self.fontPopup selectItemAtIndex:index < 0 ? 0 : index];
}

- (void)displayTextSize:(CGFloat)size {
    self.textSizeStepper.doubleValue = size;
    self.textSizeLabel.stringValue = [NSString stringWithFormat:@"%@ pt",
        [NSNumberFormatter localizedStringFromNumber:@(size) numberStyle:NSNumberFormatterDecimalStyle]];
}

- (void)changeFeature:(NPSettingsToggle *)sender {
    [self.defaults setBool:sender.state == NSControlStateValueOn forKey:sender.identifier];
    [self updateFeatureAvailability];
    if ([sender.identifier isEqualToString:NPShowTabsInSidebarDefaultsKey]) self.view.needsLayout = YES;
    self.settingsChanged();
}

- (void)updateFeatureAvailability {
    self.sortCompletedSwitch.enabled = [self.defaults boolForKey:NPCheckboxesDefaultsKey];
    self.reorderChecklistsSwitch.enabled = self.sortCompletedSwitch.enabled;
}

- (void)changeWrap:(NPSettingsToggle *)sender {
    self.wordWrapChanged(sender.state == NSControlStateValueOn);
}

- (void)changeTheme:(NSPopUpButton *)sender {
    [self.defaults setInteger:sender.indexOfSelectedItem forKey:NPThemeDefaultsKey];
    self.settingsChanged();
}

- (void)displayEditorTransparency:(CGFloat)value {
    self.editorTransparencySlider.doubleValue = value;
    self.editorTransparencyLabel.stringValue = value > 0 ?
        [NSNumberFormatter localizedStringFromNumber:@(value) numberStyle:NSNumberFormatterPercentStyle] : @"Opaque";
    self.editorTransparencySlider.accessibilityValueDescription = self.editorTransparencyLabel.stringValue;
}

- (void)changeEditorTransparency:(NSSlider *)sender {
    CGFloat value = ConstrainEditorTransparency(sender.doubleValue);
    [self.defaults setDouble:value forKey:NPEditorTransparencyDefaultsKey];
    [self displayEditorTransparency:value];
    self.settingsChanged();
}

- (void)changeFont:(NSPopUpButton *)sender {
    [self.defaults setObject:sender.selectedItem.representedObject forKey:NPFontDefaultsKey];
    self.settingsChanged();
}

- (void)changeTextSize:(NSStepper *)sender {
    CGFloat size = NPConstrainEditorTextSize(sender.doubleValue);
    [self.defaults setDouble:size forKey:NPTextSizeDefaultsKey];
    [self displayTextSize:size];
    self.settingsChanged();
}

@end
