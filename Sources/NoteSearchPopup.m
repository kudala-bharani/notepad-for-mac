#import "NoteSearchPopup.h"
#import "Appearance.h"
#import "NotepadShortcuts.h"

@interface NPNoteSearchFieldCell : NSSearchFieldCell
@end

@implementation NPNoteSearchFieldCell
- (void)drawWithFrame:(NSRect)frame inView:(NSView *)controlView {
    // Keep the search and cancel controls without drawing a second panel outline.
    [self drawInteriorWithFrame:frame inView:controlView];
}

- (NSRect)searchTextRectForBounds:(NSRect)bounds {
    NSRect text = [super searchTextRectForBounds:bounds];
    // Keep the field editor clear of the hint at the trailing end of the search field.
    text.size.width = MAX(0, MIN(NSWidth(text), NSMaxX(bounds) - 30 - NSMinX(text)));
    return text;
}
@end

@interface NPNoteSearchShortcutHint : NSTextField
@end

@implementation NPNoteSearchShortcutHint
- (NSView *)hitTest:(NSPoint)point { return nil; }
@end

@interface NPNoteSearchField : NSSearchField
@end

@implementation NPNoteSearchField {
    NSTextField *_shortcutHint;
}

+ (Class)cellClass { return NPNoteSearchFieldCell.class; }

- (instancetype)initWithFrame:(NSRect)frame {
    self = [super initWithFrame:frame];
    if (self) {
        _shortcutHint = [[NPNoteSearchShortcutHint alloc] initWithFrame:NSZeroRect];
        _shortcutHint.font = [NSFont systemFontOfSize:11 weight:NSFontWeightMedium];
        _shortcutHint.textColor = NPAppearanceGray(0.45, 0.68);
        _shortcutHint.bordered = NO;
        _shortcutHint.drawsBackground = NO;
        _shortcutHint.editable = NO;
        _shortcutHint.selectable = NO;
        _shortcutHint.accessibilityElement = NO;
        _shortcutHint.identifier = @"NotepadNoteSearchShortcutHint";
        _shortcutHint.translatesAutoresizingMaskIntoConstraints = NO;
        [self addSubview:_shortcutHint];
        [NSLayoutConstraint activateConstraints:@[
            [_shortcutHint.trailingAnchor constraintEqualToAnchor:self.trailingAnchor constant:-8],
            [_shortcutHint.centerYAnchor constraintEqualToAnchor:self.centerYAnchor],
        ]];
        [self shortcutsDidChange:nil];
        [NSNotificationCenter.defaultCenter addObserver:self selector:@selector(shortcutsDidChange:)
                                                    name:NPShortcutsDidChangeNotification
                                                  object:NSUserDefaults.standardUserDefaults];
    }
    return self;
}

- (void)shortcutsDidChange:(NSNotification *)notification {
    _shortcutHint.stringValue = NPShortcutDisplayString(NPShortcutWithIdentifier(@"find"),
                                                         NSUserDefaults.standardUserDefaults);
}

- (void)setStringValue:(NSString *)value {
    [super setStringValue:value];
    _shortcutHint.hidden = value.length != 0;
}

- (void)textDidChange:(NSNotification *)notification {
    [super textDidChange:notification];
    _shortcutHint.hidden = (self.currentEditor.string ?: self.stringValue).length != 0;
}
@end

@interface NPNoteSearchPopup ()
@property (nonatomic, strong, readwrite) NSSearchField *searchField;
@property (nonatomic, strong, readwrite) NPNoteSearchResults *results;
@property (nonatomic, strong) NSBox *resultsSeparator;
@property (nonatomic, strong) NSLayoutConstraint *collapsedBottom;
@property (nonatomic, strong) NSLayoutConstraint *resultsHeight;
@property (nonatomic, copy) NSArray<NSLayoutConstraint *> *resultsConstraints;
@end

@implementation NPNoteSearchPopup

- (instancetype)initWithOpenResult:(void (^)(NPNote *, NPNoteSearchMatch *))openResult {
    self = [super initWithNibName:nil bundle:nil];
    if (self) {
        _searchField = [[NPNoteSearchField alloc] initWithFrame:NSZeroRect];
        _searchField.drawsBackground = NO;
        _searchField.focusRingType = NSFocusRingTypeNone;
        _searchField.controlSize = NSControlSizeLarge;
        _searchField.font = [NSFont systemFontOfSize:15.5];
        _searchField.textColor = NPAppearanceGray(0.09, 0.93);
        _searchField.placeholderString = @"Search across notes";
        _searchField.accessibilityLabel = @"Search across notes";
        _searchField.identifier = @"NotepadNoteSearchField";
        _searchField.accessibilityIdentifier = _searchField.identifier;
        _searchField.sendsWholeSearchString = YES;
        _results = [[NPNoteSearchResults alloc] initWithOpenResult:openResult];
    }
    return self;
}

- (void)loadView {
    NSBox *panel = [[NSBox alloc] initWithFrame:NSZeroRect];
    panel.identifier = @"NotepadNoteSearchPopup";
    panel.boxType = NSBoxCustom;
    panel.cornerRadius = 11;
    panel.borderWidth = 1;
    panel.borderColor = NPAppearanceGray(0.88, 0.24);
    panel.fillColor = NPAppearanceGray(1, 0.11);
    panel.contentViewMargins = NSZeroSize;

    NSShadow *shadow = [[NSShadow alloc] init];
    shadow.shadowColor = [NSColor.blackColor colorWithAlphaComponent:0.16];
    shadow.shadowOffset = NSMakeSize(0, -5);
    shadow.shadowBlurRadius = 17;
    panel.shadow = shadow;

    NSView *content = panel.contentView;
    NSView *resultsView = self.results.view;
    resultsView.hidden = YES;
    resultsView.translatesAutoresizingMaskIntoConstraints = NO;
    self.searchField.translatesAutoresizingMaskIntoConstraints = NO;
    [content addSubview:self.searchField];
    NSBox *separator = [[NSBox alloc] initWithFrame:NSZeroRect];
    separator.boxType = NSBoxSeparator;
    separator.identifier = @"NotepadNoteSearchSeparator";
    separator.translatesAutoresizingMaskIntoConstraints = NO;
    separator.accessibilityElement = NO;
    self.resultsSeparator = separator;

    self.collapsedBottom = [self.searchField.bottomAnchor constraintEqualToAnchor:content.bottomAnchor constant:-8];
    self.resultsHeight = [resultsView.heightAnchor constraintEqualToConstant:0];
    self.resultsHeight.priority = NSLayoutPriorityWindowSizeStayPut - 1;
    self.resultsConstraints = @[
        [separator.leadingAnchor constraintEqualToAnchor:self.searchField.leadingAnchor],
        [separator.trailingAnchor constraintEqualToAnchor:self.searchField.trailingAnchor],
        [separator.topAnchor constraintEqualToAnchor:self.searchField.bottomAnchor constant:6],
        [separator.heightAnchor constraintEqualToConstant:1],
        [resultsView.leadingAnchor constraintEqualToAnchor:self.searchField.leadingAnchor],
        [resultsView.trailingAnchor constraintEqualToAnchor:self.searchField.trailingAnchor],
        [resultsView.topAnchor constraintEqualToAnchor:separator.bottomAnchor constant:4],
        [resultsView.bottomAnchor constraintEqualToAnchor:content.bottomAnchor constant:-8],
        self.resultsHeight,
    ];
    [NSLayoutConstraint activateConstraints:@[
        [self.searchField.topAnchor constraintEqualToAnchor:content.topAnchor constant:8],
        [self.searchField.leadingAnchor constraintEqualToAnchor:content.leadingAnchor constant:14],
        [self.searchField.trailingAnchor constraintEqualToAnchor:content.trailingAnchor constant:-14],
        [self.searchField.heightAnchor constraintEqualToConstant:36],
        self.collapsedBottom,
    ]];
    self.view = panel;
}

- (void)showGroups:(NSArray<NPNoteSearchGroup *> *)groups {
    [self showGroups:groups previousPage:nil nextPage:nil];
}

- (void)showGroups:(NSArray<NPNoteSearchGroup *> *)groups previousPage:(void (^)(void))previousPage
           nextPage:(void (^)(void))nextPage {
    [self.results showGroups:groups previousPage:previousPage nextPage:nextPage];
    [self fitResultsWithMinimumHeight:groups.count ? 112 : 0];
}

- (void)showSearching {
    [self.results showSearching];
    [self fitResultsWithMinimumHeight:self.resultsHeight.constant];
}

- (void)fitResultsWithMinimumHeight:(CGFloat)minimumHeight {
    NSBox *panel = (NSBox *)self.view;
    CGFloat preferredHeight = self.results.preferredContentSize.height;
    self.resultsHeight.constant = MAX(minimumHeight, preferredHeight);
    // Size the result list with the popup's constraints so its preference cannot resize the window.
    self.results.preferredContentSize = NSZeroSize;
    NSView *resultsView = self.results.view;
    if (!resultsView.superview) {
        self.collapsedBottom.active = NO;
        [panel.contentView addSubview:self.resultsSeparator];
        [panel.contentView addSubview:resultsView];
        [NSLayoutConstraint activateConstraints:self.resultsConstraints];
        resultsView.hidden = NO;
    }
}

- (void)clearResults {
    if (!self.isViewLoaded || !self.results.view.superview) return;
    [NSLayoutConstraint deactivateConstraints:self.resultsConstraints];
    self.results.view.hidden = YES;
    [self.results.view removeFromSuperview];
    [self.resultsSeparator removeFromSuperview];
    self.collapsedBottom.active = YES;
    [self.results showGroups:@[]];
}

@end
