#import "FeatureOverview.h"
#import "Appearance.h"

@interface NPFeatureOverviewDocument : NSView
@end

@implementation NPFeatureOverviewDocument
- (BOOL)isFlipped { return YES; }
@end

static NSTextField *OverviewLabel(NSString *text, CGFloat size, NSFontWeight weight, NSColor *color) {
    NSTextField *label = [NSTextField wrappingLabelWithString:text];
    label.font = [NSFont systemFontOfSize:size weight:weight];
    label.textColor = color;
    [label setContentCompressionResistancePriority:NSLayoutPriorityDefaultLow
                                    forOrientation:NSLayoutConstraintOrientationHorizontal];
    return label;
}

static NSStackView *OverviewColumn(NSArray<NSView *> *items, CGFloat spacing) {
    NSStackView *column = [NSStackView stackViewWithViews:items];
    column.orientation = NSUserInterfaceLayoutOrientationVertical;
    column.alignment = NSLayoutAttributeLeading;
    column.distribution = NSStackViewDistributionFill;
    column.spacing = spacing;
    for (NSView *item in items) {
        [item.widthAnchor constraintEqualToAnchor:column.widthAnchor].active = YES;
    }
    return column;
}

static NSView *OverviewRow(NSString *symbol, NSString *title, NSString *description) {
    NSImageView *icon = [[NSImageView alloc] initWithFrame:NSZeroRect];
    NSImage *image = [NSImage imageWithSystemSymbolName:symbol accessibilityDescription:nil];
    icon.image = [image imageWithSymbolConfiguration:[NSImageSymbolConfiguration configurationWithPointSize:15
                                                                                                   weight:NSFontWeightMedium]];
    icon.contentTintColor = NPAppearanceGray(0.55, 0.58);
    icon.accessibilityElement = NO;
    [NSLayoutConstraint activateConstraints:@[
        [icon.widthAnchor constraintEqualToConstant:22],
        [icon.heightAnchor constraintEqualToConstant:20],
    ]];

    NSView *labels = OverviewColumn(@[
        OverviewLabel(title, 14, NSFontWeightSemibold, NSColor.labelColor),
        OverviewLabel(description, 13, NSFontWeightRegular, NSColor.secondaryLabelColor),
    ], 3);
    NSStackView *row = [NSStackView stackViewWithViews:@[icon, labels]];
    row.spacing = 12;
    row.alignment = NSLayoutAttributeTop;
    row.distribution = NSStackViewDistributionFill;
    return row;
}

static void CenterOverviewColumn(NSView *column, NSView *container) {
    NSLayoutConstraint *width = [column.widthAnchor constraintEqualToAnchor:container.widthAnchor constant:-48];
    width.priority = NSLayoutPriorityWindowSizeStayPut - 1;
    [NSLayoutConstraint activateConstraints:@[
        [column.centerXAnchor constraintEqualToAnchor:container.centerXAnchor],
        [column.widthAnchor constraintLessThanOrEqualToConstant:540],
        width,
    ]];
}

@interface NPFeatureOverview ()
@property (nonatomic, copy) void (^startWriting)(void);
@property (nonatomic, strong, readwrite) NSButton *startWritingButton;
@end

@implementation NPFeatureOverview

- (instancetype)initWithStartWriting:(void (^)(void))startWriting {
    self = [super initWithNibName:nil bundle:nil];
    if (self) {
        _startWriting = [startWriting copy];
        _startWritingButton = [NSButton buttonWithTitle:@"Start Writing" target:self action:@selector(startWriting:)];
        _startWritingButton.identifier = @"NotepadStartWritingButton";
        _startWritingButton.accessibilityIdentifier = _startWritingButton.identifier;
        _startWritingButton.bezelStyle = NSBezelStyleRounded;
        _startWritingButton.controlSize = NSControlSizeLarge;
        _startWritingButton.keyEquivalent = @"\r";
        _startWritingButton.translatesAutoresizingMaskIntoConstraints = NO;
    }
    return self;
}

- (void)loadView {
    NSBox *surface = [[NSBox alloc] initWithFrame:NSZeroRect];
    surface.identifier = @"NotepadFeatureOverview";
    surface.boxType = NSBoxCustom;
    surface.borderWidth = 0;
    surface.contentViewMargins = NSZeroSize;
    surface.fillColor = NPAppearanceGray(1, 0.11);
    NSView *root = surface.contentView;

    NSScrollView *scroll = [[NSScrollView alloc] initWithFrame:NSZeroRect];
    scroll.identifier = @"NotepadFeatureOverviewScrollView";
    scroll.hasVerticalScroller = YES;
    scroll.autohidesScrollers = YES;
    scroll.drawsBackground = NO;
    scroll.translatesAutoresizingMaskIntoConstraints = NO;
    NSView *document = [[NPFeatureOverviewDocument alloc] initWithFrame:NSZeroRect];
    document.translatesAutoresizingMaskIntoConstraints = NO;
    scroll.documentView = document;
    [root addSubview:scroll];

    NSTextField *heading = OverviewLabel(@"Welcome to Notepad", 27, NSFontWeightBold, NSColor.labelColor);
    NSStackView *intro = OverviewColumn(@[
        heading,
        OverviewLabel(@"Start with plain text. Open Notepad → Settings (⌘,) to enable optional tools when you need them.",
                      14, NSFontWeightRegular, NSColor.secondaryLabelColor),
    ], 6);
    NSStackView *body = OverviewColumn(@[
        intro,
        OverviewRow(@"doc.text", @"Write and save",
                    @"Open text or Markdown files with ⌘O and save with ⌘S. Notepad saves your drafts as you type and reopens them by default."),
        OverviewRow(@"square.on.square", @"Use tabs and Find",
                    @"Press ⌘T for a new tab. Use Edit → Find to find text in your current note."),
        OverviewRow(@"text.alignleft", @"Pick your writing tools",
                    @"In Settings → Editing → Writing, enable Markdown formatting, spelling hints, line wrapping, or clickable pasted links."),
        OverviewRow(@"checkmark.square", @"Organize tasks",
                    @"In Settings → Editing, enable checkboxes and list reordering under Checklists. Enable Kanban board under Organization, then open it from View."),
        OverviewRow(@"sidebar.left", @"Set up your tabs",
                    @"In Settings → Tabs & Drafts, enable the sidebar, tab reordering, or Search across notes to find text in open tabs with ⌘F."),
        OverviewRow(@"paintpalette", @"Make it yours",
                    @"In Settings → Appearance, choose a theme and font, or adjust the text size and editor transparency."),
        OverviewRow(@"arrow.down.circle", @"Get updates",
                    @"Notepad checks for updates by default. You can change this in Settings → Updates."),
    ], 18);
    [body setCustomSpacing:26 afterView:intro];
    body.translatesAutoresizingMaskIntoConstraints = NO;
    [document addSubview:body];
    CenterOverviewColumn(body, document);

    NSBox *divider = [[NSBox alloc] initWithFrame:NSZeroRect];
    divider.boxType = NSBoxSeparator;
    divider.translatesAutoresizingMaskIntoConstraints = NO;
    [root addSubview:divider];

    NSView *footer = [[NSView alloc] initWithFrame:NSZeroRect];
    footer.translatesAutoresizingMaskIntoConstraints = NO;
    [root addSubview:footer];
    [footer addSubview:self.startWritingButton];
    CenterOverviewColumn(footer, root);

    [NSLayoutConstraint activateConstraints:@[
        [document.widthAnchor constraintEqualToAnchor:scroll.contentView.widthAnchor],
        [body.topAnchor constraintEqualToAnchor:document.topAnchor constant:28],
        [body.bottomAnchor constraintEqualToAnchor:document.bottomAnchor constant:-24],
        [scroll.leadingAnchor constraintEqualToAnchor:root.leadingAnchor],
        [scroll.trailingAnchor constraintEqualToAnchor:root.trailingAnchor],
        [scroll.topAnchor constraintEqualToAnchor:root.topAnchor],
        [scroll.bottomAnchor constraintEqualToAnchor:divider.topAnchor],
        [divider.leadingAnchor constraintEqualToAnchor:root.leadingAnchor],
        [divider.trailingAnchor constraintEqualToAnchor:root.trailingAnchor],
        [divider.heightAnchor constraintEqualToConstant:1],
        [footer.topAnchor constraintEqualToAnchor:divider.bottomAnchor],
        [footer.bottomAnchor constraintEqualToAnchor:root.bottomAnchor],
        [footer.heightAnchor constraintEqualToConstant:57],
        [self.startWritingButton.centerYAnchor constraintEqualToAnchor:footer.centerYAnchor],
        [self.startWritingButton.trailingAnchor constraintEqualToAnchor:footer.trailingAnchor],
    ]];
    self.view = surface;
}

- (void)startWriting:(id)sender {
    self.startWriting();
}

@end
