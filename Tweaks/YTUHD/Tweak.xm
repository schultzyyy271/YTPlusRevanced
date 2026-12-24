#import <CoreMedia/CoreMedia.h>
#import <Foundation/NSProcessInfo.h>
#import <Foundation/NSString.h>
#import <HBLog.h>
#import <substrate.h>
#import <sys/sysctl.h>
#import <mach-o/dyld.h>
#import <mach-o/getsect.h>
#import <string.h>
#import <objc/runtime.h>
#import <version.h>
#import "Header.h"

// Locate a byte pattern in the __TEXT,__text section of the loaded image whose path ends with
// imageSuffix. Replaces libundirect_find (libundirect_dynamic.h returns NULL whenever
// /usr/lib/libundirect.dylib is absent, e.g. every sideloaded install).
static void *findInImageText(const char *imageSuffix, const uint8_t *pattern, size_t length) {
    size_t suffixLength = strlen(imageSuffix);
    for (uint32_t i = 0; i < _dyld_image_count(); i++) {
        const char *name = _dyld_get_image_name(i);
        size_t nameLength = name ? strlen(name) : 0;
        if (nameLength < suffixLength || strcmp(name + nameLength - suffixLength, imageSuffix) != 0)
            continue;
        unsigned long size = 0;
        uint8_t *text = getsectiondata((const struct mach_header_64 *)_dyld_get_image_header(i), "__TEXT", "__text", &size);
        return text ? memmem(text, size, pattern, length) : NULL;
    }
    return NULL;
}

typedef struct {
    const unsigned int *data;
    uint64_t length;
} Span;

extern "C" {
    BOOL UseVP9();
    BOOL AllVP9();
    BOOL DisableServerABR();
}

// Remove any <= 1080p VP9 formats if AllVP9 is disabled
NSArray <MLFormat *> *filteredFormats(NSArray <MLFormat *> *formats) {
    if (AllVP9()) return formats;
    NSPredicate *predicate = [NSPredicate predicateWithBlock:^BOOL(MLFormat *format, NSDictionary *bindings) {
        if (![format isKindOfClass:%c(MLFormat)]) return YES;
        NSString *qualityLabel = [format qualityLabel];
        BOOL isHighRes = [qualityLabel hasPrefix:@"2160p"] || [qualityLabel hasPrefix:@"1440p"];
        BOOL isVP9orAV1 = [[format MIMEType] videoCodec] == 'vp09' || [[format MIMEType] videoCodec] == 'av01';
        return (isHighRes && isVP9orAV1) || !isVP9orAV1;
    }];
    return [formats filteredArrayUsingPredicate:predicate];
}

static void hookFormatsBase(YTIHamplayerConfig *config) {
    if ([config.videoAbrConfig respondsToSelector:@selector(setPreferSoftwareHdrOverHardwareSdr:)])
        config.videoAbrConfig.preferSoftwareHdrOverHardwareSdr = YES;
    if ([config respondsToSelector:@selector(setDisableResolveOverlappingQualitiesByCodec:)])
        config.disableResolveOverlappingQualitiesByCodec = NO;
    // 21.51.1 removed streamFilter. HAM's software codec limits are now a constant 0 (= drop), but the
    // filter asks SupportsCodec first, and the hook below already answers YES for AV1.
    if (![config respondsToSelector:@selector(streamFilter)]) return;
    YTIHamplayerStreamFilter *filter = config.streamFilter;
    filter.enableVideoCodecSplicing = YES;
    filter.av1.maxArea = MAX_PIXELS;
    filter.av1.maxFps = MAX_FPS;
    filter.vp9.maxArea = MAX_PIXELS;
    filter.vp9.maxFps = MAX_FPS;
}

static void hookFormats(MLABRPolicy *self) {
    hookFormatsBase([self valueForKey:@"_hamplayerConfig"]);
}

%hook MLABRPolicy

- (void)setFormats:(NSArray *)formats {
    hookFormats(self);
    %orig(filteredFormats(formats));
}

%end

// MLABRPolicyOld removed in 21.16.2

// MLABRPolicyNew removed in 21.16.2

%hook MLHAMPlayerItem

- (void)load {
    hookFormatsBase([self valueForKey:@"_hamplayerConfig"]);
    %orig;
}

- (void)loadWithInitialSeekRequired:(BOOL)initialSeekRequired initialSeekTime:(double)initialSeekTime {
    hookFormatsBase([self valueForKey:@"_hamplayerConfig"]);
    %orig;
}

%end

// YTIHamplayerHotConfig libvpx methods removed in 21.16.2

%hook YTColdConfig

- (BOOL)iosPlayerClientSharedConfigPopulateSwAv1MediaCapabilities {
    return YES;
}

- (BOOL)iosPlayerClientSharedConfigDisableLibvpxDecoder {
    return NO;
}

%end

%hook YTHotConfig

- (BOOL)iosPlayerClientSharedConfigDisableServerDrivenAbr {
    return DisableServerABR() ? YES : %orig;
}

- (BOOL)iosPlayerClientSharedConfigHamplayerPrepareVideoDecoderForAvsbdl {
    return YES;
}

- (BOOL)iosPlayerClientSharedConfigHamplayerAlwaysEnqueueDecodedSampleBuffersToAvsbdl {
    return YES;
}

%end

%hook HAMDefaultABRPolicy

- (id)getSelectableFormatDataAndReturnError:(NSError **)error {
    [self setValue:@(NO) forKey:@"_postponePreferredFormatFiltering"];
    // @try {
    //     HAMDefaultABRPolicyConfig config = MSHookIvar<HAMDefaultABRPolicyConfig>(self, "_config");
    //     config.softwareAV1Filter.maxArea = MAX_PIXELS;
    //     config.softwareAV1Filter.maxFPS = MAX_FPS;
    //     config.softwareVP9Filter.maxArea = MAX_PIXELS;
    //     config.softwareVP9Filter.maxFPS = MAX_FPS;
    //     MSHookIvar<HAMDefaultABRPolicyConfig>(self, "_config") = config;
    // } @catch (id ex) {}
    return filteredFormats(%orig);
}

- (void)setFormats:(NSArray *)formats {
    [self setValue:@(YES) forKey:@"_postponePreferredFormatFiltering"];
    // @try {
    //     HAMDefaultABRPolicyConfig config = MSHookIvar<HAMDefaultABRPolicyConfig>(self, "_config");
    //     config.softwareAV1Filter.maxArea = MAX_PIXELS;
    //     config.softwareAV1Filter.maxFPS = MAX_FPS;
    //     config.softwareVP9Filter.maxArea = MAX_PIXELS;
    //     config.softwareVP9Filter.maxFPS = MAX_FPS;
    //     MSHookIvar<HAMDefaultABRPolicyConfig>(self, "_config") = config;
    // } @catch (id ex) {}
    %orig(filteredFormats(formats));
}

%end

%hook MLHLSStreamSelector

- (void)didLoadHLSMasterPlaylist:(id)arg1 {
    %orig;
    MLHLSMasterPlaylist *playlist = [self valueForKey:@"_completeMasterPlaylist"];
    (void)playlist; // accessed via KVC; suppress unused warning
}

%end

// Per thread: only the decoder factory call in progress may see the override
static __thread BOOL overrideSupportsCodec = NO;

%hook MLVideoDecoderFactory

- (id)videoDecoderWithDelegate:(id)delegate delegateQueue:(id)delegateQueue formatDescription:(id)formatDescription pixelBufferAttributes:(id)pixelBufferAttributes preferredOutputFormats:(Span)preferredOutputFormats error:(NSError **)error {
    HBLogDebug(@"YTUHD - MLVideoDecoderFactory videoDecoderWithDelegate called");
    overrideSupportsCodec = YES;
    id decoder = %orig;
    overrideSupportsCodec = NO;
    return decoder;
}

- (id)videoDecoderWithDelegate:(id)delegate delegateQueue:(id)delegateQueue formatDescription:(id)formatDescription pixelBufferAttributes:(id)pixelBufferAttributes setPixelBufferTypeOnlyIfEmpty:(BOOL)setPixelBufferTypeOnlyIfEmpty error:(NSError **)error {
    HBLogDebug(@"YTUHD - MLVideoDecoderFactory videoDecoderWithDelegate called");
    overrideSupportsCodec = YES;
    id decoder = %orig;
    overrideSupportsCodec = NO;
    return decoder;
}

- (id)videoDecoderWithDelegate:(id)delegate delegateQueue:(id)delegateQueue formatDescription:(id)formatDescription pixelBufferAttributes:(id)pixelBufferAttributes error:(NSError **)error {
    HBLogDebug(@"YTUHD - MLVideoDecoderFactory videoDecoderWithDelegate called");
    overrideSupportsCodec = YES;
    id decoder = %orig;
    overrideSupportsCodec = NO;
    return decoder;
}

%end

%hook HAMDefaultVideoDecoderFactory

- (id)videoDecoderWithDelegate:(id)delegate delegateQueue:(id)delegateQueue formatDescription:(id)formatDescription pixelBufferAttributes:(id)pixelBufferAttributes preferredOutputFormats:(Span)preferredOutputFormats error:(NSError **)error {
    HBLogDebug(@"YTUHD - HAMDefaultVideoDecoderFactory videoDecoderWithDelegate called");
    overrideSupportsCodec = YES;
    id decoder = %orig;
    overrideSupportsCodec = NO;
    return decoder;
}

- (id)videoDecoderWithDelegate:(id)delegate delegateQueue:(id)delegateQueue formatDescription:(id)formatDescription pixelBufferAttributes:(id)pixelBufferAttributes setPixelBufferTypeOnlyIfEmpty:(BOOL)setPixelBufferTypeOnlyIfEmpty error:(NSError **)error {
    HBLogDebug(@"YTUHD - HAMDefaultVideoDecoderFactory videoDecoderWithDelegate called");
    overrideSupportsCodec = YES;
    id decoder = %orig;
    overrideSupportsCodec = NO;
    return decoder;
}

- (id)videoDecoderWithDelegate:(id)delegate delegateQueue:(id)delegateQueue formatDescription:(id)formatDescription pixelBufferAttributes:(id)pixelBufferAttributes error:(NSError **)error {
    HBLogDebug(@"YTUHD - HAMDefaultVideoDecoderFactory videoDecoderWithDelegate called");
    overrideSupportsCodec = YES;
    id decoder = %orig;
    overrideSupportsCodec = NO;
    return decoder;
}

%end

// YTIIosOnesieHotConfig prepareVideoDecoder removed in 21.16.2

%group Codec

// YouTube shipped a software VP9 decoder (HAMVPXVideoDecoder / libvpx) up to ~21.24.3. 21.41.5
// removed it: the decoder factories only fall back to software for AV1 (HAMDav1dVideoDecoder) and
// fail VP9 with "unsupported_video_codec" (HAM error 2103). Forcing NO for VP9 without libvpx would
// break every VP9 stream, and claiming YES would advertise VP9 the device cannot decode, so VP9
// gets the real hardware answer in that case.
static BOOL hasSoftwareVP9 = NO;

// 21.41.5 added a second BOOL parameter (captured for the one-time capability probe); older builds
// take one argument and ignore the extra register.
BOOL (*SupportsCodec)(CMVideoCodecType codec, BOOL arg2) = NULL;
%hookf(BOOL, SupportsCodec, CMVideoCodecType codec, BOOL arg2) {
    if (codec == kCMVideoCodecType_VP9 && !hasSoftwareVP9)
        return %orig;
    // The factory uses the hardware AV1 decoder on YES and dav1d on NO, so give it the real answer
    if (codec == kCMVideoCodecType_AV1 && overrideSupportsCodec)
        return %orig;
    if (codec == kCMVideoCodecType_VP9 && overrideSupportsCodec) {
        HBLogDebug(@"YTUHD - SupportsCodec called for codec: %d, returning NO", codec);
        return NO;
    }
    return YES;
}

%end

%group Spoofing

%hook UIDevice

- (NSString *)systemVersion {
    return @"15.8.6";
}

%end

%hook NSProcessInfo

- (NSOperatingSystemVersion)operatingSystemVersion {
    NSOperatingSystemVersion version;
    version.majorVersion = 15;
    version.minorVersion = 8;
    version.patchVersion = 6;
    return version;
}

%end

%hookf(int, sysctlbyname, const char *name, void *oldp, size_t *oldlenp, void *newp, size_t newlen) {
    if (strcmp(name, "kern.osversion") == 0) {
        int ret = %orig;
        if (oldp) {
            strcpy((char *)oldp, IOS_BUILD);
            *oldlenp = strlen(IOS_BUILD);
        }
        return ret;
    }
    return %orig;
}

%end

%ctor {
    if (!UseVP9()) return;
    %init;
    uint8_t pattern1[] = {
        0x28, 0x66, 0x8c, 0x52,
        0xc8, 0x2e, 0xac, 0x72,
        0x1f, 0x00, 0x08, 0x6b,
        0x61, 0x00, 0x00, 0x54
    };
    uint8_t pattern2[] = {
        0xf4, 0x4f, 0xbe, 0xa9,
        0xfd, 0x7b, 0x01, 0xa9,
        0xfd, 0x43, 0x00, 0x91,
        0x28, 0x66, 0x8c, 0x52,
        0xc8, 0x2e, 0xac, 0x72
    };
    NSString *bundlePath = [NSString stringWithFormat:@"%@/Frameworks/Module_Framework.framework", NSBundle.mainBundle.bundlePath];
    NSBundle *bundle = [NSBundle bundleWithPath:bundlePath];
    const char *binary;
    if (bundle) {
        [bundle load];
        binary = "/Module_Framework";
    } else
        binary = "/YouTube";
    // Both patterns begin at the function entry, so the match address is the function itself.
    SupportsCodec = (BOOL (*)(CMVideoCodecType, BOOL))findInImageText(binary, pattern1, sizeof(pattern1));
    if (SupportsCodec == NULL)
        SupportsCodec = (BOOL (*)(CMVideoCodecType, BOOL))findInImageText(binary, pattern2, sizeof(pattern2));
    HBLogDebug(@"YTUHD: SupportsCodec: %d", SupportsCodec != NULL);
    if (SupportsCodec) {
        hasSoftwareVP9 = objc_getClass("HAMVPXVideoDecoder") != nil;
        %init(Codec);
    }
    if (!IS_IOS_OR_NEWER(iOS_15_0)) {
        %init(Spoofing);
    }
}