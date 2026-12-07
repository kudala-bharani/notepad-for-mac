#import "NoteSearchResults.h"

@interface NPNoteSearchResultsScrollView : NSScrollView
@end

@implementation NPNoteSearchResultsScrollView {
    NSTrackingArea *_cursorTrackingArea;
}

- (void)resetCursorRects {
    [super resetCursorRects];
    NSRect visible = self.visibleRect;
    if (!NSIsEmptyRect(visible)) [self addCursorRect:visible cursor:NSCursor.arrowCursor];
}

- (void)updateTrackingAreas {
    [super updateTrackingAreas];
    if (_cursorTrackingArea) [self removeTrackingArea:_cursorTrackingArea];
    NSTrackingAreaOptions options = NSTrackingCursorUpdate | NSTrackingMouseEnteredAndExited |
        NSTrackingMouseMoved | NSTrackingActiveInKeyWindow | NSTrackingInVisibleRect;
    _cursorTrackingArea = [[NSTrackingArea alloc] initWithRect:NSZeroRect options:options owner:self userInfo:nil];
    [self addTrackingArea:_cursorTrackingArea];
}

- (void)updateResultCursorAtWindowPoint:(NSPoint)windowPoint {
    if (self.isHiddenOrHasHiddenAncestor ||
        !NSMouseInRect([self convertPoint:windowPoint fromView:nil], self.visibleRect, self.isFlipped)) return;
    NSView *content = self.window.contentView;
    NSPoint hitPoint = [content.superview convertPoint:windowPoint fromView:nil];
    if ([[content hitTest:hitPoint] isDescendantOf:self]) [NSCursor.arrowCursor set];
}

- (void)cursorUpdate:(NSEvent *)event {
    [self updateResultCursorAtWindowPoint:event.locationInWindow];
}

- (void)mouseEntered:(NSEvent *)event {
    [self updateResultCursorAtWindowPoint:event.locationInWindow];
}

- (void)mouseMoved:(NSEvent *)event {
    // The field editor can retain its I-beam when AppKit skips a cursor update inside the window.
    [self updateResultCursorAtWindowPoint:event.locationInWindow];
}

@end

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
    NSScrollView *scroll = [[NPNoteSearchResultsScrollView alloc] initWithFrame:NSMakeRect(0, 0, 360, 52)];
    scroll.drawsBackground = NO;
    scroll.hasVerticalScroller = YES;
    scroll.verticalScroller.controlSize = NSControlSizeSmall;
    scroll.autohidesScrollers = YES;
    self.table = [[NSTableView alloc] initWithFrame:scroll.contentView.bounds];
    self.table.identifier = @"NotepadNoteSearchResults";
    self.table.accessibilityLabel = @"Note search results";
    self.table.style = NSTableViewStylePlain;
    self.table.rowHeight = 32;
    self.table.usesAutomaticRowHeights = YES;
    self.table.intercellSpacing = NSMakeSize(0, 0);
    self.table.headerView = nil;
    self.table.backgroundColor = NSColor.clearColor;
    self.table.columnAutoresizingStyle = NSTableViewUniformColumnAutoresizingStyle;
    NSTableColumn *column = [[NSTableColumn alloc] initWithIdentifier:@"Result"];
    column.minWidth = 0;
    column.width = NSWidth(self.table.bounds);
    [self.table addTableColumn:column];
    self.table.target = self;
    self.table.action = @selector(openClickedResult:);
    self.table.dataSource = self;
    self.table.delegate = self;
    scroll.documentView = self.table;
    self.view = scroll;
}

- (void)viewDidLayout {
    [super viewDidLayout];
    NSTableColumn *column = self.table.tableColumns.firstObject;
    CGFloat width = NSWidth(self.table.enclosingScrollView.contentView.bounds);
    if (width > 0 && fabs(column.width - width) > 0.5) column.width = width;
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
    NSFont *font = [NSFont systemFontOfSize:12.5 weight:row && !row.match ? NSFontWeightSemibold : NSFontWeightRegular];
    NSMutableAttributedString *content = [[NSMutableAttributedString alloc] initWithString:title
        attributes:@{NSFontAttributeName: font}];
    NSRange matchRange = row.match ? row.match.excerptMatchRange :
        (row ? row.group.titleMatchRange : NSMakeRange(NSNotFound, 0));
    if (matchRange.location != NSNotFound && matchRange.length) {
        [content addAttributes:@{
            NSFontAttributeName: [NSFont systemFontOfSize:12.5 weight:NSFontWeightBold],
            NSBackgroundColorAttributeName: [NSColor.controlAccentColor colorWithAlphaComponent:0.22],
        } range:matchRange];
    }

    NSTextField *label = [NSTextField wrappingLabelWithString:title];
    // The table opens this match. A selectable label instead installs an I-beam over its text.
    label.selectable = NO;
    label.attributedStringValue = content;
    label.accessibilityHelp = row.match ? row.group.title : nil;
    if (!row) label.textColor = NSColor.secondaryLabelColor;
    [label setContentCompressionResistancePriority:NSLayoutPriorityDefaultLow forOrientation:NSLayoutConstraintOrientationHorizontal];
    NSTableCellView *cell = [[NSTableCellView alloc] initWithFrame:NSZeroRect];
    label.translatesAutoresizingMaskIntoConstraints = NO;
    [cell addSubview:label];
    cell.textField = label;
    [NSLayoutConstraint activateConstraints:@[
        [label.leadingAnchor constraintEqualToAnchor:cell.leadingAnchor constant:row.match ? 21 : 10],
        [label.trailingAnchor constraintEqualToAnchor:cell.trailingAnchor constant:-12],
        [label.topAnchor constraintEqualToAnchor:cell.topAnchor constant:6],
        [label.bottomAnchor constraintEqualToAnchor:cell.bottomAnchor constant:-6],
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

- (void)openClickedResult:(NSTableView *)sender {
    [self openResultAtIndex:sender.clickedRow];
}

- (void)openSelectedResult {
    if (self.table.selectedRow < 0) [self moveSelectionBy:1];
    [self openResultAtIndex:self.table.selectedRow];
}

@end
