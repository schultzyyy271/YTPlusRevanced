// Settings.x — YTPlus settings panel
// Adapted from YTLite open-source by dayanch96, modded by Schultzy.

#import "YTPlus.h"
#import "YTPDiag.h"
#import "ChannelManager.h"
#import "VideoManager.h"
#import "WordManager.h"

@interface YTSettingsGroupData : NSObject
@property (nonatomic, assign) NSInteger type;
- (NSArray <NSNumber *> *)orderedCategories;
@end

@interface YTSettingsSectionItem (YTPlus)
@property (nonatomic, assign) BOOL enabled;
@property (nonatomic, assign) BOOL on;
@end

@interface YTSettingsSectionItemManager (YTPlus)
- (void)updateYTPlusSectionWithEntry:(id)entry;
- (void)updateYTPlusTweaksSectionWithSettingsVC:(YTSettingsViewController *)settingsVC;
- (YTSettingsSectionItem *)brokenSwitchWithTitle:(NSString *)title key:(NSString *)key;
@end

static const NSInteger YTPlusSection = 9001; // 790 conflicts with YouTube 21.x internal category

static NSString *GetCacheSize() {
    NSString *cachePath = NSSearchPathForDirectoriesInDomains(NSCachesDirectory, NSUserDomainMask, YES).firstObject;
    NSArray *filesArray = [[NSFileManager defaultManager] subpathsOfDirectoryAtPath:cachePath error:nil];

    unsigned long long int folderSize = 0;
    for (NSString *fileName in filesArray) {
        NSString *filePath = [cachePath stringByAppendingPathComponent:fileName];
        NSDictionary *fileAttributes = [[NSFileManager defaultManager] attributesOfItemAtPath:filePath error:nil];
        folderSize += [fileAttributes fileSize];
    }

    NSByteCountFormatter *formatter = [[NSByteCountFormatter alloc] init];
    formatter.countStyle = NSByteCountFormatterCountStyleFile;
    return [formatter stringFromByteCount:folderSize];
}

// iSponsorBlock reads ~/Documents/iSponsorBlock.plist at launch and reloads it on this Darwin
// notification (its own settings screens post it after every write).
static void ISBSetPref(NSString *plistPath, NSString *key, BOOL value) {
    NSMutableDictionary *prefs = [NSMutableDictionary dictionaryWithContentsOfFile:plistPath] ?: [NSMutableDictionary dictionary];
    prefs[key] = @(value);
    [prefs writeToURL:[NSURL fileURLWithPath:plistPath isDirectory:NO] error:nil];
    CFNotificationCenterPostNotification(CFNotificationCenterGetDarwinNotifyCenter(), CFSTR("com.galacticdev.isponsorblockprefs.changed"), NULL, NULL, YES);
}

// A blocked Gonerino entry. Off unblocks it, on blocks it again.
static YTSettingsSectionItem *YTPBlockRow(NSString *title, NSString *detail, void (^setBlocked)(BOOL blocked)) {
    return [%c(YTSettingsSectionItem) switchItemWithTitle:title
        titleDescription:detail
        accessibilityIdentifier:@"YTPlusSectionItem"
        switchOn:YES
        switchBlock:^BOOL(YTSettingsCell *cell, BOOL enabled) {
            setBlocked(enabled);
            return YES;
        }
        settingItemId:0];
}

static void YTPCloseApp(void) {
    [[UIApplication sharedApplication] performSelector:@selector(suspend)];
    [NSThread sleepForTimeInterval:1.0];
    exit(0);
}

// ─── Inject YTPlus section into settings ─────────────────────────────────────

// YouTube reads the item's `on` whenever it configures a cell but never updates it after a tap, so
// a switch scrolled out of view would come back in its old position.
%hook YTSettingsSectionItem
+ (id)switchItemWithTitle:(NSString *)title titleDescription:(NSString *)description accessibilityIdentifier:(NSString *)identifier switchOn:(BOOL)on switchBlock:(BOOL (^)(YTSettingsCell *, BOOL))block settingItemId:(int)itemId {
    if (![identifier isEqualToString:@"YTPlusSectionItem"]) return %orig;
    __block __weak YTSettingsSectionItem *weakItem = nil;
    BOOL (^tracked)(YTSettingsCell *, BOOL) = ^BOOL(YTSettingsCell *cell, BOOL enabled) {
        BOOL accepted = block(cell, enabled);
        if (accepted) weakItem.on = enabled;
        return accepted;
    };
    YTSettingsSectionItem *item = %orig(title, description, identifier, on, tracked, itemId);
    weakItem = item;
    return item;
}
%end

%hook YTAppSettingsPresentationData
+ (NSArray *)settingsCategoryOrder {
    NSArray *order = %orig;
    NSMutableArray *mutableOrder = [order mutableCopy];
    [mutableOrder removeObject:@(YTPlusSection)];
    NSUInteger insertIndex = [order indexOfObject:@(1)];
    if (insertIndex != NSNotFound)
        [mutableOrder insertObject:@(YTPlusSection) atIndex:insertIndex + 1];
    return mutableOrder;
}
%end

%hook YTSettingsGroupData
- (NSArray <NSNumber *> *)orderedCategories {
    if (self.type != 1 || class_getClassMethod(objc_getClass("YTSettingsGroupData"), @selector(tweaks)))
        return %orig;
    NSMutableArray *mutableCategories = %orig.mutableCopy;
    [mutableCategories removeObject:@(YTPlusSection)];
    [mutableCategories insertObject:@(YTPlusSection) atIndex:0];
    return mutableCategories.copy;
}
%end

%hook YTSettingsSectionController
- (void)setSelectedItem:(NSUInteger)selectedItem {
    if (selectedItem != NSNotFound) %orig;
}
%end

// ─── Purple accent for YTPlus cells ──────────────────────────────────────────

%hook YTSettingsCell
- (void)layoutSubviews {
    %orig;
    BOOL isYTPlus = [self.accessibilityIdentifier isEqualToString:@"YTPlusSectionItem"];
    YTTouchFeedbackController *feedback = [self valueForKey:@"_touchFeedbackController"];
    ABCSwitch *abcSwitch = [self valueForKey:@"_switch"];
    if (isYTPlus) {
        feedback.feedbackColor = [UIColor colorWithRed:0.75 green:0.50 blue:0.90 alpha:1.0];
        abcSwitch.onTintColor  = [UIColor colorWithRed:0.75 green:0.50 blue:0.90 alpha:1.0];
    }
}
%end

// ─── Settings section builder ─────────────────────────────────────────────────

%hook YTSettingsSectionItemManager

// NOTE on +registerTweak:metadata: -- The real implementation lives in
// Tweaks/YTVideoOverlay/Tweak.x (added via %new on the metaclass). It stores
// each tweak's metadata into a dictionary that YTVideoOverlay reads when
// rendering the player overlay buttons. YouPiP and YouQuality call this
// during their %ctor's via Tweaks/YTVideoOverlay/Init.x. As long as
// YTVideoOverlay/Tweak.x is in the Makefile's _FILES list and ordered BEFORE
// its consumers (YouPiP, YouQuality), the call resolves cleanly. Do not add a
// no-op stub here -- it would race the real registry's class_addMethod and
// could win, silently breaking button registration.

%new
- (YTSettingsSectionItem *)switchWithTitle:(NSString *)title key:(NSString *)key {
    Class YTSettingsSectionItemClass = %c(YTSettingsSectionItem);

    NSString *descKey = [NSString stringWithFormat:@"%@Desc", title];
    NSString *description = LOC(descKey);
    __block __weak YTSettingsSectionItem *weakItem = nil;
    YTSettingsSectionItem *item = [YTSettingsSectionItemClass switchItemWithTitle:LOC(title)
        titleDescription:[description isEqualToString:descKey] ? nil : description
        accessibilityIdentifier:@"YTPlusSectionItem"
        switchOn:ytpBool(key)
        switchBlock:^BOOL(YTSettingsCell *cell, BOOL enabled) {
            if (enabled && [key isEqualToString:@"shortsOnlyMode"]) {
                YTAlertView *alertView = [%c(YTAlertView) confirmationDialogWithAction:^{
                    ytpSetBool(YES, @"shortsOnlyMode");
                    weakItem.on = YES;
                    [cell setSwitchOn:YES animated:YES];
                }
                actionTitle:LOC(@"Yes")
                cancelTitle:LOC(@"No")];
                alertView.title = LOC(@"Warning");
                alertView.subtitle = LOC(@"ShortsOnlyWarning");
                [alertView show];
                return NO;   // the switch stays off until confirmed
            } else {
                ytpSetBool(enabled, key);
                if ([key isEqualToString:@"diagnosticLog"]) YTPDiagSetEnabled(enabled);
                if ([key isEqualToString:@"noAds"]) {
                    dispatch_async(dispatch_get_global_queue(DISPATCH_QUEUE_PRIORITY_DEFAULT, 0), ^{
                        NSString *cachePath = NSSearchPathForDirectoriesInDomains(NSCachesDirectory, NSUserDomainMask, YES).firstObject;
                        [[NSFileManager defaultManager] removeItemAtPath:cachePath error:nil];
                    });
                    [[%c(YTToastResponderEvent) eventWithMessage:@"Cache cleared — restart YouTube to apply" firstResponder:[self parentResponder]] send];
                }
                NSArray *tabKeys = @[@"removeLabels", @"removeIndicators", @"reExplore", @"addExplore",
                                     @"removeShorts", @"removeSubscriptions", @"removeUploads", @"removeLibrary"];
                if ([tabKeys containsObject:key]) {
                    [[[%c(YTHeaderContentComboViewController) alloc] init] refreshPivotBar];
                }
            }
            return YES;
        }
        settingItemId:0];
    weakItem = item;

    return item;
}

// Broken toggles — disabled with clear label indicating non-functional
%new
- (YTSettingsSectionItem *)brokenSwitchWithTitle:(NSString *)title key:(NSString *)key {
    NSString *brokenTitle = [NSString stringWithFormat:@"%@ (N/A)", title];
    YTSettingsSectionItem *item = [%c(YTSettingsSectionItem) switchItemWithTitle:brokenTitle
        titleDescription:@"⚠️ This element no longer exists in current YouTube versions"
        accessibilityIdentifier:@"YTPlusBrokenItem"
        switchOn:NO
        switchBlock:^BOOL(YTSettingsCell *cell, BOOL enabled) {
            // Do nothing — toggle is non-functional
            return NO;
        }
        settingItemId:0];
    return item;
}

%new
- (YTSettingsSectionItem *)linkWithTitle:(NSString *)title description:(NSString *)description link:(NSString *)link {
    return [%c(YTSettingsSectionItem) itemWithTitle:title
        titleDescription:description
        accessibilityIdentifier:@"YTPlusSectionItem"
        detailTextBlock:nil
        selectBlock:^BOOL(YTSettingsCell *cell, NSUInteger arg1) {
            return [%c(YTUIUtils) openURL:[NSURL URLWithString:link]];
        }];
}

%new
- (UIImage *)resizedImageNamed:(NSString *)iconName {
    UIGraphicsImageRenderer *renderer = [[UIGraphicsImageRenderer alloc] initWithSize:CGSizeMake(32, 32)];
    UIImage *image = [renderer imageWithActions:^(UIGraphicsImageRendererContext *ctx) {
        UIImageView *iv = [[UIImageView alloc] initWithImage:[UIImage imageWithContentsOfFile:[NSBundle.ytp_defaultBundle pathForResource:iconName ofType:@"png"]]];
        iv.contentMode = UIViewContentModeScaleAspectFit;
        iv.clipsToBounds = YES;
        iv.frame = CGRectMake(0, 0, 32, 32);
        [iv.layer renderInContext:ctx.CGContext];
    }];
    return image;
}

%new
- (id)parentResponder {
    for (NSString *key in @[@"_settingsViewControllerDelegate", @"_dataDelegate", @"_delegate"]) {
        id vc = nil;
        @try { vc = [self valueForKey:key]; } @catch (...) { vc = nil; }
        if (vc && [vc isKindOfClass:%c(YTSettingsViewController)]) return vc;
    }
    return nil;
}

// ─── Tweaks sub-section builder ───────────────────────────────────────────────
// Returns a settings row for each bundled tweak, using NSUserDefaults keys that
// each tweak's own code already reads.  This avoids any dependency on the tweaks'
// internal headers and works even if a tweak's own settings hook is disabled.

%new
- (void)updateYTPlusTweaksSectionWithSettingsVC:(YTSettingsViewController *)settingsVC {
    NSMutableArray *rows = [NSMutableArray array];
    Class item = %c(YTSettingsSectionItem);

    // ── 1. iSponsorBlock ──────────────────────────────────────────────────────
    // iSponsorBlock stores prefs in ~/Documents/iSponsorBlock.plist; ISBSetPref writes it and posts the
    // reload notification. "Enable iSponsorBlock" itself still needs a restart (its hooks install at launch).
    NSString *isbPlistPath = [NSSearchPathForDirectoriesInDomains(NSDocumentDirectory, NSUserDomainMask, YES).firstObject
                               stringByAppendingPathComponent:@"iSponsorBlock.plist"];
    YTSettingsSectionItem *iSB = [item itemWithTitle:@"iSponsorBlock"
        accessibilityIdentifier:@"YTPlusSectionItem"
        detailTextBlock:^NSString *{
            NSMutableDictionary *p = [NSMutableDictionary dictionaryWithContentsOfFile:isbPlistPath] ?: [NSMutableDictionary dictionary];
            return (p[@"enabled"] ? [p[@"enabled"] boolValue] : YES) ? @"On" : @"Off";
        }
        selectBlock:^BOOL(YTSettingsCell *cell, NSUInteger arg1) {
            NSMutableDictionary *p = [NSMutableDictionary dictionaryWithContentsOfFile:isbPlistPath] ?: [NSMutableDictionary dictionary];
            NSArray *isbRows = @[
                [item switchItemWithTitle:@"Enable iSponsorBlock"
                    titleDescription:@"Auto-skip sponsored segments on YouTube"
                    accessibilityIdentifier:@"YTPlusSectionItem"
                    switchOn:(p[@"enabled"] ? [p[@"enabled"] boolValue] : YES)
                    switchBlock:^BOOL(YTSettingsCell *c, BOOL enabled) {
                        ISBSetPref(isbPlistPath, @"enabled", enabled);
                        return YES;
                    }
                    settingItemId:0],
                [item switchItemWithTitle:@"Show Skip Notification"
                    titleDescription:@"Display a toast when a segment is skipped"
                    accessibilityIdentifier:@"YTPlusSectionItem"
                    switchOn:(p[@"showSkipNotice"] ? [p[@"showSkipNotice"] boolValue] : YES)
                    switchBlock:^BOOL(YTSettingsCell *c, BOOL enabled) {
                        ISBSetPref(isbPlistPath, @"showSkipNotice", enabled);
                        return YES;
                    }
                    settingItemId:0],
                [item switchItemWithTitle:@"Player Buttons"
                    titleDescription:@"Show start/end segment buttons in the player"
                    accessibilityIdentifier:@"YTPlusSectionItem"
                    switchOn:(p[@"showButtonsInPlayer"] ? [p[@"showButtonsInPlayer"] boolValue] : YES)
                    switchBlock:^BOOL(YTSettingsCell *c, BOOL enabled) {
                        ISBSetPref(isbPlistPath, @"showButtonsInPlayer", enabled);
                        return YES;
                    }
                    settingItemId:0],
                [item switchItemWithTitle:@"Track Skip Count"
                    titleDescription:@"Report skipped segments back to SponsorBlock"
                    accessibilityIdentifier:@"YTPlusSectionItem"
                    switchOn:(p[@"enableSkipCountTracking"] ? [p[@"enableSkipCountTracking"] boolValue] : YES)
                    switchBlock:^BOOL(YTSettingsCell *c, BOOL enabled) {
                        ISBSetPref(isbPlistPath, @"enableSkipCountTracking", enabled);
                        return YES;
                    }
                    settingItemId:0],
                [item switchItemWithTitle:@"Skip Audio Notification"
                    titleDescription:@"Play a sound when a segment is skipped"
                    accessibilityIdentifier:@"YTPlusSectionItem"
                    switchOn:(p[@"skipAudioNotification"] ? [p[@"skipAudioNotification"] boolValue] : NO)
                    switchBlock:^BOOL(YTSettingsCell *c, BOOL enabled) {
                        ISBSetPref(isbPlistPath, @"skipAudioNotification", enabled);
                        return YES;
                    }
                    settingItemId:0],
                [item itemWithTitle:@"Categories, Colours and More"
                    titleDescription:@"Which segments to skip, minimum length, notice duration, whitelist, user ID, API server"
                    accessibilityIdentifier:@"YTPlusSectionItem"
                    detailTextBlock:^NSString *{ return @">"; }
                    selectBlock:^BOOL(YTSettingsCell *c, NSUInteger a) {
                        UIViewController *controller = [[NSClassFromString(@"SponsorBlockSettingsController") alloc] init];
                        [settingsVC presentViewController:[[UINavigationController alloc] initWithRootViewController:controller] animated:YES completion:nil];
                        return YES;
                    }],
            ];
            YTSettingsPickerViewController *picker = [[%c(YTSettingsPickerViewController) alloc]
                initWithNavTitle:@"iSponsorBlock" pickerSectionTitle:nil rows:isbRows
                selectedItemIndex:NSNotFound parentResponder:[self parentResponder]];
            [settingsVC pushViewController:picker];
            return YES;
        }];
    [rows addObject:iSB];

    // ── 2. YouPiP ─────────────────────────────────────────────────────────────
    YTSettingsSectionItem *youPiP = [item itemWithTitle:@"YouPiP"
        accessibilityIdentifier:@"YTPlusSectionItem"
        detailTextBlock:^NSString *{
            return [[NSUserDefaults standardUserDefaults] boolForKey:@"YouPiPEnabled"] ? @"On" : @"Off";
        }
        selectBlock:^BOOL(YTSettingsCell *cell, NSUInteger arg1) {
            NSMutableArray *pipRows = [NSMutableArray array];

            [pipRows addObject:[item switchItemWithTitle:@"Enable YouPiP"
                titleDescription:@"Picture-in-Picture for YouTube"
                accessibilityIdentifier:@"YTPlusSectionItem"
                switchOn:[[NSUserDefaults standardUserDefaults] boolForKey:@"YouPiPEnabled"]
                switchBlock:^BOOL(YTSettingsCell *c, BOOL enabled) {
                    [[NSUserDefaults standardUserDefaults] setBool:enabled forKey:@"YouPiPEnabled"];
                    return YES;
                }
                settingItemId:0]];

            [pipRows addObject:[item switchItemWithTitle:@"PiP Button in Player"
                titleDescription:@"Show a dedicated PiP activation button"
                accessibilityIdentifier:@"YTPlusSectionItem"
                switchOn:[[NSUserDefaults standardUserDefaults] boolForKey:@"PiPActivationMethodKey"]
                switchBlock:^BOOL(YTSettingsCell *c, BOOL enabled) {
                    [[NSUserDefaults standardUserDefaults] setBool:enabled forKey:@"PiPActivationMethodKey"];
                    return YES;
                }
                settingItemId:0]];

            [pipRows addObject:[item switchItemWithTitle:@"Place Player Button at the Bottom"
                titleDescription:@"Next to the fullscreen button instead of the top row"
                accessibilityIdentifier:@"YTPlusSectionItem"
                switchOn:[[NSUserDefaults standardUserDefaults] integerForKey:@"YTVideoOverlay-YouPiP-Position"] == 1
                switchBlock:^BOOL(YTSettingsCell *c, BOOL enabled) {
                    [[NSUserDefaults standardUserDefaults] setInteger:enabled ? 1 : 0 forKey:@"YTVideoOverlay-YouPiP-Position"];
                    return YES;
                }
                settingItemId:0]];

            [pipRows addObject:[item switchItemWithTitle:@"PiP Button Under the Video"
                titleDescription:@"Show a PiP button in the row with Like, Share and Remix"
                accessibilityIdentifier:@"YTPlusSectionItem"
                switchOn:[[NSUserDefaults standardUserDefaults] boolForKey:@"PiPActivationMethod2Key"]
                switchBlock:^BOOL(YTSettingsCell *c, BOOL enabled) {
                    [[NSUserDefaults standardUserDefaults] setBool:enabled forKey:@"PiPActivationMethod2Key"];
                    return YES;
                }
                settingItemId:0]];

            [pipRows addObject:[item switchItemWithTitle:@"Activate All PiP Methods"
                titleDescription:@"Use every available PiP activation path"
                accessibilityIdentifier:@"YTPlusSectionItem"
                switchOn:[[NSUserDefaults standardUserDefaults] boolForKey:@"PiPAllActivationMethodKey"]
                switchBlock:^BOOL(YTSettingsCell *c, BOOL enabled) {
                    [[NSUserDefaults standardUserDefaults] setBool:enabled forKey:@"PiPAllActivationMethodKey"];
                    return YES;
                }
                settingItemId:0]];

            [pipRows addObject:[item switchItemWithTitle:@"Disable Mini-Player PiP"
                titleDescription:@"Stop the mini-player from triggering PiP"
                accessibilityIdentifier:@"YTPlusSectionItem"
                switchOn:[[NSUserDefaults standardUserDefaults] boolForKey:@"NoMiniPlayerPiPKey"]
                switchBlock:^BOOL(YTSettingsCell *c, BOOL enabled) {
                    [[NSUserDefaults standardUserDefaults] setBool:enabled forKey:@"NoMiniPlayerPiPKey"];
                    return YES;
                }
                settingItemId:0]];

            // Needs a player initialiser that 21.51.1 no longer has
            if ([%c(MLAVPlayer) instancesRespondToSelector:@selector(initWithVideo:playerConfig:stickySettings:externalPlaybackActive:)])
                [pipRows addObject:[item switchItemWithTitle:@"Legacy PiP Mode"
                titleDescription:@"Use iOS 13-era PiP implementation"
                accessibilityIdentifier:@"YTPlusSectionItem"
                switchOn:[[NSUserDefaults standardUserDefaults] boolForKey:@"CompatibilityModeKey"]
                switchBlock:^BOOL(YTSettingsCell *c, BOOL enabled) {
                    [[NSUserDefaults standardUserDefaults] setBool:enabled forKey:@"CompatibilityModeKey"];
                    return YES;
                }
                settingItemId:0]];

            YTSettingsPickerViewController *picker = [[%c(YTSettingsPickerViewController) alloc]
                initWithNavTitle:@"YouPiP" pickerSectionTitle:nil rows:pipRows
                selectedItemIndex:NSNotFound parentResponder:[self parentResponder]];
            [settingsVC pushViewController:picker];
            return YES;
        }];
    [rows addObject:youPiP];

    // ── 3. DontEatMyContent ───────────────────────────────────────────────────
    YTSettingsSectionItem *demc = [item itemWithTitle:@"DontEatMyContent"
        accessibilityIdentifier:@"YTPlusSectionItem"
        detailTextBlock:^NSString *{
            return [[NSUserDefaults standardUserDefaults] boolForKey:@"DEMC_enabled"] ? @"On" : @"Off";
        }
        selectBlock:^BOOL(YTSettingsCell *cell, NSUInteger arg1) {
            NSArray *demcRows = @[
                [item switchItemWithTitle:@"Enable DontEatMyContent"
                    titleDescription:@"Prevent YouTube from hiding content behind notch/home bar"
                    accessibilityIdentifier:@"YTPlusSectionItem"
                    switchOn:[[NSUserDefaults standardUserDefaults] boolForKey:@"DEMC_enabled"]
                    switchBlock:^BOOL(YTSettingsCell *c, BOOL enabled) {
                        [[NSUserDefaults standardUserDefaults] setBool:enabled forKey:@"DEMC_enabled"];
                        return YES;
                    }
                    settingItemId:0],

                [item switchItemWithTitle:@"Disable Ambient Mode"
                    titleDescription:@"Turn off the ambient background colour effect"
                    accessibilityIdentifier:@"YTPlusSectionItem"
                    switchOn:[[NSUserDefaults standardUserDefaults] boolForKey:@"DEMC_disableAmbientMode"]
                    switchBlock:^BOOL(YTSettingsCell *c, BOOL enabled) {
                        [[NSUserDefaults standardUserDefaults] setBool:enabled forKey:@"DEMC_disableAmbientMode"];
                        return YES;
                    }
                    settingItemId:0],

                [item switchItemWithTitle:@"Enable for All Videos"
                    titleDescription:@"Apply safe-area fix even on non-affected devices"
                    accessibilityIdentifier:@"YTPlusSectionItem"
                    switchOn:[[NSUserDefaults standardUserDefaults] boolForKey:@"DEMC_enableForAllVideos"]
                    switchBlock:^BOOL(YTSettingsCell *c, BOOL enabled) {
                        [[NSUserDefaults standardUserDefaults] setBool:enabled forKey:@"DEMC_enableForAllVideos"];
                        return YES;
                    }
                    settingItemId:0],

                [item switchItemWithTitle:@"Color Debug Views"
                    titleDescription:@"Tint safe-area views to visualise the adjustment"
                    accessibilityIdentifier:@"YTPlusSectionItem"
                    switchOn:[[NSUserDefaults standardUserDefaults] boolForKey:@"DEMC_colorViewsEnabled"]
                    switchBlock:^BOOL(YTSettingsCell *c, BOOL enabled) {
                        [[NSUserDefaults standardUserDefaults] setBool:enabled forKey:@"DEMC_colorViewsEnabled"];
                        return YES;
                    }
                    settingItemId:0],
            ];

            YTSettingsPickerViewController *picker = [[%c(YTSettingsPickerViewController) alloc]
                initWithNavTitle:@"DontEatMyContent" pickerSectionTitle:nil rows:demcRows
                selectedItemIndex:NSNotFound parentResponder:[self parentResponder]];
            [settingsVC pushViewController:picker];
            return YES;
        }];
    [rows addObject:demc];

    // ── 4. Return YouTube Dislikes ────────────────────────────────────────────
    // Reads/writes the same NSUserDefaults keys that RYD's own TweakSettings.x uses,
    // so changes take effect without needing RYD's internal headers.
    YTSettingsSectionItem *ryd = [item itemWithTitle:@"Return YouTube Dislikes"
        accessibilityIdentifier:@"YTPlusSectionItem"
        detailTextBlock:^NSString *{
            NSNumber *v = [[NSUserDefaults standardUserDefaults] objectForKey:@"RYD-ENABLED"];
            return (v ? [v boolValue] : YES) ? @"On" : @"Off";
        }
        selectBlock:^BOOL(YTSettingsCell *cell, NSUInteger arg1) {
            NSUserDefaults *ud = [NSUserDefaults standardUserDefaults];
            NSArray *rydRows = @[
                [item switchItemWithTitle:@"Enable Return YouTube Dislikes"
                    titleDescription:@"Show dislike counts restored from the RYD API"
                    accessibilityIdentifier:@"YTPlusSectionItem"
                    switchOn:(([[ud objectForKey:@"RYD-ENABLED"] boolValue]) || ![ud objectForKey:@"RYD-ENABLED"])
                    switchBlock:^BOOL(YTSettingsCell *c, BOOL enabled) {
                        [ud setBool:enabled forKey:@"RYD-ENABLED"];
                        return YES;
                    }
                    settingItemId:0],

                [item switchItemWithTitle:@"Submit Votes"
                    titleDescription:@"Send your like/dislike votes to the RYD API"
                    accessibilityIdentifier:@"YTPlusSectionItem"
                    switchOn:[ud boolForKey:@"RYD-VOTE-SUBMISSION"]
                    switchBlock:^BOOL(YTSettingsCell *c, BOOL enabled) {
                        [ud setBool:enabled forKey:@"RYD-VOTE-SUBMISSION"];
                        return YES;
                    }
                    settingItemId:0],

                [item switchItemWithTitle:@"Exact Dislike Number"
                    titleDescription:@"Show the full dislike count instead of a shortened number"
                    accessibilityIdentifier:@"YTPlusSectionItem"
                    switchOn:[ud boolForKey:@"RYD-EXACT-NUMBER"]
                    switchBlock:^BOOL(YTSettingsCell *c, BOOL enabled) {
                        [ud setBool:enabled forKey:@"RYD-EXACT-NUMBER"];
                        return YES;
                    }
                    settingItemId:0],

                [item switchItemWithTitle:@"Exact Like Number"
                    titleDescription:@"Show the full like count instead of a shortened number"
                    accessibilityIdentifier:@"YTPlusSectionItem"
                    switchOn:[ud boolForKey:@"RYD-EXACT-LIKE-NUMBER"]
                    switchBlock:^BOOL(YTSettingsCell *c, BOOL enabled) {
                        [ud setBool:enabled forKey:@"RYD-EXACT-LIKE-NUMBER"];
                        return YES;
                    }
                    settingItemId:0],

                [item switchItemWithTitle:@"Use Raw Data"
                    titleDescription:@"Display unformatted numbers directly from the RYD API"
                    accessibilityIdentifier:@"YTPlusSectionItem"
                    switchOn:[ud boolForKey:@"RYD-USE-RAW-DATA"]
                    switchBlock:^BOOL(YTSettingsCell *c, BOOL enabled) {
                        [ud setBool:enabled forKey:@"RYD-USE-RAW-DATA"];
                        return YES;
                    }
                    settingItemId:0],

                [item switchItemWithTitle:@"Show RYD Like Count"
                    titleDescription:@"Replace YouTube's like count with RYD's crowd-sourced value"
                    accessibilityIdentifier:@"YTPlusSectionItem"
                    switchOn:[ud boolForKey:@"RYD-USE-LIKE-DATA"]
                    switchBlock:^BOOL(YTSettingsCell *c, BOOL enabled) {
                        [ud setBool:enabled forKey:@"RYD-USE-LIKE-DATA"];
                        return YES;
                    }
                    settingItemId:0],
            ];

            YTSettingsPickerViewController *picker = [[%c(YTSettingsPickerViewController) alloc]
                initWithNavTitle:@"Return YouTube Dislikes" pickerSectionTitle:nil rows:rydRows
                selectedItemIndex:NSNotFound parentResponder:[self parentResponder]];
            [settingsVC pushViewController:picker];
            return YES;
        }];
    [rows addObject:ryd];

    // ── 5. YTUHD ──────────────────────────────────────────────────────────────
    // Reads/writes the same NSUserDefaults keys defined in YTUHD's Header.h.
    YTSettingsSectionItem *ytuhd = [item itemWithTitle:@"YTUHD"
        accessibilityIdentifier:@"YTPlusSectionItem"
        detailTextBlock:^NSString *{
            return [[NSUserDefaults standardUserDefaults] boolForKey:@"EnableVP9"] ? @"VP9 On" : @"VP9 Off";
        }
        selectBlock:^BOOL(YTSettingsCell *cell, NSUInteger arg1) {
            NSUserDefaults *ud = [NSUserDefaults standardUserDefaults];
            NSArray *uhdRows = @[
                [item switchItemWithTitle:@"Use VP9 / AV1"
                    titleDescription:@"Prefer VP9/AV1 streams for higher quality video"
                    accessibilityIdentifier:@"YTPlusSectionItem"
                    switchOn:[ud boolForKey:@"EnableVP9"]
                    switchBlock:^BOOL(YTSettingsCell *c, BOOL enabled) {
                        [ud setBool:enabled forKey:@"EnableVP9"];
                        return YES;
                    }
                    settingItemId:0],

                [item switchItemWithTitle:@"Force All VP9"
                    titleDescription:@"Also use VP9/AV1 at 1080p and below. Only works together with Disable Server ABR"
                    accessibilityIdentifier:@"YTPlusSectionItem"
                    switchOn:[ud boolForKey:@"AllVP9"]
                    switchBlock:^BOOL(YTSettingsCell *c, BOOL enabled) {
                        [ud setBool:enabled forKey:@"AllVP9"];
                        return YES;
                    }
                    settingItemId:0],

                [item switchItemWithTitle:@"Disable Server ABR"
                    titleDescription:@"Bypass server-side adaptive bitrate to allow 4K on all devices"
                    accessibilityIdentifier:@"YTPlusSectionItem"
                    switchOn:[ud boolForKey:@"DisableServerABR"]
                    switchBlock:^BOOL(YTSettingsCell *c, BOOL enabled) {
                        [ud setBool:enabled forKey:@"DisableServerABR"];
                        return YES;
                    }
                    settingItemId:0],
            ];

            YTSettingsPickerViewController *picker = [[%c(YTSettingsPickerViewController) alloc]
                initWithNavTitle:@"YTUHD" pickerSectionTitle:nil rows:uhdRows
                selectedItemIndex:NSNotFound parentResponder:[self parentResponder]];
            [settingsVC pushViewController:picker];
            return YES;
        }];
    [rows addObject:ytuhd];

    // ── 6. YouQuality ─────────────────────────────────────────────────────────
    // YouQuality uses the @"YouQuality" key in NSUserDefaults to store its enabled state.
    YTSettingsSectionItem *youQuality = [item itemWithTitle:@"YouQuality"
        accessibilityIdentifier:@"YTPlusSectionItem"
        detailTextBlock:^NSString *{
            return [[NSUserDefaults standardUserDefaults] boolForKey:@"YouQuality"] ? @"On" : @"Off";
        }
        selectBlock:^BOOL(YTSettingsCell *cell, NSUInteger arg1) {
            NSArray *yqRows = @[
                [item switchItemWithTitle:@"Enable YouQuality"
                    titleDescription:@"Show a quality button in the player with compact labels (4K, 2K, HD)"
                    accessibilityIdentifier:@"YTPlusSectionItem"
                    switchOn:[[NSUserDefaults standardUserDefaults] boolForKey:@"YouQuality"]
                    switchBlock:^BOOL(YTSettingsCell *c, BOOL enabled) {
                        [[NSUserDefaults standardUserDefaults] setBool:enabled forKey:@"YouQuality"];
                        return YES;
                    }
                    settingItemId:0],
                [item switchItemWithTitle:@"Place Button at the Bottom"
                    titleDescription:@"Next to the fullscreen button instead of the top row"
                    accessibilityIdentifier:@"YTPlusSectionItem"
                    switchOn:[[NSUserDefaults standardUserDefaults] integerForKey:@"YTVideoOverlay-YouQuality-Position"] == 1
                    switchBlock:^BOOL(YTSettingsCell *c, BOOL enabled) {
                        [[NSUserDefaults standardUserDefaults] setInteger:enabled ? 1 : 0 forKey:@"YTVideoOverlay-YouQuality-Position"];
                        return YES;
                    }
                    settingItemId:0],
            ];

            YTSettingsPickerViewController *picker = [[%c(YTSettingsPickerViewController) alloc]
                initWithNavTitle:@"YouQuality" pickerSectionTitle:nil rows:yqRows
                selectedItemIndex:NSNotFound parentResponder:[self parentResponder]];
            [settingsVC pushViewController:picker];
            return YES;
        }];
    [rows addObject:youQuality];


    // ── 7. Gonerino ───────────────────────────────────────────────────────────
    YTSettingsSectionItem *gonerino = [item itemWithTitle:@"Gonerino"
        accessibilityIdentifier:@"YTPlusSectionItem"
        detailTextBlock:^NSString *{
            return [[NSUserDefaults standardUserDefaults] boolForKey:@"GonerinoEnabled"] ? @"On" : @"Off";
        }
        selectBlock:^BOOL(YTSettingsCell *cell, NSUInteger arg1) {
            NSMutableArray *gonRows = [NSMutableArray array];
            [gonRows addObject:[item switchItemWithTitle:@"Enable Gonerino"
                titleDescription:@"Block channels and videos from feed"
                accessibilityIdentifier:@"YTPlusSectionItem"
                switchOn:[[NSUserDefaults standardUserDefaults] objectForKey:@"GonerinoEnabled"] == nil ? NO : [[NSUserDefaults standardUserDefaults] boolForKey:@"GonerinoEnabled"]
                switchBlock:^BOOL(YTSettingsCell *c, BOOL enabled) {
                    [[NSUserDefaults standardUserDefaults] setBool:enabled forKey:@"GonerinoEnabled"];
                    return YES;
                } settingItemId:0]];
            [gonRows addObject:[item switchItemWithTitle:@"Show Nav Button"
                titleDescription:@"Show Gonerino toggle button in navigation bar"
                accessibilityIdentifier:@"YTPlusSectionItem"
                switchOn:[[NSUserDefaults standardUserDefaults] objectForKey:@"GonerinoShowButton"] == nil ? NO : [[NSUserDefaults standardUserDefaults] boolForKey:@"GonerinoShowButton"]
                switchBlock:^BOOL(YTSettingsCell *c, BOOL enabled) {
                    [[NSUserDefaults standardUserDefaults] setBool:enabled forKey:@"GonerinoShowButton"];
                    return YES;
                } settingItemId:0]];
            [gonRows addObject:[item switchItemWithTitle:@"Hide 'People Also Watched'"
                titleDescription:@"Block 'People also watched this video' sections"
                accessibilityIdentifier:@"YTPlusSectionItem"
                switchOn:[[NSUserDefaults standardUserDefaults] boolForKey:@"GonerinoPeopleWatched"]
                switchBlock:^BOOL(YTSettingsCell *c, BOOL enabled) {
                    [[NSUserDefaults standardUserDefaults] setBool:enabled forKey:@"GonerinoPeopleWatched"];
                    return YES;
                } settingItemId:0]];
            [gonRows addObject:[item switchItemWithTitle:@"Hide 'You Might Also Like'"
                titleDescription:@"Block 'You might also like this' sections"
                accessibilityIdentifier:@"YTPlusSectionItem"
                switchOn:[[NSUserDefaults standardUserDefaults] boolForKey:@"GonerinoMightLike"]
                switchBlock:^BOOL(YTSettingsCell *c, BOOL enabled) {
                    [[NSUserDefaults standardUserDefaults] setBool:enabled forKey:@"GonerinoMightLike"];
                    return YES;
                } settingItemId:0]];

            [gonRows addObject:[item itemWithTitle:@"Add Blocked Keyword"
                titleDescription:@"Hide feed videos whose title or channel contains it"
                accessibilityIdentifier:@"YTPlusSectionItem"
                detailTextBlock:nil
                selectBlock:^BOOL(YTSettingsCell *c, NSUInteger a) {
                    UIAlertController *alert = [UIAlertController alertControllerWithTitle:@"Add Blocked Keyword" message:nil preferredStyle:UIAlertControllerStyleAlert];
                    [alert addTextFieldWithConfigurationHandler:nil];
                    __weak UIAlertController *weakAlert = alert;
                    [alert addAction:[UIAlertAction actionWithTitle:@"Cancel" style:UIAlertActionStyleCancel handler:nil]];
                    [alert addAction:[UIAlertAction actionWithTitle:@"Add" style:UIAlertActionStyleDefault handler:^(UIAlertAction *action) {
                        NSString *word = [weakAlert.textFields.firstObject.text stringByTrimmingCharactersInSet:NSCharacterSet.whitespaceAndNewlineCharacterSet];
                        [[WordManager sharedInstance] addBlockedWord:word];
                    }]];
                    [settingsVC presentViewController:alert animated:YES completion:nil];
                    return YES;
                }]];

            void (^openList)(NSString *, NSArray *) = ^(NSString *title, NSArray *entries) {
                if (entries.count == 0) {
                    [[%c(YTToastResponderEvent) eventWithMessage:@"Nothing blocked yet" firstResponder:[self parentResponder]] send];
                    return;
                }
                YTSettingsPickerViewController *list = [[%c(YTSettingsPickerViewController) alloc]
                    initWithNavTitle:title pickerSectionTitle:nil rows:entries
                    selectedItemIndex:NSNotFound parentResponder:[self parentResponder]];
                [settingsVC pushViewController:list];
            };
            [gonRows addObject:[item itemWithTitle:@"Blocked Keywords"
                accessibilityIdentifier:@"YTPlusSectionItem"
                detailTextBlock:^NSString *{ return @([WordManager sharedInstance].blockedWords.count).stringValue; }
                selectBlock:^BOOL(YTSettingsCell *c, NSUInteger a) {
                    NSMutableArray *entries = [NSMutableArray array];
                    for (NSString *word in [[WordManager sharedInstance].blockedWords sortedArrayUsingSelector:@selector(localizedCaseInsensitiveCompare:)])
                        [entries addObject:YTPBlockRow(word, nil, ^(BOOL blocked) {
                            blocked ? [[WordManager sharedInstance] addBlockedWord:word] : [[WordManager sharedInstance] removeBlockedWord:word];
                        })];
                    openList(@"Blocked Keywords", entries);
                    return YES;
                }]];
            [gonRows addObject:[item itemWithTitle:@"Blocked Channels"
                accessibilityIdentifier:@"YTPlusSectionItem"
                detailTextBlock:^NSString *{ return @([ChannelManager sharedInstance].blockedChannels.count).stringValue; }
                selectBlock:^BOOL(YTSettingsCell *c, NSUInteger a) {
                    NSMutableArray *entries = [NSMutableArray array];
                    for (NSString *channel in [[ChannelManager sharedInstance].blockedChannels sortedArrayUsingSelector:@selector(localizedCaseInsensitiveCompare:)])
                        [entries addObject:YTPBlockRow(channel, nil, ^(BOOL blocked) {
                            blocked ? [[ChannelManager sharedInstance] addBlockedChannel:channel] : [[ChannelManager sharedInstance] removeBlockedChannel:channel];
                        })];
                    openList(@"Blocked Channels", entries);
                    return YES;
                }]];
            [gonRows addObject:[item itemWithTitle:@"Blocked Videos"
                accessibilityIdentifier:@"YTPlusSectionItem"
                detailTextBlock:^NSString *{ return @([VideoManager sharedInstance].blockedVideos.count).stringValue; }
                selectBlock:^BOOL(YTSettingsCell *c, NSUInteger a) {
                    NSMutableArray *entries = [NSMutableArray array];
                    for (NSDictionary *video in [VideoManager sharedInstance].blockedVideos) {
                        NSString *videoID = video[@"id"], *title = video[@"title"], *channel = video[@"channel"];
                        [entries addObject:YTPBlockRow(title.length ? title : videoID, channel, ^(BOOL blocked) {
                            blocked ? [[VideoManager sharedInstance] addBlockedVideo:videoID title:title channel:channel] : [[VideoManager sharedInstance] removeBlockedVideo:videoID];
                        })];
                    }
                    openList(@"Blocked Videos", entries);
                    return YES;
                }]];
            YTSettingsPickerViewController *gPicker = [[%c(YTSettingsPickerViewController) alloc]
                initWithNavTitle:@"Gonerino" pickerSectionTitle:nil rows:gonRows
                selectedItemIndex:NSNotFound parentResponder:[self parentResponder]];
            [settingsVC pushViewController:gPicker];
            return YES;
        }];
    [rows addObject:gonerino];

    // ── 8. YTweaks ───────────────────────────────────────────────────────────
    YTSettingsSectionItem *ytweaks = [item itemWithTitle:@"YTweaks"
        accessibilityIdentifier:@"YTPlusSectionItem"
        detailTextBlock:^NSString *{ return @">"; }
        selectBlock:^BOOL(YTSettingsCell *cell, NSUInteger arg1) {
            NSUserDefaults *ud = [NSUserDefaults standardUserDefaults];
            NSMutableArray *ytRows = [NSMutableArray array];
            __block __weak YTSettingsPickerViewController *weakPicker = nil;
            // The rows showing the chosen value belong to this picker, not to settingsVC
            void (^refreshRows)(void) = ^{ [(id)[weakPicker valueForKey:@"_collectionViewController"] performSelector:@selector(reloadData)]; };

            // Night Mode — uses integer key "nightMode_level" (0=Off,1=Low,2=Med,3=High,4=Max)
            NSArray *nightLabels = @[@"Off", @"Low", @"Medium", @"High", @"Maximum"];
            NSInteger currentLevel = [ud integerForKey:@"nightMode_level"];
            if (currentLevel < 0 || currentLevel > 4) currentLevel = 0;
            [ytRows addObject:[item itemWithTitle:@"Night Mode"
                titleDescription:@"Dim overlay to reduce eye strain at night"
                accessibilityIdentifier:@"YTPlusSectionItem"
                detailTextBlock:^NSString *{ return nightLabels[[ud integerForKey:@"nightMode_level"]]; }
                selectBlock:^BOOL(YTSettingsCell *c, NSUInteger arg1) {
                    NSMutableArray *nightRows = [NSMutableArray array];
                    [nightLabels enumerateObjectsUsingBlock:^(NSString *label, NSUInteger i, BOOL *stop) {
                        [nightRows addObject:[item checkmarkItemWithTitle:label titleDescription:nil selectBlock:^BOOL(YTSettingsCell *nc, NSUInteger idx) {
                            [ud setInteger:(NSInteger)idx forKey:@"nightMode_level"];
                            [[NSNotificationCenter defaultCenter] postNotificationName:@"YTWKSNightModeChanged" object:nil];
                            refreshRows();
                            return YES;
                        }]];
                    }];
                    YTSettingsPickerViewController *nightPicker = [[%c(YTSettingsPickerViewController) alloc]
                        initWithNavTitle:@"Night Mode" pickerSectionTitle:nil rows:nightRows
                        selectedItemIndex:[ud integerForKey:@"nightMode_level"] parentResponder:[self parentResponder]];
                    [settingsVC pushViewController:nightPicker];
                    return YES;
                }]];

            // Force Fullscreen — uses integer key "fullscreen_mode" (0=Off, 1=Left, 2=Right)
            NSArray *fsLabels = @[@"Off", @"Landscape Left", @"Landscape Right"];
            [ytRows addObject:[item itemWithTitle:@"Force Fullscreen"
                titleDescription:@"Lock fullscreen to one landscape direction"
                accessibilityIdentifier:@"YTPlusSectionItem"
                detailTextBlock:^NSString *{
                    NSInteger mode = [ud integerForKey:@"fullscreen_mode"];
                    return (mode >= 0 && mode <= 2) ? fsLabels[mode] : @"Off";
                }
                selectBlock:^BOOL(YTSettingsCell *c, NSUInteger arg1) {
                    NSMutableArray *fsRows = [NSMutableArray array];
                    [fsLabels enumerateObjectsUsingBlock:^(NSString *label, NSUInteger i, BOOL *stop) {
                        [fsRows addObject:[item checkmarkItemWithTitle:label titleDescription:nil selectBlock:^BOOL(YTSettingsCell *fc, NSUInteger idx) {
                            [ud setInteger:(NSInteger)idx forKey:@"fullscreen_mode"];
                            refreshRows();
                            return YES;
                        }]];
                    }];
                    YTSettingsPickerViewController *fsPicker = [[%c(YTSettingsPickerViewController) alloc]
                        initWithNavTitle:@"Force Fullscreen" pickerSectionTitle:nil rows:fsRows
                        selectedItemIndex:[ud integerForKey:@"fullscreen_mode"] parentResponder:[self parentResponder]];
                    [settingsVC pushViewController:fsPicker];
                    return YES;
                }]];

            // Hide AI Summaries — uses bool key "hideAISummaries_enabled"
            [ytRows addObject:[item switchItemWithTitle:@"Hide AI Summaries"
                titleDescription:@"Remove AI-generated video summaries from feed"
                accessibilityIdentifier:@"YTPlusSectionItem"
                switchOn:[ud boolForKey:@"hideAISummaries_enabled"]
                switchBlock:^BOOL(YTSettingsCell *c, BOOL enabled) {
                    [ud setBool:enabled forKey:@"hideAISummaries_enabled"];
                    return YES;
                } settingItemId:0]];

            // Virtual Bezel — uses bool key "virtualBezel_enabled"
            [ytRows addObject:[item switchItemWithTitle:@"Virtual Bezel"
                titleDescription:@"Ignore touches at the left and right edges in landscape"
                accessibilityIdentifier:@"YTPlusSectionItem"
                switchOn:[ud boolForKey:@"virtualBezel_enabled"]
                switchBlock:^BOOL(YTSettingsCell *c, BOOL enabled) {
                    [ud setBool:enabled forKey:@"virtualBezel_enabled"];
                    return YES;
                } settingItemId:0]];

            // Fix Casting — uses bool key "fixCasting_enabled"
            [ytRows addObject:[item switchItemWithTitle:@"Fix Casting"
                titleDescription:@"Fix casting issues with Chromecast/AirPlay"
                accessibilityIdentifier:@"YTPlusSectionItem"
                switchOn:[ud boolForKey:@"fixCasting_enabled"]
                switchBlock:^BOOL(YTSettingsCell *c, BOOL enabled) {
                    [ud setBool:enabled forKey:@"fixCasting_enabled"];
                    return YES;
                } settingItemId:0]];

            YTSettingsPickerViewController *ytPicker = [[%c(YTSettingsPickerViewController) alloc]
                initWithNavTitle:@"YTweaks" pickerSectionTitle:nil rows:ytRows
                selectedItemIndex:NSNotFound parentResponder:[self parentResponder]];
            weakPicker = ytPicker;
            [settingsVC pushViewController:ytPicker];
            return YES;
        }];
    [rows addObject:ytweaks];

    YTSettingsPickerViewController *picker = [[%c(YTSettingsPickerViewController) alloc]
        initWithNavTitle:@"Tweaks" pickerSectionTitle:nil rows:rows
        selectedItemIndex:NSNotFound parentResponder:[self parentResponder]];
    [settingsVC pushViewController:picker];
}

%new(v@:@)
- (void)updateYTPlusSectionWithEntry:(id)entry {
    NSMutableArray *sectionItems = [NSMutableArray array];
    Class item = %c(YTSettingsSectionItem);
    YTSettingsViewController *vc = nil;
    for (NSString *key in @[@"_settingsViewControllerDelegate", @"_dataDelegate", @"_delegate"]) {
        @try { vc = [self valueForKey:key]; } @catch (...) { vc = nil; }
        if (vc && [vc isKindOfClass:%c(YTSettingsViewController)]) break;
        vc = nil;
    }
    if (!vc) return;
    __weak YTSettingsViewController *settingsVC = vc;   // it owns the rows, whose blocks use it

    YTSettingsSectionItem *space = [item itemWithTitle:nil accessibilityIdentifier:@"YTPlusSectionItem" detailTextBlock:nil selectBlock:nil];

    // ── Tweaks ────────────────────────────────────────────────────────────────
    // This row appears ABOVE the "Accounts" section and lets the user configure
    // each bundled tweak (YouPiP, DontEatMyContent, RYD, YTUHD, YouQuality) in one place.
    YTSettingsSectionItem *tweaks = [item itemWithTitle:@"Tweaks"
        accessibilityIdentifier:@"YTPlusSectionItem"
        detailTextBlock:^NSString *{ return @">"; }
        selectBlock:^BOOL(YTSettingsCell *cell, NSUInteger arg1) {
            [self updateYTPlusTweaksSectionWithSettingsVC:settingsVC];
            return YES;
        }];
    [sectionItems addObject:tweaks];

    // ── General ──────────────────────────────────────────────────────────────
    YTSettingsSectionItem *general = [item itemWithTitle:LOC(@"General")
        accessibilityIdentifier:@"YTPlusSectionItem"
        detailTextBlock:^NSString *{ return @">"; }
        selectBlock:^BOOL(YTSettingsCell *cell, NSUInteger arg1) {
            NSArray *rows = @[
                [self switchWithTitle:@"RemoveAds" key:@"noAds"],
                [self switchWithTitle:@"BackgroundPlayback" key:@"backgroundPlayback"]
            ];
            YTSettingsPickerViewController *picker = [[%c(YTSettingsPickerViewController) alloc]
                initWithNavTitle:LOC(@"General") pickerSectionTitle:nil rows:rows
                selectedItemIndex:NSNotFound parentResponder:[self parentResponder]];
            [settingsVC pushViewController:picker];
            return YES;
        }];
    [sectionItems addObject:general];

    // ── Navbar ───────────────────────────────────────────────────────────────
    YTSettingsSectionItem *navbar = [item itemWithTitle:LOC(@"Navbar")
        accessibilityIdentifier:@"YTPlusSectionItem"
        detailTextBlock:^NSString *{ return @">"; }
        selectBlock:^BOOL(YTSettingsCell *cell, NSUInteger arg1) {
            NSMutableArray *rows = [NSMutableArray arrayWithArray:@[
                [self switchWithTitle:@"RemoveCast" key:@"noCast"],
                [self switchWithTitle:@"RemoveNotifications" key:@"noNotifsButton"],
                [self switchWithTitle:@"RemoveSearch" key:@"noSearchButton"],
                [self switchWithTitle:@"RemoveVoiceSearch" key:@"noVoiceSearchButton"]
            ]];
            [rows addObjectsFromArray:@[
                [self switchWithTitle:@"StickyNavbar" key:@"stickyNavbar"],
                [self switchWithTitle:@"NoSubbar" key:@"noSubbar"],
                [self switchWithTitle:@"NoYTLogo" key:@"noYTLogo"],
                [self switchWithTitle:@"PremiumYTLogo" key:@"premiumYTLogo"]
            ]];
            YTSettingsPickerViewController *picker = [[%c(YTSettingsPickerViewController) alloc]
                initWithNavTitle:LOC(@"Navbar") pickerSectionTitle:nil rows:rows
                selectedItemIndex:NSNotFound parentResponder:[self parentResponder]];
            [settingsVC pushViewController:picker];
            return YES;
        }];
    [sectionItems addObject:navbar];

    // ── Overlay ───────────────────────────────────────────────────────────────
    YTSettingsSectionItem *overlay = [item itemWithTitle:LOC(@"Overlay")
        accessibilityIdentifier:@"YTPlusSectionItem"
        detailTextBlock:^NSString *{ return @">"; }
        selectBlock:^BOOL(YTSettingsCell *cell, NSUInteger arg1) {
            NSArray *rows = @[
                [self switchWithTitle:@"HideAutoplay" key:@"hideAutoplay"],
                [self switchWithTitle:@"HideSubs" key:@"hideSubs"],
                [self switchWithTitle:@"NoHudMsgs" key:@"noHUDMsgs"],
                [self switchWithTitle:@"NoPromotionCards" key:@"noPromotionCards"],
                [self switchWithTitle:@"HidePrevNext" key:@"hidePrevNext"],
                [self switchWithTitle:@"ReplacePrevNext" key:@"replacePrevNext"],
                [self switchWithTitle:@"NoDarkBg" key:@"noDarkBg"],
                [self switchWithTitle:@"NoEndScreenCards" key:@"endScreenCards"],
                [self switchWithTitle:@"NoFullscreenActions" key:@"noFullscreenActions"],
                [self switchWithTitle:@"PersistentProgressBar" key:@"persistentProgressBar"],                [self switchWithTitle:@"NoRelatedVids" key:@"noRelatedVids"],                [self switchWithTitle:@"NoWatermarks" key:@"noWatermarks"],
                [self switchWithTitle:@"VideoEndTime" key:@"videoEndTime"],
                [self switchWithTitle:@"24hrFormat" key:@"24hrFormat"]
            ];
            YTSettingsPickerViewController *picker = [[%c(YTSettingsPickerViewController) alloc]
                initWithNavTitle:LOC(@"Overlay") pickerSectionTitle:nil rows:rows
                selectedItemIndex:NSNotFound parentResponder:[self parentResponder]];
            [settingsVC pushViewController:picker];
            return YES;
        }];
    [sectionItems addObject:overlay];

    // ── Player ────────────────────────────────────────────────────────────────
    YTSettingsSectionItem *player = [item itemWithTitle:LOC(@"Player")
        accessibilityIdentifier:@"YTPlusSectionItem"
        detailTextBlock:^NSString *{ return @">"; }
        selectBlock:^BOOL(YTSettingsCell *cell, NSUInteger arg1) {
            NSArray *rows = @[                [self switchWithTitle:@"PortraitFullscreen" key:@"portraitFullscreen"],
                [self switchWithTitle:@"CopyWithTimestamp" key:@"copyWithTimestamp"],
                [self switchWithTitle:@"DisableAutoplay" key:@"disableAutoplay"],
                [self switchWithTitle:@"DisableAutoCaptions" key:@"disableAutoCaptions"],
                [self switchWithTitle:@"NoContentWarning" key:@"noContentWarning"],                [self switchWithTitle:@"DontSnap2Chapter" key:@"dontSnapToChapter"],
                [self switchWithTitle:@"NoTwoFingerSnapToChapter" key:@"noTwoFingerSnapToChapter"],
                [self switchWithTitle:@"PauseOnOverlay" key:@"pauseOnOverlay"],
                [self switchWithTitle:@"RedProgressBar" key:@"redProgressBar"],
                [self switchWithTitle:@"NoFreeZoom" key:@"noFreeZoom"],
                [self switchWithTitle:@"StockVolumeHUD" key:@"stockVolumeHUD"],
                [self switchWithTitle:@"CopyVideoInfo" key:@"copyVideoInfo"],
                [self switchWithTitle:@"PlayerNoRemix" key:@"noPlayerRemixButton"],
                [self switchWithTitle:@"PlayerNoClip" key:@"noPlayerClipButton"],
                [self switchWithTitle:@"DownloadManager" key:@"downloadManager"],
                [self switchWithTitle:@"SaveToPhotos" key:@"downloadSaveToPhotos"],
                [self switchWithTitle:@"AudioDRC" key:@"downloadPreferDRC"],
                [self switchWithTitle:@"PlayerNoDownload" key:@"noPlayerDownloadButton"],
                [self switchWithTitle:@"NoHints" key:@"noHints"],                [self switchWithTitle:@"AutoFullscreen" key:@"autoFullscreen"],
                [self switchWithTitle:@"ExitFullscreen" key:@"exitFullscreen"],
                [self switchWithTitle:@"NoDoubleTap2Seek" key:@"noDoubleTapToSeek"],
                [self switchWithTitle:@"FixPlayback" key:@"fixPlayback"]
            ];
            YTSettingsPickerViewController *picker = [[%c(YTSettingsPickerViewController) alloc]
                initWithNavTitle:LOC(@"Player") pickerSectionTitle:nil rows:rows
                selectedItemIndex:NSNotFound parentResponder:[self parentResponder]];
            [settingsVC pushViewController:picker];
            return YES;
        }];
    [sectionItems addObject:player];

    // ── Shorts ────────────────────────────────────────────────────────────────
    YTSettingsSectionItem *shorts = [item itemWithTitle:LOC(@"Shorts")
        accessibilityIdentifier:@"YTPlusSectionItem"
        detailTextBlock:^NSString *{ return @">"; }
        selectBlock:^BOOL(YTSettingsCell *cell, NSUInteger arg1) {
            NSArray *rows = @[
                [self switchWithTitle:@"ShortsOnlyMode" key:@"shortsOnlyMode"],
                [self switchWithTitle:@"AutoSkipShorts" key:@"autoSkipShorts"],
                [self switchWithTitle:@"HideShorts" key:@"hideShorts"],
                [self switchWithTitle:@"ShortsProgress" key:@"shortsProgress"],
                [self switchWithTitle:@"PinchToFullscreenShorts" key:@"pinchToFullscreenShorts"],
                [self switchWithTitle:@"ShortsToRegular" key:@"shortsToRegular"],
                [self brokenSwitchWithTitle:LOC(@"HideShortsLogo") key:@"hideShortsLogo"],
                [self switchWithTitle:@"HideShortsSearch" key:@"hideShortsSearch"],
                [self brokenSwitchWithTitle:LOC(@"HideShortsCamera") key:@"hideShortsCamera"],
                [self switchWithTitle:@"HideShortsMore" key:@"hideShortsMore"],
                [self switchWithTitle:@"HideCarouselSub" key:@"hideShortsSubscriptions"],
                [self switchWithTitle:@"HideShortsLike" key:@"hideShortsLike"],
                [self switchWithTitle:@"HideShortsDislike" key:@"hideShortsDislike"],
                [self switchWithTitle:@"HideShortsComments" key:@"hideShortsComments"],
                [self switchWithTitle:@"HideShortsRemix" key:@"hideShortsRemix"],
                [self switchWithTitle:@"HideShortsShare" key:@"hideShortsShare"],
                [self brokenSwitchWithTitle:LOC(@"HideShortsAvatars") key:@"hideShortsAvatars"],
                [self switchWithTitle:@"HideShortsThanks" key:@"hideShortsThanks"],
                [self switchWithTitle:@"HideShortsSource" key:@"hideShortsSource"],
                [self switchWithTitle:@"HideShortsUsername" key:@"hideShortsChannelName"],
                [self switchWithTitle:@"HideShortsDescription" key:@"hideShortsDescription"],
                [self switchWithTitle:@"HideShortsAudio" key:@"hideShortsAudioTrack"],
                [self switchWithTitle:@"NoPromotionCards" key:@"hideShortsPromoCards"]
            ];
            YTSettingsPickerViewController *picker = [[%c(YTSettingsPickerViewController) alloc]
                initWithNavTitle:LOC(@"Shorts") pickerSectionTitle:nil rows:rows
                selectedItemIndex:NSNotFound parentResponder:[self parentResponder]];
            [settingsVC pushViewController:picker];
            return YES;
        }];
    [sectionItems addObject:shorts];

    // ── Tab bar ───────────────────────────────────────────────────────────────
    YTSettingsSectionItem *tabbar = [item itemWithTitle:LOC(@"Tabbar")
        accessibilityIdentifier:@"YTPlusSectionItem"
        detailTextBlock:^NSString *{ return @">"; }
        selectBlock:^BOOL(YTSettingsCell *cell, NSUInteger arg1) {
            NSArray *rows = @[
                [self switchWithTitle:@"RemoveLabels" key:@"removeLabels"],
                [self switchWithTitle:@"RemoveIndicators" key:@"removeIndicators"],
                [self switchWithTitle:@"ReExplore" key:@"reExplore"],
                [self switchWithTitle:@"AddExplore" key:@"addExplore"],
                [self switchWithTitle:@"HideShortsTab" key:@"removeShorts"],
                [self switchWithTitle:@"HideSubscriptionsTab" key:@"removeSubscriptions"],
                [self switchWithTitle:@"HideUploadButton" key:@"removeUploads"],
                [self switchWithTitle:@"HideLibraryTab" key:@"removeLibrary"]
            ];
            YTSettingsPickerViewController *picker = [[%c(YTSettingsPickerViewController) alloc]
                initWithNavTitle:LOC(@"Tabbar") pickerSectionTitle:nil rows:rows
                selectedItemIndex:NSNotFound parentResponder:[self parentResponder]];
            [settingsVC pushViewController:picker];
            return YES;
        }];
    [sectionItems addObject:tabbar];

    // ── Version Spoofer ───────────────────────────────────────────────────────
    NSArray *versionList = ytpSpoofVersionList();   // single source of truth (YTPlus.h)

    YTSettingsSectionItem *versionSpooferToggle = [item switchItemWithTitle:@"Version Spoofer"
        titleDescription:@"Spoof the app version reported to YouTube. Useful if an update breaks features. Fully restart YouTube after changing this for it to take effect."
        accessibilityIdentifier:@"YTPlusSectionItem"
        switchOn:ytpBool(@"versionSpooferEnabled")
        switchBlock:^BOOL(YTSettingsCell *cell, BOOL enabled) {
            ytpSetBool(enabled, @"versionSpooferEnabled");
            [settingsVC reloadData];
            return YES;
        }
        settingItemId:0];
    [sectionItems addObject:versionSpooferToggle];

    YTSettingsSectionItem *versionSpooferPicker = [item itemWithTitle:@"Spoofed Version"
        accessibilityIdentifier:@"YTPlusSectionItem"
        detailTextBlock:^NSString *{
            if (!ytpBool(@"versionSpooferEnabled")) return @"Off";
            NSString *cur = ytpString(@"versionSpooferValue");
            return cur.length ? cur : @"Not set";
        }
        selectBlock:^BOOL(YTSettingsCell *cell, NSUInteger arg1) {
            if (!ytpBool(@"versionSpooferEnabled")) return NO;
            NSMutableArray *rows = [NSMutableArray array];
            for (NSString *ver in versionList) {
                [rows addObject:[item checkmarkItemWithTitle:ver titleDescription:nil selectBlock:^BOOL(YTSettingsCell *c, NSUInteger idx) {
                    ytpSetString(ver, @"versionSpooferValue");   // store the string itself
                    [settingsVC reloadData];
                    return YES;
                }]];
            }
            NSString *cur = ytpString(@"versionSpooferValue");
            NSUInteger sel = cur.length ? [versionList indexOfObject:cur] : NSNotFound;
            YTSettingsPickerViewController *picker = [[%c(YTSettingsPickerViewController) alloc]
                initWithNavTitle:@"Spoofed Version" pickerSectionTitle:nil rows:rows
                selectedItemIndex:sel parentResponder:[self parentResponder]];
            [settingsVC pushViewController:picker];
            return YES;
        }];
    [sectionItems addObject:versionSpooferPicker];

    // Live proof: reads exactly what +[YTVersionUtils appVersion] returns right now
    // (the same value embedded in YouTube's API requests). Non-tappable status row.
    YTSettingsSectionItem *versionSpooferLive = [item itemWithTitle:@"Reported to YouTube"
        accessibilityIdentifier:@"YTPlusSectionItem"
        detailTextBlock:^NSString *{
            // Runtime lookup only — never a direct class reference, or dyld will
            // try to bind _OBJC_CLASS_$_YTVersionUtils at load and abort.
            Class vu = NSClassFromString(@"YTVersionUtils");
            if (![vu respondsToSelector:@selector(appVersion)]) return @"?";
            #pragma clang diagnostic push
            #pragma clang diagnostic ignored "-Warc-performSelector-leaks"
            NSString *live = [vu performSelector:@selector(appVersion)];
            #pragma clang diagnostic pop
            return live.length ? live : @"?";
        }
        selectBlock:^BOOL(YTSettingsCell *cell, NSUInteger arg1) { return NO; }];
    [sectionItems addObject:versionSpooferLive];

    // ── Cache ─────────────────────────────────────────────────────────────────
    YTSettingsSectionItem *cacheSection = [item itemWithTitle:@"Cache"
        accessibilityIdentifier:@"YTPlusSectionItem"
        detailTextBlock:^NSString *{ return @">"; }
        selectBlock:^BOOL(YTSettingsCell *cell, NSUInteger arg1) {
            NSArray *rows = @[
                [item itemWithTitle:LOC(@"ClearCache") titleDescription:nil
                    accessibilityIdentifier:@"YTPlusSectionItem"
                    detailTextBlock:^NSString *{ return GetCacheSize(); }
                    selectBlock:^BOOL(YTSettingsCell *c, NSUInteger a) {
                        dispatch_async(dispatch_get_global_queue(DISPATCH_QUEUE_PRIORITY_DEFAULT, 0), ^{
                            NSString *cachePath = NSSearchPathForDirectoriesInDomains(NSCachesDirectory, NSUserDomainMask, YES).firstObject;
                            [[NSFileManager defaultManager] removeItemAtPath:cachePath error:nil];
                        });
                        [[%c(YTToastResponderEvent) eventWithMessage:LOC(@"Done") firstResponder:[self parentResponder]] send];
                        return YES;
                    }],
                [self switchWithTitle:@"ClearCacheOnStartup" key:@"clearCacheOnStartup"],
            ];
            YTSettingsPickerViewController *picker = [[%c(YTSettingsPickerViewController) alloc]
                initWithNavTitle:@"Cache" pickerSectionTitle:nil rows:rows
                selectedItemIndex:NSNotFound parentResponder:[self parentResponder]];
            [settingsVC pushViewController:picker];
            return YES;
        }];
    [sectionItems addObject:cacheSection];

    // ── Other ─────────────────────────────────────────────────────────────────
    YTSettingsSectionItem *other = [item itemWithTitle:LOC(@"Other")
        accessibilityIdentifier:@"YTPlusSectionItem"
        detailTextBlock:^NSString *{ return @">"; }
        selectBlock:^BOOL(YTSettingsCell *cell, NSUInteger arg1) {
            NSArray *rows = @[                [self switchWithTitle:@"HideMerchShelf" key:@"hideMerchShelf"],
                [self switchWithTitle:@"PostManager" key:@"postManager"],
                [self switchWithTitle:@"SaveProfilePhoto" key:@"saveProfilePhoto"],
                [self switchWithTitle:@"CommentManager" key:@"commentManager"],
                [self switchWithTitle:@"FixAlbums" key:@"fixAlbums"],
                [self switchWithTitle:@"NativeShare" key:@"nativeShare"],                [self switchWithTitle:@"RemoveDownloadMenu" key:@"removeDownloadMenu"],
                [self switchWithTitle:@"RemoveWatchLaterMenu" key:@"removeWatchLaterMenu"],
                [self switchWithTitle:@"RemoveSaveToPlaylistMenu" key:@"removeSaveToPlaylistMenu"],
                [self switchWithTitle:@"RemoveShareMenu" key:@"removeShareMenu"],
                [self switchWithTitle:@"RemoveNotInterestedMenu" key:@"removeNotInterestedMenu"],
                [self switchWithTitle:@"RemoveDontRecommendMenu" key:@"removeDontRecommendMenu"],
                [self switchWithTitle:@"RemoveReportMenu" key:@"removeReportMenu"],
                [self switchWithTitle:@"NoContinueWatching" key:@"noContinueWatching"],
                [self switchWithTitle:@"NoSearchHistory" key:@"noSearchHistory"],
                [self switchWithTitle:@"NoRelatedWatchNexts" key:@"noRelatedWatchNexts"],
                [self switchWithTitle:@"StickSortComments" key:@"stickSortComments"],
                [self switchWithTitle:@"HideSortComments" key:@"hideSortComments"],
                [self switchWithTitle:@"DisableRTL" key:@"disableRTL"],
                [self brokenSwitchWithTitle:LOC(@"PlaylistOldMinibar") key:@"playlistOldMinibar"],
            ];
            YTSettingsPickerViewController *picker = [[%c(YTSettingsPickerViewController) alloc]
                initWithNavTitle:LOC(@"Other") pickerSectionTitle:nil rows:rows
                selectedItemIndex:NSNotFound parentResponder:[self parentResponder]];
            [settingsVC pushViewController:picker];
            return YES;
        }];
    [sectionItems addObject:other];
    [sectionItems addObject:space];

    // ── Hold-to-speed picker ──────────────────────────────────────────────────
    NSArray *speedLabels = @[LOC(@"Disabled"), LOC(@"Default"), @"0.25×", @"0.5×", @"0.75×",
                              @"1.0×", @"1.25×", @"1.5×", @"1.75×", @"2.0×", @"3.0×", @"4.0×", @"5.0×"];
    NSArray *speedSelectLabels = @[LOC(@"Disable"), LOC(@"Default"), @"0.25×", @"0.5×", @"0.75×",
                                    @"1.0×", @"1.25×", @"1.5×", @"1.75×", @"2.0×", @"3.0×", @"4.0×", @"5.0×"];
    YTSettingsSectionItem *holdSpeed = [item itemWithTitle:LOC(@"HoldToSpeed")
        accessibilityIdentifier:@"YTPlusSectionItem"
        detailTextBlock:^NSString *{ return speedLabels[ytpInt(@"speedIndex")]; }
        selectBlock:^BOOL(YTSettingsCell *cell, NSUInteger arg1) {
            NSMutableArray *rows = [NSMutableArray array];
            [speedSelectLabels enumerateObjectsUsingBlock:^(NSString *title, NSUInteger i, BOOL *stop) {
                [rows addObject:[item checkmarkItemWithTitle:title titleDescription:nil selectBlock:^BOOL(YTSettingsCell *c, NSUInteger idx) {
                    [settingsVC reloadData];
                    ytpSetInt((int)idx, @"speedIndex");
                    return YES;
                }]];
            }];
            YTSettingsPickerViewController *picker = [[%c(YTSettingsPickerViewController) alloc]
                initWithNavTitle:LOC(@"HoldToSpeed") pickerSectionTitle:nil rows:rows
                selectedItemIndex:ytpInt(@"speedIndex") parentResponder:[self parentResponder]];
            [settingsVC pushViewController:picker];
            return YES;
        }];
    [sectionItems addObject:holdSpeed];

    // ── Auto speed ────────────────────────────────────────────────────────────
    NSArray *autoSpeedLabels = @[@"0.25×", @"0.5×", @"0.75×", @"1.0×", @"1.25×",
                                  @"1.5×", @"1.75×", @"2.0×", @"3.0×", @"4.0×", @"5.0×"];
    YTSettingsSectionItem *autoSpeed = [item itemWithTitle:LOC(@"DefaultPlaybackRate")
        accessibilityIdentifier:@"YTPlusSectionItem"
        detailTextBlock:^NSString *{ return autoSpeedLabels[ytpInt(@"autoSpeedIndex")]; }
        selectBlock:^BOOL(YTSettingsCell *cell, NSUInteger arg1) {
            NSMutableArray *rows = [NSMutableArray array];
            [autoSpeedLabels enumerateObjectsUsingBlock:^(NSString *title, NSUInteger i, BOOL *stop) {
                [rows addObject:[item checkmarkItemWithTitle:title titleDescription:nil selectBlock:^BOOL(YTSettingsCell *c, NSUInteger idx) {
                    [settingsVC reloadData];
                    ytpSetInt((int)idx, @"autoSpeedIndex");
                    return YES;
                }]];
            }];
            YTSettingsPickerViewController *picker = [[%c(YTSettingsPickerViewController) alloc]
                initWithNavTitle:LOC(@"DefaultPlaybackRate") pickerSectionTitle:nil rows:rows
                selectedItemIndex:ytpInt(@"autoSpeedIndex") parentResponder:[self parentResponder]];
            [settingsVC pushViewController:picker];
            return YES;
        }];
    [sectionItems addObject:autoSpeed];

    // ── WiFi quality ──────────────────────────────────────────────────────────
    NSArray *qualityLabels = @[LOC(@"Default"), LOC(@"Best"), @"2160p60", @"2160p",
                                @"1440p60", @"1440p", @"1080p60", @"1080p",
                                @"720p60", @"720p", @"480p", @"360p"];
    YTSettingsSectionItem *wifiQ = [item itemWithTitle:LOC(@"PlaybackQualityOnWiFi")
        accessibilityIdentifier:@"YTPlusSectionItem"
        detailTextBlock:^NSString *{ return qualityLabels[ytpInt(@"wiFiQualityIndex")]; }
        selectBlock:^BOOL(YTSettingsCell *cell, NSUInteger arg1) {
            NSMutableArray *rows = [NSMutableArray array];
            [qualityLabels enumerateObjectsUsingBlock:^(NSString *title, NSUInteger i, BOOL *stop) {
                [rows addObject:[item checkmarkItemWithTitle:title titleDescription:nil selectBlock:^BOOL(YTSettingsCell *c, NSUInteger idx) {
                    [settingsVC reloadData];
                    ytpSetInt((int)idx, @"wiFiQualityIndex");
                    return YES;
                }]];
            }];
            YTSettingsPickerViewController *picker = [[%c(YTSettingsPickerViewController) alloc]
                initWithNavTitle:LOC(@"SelectQuality") pickerSectionTitle:nil rows:rows
                selectedItemIndex:ytpInt(@"wiFiQualityIndex") parentResponder:[self parentResponder]];
            [settingsVC pushViewController:picker];
            return YES;
        }];
    [sectionItems addObject:wifiQ];

    // ── Cell quality ──────────────────────────────────────────────────────────
    YTSettingsSectionItem *cellQ = [item itemWithTitle:LOC(@"PlaybackQualityOnCellular")
        accessibilityIdentifier:@"YTPlusSectionItem"
        detailTextBlock:^NSString *{ return qualityLabels[ytpInt(@"cellQualityIndex")]; }
        selectBlock:^BOOL(YTSettingsCell *cell, NSUInteger arg1) {
            NSMutableArray *rows = [NSMutableArray array];
            [qualityLabels enumerateObjectsUsingBlock:^(NSString *title, NSUInteger i, BOOL *stop) {
                [rows addObject:[item checkmarkItemWithTitle:title titleDescription:nil selectBlock:^BOOL(YTSettingsCell *c, NSUInteger idx) {
                    [settingsVC reloadData];
                    ytpSetInt((int)idx, @"cellQualityIndex");
                    return YES;
                }]];
            }];
            YTSettingsPickerViewController *picker = [[%c(YTSettingsPickerViewController) alloc]
                initWithNavTitle:LOC(@"SelectQuality") pickerSectionTitle:nil rows:rows
                selectedItemIndex:ytpInt(@"cellQualityIndex") parentResponder:[self parentResponder]];
            [settingsVC pushViewController:picker];
            return YES;
        }];
    [sectionItems addObject:cellQ];

    // ── Startup tab ───────────────────────────────────────────────────────────
    NSArray *tabLabels = @[LOC(@"FEwhat_to_watch"), LOC(@"FEexplore"), LOC(@"FEshorts"), LOC(@"FEsubscriptions"), LOC(@"FElibrary")];
    YTSettingsSectionItem *startup = [item itemWithTitle:LOC(@"Startup")
        accessibilityIdentifier:@"YTPlusSectionItem"
        detailTextBlock:^NSString *{ return tabLabels[ytpInt(@"pivotIndex")]; }
        selectBlock:^BOOL(YTSettingsCell *cell, NSUInteger arg1) {
            NSMutableArray *rows = [NSMutableArray array];
            [tabLabels enumerateObjectsUsingBlock:^(NSString *title, NSUInteger i, BOOL *stop) {
                [rows addObject:[item checkmarkItemWithTitle:title titleDescription:nil selectBlock:^BOOL(YTSettingsCell *c, NSUInteger idx) {
                    if ((i == 1 && !ytpBool(@"reExplore") && !ytpBool(@"addExplore")) ||
                        (i == 2 && (ytpBool(@"removeShorts") || ytpBool(@"reExplore"))) ||
                        (i == 3 && ytpBool(@"removeSubscriptions")) ||
                        (i == 4 && ytpBool(@"removeLibrary"))) {
                        YTAlertView *alertView = [%c(YTAlertView) infoDialog];
                        alertView.title = LOC(@"Warning");
                        alertView.subtitle = LOC(@"TabIsHidden");
                        [alertView show];
                        return NO;
                    }
                    [settingsVC reloadData];
                    ytpSetInt((int)idx, @"pivotIndex");
                    return YES;
                }]];
            }];
            YTSettingsPickerViewController *picker = [[%c(YTSettingsPickerViewController) alloc]
                initWithNavTitle:LOC(@"Startup") pickerSectionTitle:nil rows:rows
                selectedItemIndex:ytpInt(@"pivotIndex") parentResponder:[self parentResponder]];
            [settingsVC pushViewController:picker];
            return YES;
        }];
    [sectionItems addObject:startup];

    [sectionItems addObject:[self switchWithTitle:@"DiagnosticLog" key:@"diagnosticLog"]];

    [sectionItems addObject:space];

    // ── About / Contributors / Version ────────────────────────────────────────
    YTSettingsSectionItem *thanks = [item itemWithTitle:LOC(@"Contributors")
        accessibilityIdentifier:@"YTPlusSectionItem"
        detailTextBlock:^NSString *{ return @">"; }
        selectBlock:^BOOL(YTSettingsCell *cell, NSUInteger arg1) {
            NSArray *rows = @[
                [self linkWithTitle:@"Schultzy" description:@"Mod by Schultzy" link:@"https://github.com/"],
                [self linkWithTitle:@"dayanch96" description:@"Original YTPlus tweak creator" link:@"https://github.com/dayanch96"],
                space,
                [self linkWithTitle:@"PoomSmart" description:@"YouTube-X, YTNoPremium, YTClassicVideoQuality, YTShortsProgress, YTReExplore" link:@"https://github.com/PoomSmart/"],
                [self linkWithTitle:@"MiRO92" description:@"YTNoShorts" link:@"https://github.com/MiRO92/YTNoShorts"],
                [self linkWithTitle:@"Tony Million" description:@"Reachability" link:@"https://github.com/tonymillion/Reachability"],
                [self linkWithTitle:@"jkhsjdhjs" description:@"YouTube Native Share" link:@"https://github.com/jkhsjdhjs/youtube-native-share"]
            ];
            YTSettingsPickerViewController *picker = [[%c(YTSettingsPickerViewController) alloc]
                initWithNavTitle:LOC(@"About") pickerSectionTitle:LOC(@"Credits") rows:rows
                selectedItemIndex:NSNotFound parentResponder:[self parentResponder]];
            [settingsVC pushViewController:picker];
            return YES;
        }];
    [sectionItems addObject:thanks];

    YTSettingsSectionItem *version = [item itemWithTitle:LOC(@"Version")
        accessibilityIdentifier:@"YTPlusSectionItem"
        detailTextBlock:^NSString *{ return @(OS_STRINGIFY(TWEAK_VERSION)); }
        selectBlock:^BOOL(YTSettingsCell *cell, NSUInteger arg1) {
            NSArray *rows = @[
                [item itemWithTitle:LOC(@"ExportPreferences") titleDescription:LOC(@"ExportPreferencesDesc")
                    accessibilityIdentifier:@"YTPlusSectionItem"
                    detailTextBlock:nil
                    selectBlock:^BOOL(YTSettingsCell *c, NSUInteger a) {
                        [UIPasteboard generalPasteboard].string = [YTPUserDefaults exportedSettings];
                        [[%c(YTToastResponderEvent) eventWithMessage:LOC(@"Copied") firstResponder:[self parentResponder]] send];
                        return YES;
                    }],
                [item itemWithTitle:LOC(@"ImportPreferences") titleDescription:LOC(@"ImportPreferencesDesc")
                    accessibilityIdentifier:@"YTPlusSectionItem"
                    detailTextBlock:nil
                    selectBlock:^BOOL(YTSettingsCell *c, NSUInteger a) {
                        YTAlertView *alertView = [%c(YTAlertView) confirmationDialogWithAction:^{
                            if ([YTPUserDefaults importSettings:[UIPasteboard generalPasteboard].string])
                                YTPCloseApp();
                            else
                                [[%c(YTToastResponderEvent) eventWithMessage:LOC(@"Error.FailedToImport") firstResponder:[self parentResponder]] send];
                        }
                        actionTitle:LOC(@"Yes")
                        cancelTitle:LOC(@"No")];
                        alertView.title = LOC(@"Warning");
                        alertView.subtitle = LOC(@"ImportClipboardMessage");
                        [alertView show];
                        return YES;
                    }],
                [item itemWithTitle:LOC(@"ResetSettings") titleDescription:nil
                    accessibilityIdentifier:@"YTPlusSectionItem"
                    detailTextBlock:nil
                    selectBlock:^BOOL(YTSettingsCell *c, NSUInteger a) {
                        YTAlertView *alertView = [%c(YTAlertView) confirmationDialogWithAction:^{
                            [YTPUserDefaults resetUserDefaults];
                            YTPCloseApp();
                        }
                        actionTitle:LOC(@"Yes")
                        cancelTitle:LOC(@"No")];
                        alertView.title = LOC(@"Warning");
                        alertView.subtitle = LOC(@"ResetMessage");
                        [alertView show];
                        return YES;
                    }]
            ];
            YTSettingsPickerViewController *picker = [[%c(YTSettingsPickerViewController) alloc]
                initWithNavTitle:LOC(@"About") pickerSectionTitle:nil rows:rows
                selectedItemIndex:NSNotFound parentResponder:[self parentResponder]];
            [settingsVC pushViewController:picker];
            return YES;
        }];
    [sectionItems addObject:version];

    BOOL isNew = [vc respondsToSelector:@selector(setSectionItems:forCategory:title:icon:titleDescription:headerHidden:)];
    if (isNew) {
        YTIIcon *icon = [%c(YTIIcon) new];
        icon.iconType = 267;
        [vc setSectionItems:sectionItems forCategory:YTPlusSection title:@"YouTube Plus Revanced" icon:(UIImage *)icon titleDescription:nil headerHidden:NO];
    } else {
        [vc setSectionItems:sectionItems forCategory:YTPlusSection title:@"YouTube Plus Revanced" titleDescription:nil headerHidden:NO];
    }
}

- (void)updateSectionForCategory:(NSUInteger)category withEntry:(id)entry {
    if (category == YTPlusSection) {
        [self updateYTPlusSectionWithEntry:entry];
        return;
    }
    %orig;
}

%end

// ─── Belt-and-suspenders: direct hook on YTSettingsViewController ─────────────

%hook YTSettingsViewController
- (void)loadWithModel:(id)model {
    %orig;
    static BOOL ytpRegistered = NO;
    if (!ytpRegistered) {
        YTSettingsSectionItemManager *mgr = nil;
        for (NSString *key in @[@"_sectionItemManager", @"_settingsSectionItemManager", @"_itemManager", @"_manager"]) {
            @try { mgr = [self valueForKey:key]; } @catch (...) {}
            if (mgr && [mgr respondsToSelector:@selector(updateYTPlusSectionWithEntry:)]) break;
            mgr = nil;
        }
        if (mgr) {
            ytpRegistered = YES;
            [mgr updateYTPlusSectionWithEntry:nil];
        }
    }
}
%end
