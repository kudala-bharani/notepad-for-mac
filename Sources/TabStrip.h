#import <AppKit/AppKit.h>

BOOL NPTabRevealContainsPoint(NSPoint point, NSRect windowBounds, NSRect revealRect,
                              BOOL sidebar, BOOL isVisible, BOOL fullscreen, BOOL atScreenEdge);

@interface NPTabStrip : NSView
@property (nonatomic, readonly) NSView *tabDocument;
@property (nonatomic, readonly) NSButton *searchButton;
@property (nonatomic) BOOL showsTabsInSidebar;
@property (nonatomic) BOOL showsNoteSearch;
@property (nonatomic) BOOL animatesPeek;
// Insets for controls hosted by the window title bar, used only with top tabs.
@property (nonatomic) CGFloat leadingReservedWidth;
@property (nonatomic) CGFloat trailingReservedWidth;
@property (nonatomic, copy) void (^selectTab)(NSView *tab);
@property (nonatomic, copy) BOOL (^reorderTab)(NSView *tab, NSUInteger insertionIndex);
@property (nonatomic, copy) void (^tabDragAppearance)(NSView *tab, BOOL carried, BOOL rowCarrying);
@property (nonatomic, copy) void (^tabHoverAppearance)(NSView *tab, BOOL hovered);
- (instancetype)initWithNewTabButton:(NSButton *)button;
- (void)updateLayoutWithUtilityTabs:(NSArray<NSView *> *)utilityTabs selectedTab:(NSView *)selectedTab;
- (void)enableDraggingForTabButton:(NSButton *)button;
- (void)disableDraggingForTabButton:(NSButton *)button;
- (void)cancelTabDrag;
@end
