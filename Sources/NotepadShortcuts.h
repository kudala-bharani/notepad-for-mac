#import <AppKit/AppKit.h>

NS_ASSUME_NONNULL_BEGIN

extern NSNotificationName const NPShortcutsDidChangeNotification;

@interface NPShortcut : NSObject
@property (nonatomic, copy, readonly) NSString *identifier;
@property (nonatomic, copy, readonly) NSString *title;
@property (nonatomic, copy, readonly) NSString *group;
@property (nonatomic, readonly) BOOL customizable;
@end

NSArray<NPShortcut *> *NPShortcuts(void);
NPShortcut * _Nullable NPShortcutWithIdentifier(NSString *identifier);
NSString *NPShortcutDisplayString(NPShortcut *shortcut, NSUserDefaults *defaults);
BOOL NPShortcutIsCustomized(NPShortcut *shortcut, NSUserDefaults *defaults);
BOOL NPSetShortcutFromEvent(NPShortcut *shortcut, NSEvent *event, NSUserDefaults *defaults,
                            NSString * _Nullable * _Nullable problem);
BOOL NPSetShortcut(NPShortcut *shortcut, NSString *key, NSEventModifierFlags modifiers, NSUserDefaults *defaults,
                   NSString * _Nullable * _Nullable problem);
BOOL NPResetShortcut(NPShortcut *shortcut, NSUserDefaults *defaults, NSString * _Nullable * _Nullable problem);
void NPResetAllShortcuts(NSUserDefaults *defaults);
void NPApplyShortcutToMenuItem(NSMenuItem *item, NPShortcut *shortcut, NSUserDefaults *defaults, BOOL alternate);

NS_ASSUME_NONNULL_END
