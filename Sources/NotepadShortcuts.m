#import "NotepadShortcuts.h"

NSNotificationName const NPShortcutsDidChangeNotification = @"NPShortcutsDidChange";

static NSString *const NPShortcutOverridesKey = @"NotepadShortcutOverrides";
static NSEventModifierFlags const NPShortcutModifiers = NSEventModifierFlagCommand |
    NSEventModifierFlagControl | NSEventModifierFlagOption | NSEventModifierFlagShift;

@interface NPShortcut ()
@property (nonatomic, copy, readwrite) NSString *identifier;
@property (nonatomic, copy, readwrite) NSString *title;
@property (nonatomic, copy, readwrite) NSString *group;
@property (nonatomic, readwrite) BOOL customizable;
@property (nonatomic, copy) NSString *key;
@property (nonatomic) NSEventModifierFlags modifiers;
@property (nonatomic, copy, nullable) NSString *alternate;
@property (nonatomic, copy, nullable) NSString *contextHint;
@end

@implementation NPShortcut
@end

static NPShortcut *Shortcut(NSString *identifier, NSString *title, NSString *group, NSString *key,
                            NSEventModifierFlags modifiers, BOOL customizable) {
    NPShortcut *shortcut = [NPShortcut new];
    shortcut.identifier = identifier;
    shortcut.title = title;
    shortcut.group = group;
    shortcut.key = key;
    shortcut.modifiers = modifiers;
    shortcut.customizable = customizable;
    return shortcut;
}

static NPShortcut *ContextShortcut(NSString *identifier, NSString *title, NSString *hint) {
    NPShortcut *shortcut = Shortcut(identifier, title, @"Navigation", @"", 0, NO);
    shortcut.contextHint = hint;
    return shortcut;
}

NSArray<NPShortcut *> *NPShortcuts(void) {
    static NSArray<NPShortcut *> *shortcuts;
    static dispatch_once_t once;
    dispatch_once(&once, ^{
        NSEventModifierFlags cmd = NSEventModifierFlagCommand;
        NSEventModifierFlags shift = NSEventModifierFlagShift;
        NSEventModifierFlags opt = NSEventModifierFlagOption;
        NSEventModifierFlags ctrl = NSEventModifierFlagControl;
        NPShortcut *increase = Shortcut(@"increase-text-size", @"Increase Text Size", @"View", @"=", cmd, YES);
        increase.alternate = @"+";
        shortcuts = @[
            Shortcut(@"settings", @"Open Settings", @"Notepad", @",", cmd, YES),
            Shortcut(@"hide", @"Hide Notepad", @"Notepad", @"h", cmd, NO),
            Shortcut(@"hide-others", @"Hide Other Apps", @"Notepad", @"h", cmd | opt, NO),
            Shortcut(@"quit", @"Quit Notepad", @"Notepad", @"q", cmd, NO),
            Shortcut(@"new-tab", @"New Tab", @"File", @"t", cmd, YES),
            Shortcut(@"new", @"New Tab (Alternate)", @"File", @"n", cmd, YES),
            Shortcut(@"open", @"Open File", @"File", @"o", cmd, YES),
            Shortcut(@"save", @"Save", @"File", @"s", cmd, YES),
            Shortcut(@"save-as", @"Save As", @"File", @"s", cmd | shift, YES),
            Shortcut(@"reveal-in-finder", @"Reveal in Finder", @"File", @"", 0, YES),
            Shortcut(@"export-notes", @"Export All Open Notes", @"File", @"", 0, YES),
            Shortcut(@"close-tab", @"Close Tab", @"File", @"w", cmd, YES),
            Shortcut(@"reopen-tab", @"Reopen Closed Tab", @"File", @"t", cmd | shift, YES),
            Shortcut(@"restore-tabs", @"Restore Saved Tabs", @"File", @"", 0, YES),
            Shortcut(@"close-window", @"Close Window", @"File", @"w", cmd | shift, YES),
            Shortcut(@"undo", @"Undo", @"Edit", @"z", cmd, YES),
            Shortcut(@"redo", @"Redo", @"Edit", @"z", cmd | shift, YES),
            Shortcut(@"cut", @"Cut", @"Edit", @"x", cmd, YES),
            Shortcut(@"copy", @"Copy", @"Edit", @"c", cmd, YES),
            Shortcut(@"copy-markdown", @"Copy as Markdown", @"Edit", @"", 0, YES),
            Shortcut(@"paste", @"Paste", @"Edit", @"v", cmd, YES),
            Shortcut(@"paste-markdown", @"Paste as Markdown", @"Edit", @"v", cmd | opt | shift, YES),
            Shortcut(@"select-all", @"Select All", @"Edit", @"a", cmd, YES),
            Shortcut(@"insert-date-time", @"Insert Date and Time", @"Edit", @"", 0, YES),
            Shortcut(@"find", @"Find or Search Across Notes", @"Find", @"f", cmd, YES),
            Shortcut(@"find-current-note", @"Find in Current Note", @"Find", @"f", cmd | shift, YES),
            Shortcut(@"find-next", @"Find Next", @"Find", @"g", cmd, YES),
            Shortcut(@"find-previous", @"Find Previous", @"Find", @"g", cmd | shift, YES),
            Shortcut(@"bold", @"Bold", @"Format", @"b", cmd, YES),
            Shortcut(@"italic", @"Italic", @"Format", @"i", cmd, YES),
            Shortcut(@"strikethrough", @"Strikethrough", @"Format", @"", 0, YES),
            Shortcut(@"toggle-checkbox", @"Toggle Checkbox", @"Format", @"", 0, YES),
            Shortcut(@"keep-tabs-visible", @"Keep Tabs Visible", @"View", @"t", cmd | opt, YES),
            Shortcut(@"kanban", @"Open Kanban Board", @"View", @"", 0, YES),
            increase,
            Shortcut(@"decrease-text-size", @"Decrease Text Size", @"View", @"-", cmd, YES),
            Shortcut(@"actual-text-size", @"Reset Text Size", @"View", @"0", cmd, YES),
            Shortcut(@"minimize", @"Minimize Window", @"Window", @"m", cmd, NO),
            Shortcut(@"always-on-top", @"Always on Top", @"Window", @"", 0, YES),
            Shortcut(@"next-tab", @"Select Next Tab", @"Window", @"\t", ctrl, YES),
            Shortcut(@"previous-tab", @"Select Previous Tab", @"Window", @"\t", ctrl | shift, YES),
            Shortcut(@"move-tab-earlier", @"Move Tab Earlier", @"Window", @"", 0, YES),
            Shortcut(@"move-tab-later", @"Move Tab Later", @"Window", @"", 0, YES),
            Shortcut(@"pin-tab", @"Pin or Unpin Tab", @"Window", @"", 0, YES),
            ContextShortcut(@"move-search-selection", @"Move Through Note Search Results", @"↑ / ↓"),
            ContextShortcut(@"open-search-selection", @"Open Selected Note Search Result", @"Return"),
            ContextShortcut(@"cancel", @"Dismiss Search or Cancel a Tab Drag", @"Esc"),
        ];
    });
    return shortcuts;
}

NPShortcut *NPShortcutWithIdentifier(NSString *identifier) {
    for (NPShortcut *shortcut in NPShortcuts()) {
        if ([shortcut.identifier isEqualToString:identifier]) return shortcut;
    }
    return nil;
}

static BOOL IsFunctionKey(unichar character) {
    return character >= NSF1FunctionKey && character <= NSF20FunctionKey;
}

static NSString *CanonicalShortcutKey(NSString *key) {
    return [key.precomposedStringWithCanonicalMapping lowercaseString];
}

static BOOL IsSupportedKey(NSString *key) {
    if (key.length != 1) return NO;
    unichar character = [key characterAtIndex:0];
    return character == '\t' || character == '\r' || character == '\x7f' ||
        (character >= ' ' && character <= '~') ||
        [NSCharacterSet.letterCharacterSet characterIsMember:character] ||
        IsFunctionKey(character) ||
        character == NSUpArrowFunctionKey || character == NSDownArrowFunctionKey ||
        character == NSLeftArrowFunctionKey || character == NSRightArrowFunctionKey ||
        character == NSPageUpFunctionKey || character == NSPageDownFunctionKey ||
        character == NSHomeFunctionKey || character == NSEndFunctionKey ||
        character == NSDeleteFunctionKey;
}

static BOOL IsReservedCombination(NSString *key, NSEventModifierFlags modifiers) {
    if ((modifiers & NSEventModifierFlagCommand) && [key isEqualToString:@"\t"]) return YES;
    if (modifiers == NSEventModifierFlagCommand ||
        modifiers == (NSEventModifierFlagCommand | NSEventModifierFlagOption)) {
        if ([key isEqualToString:@" "]) return YES;
    }
    if (modifiers == NSEventModifierFlagControl &&
        [@"abdefhknoptvy" containsString:key]) return YES;
    return NO;
}

static BOOL UsableBinding(NSString *key, NSEventModifierFlags modifiers) {
    return IsSupportedKey(key) &&
        (modifiers & (NSEventModifierFlagCommand | NSEventModifierFlagControl)) &&
        !IsReservedCombination(key, modifiers);
}

static NSDictionary *Binding(NSString *key, NSEventModifierFlags modifiers) {
    return @{@"key": key, @"modifiers": @(modifiers)};
}

static NSArray<NSDictionary *> *EffectiveBindings(NPShortcut *shortcut, NSDictionary *overrides) {
    NSDictionary *custom = overrides[shortcut.identifier];
    if (custom) return @[custom];
    if (!shortcut.key.length) return @[];
    if (shortcut.alternate) {
        return @[Binding(shortcut.key, shortcut.modifiers), Binding(shortcut.alternate, shortcut.modifiers)];
    }
    return @[Binding(shortcut.key, shortcut.modifiers)];
}

static BOOL BindingsMatch(NSDictionary *first, NSDictionary *second) {
    NSString *key = first[@"key"];
    if (![key isEqualToString:second[@"key"]]) return NO;
    NSEventModifierFlags a = [first[@"modifiers"] unsignedIntegerValue];
    NSEventModifierFlags b = [second[@"modifiers"] unsignedIntegerValue];
    // AppKit matches the printable plus key with or without the Shift needed to type it.
    if ([key isEqualToString:@"+"]) {
        a &= ~NSEventModifierFlagShift;
        b &= ~NSEventModifierFlagShift;
    }
    return a == b;
}

static NPShortcut *ConflictingShortcut(NPShortcut *shortcut, NSDictionary *overrides) {
    for (NSDictionary *binding in EffectiveBindings(shortcut, overrides)) {
        for (NPShortcut *other in NPShortcuts()) {
            if (other == shortcut) continue;
            for (NSDictionary *candidate in EffectiveBindings(other, overrides)) {
                if (BindingsMatch(binding, candidate)) return other;
            }
        }
    }
    return nil;
}

static NSDictionary *ValidOverrides(NSUserDefaults *defaults) {
    NSDictionary *stored = [defaults dictionaryForKey:NPShortcutOverridesKey];
    if (!stored.count) return @{};
    NSMutableDictionary *valid = [NSMutableDictionary dictionary];
    for (NPShortcut *shortcut in NPShortcuts()) {
        id binding = stored[shortcut.identifier];
        if (!shortcut.customizable || ![binding isKindOfClass:NSDictionary.class]) continue;
        id key = binding[@"key"];
        id modifiers = binding[@"modifiers"];
        if (![key isKindOfClass:NSString.class] || ![modifiers isKindOfClass:NSNumber.class]) continue;
        NSString *normalizedKey = CanonicalShortcutKey(key);
        NSEventModifierFlags mask = [modifiers unsignedIntegerValue];
        if (mask == (mask & NPShortcutModifiers) && UsableBinding(normalizedKey, mask)) {
            valid[shortcut.identifier] = Binding(normalizedKey, mask);
        }
    }
    // A preference changed outside Notepad must not create ambiguous menu commands.
    for (NSString *identifier in valid) {
        if (ConflictingShortcut(NPShortcutWithIdentifier(identifier), valid)) return @{};
    }
    return valid;
}

static BOOL ReportProblem(NSString **problem, NSString *message) {
    if (problem) *problem = message;
    return NO;
}

static BOOL SaveOverrides(NPShortcut *shortcut, NSMutableDictionary *overrides,
                          NSUserDefaults *defaults, NSString **problem) {
    NPShortcut *conflict = ConflictingShortcut(shortcut, overrides);
    if (conflict) {
        return ReportProblem(problem, [NSString stringWithFormat:@"This shortcut is already used by %@.", conflict.title]);
    }
    if (overrides.count) [defaults setObject:overrides forKey:NPShortcutOverridesKey];
    else [defaults removeObjectForKey:NPShortcutOverridesKey];
    [NSNotificationCenter.defaultCenter postNotificationName:NPShortcutsDidChangeNotification object:defaults];
    return YES;
}

BOOL NPSetShortcut(NPShortcut *shortcut, NSString *key, NSEventModifierFlags modifiers,
                   NSUserDefaults *defaults, NSString **problem) {
    if (!shortcut.customizable) return ReportProblem(problem, @"This shortcut is fixed.");
    NSString *normalizedKey = CanonicalShortcutKey(key);
    modifiers &= NPShortcutModifiers;
    if (!(modifiers & (NSEventModifierFlagCommand | NSEventModifierFlagControl))) {
        return ReportProblem(problem, @"Use Command or Control with another key.");
    }
    if (!IsSupportedKey(normalizedKey)) return ReportProblem(problem, @"Choose a single supported key.");
    if (IsReservedCombination(normalizedKey, modifiers)) {
        return ReportProblem(problem, @"This shortcut is reserved by macOS.");
    }
    if ([normalizedKey isEqualToString:shortcut.key] && modifiers == shortcut.modifiers) {
        return NPResetShortcut(shortcut, defaults, problem);
    }
    NSMutableDictionary *overrides = [ValidOverrides(defaults) mutableCopy];
    overrides[shortcut.identifier] = Binding(normalizedKey, modifiers);
    return SaveOverrides(shortcut, overrides, defaults, problem);
}

BOOL NPSetShortcutFromEvent(NPShortcut *shortcut, NSEvent *event, NSUserDefaults *defaults, NSString **problem) {
    NSString *key = event.charactersIgnoringModifiers ?: @"";
    NSEventModifierFlags modifiers = event.modifierFlags;
    if ([key isEqualToString:@"\x19"]) {
        key = @"\t";
        modifiers |= NSEventModifierFlagShift;
    }
    return NPSetShortcut(shortcut, key, modifiers, defaults, problem);
}

BOOL NPResetShortcut(NPShortcut *shortcut, NSUserDefaults *defaults, NSString **problem) {
    if (!shortcut.customizable) return ReportProblem(problem, @"This shortcut is fixed.");
    NSMutableDictionary *overrides = [ValidOverrides(defaults) mutableCopy];
    [overrides removeObjectForKey:shortcut.identifier];
    return SaveOverrides(shortcut, overrides, defaults, problem);
}

void NPResetAllShortcuts(NSUserDefaults *defaults) {
    [defaults removeObjectForKey:NPShortcutOverridesKey];
    [NSNotificationCenter.defaultCenter postNotificationName:NPShortcutsDidChangeNotification object:defaults];
}

BOOL NPShortcutIsCustomized(NPShortcut *shortcut, NSUserDefaults *defaults) {
    return ValidOverrides(defaults)[shortcut.identifier] != nil;
}

static NSString *DisplayKey(NSString *key) {
    unichar character = [key characterAtIndex:0];
    if (IsFunctionKey(character)) {
        return [NSString stringWithFormat:@"F%d", character - NSF1FunctionKey + 1];
    }
    switch (character) {
        case '\t': return @"Tab";
        case '\r': return @"Return";
        case ' ': return @"Space";
        case '-': return @"−";
        case '\x7f': return @"⌫";
        case NSDeleteFunctionKey: return @"⌦";
        case NSUpArrowFunctionKey: return @"↑";
        case NSDownArrowFunctionKey: return @"↓";
        case NSLeftArrowFunctionKey: return @"←";
        case NSRightArrowFunctionKey: return @"→";
        case NSPageUpFunctionKey: return @"Page Up";
        case NSPageDownFunctionKey: return @"Page Down";
        case NSHomeFunctionKey: return @"Home";
        case NSEndFunctionKey: return @"End";
        default: return key.uppercaseString;
    }
}

NSString *NPShortcutDisplayString(NPShortcut *shortcut, NSUserDefaults *defaults) {
    if (shortcut.contextHint) return shortcut.contextHint;
    NSMutableArray<NSString *> *bindings = [NSMutableArray array];
    for (NSDictionary *binding in EffectiveBindings(shortcut, ValidOverrides(defaults))) {
        NSEventModifierFlags modifiers = [binding[@"modifiers"] unsignedIntegerValue];
        NSMutableString *display = [NSMutableString string];
        if (modifiers & NSEventModifierFlagControl) [display appendString:@"⌃"];
        if (modifiers & NSEventModifierFlagOption) [display appendString:@"⌥"];
        if (modifiers & NSEventModifierFlagShift) [display appendString:@"⇧"];
        if (modifiers & NSEventModifierFlagCommand) [display appendString:@"⌘"];
        [display appendString:DisplayKey(binding[@"key"])];
        [bindings addObject:display];
    }
    return bindings.count ? [bindings componentsJoinedByString:@" / "] : @"Unassigned";
}

void NPApplyShortcutToMenuItem(NSMenuItem *item, NPShortcut *shortcut, NSUserDefaults *defaults, BOOL alternate) {
    NSArray<NSDictionary *> *bindings = EffectiveBindings(shortcut, ValidOverrides(defaults));
    NSUInteger index = alternate ? 1 : 0;
    NSDictionary *binding = index < bindings.count ? bindings[index] : nil;
    item.keyEquivalent = binding[@"key"] ?: @"";
    item.keyEquivalentModifierMask = [binding[@"modifiers"] unsignedIntegerValue];
}
