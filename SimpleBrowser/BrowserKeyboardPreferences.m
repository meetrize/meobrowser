#import "BrowserKeyboardPreferences.h"

NSNotificationName const BrowserKeyboardPreferencesDidChangeNotification =
    @"BrowserKeyboardPreferencesDidChangeNotification";

const unsigned short BrowserReloadShortcutDefaultKeyCode = 96; // F5
const unsigned short BrowserWindowVisibilityShortcutDefaultKeyCode = 23; // '5'
const NSEventModifierFlags BrowserWindowVisibilityShortcutDefaultModifierFlags =
    NSEventModifierFlagCommand | NSEventModifierFlagShift | NSEventModifierFlagOption;

static NSString * const kReloadKeyCodeKey = @"BrowserReloadShortcutKeyCode";
static NSString * const kReloadModifierFlagsKey = @"BrowserReloadShortcutModifierFlags";
static NSString * const kReloadEnabledKey = @"BrowserReloadShortcutEnabled";
static NSString * const kReloadGlyphKey = @"BrowserReloadShortcutGlyph";

static NSString * const kWindowVisibilityKeyCodeKey = @"BrowserWindowVisibilityShortcutKeyCode";
static NSString * const kWindowVisibilityModifierFlagsKey = @"BrowserWindowVisibilityShortcutModifierFlags";
static NSString * const kWindowVisibilityEnabledKey = @"BrowserWindowVisibilityShortcutEnabled";
static NSString * const kWindowVisibilityGlyphKey = @"BrowserWindowVisibilityShortcutGlyph";

@implementation BrowserKeyboardPreferences

+ (void)notifyChanged {
    [[NSNotificationCenter defaultCenter] postNotificationName:BrowserKeyboardPreferencesDidChangeNotification
                                                        object:nil];
}

+ (NSEventModifierFlags)normalizedModifierFlags:(NSEventModifierFlags)flags {
    return flags & (NSEventModifierFlagCommand | NSEventModifierFlagOption |
                    NSEventModifierFlagControl | NSEventModifierFlagShift);
}

+ (nullable NSString *)glyphFromEvent:(NSEvent *)event {
    NSString *chars = event.charactersIgnoringModifiers ?: @"";
    if (chars.length != 1) {
        return nil;
    }
    unichar c = [chars characterAtIndex:0];
    if (c >= 'a' && c <= 'z') {
        return chars.uppercaseString;
    }
    if ((c >= 'A' && c <= 'Z') || (c >= '0' && c <= '9')) {
        return chars.uppercaseString;
    }
    return nil;
}

+ (void)storeShortcutKeyCode:(unsigned short)keyCode
               modifierFlags:(NSEventModifierFlags)modifierFlags
                       glyph:(nullable NSString *)glyph
                 keyCodeKey:(NSString *)keyCodeKey
           modifierFlagsKey:(NSString *)modifierFlagsKey
                   glyphKey:(NSString *)glyphKey {
    NSUserDefaults *defaults = NSUserDefaults.standardUserDefaults;
    [defaults setInteger:keyCode forKey:keyCodeKey];
    [defaults setInteger:(NSInteger)[self normalizedModifierFlags:modifierFlags]
                  forKey:modifierFlagsKey];
    if (glyph.length > 0) {
        [defaults setObject:glyph forKey:glyphKey];
    } else {
        [defaults removeObjectForKey:glyphKey];
    }
    [self notifyChanged];
}

+ (void)resetShortcutKeys:(NSArray<NSString *> *)keys {
    NSUserDefaults *defaults = NSUserDefaults.standardUserDefaults;
    for (NSString *key in keys) {
        [defaults removeObjectForKey:key];
    }
    [self notifyChanged];
}

+ (unsigned short)reloadShortcutKeyCode {
    NSUserDefaults *defaults = NSUserDefaults.standardUserDefaults;
    if ([defaults objectForKey:kReloadKeyCodeKey] == nil) {
        return BrowserReloadShortcutDefaultKeyCode;
    }
    return (unsigned short)[defaults integerForKey:kReloadKeyCodeKey];
}

+ (NSEventModifierFlags)reloadShortcutModifierFlags {
    NSUserDefaults *defaults = NSUserDefaults.standardUserDefaults;
    if ([defaults objectForKey:kReloadModifierFlagsKey] == nil) {
        return 0;
    }
    return [self normalizedModifierFlags:(NSEventModifierFlags)[defaults integerForKey:kReloadModifierFlagsKey]];
}

+ (nullable NSString *)storedReloadGlyph {
    NSString *glyph = [NSUserDefaults.standardUserDefaults stringForKey:kReloadGlyphKey];
    return glyph.length > 0 ? glyph : nil;
}

+ (void)setReloadShortcutKeyCode:(unsigned short)keyCode
                   modifierFlags:(NSEventModifierFlags)modifierFlags {
    [self storeShortcutKeyCode:keyCode
                 modifierFlags:modifierFlags
                         glyph:nil
                   keyCodeKey:kReloadKeyCodeKey
             modifierFlagsKey:kReloadModifierFlagsKey
                     glyphKey:kReloadGlyphKey];
}

+ (void)setReloadShortcutKeyCode:(unsigned short)keyCode
                   modifierFlags:(NSEventModifierFlags)modifierFlags
                           glyph:(nullable NSString *)glyph {
    [self storeShortcutKeyCode:keyCode
                 modifierFlags:modifierFlags
                         glyph:glyph
                   keyCodeKey:kReloadKeyCodeKey
             modifierFlagsKey:kReloadModifierFlagsKey
                     glyphKey:kReloadGlyphKey];
}

+ (void)setReloadShortcutFromEvent:(NSEvent *)event {
    [self setReloadShortcutKeyCode:event.keyCode
                     modifierFlags:event.modifierFlags
                             glyph:[self glyphFromEvent:event]];
}

+ (void)resetReloadShortcutToDefault {
    [self resetShortcutKeys:@[kReloadKeyCodeKey, kReloadModifierFlagsKey, kReloadGlyphKey]];
}

+ (BOOL)reloadShortcutEnabled {
    NSUserDefaults *defaults = NSUserDefaults.standardUserDefaults;
    if ([defaults objectForKey:kReloadEnabledKey] == nil) {
        return YES;
    }
    return [defaults boolForKey:kReloadEnabledKey];
}

+ (void)setReloadShortcutEnabled:(BOOL)enabled {
    [NSUserDefaults.standardUserDefaults setBool:enabled forKey:kReloadEnabledKey];
    [self notifyChanged];
}

+ (BOOL)eventMatchesReloadShortcut:(NSEvent *)event {
    if (![self reloadShortcutEnabled]) {
        return NO;
    }
    if (event.type != NSEventTypeKeyDown) {
        return NO;
    }
    NSEventModifierFlags mods = [self normalizedModifierFlags:event.modifierFlags];
    return event.keyCode == [self reloadShortcutKeyCode]
        && mods == [self reloadShortcutModifierFlags];
}

+ (unsigned short)windowVisibilityShortcutKeyCode {
    NSUserDefaults *defaults = NSUserDefaults.standardUserDefaults;
    if ([defaults objectForKey:kWindowVisibilityKeyCodeKey] == nil) {
        return BrowserWindowVisibilityShortcutDefaultKeyCode;
    }
    return (unsigned short)[defaults integerForKey:kWindowVisibilityKeyCodeKey];
}

+ (NSEventModifierFlags)windowVisibilityShortcutModifierFlags {
    NSUserDefaults *defaults = NSUserDefaults.standardUserDefaults;
    if ([defaults objectForKey:kWindowVisibilityModifierFlagsKey] == nil) {
        return BrowserWindowVisibilityShortcutDefaultModifierFlags;
    }
    return [self normalizedModifierFlags:
            (NSEventModifierFlags)[defaults integerForKey:kWindowVisibilityModifierFlagsKey]];
}

+ (nullable NSString *)storedWindowVisibilityGlyph {
    NSUserDefaults *defaults = NSUserDefaults.standardUserDefaults;
    if ([defaults objectForKey:kWindowVisibilityGlyphKey] == nil &&
        [defaults objectForKey:kWindowVisibilityKeyCodeKey] == nil) {
        return @"5";
    }
    NSString *glyph = [defaults stringForKey:kWindowVisibilityGlyphKey];
    return glyph.length > 0 ? glyph : nil;
}

+ (void)setWindowVisibilityShortcutKeyCode:(unsigned short)keyCode
                             modifierFlags:(NSEventModifierFlags)modifierFlags {
    [self storeShortcutKeyCode:keyCode
                 modifierFlags:modifierFlags
                         glyph:nil
                   keyCodeKey:kWindowVisibilityKeyCodeKey
             modifierFlagsKey:kWindowVisibilityModifierFlagsKey
                     glyphKey:kWindowVisibilityGlyphKey];
}

+ (void)setWindowVisibilityShortcutKeyCode:(unsigned short)keyCode
                             modifierFlags:(NSEventModifierFlags)modifierFlags
                                     glyph:(nullable NSString *)glyph {
    [self storeShortcutKeyCode:keyCode
                 modifierFlags:modifierFlags
                         glyph:glyph
                   keyCodeKey:kWindowVisibilityKeyCodeKey
             modifierFlagsKey:kWindowVisibilityModifierFlagsKey
                     glyphKey:kWindowVisibilityGlyphKey];
}

+ (void)setWindowVisibilityShortcutFromEvent:(NSEvent *)event {
    [self setWindowVisibilityShortcutKeyCode:event.keyCode
                               modifierFlags:event.modifierFlags
                                       glyph:[self glyphFromEvent:event]];
}

+ (void)resetWindowVisibilityShortcutToDefault {
    [self resetShortcutKeys:@[
        kWindowVisibilityKeyCodeKey,
        kWindowVisibilityModifierFlagsKey,
        kWindowVisibilityGlyphKey
    ]];
}

+ (BOOL)windowVisibilityShortcutEnabled {
    NSUserDefaults *defaults = NSUserDefaults.standardUserDefaults;
    if ([defaults objectForKey:kWindowVisibilityEnabledKey] == nil) {
        return YES;
    }
    return [defaults boolForKey:kWindowVisibilityEnabledKey];
}

+ (void)setWindowVisibilityShortcutEnabled:(BOOL)enabled {
    [NSUserDefaults.standardUserDefaults setBool:enabled forKey:kWindowVisibilityEnabledKey];
    [self notifyChanged];
}

+ (BOOL)eventMatchesWindowVisibilityShortcut:(NSEvent *)event {
    if (![self windowVisibilityShortcutEnabled]) {
        return NO;
    }
    if (event.type != NSEventTypeKeyDown) {
        return NO;
    }
    NSEventModifierFlags mods = [self normalizedModifierFlags:event.modifierFlags];
    return event.keyCode == [self windowVisibilityShortcutKeyCode]
        && mods == [self windowVisibilityShortcutModifierFlags];
}

+ (NSString *)displayNameForKeyCode:(unsigned short)keyCode glyph:(nullable NSString *)glyph {
    static NSDictionary<NSNumber *, NSString *> *namedKeys;
    static dispatch_once_t onceToken;
    dispatch_once(&onceToken, ^{
        namedKeys = @{
            @122: @"F1", @120: @"F2", @99: @"F3", @118: @"F4",
            @96: @"F5", @97: @"F6", @98: @"F7", @100: @"F8",
            @101: @"F9", @109: @"F10", @103: @"F11", @111: @"F12",
            @53: @"Esc", @36: @"↩", @48: @"⇥", @49: @"空格",
            @51: @"⌫", @117: @"⌦",
            @123: @"←", @124: @"→", @125: @"↓", @126: @"↑",
        };
    });
    NSString *named = namedKeys[@(keyCode)];
    if (named) {
        return named;
    }
    if (glyph.length > 0) {
        return glyph;
    }
    return [NSString stringWithFormat:@"键%u", keyCode];
}

+ (NSString *)displayStringForKeyCode:(unsigned short)keyCode
                        modifierFlags:(NSEventModifierFlags)modifierFlags {
    return [self displayStringForKeyCode:keyCode modifierFlags:modifierFlags glyph:nil];
}

+ (NSString *)displayStringForKeyCode:(unsigned short)keyCode
                        modifierFlags:(NSEventModifierFlags)modifierFlags
                                glyph:(nullable NSString *)glyph {
    NSMutableString *result = [NSMutableString string];
    NSEventModifierFlags mods = [self normalizedModifierFlags:modifierFlags];
    if (mods & NSEventModifierFlagControl) {
        [result appendString:@"⌃"];
    }
    if (mods & NSEventModifierFlagOption) {
        [result appendString:@"⌥"];
    }
    if (mods & NSEventModifierFlagShift) {
        [result appendString:@"⇧"];
    }
    if (mods & NSEventModifierFlagCommand) {
        [result appendString:@"⌘"];
    }
    [result appendString:[self displayNameForKeyCode:keyCode glyph:glyph]];
    return [result copy];
}

+ (NSString *)displayStringForReloadShortcut {
    return [self displayStringForKeyCode:[self reloadShortcutKeyCode]
                           modifierFlags:[self reloadShortcutModifierFlags]
                                   glyph:[self storedReloadGlyph]];
}

+ (NSString *)displayStringForWindowVisibilityShortcut {
    return [self displayStringForKeyCode:[self windowVisibilityShortcutKeyCode]
                           modifierFlags:[self windowVisibilityShortcutModifierFlags]
                                   glyph:[self storedWindowVisibilityGlyph]];
}

@end
