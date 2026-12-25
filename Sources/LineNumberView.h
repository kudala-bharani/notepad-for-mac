#import <AppKit/AppKit.h>

NS_ASSUME_NONNULL_BEGIN

// The location where each line starts, including an empty line at the end.
NSArray<NSNumber *> *NPLineStarts(NSString *text);

// Numbers the lines of a scroll view's NPLiveEditor.
@interface NPLineNumberView : NSRulerView
- (void)refresh;
// Reports lines near the rectangle, both in the editor's coordinates.
- (void)enumerateLinesInRect:(NSRect)rect usingBlock:(void (NS_NOESCAPE ^)(NSUInteger number, CGFloat baseline))block;
@end

@interface NPEditorScrollView : NSScrollView
@property (nonatomic) BOOL showsLineNumbers;
@end

NS_ASSUME_NONNULL_END
