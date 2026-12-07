#import "WindowCursor.h"

BOOL NPWindowPointUsesArrowCursor(NSWindow *window, NSPoint windowPoint) {
    NSView *contentView = window.contentView;
    // Hit the window frame so native title-bar controls participate as well as the content.
    NSView *frameView = contentView.superview ?: contentView;
    NSView *parent = frameView.superview;
    NSPoint hitPoint = parent ? [parent convertPoint:windowPoint fromView:nil] : windowPoint;
    for (NSView *hit = [frameView hitTest:hitPoint]; hit; hit = hit.superview) {
        if ([hit conformsToProtocol:@protocol(NPArrowCursorRegion)]) return YES;
    }
    return NO;
}

@implementation NPWindow

- (void)sendEvent:(NSEvent *)event {
    [super sendEvent:event];
    switch (event.type) {
        case NSEventTypeMouseMoved:
        case NSEventTypeMouseEntered:
        case NSEventTypeMouseExited:
        case NSEventTypeCursorUpdate:
        case NSEventTypeScrollWheel:
            // AppKit may dispatch an overlapping editor's cursor update first.
            if (self.isKeyWindow && NPWindowPointUsesArrowCursor(self, event.locationInWindow)) {
                [NSCursor.arrowCursor set];
            }
            break;
        default:
            break;
    }
}

@end
