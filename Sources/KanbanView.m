#import "KanbanView.h"
#import "Appearance.h"
#import "KanbanBoard.h"
#include <math.h>

static NSPasteboardType const NPKanbanCardPasteboardType = @"com.kudala.notepad.kanban-card";

static NSString *ColumnTitle(NPKanbanColumn column) {
    return @[@"To Do", @"Doing", @"Done"][column];
}

static NSIndexPath *CardPosition(NPKanbanColumn column, NSUInteger row) {
    NSUInteger indexes[] = {column, row};
    return [NSIndexPath indexPathWithIndexes:indexes length:2];
}

static NSBox *BoardSurface(NSColor *color, CGFloat radius) {
    NSBox *box = [[NSBox alloc] initWithFrame:NSZeroRect];
    box.boxType = NSBoxCustom;
    box.borderWidth = 1;
    box.borderColor = NPAppearanceGray(0.91, 0.20);
    box.cornerRadius = radius;
    box.fillColor = color;
    box.contentViewMargins = NSZeroSize;
    return box;
}

static void FillSurface(NSBox *box, NSView *view) {
    NSView *surface = box.contentView;
    view.translatesAutoresizingMaskIntoConstraints = NO;
    [surface addSubview:view];
    [NSLayoutConstraint activateConstraints:@[
        [view.topAnchor constraintEqualToAnchor:surface.topAnchor],
        [view.leadingAnchor constraintEqualToAnchor:surface.leadingAnchor],
        [view.trailingAnchor constraintEqualToAnchor:surface.trailingAnchor],
        [view.bottomAnchor constraintEqualToAnchor:surface.bottomAnchor],
    ]];
}

@interface NPKanbanDocumentView : NSView
@end

@implementation NPKanbanDocumentView
- (BOOL)isFlipped { return YES; }
@end

@interface NPKanbanCardAction : NSButton
@property (nonatomic, strong) NSIndexPath *position;
@end

@implementation NPKanbanCardAction
@end

@interface NPKanbanCardButton : NPKanbanCardAction <NSDraggingSource>
@property (nonatomic, weak) NSView *card;
@end

@implementation NPKanbanCardButton {
    NSPoint _press;
    BOOL _trackingClick;
}

- (void)mouseDown:(NSEvent *)event {
    _press = event.locationInWindow;
    _trackingClick = YES;
}

- (void)mouseDragged:(NSEvent *)event {
    NSPoint point = event.locationInWindow;
    if (!_trackingClick || hypot(point.x - _press.x, point.y - _press.y) < 4) return;
    _trackingClick = NO;

    NSView *card = self.card;
    NSBitmapImageRep *bitmap = [card bitmapImageRepForCachingDisplayInRect:card.bounds];
    if (!bitmap) return;
    [card cacheDisplayInRect:card.bounds toBitmapImageRep:bitmap];
    NSImage *image = [[NSImage alloc] initWithSize:card.bounds.size];
    [image addRepresentation:bitmap];

    NSPasteboardItem *marker = [[NSPasteboardItem alloc] init];
    [marker setString:@"card" forType:NPKanbanCardPasteboardType];
    NSDraggingItem *item = [[NSDraggingItem alloc] initWithPasteboardWriter:marker];
    [item setDraggingFrame:[self convertRect:card.bounds fromView:card] contents:image];
    [self beginDraggingSessionWithItems:@[item] event:event source:self];
}

- (void)mouseUp:(NSEvent *)event {
    BOOL clicked = _trackingClick && NSPointInRect([self convertPoint:event.locationInWindow fromView:nil], self.bounds);
    _trackingClick = NO;
    if (clicked) [self performClick:nil];
}

- (NSDragOperation)draggingSession:(NSDraggingSession *)session sourceOperationMaskForDraggingContext:(NSDraggingContext)context {
    return context == NSDraggingContextWithinApplication ? NSDragOperationMove : NSDragOperationNone;
}

@end

@interface NPKanbanView () <NSTextFieldDelegate, NSDraggingDestination>
@property (nonatomic, strong) NPKanbanBoard *board;
@property (nonatomic, copy) BOOL (^update)(BOOL (^change)(NPKanbanBoard *candidate));
@property (nonatomic, strong) NSScrollView *scrollView;
@property (nonatomic, strong) NSStackView *columns;
@property (nonatomic, strong) NSBox *dropIndicator;
@property (nonatomic, copy) NSArray<NSLayoutConstraint *> *compactWidths;
@property (nonatomic, copy) NSArray<NSStackView *> *cardLists;
@property (nonatomic, weak) NSButton *sheetSubmit;
@property (nonatomic) BOOL compact;
@end

@implementation NPKanbanView

- (instancetype)initWithBoard:(NPKanbanBoard *)board
                       update:(BOOL (^)(BOOL (^change)(NPKanbanBoard *candidate)))update {
    self = [super initWithFrame:NSZeroRect];
    if (!self) return nil;
    _update = [update copy];

    NSScrollView *scroll = [[NSScrollView alloc] initWithFrame:self.bounds];
    scroll.autoresizingMask = NSViewWidthSizable | NSViewHeightSizable;
    scroll.backgroundColor = NPAppearanceGray(1, 0.11);
    scroll.hasVerticalScroller = YES;
    scroll.scrollerStyle = NSScrollerStyleOverlay;
    scroll.autohidesScrollers = YES;
    [self addSubview:scroll];
    _scrollView = scroll;
    [self registerForDraggedTypes:@[NPKanbanCardPasteboardType]];

    NSView *document = [[NPKanbanDocumentView alloc] initWithFrame:NSZeroRect];
    document.translatesAutoresizingMaskIntoConstraints = NO;
    scroll.documentView = document;

    _columns = [NSStackView stackViewWithViews:@[]];
    _columns.spacing = 12;
    [document addSubview:_columns];
    _dropIndicator = BoardSurface(NSColor.controlAccentColor, 1);
    _dropIndicator.borderWidth = 0;
    _dropIndicator.hidden = YES;
    _dropIndicator.identifier = @"NotepadKanbanDropIndicator";
    _dropIndicator.accessibilityElement = NO;
    [document addSubview:_dropIndicator positioned:NSWindowAbove relativeTo:_columns];
    NSLayoutConstraint *preferredWidth = [_columns.widthAnchor constraintEqualToAnchor:document.widthAnchor constant:-32];
    preferredWidth.priority = NSLayoutPriorityWindowSizeStayPut - 1;
    [NSLayoutConstraint activateConstraints:@[
        [document.widthAnchor constraintEqualToAnchor:scroll.contentView.widthAnchor],
        [_columns.centerXAnchor constraintEqualToAnchor:document.centerXAnchor],
        [_columns.topAnchor constraintEqualToAnchor:document.topAnchor constant:16],
        [_columns.bottomAnchor constraintEqualToAnchor:document.bottomAnchor constant:-16],
        [_columns.widthAnchor constraintLessThanOrEqualToConstant:1080],
        preferredWidth,
    ]];

    NSMutableArray *widths = [NSMutableArray array];
    NSMutableArray *lists = [NSMutableArray array];
    for (NPKanbanColumn column = NPKanbanColumnToDo; column < NPKanbanColumnCount; column++) {
        NSStackView *cards = [NSStackView stackViewWithViews:@[]];
        cards.orientation = NSUserInterfaceLayoutOrientationVertical;
        cards.alignment = NSLayoutAttributeLeading;
        cards.spacing = 8;

        NSTextField *title = [NSTextField labelWithString:ColumnTitle(column)];
        title.font = [NSFont systemFontOfSize:14 weight:NSFontWeightSemibold];
        [title setContentHuggingPriority:NSLayoutPriorityDefaultLow forOrientation:NSLayoutConstraintOrientationHorizontal];
        NSButton *add = [NSButton buttonWithTitle:@"Add Card" target:self action:@selector(addCard:)];
        add.controlSize = NSControlSizeSmall;
        add.accessibilityLabel = [@"Add card to " stringByAppendingString:ColumnTitle(column)];
        add.identifier = [NSString stringWithFormat:@"NotepadKanbanAddCard%lu", (unsigned long)column];
        add.tag = column;
        NSStackView *header = [NSStackView stackViewWithViews:@[title, add]];
        header.alignment = NSLayoutAttributeCenterY;
        header.spacing = 6;

        NSStackView *body = [NSStackView stackViewWithViews:@[header, cards]];
        body.orientation = NSUserInterfaceLayoutOrientationVertical;
        body.alignment = NSLayoutAttributeLeading;
        body.spacing = 12;
        body.edgeInsets = NSEdgeInsetsMake(12, 12, 12, 12);
        [header.widthAnchor constraintEqualToAnchor:body.widthAnchor constant:-24].active = YES;
        [cards.widthAnchor constraintEqualToAnchor:header.widthAnchor].active = YES;

        NSBox *panel = BoardSurface(NPAppearanceGray(0.985, 0.125), 11);
        panel.identifier = [NSString stringWithFormat:@"NotepadKanbanColumn%lu", (unsigned long)column];
        FillSurface(panel, body);
        // The stack can stretch the drop area without stretching the visible column.
        NSView *dropArea = [[NSView alloc] initWithFrame:NSZeroRect];
        panel.translatesAutoresizingMaskIntoConstraints = NO;
        [dropArea addSubview:panel];
        NSLayoutConstraint *preferredBottom = [panel.bottomAnchor constraintEqualToAnchor:dropArea.bottomAnchor];
        preferredBottom.priority = 1;
        [NSLayoutConstraint activateConstraints:@[
            [panel.topAnchor constraintEqualToAnchor:dropArea.topAnchor],
            [panel.leadingAnchor constraintEqualToAnchor:dropArea.leadingAnchor],
            [panel.trailingAnchor constraintEqualToAnchor:dropArea.trailingAnchor],
            [panel.bottomAnchor constraintLessThanOrEqualToAnchor:dropArea.bottomAnchor],
            preferredBottom,
        ]];
        [_columns addArrangedSubview:dropArea];
        [widths addObject:[dropArea.widthAnchor constraintEqualToAnchor:_columns.widthAnchor]];
        [lists addObject:cards];
    }
    _compactWidths = [widths copy];
    _cardLists = [lists copy];
    [self updateColumnsForWidth];
    [self refreshWithBoard:board];
    return self;
}

- (void)layout {
    [self updateColumnsForWidth];
    [super layout];
}

- (void)updateColumnsForWidth {
    BOOL compact = NSWidth(self.bounds) < 620;
    if (compact == self.compact) return;
    self.compact = compact;
    [NSLayoutConstraint deactivateConstraints:self.compactWidths];
    self.columns.orientation = compact ? NSUserInterfaceLayoutOrientationVertical : NSUserInterfaceLayoutOrientationHorizontal;
    self.columns.alignment = compact ? NSLayoutAttributeLeading : NSLayoutAttributeTop;
    self.columns.distribution = compact ? NSStackViewDistributionFill : NSStackViewDistributionFillEqually;
    if (compact) [NSLayoutConstraint activateConstraints:self.compactWidths];
}

- (void)refreshWithBoard:(NPKanbanBoard *)board {
    self.board = board;
    self.dropIndicator.hidden = YES;
    for (NPKanbanColumn column = NPKanbanColumnToDo; column < NPKanbanColumnCount; column++) {
        NSStackView *list = self.cardLists[column];
        for (NSView *card in list.arrangedSubviews) [card removeFromSuperview];
        NSArray<NSString *> *cards = [board cardsInColumn:column];
        if (cards.count == 0) {
            NSTextField *empty = [NSTextField labelWithString:@"No cards"];
            empty.textColor = NSColor.secondaryLabelColor;
            empty.font = [NSFont systemFontOfSize:12];
            [list addArrangedSubview:empty];
        }
        for (NSUInteger row = 0; row < cards.count; row++) {
            NSView *card = [self cardWithText:cards[row] column:column row:row];
            [list addArrangedSubview:card];
            [card.widthAnchor constraintEqualToAnchor:list.widthAnchor].active = YES;
        }
    }
    [self.window recalculateKeyViewLoop];
}

- (NSView *)cardWithText:(NSString *)text column:(NPKanbanColumn)column row:(NSUInteger)row {
    NSString *suffix = [NSString stringWithFormat:@"%lu-%lu", (unsigned long)column, (unsigned long)row];
    NSIndexPath *position = CardPosition(column, row);
    NSBox *card = BoardSurface(NPAppearanceGray(1, 0.11), 9);
    card.identifier = [@"NotepadKanbanCard" stringByAppendingString:suffix];

    NSTextField *label = [NSTextField wrappingLabelWithString:text];
    label.font = [NSFont systemFontOfSize:12.5];
    label.maximumNumberOfLines = 3;
    label.accessibilityElement = NO;
    label.translatesAutoresizingMaskIntoConstraints = NO;
    [label setContentCompressionResistancePriority:NSLayoutPriorityDefaultLow forOrientation:NSLayoutConstraintOrientationHorizontal];
    [card.contentView addSubview:label];

    NPKanbanCardAction *remove = [[NPKanbanCardAction alloc] initWithFrame:NSZeroRect];
    remove.position = position;
    remove.identifier = [@"NotepadKanbanDeleteCard" stringByAppendingString:suffix];
    remove.image = [NSImage imageWithSystemSymbolName:@"trash" accessibilityDescription:nil];
    remove.symbolConfiguration = [NSImageSymbolConfiguration configurationWithPointSize:12 weight:NSFontWeightRegular];
    remove.imageScaling = NSImageScaleNone;
    remove.contentTintColor = NSColor.secondaryLabelColor;
    remove.bordered = NO;
    remove.toolTip = @"Delete card";
    remove.accessibilityLabel = [@"Delete card " stringByAppendingString:text];
    remove.target = self;
    remove.action = @selector(deleteCard:);
    remove.translatesAutoresizingMaskIntoConstraints = NO;
    [card.contentView addSubview:remove];

    NPKanbanCardButton *edit = [[NPKanbanCardButton alloc] initWithFrame:NSZeroRect];
    edit.position = position;
    edit.card = card;
    edit.identifier = [@"NotepadKanbanEditCard" stringByAppendingString:suffix];
    edit.title = @"";
    edit.bordered = NO;
    edit.transparent = YES;
    edit.focusRingType = NSFocusRingTypeExterior;
    edit.toolTip = @"Click to edit. Drag to move.";
    edit.accessibilityLabel = [@"Edit card " stringByAppendingString:text];
    edit.target = self;
    edit.action = @selector(editCard:);
    edit.translatesAutoresizingMaskIntoConstraints = NO;
    [card.contentView addSubview:edit positioned:NSWindowAbove relativeTo:label];
    [self addAccessibleMoveActionsToCard:edit];

    NSView *surface = card.contentView;
    [NSLayoutConstraint activateConstraints:@[
        [surface.heightAnchor constraintGreaterThanOrEqualToConstant:40],
        [label.leadingAnchor constraintEqualToAnchor:surface.leadingAnchor constant:10],
        [label.trailingAnchor constraintEqualToAnchor:remove.leadingAnchor constant:-4],
        [label.topAnchor constraintGreaterThanOrEqualToAnchor:surface.topAnchor constant:8],
        [label.bottomAnchor constraintLessThanOrEqualToAnchor:surface.bottomAnchor constant:-8],
        [label.centerYAnchor constraintEqualToAnchor:surface.centerYAnchor],
        [remove.trailingAnchor constraintEqualToAnchor:surface.trailingAnchor constant:-6],
        [remove.centerYAnchor constraintEqualToAnchor:surface.centerYAnchor],
        [remove.widthAnchor constraintEqualToConstant:24],
        [remove.heightAnchor constraintEqualToConstant:24],
        [edit.leadingAnchor constraintEqualToAnchor:surface.leadingAnchor],
        [edit.trailingAnchor constraintEqualToAnchor:remove.leadingAnchor],
        [edit.topAnchor constraintEqualToAnchor:surface.topAnchor],
        [edit.bottomAnchor constraintEqualToAnchor:surface.bottomAnchor],
    ]];
    return card;
}

- (BOOL)containsCardButton:(NPKanbanCardButton *)card {
    NPKanbanColumn column = [card.position indexAtPosition:0];
    NSUInteger row = [card.position indexAtPosition:1];
    return card.target == self && column < NPKanbanColumnCount &&
        row < [self.board cardsInColumn:column].count && card.card.superview == self.cardLists[column];
}

- (BOOL)moveCard:(NPKanbanCardButton *)card toGap:(NSIndexPath *)gap {
    if (!gap || ![self containsCardButton:card]) return NO;
    return self.update(^BOOL(NPKanbanBoard *board) {
        return [board moveCardAtIndex:[card.position indexAtPosition:1]
                          fromColumn:[card.position indexAtPosition:0]
                            toColumn:[gap indexAtPosition:0]
                      insertionIndex:[gap indexAtPosition:1]];
    });
}

- (void)addAccessibleMoveActionsToCard:(NPKanbanCardButton *)card {
    NPKanbanColumn column = [card.position indexAtPosition:0];
    NSUInteger row = [card.position indexAtPosition:1];
    __weak NPKanbanView *view = self;
    __weak NPKanbanCardButton *source = card;
    NSMutableArray *actions = [NSMutableArray array];
    NSUInteger count = [self.board cardsInColumn:column].count;
    if (row > 0) {
        [actions addObject:[[NSAccessibilityCustomAction alloc] initWithName:@"Move up" handler:^BOOL{
            return [view moveCard:source toGap:CardPosition(column, row - 1)];
        }]];
    }
    if (row + 1 < count) {
        [actions addObject:[[NSAccessibilityCustomAction alloc] initWithName:@"Move down" handler:^BOOL{
            return [view moveCard:source toGap:CardPosition(column, row + 2)];
        }]];
    }
    for (NPKanbanColumn destination = NPKanbanColumnToDo; destination < NPKanbanColumnCount; destination++) {
        if (destination == column) continue;
        NSString *name = [@"Move to " stringByAppendingString:ColumnTitle(destination)];
        [actions addObject:[[NSAccessibilityCustomAction alloc] initWithName:name handler:^BOOL{
            return [view moveCard:source toGap:CardPosition(destination, [view.board cardsInColumn:destination].count)];
        }]];
    }
    card.accessibilityCustomActions = actions;
}

- (NPKanbanCardButton *)sourceForDrag:(id<NSDraggingInfo>)drag {
    id source = drag.draggingSource;
    if (!(drag.draggingSourceOperationMask & NSDragOperationMove) ||
        ![drag.draggingPasteboard.types containsObject:NPKanbanCardPasteboardType] ||
        ![source isKindOfClass:NPKanbanCardButton.class] || ![self containsCardButton:source]) return nil;
    return source;
}

- (NSIndexPath *)gapAtWindowPoint:(NSPoint)windowPoint indicator:(NSRect *)indicator {
    NSView *document = self.scrollView.documentView;
    NSPoint point = [document convertPoint:windowPoint fromView:nil];
    if (!NSPointInRect(point, document.visibleRect)) return nil;
    for (NPKanbanColumn column = NPKanbanColumnToDo; column < NPKanbanColumnCount; column++) {
        NSView *dropArea = self.columns.arrangedSubviews[column];
        if (!NSPointInRect(point, [document convertRect:dropArea.bounds fromView:dropArea])) continue;
        NSStackView *list = self.cardLists[column];
        NSRect listRect = [document convertRect:list.bounds fromView:list];
        NSUInteger count = [self.board cardsInColumn:column].count;
        NSUInteger row = 0;
        CGFloat y = NSMinY(listRect) - 3;
        for (NSView *card in list.arrangedSubviews) {
            if (row == count) break;
            NSRect cardRect = [document convertRect:card.bounds fromView:card];
            if (point.y < NSMidY(cardRect)) break;
            y = NSMaxY(cardRect) + 3;
            row++;
        }
        if (indicator) *indicator = NSMakeRect(NSMinX(listRect), y - 1, NSWidth(listRect), 2);
        return CardPosition(column, row);
    }
    return nil;
}

- (void)scrollDuringDragAtWindowPoint:(NSPoint)windowPoint {
    NSView *document = self.scrollView.documentView;
    NSPoint point = [document convertPoint:windowPoint fromView:nil];
    NSRect visible = document.visibleRect;
    if (!NSPointInRect(point, visible)) return;
    const CGFloat edge = 22;
    CGFloat delta = 0;
    if (point.y < NSMinY(visible) + edge) delta = -12;
    else if (point.y > NSMaxY(visible) - edge) delta = 12;
    if (!delta) return;
    NSClipView *clip = self.scrollView.contentView;
    NSRect bounds = clip.bounds;
    bounds.origin.y += [clip convertPoint:NSMakePoint(0, delta) fromView:document].y -
                       [clip convertPoint:NSZeroPoint fromView:document].y;
    [clip scrollToPoint:[clip constrainBoundsRect:bounds].origin];
    [self.scrollView reflectScrolledClipView:clip];
}

- (NSDragOperation)draggingEntered:(id<NSDraggingInfo>)drag {
    return [self draggingUpdated:drag];
}

- (NSDragOperation)draggingUpdated:(id<NSDraggingInfo>)drag {
    self.dropIndicator.hidden = YES;
    if (![self sourceForDrag:drag]) return NSDragOperationNone;
    [self scrollDuringDragAtWindowPoint:drag.draggingLocation];
    NSRect indicator;
    if (![self gapAtWindowPoint:drag.draggingLocation indicator:&indicator]) return NSDragOperationNone;
    self.dropIndicator.frame = indicator;
    self.dropIndicator.hidden = NO;
    return NSDragOperationMove;
}

- (BOOL)wantsPeriodicDraggingUpdates { return YES; }

- (void)draggingExited:(id<NSDraggingInfo>)drag { self.dropIndicator.hidden = YES; }

- (void)draggingEnded:(id<NSDraggingInfo>)drag { self.dropIndicator.hidden = YES; }

- (BOOL)prepareForDragOperation:(id<NSDraggingInfo>)drag {
    return [self sourceForDrag:drag] && [self gapAtWindowPoint:drag.draggingLocation indicator:NULL];
}

- (BOOL)performDragOperation:(id<NSDraggingInfo>)drag {
    self.dropIndicator.hidden = YES;
    return [self moveCard:[self sourceForDrag:drag] toGap:[self gapAtWindowPoint:drag.draggingLocation indicator:NULL]];
}

- (void)editText:(NSString *)text title:(NSString *)title button:(NSString *)button apply:(void (^)(NSString *))apply {
    NSAlert *alert = [[NSAlert alloc] init];
    alert.messageText = title;
    NSTextField *field = [NSTextField textFieldWithString:text];
    field.frame = NSMakeRect(0, 0, 220, 24);
    field.usesSingleLineMode = YES;
    field.accessibilityLabel = @"Card text";
    field.delegate = self;
    alert.accessoryView = field;
    self.sheetSubmit = [alert addButtonWithTitle:button];
    [self updateSheetButtonForText:text];
    [alert addButtonWithTitle:@"Cancel"];
    alert.window.initialFirstResponder = field;
    [alert beginSheetModalForWindow:self.window completionHandler:^(NSModalResponse response) {
        self.sheetSubmit = nil;
        if (response == NSAlertFirstButtonReturn) apply(field.stringValue);
    }];
}

- (void)controlTextDidChange:(NSNotification *)notification {
    [self updateSheetButtonForText:[notification.object stringValue]];
}

- (void)updateSheetButtonForText:(NSString *)text {
    self.sheetSubmit.enabled = [text stringByTrimmingCharactersInSet:NSCharacterSet.whitespaceAndNewlineCharacterSet].length > 0;
}

- (void)addCard:(NSButton *)sender {
    NPKanbanColumn column = sender.tag;
    [self editText:@"" title:[@"Add card to " stringByAppendingString:ColumnTitle(column)] button:@"Add"
              apply:^(NSString *text) {
        self.update(^BOOL(NPKanbanBoard *board) { return [board addCard:text toColumn:column]; });
    }];
}

- (void)editCard:(NPKanbanCardAction *)sender {
    NSIndexPath *position = sender.position;
    NPKanbanColumn column = [position indexAtPosition:0];
    NSUInteger row = [position indexAtPosition:1];
    [self editText:[self.board cardsInColumn:column][row] title:@"Edit card" button:@"Save" apply:^(NSString *text) {
        self.update(^BOOL(NPKanbanBoard *board) { return [board editCardAtIndex:row inColumn:column text:text]; });
    }];
}

- (void)deleteCard:(NPKanbanCardAction *)sender {
    NSIndexPath *position = sender.position;
    NPKanbanColumn column = [position indexAtPosition:0];
    NSUInteger row = [position indexAtPosition:1];
    NSAlert *alert = [[NSAlert alloc] init];
    alert.messageText = @"Delete this card?";
    alert.informativeText = [self.board cardsInColumn:column][row];
    [alert addButtonWithTitle:@"Cancel"];
    [alert addButtonWithTitle:@"Delete"];
    [alert beginSheetModalForWindow:self.window completionHandler:^(NSModalResponse response) {
        if (response != NSAlertSecondButtonReturn) return;
        self.update(^BOOL(NPKanbanBoard *board) { return [board removeCardAtIndex:row inColumn:column]; });
    }];
}

@end
