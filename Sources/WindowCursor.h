#import <AppKit/AppKit.h>

NS_ASSUME_NONNULL_BEGIN

@protocol NPArrowCursorRegion <NSObject>
@end

BOOL NPWindowPointUsesArrowCursor(NSWindow * _Nullable window, NSPoint windowPoint);

@interface NPWindow : NSWindow
@end

NS_ASSUME_NONNULL_END
