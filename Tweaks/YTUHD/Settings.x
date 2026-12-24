#import "Header.h"

// The switches live in the YTPlus settings page (Settings.x > Tweaks > YTUHD)

BOOL UseVP9() {
    return [[NSUserDefaults standardUserDefaults] boolForKey:UseVP9Key];
}

BOOL AllVP9() {
    return [[NSUserDefaults standardUserDefaults] boolForKey:AllVP9Key];
}

BOOL DisableServerABR() {
    return [[NSUserDefaults standardUserDefaults] boolForKey:DisableServerABRKey];
}
