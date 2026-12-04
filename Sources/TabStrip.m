#import "TabStrip.h"
#import <QuartzCore/CALayer.h>
#import <QuartzCore/CAMediaTimingFunction.h>

@interface NPTabScroller : NSScrollView
@end

@implementation NPTabScroller
- (void)scrollWheel:(NSEvent *)event {
    NSClipView *clip = self.contentView;
    if (!self.hasVerticalScroller && NSWidth(self.documentView.frame) > NSWidth(clip.bounds)) {
        CGFloat delta = event.scrollingDeltaX;
        if (delta == 0) delta = event.scrollingDeltaY;
        NSRect bounds = clip.bounds;
        bounds.origin.x -= delta * (event.hasPreciseScrollingDeltas ? 1 : 12);
        [clip scrollToPoint:[clip constrainBoundsRect:bounds].origin];
        [self reflectScrolledClipView:clip];
        return;
    }
    [super scrollWheel:event];
}
@end

@interface NPTabDragGestureRecognizer : NSGestureRecognizer
@property (nonatomic, readonly) NSPoint pressLocation;
@property (nonatomic, readonly) NSPoint pointerLocation;
@property (nonatomic, readonly) BOOL startedDrag;
@end

@implementation NPTabDragGestureRecognizer

- (void)mouseDown:(NSEvent *)event {
    [super mouseDown:event];
    _pressLocation = event.locationInWindow;
    _pointerLocation = _pressLocation;
    _startedDrag = NO;
}

- (void)mouseDragged:(NSEvent *)event {
    [super mouseDragged:event];
    _pointerLocation = event.locationInWindow;
    if (self.state == NSGestureRecognizerStateBegan || self.state == NSGestureRecognizerStateChanged) {
        self.state = NSGestureRecognizerStateChanged;
        return;
    }
    if (self.state != NSGestureRecognizerStatePossible) return;
    CGFloat horizontal = fabs(_pointerLocation.x - _pressLocation.x);
    CGFloat vertical = fabs(_pointerLocation.y - _pressLocation.y);
    const CGFloat dragThreshold = 10;
    if (horizontal < dragThreshold || horizontal < vertical) return;
    _startedDrag = YES;
    self.state = NSGestureRecognizerStateBegan;
}

- (void)mouseUp:(NSEvent *)event {
    [super mouseUp:event];
    _pointerLocation = event.locationInWindow;
    if (self.state == NSGestureRecognizerStateBegan || self.state == NSGestureRecognizerStateChanged) {
        self.state = NSGestureRecognizerStateEnded;
    } else if (self.state == NSGestureRecognizerStatePossible) {
        NSView *button = self.view;
        NSPoint location = [button convertPoint:_pointerLocation fromView:nil];
        self.state = NSPointInRect(location, button.bounds) ? NSGestureRecognizerStateEnded : NSGestureRecognizerStateFailed;
    }
}
@end

@implementation NPTabStrip {
    NPTabScroller *_scroller;
    NSButton *_newTabButton;
    NSButton *_allTabsButton;
    NSButton *_searchButton;
    BOOL _newTabButtonWasBordered;
    NSBezelStyle _newTabButtonBezelStyle;
    NSArray<NSView *> *_utilityTabs;
    __weak NSView *_selectedTab;
    __weak NSView *_draggedTab;
    __weak NSView *_liftedTab;
    CGFloat _originalTabZPosition;
    NSArray<NSView *> *_dragTabs;
    NSArray<NSValue *> *_dragFrames;
    NSUInteger _dragSourceIndex;
    NSUInteger _previewDestination;
    NSUInteger _dragGeneration;
    CGFloat _dragGrabOffset;
    NSBox *_insertionIndicator;
    NSTimer *_dragTimer;
    NSPoint _dragPoint;
}

- (instancetype)initWithNewTabButton:(NSButton *)button {
    self = [super initWithFrame:NSZeroRect];
    if (self) {
        _newTabButton = button;
        _newTabButtonWasBordered = button.isBordered;
        _newTabButtonBezelStyle = button.bezelStyle;
        _scroller = [[NPTabScroller alloc] initWithFrame:NSZeroRect];
        _scroller.drawsBackground = NO;
        _scroller.autohidesScrollers = YES;
        _scroller.documentView = [[NSView alloc] initWithFrame:NSZeroRect];
        _scroller.documentView.wantsLayer = YES;
        [self addSubview:_scroller];
        [self addSubview:button];
        NSImage *chevron = [NSImage imageWithSystemSymbolName:@"chevron.down" accessibilityDescription:@"All Tabs"];
        NSImageSymbolConfiguration *iconSize = [NSImageSymbolConfiguration configurationWithPointSize:11 weight:NSFontWeightMedium];
        _allTabsButton = [NSButton buttonWithImage:[chevron imageWithSymbolConfiguration:iconSize]
                                           target:self action:@selector(showAllTabs:)];
        _allTabsButton.identifier = @"NotepadAllTabsButton";
        _allTabsButton.accessibilityLabel = @"All Tabs";
        _allTabsButton.toolTip = @"Show all open tabs";
        _allTabsButton.bordered = NO;
        _allTabsButton.hidden = YES;
        [self addSubview:_allTabsButton];
        NSImage *magnifier = [NSImage imageWithSystemSymbolName:@"magnifyingglass" accessibilityDescription:@"Search across notes"];
        _searchButton = [NSButton buttonWithImage:[magnifier imageWithSymbolConfiguration:iconSize] target:nil action:NULL];
        _searchButton.imagePosition = NSImageOnly;
        _searchButton.bezelStyle = NSBezelStyleAccessoryBarAction;
        _searchButton.bordered = NO;
        _searchButton.accessibilityLabel = @"Search across notes";
        _searchButton.toolTip = @"Search across notes (⇧⌘F)";
        _searchButton.identifier = @"NotepadNoteSearchButton";
        _searchButton.accessibilityIdentifier = _searchButton.identifier;
        _searchButton.hidden = YES;
        [self addSubview:_searchButton];
        _insertionIndicator = [[NSBox alloc] initWithFrame:NSZeroRect];
        _insertionIndicator.boxType = NSBoxCustom;
        _insertionIndicator.borderWidth = 0;
        _insertionIndicator.cornerRadius = 1;
        _insertionIndicator.fillColor = NSColor.controlAccentColor;
        _insertionIndicator.hidden = YES;
        _insertionIndicator.accessibilityElement = NO;
        [self addSubview:_insertionIndicator];
        [NSNotificationCenter.defaultCenter addObserver:self selector:@selector(scrollerStyleChanged:)
                                                   name:NSPreferredScrollerStyleDidChangeNotification object:nil];
    }
    return self;
}

- (NSView *)tabDocument {
    return _scroller.documentView;
}

- (NSButton *)searchButton {
    return _searchButton;
}

- (NSSize)intrinsicContentSize {
    if (self.showsTabsInSidebar) return NSMakeSize(NSViewNoIntrinsicMetric, NSViewNoIntrinsicMetric);
    return NSMakeSize(NSViewNoIntrinsicMetric, 40);
}

- (void)setShowsTabsInSidebar:(BOOL)showsTabsInSidebar {
    if (_showsTabsInSidebar == showsTabsInSidebar) return;
    _showsTabsInSidebar = showsTabsInSidebar;
    _scroller.hasVerticalScroller = showsTabsInSidebar;
    [self invalidateIntrinsicContentSize];
    [self fitTabs];
}

- (void)setShowsNoteSearch:(BOOL)showsNoteSearch {
    if (_showsNoteSearch == showsNoteSearch) return;
    _showsNoteSearch = showsNoteSearch;
    _searchButton.hidden = !showsNoteSearch;
    [self fitTabs];
}

- (void)enableDraggingForTabButton:(NSButton *)button {
    if (self.showsTabsInSidebar) return;
    NPTabDragGestureRecognizer *recognizer = [[NPTabDragGestureRecognizer alloc] initWithTarget:self action:@selector(handleTabDrag:)];
    recognizer.delaysPrimaryMouseButtonEvents = YES;
    [button addGestureRecognizer:recognizer];
}

- (void)dealloc {
    [_dragTimer invalidate];
}

- (void)clearTabDrag {
    [_dragTimer invalidate];
    _dragTimer = nil;
    _draggedTab = nil;
    _dragTabs = nil;
    _dragFrames = nil;
    _insertionIndicator.hidden = YES;
}

- (void)lowerLiftedTab {
    _liftedTab.layer.zPosition = _originalTabZPosition;
    [_liftedTab setNeedsDisplay:YES];
    _liftedTab = nil;
}

- (void)cancelTabDrag {
    if (_liftedTab) {
        _dragGeneration++;
        for (NSView *tab in self.tabDocument.subviews) {
            [tab.layer removeAnimationForKey:@"position"];
        }
        for (NSUInteger i = 0; i < _dragTabs.count; i++) {
            NSView *tab = _dragTabs[i];
            if (tab.superview == self.tabDocument) tab.frame = _dragFrames[i].rectValue;
        }
        [self lowerLiftedTab];
    }
    [self clearTabDrag];
}

- (NSRect)visibleTabRow {
    return [self convertRect:_scroller.contentView.bounds fromView:_scroller.contentView];
}

- (NSUInteger)insertionIndexAtPoint:(NSPoint)point {
    if (self.showsTabsInSidebar) return NSNotFound;
    NSRect row = [self visibleTabRow];
    NSRect dropArea = NSMakeRect(NSMinX(self.bounds), NSMinY(row), NSWidth(self.bounds), NSHeight(row));
    if (!NSPointInRect(point, dropArea) || NSPointInRect(point, _newTabButton.frame) ||
        (!_allTabsButton.hidden && NSPointInRect(point, _allTabsButton.frame)) ||
        (self.showsNoteSearch && NSPointInRect(point, _searchButton.frame))) return NSNotFound;
    CGFloat documentX = [self.tabDocument convertPoint:point fromView:self].x;
    NSView *draggedTab = _draggedTab;
    if (draggedTab) documentX += NSWidth(draggedTab.frame) / 2 - _dragGrabOffset;
    // Compare the moving tab's center with the fixed centers of the original slots.
    NSArray<NSView *> *tabs = _dragTabs ?: self.tabDocument.subviews;
    NSUInteger index = 0;
    for (NSView *tab in tabs) {
        NSRect originalFrame = _dragFrames ? _dragFrames[index].rectValue : tab.frame;
        if ([_utilityTabs containsObject:tab] || documentX < NSMidX(originalFrame)) break;
        index++;
    }
    return index;
}

- (BOOL)usesReducedTabMotion {
    return NSWorkspace.sharedWorkspace.accessibilityDisplayShouldReduceMotion;
}

- (NSUInteger)destinationForInsertionIndex:(NSUInteger)insertionIndex {
    if (insertionIndex == NSNotFound) return _dragSourceIndex;
    return insertionIndex > _dragSourceIndex ? insertionIndex - 1 : insertionIndex;
}

- (NSArray<NSView *> *)previewOrderForDestination:(NSUInteger)destination {
    if (destination == _dragSourceIndex) return _dragTabs;
    NSMutableArray<NSView *> *order = [_dragTabs mutableCopy];
    NSView *tab = order[_dragSourceIndex];
    [order removeObjectAtIndex:_dragSourceIndex];
    [order insertObject:tab atIndex:destination];
    return order;
}

- (void)placeTabs:(NSArray<NSView *> *)tabs inFrames:(NSArray<NSValue *> *)frames excluding:(NSView *)excluded
          animated:(BOOL)animated completion:(void (^)(void))completion {
    void (^place)(void) = ^{
        for (NSUInteger i = 0; i < tabs.count; i++) {
            NSView *tab = tabs[i];
            NSRect frame = frames[i].rectValue;
            if (tab == excluded || NSEqualRects(tab.frame, frame)) continue;
            if (animated) [[tab animator] setFrame:frame];
            else tab.frame = frame;
        }
    };
    if (animated) {
        [NSAnimationContext runAnimationGroup:^(NSAnimationContext *context) {
            context.duration = 0.14;
            context.timingFunction = [CAMediaTimingFunction functionWithName:kCAMediaTimingFunctionEaseOut];
            place();
        } completionHandler:completion];
    } else {
        place();
        if (completion) completion();
    }
}

- (void)showReducedMotionIndicatorAtDestination:(NSUInteger)destination {
    NSRect slot = _dragFrames[destination].rectValue;
    CGFloat x = [self convertPoint:NSMakePoint(NSMinX(slot) - 1.5, 0) fromView:self.tabDocument].x;
    NSRect row = [self visibleTabRow];
    x = MAX(NSMinX(row) + 1, MIN(NSMaxX(row) - 1, x));
    _insertionIndicator.frame = NSMakeRect(x - 1, NSMinY(row) + 3, 2, MAX(0, NSHeight(row) - 6));
    _insertionIndicator.hidden = NO;
}

- (void)beginTabDrag:(NSView *)tab atPoint:(NSPoint)point {
    if (!tab || self.showsTabsInSidebar || tab.superview != self.tabDocument || [_utilityTabs containsObject:tab]) return;
    [self cancelTabDrag];
    _dragTabs = self.tabDocument.subviews;
    NSMutableArray<NSValue *> *frames = [NSMutableArray arrayWithCapacity:_dragTabs.count];
    for (NSView *view in _dragTabs) [frames addObject:[NSValue valueWithRect:view.frame]];
    _dragFrames = [frames copy];
    _dragSourceIndex = [_dragTabs indexOfObjectIdenticalTo:tab];
    _previewDestination = _dragSourceIndex;
    _draggedTab = tab;
    _liftedTab = tab;
    _originalTabZPosition = tab.layer.zPosition;
    tab.layer.zPosition = _originalTabZPosition + 1;
    [tab setNeedsDisplay:YES];
    _dragGrabOffset = [self.tabDocument convertPoint:point fromView:self].x - NSMinX(tab.frame);
    __weak NPTabStrip *strip = self;
    _dragTimer = [NSTimer timerWithTimeInterval:1.0 / 30 repeats:YES block:^(NSTimer *timer) {
        [strip scrollDuringTabDrag];
    }];
    [NSRunLoop.mainRunLoop addTimer:_dragTimer forMode:NSRunLoopCommonModes];
    [self updateTabDragAtPoint:point];
}

- (void)updateTabDragAtPoint:(NSPoint)point {
    NSView *tab = _draggedTab;
    if (!tab) return;
    _dragPoint = point;
    NSUInteger insertionIndex = [self insertionIndexAtPoint:point];
    NSUInteger destination = [self destinationForInsertionIndex:insertionIndex];
    BOOL reducedMotion = [self usesReducedTabMotion];
    if (_previewDestination != destination) {
        _previewDestination = destination;
        [self placeTabs:[self previewOrderForDestination:destination] inFrames:_dragFrames excluding:tab
                animated:!reducedMotion completion:nil];
    }
    NSRect frame = _dragFrames[_dragSourceIndex].rectValue;
    frame.origin.x = [self.tabDocument convertPoint:point fromView:self].x - _dragGrabOffset;
    tab.frame = frame;
    _insertionIndicator.hidden = YES;
    if (reducedMotion && insertionIndex != NSNotFound) [self showReducedMotionIndicatorAtDestination:destination];
}

- (void)scrollDuringTabDrag {
    if (!_draggedTab) return;
    NSRect row = [self visibleTabRow];
    if (!NSPointInRect(_dragPoint, row)) return;
    const CGFloat edge = 20, step = 12;
    CGFloat delta = 0;
    if (_dragPoint.x < NSMinX(row) + edge) delta = -step;
    else if (_dragPoint.x > NSMaxX(row) - edge) delta = step;
    if (!delta) return;
    NSClipView *clip = _scroller.contentView;
    NSRect bounds = clip.bounds;
    bounds.origin.x += delta;
    [clip scrollToPoint:[clip constrainBoundsRect:bounds].origin];
    [_scroller reflectScrolledClipView:clip];
    [self updateTabDragAtPoint:_dragPoint];
}

- (void)settleTabDragAtInsertionIndex:(NSUInteger)insertionIndex {
    NSView *tab = _draggedTab;
    if (!tab) return;
    NSUInteger destination = [self destinationForInsertionIndex:insertionIndex];
    NSArray<NSView *> *original = _dragTabs;
    NSArray<NSValue *> *frames = _dragFrames;
    NSArray<NSView *> *reordered = [self previewOrderForDestination:destination];
    BOOL changesOrder = destination != _dragSourceIndex;
    NSUInteger generation = _dragGeneration;
    [self clearTabDrag];
    BOOL moved = changesOrder && self.reorderTab && self.reorderTab(tab, insertionIndex);
    if (![self.tabDocument.subviews isEqualToArray:original]) {
        if (generation == _dragGeneration) [self fitTabs];
        return;
    }
    NSArray<NSView *> *order = moved ? reordered : original;
    if (moved) self.tabDocument.subviews = order;
    if (generation != _dragGeneration) {
        [self fitTabs];
        return;
    }
    __weak NPTabStrip *strip = self;
    [self placeTabs:order inFrames:frames excluding:nil animated:![self usesReducedTabMotion] completion:^{
        NPTabStrip *current = strip;
        if (current && current->_dragGeneration == generation) [current lowerLiftedTab];
    }];
}

- (void)finishTabDragAtPoint:(NSPoint)point {
    [self settleTabDragAtInsertionIndex:[self insertionIndexAtPoint:point]];
}

- (void)handleTabDrag:(NPTabDragGestureRecognizer *)recognizer {
    NSButton *button = (NSButton *)recognizer.view;
    NSView *tab = button.superview;
    NSPoint point = [self convertPoint:recognizer.pointerLocation fromView:nil];
    if (recognizer.state == NSGestureRecognizerStateBegan) {
        [self beginTabDrag:tab atPoint:[self convertPoint:recognizer.pressLocation fromView:nil]];
        [self updateTabDragAtPoint:point];
        return;
    }
    if (recognizer.state == NSGestureRecognizerStateEnded && !recognizer.startedDrag &&
        tab.superview == self.tabDocument) {
        if (button.enabled) [button sendAction:button.action to:button.target];
        return;
    }
    if (!tab || tab != _draggedTab) return;
    switch (recognizer.state) {
        case NSGestureRecognizerStateChanged:
            [self updateTabDragAtPoint:point];
            break;
        case NSGestureRecognizerStateEnded:
            [self finishTabDragAtPoint:point];
            break;
        case NSGestureRecognizerStateCancelled:
        case NSGestureRecognizerStateFailed:
            [self settleTabDragAtInsertionIndex:NSNotFound];
            break;
        default:
            break;
    }
}

- (void)scrollerStyleChanged:(NSNotification *)notification {
    _scroller.scrollerStyle = NSScroller.preferredScrollerStyle;
    [self fitTabs];
}

- (void)updateLayoutWithUtilityTabs:(NSArray<NSView *> *)utilityTabs selectedTab:(NSView *)selectedTab {
    _utilityTabs = [utilityTabs copy];
    _selectedTab = selectedTab;
    [self fitTabs];
}

- (void)resizeSubviewsWithOldSize:(NSSize)oldSize {
    [super resizeSubviewsWithOldSize:oldSize];
    [self fitTabs];
}

- (void)fitTabs {
    [self cancelTabDrag];
    BOOL showsSidebarActions = self.showsTabsInSidebar && self.showsNoteSearch;
    _searchButton.bordered = showsSidebarActions;
    _newTabButton.bordered = showsSidebarActions || _newTabButtonWasBordered;
    _newTabButton.bezelStyle = showsSidebarActions ? _searchButton.bezelStyle : _newTabButtonBezelStyle;
    if (self.showsTabsInSidebar) [self fitSidebarTabs];
    else [self fitTopTabs];
    if (_selectedTab.superview == self.tabDocument) [self.tabDocument scrollRectToVisible:_selectedTab.frame];
}

- (void)fitSidebarTabs {
    _allTabsButton.hidden = YES;
    const CGFloat inset = 8, toolbarHeight = 38, buttonWidth = 32, buttonHeight = 30;
    const CGFloat rowHeight = 32, gap = 3;
    NSSize size = self.bounds.size;
    CGFloat toolbarWidth = MAX(0, size.width - 2 * inset);
    CGFloat buttonY = MAX(0, size.height - buttonHeight - 4);
    _newTabButton.frame = NSMakeRect(MAX(0, size.width - inset - buttonWidth), buttonY, buttonWidth, buttonHeight);
    if (self.showsNoteSearch) {
        CGFloat buttonGap = MIN(4, toolbarWidth);
        CGFloat actionWidth = (toolbarWidth - buttonGap) / 2;
        _searchButton.frame = NSMakeRect(inset, buttonY, actionWidth, buttonHeight);
        _newTabButton.frame = NSOffsetRect(_searchButton.frame, actionWidth + buttonGap, 0);
    }
    _scroller.frame = NSMakeRect(inset, inset, toolbarWidth, MAX(0, size.height - toolbarHeight - inset));

    NSArray<NSView *> *tabs = self.tabDocument.subviews;
    CGFloat rowsHeight = tabs.count ? tabs.count * (rowHeight + gap) - gap : 0;
    CGFloat documentHeight = MAX(rowsHeight, NSHeight(_scroller.contentView.bounds));
    [self.tabDocument setFrameSize:NSMakeSize(NSWidth(_scroller.contentView.bounds), documentHeight)];
    [_scroller tile];
    CGFloat documentWidth = NSWidth(_scroller.contentView.bounds);
    [self.tabDocument setFrameSize:NSMakeSize(documentWidth, documentHeight)];

    // Legacy scroll bars shrink the clip view. Reserve room for overlay scroll bars only.
    CGFloat rowWidth = documentWidth;
    if (_scroller.scrollerStyle == NSScrollerStyleOverlay && rowsHeight > NSHeight(_scroller.contentView.bounds)) {
        CGFloat scrollerWidth = [NSScroller scrollerWidthForControlSize:_scroller.verticalScroller.controlSize
                                                         scrollerStyle:NSScrollerStyleOverlay];
        rowWidth = MAX(0, rowWidth - scrollerWidth);
    }
    CGFloat y = documentHeight - rowHeight;
    for (NSView *tab in tabs) {
        tab.frame = NSMakeRect(0, y, rowWidth, rowHeight);
        y -= rowHeight + gap;
    }
}

- (NSMenu *)allTabsMenu {
    NSMenu *menu = [[NSMenu alloc] initWithTitle:@"All Tabs"];
    for (NSView *tab in self.tabDocument.subviews) {
        NSMenuItem *item = [menu addItemWithTitle:tab.accessibilityLabel ?: @"Untitled"
                                          action:@selector(selectTabFromMenu:) keyEquivalent:@""];
        item.target = self;
        item.representedObject = tab;
        item.state = tab == _selectedTab ? NSControlStateValueOn : NSControlStateValueOff;
    }
    return menu;
}

- (void)showAllTabs:(NSButton *)sender {
    [[self allTabsMenu] popUpMenuPositioningItem:nil atLocation:NSZeroPoint inView:sender];
}

- (void)selectTabFromMenu:(NSMenuItem *)sender {
    NSView *tab = sender.representedObject;
    if (tab.superview == self.tabDocument && self.selectTab) self.selectTab(tab);
}

- (void)fitTopTabs {
    const CGFloat leading = 9, trailing = 8, buttonGap = 5, buttonWidth = 32;
    const CGFloat gap = 3, minimumWidth = 56;
    NSArray<NSView *> *tabs = self.tabDocument.subviews;
    NSUInteger count = tabs.count;
    CGFloat gaps = gap * (count ? count - 1 : 0);
    CGFloat width = NSWidth(self.bounds);
    // Leave room for tabs and their overflow controls at the minimum window width.
    CGFloat searchRoom = self.showsNoteSearch ? buttonWidth + buttonGap : 0;
    CGFloat available = MAX(0, width - leading - buttonGap - buttonWidth - trailing - searchRoom);
    BOOL overflows = count > 0 && minimumWidth * count + gaps > available;
    if (overflows) available = MAX(0, available - buttonGap - buttonWidth);
    CGFloat usable = MAX(0, available - gaps);
    NSUInteger utilityCount = 0;
    for (NSView *tab in _utilityTabs) {
        if (tab.superview == self.tabDocument) utilityCount++;
    }
    NSUInteger noteCount = count - utilityCount;
    CGFloat utilityWidth = utilityCount ? MIN(104, MAX(minimumWidth, floor(usable / count))) : 0;
    CGFloat noteWidth = noteCount ? MIN(166, MAX(minimumWidth, floor((usable - utilityWidth * utilityCount) / noteCount))) : 0;

    CGFloat x = 0;
    for (NSView *tab in tabs) {
        CGFloat width = [_utilityTabs containsObject:tab] ? utilityWidth : noteWidth;
        tab.frame = NSMakeRect(x, 0, width, 32);
        x += width + gap;
    }
    CGFloat documentWidth = count ? x - gap : 0;
    CGFloat viewport = MIN(available, documentWidth);
    CGFloat centerY = NSMidY(self.bounds);
    _scroller.frame = NSMakeRect(leading, centerY - 16, viewport, 32);
    self.tabDocument.frame = NSMakeRect(0, 0, documentWidth, 32);
    _newTabButton.frame = NSMakeRect(leading + viewport + buttonGap, centerY - 15, buttonWidth, 30);
    _allTabsButton.frame = NSOffsetRect(_newTabButton.frame, buttonWidth + buttonGap, 0);
    _allTabsButton.hidden = !overflows;
    if (self.showsNoteSearch) {
        _searchButton.frame = NSMakeRect(width - trailing - buttonWidth, centerY - 15, buttonWidth, 30);
    }
}
@end
