#import <AppKit/AppKit.h>

NS_ASSUME_NONNULL_BEGIN

@class SPUUpdater;

typedef NS_ENUM(NSInteger, NPTheme) {
    NPThemeSystem,
    NPThemeLight,
    NPThemeDark,
    NPThemePaper,
};

typedef NS_ENUM(NSInteger, NPFontChoice) {
    NPFontComicSans,
    NPFontSystem,
    NPFontMonospaced,
};

extern NSString *const NPThemeDefaultsKey;
extern NSString *const NPCustomThemeEnabledDefaultsKey;
extern NSString *const NPCustomThemeBackgroundDefaultsKey;
extern NSString *const NPCustomThemeTextDefaultsKey;
extern NSString *const NPEditorTransparencyDefaultsKey;
extern NSString *const NPTextSizeDefaultsKey;
extern NSString *const NPFontDefaultsKey;
extern NSString *const NPMarkdownDefaultsKey;
extern NSString *const NPCheckboxesDefaultsKey;
extern NSString *const NPSortCompletedDefaultsKey;
extern NSString *const NPReorderChecklistItemsDefaultsKey;
extern NSString *const NPRestoreTabsDefaultsKey;
extern NSString *const NPAlwaysShowTabsDefaultsKey;
extern NSString *const NPAutoHideTabsDefaultsKey;
extern NSString *const NPShowTabsInSidebarDefaultsKey;
extern NSString *const NPDragToReorderTabsDefaultsKey;
extern NSString *const NPPinTabsDefaultsKey;
extern NSString *const NPSearchAcrossNotesDefaultsKey;
extern NSString *const NPSpellCheckDefaultsKey;
extern NSString *const NPClickablePastedURLsDefaultsKey;
extern NSString *const NPKanbanEnabledDefaultsKey;

void NPRegisterSettingsDefaults(NSUserDefaults *defaults);
NSColor *NPCustomThemeBackgroundColor(NSUserDefaults *defaults);
NSColor *NPCustomThemeTextColor(NSUserDefaults *defaults);
NSColor * _Nullable NPReadableThemeTextColor(NSColor * _Nullable ink, NSColor * _Nullable canvas,
                                             CGFloat transparency);
CGFloat NPEditorTransparency(NSUserDefaults *defaults);
// nil selects Monospaced, an empty name selects System, and other names identify an installed face.
NSString * _Nullable NPPreferredEditorFontName(NSUserDefaults *defaults);

@interface NPSettingsViewController : NSViewController
- (instancetype)initWithDefaults:(NSUserDefaults *)defaults
                 settingsChanged:(void (^)(void))settingsChanged
                 wordWrapChanged:(void (^)(BOOL))wordWrapChanged;
- (void)bindAutomaticUpdateChecksToUpdater:(SPUUpdater *)updater;
- (void)refreshWithWordWrap:(BOOL)wordWrap;
- (void)focusSearch;
- (void)focusSelectedCategory;
@end

NS_ASSUME_NONNULL_END
