#import <AppKit/AppKit.h>

static inline BOOL NPAppearanceIsDark(NSAppearance *appearance) {
    return [[appearance bestMatchFromAppearancesWithNames:@[NSAppearanceNameAqua, NSAppearanceNameDarkAqua]]
            isEqualToString:NSAppearanceNameDarkAqua];
}

static inline NSColor *NPAppearanceGray(CGFloat light, CGFloat dark) {
    return [NSColor colorWithName:nil dynamicProvider:^NSColor *(NSAppearance *appearance) {
        CGFloat gray = NPAppearanceIsDark(appearance) ? dark : light;
        return [NSColor colorWithSRGBRed:gray green:gray blue:gray alpha:1];
    }];
}
