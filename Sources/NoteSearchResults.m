#import "NoteSearchResults.h"

@interface NPNoteSearchResultRow : NSObject
@property (nonatomic, strong) NPNoteSearchGroup *group;
@property (nonatomic, strong) NPNoteSearchMatch *match;
@end

@implementation NPNoteSearchResultRow
@end

@interface NPNoteSearchResults () <NSTableViewDataSource, NSTableViewDelegate>
@property (nonatomic, copy) void (^openResult)(NPNote *, NPNoteSearchMatch *);
@property (nonatomic, copy) NSArray<NPNoteSearchResultRow *> *rows;
@property (nonatomic, strong) NSTableView *table;
@end

@implementation NPNoteSearchResults

- (instancetype)initWithOpenResult:(void (^)(NPNote *, NPNoteSearchMatch *))openResult {
    self = [super initWithNibName:nil bundle:nil];
    if (self) _openResult = [openResult copy];
    return self;
}

- (void)loadView {
    NSScrollView *scroll = [[NSScrollView alloc] initWithFrame:NSMakeRect(0, 0, 360, 52)];
    scroll.drawsBackground = NO;
    scroll.hasVerticalScroller = YES;
    scroll.autohidesScrollers = YES;
    self.table = [[NSTableView alloc] initWithFrame:scroll.contentView.bounds];
    self.table.identifier = @"NotepadNoteSearchResults";
    self.table.accessibilityLabel = @"Note search results";
    self.table.style = NSTableViewStylePlain;
    self.table.rowHeight = 28;
    self.table.intercellSpacing = NSMakeSize(0, 0);
    self.table.headerView = nil;
    self.table.backgroundColor = NSColor.clearColor;
    self.table.columnAutoresizingStyle = NSTableViewUniformColumnAutoresizingStyle;
    [self.table addTableColumn:[[NSTableColumn alloc] initWithIdentifier:@"Result"]];
    self.table.dataSource = self;
    self.table.delegate = self;
    scroll.documentView = self.table;
    NSBox *surface = [[NSBox alloc] initWithFrame:scroll.frame];
    surface.boxType = NSBoxCustom;
    surface.cornerRadius = 8;
    surface.borderWidth = 1;
    surface.borderColor = NSColor.separatorColor;
    surface.fillColor = NSColor.controlBackgroundColor;
    surface.contentViewMargins = NSMakeSize(1, 1);
    surface.contentView = scroll;
    self.view = surface;
}

- (void)showGroups:(NSArray<NPNoteSearchGroup *> *)groups {
    (void)self.view;
    NSMutableArray<NPNoteSearchResultRow *> *rows = [NSMutableArray array];
    for (NPNoteSearchGroup *group in groups) {
        NPNoteSearchResultRow *heading = [NPNoteSearchResultRow new];
        heading.group = group;
        [rows addObject:heading];
        for (NPNoteSearchMatch *match in group.matches) {
            NPNoteSearchResultRow *row = [NPNoteSearchResultRow new];
            row.group = group;
            row.match = match;
            [rows addObject:row];
        }
    }
    self.rows = rows;
    [self.table deselectAll:nil];
    [self.table reloadData];
    [self.table scrollRowToVisible:0];
    self.preferredContentSize = NSMakeSize(360, MIN(320, MAX(52, self.table.rowHeight * rows.count + 2)));
}

- (NSInteger)numberOfRowsInTableView:(NSTableView *)tableView { return MAX(1, (NSInteger)self.rows.count); }

- (BOOL)tableView:(NSTableView *)tableView shouldSelectRow:(NSInteger)index {
    if (index < 0 || index >= (NSInteger)self.rows.count) return NO;
    NPNoteSearchResultRow *row = self.rows[index];
    return row.match != nil || row.group.titleMatched;
}

- (NSView *)tableView:(NSTableView *)tableView viewForTableColumn:(NSTableColumn *)column row:(NSInteger)index {
    NPNoteSearchResultRow *row = self.rows.count ? self.rows[index] : nil;
    NSString *title = row.match.excerpt ?: row.group.title ?: @"No matching notes";
    NSFont *font = [NSFont systemFontOfSize:13 weight:row && !row.match ? NSFontWeightSemibold : NSFontWeightRegular];
    NSControl *text;
    if ([self tableView:tableView shouldSelectRow:index]) {
        NSButton *button = [NSButton buttonWithTitle:title target:self action:@selector(openClickedResult:)];
        button.tag = index;
        button.bordered = NO;
        button.alignment = NSTextAlignmentLeft;
        button.accessibilityHelp = row.match ? row.group.title : nil;
        text = button;
    } else {
        NSTextField *label = [NSTextField labelWithString:title];
        if (!row) label.textColor = NSColor.secondaryLabelColor;
        text = label;
    }
    text.font = font;
    text.cell.lineBreakMode = NSLineBreakByTruncatingTail;
    [text setContentCompressionResistancePriority:NSLayoutPriorityDefaultLow forOrientation:NSLayoutConstraintOrientationHorizontal];
    NSTableCellView *cell = [[NSTableCellView alloc] initWithFrame:NSZeroRect];
    text.translatesAutoresizingMaskIntoConstraints = NO;
    [cell addSubview:text];
    [NSLayoutConstraint activateConstraints:@[
        [text.leadingAnchor constraintEqualToAnchor:cell.leadingAnchor constant:row.match ? 24 : 12],
        [text.trailingAnchor constraintEqualToAnchor:cell.trailingAnchor constant:-12],
        [text.topAnchor constraintEqualToAnchor:cell.topAnchor],
        [text.bottomAnchor constraintEqualToAnchor:cell.bottomAnchor],
    ]];
    return cell;
}

- (void)moveSelectionBy:(NSInteger)offset {
    if (!offset) return;
    NSInteger index = self.table.selectedRow;
    if (index < 0 && offset < 0) index = (NSInteger)self.rows.count;
    for (index += offset; index >= 0 && index < (NSInteger)self.rows.count; index += offset) {
        if (![self tableView:self.table shouldSelectRow:index]) continue;
        [self.table selectRowIndexes:[NSIndexSet indexSetWithIndex:index] byExtendingSelection:NO];
        [self.table scrollRowToVisible:index];
        return;
    }
}

- (void)openResultAtIndex:(NSInteger)index {
    if (![self tableView:self.table shouldSelectRow:index]) return;
    NPNoteSearchResultRow *row = self.rows[index];
    self.openResult(row.group.note, row.match);
}

- (void)openClickedResult:(NSButton *)sender {
    [self openResultAtIndex:sender.tag];
}

- (void)openSelectedResult {
    if (self.table.selectedRow < 0) [self moveSelectionBy:1];
    [self openResultAtIndex:self.table.selectedRow];
}

@end
