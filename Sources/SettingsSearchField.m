#import "SettingsSearchField.h"
#import "NotepadShortcuts.h"
#import <QuartzCore/QuartzCore.h>

static const CGFloat SearchHeight = 28;
static const CGFloat SearchCornerRadius = 8;
static const CGFloat SearchInset = 9;
static const CGFloat SearchSymbolSize = 11;
static const CGFloat SearchSymbolSpacing = 7;

static NSColor *SearchGray(CGFloat light, CGFloat dark) {
    return [NSColor colorWithName:nil dynamicProvider:^NSColor *(NSAppearance *appearance) {
        BOOL dim = [[appearance bestMatchFromAppearancesWithNames:@[NSAppearanceNameAqua, NSAppearanceNameDarkAqua]]
                    isEqualToString:NSAppearanceNameDarkAqua];
        return [NSColor colorWithWhite:dim ? dark : light alpha:1];
    }];
}

static NSImage *SearchSymbol(NSString *name, NSFontWeight weight, NSColor *color) {
    NSImage *image = [NSImage imageWithSystemSymbolName:name accessibilityDescription:nil];
    NSImageSymbolConfiguration *base = [NSImageSymbolConfiguration configurationWithPointSize:SearchSymbolSize weight:weight];
    NSImageSymbolConfiguration *palette = [NSImageSymbolConfiguration configurationWithPaletteColors:@[color]];
    image = [image imageWithSymbolConfiguration:[base configurationByApplyingConfiguration:palette]];
    image.template = NO;
    return image;
}

@interface NPSettingsSearchFieldCell : NSSearchFieldCell
@end

@implementation NPSettingsSearchFieldCell

// Keep AppKit's bezeled search layout and tracking while drawing our own frame.
- (void)drawWithFrame:(NSRect)frame inView:(NSView *)controlView {
    [self drawInteriorWithFrame:frame inView:controlView];
}

- (NSRect)searchTextRectForBounds:(NSRect)bounds {
    NSRect rect = [super searchTextRectForBounds:bounds];
    CGFloat left = SearchInset + SearchSymbolSize + SearchSymbolSpacing;
    CGFloat right = SearchInset + SearchSymbolSize + SearchSymbolSpacing;
    rect.origin.x = NSMinX(bounds) + left;
    rect.size.width = MAX(0, NSWidth(bounds) - left - right);
    return rect;
}

- (NSRect)cancelButtonRectForBounds:(NSRect)bounds {
    const CGFloat hitWidth = 19;
    CGFloat centerX = NSMaxX(bounds) - SearchInset - SearchSymbolSize / 2;
    return NSMakeRect(centerX - hitWidth / 2, NSMinY(bounds), hitWidth, NSHeight(bounds));
}

@end

@implementation NPSettingsSearchField {
    NSImage *_magnifier;
    NSAttributedString *_shortcutHint;
    NSColor *_groundColor;
    NSColor *_borderColor;
}

+ (Class)cellClass { return NPSettingsSearchFieldCell.class; }

- (instancetype)initWithFrame:(NSRect)frame {
    self = [super initWithFrame:frame];
    if (!self) return nil;

    self.bordered = NO;
    self.bezeled = YES;
    self.drawsBackground = NO;
    self.focusRingType = NSFocusRingTypeNone;
    self.controlSize = NSControlSizeSmall;
    self.font = [NSFont systemFontOfSize:12.5];
    self.textColor = SearchGray(0.09, 0.93);
    self.accessibilityLabel = @"Find a setting";

    NSColor *muted = SearchGray(0.55, 0.58);
    NSColor *hintColor = SearchGray(0.41, 0.63);
    self.placeholderAttributedString = [[NSAttributedString alloc] initWithString:@"Find a setting" attributes:@{
        NSFontAttributeName: self.font,
        NSForegroundColorAttributeName: hintColor,
    }];

    [self shortcutsDidChange:nil];
    [NSNotificationCenter.defaultCenter addObserver:self selector:@selector(shortcutsDidChange:)
                                                name:NPShortcutsDidChangeNotification
                                              object:NSUserDefaults.standardUserDefaults];
    _magnifier = SearchSymbol(@"magnifyingglass", NSFontWeightMedium, muted);

    NSSearchFieldCell *cell = (NSSearchFieldCell *)self.cell;
    cell.searchButtonCell = nil;
    cell.cancelButtonCell.image = SearchSymbol(@"xmark.circle.fill", NSFontWeightRegular, SearchGray(0.83, 0.32));

    _groundColor = SearchGray(1, 0.11);
    _borderColor = SearchGray(0.91, 0.20);
    self.wantsLayer = YES;
    self.layer.cornerRadius = SearchCornerRadius;
    self.layer.cornerCurve = kCACornerCurveContinuous;
    self.layer.borderWidth = 1;
    [self updateChromeColors];
    return self;
}

- (void)shortcutsDidChange:(NSNotification *)notification {
    NSFont *font = [NSFont systemFontOfSize:10.5];
    NSFontDescriptor *rounded = [font.fontDescriptor fontDescriptorWithDesign:NSFontDescriptorSystemDesignRounded];
    if (rounded) font = [NSFont fontWithDescriptor:rounded size:10.5] ?: font;
    NSString *binding = NPShortcutDisplayString(NPShortcutWithIdentifier(@"find"), NSUserDefaults.standardUserDefaults);
    _shortcutHint = [[NSAttributedString alloc] initWithString:binding attributes:@{
        NSFontAttributeName: font,
        NSForegroundColorAttributeName: SearchGray(0.41, 0.63),
    }];
    self.needsDisplay = YES;
}

- (NSSize)intrinsicContentSize { return NSMakeSize(NSViewNoIntrinsicMetric, SearchHeight); }

- (NSEdgeInsets)alignmentRectInsets { return NSEdgeInsetsMake(0, 0, 0, 0); }

- (void)viewDidChangeEffectiveAppearance {
    [super viewDidChangeEffectiveAppearance];
    [self updateChromeColors];
}

- (void)updateChromeColors {
    [self.effectiveAppearance performAsCurrentDrawingAppearance:^{
        self.layer.backgroundColor = self->_groundColor.CGColor;
        self.layer.borderColor = self->_borderColor.CGColor;
    }];
    self.needsDisplay = YES;
}

- (void)setStringValue:(NSString *)stringValue {
    [super setStringValue:stringValue];
    self.needsDisplay = YES;
}

- (void)textDidChange:(NSNotification *)notification {
    [super textDidChange:notification];
    self.needsDisplay = YES;
}

- (void)drawRect:(NSRect)dirtyRect {
    [super drawRect:dirtyRect];
    NSSize size = _magnifier.size;
    NSRect icon = NSMakeRect(NSMinX(self.bounds) + SearchInset, NSMidY(self.bounds) - size.height / 2, size.width, size.height);
    [_magnifier drawInRect:icon fromRect:NSZeroRect operation:NSCompositingOperationSourceOver
                  fraction:1 respectFlipped:YES hints:nil];

    NSString *value = self.currentEditor ? self.currentEditor.string : self.stringValue;
    if (value.length == 0) {
        NSSize hint = _shortcutHint.size;
        [_shortcutHint drawAtPoint:NSMakePoint(NSMaxX(self.bounds) - SearchInset - hint.width,
                                               NSMidY(self.bounds) - hint.height / 2)];
    }
}

@end
