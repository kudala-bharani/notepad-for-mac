#import "TabStrip.h"
#import "NotepadChrome-Swift.h"
#import <QuartzCore/CALayer.h>
#import <QuartzCore/CAAnimation.h>
#import <QuartzCore/CATransaction.h>
#import <QuartzCore/CAMediaTimingFunction.h>

NSRect NPTabCloseButtonRect(NSRect bounds, BOOL pinned, BOOL compact) {
    CGFloat preferredWidth = compact ? 16 : (pinned ? 23 : 30);
    CGFloat width = MIN(NSWidth(bounds), preferredWidth);
    return NSMakeRect(pinned ? NSMinX(bounds) : NSMaxX(bounds) - width,
                      NSMinY(bounds), width, NSHeight(bounds));
}

BOOL NPTabRevealContainsPoint(NSPoint point, NSRect windowBounds, NSRect revealRect,
                              BOOL sidebar, BOOL isVisible, BOOL fullscreen, BOOL atScreenEdge) {
    if (!NSPointInRect(point, windowBounds)) return NO;
    if (isVisible) return NSPointInRect(point, revealRect);
    CGFloat fromTop = NSMaxY(windowBounds) - point.y;
    if (!sidebar) return fromTop <= 6;
    if (fullscreen && fromTop < 60) return NO;
    return point.x - NSMinX(windowBounds) < (atScreenEdge ? 2 : 28);
}

static NSColor *TabActionColor(CGFloat light, CGFloat dark) {
    return [NSColor colorWithName:nil dynamicProvider:^NSColor *(NSAppearance *appearance) {
        BOOL darkAppearance = [[appearance bestMatchFromAppearancesWithNames:@[NSAppearanceNameAqua, NSAppearanceNameDarkAqua]]
                               isEqualToString:NSAppearanceNameDarkAqua];
        return [NSColor colorWithWhite:darkAppearance ? dark : light alpha:1];
    }];
}

static NSImage *NoteSearchIcon(BOOL sidebar) {
    NSImage *icon = [NSImage imageWithSystemSymbolName:@"magnifyingglass" accessibilityDescription:@"Search across notes"];
    NSImageSymbolConfiguration *size = [NSImageSymbolConfiguration configurationWithPointSize:sidebar ? 10 : 13
                                                                                       weight:NSFontWeightMedium];
    return [icon imageWithSymbolConfiguration:size] ?: icon;
}

@interface NPTabScroller : NSScrollView
@end

@implementation NPTabScroller
- (NSView *)hitTest:(NSPoint)point {
    NSView *hit = [super hitTest:point];
    if (hit != self || self.hasVerticalScroller) return hit;

    // AppKit's clip view can decline a hit in the full-size title bar. The
    // tabs still own the area inside their horizontal viewport.
    NSClipView *clip = self.contentView;
    NSPoint location = [clip convertPoint:point fromView:self.superview];
    if (!NSPointInRect(location, clip.bounds)) return hit;
    return [self.documentView hitTest:location] ?: hit;
}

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
@property (nonatomic) BOOL vertical;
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
    // Search's Carried gesture starts after five points, with no hold timer.
    const CGFloat dragThreshold = 5;
    CGFloat along = self.vertical ? vertical : horizontal;
    CGFloat across = self.vertical ? horizontal : vertical;
    if (along < dragThreshold || along < across) return;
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
    NPSearchQuietFace *_newTabFace;
    BOOL _pointerInStrip;
    NSTrackingArea *_pointerTracking;
    NSTrackingArea *_sidebarCursorTracking;
    __weak NSButton *_hoveredAction;
    __weak NSView *_hoveredTab;
    NSEvent *_windowDragPress;
    __weak NSWindow *_windowHeldForTabDrag;
    NSArray<NSView *> *_utilityTabs;
    __weak NSView *_selectedTab;
    __weak NSView *_draggedTab;
    __weak NSView *_liftedTab;
    CGFloat _originalTabZPosition;
    NSArray<NSView *> *_dragOriginalOrder;
    NSIndexSet *_dragNoteIndexes;
    NSArray<NSView *> *_dragTabs;
    NSArray<NSValue *> *_dragFrames;
    NSArray<NSNumber *> *_dragOtherSteps;
    NSUInteger _dragSourceIndex;
    NSUInteger _previewDestination;
    NSUInteger _dragGeneration;
    CGFloat _dragGrabOffset;
    NSBox *_insertionIndicator;
    NSTimer *_dragTimer;
    id _dragEscapeMonitor;
    NSPoint _dragPoint;
}

- (instancetype)initWithNewTabButton:(NSButton *)button {
    self = [super initWithFrame:NSZeroRect];
    if (self) {
        _newTabButton = button;
        _leadingReservedWidth = 9;
        button.bordered = NO;
        _scroller = [[NPTabScroller alloc] initWithFrame:NSZeroRect];
        _scroller.drawsBackground = NO;
        _scroller.autohidesScrollers = YES;
        _scroller.documentView = [[NSView alloc] initWithFrame:NSZeroRect];
        _scroller.documentView.wantsLayer = YES;
        [self addSubview:_scroller];
        [self addSubview:button];
        NSImage *chevron = [NSImage imageWithSystemSymbolName:@"chevron.down" accessibilityDescription:@"All Tabs"];
        NSImageSymbolConfiguration *iconSize = [NSImageSymbolConfiguration configurationWithPointSize:10 weight:NSFontWeightMedium];
        button.image = [button.image imageWithSymbolConfiguration:iconSize] ?: button.image;
        _allTabsButton = [NSButton buttonWithImage:[chevron imageWithSymbolConfiguration:iconSize]
                                           target:self action:@selector(showAllTabs:)];
        _allTabsButton.identifier = @"NotepadAllTabsButton";
        _allTabsButton.accessibilityLabel = @"All Tabs";
        _allTabsButton.toolTip = @"Show all open tabs";
        _allTabsButton.bordered = NO;
        _allTabsButton.hidden = YES;
        [self addSubview:_allTabsButton];
        _searchButton = [NSButton buttonWithImage:NoteSearchIcon(NO) target:nil action:NULL];
        _searchButton.imagePosition = NSImageOnly;
        _searchButton.bordered = NO;
        _searchButton.accessibilityLabel = @"Search across notes";
        _searchButton.toolTip = @"Search across notes (⌘F)";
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
        _scroller.contentView.postsBoundsChangedNotifications = YES;
        [NSNotificationCenter.defaultCenter addObserver:self selector:@selector(pointerGeometryChanged:)
                                                   name:NSViewBoundsDidChangeNotification object:_scroller.contentView];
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
    return NSMakeSize(NSViewNoIntrinsicMetric, 52);
}

- (void)setLeadingReservedWidth:(CGFloat)leadingReservedWidth {
    if (_leadingReservedWidth == leadingReservedWidth) return;
    _leadingReservedWidth = leadingReservedWidth;
    [self fitTabs];
}

- (void)setTrailingReservedWidth:(CGFloat)trailingReservedWidth {
    if (_trailingReservedWidth == trailingReservedWidth) return;
    _trailingReservedWidth = trailingReservedWidth;
    [self fitTabs];
}

- (void)setShowsTabsInSidebar:(BOOL)showsTabsInSidebar {
    if (_showsTabsInSidebar == showsTabsInSidebar) return;
    _showsTabsInSidebar = showsTabsInSidebar;
    _scroller.hasVerticalScroller = showsTabsInSidebar;
    _searchButton.image = NoteSearchIcon(showsTabsInSidebar);
    [self updateSidebarCursorTracking];
    [self invalidateIntrinsicContentSize];
    [self fitTabs];
}

- (void)setShowsNoteSearch:(BOOL)showsNoteSearch {
    if (_showsNoteSearch == showsNoteSearch) return;
    _showsNoteSearch = showsNoteSearch;
    _searchButton.hidden = !showsNoteSearch;
    [self fitTabs];
}

- (NPTabDragGestureRecognizer *)dragRecognizerForTabButton:(NSButton *)button {
    for (NSGestureRecognizer *recognizer in button.gestureRecognizers) {
        if ([recognizer isKindOfClass:NPTabDragGestureRecognizer.class]) return (NPTabDragGestureRecognizer *)recognizer;
    }
    return nil;
}

- (void)enableDraggingForTabButton:(NSButton *)button {
    NPTabDragGestureRecognizer *recognizer = [self dragRecognizerForTabButton:button];
    if (!recognizer) {
        recognizer = [[NPTabDragGestureRecognizer alloc] initWithTarget:self action:@selector(handleTabDrag:)];
        recognizer.delaysPrimaryMouseButtonEvents = YES;
        [button addGestureRecognizer:recognizer];
    }
    recognizer.vertical = self.showsTabsInSidebar;
}

- (void)disableDraggingForTabButton:(NSButton *)button {
    NPTabDragGestureRecognizer *recognizer = [self dragRecognizerForTabButton:button];
    if (recognizer) [button removeGestureRecognizer:recognizer];
}

- (void)dealloc {
    _windowHeldForTabDrag.movable = YES;
    [_dragTimer invalidate];
    if (_dragEscapeMonitor) [NSEvent removeMonitor:_dragEscapeMonitor];
}

- (void)clearTabDrag {
    [_dragTimer invalidate];
    _dragTimer = nil;
    if (_dragEscapeMonitor) {
        [NSEvent removeMonitor:_dragEscapeMonitor];
        _dragEscapeMonitor = nil;
    }
    if (self.tabDragAppearance) {
        for (NSView *tab in _dragTabs) self.tabDragAppearance(tab, NO, NO);
    }
    _draggedTab = nil;
    _dragOriginalOrder = nil;
    _dragNoteIndexes = nil;
    _dragTabs = nil;
    _dragFrames = nil;
    _dragOtherSteps = nil;
    _insertionIndicator.hidden = YES;
}

- (void)lowerLiftedTab {
    _liftedTab.layer.zPosition = _originalTabZPosition;
    [_liftedTab setNeedsDisplay:YES];
    _liftedTab = nil;
    [self refreshPointerAppearance];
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

- (NSArray<NSView *> *)visiblePinnedTabs {
    NSMutableArray<NSView *> *pins = [NSMutableArray arrayWithCapacity:self.pinnedTabs.count];
    for (NSView *tab in self.pinnedTabs) {
        if (tab.superview == self.tabDocument) [pins addObject:tab];
    }
    return pins;
}

- (BOOL)isReorderableTab:(NSView *)tab {
    return tab.superview == self.tabDocument && ![self.pinnedTabs containsObject:tab] &&
        ![_utilityTabs containsObject:tab];
}

- (CGFloat)leadingEdgeForTabFrame:(NSRect)frame {
    return self.showsTabsInSidebar ? -NSMaxY(frame) : NSMinX(frame);
}

- (CGFloat)axisLocationForPoint:(NSPoint)point {
    return self.showsTabsInSidebar ? -point.y : point.x;
}

// Adapted from Carried.slot(at:carrying:in:) in Search 1.0.24, Sources/Search/TabBar.swift.
// Compare the held tab's leading edge with half the space each neighbor takes.
- (NSUInteger)dragDestinationForLeadingEdge:(CGFloat)edge {
    NSUInteger slot = _previewDestination;
    CGFloat before = 0;
    for (NSUInteger i = 0; i < slot; i++) before += _dragOtherSteps[i].doubleValue;
    while (slot < _dragOtherSteps.count && edge > before + _dragOtherSteps[slot].doubleValue / 2) {
        before += _dragOtherSteps[slot].doubleValue;
        slot++;
    }
    while (slot > 0 && edge < before - _dragOtherSteps[slot - 1].doubleValue / 2) {
        slot--;
        before -= _dragOtherSteps[slot].doubleValue;
    }
    return slot;
}

- (NSUInteger)insertionIndexAtPoint:(NSPoint)point {
    NSRect row = [self visibleTabRow];
    NSRect dropArea = self.showsTabsInSidebar
        ? NSMakeRect(NSMinX(row), NSMinY(self.bounds), NSWidth(row), NSMaxY(row) - NSMinY(self.bounds))
        : NSMakeRect(NSMinX(self.bounds), NSMinY(row), NSWidth(self.bounds), NSHeight(row));
    if (!NSPointInRect(point, dropArea) || NSPointInRect(point, _newTabButton.frame) ||
        (!_allTabsButton.hidden && NSPointInRect(point, _allTabsButton.frame)) ||
        (self.showsNoteSearch && NSPointInRect(point, _searchButton.frame))) return NSNotFound;

    NSPoint documentPoint = [self.tabDocument convertPoint:point fromView:self];
    CGFloat position = [self axisLocationForPoint:documentPoint];
    NSView *lastPin = self.pinnedTabs.lastObject;
    if (lastPin.superview == self.tabDocument) {
        CGFloat endOfPins = self.showsTabsInSidebar ? -NSMinY(lastPin.frame) : NSMaxX(lastPin.frame);
        if (position < endOfPins) return NSNotFound;
    }
    if (_draggedTab) {
        CGFloat firstEdge = [self leadingEdgeForTabFrame:_dragFrames.firstObject.rectValue];
        NSUInteger slot = [self dragDestinationForLeadingEdge:position - _dragGrabOffset - firstEdge];
        return slot > _dragSourceIndex ? slot + 1 : slot;
    }

    NSUInteger index = 0;
    for (NSView *tab in self.tabDocument.subviews) {
        if (![self isReorderableTab:tab]) continue;
        NSPoint middle = NSMakePoint(NSMidX(tab.frame), NSMidY(tab.frame));
        if (position < [self axisLocationForPoint:middle]) break;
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

- (CABasicAnimation *)settleAnimation {
    // The Motion.settle spring and low-power fallback in Search 1.0.24, Sources/Search/Design.swift.
    NSProcessInfo *process = NSProcessInfo.processInfo;
    if (process.lowPowerModeEnabled || process.thermalState >= NSProcessInfoThermalStateSerious) {
        CABasicAnimation *animation = [CABasicAnimation animationWithKeyPath:@"position"];
        animation.duration = 0.16;
        animation.timingFunction = [CAMediaTimingFunction functionWithName:kCAMediaTimingFunctionEaseOut];
        return animation;
    }

    CASpringAnimation *spring = [CASpringAnimation animationWithKeyPath:@"position"];
    CGFloat frequency = 2 * M_PI / 0.30;
    spring.mass = 1;
    spring.stiffness = frequency * frequency;
    spring.damping = 2 * 0.86 * frequency;
    spring.duration = spring.settlingDuration;
    return spring;
}

- (void)placeTabs:(NSArray<NSView *> *)tabs inFrames:(NSArray<NSValue *> *)frames excluding:(NSView *)excluded
          animated:(BOOL)animated completion:(void (^)(void))completion {
    [CATransaction begin];
    [CATransaction setDisableActions:YES];
    if (animated) [CATransaction setCompletionBlock:completion];
    for (NSUInteger i = 0; i < tabs.count; i++) {
        NSView *tab = tabs[i];
        NSRect frame = frames[i].rectValue;
        if (tab == excluded || NSEqualRects(tab.frame, frame)) continue;

        CALayer *layer = tab.layer;
        CGPoint position = layer.presentationLayer ? layer.presentationLayer.position : layer.position;
        [layer removeAnimationForKey:@"position"];
        tab.frame = frame;
        if (animated && layer && !CGPointEqualToPoint(position, layer.position)) {
            CABasicAnimation *animation = [self settleAnimation];
            animation.fromValue = [NSValue valueWithPoint:position];
            animation.toValue = [NSValue valueWithPoint:layer.position];
            [layer addAnimation:animation forKey:@"position"];
        }
    }
    [CATransaction commit];
    if (!animated && completion) completion();
}

- (void)showReducedMotionIndicatorAtDestination:(NSUInteger)destination {
    NSRect slot = [self convertRect:_dragFrames[destination].rectValue fromView:self.tabDocument];
    NSRect row = [self visibleTabRow];
    if (self.showsTabsInSidebar) {
        CGFloat y = MAX(NSMinY(row) + 1, MIN(NSMaxY(row) - 1, NSMaxY(slot) + 1));
        _insertionIndicator.frame = NSMakeRect(NSMinX(row) + 3, y - 1, MAX(0, NSWidth(row) - 6), 2);
    } else {
        CGFloat x = MAX(NSMinX(row) + 1, MIN(NSMaxX(row) - 1, NSMinX(slot) - 1));
        _insertionIndicator.frame = NSMakeRect(x - 1, NSMinY(row) + 3, 2, MAX(0, NSHeight(row) - 6));
    }
    _insertionIndicator.hidden = NO;
}

- (void)beginTabDrag:(NSView *)tab atPoint:(NSPoint)point {
    if (![self isReorderableTab:tab]) return;
    [self cancelTabDrag];
    _dragOriginalOrder = self.tabDocument.subviews;
    _dragNoteIndexes = [_dragOriginalOrder indexesOfObjectsPassingTest:^BOOL(NSView *view, NSUInteger index, BOOL *stop) {
        return [self isReorderableTab:view];
    }];
    _dragTabs = [_dragOriginalOrder objectsAtIndexes:_dragNoteIndexes];
    NSMutableArray<NSValue *> *frames = [NSMutableArray arrayWithCapacity:_dragTabs.count];
    NSMutableArray<NSNumber *> *otherSteps = [NSMutableArray array];
    for (NSView *view in _dragTabs) {
        [frames addObject:[NSValue valueWithRect:view.frame]];
        if (view == tab) continue;
        CGFloat length = self.showsTabsInSidebar ? NSHeight(view.frame) : NSWidth(view.frame);
        [otherSteps addObject:@(length + 2)];
    }
    _dragFrames = [frames copy];
    _dragOtherSteps = [otherSteps copy];
    _dragSourceIndex = [_dragTabs indexOfObjectIdenticalTo:tab];
    _previewDestination = _dragSourceIndex;
    _draggedTab = tab;
    _liftedTab = tab;
    [self setHoveredTab:nil];
    _originalTabZPosition = tab.layer.zPosition;
    tab.layer.zPosition = _originalTabZPosition + 1;
    if (self.tabDragAppearance) {
        for (NSView *view in _dragTabs) self.tabDragAppearance(view, view == tab, YES);
    }
    [tab setNeedsDisplay:YES];

    NSPoint documentPoint = [self.tabDocument convertPoint:point fromView:self];
    _dragGrabOffset = [self axisLocationForPoint:documentPoint] - [self leadingEdgeForTabFrame:tab.frame];
    __weak NPTabStrip *strip = self;
    _dragEscapeMonitor = [NSEvent addLocalMonitorForEventsMatchingMask:NSEventMaskKeyDown handler:^NSEvent *(NSEvent *event) {
        NPTabStrip *current = strip;
        if (!current || event.keyCode != 53 || event.window != current.window) return event;
        [current settleTabDragAtInsertionIndex:NSNotFound];
        return nil;
    }];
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
    NSPoint documentPoint = [self.tabDocument convertPoint:point fromView:self];
    CGFloat edge = [self axisLocationForPoint:documentPoint] - _dragGrabOffset;
    if (self.pinnedTabs.count) edge = MAX(edge, [self leadingEdgeForTabFrame:_dragFrames.firstObject.rectValue]);
    if (self.showsTabsInSidebar) frame.origin.y = -edge - NSHeight(frame);
    else frame.origin.x = edge;

    // As in Search's Carried modifier, only the other tabs spring into place.
    [CATransaction begin];
    [CATransaction setDisableActions:YES];
    tab.frame = frame;
    [CATransaction commit];
    _insertionIndicator.hidden = YES;
    if (reducedMotion && insertionIndex != NSNotFound) [self showReducedMotionIndicatorAtDestination:destination];
}

- (void)scrollDuringTabDrag {
    if (!_draggedTab) return;
    NSRect row = [self visibleTabRow];
    if (!NSPointInRect(_dragPoint, row)) return;
    const CGFloat edge = 20, step = 12;
    BOOL vertical = self.showsTabsInSidebar;
    CGFloat position = vertical ? _dragPoint.y : _dragPoint.x;
    CGFloat start = vertical ? NSMinY(row) : NSMinX(row);
    CGFloat end = vertical ? NSMaxY(row) : NSMaxX(row);
    CGFloat delta = 0;
    if (position < start + edge) delta = -step;
    else if (position > end - edge) delta = step;
    if (!delta) return;

    NSClipView *clip = _scroller.contentView;
    NSRect bounds = clip.bounds;
    if (vertical) bounds.origin.y += delta;
    else bounds.origin.x += delta;
    NSPoint origin = [clip constrainBoundsRect:bounds].origin;
    if (NSEqualPoints(origin, clip.bounds.origin)) return;
    [clip scrollToPoint:origin];
    [_scroller reflectScrolledClipView:clip];
    [self updateTabDragAtPoint:_dragPoint];
}

- (void)settleTabDragAtInsertionIndex:(NSUInteger)insertionIndex {
    NSView *tab = _draggedTab;
    if (!tab) return;
    NSUInteger destination = [self destinationForInsertionIndex:insertionIndex];
    NSArray<NSView *> *original = _dragTabs;
    NSArray<NSView *> *originalOrder = _dragOriginalOrder;
    NSIndexSet *noteIndexes = _dragNoteIndexes;
    NSArray<NSValue *> *frames = _dragFrames;
    NSArray<NSView *> *reordered = [self previewOrderForDestination:destination];
    BOOL changesOrder = destination != _dragSourceIndex;
    NSUInteger generation = _dragGeneration;
    [self clearTabDrag];
    BOOL moved = changesOrder && self.reorderTab && self.reorderTab(tab, insertionIndex);
    if (![self.tabDocument.subviews isEqualToArray:originalOrder]) {
        if (generation == _dragGeneration) [self fitTabs];
        return;
    }
    NSArray<NSView *> *order = moved ? reordered : original;
    if (moved) {
        NSMutableArray<NSView *> *updatedOrder = [originalOrder mutableCopy];
        [updatedOrder replaceObjectsAtIndexes:noteIndexes withObjects:order];
        self.tabDocument.subviews = updatedOrder;
    }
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

- (void)viewWillMoveToWindow:(NSWindow *)newWindow {
    [self setWindowHeldForTabDrag:NO];
    NSNotificationCenter *center = NSNotificationCenter.defaultCenter;
    for (NSNotificationName name in @[NSWindowDidBecomeKeyNotification, NSWindowDidResignKeyNotification,
                                      NSWindowDidMoveNotification]) {
        if (self.window) [center removeObserver:self name:name object:self.window];
        if (newWindow) [center addObserver:self selector:@selector(pointerGeometryChanged:) name:name object:newWindow];
    }
    [super viewWillMoveToWindow:newWindow];
}

- (void)viewDidMoveToWindow {
    [super viewDidMoveToWindow];
    [self updateSidebarCursorTracking];
    [self refreshPointerAppearance];
}

- (void)updateTrackingAreas {
    [super updateTrackingAreas];
    if (_pointerTracking) {
        [self removeTrackingArea:_pointerTracking];
        _pointerTracking = nil;
    }
    NSRect trackingRect = NSIntersectionRect(self.bounds, self.visibleRect);
    if (!NSIsEmptyRect(trackingRect)) {
        _pointerTracking = [[NSTrackingArea alloc] initWithRect:trackingRect
            options:NSTrackingMouseEnteredAndExited | NSTrackingMouseMoved | NSTrackingActiveAlways
            owner:self userInfo:nil];
        [self addTrackingArea:_pointerTracking];
    }
    [self updateSidebarCursorTracking];
    [self refreshPointerAppearance];
}

- (void)updateSidebarCursorTracking {
    BOOL active = self.window && self.showsTabsInSidebar && !self.animatesPeek && !self.isHiddenOrHasHiddenAncestor;
    if (active && !_sidebarCursorTracking) {
        // The editor overlaps a peeking sidebar. Register native cursor updates separately
        // from the always-active hover tracker used to protect the title-bar drag region.
        _sidebarCursorTracking = [[NSTrackingArea alloc] initWithRect:NSZeroRect
            options:NSTrackingCursorUpdate | NSTrackingActiveInKeyWindow | NSTrackingInVisibleRect owner:self userInfo:nil];
        [self addTrackingArea:_sidebarCursorTracking];
    } else if (!active && _sidebarCursorTracking) {
        [self removeTrackingArea:_sidebarCursorTracking];
        _sidebarCursorTracking = nil;
    }
}

- (void)pointerGeometryChanged:(NSNotification *)notification {
    if (_draggedTab && [notification.name isEqualToString:NSWindowDidResignKeyNotification]) [self cancelTabDrag];
    [self refreshPointerAppearance];
}

- (void)updateActionColors {
    NSColor *quiet = self.showsTabsInSidebar ? TabActionColor(0.43, 0.64) : TabActionColor(0.55, 0.58);
    NSColor *hovered = self.showsTabsInSidebar ? TabActionColor(0.28, 0.84) : quiet;
    for (NSButton *action in @[_newTabButton, _searchButton, _allTabsButton]) {
        action.contentTintColor = action == _hoveredAction ? hovered : quiet;
    }
    BOOL onFrame = !(self.window.styleMask & NSWindowStyleMaskFullScreen);
    [_newTabFace updateWithHovering:_hoveredAction == _newTabButton onFrame:onFrame];
    BOOL singleTab = self.tabDocument.subviews.count == 1;
    _newTabButton.alphaValue = (self.showsTabsInSidebar || singleTab || _pointerInStrip) ? 1 : 0;
    self.needsDisplay = YES;
}

- (void)setHoveredTab:(NSView *)tab {
    NSView *previous = _hoveredTab;
    if (previous == tab) return;
    _hoveredTab = tab;
    if (!self.tabHoverAppearance) return;
    if (previous) self.tabHoverAppearance(previous, NO);
    if (tab) self.tabHoverAppearance(tab, YES);
}

- (void)clearPointerAppearance {
    [self setHoveredTab:nil];
    if (!_pointerInStrip && !_hoveredAction) return;
    _pointerInStrip = NO;
    _hoveredAction = nil;
    [self updateActionColors];
}

- (void)setWindowHeldForTabDrag:(BOOL)held {
    if (!held) {
        _windowHeldForTabDrag.movable = YES;
        _windowHeldForTabDrag = nil;
        return;
    }
    if (self.window.isMovable) {
        _windowHeldForTabDrag = self.window;
        self.window.movable = NO;
    }
}

- (NSButton *)actionButtonAtPoint:(NSPoint)point {
    for (NSButton *button in @[_newTabButton, _searchButton, _allTabsButton]) {
        if (!button.hidden && NSPointInRect(point, button.frame)) return button;
    }
    return nil;
}

- (NSView *)windowContentHitAtPoint:(NSPoint)windowPoint {
    NSView *content = self.window.contentView;
    NSPoint hitPoint = [content.superview convertPoint:windowPoint fromView:nil];
    return [content hitTest:hitPoint];
}

- (void)updatePointerAtWindowPoint:(NSPoint)windowPoint {
    NSPoint point = [self convertPoint:windowPoint fromView:nil];
    NSRect visible = NSIntersectionRect(self.bounds, self.visibleRect);
    BOOL inside = self.window && !self.animatesPeek && !self.isHiddenOrHasHiddenAncestor &&
        NSPointInRect(point, visible);
    if (inside && self.showsTabsInSidebar) {
        // A search popup or the resize grip can cover the sidebar's visible rectangle.
        inside = [[self windowContentHitAtPoint:windowPoint] isDescendantOf:self];
    }
    NSButton *action = inside ? [self actionButtonAtPoint:point] : nil;

    // As in Search's DragStrip (Stage.swift), disarm the native title-bar
    // drag before the click arrives. A tab's gesture recognizer is too late
    // to stop AppKit once it has started moving the window.
    BOOL inTopTabs = !self.showsTabsInSidebar && (action != nil || NSPointInRect(point, [self visibleTabRow]));
    BOOL fullScreen = (self.window.styleMask & NSWindowStyleMaskFullScreen) != 0;
    [self setWindowHeldForTabDrag:inside && self.window.isVisible && !fullScreen && inTopTabs];

    if (!inside || !self.window.isKeyWindow) {
        [self clearPointerAppearance];
        return;
    }

    if (!_pointerInStrip || _hoveredAction != action) {
        _pointerInStrip = YES;
        _hoveredAction = action;
        [self updateActionColors];
    }

    NSView *hovered = nil;
    if (!action && !_liftedTab && NSPointInRect(point, [self visibleTabRow])) {
        // Each tab's visibleRect can include its siblings. Resolve one view from
        // the actual tab frames, inside the scroll viewport.
        NSView *document = self.tabDocument;
        NSPoint location = [document convertPoint:windowPoint fromView:nil];
        for (NSView *tab in document.subviews) {
            if (!tab.hidden && NSMouseInRect(location, tab.frame, document.isFlipped)) {
                hovered = tab;
                break;
            }
        }
    }
    [self setHoveredTab:hovered];
    // The sidebar owns the cursor in the space between its controls too.
    if (self.showsTabsInSidebar) [NSCursor.arrowCursor set];
}

- (NSView *)hitTest:(NSPoint)point {
    return self.animatesPeek ? nil : [super hitTest:point];
}

- (void)setAnimatesPeek:(BOOL)animatesPeek {
    if (_animatesPeek == animatesPeek) return;
    _animatesPeek = animatesPeek;
    [self updateSidebarCursorTracking];
    [self.window invalidateCursorRectsForView:self];
    [self refreshPointerAppearance];
}

- (void)resetCursorRects {
    [super resetCursorRects];
    if (!self.showsTabsInSidebar || self.animatesPeek) return;
    NSRect rows = NSIntersectionRect(self.visibleRect, [self visibleTabRow]);
    if (!NSIsEmptyRect(rows)) [self addCursorRect:rows cursor:NSCursor.arrowCursor];
}

- (void)setHidden:(BOOL)hidden {
    if (self.hidden == hidden) return;
    [super setHidden:hidden];
    [self updateSidebarCursorTracking];
    [self refreshPointerAppearance];
}

- (void)refreshPointerAppearance {
    if (self.window) [self updatePointerAtWindowPoint:self.window.mouseLocationOutsideOfEventStream];
    else {
        [self setWindowHeldForTabDrag:NO];
        [self clearPointerAppearance];
    }
}

- (void)cursorUpdate:(NSEvent *)event {
    if (self.showsTabsInSidebar) [self updatePointerAtWindowPoint:event.locationInWindow];
    else [super cursorUpdate:event];
}

- (void)mouseEntered:(NSEvent *)event { [self updatePointerAtWindowPoint:event.locationInWindow]; }
- (void)mouseMoved:(NSEvent *)event { [self updatePointerAtWindowPoint:event.locationInWindow]; }
- (void)mouseExited:(NSEvent *)event {
    [self setWindowHeldForTabDrag:NO];
    [self clearPointerAppearance];
}

- (void)drawRect:(NSRect)dirtyRect {
    [super drawRect:dirtyRect];
    if (self.showsTabsInSidebar) {
        for (NSButton *action in @[_searchButton, _newTabButton]) {
            if (action.hidden || action.transparent || !NSIntersectsRect(dirtyRect, action.frame)) continue;
            NSColor *fill = action == _hoveredAction ? TabActionColor(0.89, 0.17) : TabActionColor(0.925, 0.125);
            [fill setFill];
            [[NSBezierPath bezierPathWithRoundedRect:action.frame xRadius:7 yRadius:7] fill];
        }
    } else if (_hoveredAction && !_hoveredAction.hidden) {
        [TabActionColor(0.965, 0.15) setFill];
        [[NSBezierPath bezierPathWithRoundedRect:_hoveredAction.frame xRadius:9 yRadius:9] fill];
    }
}

- (BOOL)mouseDownCanMoveWindow { return NO; }

- (BOOL)allowsWindowDrag {
    return self.window.isMovable && !(self.window.styleMask & NSWindowStyleMaskFullScreen) &&
        !self.animatesPeek && !self.isHiddenOrHasHiddenAncestor;
}

- (void)mouseDown:(NSEvent *)event {
    _windowDragPress = nil;
    [self updatePointerAtWindowPoint:event.locationInWindow];
    if (![self allowsWindowDrag]) {
        [super mouseDown:event];
        return;
    }

    if (self.showsTabsInSidebar) {
        // Only the strip and its bare scroll surfaces can act as a window drag handle.
        NSView *hit = [self windowContentHitAtPoint:event.locationInWindow];
        if (hit != self && hit != _scroller && hit != _scroller.contentView && hit != self.tabDocument) return;
    } else {
        NSPoint point = [self convertPoint:event.locationInWindow fromView:nil];
        if (NSPointInRect(point, _scroller.frame) || [self actionButtonAtPoint:point]) return;
    }
    _windowDragPress = event;
}

- (void)mouseDragged:(NSEvent *)event {
    if (_windowDragPress && ![self allowsWindowDrag]) _windowDragPress = nil;
    NSEvent *press = _windowDragPress;
    if (press && hypot(event.locationInWindow.x - press.locationInWindow.x,
                       event.locationInWindow.y - press.locationInWindow.y) >= 3) {
        _windowDragPress = nil;
        [self.window performWindowDragWithEvent:press];
    } else if (!press) {
        [super mouseDragged:event];
    }
}

- (void)mouseUp:(NSEvent *)event {
    if (!_windowDragPress) [super mouseUp:event];
    _windowDragPress = nil;
}

- (void)fitTabs {
    [self cancelTabDrag];
    BOOL titledAction = self.showsTabsInSidebar && !self.showsNoteSearch && _newTabButton.image;
    if (titledAction && !_newTabFace) {
        _newTabFace = [[NPSearchQuietFace alloc] initWithFrame:_newTabButton.bounds];
        _newTabFace.autoresizingMask = NSViewWidthSizable | NSViewHeightSizable;
        [_newTabButton addSubview:_newTabFace];
    }
    _newTabFace.hidden = !titledAction;
    _newTabButton.transparent = titledAction;
    if (self.showsTabsInSidebar) [self fitSidebarTabs];
    else [self fitTopTabs];
    [self.window invalidateCursorRectsForView:self];
    if (_selectedTab.superview == self.tabDocument) [self.tabDocument scrollRectToVisible:_selectedTab.frame];
    [self refreshPointerAppearance];
    [self updateActionColors];
}

- (void)fitSidebarTabs {
    _allTabsButton.hidden = YES;
    // Leave the resize grip clear at the sidebar's trailing edge.
    const CGFloat inset = 12, rowHeight = 28, gap = 2, actionGap = 6, bottomInset = 8;
    const CGFloat pinHeight = 25, tileGap = 4;
    NSSize size = self.bounds.size;
    CGFloat rowWidth = MAX(0, size.width - 2 * inset);
    NSArray<NSView *> *pins = [self visiblePinnedTabs];
    NSMutableArray<NSView *> *tabs = [self.tabDocument.subviews mutableCopy];
    [tabs removeObjectsInArray:pins];
    NSUInteger pinColumns = rowWidth >= 140 ? 2 : 1;
    NSUInteger pinRows = (pins.count + pinColumns - 1) / pinColumns;
    CGFloat pinnedHeight = pinRows ? pinRows * (pinHeight + tileGap) - tileGap : 0;
    CGFloat rowsHeight = tabs.count ? tabs.count * (rowHeight + gap) - gap : 0;
    rowsHeight += pinnedHeight + (pins.count && tabs.count ? actionGap : 0);

    BOOL fullscreen = (self.window.styleMask & NSWindowStyleMaskFullScreen) != 0;
    CGFloat actionsTop = MAX(0, size.height - (fullscreen ? 8 : 52));
    CGFloat actionHeight = MIN(rowHeight, actionsTop);
    CGFloat actionY = actionsTop - actionHeight;
    CGFloat newTabX = inset, actionWidth = rowWidth;
    if (self.showsNoteSearch) {
        CGFloat buttonGap = MIN(actionGap, rowWidth);
        actionWidth = (rowWidth - buttonGap) / 2;
        _searchButton.frame = NSMakeRect(inset, actionY, actionWidth, actionHeight);
        newTabX += actionWidth + buttonGap;
    }
    _newTabButton.frame = NSMakeRect(newTabX, actionY, actionWidth, actionHeight);

    CGFloat rowsTop = MAX(0, actionY - actionGap);
    CGFloat visibleRows = MIN(rowsHeight, MAX(0, rowsTop - bottomInset));
    _scroller.frame = NSMakeRect(inset, rowsTop - visibleRows, rowWidth, visibleRows);

    CGFloat documentHeight = MAX(rowsHeight, NSHeight(_scroller.contentView.bounds));
    [self.tabDocument setFrameSize:NSMakeSize(NSWidth(_scroller.contentView.bounds), documentHeight)];
    [_scroller tile];
    CGFloat documentWidth = NSWidth(_scroller.contentView.bounds);
    [self.tabDocument setFrameSize:NSMakeSize(documentWidth, documentHeight)];

    // Legacy scroll bars shrink the clip view. Reserve room for overlay scroll bars only.
    rowWidth = documentWidth;
    if (_scroller.scrollerStyle == NSScrollerStyleOverlay && rowsHeight > NSHeight(_scroller.contentView.bounds)) {
        CGFloat scrollerWidth = [NSScroller scrollerWidthForControlSize:_scroller.verticalScroller.controlSize
                                                         scrollerStyle:NSScrollerStyleOverlay];
        rowWidth = MAX(0, rowWidth - scrollerWidth);
    }
    CGFloat pinWidth = (rowWidth - (pinColumns - 1) * tileGap) / pinColumns;
    for (NSUInteger i = 0; i < pins.count; i++) {
        NSUInteger row = i / pinColumns;
        NSUInteger column = i % pinColumns;
        CGFloat x = column * (pinWidth + tileGap);
        CGFloat y = documentHeight - pinHeight - row * (pinHeight + tileGap);
        pins[i].frame = NSMakeRect(x, y, pinWidth, pinHeight);
    }

    CGFloat y = documentHeight - rowHeight - pinnedHeight - (pins.count ? actionGap : 0);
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
    const CGFloat trailing = 12, dragRoom = 40, buttonWidth = 30, gap = 2;
    const CGFloat rowHeight = 28, actionHeight = 27, minimumWidth = 36, preferredWidth = 186;
    const CGFloat minimumPinWidth = 48, preferredPinWidth = 76;
    CGFloat leading = MAX(0, self.leadingReservedWidth);
    CGFloat width = MAX(0, NSWidth(self.bounds) - self.trailingReservedWidth);
    NSArray<NSView *> *pins = [self visiblePinnedTabs];
    NSMutableArray<NSView *> *tabs = [self.tabDocument.subviews mutableCopy];
    [tabs removeObjectsInArray:pins];
    NSUInteger count = pins.count + tabs.count;
    CGFloat gaps = gap * (count ? count - 1 : 0);

    // Keep the window's controls clear and the last part of the row draggable.
    CGFloat searchRoom = self.showsNoteSearch ? buttonWidth + gap : 0;
    CGFloat room = MAX(0, width - leading - gap - buttonWidth - trailing - searchRoom);
    CGFloat available = MAX(0, room - dragRoom);
    CGFloat minimumWidths = minimumWidth * tabs.count + minimumPinWidth * pins.count;
    BOOL overflows = count > 0 && minimumWidths + gaps > available;
    if (overflows) {
        CGFloat roomWithMenu = MAX(0, room - gap - buttonWidth);
        CGFloat minimumViewport = pins.count ? minimumPinWidth : minimumWidth;
        available = MAX(MAX(0, roomWithMenu - dragRoom), MIN(minimumViewport, roomWithMenu));
    }
    CGFloat pinWidth = pins.count
        ? MIN(preferredPinWidth, MAX(minimumPinWidth, floor((available - gaps) / count))) : 0;
    CGFloat tabWidth = tabs.count
        ? MIN(preferredWidth, MAX(minimumWidth, floor((available - gaps - pinWidth * pins.count) / tabs.count))) : 0;

    CGFloat x = 0;
    for (NSView *pin in pins) {
        pin.frame = NSMakeRect(x, 0, pinWidth, rowHeight);
        x += pinWidth + gap;
    }
    for (NSView *tab in tabs) {
        tab.frame = NSMakeRect(x, 0, tabWidth, rowHeight);
        x += tabWidth + gap;
    }
    CGFloat documentWidth = count ? x - gap : 0;
    CGFloat viewport = MIN(available, documentWidth);
    CGFloat centerY = NSMidY(self.bounds);
    _scroller.frame = NSMakeRect(leading, centerY - rowHeight / 2, viewport, rowHeight);
    self.tabDocument.frame = NSMakeRect(0, 0, documentWidth, rowHeight);
    _newTabButton.frame = NSMakeRect(leading + viewport + gap, centerY - actionHeight / 2, buttonWidth, actionHeight);
    _allTabsButton.frame = NSOffsetRect(_newTabButton.frame, buttonWidth + gap, 0);
    _allTabsButton.hidden = !overflows;
    if (self.showsNoteSearch) {
        _searchButton.frame = NSMakeRect(width - trailing - buttonWidth, centerY - actionHeight / 2, buttonWidth, actionHeight);
    }
}
@end
