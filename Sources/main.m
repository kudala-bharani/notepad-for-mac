#import <AppKit/AppKit.h>
#import <Sparkle/Sparkle.h>
#import "Appearance.h"
#import "EditorTypography.h"
#import "FeatureOverview.h"
#import "LiveEditor.h"
#import "LiveMarkdown.h"
#import "NoteSearchPopup.h"
#import "NotepadSettings.h"
#import "NotepadShortcuts.h"
#import "KanbanBoard.h"
#import "KanbanView.h"
#import "LineNumberView.h"
#import "SessionStore.h"
#import "NoteExport.h"
#import "SuggestedFilename.h"
#import "TabStrip.h"
#import "TextCount.h"
#import "Timestamp.h"
#import "WindowCursor.h"
#import "NotepadChrome-Swift.h"
#import <QuartzCore/CAAnimation.h>
#import <QuartzCore/CALayer.h>
#import <QuartzCore/CAMediaTimingFunction.h>
#import <QuartzCore/CATransaction.h>

@interface NPBackgroundFillView : NSView
@property (nonatomic, weak) NSView *avoidingView;
- (void)setColor:(NSColor *)color opacity:(CGFloat)opacity;
@end

@implementation NPBackgroundFillView {
    NSColor *_color;
    CGFloat _opacity;
}

- (void)setColor:(NSColor *)color opacity:(CGFloat)opacity {
    _color = color;
    _opacity = opacity;
    self.needsDisplay = YES;
}

- (void)drawRect:(NSRect)dirtyRect {
    [[_color colorWithAlphaComponent:_opacity] setFill];
    NSRect dirty = NSIntersectionRect(dirtyRect, self.bounds);
    NSView *panel = self.avoidingView;
    if (!panel) {
        NSRectFillUsingOperation(dirty, NSCompositingOperationSourceOver);
        return;
    }

    // Chrome remains opaque without putting a backing underneath the translucent editor.
    NSRect cutout = [self convertRect:panel.bounds fromView:panel];
    CGFloat radius = panel.layer.cornerRadius;
    NSBezierPath *chrome = [NSBezierPath bezierPathWithRect:self.bounds];
    chrome.windingRule = NSWindingRuleEvenOdd;
    [chrome appendBezierPathWithRoundedRect:cutout xRadius:radius yRadius:radius];
    [NSGraphicsContext saveGraphicsState];
    NSRectClip(dirty);
    [chrome fill];
    [NSGraphicsContext restoreGraphicsState];
}

- (NSView *)hitTest:(NSPoint)point { return nil; }

- (void)viewDidChangeEffectiveAppearance {
    [super viewDidChangeEffectiveAppearance];
    self.needsDisplay = YES;
}
@end

@interface NPUpdateButton : NSButton <NPArrowCursorRegion>
@end

@implementation NPUpdateButton
- (void)resetCursorRects {
    [super resetCursorRects];
    NSRect rect = self.visibleRect;
    if (!self.isHiddenOrHasHiddenAncestor && !NSIsEmptyRect(rect)) {
        [self addCursorRect:rect cursor:NSCursor.arrowCursor];
    }
}
@end

@interface NPWindowDragBand : NSView
@end

@implementation NPWindowDragBand
- (void)mouseDown:(NSEvent *)event {
    if (self.window.isMovable) [self.window performWindowDragWithEvent:event];
}
@end

static const CGFloat NPChromeHeight = 52;
static const CGFloat NPUpdateButtonWidth = 44;
static const CGFloat NPUpdateButtonHeight = 28;
static NSString *const NPTabPeekAnimationKey = @"NotepadTabPeek";
static const CGFloat NPSidebarWidth = 232;
static const CGFloat NPSidebarMinWidth = 176;
static const CGFloat NPSidebarMaxWidth = 440;
static const CGFloat NPSidebarMinEditorWidth = 216;
static NSString *const NPSidebarWidthDefaultsKey = @"NotepadSidebarWidth";
static const CGFloat NPTextCountHeight = 28;
static const CGFloat NPCardGap = 8;
static const CGFloat NPCardRadius = 10;
static const NSTimeInterval NPSidebarRevealDuration = 0.24;
static const NSTimeInterval NPSidebarHideDuration = 0.20;

@interface NPTab : NSView
@property (nonatomic, strong) NSButton *selectButton;
@property (nonatomic, strong) NSButton *closeButton;
@property (nonatomic, strong) NPSearchTabFace *face;
@property (nonatomic, copy) NSString *symbol;
@property (nonatomic, copy) NSString *tabTitle;
@property (nonatomic, strong) NSMenuItem *pinActionItem;
@property (nonatomic, strong) NSMenuItem *duplicateActionItem;
@property (nonatomic, strong) NSMenuItem *renameActionItem;
@property (nonatomic) BOOL pinningEnabled;
@property (nonatomic) BOOL duplicationEnabled;
@property (nonatomic) BOOL renamingEnabled;
@property (nonatomic) BOOL inSidebar;
@property (nonatomic) BOOL selected;
- (void)displayTitle:(NSString *)title toolTip:(NSString *)toolTip selected:(BOOL)selected;
- (void)displayNote:(NPNote *)note selected:(BOOL)selected;
- (void)setCarried:(BOOL)carried rowCarrying:(BOOL)rowCarrying;
- (void)setHovered:(BOOL)hovered;
@end

@implementation NPTab {
    BOOL _hovered;
    BOOL _carried;
    BOOL _rowCarrying;
}

- (void)displayTitle:(NSString *)title toolTip:(NSString *)toolTip selected:(BOOL)selected {
    self.tabTitle = title;
    self.accessibilityLabel = title;
    self.selectButton.toolTip = toolTip;
    // The tooltip repeats the title, and VoiceOver would read it as help.
    self.selectButton.accessibilityHelp = @"";
    self.closeButton.accessibilityLabel = [NSString stringWithFormat:@"Close %@", title];
    NSMutableArray<NSAccessibilityCustomAction *> *actions =
        [NSMutableArray arrayWithObject:NPTabCloseAccessibilityAction(self.closeButton)];
    for (NSMenuItem *menuItem in self.menu.itemArray) {
        if (menuItem == self.duplicateActionItem) {
            [actions addObject:NPTabDuplicateAccessibilityAction(self.selectButton, menuItem)];
            continue;
        }
        __weak NSMenuItem *weakItem = menuItem;
        [actions addObject:[[NSAccessibilityCustomAction alloc] initWithName:menuItem.title handler:^BOOL {
            NSMenuItem *item = weakItem;
            return item && [NSApp sendAction:item.action to:item.target from:item];
        }]];
    }
    // VoiceOver ignores custom actions set on the button itself.
    self.selectButton.cell.accessibilityCustomActions = actions;
    self.selected = selected;
    [self updateAccessibilityState];
    [self updateFace];
}

- (void)updateAccessibilityState {
    NSButton *button = self.selectButton;
    BOOL pinned = [self.symbol isEqualToString:@"pin.fill"];
    NSString *label = pinned ? [self.tabTitle stringByAppendingString:@", pinned"] : self.tabTitle;
    if (![button.accessibilityLabel isEqualToString:label]) {
        button.accessibilityLabel = label;
        NSAccessibilityPostNotification(button, NSAccessibilityTitleChangedNotification);
    }
    if (![button.accessibilityValue isEqual:@(self.selected)]) {
        button.accessibilityValue = @(self.selected);
        NSAccessibilityPostNotification(button, NSAccessibilityValueChangedNotification);
    }
}

- (void)displayNote:(NPNote *)note selected:(BOOL)selected {
    NSString *title = (self.renamingEnabled ? note.customTitle : nil) ?: NPNoteTitle(note);
    self.symbol = self.pinningEnabled && note.pinned ? @"pin.fill" : nil;
    BOOL canPin = self.pinningEnabled && note.pinnable;
    BOOL canDuplicate = self.duplicationEnabled && note.pinnable;
    BOOL canRename = self.renamingEnabled && !note.filePath;
    if (canPin != (self.pinActionItem != nil) || canDuplicate != (self.duplicateActionItem != nil) ||
        canRename != (self.renameActionItem != nil)) {
        NSMenu *menu = canPin || canDuplicate || canRename ? [[NSMenu alloc] initWithTitle:@""] : nil;
        self.pinActionItem = canPin ? [menu addItemWithTitle:@"Pin Tab" action:@selector(toggleNotePin:) keyEquivalent:@""] : nil;
        self.duplicateActionItem = canDuplicate ?
            [menu addItemWithTitle:@"Duplicate Tab" action:@selector(duplicateTab:) keyEquivalent:@""] : nil;
        self.renameActionItem = canRename ? [menu addItemWithTitle:@"Rename Tab…" action:@selector(renameTab:) keyEquivalent:@""] : nil;
        for (NSMenuItem *item in menu.itemArray) {
            item.target = self.selectButton.target;
            item.representedObject = note;
        }
        self.menu = menu;
        self.selectButton.menu = menu;
        self.closeButton.menu = menu;
    }
    self.pinActionItem.title = note.pinned ? @"Unpin Tab" : @"Pin Tab";
    [self displayTitle:title toolTip:note.filePath ?: title selected:selected];
    self.selectButton.accessibilityHelp = note.filePath.stringByDeletingLastPathComponent ?: @"";
}

- (BOOL)isCompact {
    return !self.inSidebar && NSWidth(self.bounds) < 104;
}

- (BOOL)showsClose {
    return _hovered && !_rowCarrying && (!self.isCompact || self.selected);
}

- (void)updateFace {
    self.closeButton.hidden = !self.showsClose;
    BOOL onFrame = self.inSidebar && !(self.window.styleMask & NSWindowStyleMaskFullScreen);
    [self.face updateWithTitle:self.tabTitle ?: @"" symbol:self.symbol selected:self.selected
                      hovering:_hovered inSidebar:self.inSidebar onFrame:onFrame compact:self.isCompact
                       carried:_carried rowCarrying:_rowCarrying];
}

- (void)setCarried:(BOOL)carried rowCarrying:(BOOL)rowCarrying {
    _carried = carried;
    _rowCarrying = rowCarrying;
    [self updateFace];
}

- (void)layout {
    [super layout];
    NSRect bounds = self.bounds;
    self.selectButton.frame = bounds;
    self.face.frame = bounds;
    self.closeButton.frame = NPTabCloseButtonRect(bounds, [self.symbol isEqualToString:@"pin.fill"], self.isCompact);
    [self updateFace];
}

- (void)setHovered:(BOOL)hovered {
    if (_hovered == hovered) return;
    _hovered = hovered;
    [self updateFace];
}

@end

@interface NPApp : NSObject <NSApplicationDelegate, NSWindowDelegate, NSTextViewDelegate, NSSearchFieldDelegate,
                             SPUStandardUserDriverDelegate>
@property (nonatomic, strong) NSWindow *window;
@property (nonatomic, strong) NSView *editorHost;
@property (nonatomic, strong) NSVisualEffectView *editorMatte;
@property (nonatomic, strong) NPBackgroundFillView *editorTint;
@property (nonatomic, strong) NPBackgroundFillView *chromeBacking;
@property (nonatomic, strong) NPBackgroundFillView *tabOverlayBacking;
@property (nonatomic, strong) NSView *windowDragBand;
@property (nonatomic, weak) NSView *hiddenTrafficLightBar;
@property (nonatomic, strong) NSTrackingArea *tabRevealTrackingArea;
@property (nonatomic, strong) NSTimer *tabRevealTimer;
@property (nonatomic) BOOL tabRevealTargetVisible;
@property (nonatomic) BOOL tabNavigationTargetVisible;
@property (nonatomic) NSUInteger tabPeekAnimationGeneration;
@property (nonatomic, strong) NSTimer *sidebarInsetTimer;
@property (nonatomic, strong) id tabRevealEventMonitor;
@property (nonatomic, strong) NSMenuItem *keepTabsVisibleItem;
@property (nonatomic) BOOL keepsTabsVisible;
@property (nonatomic, strong) NPTabStrip *tabStrip;
@property (nonatomic, strong) NSLayoutConstraint *sidebarWidth;
@property (nonatomic, strong) NSLayoutConstraint *sidebarWidthLimit;
@property (nonatomic, strong) NSLayoutConstraint *sidebarGripCenter;
@property (nonatomic, strong) NPSearchSidebarGrip *sidebarGrip;
@property (nonatomic) CGFloat preferredSidebarWidth;
@property (nonatomic, strong) NSLayoutConstraint *editorTop;
@property (nonatomic, strong) NSLayoutConstraint *editorBelowTabs;
@property (nonatomic, strong) NSLayoutConstraint *editorLeading;
@property (nonatomic, strong) NSLayoutConstraint *editorTrailing;
@property (nonatomic, strong) NSLayoutConstraint *editorBottom;
@property (nonatomic) CGFloat trafficLightSpacing;
@property (nonatomic) BOOL placingTrafficLights;
@property (nonatomic) BOOL trafficLightLayoutQueued;
@property (nonatomic, copy) NSArray<NSLayoutConstraint *> *topTabLayout;
@property (nonatomic, copy) NSArray<NSLayoutConstraint *> *sidebarTabLayout;
@property (nonatomic, strong) NPFeatureOverview *featureOverview;
@property (nonatomic) BOOL showsFeatureOverviewOnLaunch;
@property (nonatomic, strong) NPSettingsViewController *settingsController;
@property (nonatomic, weak) NSButton *addTabButton;
@property (nonatomic, strong) NPTab *settingsTab;
@property (nonatomic, strong) NPTab *kanbanTab;
@property (nonatomic, strong) NPKanbanView *kanbanView;
@property (nonatomic, strong) NPKanbanBoard *kanbanBoard;
@property (nonatomic, strong) NSMenuItem *kanbanMenuItem;
@property (nonatomic) BOOL kanbanEnabled;
@property (nonatomic, strong) SPUStandardUpdaterController *updaterController;
@property (nonatomic, strong) NSButton *updateButton;
@property (nonatomic, strong) NSTitlebarAccessoryViewController *fullscreenUpdateAccessory;
@property (nonatomic, strong) NSMenuItem *formatMenuItem;
@property (nonatomic, strong) NSMenuItem *formatDivider;
@property (nonatomic, strong) NSMenuItem *taskDivider;
@property (nonatomic, strong) NSMenuItem *markdownCopyItem;
@property (nonatomic, strong) NSMenuItem *pasteMarkdownItem;
@property (nonatomic) NPTheme theme;
@property (nonatomic) CGFloat editorTransparency;
@property (nonatomic) CGFloat editorTextSize;
@property (nonatomic) BOOL markdownEnabled;
@property (nonatomic) BOOL checkboxesEnabled;
@property (nonatomic) BOOL sortsCompletedTasks;
@property (nonatomic) BOOL reordersChecklistItems;
@property (nonatomic) BOOL restoresTabs;
@property (nonatomic) BOOL autoHidesTabs;
@property (nonatomic) BOOL staysOnTop;
@property (nonatomic) NSUInteger openDialogs;
@property (nonatomic) BOOL showsTabsInSidebar;
@property (nonatomic) BOOL dragToReorderTabs;
@property (nonatomic) BOOL pinsTabs;
@property (nonatomic) BOOL duplicatesTabs;
@property (nonatomic) BOOL renamesTabs;
@property (nonatomic, strong) NSMenuItem *pinTabMenuItem;
@property (nonatomic, strong) NSMenuItem *exportNotesMenuItem;
@property (nonatomic, strong) NSMenuItem *dateTimeMenuItem;
@property (nonatomic) BOOL searchAcrossNotes;
@property (nonatomic, strong) NSMenuItem *currentNoteFindMenuItem;
@property (nonatomic, strong) NPNoteSearchPopup *noteSearchPopup;
@property (nonatomic, copy) NSString *displayedNoteSearchQuery;
@property (nonatomic, copy) NSArray<NPNoteSearchSource *> *noteSearchSources;
@property (nonatomic, strong) NSMutableArray<NPNoteSearchCursor *> *noteSearchPageCursors;
@property (nonatomic, strong) NSOperationQueue *noteSearchQueue;
@property (nonatomic, strong) NSBlockOperation *noteSearchOperation;
@property (nonatomic) BOOL opensNoteSearchResultWhenReady;
@property (nonatomic) NSInteger pendingNoteSearchDirection;
@property (nonatomic, weak) NSResponder *noteSearchPreviousResponder;
@property (nonatomic, strong) id noteSearchClickMonitor;
@property (nonatomic) BOOL spellCheckingEnabled;
@property (nonatomic) BOOL clickablePastedURLs;
@property (nonatomic) BOOL showsLineNumbers;
@property (nonatomic) BOOL suggestsFilenames;
@property (nonatomic) BOOL exportsNotes;
@property (nonatomic) BOOL showsTextCount;
@property (nonatomic) BOOL insertsDateTime;
@property (nonatomic, strong) NSTextField *textCountLabel;
@property (nonatomic, strong) NSLayoutConstraint *textCountAfterWarning;
@property (nonatomic, strong) NSOperationQueue *textCountQueue;
@property (nonatomic, strong) NSBlockOperation *textCountOperation;
@property (nonatomic, strong) NSMutableDictionary<NSString *, NPTab *> *tabViews;
@property (nonatomic, strong) NSMutableDictionary<NSString *, NSScrollView *> *editors;
@property (nonatomic, strong) NSMutableArray<NSString *> *pendingOpenPaths;
@property (nonatomic, strong) NPNote *visibleNote;
@property (nonatomic, strong) NPSession *session;
@property (nonatomic, strong) NSURL *sessionURL;
@property (nonatomic, strong) NSTimer *saveTimer;
@property (nonatomic, strong) NSTextField *saveWarning;
@property (nonatomic, strong) NSError *loadError;
@property (nonatomic) BOOL needsSave;
- (void)selectNote:(NPNote *)note;
- (void)updateEditorSidebarInset;
- (void)updateEditorTabInsetsAnimated:(BOOL)animated;
- (void)updateTabRevealAtPoint:(NSPoint)windowPoint;
- (void)scheduleSave;
- (BOOL)openURL:(NSURL *)url;
- (BOOL)saveSessionShowingError:(BOOL)showError;
- (void)newTab:(id)sender;
- (void)closeTab:(id)sender;
- (void)reopenTab:(id)sender;
- (void)restoreSavedTabs:(id)sender;
- (void)nextTab:(id)sender;
- (void)previousTab:(id)sender;
- (void)openFiles:(id)sender;
- (void)saveFile:(id)sender;
- (void)saveFileAs:(id)sender;
- (void)showSettings:(id)sender;
- (void)showKanban:(id)sender;
- (void)showError:(NSError *)error title:(NSString *)title;
- (void)readSettings;
- (void)applySettings;
- (void)updateMarkdownRepresentationForNote:(NPNote *)note;
- (void)updateWordWrap:(BOOL)wrap;
- (void)formatBlock:(NSMenuItem *)sender;
- (void)formatInline:(NSMenuItem *)sender;
- (void)toggleTask:(id)sender;
- (void)toggleAlwaysOnTop:(id)sender;
- (void)insertDateTime:(id)sender;
- (void)toggleNotePin:(NSMenuItem *)sender;
- (void)duplicateTab:(NSMenuItem *)sender;
- (void)renameTab:(NSMenuItem *)sender;
- (void)changeTextSize:(NSMenuItem *)sender;
- (void)copyMarkdown:(id)sender;
- (void)pasteMarkdown:(id)sender;
@end

static NSMenuItem *MenuItem(NSString *title, SEL action, NSString *key,
                            NSEventModifierFlags modifiers, id target) {
    NSMenuItem *item = [[NSMenuItem alloc] initWithTitle:title action:action keyEquivalent:key];
    item.keyEquivalentModifierMask = modifiers;
    item.target = target;
    return item;
}

@interface NPShortcutMenuItem : NSMenuItem
@property (nonatomic, strong) NPShortcut *shortcut;
@property (nonatomic) BOOL alternateShortcut;
@end

@implementation NPShortcutMenuItem
@end

static NPShortcutMenuItem *ShortcutMenuItem(NSString *identifier, NSString *title, SEL action, id target) {
    NPShortcutMenuItem *item = [[NPShortcutMenuItem alloc] initWithTitle:title action:action keyEquivalent:@""];
    item.target = target;
    item.shortcut = NPShortcutWithIdentifier(identifier);
    return item;
}

static void ApplyMenuShortcuts(NSMenu *menu, NSUserDefaults *defaults) {
    for (NSMenuItem *item in menu.itemArray) {
        if ([item isKindOfClass:NPShortcutMenuItem.class]) {
            NPShortcutMenuItem *shortcutItem = (NPShortcutMenuItem *)item;
            NPApplyShortcutToMenuItem(shortcutItem, shortcutItem.shortcut, defaults, shortcutItem.alternateShortcut);
        }
        if (item.submenu) ApplyMenuShortcuts(item.submenu, defaults);
    }
}

static void ApplyShortcutToolTip(NSButton *button, NSString *title, NSString *identifier) {
    NPShortcut *shortcut = NPShortcutWithIdentifier(identifier);
    NSString *binding = NPShortcutDisplayString(shortcut, NSUserDefaults.standardUserDefaults);
    button.toolTip = [NSString stringWithFormat:@"%@ (%@)", title, binding];
}

static NSMenu *Submenu(NSMenu *parent, NSString *title) {
    NSMenuItem *item = [[NSMenuItem alloc] initWithTitle:title action:nil keyEquivalent:@""];
    NSMenu *menu = [[NSMenu alloc] initWithTitle:title];
    item.submenu = menu;
    [parent addItem:item];
    return menu;
}

static NSButton *IconButton(NSString *symbol, NSString *label, id target, SEL action) {
    NSImage *image = [NSImage imageWithSystemSymbolName:symbol accessibilityDescription:label];
    NSImageSymbolConfiguration *config = [NSImageSymbolConfiguration configurationWithPointSize:11 weight:NSFontWeightMedium];
    NSButton *button = [NSButton buttonWithImage:[image imageWithSymbolConfiguration:config]
                                         target:target action:action];
    button.bordered = NO;
    button.toolTip = label;
    button.accessibilityLabel = label;
    return button;
}

@implementation NPApp
- (instancetype)init {
    self = [super init];
    if (self) {
        NSUserDefaults *defaults = NSUserDefaults.standardUserDefaults;
        NSString *bundleIdentifier = NSBundle.mainBundle.bundleIdentifier;
        BOOL hasPriorPreferences = bundleIdentifier && [defaults persistentDomainForName:bundleIdentifier].count > 0;
        _sessionURL = [NPSession defaultURLForBundleIdentifier:bundleIdentifier];
        BOOL hasPriorSession = [NSFileManager.defaultManager fileExistsAtPath:_sessionURL.path];
        NSError *error = nil;
        _session = [NPSession loadFromURL:_sessionURL error:&error];
        if (!_session) {
            _session = [[NPSession alloc] init];
            _loadError = error;
        }
        BOOL development = [bundleIdentifier isEqualToString:@"com.kudala.notepad.dev"];
        if (development && !hasPriorSession && !_loadError) {
            [_session noteForNewTab].text = @"First draft\n\nChange this line, quit with ⌘Q, then run ./scripts/dev.sh again. Your edit should still be here.";
            [_session noteForNewTab].text = @"Weekend plans\n\nFind a quiet café\nOrder coffee\nFix one small bug";
            _needsSave = YES;
        }
        _showsFeatureOverviewOnLaunch = !development && !hasPriorSession && !hasPriorPreferences && !_loadError;
        _tabViews = [NSMutableDictionary dictionary];
        _editors = [NSMutableDictionary dictionary];
        _pendingOpenPaths = [NSMutableArray array];
        if (!development) {
            _updaterController = [[SPUStandardUpdaterController alloc] initWithStartingUpdater:NO
                                                                              updaterDelegate:nil
                                                                            userDriverDelegate:self];
        }
        NPRegisterSettingsDefaults(defaults);
        [NSNotificationCenter.defaultCenter addObserver:self selector:@selector(shortcutsDidChange:)
                                                    name:NPShortcutsDidChangeNotification object:defaults];
        [self readSettings];
        if (self.restoresTabs) {
            NSString *selectedID = _session.selectedID;
            [_session restoreSavedNotes];
            if (selectedID) _session.selectedID = selectedID;
        } else {
            [_session deferOpenNotes];
        }
    }
    return self;
}

- (void)shortcutsDidChange:(NSNotification *)notification {
    ApplyMenuShortcuts(NSApp.mainMenu, NSUserDefaults.standardUserDefaults);
    ApplyShortcutToolTip(self.addTabButton, @"New Tab", @"new-tab");
    ApplyShortcutToolTip(self.tabStrip.searchButton, @"Search across notes", @"find");
}

- (void)installMenus {
    NSMenu *bar = [[NSMenu alloc] initWithTitle:@""];
    NSMenu *app = Submenu(bar, @"Notepad");
    [app addItem:MenuItem(@"About Notepad", @selector(orderFrontStandardAboutPanel:), @"", 0, NSApp)];
    if (self.updaterController) {
        [app addItem:MenuItem(@"Check for Updates…", @selector(checkForUpdates:), @"", 0, self.updaterController)];
    }
    [app addItem:NSMenuItem.separatorItem];
    [app addItem:ShortcutMenuItem(@"settings", @"Settings…", @selector(showSettings:), self)];
    [app addItem:NSMenuItem.separatorItem];
    [app addItem:ShortcutMenuItem(@"hide", @"Hide Notepad", @selector(hide:), NSApp)];
    [app addItem:ShortcutMenuItem(@"hide-others", @"Hide Others", @selector(hideOtherApplications:), NSApp)];
    [app addItem:MenuItem(@"Show All", @selector(unhideAllApplications:), @"", 0, NSApp)];
    [app addItem:NSMenuItem.separatorItem];
    [app addItem:ShortcutMenuItem(@"quit", @"Quit Notepad", @selector(terminate:), NSApp)];

    NSMenu *file = Submenu(bar, @"File");
    [file addItem:ShortcutMenuItem(@"new-tab", @"New Tab", @selector(newTab:), self)];
    [file addItem:ShortcutMenuItem(@"new", @"New", @selector(newTab:), self)];
    [file addItem:ShortcutMenuItem(@"open", @"Open…", @selector(openFiles:), self)];
    [file addItem:NSMenuItem.separatorItem];
    [file addItem:ShortcutMenuItem(@"save", @"Save", @selector(saveFile:), self)];
    [file addItem:ShortcutMenuItem(@"save-as", @"Save As…", @selector(saveFileAs:), self)];
    [file addItem:ShortcutMenuItem(@"reveal-in-finder", @"Reveal in Finder", @selector(revealInFinder:), self)];
    self.exportNotesMenuItem = ShortcutMenuItem(@"export-notes", @"Export All Open Notes…", @selector(exportNotes:), self);
    self.exportNotesMenuItem.hidden = !self.exportsNotes;
    [file addItem:self.exportNotesMenuItem];
    [file addItem:NSMenuItem.separatorItem];
    [file addItem:ShortcutMenuItem(@"close-tab", @"Close Tab", @selector(closeTab:), self)];
    [file addItem:ShortcutMenuItem(@"reopen-tab", @"Reopen Closed Tab", @selector(reopenTab:), self)];
    [file addItem:ShortcutMenuItem(@"restore-tabs", @"Restore Saved Tabs", @selector(restoreSavedTabs:), self)];
    [file addItem:ShortcutMenuItem(@"close-window", @"Close Window", @selector(performClose:), nil)];

    NSMenu *edit = Submenu(bar, @"Edit");
    [edit addItem:ShortcutMenuItem(@"undo", @"Undo", @selector(undo:), nil)];
    [edit addItem:ShortcutMenuItem(@"redo", @"Redo", @selector(redo:), nil)];
    [edit addItem:NSMenuItem.separatorItem];
    [edit addItem:ShortcutMenuItem(@"cut", @"Cut", @selector(cut:), nil)];
    [edit addItem:ShortcutMenuItem(@"copy", @"Copy", @selector(copy:), nil)];
    self.markdownCopyItem = ShortcutMenuItem(@"copy-markdown", @"Copy as Markdown", @selector(copyMarkdown:), self);
    [edit addItem:self.markdownCopyItem];
    [edit addItem:ShortcutMenuItem(@"paste", @"Paste", @selector(paste:), nil)];
    self.pasteMarkdownItem = ShortcutMenuItem(@"paste-markdown", @"Paste as Markdown", @selector(pasteMarkdown:), self);
    [edit addItem:self.pasteMarkdownItem];
    [edit addItem:ShortcutMenuItem(@"select-all", @"Select All", @selector(selectAll:), nil)];
    self.dateTimeMenuItem = ShortcutMenuItem(@"insert-date-time", @"Insert Date and Time", @selector(insertDateTime:), self);
    self.dateTimeMenuItem.hidden = !self.insertsDateTime;
    [edit addItem:self.dateTimeMenuItem];
    [edit addItem:NSMenuItem.separatorItem];
    NSMenu *find = Submenu(edit, @"Find");
    NSMenuItem *showFind = ShortcutMenuItem(@"find", @"Find in Current Note…", @selector(showFind:), self);
    showFind.tag = NSTextFinderActionShowFindInterface;
    [find addItem:showFind];
    self.currentNoteFindMenuItem = ShortcutMenuItem(@"find-current-note", @"Find in Current Note…", @selector(performCurrentNoteFind:), self);
    self.currentNoteFindMenuItem.tag = NSTextFinderActionShowFindInterface;
    self.currentNoteFindMenuItem.hidden = !self.searchAcrossNotes;
    [find addItem:self.currentNoteFindMenuItem];
    NSMenuItem *nextFind = ShortcutMenuItem(@"find-next", @"Find Next", @selector(performCurrentNoteFind:), self);
    nextFind.tag = NSTextFinderActionNextMatch;
    [find addItem:nextFind];
    NSMenuItem *previousFind = ShortcutMenuItem(@"find-previous", @"Find Previous", @selector(performCurrentNoteFind:), self);
    previousFind.tag = NSTextFinderActionPreviousMatch;
    [find addItem:previousFind];

    NSMenu *format = Submenu(bar, @"Format");
    self.formatMenuItem = bar.itemArray.lastObject;
    NSMenuItem *bold = ShortcutMenuItem(@"bold", @"Bold", @selector(formatInline:), self);
    bold.tag = NPInlineBold;
    [format addItem:bold];
    NSMenuItem *italic = ShortcutMenuItem(@"italic", @"Italic", @selector(formatInline:), self);
    italic.tag = NPInlineItalic;
    [format addItem:italic];
    NSMenuItem *strikethrough = ShortcutMenuItem(@"strikethrough", @"Strikethrough", @selector(formatInline:), self);
    strikethrough.tag = NPInlineStrike;
    [format addItem:strikethrough];
    self.formatDivider = NSMenuItem.separatorItem;
    [format addItem:self.formatDivider];
    NSArray<NSString *> *blocks = @[@"Body", @"Heading 1", @"Heading 2", @"Heading 3", @"Heading 4", @"Heading 5", @"Heading 6", @"Bulleted List", @"Numbered List"];
    for (NSUInteger index = 0; index < blocks.count; index++) {
        NSMenuItem *item = MenuItem(blocks[index], @selector(formatBlock:), @"", 0, self);
        item.tag = index;
        [format addItem:item];
    }
    self.taskDivider = NSMenuItem.separatorItem;
    [format addItem:self.taskDivider];
    [format addItem:ShortcutMenuItem(@"toggle-checkbox", @"Toggle Checkbox", @selector(toggleTask:), self)];

    NSMenu *view = Submenu(bar, @"View");
    self.keepTabsVisibleItem = ShortcutMenuItem(@"keep-tabs-visible", @"Keep Tabs Visible", @selector(toggleTabReveal:), self);
    self.keepTabsVisibleItem.hidden = !self.autoHidesTabs;
    [view addItem:self.keepTabsVisibleItem];
    self.kanbanMenuItem = ShortcutMenuItem(@"kanban", @"Kanban Board", @selector(showKanban:), self);
    self.kanbanMenuItem.hidden = !self.kanbanEnabled;
    [view addItem:self.kanbanMenuItem];
    NSMenu *textSize = Submenu(view, @"Text Size");
    NSMenuItem *increase = ShortcutMenuItem(@"increase-text-size", @"Increase Text Size", @selector(changeTextSize:), self);
    increase.tag = 1;
    [textSize addItem:increase];
    NPShortcutMenuItem *increaseAlternate = ShortcutMenuItem(@"increase-text-size", @"Increase Text Size", @selector(changeTextSize:), self);
    increaseAlternate.alternateShortcut = YES;
    increaseAlternate.tag = 1;
    increaseAlternate.hidden = YES;
    increaseAlternate.allowsKeyEquivalentWhenHidden = YES;
    [textSize addItem:increaseAlternate];
    NSMenuItem *decrease = ShortcutMenuItem(@"decrease-text-size", @"Decrease Text Size", @selector(changeTextSize:), self);
    decrease.tag = -1;
    [textSize addItem:decrease];
    [textSize addItem:ShortcutMenuItem(@"actual-text-size", @"Actual Size", @selector(changeTextSize:), self)];

    NSMenu *window = Submenu(bar, @"Window");
    [window addItem:ShortcutMenuItem(@"minimize", @"Minimize", @selector(performMiniaturize:), nil)];
    [window addItem:MenuItem(@"Zoom", @selector(performZoom:), @"", 0, nil)];
    [window addItem:ShortcutMenuItem(@"always-on-top", @"Always on Top", @selector(toggleAlwaysOnTop:), self)];
    [window addItem:NSMenuItem.separatorItem];
    [window addItem:ShortcutMenuItem(@"next-tab", @"Select Next Tab", @selector(nextTab:), self)];
    [window addItem:ShortcutMenuItem(@"previous-tab", @"Select Previous Tab", @selector(previousTab:), self)];
    NSMenuItem *moveEarlier = ShortcutMenuItem(@"move-tab-earlier", @"Move Tab Earlier", @selector(moveTab:), self);
    moveEarlier.tag = -1;
    [window addItem:moveEarlier];
    NSMenuItem *moveLater = ShortcutMenuItem(@"move-tab-later", @"Move Tab Later", @selector(moveTab:), self);
    moveLater.tag = 1;
    [window addItem:moveLater];
    self.pinTabMenuItem = ShortcutMenuItem(@"pin-tab", @"Pin Tab", @selector(toggleNotePin:), self);
    self.pinTabMenuItem.hidden = !self.pinsTabs;
    [window addItem:self.pinTabMenuItem];
    NSApp.mainMenu = bar;
    NSApp.windowsMenu = window;
    [self shortcutsDidChange:nil];
    [self updateFormattingMenus];
}

- (void)showFeatureOverview {
    __weak NPApp *app = self;
    self.featureOverview = [[NPFeatureOverview alloc] initWithStartWriting:^{
        NPApp *current = app;
        [current selectNote:[current lastSelectedNote]];
    }];
    [self showUtilityView:self.featureOverview.view sender:nil];
    [self.window makeFirstResponder:self.featureOverview.startWritingButton];
}

- (void)dismissFeatureOverview {
    [self.featureOverview.view removeFromSuperview];
    self.featureOverview = nil;
}

- (void)showSettings:(id)sender {
    if (!self.window) return;
    if (!self.settingsController) {
        __weak NPApp *app = self;
        self.settingsController = [[NPSettingsViewController alloc]
            initWithDefaults:NSUserDefaults.standardUserDefaults
            settingsChanged:^{ [app applySettings]; }
            wordWrapChanged:^(BOOL wrap) { [app updateWordWrap:wrap]; }];
        if (self.updaterController) {
            [self.settingsController bindAutomaticUpdateChecksToUpdater:self.updaterController.updater];
        }
    }
    [self.settingsController refreshWithWordWrap:self.session.wrapsLines];
    if (!self.settingsTab) {
        self.settingsTab = [self makeTab];
        self.settingsTab.identifier = @"NotepadSettingsTab";
        self.settingsTab.selectButton.identifier = @"NotepadSettingsTabButton";
        self.settingsTab.closeButton.identifier = @"NotepadCloseSettingsTabButton";
    }
    [self showUtilityView:self.settingsController.view sender:sender];
    [self.settingsController focusSearch];
}

- (void)showUtilityView:(NSView *)view sender:(id)sender {
    [self dismissNoteSearch];
    if (!view.superview) {
        [self.window makeFirstResponder:nil];
        if (view != self.featureOverview.view) [self dismissFeatureOverview];
        if (self.visibleNote) [self.editors[self.visibleNote.identifier] removeFromSuperview];
        [self.settingsController.view removeFromSuperview];
        [self.kanbanView removeFromSuperview];
        self.visibleNote = nil;
        view.frame = self.editorHost.bounds;
        view.autoresizingMask = NSViewWidthSizable | NSViewHeightSizable;
        [self.editorHost addSubview:view];
        [self updateTextCount];
        [self refreshTabs];
    }
    [self.window makeKeyAndOrderFront:sender];
}

- (NSURL *)kanbanURL {
    return [self.sessionURL.URLByDeletingLastPathComponent URLByAppendingPathComponent:@"kanban.json" isDirectory:NO];
}

- (BOOL)updateKanban:(BOOL (^)(NPKanbanBoard *))change {
    NPKanbanBoard *candidate = [self.kanbanBoard copy];
    if (!self.kanbanEnabled || !candidate || !change(candidate)) return NO;
    NSError *error = nil;
    NPKanbanBoard *latestBoard = nil;
    if (![candidate writeToURL:[self kanbanURL] replacingBoard:self.kanbanBoard conflictingBoard:&latestBoard error:&error]) {
        if (latestBoard) {
            self.kanbanBoard = latestBoard;
            [self.kanbanView refreshWithBoard:latestBoard];
        }
        [self showError:error title:@"Couldn’t save the Kanban board."];
        return NO;
    }
    self.kanbanBoard = candidate;
    [self.kanbanView refreshWithBoard:candidate];
    return YES;
}

- (void)showKanban:(id)sender {
    if (!self.window || !self.kanbanEnabled) return;
    if (!self.kanbanView) {
        NSError *error = nil;
        self.kanbanBoard = [NPKanbanBoard loadFromURL:[self kanbanURL] error:&error];
        if (!self.kanbanBoard) {
            [self showError:error title:@"Couldn’t open the Kanban board."];
            return;
        }
        __weak NPApp *app = self;
        self.kanbanView = [[NPKanbanView alloc] initWithBoard:self.kanbanBoard update:^BOOL(BOOL (^change)(NPKanbanBoard *)) {
            return [app updateKanban:change];
        }];
        self.kanbanTab = [self makeTab];
        self.kanbanTab.identifier = @"NotepadKanbanTab";
        self.kanbanTab.selectButton.identifier = @"NotepadKanbanTabButton";
        self.kanbanTab.closeButton.identifier = @"NotepadCloseKanbanTabButton";
    }
    [self showUtilityView:self.kanbanView sender:sender];
}

- (void)readSettings {
    NSUserDefaults *defaults = NSUserDefaults.standardUserDefaults;
    self.theme = NPPreferredTheme(defaults);
    self.editorTransparency = NPEditorTransparency(defaults);
    self.editorTextSize = NPConstrainEditorTextSize([defaults doubleForKey:NPTextSizeDefaultsKey]);
    self.markdownEnabled = [defaults boolForKey:NPMarkdownDefaultsKey];
    self.checkboxesEnabled = [defaults boolForKey:NPCheckboxesDefaultsKey];
    self.sortsCompletedTasks = [defaults boolForKey:NPSortCompletedDefaultsKey];
    self.reordersChecklistItems = [defaults boolForKey:NPReorderChecklistItemsDefaultsKey];
    self.restoresTabs = [defaults boolForKey:NPRestoreTabsDefaultsKey];
    self.suggestsFilenames = [defaults boolForKey:NPSuggestFilenamesDefaultsKey];
    self.exportsNotes = [defaults boolForKey:NPExportNotesDefaultsKey];
    self.autoHidesTabs = [defaults boolForKey:NPAutoHideTabsDefaultsKey];
    self.staysOnTop = [defaults boolForKey:NPAlwaysOnTopDefaultsKey];
    self.showsTabsInSidebar = [defaults boolForKey:NPShowTabsInSidebarDefaultsKey];
    self.dragToReorderTabs = [defaults boolForKey:NPDragToReorderTabsDefaultsKey];
    self.pinsTabs = [defaults boolForKey:NPPinTabsDefaultsKey];
    self.duplicatesTabs = [defaults boolForKey:NPDuplicateTabsDefaultsKey];
    self.renamesTabs = [defaults boolForKey:NPRenameTabsDefaultsKey];
    self.searchAcrossNotes = [defaults boolForKey:NPSearchAcrossNotesDefaultsKey];
    self.spellCheckingEnabled = [defaults boolForKey:NPSpellCheckDefaultsKey];
    self.clickablePastedURLs = [defaults boolForKey:NPClickablePastedURLsDefaultsKey];
    self.showsLineNumbers = [defaults boolForKey:NPLineNumbersDefaultsKey];
    self.showsTextCount = [defaults boolForKey:NPTextCountDefaultsKey];
    self.insertsDateTime = [defaults boolForKey:NPInsertDateTimeDefaultsKey];
    self.kanbanEnabled = [defaults boolForKey:NPKanbanEnabledDefaultsKey];
}

- (void)updateFormattingMenus {
    self.markdownCopyItem.hidden = !self.markdownEnabled;
    self.pasteMarkdownItem.hidden = !self.markdownEnabled;
    self.formatMenuItem.hidden = !self.markdownEnabled && !self.checkboxesEnabled;
    self.formatDivider.hidden = !self.markdownEnabled;
    self.taskDivider.hidden = !self.markdownEnabled || !self.checkboxesEnabled;
    for (NSMenuItem *item in self.formatMenuItem.submenu.itemArray) {
        if (item.action == @selector(formatInline:) || item.action == @selector(formatBlock:)) {
            item.hidden = !self.markdownEnabled;
        } else if (item.action == @selector(toggleTask:)) {
            item.hidden = !self.checkboxesEnabled;
        }
    }
}

- (void)configureEditorFeatures:(NPLiveEditor *)editor {
    [editor configureMarkdownEnabled:self.markdownEnabled
                   checkboxesEnabled:self.checkboxesEnabled
                  sortCompletedTasks:self.sortsCompletedTasks];
    [editor configureChecklistReordering:self.reordersChecklistItems];
    [editor configureClickablePastedURLs:self.clickablePastedURLs];
    [editor configureSpellChecking:self.spellCheckingEnabled];
}

- (void)applySettings {
    BOOL wasReorderingEnabled = self.dragToReorderTabs;
    BOOL wasSidebar = self.showsTabsInSidebar;
    BOOL wasPinningEnabled = self.pinsTabs;
    BOOL wasDuplicationEnabled = self.duplicatesTabs;
    BOOL wasRenamingEnabled = self.renamesTabs;
    BOOL wasMarkdownEnabled = self.markdownEnabled;
    BOOL wereCheckboxesEnabled = self.checkboxesEnabled;
    [self readSettings];
    [self applyTheme];
    [self applyEditorTypography];
    for (NSScrollView *scroll in self.editors.allValues) {
        NPLiveEditor *editor = (NPLiveEditor *)scroll.documentView;
        [self configureEditorFeatures:editor];
        [self applyLineNumbersToEditor:scroll];
    }
    [self updateFormattingMenus];
    [self updateWindowLevel];
    self.kanbanMenuItem.hidden = !self.kanbanEnabled;
    self.currentNoteFindMenuItem.hidden = !self.searchAcrossNotes;
    self.exportNotesMenuItem.hidden = !self.exportsNotes;
    self.dateTimeMenuItem.hidden = !self.insertsDateTime;
    self.pinTabMenuItem.hidden = !self.pinsTabs;
    [self dismissNoteSearch];
    if (self.markdownEnabled != wasMarkdownEnabled || self.checkboxesEnabled != wereCheckboxesEnabled) {
        for (NPNote *note in self.session.notes) [self updateMarkdownRepresentationForNote:note];
    }
    if (!self.kanbanEnabled && self.kanbanTab) [self closeKanbanTab];
    else if (self.showsTabsInSidebar != wasSidebar || self.dragToReorderTabs != wasReorderingEnabled ||
             self.pinsTabs != wasPinningEnabled || self.duplicatesTabs != wasDuplicationEnabled ||
             self.renamesTabs != wasRenamingEnabled) [self refreshTabs];
    else [self updateTabLayout];
}

- (NSColor *)editorBackground {
    return NPAppearanceGray(1, 0.11);
}

- (NSColor *)toolbarBackground {
    BOOL fullscreen = (self.window.styleMask & NSWindowStyleMaskFullScreen) != 0;
    return self.showsTabsInSidebar && !fullscreen ? NPAppearanceGray(0.955, 0.075) : [self editorBackground];
}

- (void)applyEditorBackdrop {
    BOOL translucent = self.editorTransparency > 0;
    self.editorMatte.hidden = !translucent;
    BOOL tinted = translucent || self.showsTextCount;
    self.editorTint.hidden = !tinted;
    if (tinted) {
        [self.editorTint setColor:[self editorBackground] opacity:1 - self.editorTransparency];
    }
    NSColor *ground = [self toolbarBackground];
    self.window.opaque = !translucent;
    self.window.backgroundColor = translucent ? NSColor.clearColor : ground;
    [self.chromeBacking setColor:ground opacity:1];
    [self.tabOverlayBacking setColor:ground opacity:1];
}

- (void)applyEditorBackgroundToScrollView:(NSScrollView *)scroll {
    BOOL translucent = self.editorTransparency > 0;
    NSColor *background = [self editorBackground];
    NPLiveEditor *editor = (NPLiveEditor *)scroll.documentView;
    scroll.backgroundColor = translucent ? NSColor.clearColor : background;
    scroll.drawsBackground = !translucent;
    editor.backgroundColor = background;
    editor.drawsBackground = !translucent;
    scroll.verticalRulerView.needsDisplay = YES;
}

- (void)applyTheme {
    NSAppearanceName appearance = nil;
    if (self.theme == NPThemeLight) appearance = NSAppearanceNameAqua;
    if (self.theme == NPThemeDark) appearance = NSAppearanceNameDarkAqua;
    NSApp.appearance = appearance ? [NSAppearance appearanceNamed:appearance] : nil;

    [self applyEditorBackdrop];
    for (NSScrollView *scroll in self.editors.allValues) {
        [self applyEditorBackgroundToScrollView:scroll];
    }
    [self updateCardOutline];
}

- (void)fontSetChanged:(NSNotification *)notification {
    dispatch_async(dispatch_get_main_queue(), ^{
        [self applyEditorTypography];
        [self.settingsController refreshWithWordWrap:self.session.wrapsLines];
    });
}

- (void)applyEditorTypography {
    NSString *fontName = NPPreferredEditorFontName(NSUserDefaults.standardUserDefaults);
    for (NSScrollView *scroll in self.editors.allValues) {
        [(NPLiveEditor *)scroll.documentView configureTextSize:self.editorTextSize fontName:fontName];
        if (self.showsLineNumbers) [(NPLineNumberView *)scroll.verticalRulerView refresh];
    }
}

- (void)changeTextSize:(NSMenuItem *)sender {
    CGFloat size = sender.tag ? self.editorTextSize + sender.tag : NPDefaultEditorTextSize();
    self.editorTextSize = NPConstrainEditorTextSize(size);
    [NSUserDefaults.standardUserDefaults setDouble:self.editorTextSize forKey:NPTextSizeDefaultsKey];
    [self applyEditorTypography];
    [self.settingsController refreshWithWordWrap:self.session.wrapsLines];
}

- (void)makeWindow {
    NSWindowStyleMask titledStyle = NSWindowStyleMaskTitled | NSWindowStyleMaskClosable |
        NSWindowStyleMaskMiniaturizable | NSWindowStyleMaskResizable;
    NSRect initialContent = NSMakeRect(0, 0, 760, 530);
    NSRect initialFrame = [NSWindow frameRectForContentRect:initialContent styleMask:titledStyle];
    self.window = [[NPWindow alloc] initWithContentRect:initialContent
                                             styleMask:titledStyle | NSWindowStyleMaskFullSizeContentView
                                               backing:NSBackingStoreBuffered defer:NO];
    self.window.acceptsMouseMovedEvents = YES;
    [self.window setFrame:initialFrame display:NO];
    self.window.title = @"Notepad";
    self.window.titleVisibility = NSWindowTitleHidden;
    self.window.titlebarAppearsTransparent = YES;
    self.window.movableByWindowBackground = NO;
    self.window.titlebarSeparatorStyle = NSTitlebarSeparatorStyleNone;
    self.window.tabbingMode = NSWindowTabbingModeDisallowed;
    self.window.releasedWhenClosed = NO;
    self.window.delegate = self;
    NSRect minimumContent = NSMakeRect(0, 0, 330, 240);
    self.window.minSize = [NSWindow frameRectForContentRect:minimumContent styleMask:titledStyle].size;
    [self.window center];
    [self.window setFrameAutosaveName:@"Notepad Window"];
    // A floating window otherwise loses full screen and its place in Mission Control.
    self.window.collectionBehavior = NSWindowCollectionBehaviorManaged | NSWindowCollectionBehaviorParticipatesInCycle |
        NSWindowCollectionBehaviorFullScreenPrimary;
    [NSNotificationCenter.defaultCenter addObserver:self selector:@selector(updateWindowLevel)
                                               name:NSWindowDidBecomeKeyNotification object:nil];
    [self updateWindowLevel];

    NSView *root = self.window.contentView;
    self.chromeBacking = [[NPBackgroundFillView alloc] initWithFrame:root.bounds];
    self.chromeBacking.autoresizingMask = NSViewWidthSizable | NSViewHeightSizable;
    self.chromeBacking.accessibilityElement = NO;
    [root addSubview:self.chromeBacking];

    NSButton *add = IconButton(@"plus", @"New Tab", self, @selector(newTab:));
    self.addTabButton = add;
    ApplyShortcutToolTip(add, @"New Tab", @"new-tab");
    NPTabStrip *strip = [[NPTabStrip alloc] initWithNewTabButton:add];
    strip.searchButton.target = self;
    strip.searchButton.action = @selector(focusNoteSearch:);
    ApplyShortcutToolTip(strip.searchButton, @"Search across notes", @"find");
    __weak NPApp *app = self;
    strip.selectTab = ^(NSView *view) {
        [app tabClicked:((NPTab *)view).selectButton];
    };
    strip.filePathForTab = ^NSString *(NSView *view) {
        return [app noteForTabButton:((NPTab *)view).selectButton].filePath;
    };
    strip.reorderTab = ^BOOL(NSView *tab, NSUInteger insertionIndex) {
        return [app moveNoteTab:(NPTab *)tab toInsertionIndex:insertionIndex];
    };
    strip.tabDragAppearance = ^(NSView *tab, BOOL carried, BOOL rowCarrying) {
        [(NPTab *)tab setCarried:carried rowCarrying:rowCarrying];
    };
    strip.tabHoverAppearance = ^(NSView *tab, BOOL hovered) {
        [(NPTab *)tab setHovered:hovered];
    };
    strip.tabDocument.accessibilityElement = YES;
    strip.tabDocument.accessibilityRole = NSAccessibilityTabGroupRole;
    strip.tabDocument.accessibilityLabel = @"Tabs";
    strip.translatesAutoresizingMaskIntoConstraints = NO;
    strip.wantsLayer = YES;
    self.tabStrip = strip;
    self.tabOverlayBacking = [[NPBackgroundFillView alloc] initWithFrame:strip.bounds];
    self.tabOverlayBacking.autoresizingMask = NSViewWidthSizable | NSViewHeightSizable;
    self.tabOverlayBacking.accessibilityElement = NO;
    [strip addSubview:self.tabOverlayBacking positioned:NSWindowBelow relativeTo:nil];

    self.editorHost = [[NSView alloc] initWithFrame:NSZeroRect];
    self.editorHost.translatesAutoresizingMaskIntoConstraints = NO;
    self.editorHost.wantsLayer = YES;
    self.editorHost.layer.cornerCurve = kCACornerCurveContinuous;
    self.editorHost.layer.masksToBounds = YES;
    self.chromeBacking.avoidingView = self.editorHost;
    self.editorHost.postsFrameChangedNotifications = YES;
    [NSNotificationCenter.defaultCenter addObserver:self selector:@selector(editorFrameChanged:)
                                               name:NSViewFrameDidChangeNotification object:self.editorHost];

    self.editorMatte = [[NSVisualEffectView alloc] initWithFrame:self.editorHost.bounds];
    self.editorMatte.blendingMode = NSVisualEffectBlendingModeBehindWindow;
    self.editorMatte.material = NSVisualEffectMaterialUnderWindowBackground;
    self.editorMatte.state = NSVisualEffectStateActive;
    self.editorTint = [[NPBackgroundFillView alloc] initWithFrame:self.editorHost.bounds];
    for (NSView *surface in @[self.editorMatte, self.editorTint]) {
        surface.autoresizingMask = NSViewWidthSizable | NSViewHeightSizable;
        surface.accessibilityElement = NO;
        [self.editorHost addSubview:surface];
    }
    [self applyEditorBackdrop];
    [root addSubview:self.editorHost];
    NPWindowDragBand *dragBand = [[NPWindowDragBand alloc] initWithFrame:NSZeroRect];
    dragBand.hidden = YES;
    dragBand.accessibilityElement = NO;
    dragBand.translatesAutoresizingMaskIntoConstraints = NO;
    [root addSubview:dragBand];
    self.windowDragBand = dragBand;
    [NSLayoutConstraint activateConstraints:@[
        [dragBand.leadingAnchor constraintEqualToAnchor:root.leadingAnchor],
        [dragBand.trailingAnchor constraintEqualToAnchor:root.trailingAnchor],
        [dragBand.topAnchor constraintEqualToAnchor:root.topAnchor],
        [dragBand.heightAnchor constraintEqualToConstant:12],
    ]];
    [root addSubview:strip];

    NPSearchSidebarGrip *grip = [[NPSearchSidebarGrip alloc] initWithFrame:NSZeroRect];
    grip.translatesAutoresizingMaskIntoConstraints = NO;
    grip.wantsLayer = YES;
    grip.hidden = YES;
    grip.onResize = ^(CGFloat width, BOOL commit) {
        [app resizeSidebarToWidth:width commit:commit];
    };
    grip.onReset = ^{
        NPApp *current = app;
        if (!current) return;
        current.preferredSidebarWidth = NPSidebarWidth;
        [NSUserDefaults.standardUserDefaults setDouble:NPSidebarWidth forKey:NPSidebarWidthDefaultsKey];
        if (current.sidebarInsetTimer) [current updateEditorTabInsetsAnimated:NO];
        [current layoutSidebarAtWidth:NPSidebarWidth];
        [current updateEditorSidebarInset];
    };
    self.sidebarGrip = grip;
    [root addSubview:grip];

    self.saveWarning = [NSTextField labelWithString:@"Couldn’t save drafts."];
    self.saveWarning.font = [NSFont systemFontOfSize:11];
    self.saveWarning.textColor = NSColor.systemRedColor;
    self.saveWarning.hidden = YES;
    self.saveWarning.translatesAutoresizingMaskIntoConstraints = NO;
    [root addSubview:self.saveWarning];

    self.textCountLabel = [NSTextField labelWithString:@""];
    self.textCountLabel.font = [NSFont monospacedDigitSystemFontOfSize:11 weight:NSFontWeightRegular];
    self.textCountLabel.textColor = NSColor.secondaryLabelColor;
    self.textCountLabel.lineBreakMode = NSLineBreakByTruncatingTail;
    self.textCountLabel.hidden = YES;
    self.textCountLabel.translatesAutoresizingMaskIntoConstraints = NO;
    [self.textCountLabel setContentCompressionResistancePriority:NSLayoutPriorityDefaultLow
                                                  forOrientation:NSLayoutConstraintOrientationHorizontal];
    [self.editorHost addSubview:self.textCountLabel];
    self.textCountAfterWarning = [self.textCountLabel.leadingAnchor
        constraintGreaterThanOrEqualToAnchor:self.saveWarning.trailingAnchor constant:12];

    self.editorTop = [self.editorHost.topAnchor constraintEqualToAnchor:root.topAnchor];
    self.editorBelowTabs = [self.editorHost.topAnchor constraintEqualToAnchor:strip.bottomAnchor];
    self.editorLeading = [self.editorHost.leadingAnchor constraintEqualToAnchor:root.leadingAnchor];
    self.editorBottom = [self.editorHost.bottomAnchor constraintEqualToAnchor:root.bottomAnchor];
    self.editorTrailing = [self.editorHost.trailingAnchor constraintEqualToAnchor:root.trailingAnchor];
    self.topTabLayout = @[
        [strip.topAnchor constraintEqualToAnchor:root.topAnchor],
        [strip.trailingAnchor constraintEqualToAnchor:root.trailingAnchor],
        [strip.heightAnchor constraintEqualToConstant:NPChromeHeight],
    ];

    CGFloat savedWidth = [NSUserDefaults.standardUserDefaults doubleForKey:NPSidebarWidthDefaultsKey];
    self.preferredSidebarWidth = isfinite(savedWidth) && savedWidth > 0 ?
        MIN(NPSidebarMaxWidth, MAX(NPSidebarMinWidth, savedWidth)) : NPSidebarWidth;
    self.sidebarWidth = [strip.widthAnchor constraintEqualToConstant:self.preferredSidebarWidth];
    // Keep the saved width ahead of a page's preferred content width, but
    // let the window and the editor's minimum width constrain it.
    self.sidebarWidth.priority = NSLayoutPriorityWindowSizeStayPut - 0.5;
    self.sidebarWidthLimit = [strip.widthAnchor constraintLessThanOrEqualToAnchor:root.widthAnchor
                                                                      constant:-NPSidebarMinEditorWidth];
    self.sidebarGripCenter = [grip.centerXAnchor constraintEqualToAnchor:strip.trailingAnchor constant:-6.0];
    self.sidebarTabLayout = @[
        self.sidebarWidth,
        self.sidebarWidthLimit,
        [strip.widthAnchor constraintLessThanOrEqualToConstant:NPSidebarMaxWidth],
        [grip.widthAnchor constraintEqualToConstant:12],
        [grip.topAnchor constraintEqualToAnchor:root.topAnchor],
        [grip.bottomAnchor constraintEqualToAnchor:root.bottomAnchor],
        self.sidebarGripCenter,
        [strip.bottomAnchor constraintEqualToAnchor:root.bottomAnchor],
        [strip.topAnchor constraintEqualToAnchor:root.topAnchor],
    ];

    [NSLayoutConstraint activateConstraints:@[
        [strip.leadingAnchor constraintEqualToAnchor:root.leadingAnchor],
        self.editorLeading,
        self.editorTrailing,
        self.editorBottom,
        [self.saveWarning.leadingAnchor constraintEqualToAnchor:self.editorHost.leadingAnchor constant:18],
        [self.saveWarning.bottomAnchor constraintEqualToAnchor:self.editorHost.bottomAnchor constant:-8],
        [self.textCountLabel.leadingAnchor constraintGreaterThanOrEqualToAnchor:self.editorHost.leadingAnchor constant:18],
        [self.textCountLabel.trailingAnchor constraintEqualToAnchor:self.editorHost.trailingAnchor constant:-18],
        [self.textCountLabel.bottomAnchor constraintEqualToAnchor:self.editorHost.bottomAnchor constant:-8],
    ]];
    [NSLayoutConstraint activateConstraints:self.topTabLayout];
    [self updateTabLayout];

    NSButton *close = [self.window standardWindowButton:NSWindowCloseButton];
    NSButton *minimize = [self.window standardWindowButton:NSWindowMiniaturizeButton];
    CGFloat spacing = NSMidX(minimize.frame) - NSMidX(close.frame);
    self.trafficLightSpacing = spacing >= 16 && spacing <= 32 ? spacing : 20;
    NSButton *zoom = [self.window standardWindowButton:NSWindowZoomButton];
    NSView *bar = close.superview;
    NSView *container = bar.superview;
    if (!close || !minimize || !zoom || !container) return;
    for (NSView *view in @[close, minimize, zoom, bar, container]) {
        view.postsFrameChangedNotifications = YES;
        [NSNotificationCenter.defaultCenter addObserver:self selector:@selector(trafficLightFrameChanged:)
                                                   name:NSViewFrameDidChangeNotification object:view];
    }
}

- (void)editorFrameChanged:(NSNotification *)notification {
    self.chromeBacking.needsDisplay = YES;
    if (self.tabStrip.animatesPeek && !self.sidebarInsetTimer) {
        [self setTabNavigationVisible:self.tabNavigationTargetVisible];
    }
}

- (void)trafficLightFrameChanged:(NSNotification *)notification {
    // AppKit relays out the native title bar during each resize step. Restore
    // the controls before that step is drawn, even in the mouse-tracking loop.
    if (self.window.inLiveResize) [self positionTrafficLights];
    else [self scheduleTrafficLightLayout];
}

- (void)scheduleTrafficLightLayout {
    if (self.placingTrafficLights || self.trafficLightLayoutQueued) return;
    self.trafficLightLayoutQueued = YES;
    dispatch_async(dispatch_get_main_queue(), ^{
        self.trafficLightLayoutQueued = NO;
        [self positionTrafficLights];
    });
}

- (void)positionTrafficLights {
    if (self.placingTrafficLights) return;
    [self updateFoldedWindowControls];
    if (self.window.styleMask & NSWindowStyleMaskFullScreen) return;
    NSButton *close = [self.window standardWindowButton:NSWindowCloseButton];
    NSButton *minimize = [self.window standardWindowButton:NSWindowMiniaturizeButton];
    NSButton *zoom = [self.window standardWindowButton:NSWindowZoomButton];
    NSView *bar = close.superview;
    NSView *container = bar.superview;
    if (!close || !minimize || !zoom || !container) return;

    self.placingTrafficLights = YES;
    [CATransaction begin];
    [CATransaction setDisableActions:YES];
    NSRect band = container.frame;
    band.size.height = NPChromeHeight;
    band.origin.y = NSMaxY(container.superview.bounds) - NPChromeHeight;
    if (!NSEqualRects(band, container.frame)) container.frame = band;
    NSUInteger index = 0;
    for (NSButton *button in @[close, minimize, zoom]) {
        CGFloat x = 26 + index++ * self.trafficLightSpacing - NSWidth(button.frame) / 2;
        CGFloat y = NSMidY(bar.bounds) - NSHeight(button.frame) / 2;
        NSPoint origin = NSMakePoint(x, y);
        if (!NSEqualPoints(button.frame.origin, origin)) [button setFrameOrigin:origin];
    }
    [CATransaction commit];
    self.placingTrafficLights = NO;
}

- (void)updateCardOutline {
    CGFloat scale = MAX(self.window.backingScaleFactor, 1);
    NSColor *edge = [NPAppearanceGray(0.09, 0.93) colorWithAlphaComponent:0.08];
    [self.editorHost.effectiveAppearance performAsCurrentDrawingAppearance:^{
        self.editorHost.layer.borderColor = edge.CGColor;
    }];
    self.editorHost.layer.borderWidth = self.editorHost.layer.cornerRadius > 0 ? 1 / scale : 0;
}

- (void)updateTabLayout {
    BOOL sidebar = self.showsTabsInSidebar;
    BOOL fullscreen = (self.window.styleMask & NSWindowStyleMaskFullScreen) != 0;
    BOOL changedPlacement = self.tabStrip.showsTabsInSidebar != sidebar;
    BOOL changedAutoHide = self.autoHidesTabs != (self.tabRevealTrackingArea != nil);
    BOOL animateSidebar = sidebar && (changedPlacement || changedAutoHide) && [self canAnimateTabNavigation];
    if (self.tabStrip.animatesPeek && !animateSidebar) {
        [self setTabNavigationVisible:self.tabNavigationTargetVisible];
    }
    if (changedPlacement) {
        if (!sidebar) [self.sidebarGrip cancelResize];
        [self cancelTabRevealTimer];
        self.keepsTabsVisible = NO;
        self.keepTabsVisibleItem.state = NSControlStateValueOff;
        [NSLayoutConstraint deactivateConstraints:sidebar ? self.topTabLayout : self.sidebarTabLayout];
        self.tabStrip.showsTabsInSidebar = sidebar;
        [NSLayoutConstraint activateConstraints:sidebar ? self.sidebarTabLayout : self.topTabLayout];
        if (self.autoHidesTabs || animateSidebar) [self setTabNavigationVisible:NO];
    }
    self.tabStrip.showsNoteSearch = self.searchAcrossNotes;
    self.tabStrip.leadingReservedWidth = fullscreen ? 12 : 100;
    self.tabStrip.trailingReservedWidth = self.updateButton ? NPUpdateButtonWidth + 4 : 0;
    if (fullscreen && sidebar) [self placeUpdateButtonInFullscreenSidebarTitlebar];
    else [self placeUpdateButtonInWindowChrome];

    BOOL newlyFolding = self.autoHidesTabs && !self.tabRevealTrackingArea;
    [self updateEditorTabInsetsAnimated:animateSidebar];
    if (animateSidebar) {
        [self animateTabPeek:!self.autoHidesTabs || self.keepsTabsVisible];
    } else if (!self.autoHidesTabs || self.keepsTabsVisible) {
        [self setTabNavigationVisible:YES];
    } else if (newlyFolding) {
        [self setTabNavigationVisible:NO];
    }
    [self configureTabRevealTracking];
    if (self.autoHidesTabs && !self.keepsTabsVisible) {
        [self.window.contentView layoutSubtreeIfNeeded];
        [self updateTabRevealAtPoint:self.window.mouseLocationOutsideOfEventStream];
    }
    [self scheduleTrafficLightLayout];
}

- (BOOL)editorUsesSidebarInset {
    return self.showsTabsInSidebar && (!self.autoHidesTabs || self.keepsTabsVisible);
}

- (void)updateEditorSidebarInset {
    self.editorLeading.constant = [self editorUsesSidebarInset] ? self.sidebarWidth.constant : 0;
}

- (void)applyEditorInsetsWithLeading:(CGFloat)leading edge:(CGFloat)edge radius:(CGFloat)radius {
    self.editorLeading.constant = leading;
    self.editorTop.constant = edge;
    self.editorTrailing.constant = -edge;
    self.editorBottom.constant = -edge;
    self.editorHost.layer.cornerRadius = radius;
    [self updateCardOutline];
}

- (void)updateEditorTabInsetsAnimated:(BOOL)animated {
    [self.sidebarInsetTimer invalidate];
    self.sidebarInsetTimer = nil;
    BOOL sidebar = self.showsTabsInSidebar;
    BOOL fullscreen = (self.window.styleMask & NSWindowStyleMaskFullScreen) != 0;
    BOOL folded = self.autoHidesTabs && !self.keepsTabsVisible;
    BOOL insetSidebar = [self editorUsesSidebarInset];
    BOOL card = insetSidebar && !fullscreen;

    // The moving sidebar needs an opaque surface until the editor reaches its inset.
    self.tabOverlayBacking.hidden = !folded && !animated;
    NSLayoutConstraint *top = (sidebar || folded) ? self.editorTop : self.editorBelowTabs;
    if (!top.active) {
        [NSLayoutConstraint deactivateConstraints:@[self.editorTop, self.editorBelowTabs]];
        top.active = YES;
    }
    self.sidebarGrip.cardStyle = card;
    self.sidebarGripCenter.constant = card ? -6 : 2;
    self.sidebarWidthLimit.constant = -NPSidebarMinEditorWidth - (card ? NPCardGap : 0);
    if (sidebar) [self layoutSidebarAtWidth:self.preferredSidebarWidth];
    [self applyEditorBackdrop];

    CGFloat leading = insetSidebar ? self.sidebarWidth.constant : 0;
    CGFloat edge = card ? NPCardGap : 0;
    CGFloat radius = card ? NPCardRadius : 0;
    CGFloat fromLeading = self.editorLeading.constant;
    CGFloat fromEdge = self.editorTop.constant;
    CGFloat fromRadius = self.editorHost.layer.cornerRadius;
    if (!animated || (fromLeading == leading && fromEdge == edge && fromRadius == radius)) {
        [self applyEditorInsetsWithLeading:leading edge:edge radius:radius];
        self.tabOverlayBacking.hidden = !folded;
        return;
    }

    // Move the editor's real bounds so text and Settings reflow with the sidebar.
    // Starting from the current constraints also lets the shortcut reverse mid-slide.
    NSTimeInterval start = CACurrentMediaTime();
    NSTimeInterval duration = insetSidebar ? NPSidebarRevealDuration : NPSidebarHideDuration;
    __weak NPApp *app = self;
    self.sidebarInsetTimer = [NSTimer timerWithTimeInterval:1.0 / 60 repeats:YES block:^(NSTimer *timer) {
        NPApp *current = app;
        if (!current) {
            [timer invalidate];
            return;
        }
        CGFloat progress = MIN(1, (CACurrentMediaTime() - start) / duration);
        CGFloat eased = progress * progress * (3 - 2 * progress);
        [current applyEditorInsetsWithLeading:fromLeading + (leading - fromLeading) * eased
                                         edge:fromEdge + (edge - fromEdge) * eased
                                       radius:fromRadius + (radius - fromRadius) * eased];
        [current.window.contentView layoutSubtreeIfNeeded];
        if (progress >= 1) {
            [timer invalidate];
            current.sidebarInsetTimer = nil;
            current.tabOverlayBacking.hidden = !folded;
        }
    }];
    [NSRunLoop.mainRunLoop addTimer:self.sidebarInsetTimer forMode:NSRunLoopCommonModes];
}

- (void)updateFoldedWindowControls {
    BOOL fullscreen = (self.window.styleMask & NSWindowStyleMaskFullScreen) != 0;
    BOOL foldedOrMoving = self.tabStrip.hidden || self.tabStrip.animatesPeek;
    BOOL hidesAutoHideChrome = self.autoHidesTabs && foldedOrMoving;
    BOOL hideControls = hidesAutoHideChrome && !fullscreen;
    NSView *bar = hideControls ? [self.window standardWindowButton:NSWindowCloseButton].superview : nil;
    if (self.hiddenTrafficLightBar != bar) {
        self.hiddenTrafficLightBar.hidden = NO;
        self.hiddenTrafficLightBar = bar;
    }
    bar.hidden = YES;
    self.updateButton.hidden = hidesAutoHideChrome && !(fullscreen && self.showsTabsInSidebar);
    self.windowDragBand.hidden = !self.autoHidesTabs || fullscreen ||
                                 (!self.showsTabsInSidebar && !self.tabStrip.hidden);
}

- (void)setTabNavigationVisible:(BOOL)visible {
    self.tabNavigationTargetVisible = visible;
    self.tabPeekAnimationGeneration++;
    self.tabStrip.hidden = !visible;
    self.sidebarGrip.hidden = !visible || !self.showsTabsInSidebar;
    for (NSView *view in @[self.tabStrip, self.sidebarGrip]) {
        [view.layer removeAnimationForKey:NPTabPeekAnimationKey];
    }
    // Restore the grip's hit region before refreshing the tab cursor under a stationary pointer.
    self.sidebarGrip.animatesPeek = NO;
    self.tabStrip.animatesPeek = NO;
    [self updateFoldedWindowControls];
}

- (BOOL)canAnimateTabNavigation {
    return self.window.isVisible && !self.window.inLiveResize &&
           !NSWorkspace.sharedWorkspace.accessibilityDisplayShouldReduceMotion;
}

- (void)animateTabPeek:(BOOL)visible {
    if (![self canAnimateTabNavigation] ||
        (!self.tabStrip.animatesPeek && self.tabStrip.hidden == !visible)) {
        [self setTabNavigationVisible:visible];
        return;
    }

    [self.window.contentView layoutSubtreeIfNeeded];
    BOOL sidebar = self.showsTabsInSidebar;
    NSRect stripFrame = self.tabStrip.frame;
    CGFloat offset = sidebar ? NSMinX(stripFrame) - NSMaxX(self.sidebarGrip.frame) : NSHeight(stripFrame);
    // The strip and grip move together while their AppKit layout stays in place.
    NSString *keyPath = sidebar ? @"transform.translation.x" : @"transform.translation.y";
    NSArray<NSView *> *views = sidebar ? @[self.tabStrip, self.sidebarGrip] : @[self.tabStrip];
    self.tabNavigationTargetVisible = visible;
    NSUInteger generation = ++self.tabPeekAnimationGeneration;
    self.tabStrip.animatesPeek = YES;
    self.sidebarGrip.animatesPeek = sidebar;

    __weak NPApp *app = self;
    [CATransaction begin];
    [CATransaction setDisableActions:YES];
    [CATransaction setCompletionBlock:^{
        NPApp *current = app;
        if (current && current.tabPeekAnimationGeneration == generation) {
            [current setTabNavigationVisible:visible];
        }
    }];
    for (NSView *view in views) {
        CALayer *layer = view.layer;
        CALayer *presentation = layer.presentationLayer;
        CATransform3D transform = presentation ? presentation.transform : layer.transform;
        CGFloat start = view.hidden ? offset : (sidebar ? transform.m41 : transform.m42);
        view.hidden = NO;

        CABasicAnimation *slide = [CABasicAnimation animationWithKeyPath:keyPath];
        slide.fromValue = @(start);
        slide.toValue = @(visible ? 0 : offset);
        if (sidebar) {
            slide.duration = visible ? NPSidebarRevealDuration : NPSidebarHideDuration;
            // Match the smoothstep used to move the editor alongside the sidebar.
            slide.timingFunction = [CAMediaTimingFunction functionWithControlPoints:1.0 / 3 :0 :2.0 / 3 :1];
        } else {
            slide.duration = visible ? 0.19 : 0.16;
            slide.timingFunction = [CAMediaTimingFunction functionWithName:
                visible ? kCAMediaTimingFunctionEaseOut : kCAMediaTimingFunctionEaseInEaseOut];
        }
        // Hold the moving layer at the edge until the completion hides its AppKit view.
        slide.fillMode = kCAFillModeForwards;
        slide.removedOnCompletion = NO;
        [layer addAnimation:slide forKey:NPTabPeekAnimationKey];
    }
    [CATransaction commit];
    [self updateFoldedWindowControls];
}

- (BOOL)tabNavigationHasFocus {
    NSResponder *responder = self.window.firstResponder;
    return [responder isKindOfClass:NSView.class] && [(NSView *)responder isDescendantOf:self.tabStrip];
}

- (void)configureTabRevealTracking {
    NSView *root = self.window.contentView;
    self.keepTabsVisibleItem.hidden = !self.autoHidesTabs;
    if (!self.autoHidesTabs) {
        [self cancelTabRevealTimer];
        if (!self.tabRevealTrackingArea) return;
        [root removeTrackingArea:self.tabRevealTrackingArea];
        self.tabRevealTrackingArea = nil;
        [NSEvent removeMonitor:self.tabRevealEventMonitor];
        self.tabRevealEventMonitor = nil;
        self.keepsTabsVisible = NO;
        self.keepTabsVisibleItem.state = NSControlStateValueOff;
        return;
    }
    if (self.tabRevealTrackingArea) return;

    self.tabRevealTrackingArea = [[NSTrackingArea alloc] initWithRect:NSZeroRect
        options:NSTrackingInVisibleRect | NSTrackingActiveInKeyWindow | NSTrackingMouseEnteredAndExited |
                NSTrackingMouseMoved | NSTrackingEnabledDuringMouseDrag
        owner:self userInfo:nil];
    [root addTrackingArea:self.tabRevealTrackingArea];
    // Recheck when the pointer is released after dragging, or key focus leaves the strip.
    __weak NPApp *app = self;
    self.tabRevealEventMonitor = [NSEvent addLocalMonitorForEventsMatchingMask:
        NSEventMaskLeftMouseUp | NSEventMaskRightMouseUp | NSEventMaskOtherMouseUp | NSEventMaskKeyUp
        handler:^NSEvent *(NSEvent *event) {
            NPApp *current = app;
            if (current && event.window == current.window) {
                dispatch_async(dispatch_get_main_queue(), ^{
                    [current updateTabRevealAtPoint:current.window.mouseLocationOutsideOfEventStream];
                });
            }
            return event;
        }];
}

- (void)cancelTabRevealTimer {
    [self.tabRevealTimer invalidate];
    self.tabRevealTimer = nil;
}

- (void)scheduleTabPeek:(BOOL)visible {
    if (self.tabNavigationTargetVisible == visible) {
        [self cancelTabRevealTimer];
        return;
    }
    if (self.tabRevealTimer && self.tabRevealTargetVisible == visible) return;
    [self cancelTabRevealTimer];
    self.tabRevealTargetVisible = visible;
    // Dwell at the edge and allow a brief return to the strip before folding.
    __weak NPApp *app = self;
    self.tabRevealTimer = [NSTimer scheduledTimerWithTimeInterval:visible ? 0.050 : 0.065 repeats:NO
        block:^(NSTimer *timer) {
            NPApp *current = app;
            current.tabRevealTimer = nil;
            if (current.autoHidesTabs && !current.keepsTabsVisible && current.window.isKeyWindow &&
                !NSEvent.pressedMouseButtons && (visible || ![current tabNavigationHasFocus])) {
                [current animateTabPeek:visible];
            }
        }];
}

- (BOOL)sidebarMeetsScreenEdgeAtWindowPoint:(NSPoint)windowPoint {
    NSScreen *screen = self.window.screen;
    if (!screen || fabs(NSMinX(self.window.frame) - NSMinX(screen.frame)) > 1) return NO;
    NSPoint across = [self.window convertPointToScreen:windowPoint];
    across.x = NSMinX(screen.frame) - 1;
    for (NSScreen *display in NSScreen.screens) {
        if (display != screen && NSPointInRect(across, display.frame)) return NO;
    }
    return YES;
}

- (void)updateTabRevealAtPoint:(NSPoint)windowPoint {
    if (!self.autoHidesTabs || self.keepsTabsVisible) return;
    if (!self.window.isKeyWindow) {
        [self cancelTabRevealTimer];
        [self setTabNavigationVisible:NO];
        return;
    }
    if (NSEvent.pressedMouseButtons) {
        [self cancelTabRevealTimer];
        return;
    }
    NSView *root = self.window.contentView;
    NSPoint point = [root convertPoint:windowPoint fromView:nil];
    NSRect reveal = self.tabStrip.frame;
    BOOL sidebar = self.showsTabsInSidebar;
    if (sidebar) reveal = NSUnionRect(reveal, self.sidebarGrip.frame);
    BOOL fullscreen = (self.window.styleMask & NSWindowStyleMaskFullScreen) != 0;
    BOOL atScreenEdge = sidebar && !self.tabNavigationTargetVisible && [self sidebarMeetsScreenEdgeAtWindowPoint:windowPoint];
    BOOL pointerReveals = NPTabRevealContainsPoint(point, root.bounds, reveal, sidebar,
                                                  self.tabNavigationTargetVisible, fullscreen, atScreenEdge);
    [self scheduleTabPeek:pointerReveals || [self tabNavigationHasFocus]];
}

- (void)mouseEntered:(NSEvent *)event { [self updateTabRevealAtPoint:event.locationInWindow]; }
- (void)mouseMoved:(NSEvent *)event { [self updateTabRevealAtPoint:event.locationInWindow]; }
- (void)mouseExited:(NSEvent *)event {
    if (!self.autoHidesTabs || self.keepsTabsVisible) return;
    if (NSEvent.pressedMouseButtons) [self cancelTabRevealTimer];
    else [self scheduleTabPeek:[self tabNavigationHasFocus]];
}

- (void)toggleTabReveal:(id)sender {
    if (!self.autoHidesTabs) return;
    [self cancelTabRevealTimer];
    self.keepsTabsVisible = !self.keepsTabsVisible;
    self.keepTabsVisibleItem.state = self.keepsTabsVisible ? NSControlStateValueOn : NSControlStateValueOff;
    if (!self.keepsTabsVisible && [self tabNavigationHasFocus]) {
        NSView *editor = self.visibleNote ? self.editors[self.visibleNote.identifier].documentView : nil;
        [self.window makeFirstResponder:editor];
    }
    BOOL animateSidebar = self.showsTabsInSidebar && [self canAnimateTabNavigation];
    [self updateEditorTabInsetsAnimated:animateSidebar];
    if (animateSidebar) [self animateTabPeek:self.keepsTabsVisible];
    else [self setTabNavigationVisible:self.keepsTabsVisible];
    [self.window.contentView layoutSubtreeIfNeeded];
}

- (void)windowDidBecomeKey:(NSNotification *)notification {
    [self updateTabRevealAtPoint:self.window.mouseLocationOutsideOfEventStream];
    [self scheduleTrafficLightLayout];
}

- (void)windowDidResignKey:(NSNotification *)notification {
    [self cancelTabRevealTimer];
    if (self.autoHidesTabs && !self.keepsTabsVisible) [self setTabNavigationVisible:NO];
}

- (CGFloat)layoutSidebarAtWidth:(CGFloat)requested {
    CGFloat rootWidth = NSWidth(self.window.contentView.bounds);
    CGFloat maximum = MIN(NPSidebarMaxWidth, MAX(0, rootWidth + self.sidebarWidthLimit.constant));
    CGFloat minimum = MIN(NPSidebarMinWidth, maximum);
    CGFloat width = MIN(maximum, MAX(minimum, requested));
    self.sidebarWidth.constant = width;
    self.sidebarGrip.minimumSidebarWidth = minimum;
    self.sidebarGrip.maximumSidebarWidth = maximum;
    self.sidebarGrip.sidebarWidth = width;
    return width;
}

- (void)resizeSidebarToWidth:(CGFloat)requested commit:(BOOL)commit {
    if (!self.showsTabsInSidebar || !isfinite(requested)) return;
    if (self.sidebarInsetTimer) [self updateEditorTabInsetsAnimated:NO];
    CGFloat width = [self layoutSidebarAtWidth:requested];
    [self updateEditorSidebarInset];
    if (commit) {
        self.preferredSidebarWidth = MAX(NPSidebarMinWidth, width);
        [NSUserDefaults.standardUserDefaults setDouble:self.preferredSidebarWidth forKey:NPSidebarWidthDefaultsKey];
    }
    [self.window.contentView layoutSubtreeIfNeeded];
}

- (void)windowDidResize:(NSNotification *)notification {
    if (self.sidebarInsetTimer) [self updateEditorTabInsetsAnimated:NO];
    if (self.showsTabsInSidebar) {
        [self layoutSidebarAtWidth:self.preferredSidebarWidth];
        [self updateEditorSidebarInset];
    }
    [self positionTrafficLights];
}

- (void)windowDidEndLiveResize:(NSNotification *)notification {
    [self positionTrafficLights];
}

- (void)updateWindowLevel {
    NSWindow *key = NSApp.keyWindow;
    // About and update windows open at the normal level and would end up behind the note.
    BOOL yields = NSApp.active && key && key != self.window && !key.sheetParent && key.level == NSNormalWindowLevel;
    BOOL fullscreen = (self.window.styleMask & NSWindowStyleMaskFullScreen) != 0;
    NSWindowLevel level = self.staysOnTop && !self.openDialogs && !fullscreen && !yields ? NSFloatingWindowLevel : NSNormalWindowLevel;
    if (!self.window || self.window.level == level) return;
    self.window.level = level;
    if (yields) [key orderFront:nil];
}

// Alerts and file panels drop to the normal level while another app is active, so the note has to as well.
- (NSModalResponse)runModal:(id)dialog {
    self.openDialogs++;
    [self updateWindowLevel];
    NSModalResponse response = [dialog runModal];
    self.openDialogs--;
    [self updateWindowLevel];
    return response;
}

- (void)toggleAlwaysOnTop:(id)sender {
    self.staysOnTop = !self.staysOnTop;
    [NSUserDefaults.standardUserDefaults setBool:self.staysOnTop forKey:NPAlwaysOnTopDefaultsKey];
    [self updateWindowLevel];
    [self.settingsController refreshWithWordWrap:self.session.wrapsLines];
}

- (void)windowDidFailToEnterFullScreen:(NSWindow *)window {
    [self updateWindowLevel];
}

- (void)windowWillEnterFullScreen:(NSNotification *)notification {
    self.window.level = NSNormalWindowLevel;
    [self cancelTabRevealTimer];
    self.hiddenTrafficLightBar.hidden = NO;
    self.hiddenTrafficLightBar = nil;
    if (self.showsTabsInSidebar) self.updateButton.hidden = NO;
}

- (void)windowDidEnterFullScreen:(NSNotification *)notification {
    [self updateWindowLevel];
    [self updateTabLayout];
}

- (void)windowDidExitFullScreen:(NSNotification *)notification {
    [self updateWindowLevel];
    [self updateTabLayout];
}

- (void)windowDidChangeBackingProperties:(NSNotification *)notification {
    [self updateCardOutline];
}

- (NPNote *)lastSelectedNote {
    for (NPNote *note in self.session.notes) {
        if ([note.identifier isEqualToString:self.session.selectedID]) return note;
    }
    return self.session.notes.firstObject;
}

- (void)applicationDidFinishLaunching:(NSNotification *)notification {
    [NSNotificationCenter.defaultCenter addObserver:self selector:@selector(fontSetChanged:)
                                               name:NSFontSetChangedNotification object:nil];
    [self applyTheme];
    [self makeWindow];
    if (self.session.notes.count == 0) [self.session.notes addObject:[[NPNote alloc] init]];
    [self.window makeKeyAndOrderFront:nil];
    [self positionTrafficLights];
    [self.window.contentView layoutSubtreeIfNeeded];
    [self selectNote:[self lastSelectedNote]];
    if (self.loadError) [self recoverUnreadableSession];
    if (self.pendingOpenPaths.count) {
        NSArray<NSString *> *paths = [self.pendingOpenPaths copy];
        [self.pendingOpenPaths removeAllObjects];
        [self application:NSApp openFiles:paths];
    } else if (self.showsFeatureOverviewOnLaunch) {
        [self showFeatureOverview];
    }
    if (!self.updaterController) return;
    [self.updaterController startUpdater];
    SPUUpdater *updater = self.updaterController.updater;
    if (updater.canCheckForUpdates && updater.automaticallyChecksForUpdates && !updater.sessionInProgress) {
        [updater checkForUpdatesInBackground];
    }
}

- (BOOL)supportsGentleScheduledUpdateReminders {
    return YES;
}

- (BOOL)standardUserDriverShouldHandleShowingScheduledUpdate:(SUAppcastItem *)update
                                          andInImmediateFocus:(BOOL)immediateFocus {
    return NO;
}

- (void)placeUpdateButtonInWindowChrome {
    NSView *root = self.window.contentView;
    NSButton *button = self.updateButton;
    if (!root || !button || button.superview == root) return;
    [self.fullscreenUpdateAccessory removeFromParentViewController];
    self.fullscreenUpdateAccessory = nil;
    [button removeFromSuperview];
    button.frame = NSMakeRect(NSMaxX(root.bounds) - NPUpdateButtonWidth,
                              NSMaxY(root.bounds) - (NPChromeHeight + NPUpdateButtonHeight) / 2,
                              NPUpdateButtonWidth, NPUpdateButtonHeight);
    button.autoresizingMask = NSViewMinXMargin | NSViewMinYMargin;
    [root addSubview:button];
}

- (void)placeUpdateButtonInFullscreenSidebarTitlebar {
    NSButton *button = self.updateButton;
    if (!button || self.fullscreenUpdateAccessory) return;
    // Fullscreen sidebar layout has no top band above the editor.
    [button removeFromSuperview];
    button.autoresizingMask = NSViewNotSizable;
    button.frame = NSMakeRect(0, 0, NPUpdateButtonWidth, NPUpdateButtonHeight);
    NSTitlebarAccessoryViewController *accessory = [[NSTitlebarAccessoryViewController alloc] init];
    accessory.layoutAttribute = NSLayoutAttributeRight;
    accessory.view = button;
    [self.window addTitlebarAccessoryViewController:accessory];
    self.fullscreenUpdateAccessory = accessory;
}

- (void)standardUserDriverWillHandleShowingUpdate:(BOOL)handleShowingUpdate
                                       forUpdate:(SUAppcastItem *)update
                                           state:(SPUUserUpdateState *)state {
    if (handleShowingUpdate) return;

    NSString *label = [NSString stringWithFormat:@"Show Notepad %@ update", update.displayVersionString];
    if (!self.updateButton) {
        NSImage *image = [NSImage imageWithSystemSymbolName:@"arrow.down.circle.fill" accessibilityDescription:label];
        NSImageSymbolConfiguration *symbol = [NSImageSymbolConfiguration configurationWithPointSize:17 weight:NSFontWeightSemibold];
        NSButton *button = [NPUpdateButton buttonWithImage:[image imageWithSymbolConfiguration:symbol]
                                                  target:self.updaterController action:@selector(checkForUpdates:)];
        button.bordered = NO;
        button.image.template = YES;
        button.contentTintColor = NSColor.systemBlueColor;
        button.accessibilityIdentifier = @"NotepadUpdateButton";
        self.updateButton = button;
    }
    self.updateButton.toolTip = label;
    self.updateButton.accessibilityLabel = label;
    [self updateTabLayout];
}

- (void)standardUserDriverWillFinishUpdateSession {
    [self.fullscreenUpdateAccessory removeFromParentViewController];
    self.fullscreenUpdateAccessory = nil;
    [self.updateButton removeFromSuperview];
    self.updateButton = nil;
    [self updateTabLayout];
}

- (void)recoverUnreadableSession {
    NSURL *backup = [[self.sessionURL URLByDeletingLastPathComponent]
                     URLByAppendingPathComponent:[NSString stringWithFormat:@"session-recovery-%@.json", NSUUID.UUID.UUIDString]];
    NSError *backupError = nil;
    BOOL moved = [NSFileManager.defaultManager moveItemAtURL:self.sessionURL toURL:backup error:&backupError];
    NSAlert *alert = [[NSAlert alloc] init];
    alert.messageText = @"Notepad couldn’t restore your previous tabs.";
    if (moved) {
        self.loadError = nil;
        alert.informativeText = [NSString stringWithFormat:@"A copy of the previous session is at %@.", backup.path];
    } else {
        alert.informativeText = [NSString stringWithFormat:@"The previous session is still at %@. Notepad will keep it intact. %@", self.sessionURL.path, backupError.localizedDescription];
    }
    [alert addButtonWithTitle:@"OK"];
    [alert beginSheetModalForWindow:self.window completionHandler:nil];
}

- (void)applyLineNumbersToEditor:(NSScrollView *)scroll {
    NPEditorScrollView *editor = (NPEditorScrollView *)scroll;
    if (editor.showsLineNumbers == self.showsLineNumbers) return;
    editor.showsLineNumbers = self.showsLineNumbers;
    [self applyWrappingToEditor:scroll];
}

- (void)applyWrappingToEditor:(NSScrollView *)scroll {
    NSTextView *text = (NSTextView *)scroll.documentView;
    BOOL wrap = self.session.wrapsLines;
    CGFloat width = MAX(1, NSWidth(scroll.contentView.bounds));
    text.horizontallyResizable = !wrap;
    text.autoresizingMask = wrap ? NSViewWidthSizable : NSViewNotSizable;
    text.textContainer.widthTracksTextView = wrap;
    text.textContainer.containerSize = NSMakeSize(wrap ? MAX(1, width - text.textContainerInset.width * 2) : CGFLOAT_MAX, CGFLOAT_MAX);
    if (wrap) [text setFrameSize:NSMakeSize(width, NSHeight(text.frame))];
    scroll.hasHorizontalScroller = !wrap;
}

- (NPMarkdownTextMode)preferredMarkdownMode {
    if (!self.markdownEnabled) return NPMarkdownLiteralText;
    return self.checkboxesEnabled ? NPMarkdownFormatted : NPMarkdownLiteralTasks;
}

- (void)updateMarkdownRepresentationForNote:(NPNote *)note {
    NSString *previousText = note.text;
    NSDictionary *previousFormatting = note.formatting ?: @{};
    if (![note useMarkdownRepresentation:self.preferredMarkdownMode readOriginalSource:^{
        return [note originalMarkdownSource];
    }]) return;

    NPLiveEditor *editor = (NPLiveEditor *)self.editors[note.identifier].documentView;
    if (editor && (![previousText isEqualToString:note.text] || ![previousFormatting isEqual:note.formatting ?: @{}])) {
        NPBlockStyle trailing;
        NSAttributedString *document = NPTextWithFormatting(note.text, note.formatting, &trailing);
        id<NSTextViewDelegate> delegate = editor.delegate;
        editor.delegate = nil;
        [editor breakUndoCoalescing];
        // Stored undo ranges belong to the previous representation.
        [editor.tabUndoManager removeAllActions];
        [editor loadDocument:document trailingBlock:trailing listLevel:NPTrailingListLevelFromSnapshot(note.formatting)];
        [editor setSelectedRange:note.selection];
        [editor refreshTypingAttributes];
        [editor scrollRangeToVisible:note.selection];
        editor.delegate = delegate;
    }
    [self scheduleSave];
}

- (NSRect)editorFrame {
    NSRect frame = self.editorHost.bounds;
    if (self.showsTextCount) {
        frame.origin.y += NPTextCountHeight;
        frame.size.height = MAX(0, NSHeight(frame) - NPTextCountHeight);
    }
    return frame;
}

- (NSScrollView *)editorForNote:(NPNote *)note {
    NSScrollView *scroll = self.editors[note.identifier];
    if (!scroll && [note refreshFileIfNeeded]) [self scheduleSave];
    [self updateMarkdownRepresentationForNote:note];
    if (scroll) return scroll;
    NSRect rect = [self editorFrame];
    scroll = [[NPEditorScrollView alloc] initWithFrame:rect];
    scroll.autoresizingMask = NSViewWidthSizable | NSViewHeightSizable;
    scroll.hasVerticalScroller = YES;
    scroll.verticalScroller.controlSize = NSControlSizeSmall;
    scroll.autohidesScrollers = YES;
    scroll.borderType = NSNoBorder;
    scroll.automaticallyAdjustsContentInsets = NO;
    scroll.backgroundColor = [self editorBackground];

    NPLiveEditor *text = [[NPLiveEditor alloc] initWithFrame:rect];
    // List markers use the glyph geometry provided by TextKit 1.
    (void)text.layoutManager;
    text.tabUndoManager = [[NSUndoManager alloc] init];
    text.richText = YES;
    text.importsGraphics = NO;
    text.allowsUndo = YES;
    text.usesFindBar = YES;
    text.incrementalSearchingEnabled = YES;
    text.automaticQuoteSubstitutionEnabled = NO;
    text.automaticDashSubstitutionEnabled = NO;
    text.automaticTextReplacementEnabled = NO;
    text.automaticLinkDetectionEnabled = NO;
    text.grammarCheckingEnabled = NO;
    text.smartInsertDeleteEnabled = NO;
    [text configureTextSize:self.editorTextSize fontName:NPPreferredEditorFontName(NSUserDefaults.standardUserDefaults)];
    [self configureEditorFeatures:text];
    text.backgroundColor = [self editorBackground];
    text.textColor = NSColor.textColor;
    text.insertionPointColor = NSColor.textColor;
    text.textContainerInset = NSMakeSize(17, 14);
    text.minSize = NSMakeSize(0, 0);
    text.maxSize = NSMakeSize(CGFLOAT_MAX, CGFLOAT_MAX);
    text.verticallyResizable = YES;
    text.accessibilityLabel = @"Note editor";
    NPBlockStyle trailingBlock;
    NSAttributedString *document = NPTextWithFormatting(note.text, note.formatting, &trailingBlock);
    NSUInteger trailingListLevel = NPTrailingListLevelFromSnapshot(note.formatting);
    NSUInteger caret = MIN(note.selection.location, document.length);
    note.selection = NSMakeRange(caret, MIN(note.selection.length, document.length - caret));
    [text loadDocument:document trailingBlock:trailingBlock listLevel:trailingListLevel];
    note.formatting = [text formattingSnapshot];
    scroll.documentView = text;
    [self applyEditorBackgroundToScrollView:scroll];
    [self applyWrappingToEditor:scroll];
    [self applyLineNumbersToEditor:scroll];
    [text setSelectedRange:note.selection];
    [text refreshTypingAttributes];
    [text scrollRangeToVisible:note.selection];
    text.delegate = self;
    self.editors[note.identifier] = scroll;
    return scroll;
}

- (NPTab *)makeTab {
    NPTab *tab = [[NPTab alloc] initWithFrame:NSZeroRect];
    NSButton *select = [NSButton buttonWithTitle:@"" target:self action:@selector(tabClicked:)];
    select.bordered = NO;
    select.transparent = YES;
    select.accessibilityRole = NSAccessibilityRadioButtonRole;
    select.accessibilitySubrole = NSAccessibilityTabButtonSubrole;
    NSButton *close = [NSButton buttonWithTitle:@"" target:self action:@selector(tabCloseClicked:)];
    close.bordered = NO;
    close.transparent = YES;
    close.toolTip = @"Close Tab";
    close.hidden = YES;
    tab.selectButton = select;
    tab.closeButton = close;
    tab.face = [[NPSearchTabFace alloc] initWithFrame:NSZeroRect];
    tab.inSidebar = self.showsTabsInSidebar;
    [tab addSubview:tab.face];
    [tab addSubview:select];
    [tab addSubview:close];
    return tab;
}

- (NSArray<NPTab *> *)utilityTabs {
    NSMutableArray<NPTab *> *tabs = [NSMutableArray arrayWithCapacity:2];
    if (self.settingsTab) [tabs addObject:self.settingsTab];
    if (self.kanbanTab) [tabs addObject:self.kanbanTab];
    return tabs;
}

- (NPTab *)selectedTab {
    if (self.visibleNote) return self.tabViews[self.visibleNote.identifier];
    if (self.kanbanView.superview == self.editorHost) return self.kanbanTab;
    if (self.settingsController.isViewLoaded && self.settingsController.view.superview == self.editorHost) {
        return self.settingsTab;
    }
    return nil;
}

- (void)refreshTabs {
    [self.tabStrip cancelTabDrag];
    [self updateTabLayout];
    NSView *document = self.tabStrip.tabDocument;
    NSMutableArray<NPTab *> *ordered = [NSMutableArray array];
    NSMutableArray<NSView *> *pinnedTabs = [NSMutableArray array];
    NSMutableDictionary<NSString *, NPTab *> *tabsByNote = [NSMutableDictionary dictionary];
    NSArray<NPNote *> *notes = [self.session notesInTabOrderWithPinning:self.pinsTabs];

    // Keep each note's tab and editor attached to the same model across selection changes.
    for (NPNote *note in notes) {
        NPTab *tab = self.tabViews[note.identifier] ?: [self makeTab];
        tab.identifier = note.identifier;
        tab.inSidebar = self.showsTabsInSidebar;
        tab.pinningEnabled = self.pinsTabs;
        tab.duplicationEnabled = self.duplicatesTabs;
        tab.renamingEnabled = self.renamesTabs;
        [tab displayNote:note selected:note == self.visibleNote];
        if (self.pinsTabs && note.pinned) [pinnedTabs addObject:tab];
        tabsByNote[note.identifier] = tab;
        [ordered addObject:tab];
    }
    self.tabViews = tabsByNote;

    NPTab *selected = [self selectedTab];
    NSArray<NPTab *> *utilityTabs = [self utilityTabs];
    for (NPTab *tab in utilityTabs) {
        BOOL settings = tab == self.settingsTab;
        NSString *title = settings ? @"Settings" : @"Kanban";
        tab.inSidebar = self.showsTabsInSidebar;
        tab.symbol = settings ? @"gearshape" : @"rectangle.split.3x1";
        [tab displayTitle:title toolTip:title selected:tab == selected];
        [ordered addObject:tab];
    }
    if (![document.subviews isEqualToArray:ordered]) document.subviews = ordered;
    self.tabStrip.pinnedTabs = pinnedTabs;
    BOOL canDragNotes = self.dragToReorderTabs && notes.count - pinnedTabs.count > 1;
    for (NPNote *note in notes) {
        NSButton *button = tabsByNote[note.identifier].selectButton;
        if (canDragNotes && !(self.pinsTabs && note.pinned)) [self.tabStrip enableDraggingForTabButton:button];
        else [self.tabStrip disableDraggingForTabButton:button];
    }
    [self.window.contentView layoutSubtreeIfNeeded];
    [self.tabStrip updateLayoutWithUtilityTabs:utilityTabs selectedTab:selected];
}

- (void)selectNote:(NPNote *)note {
    if (!note) return;
    [self dismissNoteSearch];
    BOOL changed = self.visibleNote != note;
    if (changed) {
        [self.window makeFirstResponder:nil];
        [self dismissFeatureOverview];
        if (self.visibleNote) [self.editors[self.visibleNote.identifier] removeFromSuperview];
        [self.settingsController.view removeFromSuperview];
        [self.kanbanView removeFromSuperview];
        self.visibleNote = note;
    }
    self.session.selectedID = note.identifier;
    NSScrollView *scroll = [self editorForNote:note];
    if (!scroll.superview) {
        scroll.frame = [self editorFrame];
        [self.editorHost addSubview:scroll];
        [self applyWrappingToEditor:scroll];
    }
    if (changed) self.textCountLabel.stringValue = @"";
    [self updateTextCount];
    [self refreshTabs];
    [self.window makeFirstResponder:scroll.documentView];
    if (changed) [self scheduleSave];
}

- (NPNote *)noteForTabButton:(NSButton *)button {
    NSString *identifier = button.superview.identifier;
    for (NPNote *note in self.session.notes) {
        if ([note.identifier isEqualToString:identifier]) return note;
    }
    return nil;
}

- (BOOL)moveNoteTab:(NPTab *)tab toInsertionIndex:(NSUInteger)index {
    NPNote *note = [self noteForTabButton:tab.selectButton];
    return note && self.dragToReorderTabs && [self moveNote:note toInsertionIndex:index];
}

- (BOOL)moveNote:(NPNote *)note toInsertionIndex:(NSUInteger)index {
    if (![self.session moveNote:note toInsertionIndex:index keepingPinnedPositions:self.pinsTabs]) return NO;
    self.needsSave = YES;
    [self saveSessionShowingError:NO];
    return YES;
}

- (void)duplicateTab:(NSMenuItem *)sender {
    NPNote *note = sender.representedObject;
    if (!self.duplicatesTabs || !note.pinnable || [self.session.notes indexOfObjectIdenticalTo:note] == NSNotFound) return;
    // A tab that hasn't been opened yet can still hold an older version of its file.
    [self editorForNote:note];
    [self selectNote:[self.session duplicateNote:note]];
}

- (NSString *)customTitleForNote:(NPNote *)note {
    return self.renamesTabs ? note.customTitle : nil;
}

- (BOOL)canRenameNote:(NPNote *)note {
    return self.renamesTabs && note && !note.filePath && [self.session.notes indexOfObjectIdenticalTo:note] != NSNotFound;
}

- (void)renameTab:(NSMenuItem *)sender {
    NPNote *note = sender.representedObject;
    if (![self canRenameNote:note] || self.window.attachedSheet) return;
    NSAlert *alert = [[NSAlert alloc] init];
    alert.messageText = @"Rename Tab";
    alert.informativeText = @"Leave the title blank to use the note’s first line.";
    NSTextField *field = [NSTextField textFieldWithString:note.customTitle ?: @""];
    field.frame = NSMakeRect(0, 0, 220, 24);
    field.usesSingleLineMode = YES;
    field.placeholderString = NPNoteTitle(note);
    field.accessibilityLabel = @"Tab title";
    alert.accessoryView = field;
    [alert addButtonWithTitle:@"Rename"];
    [alert addButtonWithTitle:@"Cancel"];
    alert.window.initialFirstResponder = field;
    [alert beginSheetModalForWindow:self.window completionHandler:^(NSModalResponse response) {
        // The draft can be saved or closed from the menu bar while the sheet is open.
        if (response != NSAlertFirstButtonReturn || ![self canRenameNote:note]) return;
        note.customTitle = field.stringValue;
        for (NPNote *removed in [self.session removeExtraPlaceholders]) {
            [self.editors[removed.identifier] removeFromSuperview];
            [self.editors removeObjectForKey:removed.identifier];
        }
        [self refreshTabs];
        [self scheduleSave];
    }];
}

- (NSUInteger)insertionIndexForMoveItem:(NSMenuItem *)item {
    if (!self.visibleNote) return NSNotFound;
    return [self.session insertionIndexForMovingNote:self.visibleNote later:item.tag > 0 keepingPinnedPositions:self.pinsTabs];
}

- (void)moveTab:(NSMenuItem *)sender {
    NPNote *note = self.visibleNote;
    NSUInteger index = [self insertionIndexForMoveItem:sender];
    if (index == NSNotFound || ![self moveNote:note toInsertionIndex:index]) return;
    [self refreshTabs];

    NSArray<NSView *> *tabs = self.tabStrip.tabDocument.subviews;
    NSUInteger position = [tabs indexOfObjectIdenticalTo:self.tabViews[note.identifier]] + 1;
    NSString *message = [NSString stringWithFormat:@"%@, tab %lu of %lu", [self customTitleForNote:note] ?: NPNoteTitle(note),
                         (unsigned long)position, (unsigned long)tabs.count];
    NSAccessibilityPostNotificationWithUserInfo(self.window, NSAccessibilityAnnouncementRequestedNotification, @{
        NSAccessibilityAnnouncementKey: message,
        NSAccessibilityPriorityKey: @(NSAccessibilityPriorityHigh),
    });
}

- (void)toggleNotePin:(NSMenuItem *)sender {
    NPNote *note = sender.representedObject ?: self.visibleNote;
    if (!self.pinsTabs || !note.pinnable || [self.session.notes indexOfObjectIdenticalTo:note] == NSNotFound) return;
    note.pinned = !note.pinned;
    [self refreshTabs];
    [self scheduleSave];
}

- (void)tabClicked:(NSButton *)button {
    if (button.superview == self.settingsTab) [self showSettings:button];
    else if (button.superview == self.kanbanTab) [self showKanban:button];
    else [self selectNote:[self noteForTabButton:button]];
}

- (void)tabCloseClicked:(NSButton *)button {
    if (button.superview == self.settingsTab) [self closeSettingsTab];
    else if (button.superview == self.kanbanTab) [self closeKanbanTab];
    else [self closeNote:[self noteForTabButton:button]];
}

- (void)closeSettingsTab {
    BOOL selected = [self selectedTab] == self.settingsTab;
    self.settingsTab = nil;
    if (selected) [self selectNote:[self lastSelectedNote]];
    else [self refreshTabs];
}

- (void)closeKanbanTab {
    BOOL selected = [self selectedTab] == self.kanbanTab;
    if (selected) [self.window makeFirstResponder:nil];
    [self.kanbanView removeFromSuperview];
    self.kanbanView = nil;
    self.kanbanBoard = nil;
    self.kanbanTab = nil;
    if (selected) [self selectNote:[self lastSelectedNote]];
    else [self refreshTabs];
}

- (void)newTab:(id)sender {
    [self selectNote:[self.session noteForNewTab]];
    [self saveSessionShowingError:NO];
}

- (void)closeNote:(NPNote *)note {
    if (!note) return;
    NSArray<NPNote *> *tabs = [self.session notesInTabOrderWithPinning:self.pinsTabs];
    NSUInteger index = [tabs indexOfObjectIdenticalTo:note];
    if (index == NSNotFound) return;
    if (note == self.visibleNote) [self.window makeFirstResponder:nil];
    [self.session recordClosedNote:note];
    [self.session.notes removeObjectIdenticalTo:note];
    [self.editors[note.identifier] removeFromSuperview];
    [self.editors removeObjectForKey:note.identifier];
    if (self.session.notes.count == 0) [self.session.notes addObject:[[NPNote alloc] init]];
    NSArray<NPNote *> *remaining = [self.session notesInTabOrderWithPinning:self.pinsTabs];
    NPNote *neighbor = remaining[MIN(index, remaining.count - 1)];
    if (self.visibleNote) {
        [self selectNote:note == self.visibleNote ? neighbor : self.visibleNote];
    } else {
        if ([note.identifier isEqualToString:self.session.selectedID]) self.session.selectedID = neighbor.identifier;
        [self refreshTabs];
    }
    self.needsSave = YES;
    [self saveSessionShowingError:NO];
}

- (void)closeTab:(id)sender {
    if (self.featureOverview) [self selectNote:[self lastSelectedNote]];
    else if (self.visibleNote) [self closeNote:self.visibleNote];
    else if (self.kanbanView.superview) [self closeKanbanTab];
    else if (self.settingsTab) [self closeSettingsTab];
}

- (void)reopenTab:(id)sender {
    NPNote *note = [self.session reopenLastClosedNote];
    if (!note) return;
    self.needsSave = YES;
    [self selectNote:note];
    [self saveSessionShowingError:NO];
}

- (void)restoreSavedTabs:(id)sender {
    NPNote *placeholder = self.session.notes.count == 1 ? self.session.notes.firstObject : nil;
    NPNote *restored = [self.session restoreSavedNotes];
    if (!restored) return;
    if (placeholder && !placeholder.dirty && !placeholder.filePath && !placeholder.customTitle &&
        !placeholder.text.length && !placeholder.formatting.count) {
        [self.session.notes removeObjectIdenticalTo:placeholder];
        [self.editors[placeholder.identifier] removeFromSuperview];
        [self.editors removeObjectForKey:placeholder.identifier];
    }
    [self selectNote:restored];
    [self saveSessionShowingError:NO];
}

- (void)cycleTabs:(NSInteger)offset {
    NSArray<NSView *> *tabs = self.tabStrip.tabDocument.subviews;
    NSInteger count = (NSInteger)tabs.count;
    NSUInteger current = [tabs indexOfObjectIdenticalTo:[self selectedTab]];
    if (count < 2 || current == NSNotFound) return;
    NPTab *next = (NPTab *)tabs[((NSInteger)current + offset + count) % count];
    [self tabClicked:next.selectButton];
}

- (void)nextTab:(id)sender { [self cycleTabs:1]; }
- (void)previousTab:(id)sender { [self cycleTabs:-1]; }

- (void)updateWordWrap:(BOOL)wrap {
    self.session.wrapsLines = wrap;
    for (NSScrollView *scroll in self.editors.allValues) [self applyWrappingToEditor:scroll];
    [self scheduleSave];
}

- (NPLiveEditor *)activeEditor {
    if (!self.visibleNote) return nil;
    return (NPLiveEditor *)self.editors[self.visibleNote.identifier].documentView;
}

- (BOOL)isShowingSettings {
    if (!self.settingsController.isViewLoaded) return NO;
    NSView *view = self.settingsController.view;
    return view.window != nil && view.window == self.window &&
           view.superview == self.editorHost && !view.hiddenOrHasHiddenAncestor;
}

- (void)showFind:(NSMenuItem *)sender {
    if ([self isShowingSettings]) {
        [self dismissNoteSearch];
        [self.settingsController focusSearch];
    } else if (self.searchAcrossNotes) {
        [self focusNoteSearch:sender];
    } else {
        [self performCurrentNoteFind:sender];
    }
}

- (void)performCurrentNoteFind:(NSMenuItem *)sender {
    [self dismissNoteSearch];
    NPLiveEditor *editor = [self activeEditor];
    if (!editor) return;
    if (sender.tag == NSTextFinderActionShowFindInterface) [self.window makeFirstResponder:editor];
    [editor performTextFinderAction:sender];
}

- (void)focusNoteSearch:(id)sender {
    if (!self.searchAcrossNotes || !self.window) return;
    if (!self.noteSearchPopup) [self showNoteSearchPopup];
    [self.noteSearchPopup.searchField selectText:sender];
}

- (void)showNoteSearchPopup {
    NSResponder *previous = self.window.firstResponder;
    if ([previous isKindOfClass:NSTextView.class] && [(NSTextView *)previous isFieldEditor]) {
        id field = [(NSTextView *)previous delegate];
        previous = [field isKindOfClass:NSControl.class] ? field : nil;
    }
    self.noteSearchPreviousResponder = previous;

    __weak NPApp *app = self;
    NPNoteSearchPopup *popup = [[NPNoteSearchPopup alloc] initWithOpenResult:^(NPNote *note, NPNoteSearchMatch *match) {
        [app openNoteSearchResult:note match:match];
    }];
    self.noteSearchPopup = popup;
    NSSearchField *field = popup.searchField;
    field.delegate = self;
    field.target = self;
    field.action = @selector(submitNoteSearch:);

    NSView *root = self.window.contentView;
    NSView *panel = popup.view;
    panel.translatesAutoresizingMaskIntoConstraints = NO;
    [root addSubview:panel positioned:NSWindowAbove relativeTo:nil];
    NSLayoutConstraint *width = [panel.widthAnchor constraintEqualToConstant:560];
    width.priority = NSLayoutPriorityWindowSizeStayPut - 1;
    [NSLayoutConstraint activateConstraints:@[
        [panel.centerXAnchor constraintEqualToAnchor:root.centerXAnchor],
        [panel.centerYAnchor constraintEqualToAnchor:root.centerYAnchor],
        [panel.leadingAnchor constraintGreaterThanOrEqualToAnchor:root.leadingAnchor constant:16],
        [panel.trailingAnchor constraintLessThanOrEqualToAnchor:root.trailingAnchor constant:-16],
        [panel.topAnchor constraintGreaterThanOrEqualToAnchor:root.topAnchor constant:16],
        [panel.bottomAnchor constraintLessThanOrEqualToAnchor:root.bottomAnchor constant:-16],
        width,
    ]];
    [root layoutSubtreeIfNeeded];

    self.noteSearchClickMonitor = [NSEvent addLocalMonitorForEventsMatchingMask:NSEventMaskLeftMouseDown | NSEventMaskRightMouseDown
        handler:^NSEvent *(NSEvent *event) {
        NPApp *current = app;
        if (event.window == current.window) {
            NSPoint point = event.locationInWindow;
            NSButton *button = current.tabStrip.searchButton;
            BOOL overSearchButton = !button.hiddenOrHasHiddenAncestor &&
                NSPointInRect([button convertPoint:point fromView:nil], button.bounds);
            if (!NSPointInRect([panel convertPoint:point fromView:nil], panel.bounds) && !overSearchButton) {
                [current dismissNoteSearch];
            }
        }
        return event;
    }];
}

- (void)controlTextDidChange:(NSNotification *)notification {
    if (notification.object == self.noteSearchPopup.searchField) [self updateNoteSearch];
}

- (BOOL)control:(NSControl *)control textView:(NSTextView *)editor doCommandBySelector:(SEL)command {
    NPNoteSearchPopup *popup = self.noteSearchPopup;
    if (!popup || control != popup.searchField || editor.hasMarkedText) return NO;
    if (command == @selector(moveDown:) || command == @selector(moveUp:)) {
        NSInteger direction = command == @selector(moveDown:) ? 1 : -1;
        if (self.noteSearchOperation) self.pendingNoteSearchDirection = direction;
        else [popup.results moveSelectionBy:direction];
    } else if (command == @selector(insertNewline:)) {
        [self submitNoteSearch:popup.searchField];
    } else if (command == @selector(cancelOperation:)) {
        [self dismissNoteSearch];
    } else {
        return NO;
    }
    return YES;
}

- (void)submitNoteSearch:(NSSearchField *)sender {
    if (![self.displayedNoteSearchQuery isEqualToString:[self noteSearchQuery]]) [self updateNoteSearch];
    if (!self.displayedNoteSearchQuery.length) return;
    if (self.noteSearchOperation) self.opensNoteSearchResultWhenReady = YES;
    else [self.noteSearchPopup.results openSelectedResult];
}

- (NSString *)noteSearchQuery {
    NSSearchField *field = self.noteSearchPopup.searchField;
    NSString *value = field.currentEditor.string ?: field.stringValue;
    return [value stringByTrimmingCharactersInSet:NSCharacterSet.whitespaceAndNewlineCharacterSet];
}

- (void)updateNoteSearch {
    if (!self.noteSearchPopup) return;
    NSString *query = [self noteSearchQuery];
    if ([query isEqualToString:self.displayedNoteSearchQuery]) return;

    [self cancelPendingNoteSearch];
    self.displayedNoteSearchQuery = query;
    self.noteSearchSources = nil;
    self.noteSearchPageCursors = nil;
    if (!query.length) {
        [self.noteSearchPopup clearResults];
        return;
    }

    BOOL refreshedFile = NO;
    NSMutableArray<NPNoteSearchSource *> *sources = [NSMutableArray arrayWithCapacity:self.session.notes.count];
    for (NPNote *note in self.session.notes) {
        if ([note refreshFileIfNeeded]) refreshedFile = YES;
        [self updateMarkdownRepresentationForNote:note];
        [sources addObject:[[NPNoteSearchSource alloc] initWithNote:note text:note.text
                                                         customTitle:[self customTitleForNote:note]]];
    }
    if (refreshedFile) [self scheduleSave];
    self.noteSearchSources = sources;
    self.noteSearchPageCursors = [NSMutableArray arrayWithObject:[NPNoteSearchCursor new]];
    [self searchCurrentNotePage];
}

- (void)cancelPendingNoteSearch {
    [self.noteSearchOperation cancel];
    self.noteSearchOperation = nil;
    self.opensNoteSearchResultWhenReady = NO;
    self.pendingNoteSearchDirection = 0;
}

- (void)searchCurrentNotePage {
    [self cancelPendingNoteSearch];
    [self.noteSearchPopup showSearching];
    if (!self.noteSearchQueue) {
        self.noteSearchQueue = [NSOperationQueue new];
        self.noteSearchQueue.maxConcurrentOperationCount = 1;
        self.noteSearchQueue.qualityOfService = NSQualityOfServiceUserInitiated;
    }

    NSArray<NPNoteSearchSource *> *sources = self.noteSearchSources;
    NSString *query = self.displayedNoteSearchQuery;
    NPNoteSearchCursor *cursor = self.noteSearchPageCursors.lastObject;
    NSBlockOperation *operation = [NSBlockOperation new];
    __weak NSBlockOperation *pending = operation;
    __weak NPApp *app = self;
    [operation addExecutionBlock:^{
        const NSUInteger pageLimit = 150;
        NPNoteSearchPage *page = NPSearchNotesPage(sources, query, cursor, pageLimit, ^BOOL{
            return pending.cancelled;
        });
        if (!page || pending.cancelled) return;
        dispatch_async(dispatch_get_main_queue(), ^{
            NPApp *current = app;
            NSBlockOperation *finished = pending;
            if (!finished || finished.cancelled || current.noteSearchOperation != finished) return;
            current.noteSearchOperation = nil;
            [current presentNoteSearchPage:page];
        });
    }];
    self.noteSearchOperation = operation;
    [self.noteSearchQueue addOperation:operation];
}

- (void)presentNoteSearchPage:(NPNoteSearchPage *)page {
    __weak NPApp *app = self;
    void (^previousPage)(void) = nil;
    if (self.noteSearchPageCursors.count > 1) {
        previousPage = ^{
            NPApp *current = app;
            [current.noteSearchPageCursors removeLastObject];
            [current searchCurrentNotePage];
        };
    }
    void (^nextPage)(void) = nil;
    if (page.nextCursor) {
        NPNoteSearchCursor *next = page.nextCursor;
        nextPage = ^{
            NPApp *current = app;
            [current.noteSearchPageCursors addObject:next];
            [current searchCurrentNotePage];
        };
    }
    NPNoteSearchPopup *popup = self.noteSearchPopup;
    [popup showGroups:page.groups previousPage:previousPage nextPage:nextPage];
    NSInteger direction = self.pendingNoteSearchDirection;
    BOOL openResult = self.opensNoteSearchResultWhenReady;
    self.pendingNoteSearchDirection = 0;
    self.opensNoteSearchResultWhenReady = NO;
    if (direction) [popup.results moveSelectionBy:direction];
    if (openResult) [popup.results openSelectedResult];
}

- (void)dismissNoteSearch {
    NPNoteSearchPopup *popup = self.noteSearchPopup;
    if (!popup) return;
    if (self.noteSearchClickMonitor) {
        [NSEvent removeMonitor:self.noteSearchClickMonitor];
        self.noteSearchClickMonitor = nil;
    }

    NSResponder *focused = self.window.firstResponder;
    BOOL restoreFocus = focused == popup.searchField.currentEditor ||
        ([focused isKindOfClass:NSView.class] && [(NSView *)focused isDescendantOf:popup.view]);
    NSResponder *previous = self.noteSearchPreviousResponder;
    [popup.view removeFromSuperview];
    self.noteSearchPopup = nil;
    [self cancelPendingNoteSearch];
    self.displayedNoteSearchQuery = nil;
    self.noteSearchSources = nil;
    self.noteSearchPageCursors = nil;
    self.noteSearchPreviousResponder = nil;
    if (restoreFocus) {
        if ([previous isKindOfClass:NSView.class]) {
            NSView *view = (NSView *)previous;
            if (view.window != self.window || view.hiddenOrHasHiddenAncestor) previous = nil;
        }
        [self.window makeFirstResponder:previous ?: [self activeEditor]];
    }
}

- (void)openNoteSearchResult:(NPNote *)note match:(NPNoteSearchMatch *)match {
    if (!self.searchAcrossNotes || ![self.session.notes containsObject:note]) return;
    NSString *query = self.displayedNoteSearchQuery;
    [self selectNote:note];
    if (!match || !query.length) return;
    NPLiveEditor *editor = [self activeEditor];
    NSRange range = match.range;
    if (range.location > editor.string.length || range.length > editor.string.length - range.location) return;
    // A result must still match after the editor has loaded its document.
    NSRange current = [editor.string rangeOfString:query options:NSCaseInsensitiveSearch range:range];
    if (!NSEqualRanges(current, range)) return;
    [editor setSelectedRange:range];
    [editor scrollRangeToVisible:range];
    [editor showFindIndicatorForRange:range];
}

- (void)formatBlock:(NSMenuItem *)sender {
    if (!self.markdownEnabled) return;
    [[self activeEditor] applyBlockStyle:(NPBlockStyle)sender.tag];
}

- (void)formatInline:(NSMenuItem *)sender {
    if (!self.markdownEnabled) return;
    [[self activeEditor] toggleInlineStyle:(NPInlineStyle)sender.tag];
}

- (void)toggleTask:(id)sender {
    if (!self.checkboxesEnabled) return;
    [[self activeEditor] toggleTaskAtSelection];
}

- (void)copyMarkdown:(id)sender {
    [[self activeEditor] copyAsMarkdown:sender];
}

- (void)pasteMarkdown:(id)sender {
    if (!self.markdownEnabled) return;
    NPLiveEditor *editor = [self activeEditor];
    if (!editor) return;
    [self.window makeFirstResponder:editor];
    [editor pasteAsMarkdown:sender];
}

- (BOOL)canInsertDateTime {
    NPLiveEditor *editor = [self activeEditor];
    return self.insertsDateTime && editor && self.window.isKeyWindow && self.window.firstResponder == editor && !editor.hasMarkedText;
}

- (void)insertDateTime:(id)sender {
    if (![self canInsertDateTime]) return;
    [[self activeEditor] insertTimestamp:NPTimestamp(NSDate.date, NSLocale.currentLocale, NSTimeZone.localTimeZone)];
}

- (BOOL)validateMenuItem:(NSMenuItem *)item {
    if (item.action == @selector(toggleNotePin:)) {
        NPNote *note = item.representedObject ?: self.visibleNote;
        item.title = note.pinned ? @"Unpin Tab" : @"Pin Tab";
        return self.pinsTabs && note.pinnable && [self.session.notes indexOfObjectIdenticalTo:note] != NSNotFound;
    }
    if (item.action == @selector(toggleAlwaysOnTop:)) {
        item.state = self.staysOnTop ? NSControlStateValueOn : NSControlStateValueOff;
        return self.window != nil;
    }
    if (item.action == @selector(renameTab:)) return [self canRenameNote:item.representedObject];
    if (item.action == @selector(showFind:)) {
        BOOL settings = [self isShowingSettings];
        item.title = settings ? @"Find a Setting…" :
            (self.searchAcrossNotes ? @"Search Across Notes…" : @"Find in Current Note…");
        return settings || (self.searchAcrossNotes && self.window != nil) || [self activeEditor] != nil;
    }
    if (item.action == @selector(performCurrentNoteFind:)) return [self activeEditor] != nil;
    if (item.action == @selector(restoreSavedTabs:)) return self.session.savedNotes.count > 0;
    if (item.action == @selector(reopenTab:)) return self.session.closedNotes.count > 0;
    if (item.action == @selector(moveTab:)) return [self insertionIndexForMoveItem:item] != NSNotFound;
    if (item.action == @selector(nextTab:) || item.action == @selector(previousTab:)) {
        return self.session.notes.count + [self utilityTabs].count > 1;
    }
    if (item.action == @selector(saveFile:) || item.action == @selector(saveFileAs:)) return self.visibleNote != nil;
    if (item.action == @selector(exportNotes:)) return self.exportsNotes && self.session.notes.count > 0;
    if (item.action == @selector(revealInFinder:)) return [self.visibleNote existingFileURL] != nil;
    if (item.action == @selector(formatInline:)) return self.markdownEnabled && [self activeEditor].selectedRange.length > 0;
    if (item.action == @selector(copyMarkdown:)) return [self activeEditor].canCopyMarkdown;
    if (item.action == @selector(formatBlock:)) return self.markdownEnabled && [self activeEditor] != nil;
    if (item.action == @selector(toggleTask:)) return self.checkboxesEnabled && [[self activeEditor] hasTaskAtSelection];
    if (item.action == @selector(insertDateTime:)) return [self canInsertDateTime];
    if (item.action == @selector(changeTextSize:)) {
        CGFloat requested = item.tag ? self.editorTextSize + item.tag : NPDefaultEditorTextSize();
        return self.editorTextSize != NPConstrainEditorTextSize(requested);
    }
    if (item.action == @selector(pasteMarkdown:)) {
        return self.markdownEnabled && [self activeEditor] != nil &&
            [NSPasteboard.generalPasteboard availableTypeFromArray:@[NSPasteboardTypeString]] != nil;
    }
    return YES;
}

- (void)textDidChange:(NSNotification *)notification {
    if (!self.visibleNote || notification.object != self.editors[self.visibleNote.identifier].documentView) return;
    NPLiveEditor *text = notification.object;
    self.visibleNote.text = text.string;
    self.visibleNote.formatting = [text formattingSnapshot];
    self.visibleNote.selection = text.selectedRange;
    self.visibleNote.dirty = YES;
    [self.tabViews[self.visibleNote.identifier] displayNote:self.visibleNote selected:YES];
    [self updateTextCount];
    [self scheduleSave];
}

- (void)textViewDidChangeSelection:(NSNotification *)notification {
    if (!self.visibleNote || notification.object != self.editors[self.visibleNote.identifier].documentView) return;
    NPLiveEditor *text = notification.object;
    [text refreshTypingAttributes];
    NSRange selection = text.selectedRange;
    if (selection.length || self.visibleNote.selection.length) [self updateTextCount];
    if (NSEqualRanges(selection, self.visibleNote.selection)) return;
    self.visibleNote.selection = selection;
    [self scheduleSave];
}

- (void)updateTextCount {
    [self.textCountOperation cancel];
    self.textCountOperation = nil;
    NPLiveEditor *editor = self.showsTextCount ? [self activeEditor] : nil;
    self.textCountLabel.hidden = !editor;
    if (!editor) return;
    if (!self.textCountQueue) {
        self.textCountQueue = [NSOperationQueue new];
        self.textCountQueue.maxConcurrentOperationCount = 1;
        self.textCountQueue.qualityOfService = NSQualityOfServiceUserInitiated;
    }

    BOOL selection = editor.selectedRange.length > 0;
    NSMutableArray<NSString *> *passages = [NSMutableArray array];
    if (selection) {
        for (NSValue *range in editor.selectedRanges) [passages addObject:[editor.string substringWithRange:range.rangeValue]];
    } else {
        [passages addObject:[editor.string copy]];
    }
    NSBlockOperation *operation = [NSBlockOperation new];
    __weak NSBlockOperation *pending = operation;
    __weak NPApp *app = self;
    [operation addExecutionBlock:^{
        NPTextCount total = {0, 0};
        for (NSString *passage in passages) {
            NPTextCount count = NPCountText(passage);
            total.words += count.words;
            total.characters += count.characters;
        }
        NSString *description = NPTextCountDescription(total, selection);
        NSBlockOperation *finished = pending;
        dispatch_async(dispatch_get_main_queue(), ^{
            NPApp *current = app;
            if (!finished || current.textCountOperation != finished) return;
            current.textCountOperation = nil;
            current.textCountLabel.stringValue = description;
        });
    }];
    self.textCountOperation = operation;
    [self.textCountQueue addOperation:operation];
}

- (NSUndoManager *)undoManagerForTextView:(NSTextView *)view {
    return ((NPLiveEditor *)view).tabUndoManager;
}

- (void)scheduleSave {
    self.needsSave = YES;
    // A running timer also checkpoints continuous typing.
    if (self.saveTimer) return;
    __weak NPApp *app = self;
    self.saveTimer = [NSTimer scheduledTimerWithTimeInterval:0.35 repeats:NO block:^(NSTimer *timer) {
        app.saveTimer = nil;
        [app saveSessionShowingError:NO];
    }];
}

- (BOOL)saveSessionShowingError:(BOOL)showError {
    [self.saveTimer invalidate];
    self.saveTimer = nil;
    if (!self.needsSave) return YES;
    NSError *error = self.loadError;
    if (!error && [self.session writeToURL:self.sessionURL error:&error]) {
        self.needsSave = NO;
        self.saveWarning.hidden = YES;
        self.textCountAfterWarning.active = NO;
        return YES;
    }
    self.saveWarning.hidden = NO;
    self.textCountAfterWarning.active = YES;
    if (showError) {
        NSAlert *alert = [[NSAlert alloc] init];
        alert.messageText = @"Notepad couldn’t save your open tabs.";
        alert.informativeText = [NSString stringWithFormat:@"%@ You can keep the window open and save important tabs as text files.", error.localizedDescription ?: @"An error occurred."];
        [alert addButtonWithTitle:@"Keep Notepad Open"];
        [alert addButtonWithTitle:@"Close Anyway"];
        return [self runModal:alert] == NSAlertSecondButtonReturn;
    }
    return NO;
}

- (void)applicationDidBecomeActive:(NSNotification *)notification {
    [self updateWindowLevel];
}

- (void)applicationDidResignActive:(NSNotification *)notification {
    [self updateWindowLevel];
    NSWindow *dialog = NSApp.modalWindow;
    if (self.staysOnTop && self.openDialogs && dialog && self.window.visible) {
        // Both are at the normal level now, and the note can end up in front.
        [self.window orderWindow:NSWindowBelow relativeTo:dialog.windowNumber];
    }
    [self dismissNoteSearch];
    [self saveSessionShowingError:NO];
}

- (BOOL)windowShouldClose:(NSWindow *)window {
    [NSApp terminate:window];
    return NO;
}

- (NSApplicationTerminateReply)applicationShouldTerminate:(NSApplication *)sender {
    [self.window makeFirstResponder:nil];
    if ([self saveSessionShowingError:YES]) return NSTerminateNow;
    if (self.visibleNote) [self.window makeFirstResponder:self.editors[self.visibleNote.identifier].documentView];
    else if (self.featureOverview) [self.window makeFirstResponder:self.featureOverview.startWritingButton];
    else [self.settingsController focusSelectedCategory];
    return NSTerminateCancel;
}

- (BOOL)applicationShouldHandleReopen:(NSApplication *)app hasVisibleWindows:(BOOL)visible {
    if (!visible) [self.window makeKeyAndOrderFront:nil];
    return YES;
}

- (void)showError:(NSError *)error title:(NSString *)title {
    NSAlert *alert = [[NSAlert alloc] init];
    alert.messageText = title;
    alert.informativeText = error.localizedDescription ?: @"An error occurred.";
    [alert addButtonWithTitle:@"OK"];
    [self runModal:alert];
}

- (void)openFiles:(id)sender {
    NSOpenPanel *panel = NSOpenPanel.openPanel;
    panel.canChooseDirectories = NO;
    panel.allowsMultipleSelection = YES;
    panel.message = @"Choose plain-text files to open in tabs.";
    if ([self runModal:panel] != NSModalResponseOK) return;
    for (NSURL *url in panel.URLs) [self openURL:url];
}

- (void)application:(NSApplication *)app openFiles:(NSArray<NSString *> *)filenames {
    if (!self.window) {
        [self.pendingOpenPaths addObjectsFromArray:filenames];
        return;
    }
    [self.window makeKeyAndOrderFront:nil];
    BOOL openedAll = YES;
    for (NSString *path in filenames) {
        if (![self openURL:[NSURL fileURLWithPath:path]]) openedAll = NO;
    }
    [app replyToOpenOrPrint:openedAll ? NSApplicationDelegateReplySuccess : NSApplicationDelegateReplyFailure];
}

- (BOOL)openURL:(NSURL *)url {
    NSURL *file = url.URLByResolvingSymlinksInPath;
    NPNote *existingNote = nil;
    for (NPNote *note in self.session.notes) {
        if ([note.filePath isEqualToString:file.path]) {
            if (note.dirty) {
                [self selectNote:note];
                return YES;
            }
            existingNote = note;
            break;
        }
    }
    NSError *error = nil;
    NPNote *note = existingNote ?: [[NPNote alloc] init];
    NPFileReadResult result = [note readFileFromURL:file error:&error];
    if (result == NPFileReadFailed) {
        [self showError:error title:[NSString stringWithFormat:@"Couldn’t open %@.", file.lastPathComponent]];
        return NO;
    }
    if (existingNote) {
        if (result == NPFileReadUpdated) {
            if (self.visibleNote == note) [self.window makeFirstResponder:nil];
            [self.editors[note.identifier] removeFromSuperview];
            [self.editors removeObjectForKey:note.identifier];
            self.needsSave = YES;
        }
        [self selectNote:note];
        if (result == NPFileReadUpdated) [self saveSessionShowingError:NO];
        return YES;
    }
    NPNote *placeholder = self.session.notes.firstObject;
    if (self.session.notes.count == 1 && !placeholder.filePath && !placeholder.customTitle &&
        placeholder.text.length == 0 && placeholder.formatting.count == 0) {
        [self.session.notes removeAllObjects];
        [self.editors[placeholder.identifier] removeFromSuperview];
        [self.editors removeObjectForKey:placeholder.identifier];
    }
    [self.session.notes addObject:note];
    [self selectNote:note];
    [self saveSessionShowingError:NO];
    return YES;
}

- (void)saveFile:(id)sender {
    NPNote *note = self.visibleNote;
    if (!note) return;
    if (!note.filePath) {
        [self saveFileAs:sender];
        return;
    }
    if (!note.dirty) return;
    NSURL *url = [NSURL fileURLWithPath:note.filePath];
    NSDate *date = NPFileModificationDate(url);
    NSData *data = [NSData dataWithContentsOfURL:url];
    if (![note matchesFileSnapshotWithContents:data modificationDate:date]) {
        NSAlert *alert = [[NSAlert alloc] init];
        alert.messageText = note.fileContentDigest ? @"This file has changed on disk." :
            @"Notepad couldn’t verify the current file.";
        alert.informativeText = @"Save a copy to keep the current file, or replace it with the text in this tab.";
        [alert addButtonWithTitle:@"Save a Copy…"];
        [alert addButtonWithTitle:@"Cancel"];
        [alert addButtonWithTitle:@"Replace File"];
        NSModalResponse answer = [self runModal:alert];
        if (answer == NSAlertFirstButtonReturn) [self saveFileAs:sender];
        if (answer != NSAlertThirdButtonReturn) return;
    } else {
        [note adoptFileTextFormatIfNeededFromContents:data];
    }
    [self writeNote:note toURL:url];
}

- (void)saveFileAs:(id)sender {
    NPNote *note = self.visibleNote;
    if (!note) return;
    NSSavePanel *panel = NSSavePanel.savePanel;
    if (note.filePath) {
        NSURL *url = [NSURL fileURLWithPath:note.filePath];
        panel.directoryURL = url.URLByDeletingLastPathComponent;
        panel.nameFieldStringValue = url.lastPathComponent;
    } else {
        NSString *extension = NPHasMarkdownFormatting(note.formatting) ? @"md" : @"txt";
        panel.nameFieldStringValue = NPSuggestedFilename(self.suggestsFilenames ? note.text : @"", extension);
    }
    while ([self runModal:panel] == NSModalResponseOK) {
        NSURL *destination = [self.session saveDestinationForNote:note proposedURL:panel.URL];
        if (destination) {
            [self writeNote:note toURL:destination];
            return;
        }
        NSAlert *alert = [[NSAlert alloc] init];
        alert.messageText = [NSString stringWithFormat:@"“%@” is already open in another tab.", panel.URL.lastPathComponent];
        alert.informativeText = @"Choose a different name or folder to keep both notes.";
        [alert addButtonWithTitle:@"Choose Another Name…"];
        [alert addButtonWithTitle:@"Cancel"];
        if ([self runModal:alert] != NSAlertFirstButtonReturn) return;
    }
}

- (void)revealInFinder:(id)sender {
    NPNote *note = self.visibleNote;
    if (!note.filePath) return;
    NSURL *url = [note existingFileURL];
    if (!url) {
        // The file can be moved or deleted after the open menu enabled this command.
        NSError *error = [NSError errorWithDomain:NSCocoaErrorDomain code:NSFileNoSuchFileError
                                         userInfo:@{NSFilePathErrorKey: note.filePath}];
        [self showError:error title:[NSString stringWithFormat:@"Couldn’t reveal “%@” in Finder.",
                                     note.filePath.lastPathComponent]];
        return;
    }
    [NSWorkspace.sharedWorkspace activateFileViewerSelectingURLs:@[url]];
}

- (void)exportNotes:(id)sender {
    NSOpenPanel *panel = NSOpenPanel.openPanel;
    panel.canChooseFiles = NO;
    panel.canChooseDirectories = YES;
    panel.canCreateDirectories = YES;
    panel.message = @"Choose a folder for copies of your open notes.";
    panel.prompt = @"Export";
    if ([self runModal:panel] != NSModalResponseOK) return;

    NSArray<NPNote *> *notes = [self.session notesInTabOrderWithPinning:self.pinsTabs];
    NPNoteExport *result = NPExportNotes(notes, panel.URL, self.preferredMarkdownMode);
    NSAlert *alert = [[NSAlert alloc] init];
    alert.messageText = result.summary;
    if (result.skippedNotes.count) {
        NSScrollView *scroll = NSTextView.scrollableTextView;
        scroll.frame = NSMakeRect(0, 0, 360, 140);
        NSTextView *details = scroll.documentView;
        details.font = [NSFont systemFontOfSize:NSFont.systemFontSize];
        details.string = result.details;
        details.editable = NO;
        alert.accessoryView = scroll;
    }
    [alert addButtonWithTitle:@"OK"];
    [self runModal:alert];
}

- (void)writeNote:(NPNote *)note toURL:(NSURL *)url {
    NSError *error = nil;
    NSString *content = nil;
    BOOL markdownFile = NPPathUsesMarkdown(url.path);
    NPMarkdownTextMode mode = [note fileMarkdownModeWithPreferredMode:self.preferredMarkdownMode];
    NSData *data = [note fileContentsForURL:url preferredMode:self.preferredMarkdownMode savedText:&content error:&error];
    if (!data || ![data writeToURL:url options:NSDataWritingAtomic error:&error]) {
        [self showError:error title:@"Couldn’t save the text file."];
        return;
    }
    note.filePath = url.path;
    note.customTitle = nil;
    note.markdownMode = markdownFile ? mode : NPMarkdownFormatted;
    note.markdownSource = markdownFile && mode != NPMarkdownLiteralText ? content : nil;
    note.dirty = NO;
    [note recordFileSnapshotWithContents:data modificationDate:NPFileModificationDate(url)];
    [self.tabViews[note.identifier] displayNote:note selected:note == self.visibleNote];
    self.needsSave = YES;
    [self saveSessionShowingError:NO];
}
@end

int main(int argc, const char *argv[]) {
    @autoreleasepool {
        NSApplication *app = NSApplication.sharedApplication;
        [app setActivationPolicy:NSApplicationActivationPolicyRegular];
        __attribute__((objc_precise_lifetime)) NPApp *delegate = [[NPApp alloc] init];
        app.delegate = delegate;
        [delegate installMenus];
        [app run];
    }
    return 0;
}
