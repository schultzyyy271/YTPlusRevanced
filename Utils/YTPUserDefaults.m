#import "YTPUserDefaults.h"

@implementation YTPUserDefaults

static NSString *const kDefaultsSuiteName = @"com.community.youtubeplusrevanced";

+ (YTPUserDefaults *)standardUserDefaults {
    static dispatch_once_t onceToken;
    static YTPUserDefaults *defaults = nil;

    dispatch_once(&onceToken, ^{
        defaults = [[self alloc] initWithSuiteName:kDefaultsSuiteName];
        [defaults registerYTPDefaults];
    });

    return defaults;
}

- (void)reset {
    [self removePersistentDomainForName:kDefaultsSuiteName];
}

// Switches the Tweaks panel (Settings.x) stores in the app's own defaults
+ (NSArray<NSString *> *)bundledTweakKeys {
    return @[
        @"YouPiPEnabled", @"PiPActivationMethodKey", @"PiPActivationMethod2Key", @"PiPAllActivationMethodKey",
        @"NoMiniPlayerPiPKey", @"CompatibilityModeKey", @"YTVideoOverlay-YouPiP-Position",
        @"DEMC_enabled", @"DEMC_disableAmbientMode", @"DEMC_enableForAllVideos", @"DEMC_colorViewsEnabled",
        @"RYD-ENABLED", @"RYD-VOTE-SUBMISSION", @"RYD-EXACT-NUMBER", @"RYD-EXACT-LIKE-NUMBER",
        @"RYD-USE-RAW-DATA", @"RYD-USE-LIKE-DATA",
        @"EnableVP9", @"AllVP9", @"DisableServerABR",
        @"YouQuality", @"YTVideoOverlay-YouQuality-Position",
        @"GonerinoEnabled", @"GonerinoShowButton", @"GonerinoPeopleWatched", @"GonerinoMightLike",
        @"nightMode_level", @"fullscreen_mode", @"hideAISummaries_enabled", @"virtualBezel_enabled", @"fixCasting_enabled",
    ];
}

+ (void)resetUserDefaults {
    [[self standardUserDefaults] reset];
    for (NSString *key in [self bundledTweakKeys]) [NSUserDefaults.standardUserDefaults removeObjectForKey:key];

    NSString *documents = NSSearchPathForDirectoriesInDomains(NSDocumentDirectory, NSUserDomainMask, YES).firstObject;
    NSURL *sponsorBlock = [NSURL fileURLWithPath:[documents stringByAppendingPathComponent:@"iSponsorBlock.plist"]];
    NSString *userID = [NSDictionary dictionaryWithContentsOfURL:sponsorBlock error:nil][@"userID"];
    [NSFileManager.defaultManager removeItemAtURL:sponsorBlock error:nil];
    if (userID) [@{ @"userID": userID } writeToURL:sponsorBlock error:nil];
}

+ (NSString *)exportedSettings {
    NSMutableDictionary *tweaks = [NSMutableDictionary dictionary];
    for (NSString *key in [self bundledTweakKeys]) {
        id value = [NSUserDefaults.standardUserDefaults objectForKey:key];
        if ([value isKindOfClass:NSNumber.class]) tweaks[key] = value;
    }
    NSDictionary *settings = @{
        @"YTPlus": [[self standardUserDefaults] persistentDomainForName:kDefaultsSuiteName] ?: @{},
        @"Tweaks": tweaks,
    };
    NSData *data = [NSPropertyListSerialization dataWithPropertyList:settings format:NSPropertyListXMLFormat_v1_0 options:0 error:nil];
    return [[NSString alloc] initWithData:data encoding:NSUTF8StringEncoding];
}

+ (BOOL)importSettings:(NSString *)text {
    NSData *data = [text dataUsingEncoding:NSUTF8StringEncoding];
    NSDictionary *settings = data ? [NSPropertyListSerialization propertyListWithData:data options:0 format:NULL error:nil] : nil;
    if (![settings isKindOfClass:NSDictionary.class]) return NO;
    NSDictionary *own = settings[@"YTPlus"], *tweaks = settings[@"Tweaks"];
    if (![own isKindOfClass:NSDictionary.class] || ![tweaks isKindOfClass:NSDictionary.class]) return NO;

    // Clipboard text is untrusted: only known keys, and only with the type the code expects
    NSDictionary *known = [self defaultSettings];
    NSMutableDictionary *accepted = [NSMutableDictionary dictionary];
    for (NSString *key in known) {
        id value = own[key];
        Class type = [known[key] isKindOfClass:NSString.class] ? NSString.class : NSNumber.class;
        if ([value isKindOfClass:type]) accepted[key] = value;
    }
    [[self standardUserDefaults] setPersistentDomain:accepted forName:kDefaultsSuiteName];
    for (NSString *key in [self bundledTweakKeys]) {
        id value = tweaks[key];
        if ([value isKindOfClass:NSNumber.class])
            [NSUserDefaults.standardUserDefaults setObject:value forKey:key];
        else
            [NSUserDefaults.standardUserDefaults removeObjectForKey:key];
    }
    return YES;
}

- (void)registerYTPDefaults {
    [self registerDefaults:[self.class defaultSettings]];
}

+ (NSDictionary<NSString *, id> *)defaultSettings {
    return @{
        // Version spoofer
        @"versionSpooferEnabled": @NO,
        @"versionSpooferValue":   @"",
        @"hideMerchShelf":        @YES,

        // Core — on by default
        @"noAds":              @YES,
        @"backgroundPlayback": @YES,

        // Playback defaults
        @"speedIndex":         @1,   // index 1 = 2.0x hold speed
        @"autoSpeedIndex":     @3,   // index 3 = 1.0x (no auto-speed)
        @"wiFiQualityIndex":   @0,   // 0 = auto
        @"cellQualityIndex":   @0,

        // Tab bar defaults
        @"pivotIndex":         @0,   // 0 = Home

        // Features off by default (user enables what they want)
        @"removeUploads":      @NO,
        @"removeLibrary":      @NO,
        @"removeSubscriptions":@NO,
        @"removeExplore":      @NO,
        @"addExplore":         @NO,
        @"reExplore":          @NO,
        @"hideShorts":         @NO,
        @"autoSkipShorts":     @NO,
        @"shortsOnlyMode":     @NO,
        @"noHUDMsgs":          @NO,
        @"noContinueWatching": @NO,
        @"redProgressBar":     @NO,
        @"disableRTL":         @NO,
        @"fixAlbums":          @NO,
        @"advancedMode":       @NO,
        @"advancedModeReminder": @NO,

        // Player button hiding
        @"noPlayerClipButton":     @NO,
        @"noPlayerDownloadButton": @NO,
        @"noPlayerRemixButton":    @NO,

        // Shorts UI
        @"hideShortsAvatars":       @NO,
        @"hideShortsComments":      @NO,
        @"hideShortsDislike":       @NO,
        @"hideShortsLike":          @NO,
        @"hideShortsRemix":         @NO,
        @"hideShortsShare":         @NO,
        @"hideShortsSubscriptions": @NO,
        @"resumeShorts":            @NO,

        // Shorts features
        @"stopDoomScrolling":       @NO,
        @"shortsToRegular":         @NO,
        @"shortsProgress":          @NO,
        @"pinchToFullscreenShorts": @NO,
        @"hideShortsAudioTrack":    @NO,
        @"hideShortsCamera":        @NO,
        @"hideShortsChannelName":   @NO,
        @"hideShortsDescription":   @NO,
        @"hideShortsLogo":          @NO,
        @"hideShortsMore":          @NO,
        @"hideShortsPromoCards":    @NO,
        @"hideShortsSearch":        @NO,
        @"hideShortsSource":        @NO,
        @"hideShortsThanks":        @NO,

        // Download/share
        @"removeDownloadMenu":  @NO,
        @"nativeShare":         @NO,
        @"copyVideoInfo":       @NO,

        // Player features
        @"autoFullscreen":          @NO,
        @"classicQuality":          @NO,
        @"disableAutoCaptions":     @NO,
        @"disableAutoplay":         @NO,
        @"dontSnapToChapter":       @NO,
        @"endScreenCards":          @NO,
        @"exitFullscreen":          @NO,
        @"extraSpeedOptions":       @NO,
        @"fixPlayback":             @NO,
        @"hideAutoplay":            @NO,
        @"hidePrevNext":            @NO,
        @"miniplayer":              @NO,
        @"noCast":                  @NO,
        @"noContentWarning":        @NO,
        @"noDarkBg":                @NO,
        @"noDoubleTapToSeek":       @NO,
        @"noFreeZoom":              @NO,
        @"noFullscreenActions":     @NO,
        @"noHints":                 @NO,
        @"noNotifsButton":          @NO,
        @"noPromotionCards":        @NO,
        @"noRelatedVids":           @NO,
        @"noRelatedWatchNexts":     @NO,
        @"noSearchButton":          @NO,
        @"noSearchHistory":         @NO,
        @"noSubbar":                @NO,
        @"noTwoFingerSnapToChapter":@NO,
        @"noVoiceSearchButton":     @NO,
        @"noWatermarks":            @NO,
        @"noYTLogo":                @NO,
        @"pauseOnOverlay":          @NO,
        @"persistentProgressBar":   @NO,
        @"playlistOldMinibar":      @NO,
        @"portraitFullscreen":       @NO,
        @"premiumYTLogo":           @NO,
        @"replacePrevNext":         @NO,
        @"stickyNavbar":            @NO,
        @"stockVolumeHUD":          @NO,
        @"videoEndTime":            @NO,
        @"24hrFormat":              @NO,
        @"copyWithTimestamp":        @NO,
        @"stickSortComments":       @NO,
        @"hideSortComments":        @NO,
        @"hideSubs":                @NO,
        @"clearCacheOnStartup":     @NO,
        @"diagnosticLog":           @NO,
        @"removeShorts":            @NO,
        @"removeIndicators":        @NO,
        @"removeLabels":            @NO,
        @"removePlayNext":          @NO,
        @"removeDontRecommendMenu": @NO,
        @"removeNotInterestedMenu": @NO,
        @"removeReportMenu":        @NO,
        @"removeSaveToPlaylistMenu":@NO,
        @"removeShareMenu":         @NO,
        @"removeWatchLaterMenu":    @NO,
        @"downloadManager":         @YES,
        @"downloadSaveToPhotos":    @NO,
        @"downloadPreferDRC":       @NO,
        @"postManager":             @NO,
        @"commentManager":          @NO,
        @"saveProfilePhoto":        @NO,
    };
}

@end
