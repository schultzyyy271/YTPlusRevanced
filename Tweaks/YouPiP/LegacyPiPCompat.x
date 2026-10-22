#import "Header.h"
#import "YouPiP_Compat.h"
#import "YTPDiag.h"
#import <version.h>

extern BOOL TweakEnabled();
extern BOOL isPictureInPictureActive(MLPIPController *);

BOOL hasSampleBufferPiP = NO;
BOOL isLegacyVersion = NO;

BOOL LegacyPiP() {
    return isLegacyVersion ? YES : [[NSUserDefaults standardUserDefaults] boolForKey:CompatibilityModeKey];
}

static void forceRenderViewTypeBase(YTIHamplayerConfig *hamplayerConfig) {
    if (!hamplayerConfig || !LegacyPiP()) return;
    hamplayerConfig.renderViewType = 2;
}

static void forceRenderViewTypeHot(YTIHamplayerHotConfig *hamplayerHotConfig) {
    if (!hamplayerHotConfig || !LegacyPiP()) return;
    hamplayerHotConfig.renderViewType = 2;
}

static void forceRenderViewType(YTHotConfig *hotConfig) {
    YTIHamplayerHotConfig *hamplayerHotConfig = [hotConfig hamplayerHotConfig];
    forceRenderViewTypeHot(hamplayerHotConfig);
}

MLPIPController *(*InjectMLPIPController)(void);
YTSystemNotifications *(*InjectYTSystemNotifications)(void);
YTBackgroundabilityPolicy *(*InjectYTBackgroundabilityPolicy)(void);
YTPlayerViewControllerConfig *(*InjectYTPlayerViewControllerConfig)(void);
YTHotConfig *(*InjectYTHotConfig)(void);

%group WithInjection

YTPlayerPIPController *initPlayerPiPControllerIfNeeded(YTPlayerPIPController *controller, id delegate, id parentResponder) {
    if (controller) return controller;
    controller = [[%c(YTPlayerPIPController) alloc] init];
    MLPIPController *pip = InjectMLPIPController();
    YTSystemNotifications *systemNotifications = InjectYTSystemNotifications();
    YTBackgroundabilityPolicy *bgPolicy = InjectYTBackgroundabilityPolicy();
    YTPlayerViewControllerConfig *playerConfig = InjectYTPlayerViewControllerConfig();
    [controller setValue:pip forKey:@"_pipController"];
    [controller setValue:bgPolicy forKey:@"_backgroundabilityPolicy"];
    [controller setValue:playerConfig forKey:@"_config"];
    @try {
        YTHotConfig *config = InjectYTHotConfig();
        [controller setValue:config forKey:@"_hotConfig"];
    } @catch (id ex) {}
    if (parentResponder) {
        @try {
            [controller setValue:parentResponder forKey:@"_parentResponder"];
        } @catch (id ex) {}
    }
    [controller setValue:delegate forKey:@"_delegate"];
    [bgPolicy addBackgroundabilityPolicyObserver:controller];
    [pip addPIPControllerObserver:controller];
    [systemNotifications addSystemNotificationsObserver:controller];
    return controller;
}

%hook YTPlayerPIPController

- (instancetype)initWithDelegate:(id)delegate {
    return initPlayerPiPControllerIfNeeded(%orig, delegate, nil);
}

- (instancetype)initWithDelegate:(id)delegate parentResponder:(id)parentResponder {
    return initPlayerPiPControllerIfNeeded(%orig, delegate, parentResponder);
}

%end

%hook YTAutonavEndscreenController

- (instancetype)initWithParentResponder:(id)arg1 config:(id)arg2 imageService:(id)arg3 lastActionController:(id)arg4 reachabilityController:(id)arg5 endscreenDelegate:(id)arg6 {
    self = %orig;
    if (self && [self valueForKey:@"_pipController"] == nil)
        [self setValue:InjectMLPIPController() forKey:@"_pipController"];
    return self;
}

- (instancetype)initWithParentResponder:(id)arg1 config:(id)arg2 lastActionController:(id)arg3 reachabilityController:(id)arg4 endscreenDelegate:(id)arg5 {
    self = %orig;
    if (self && [self valueForKey:@"_pipController"] == nil)
        [self setValue:InjectMLPIPController() forKey:@"_pipController"];
    return self;
}

// 21.24.3: lastActionController: → lastActionProvider:, imageService: dropped
- (instancetype)initWithParentResponder:(id)arg1 config:(id)arg2 lastActionProvider:(id)arg3 reachabilityController:(id)arg4 endscreenDelegate:(id)arg5 {
    self = %orig;
    YTPDIAG(@"YouPiP: autonav initWithParentResponder...lastActionProvider fired (21.24.3 path)");
    if (self && [self valueForKey:@"_pipController"] == nil)
        [self setValue:InjectMLPIPController() forKey:@"_pipController"];
    return self;
}

%end

%hook MLHAMQueuePlayer

- (instancetype)initWithStickySettings:(MLPlayerStickySettings *)stickySettings playerViewProvider:(MLPlayerPoolImpl *)playerViewProvider playerConfiguration:(void *)playerConfiguration {
    self = %orig;
    if (self && [self valueForKey:@"_pipController"] == nil)
        [self setValue:InjectMLPIPController() forKey:@"_pipController"];
    return self;
}

- (instancetype)initWithStickySettings:(MLPlayerStickySettings *)stickySettings playerViewProvider:(MLPlayerPoolImpl *)playerViewProvider playerConfiguration:(void *)playerConfiguration mediaPlayerResources:(id)mediaPlayerResources {
    self = %orig;
    if (self && [self valueForKey:@"_pipController"] == nil)
        [self setValue:InjectMLPIPController() forKey:@"_pipController"];
    return self;
}

%end

%hook MLAVPlayer

- (bool)isPictureInPictureActive {
    return isPictureInPictureActive(InjectMLPIPController());
}

%end

%hook MLPlayerPoolImpl

- (instancetype)init {
    self = %orig;
    if (self && [self valueForKey:@"_pipController"] == nil)
        [self setValue:InjectMLPIPController() forKey:@"_pipController"];
    return self;
}

%end

%hook MLAVPIPPlayerLayerView

- (instancetype)initWithPlaceholderPlayerItem:(AVPlayerItem *)playerItem {
    self = %orig;
    if (self && [self valueForKey:@"_pipController"] == nil)
        [self setValue:InjectMLPIPController() forKey:@"_pipController"];
    return self;
}

%end

%hook YTLiveWatchPlaybackOverlayView

- (instancetype)initWithFrame:(CGRect)frame reelModel:(id)reelModel ghostViewManager:(id)ghostViewManager parentResponder:(id)parentResponder {
    self = %orig;
    if (self && [self valueForKey:@"_pipController"] == nil)
        [self setValue:InjectMLPIPController() forKey:@"_pipController"];
    return self;
}

%end

// YTResumeToHomeController removed in 21.16.2

%end

%group Legacy

static MLAVPlayer *makeAVPlayer(id self, MLVideo *video, MLInnerTubePlayerConfig *playerConfig, MLPlayerStickySettings *stickySettings) {
    BOOL externalPlaybackActive = [(MLAVPlayer *)[self valueForKey:@"_activePlayer"] externalPlaybackActive];
    MLAVPlayer *player = [[%c(MLAVPlayer) alloc] initWithVideo:video playerConfig:playerConfig stickySettings:stickySettings externalPlaybackActive:externalPlaybackActive];
    if (stickySettings)
        player.rate = stickySettings.rate;
    return player;
}

// Shared by MLPIPController (≤21.24.3) and MLPIPControllerImpl (21.41.5 rename)
static void legacyActivatePiPController(MLPIPController *self) {
    if (isPictureInPictureActive(self)) return;
    AVPictureInPictureController *pip = [self valueForKey:@"_pictureInPictureController"];
    if (pip) return;
    MLAVPIPPlayerLayerView *avpip = [self valueForKey:@"_AVPlayerView"];
    AVPlayerLayer *playerLayer = [avpip playerLayer];
    pip = [[AVPictureInPictureController alloc] initWithPlayerLayer:playerLayer];
    [self setValue:pip forKey:@"_pictureInPictureController"];
    pip.delegate = self;
}

static void legacyDeactivatePiPController(MLPIPController *self) {
    AVPictureInPictureController *pip = [self valueForKey:@"_pictureInPictureController"];
    [pip stopPictureInPicture];
}

%hook MLPIPController

- (void)activatePiPController {
    legacyActivatePiPController(self);
}

- (void)deactivatePiPController {
    legacyDeactivatePiPController(self);
}

%end

%hook MLPIPControllerImpl

- (void)activatePiPController {
    legacyActivatePiPController((MLPIPController *)self);
}

- (void)deactivatePiPController {
    legacyDeactivatePiPController((MLPIPController *)self);
}

%end

%hook MLPlayerPoolImpl

- (id)acquirePlayerForVideo:(MLVideo *)video playerConfig:(MLInnerTubePlayerConfig *)playerConfig stickySettings:(MLPlayerStickySettings *)stickySettings {
    return makeAVPlayer(self, video, playerConfig, stickySettings);
}

- (id)acquirePlayerForVideo:(MLVideo *)video playerConfig:(MLInnerTubePlayerConfig *)playerConfig stickySettings:(MLPlayerStickySettings *)stickySettings latencyLogger:(id)latencyLogger {
    return makeAVPlayer(self, video, playerConfig, stickySettings);
}

- (id)acquirePlayerForVideo:(MLVideo *)video playerConfig:(MLInnerTubePlayerConfig *)playerConfig stickySettings:(MLPlayerStickySettings *)stickySettings latencyLogger:(id)latencyLogger reloadContext:(id)reloadContext {
    return makeAVPlayer(self, video, playerConfig, stickySettings);
}

- (id)acquirePlayerForVideo:(MLVideo *)video playerConfig:(MLInnerTubePlayerConfig *)playerConfig stickySettings:(MLPlayerStickySettings *)stickySettings latencyLogger:(id)latencyLogger reloadContext:(id)reloadContext mediaPlayerResources:(id)mediaPlayerResources {
    return makeAVPlayer(self, video, playerConfig, stickySettings);
}

// 21.24.3: added trailing recompositeProvider:
- (id)acquirePlayerForVideo:(MLVideo *)video playerConfig:(MLInnerTubePlayerConfig *)playerConfig stickySettings:(MLPlayerStickySettings *)stickySettings latencyLogger:(id)latencyLogger reloadContext:(id)reloadContext mediaPlayerResources:(id)mediaPlayerResources recompositeProvider:(id)recompositeProvider {
    return makeAVPlayer(self, video, playerConfig, stickySettings);
}

- (MLAVPlayerLayerView *)playerViewForVideo:(MLVideo *)video playerConfig:(MLInnerTubePlayerConfig *)playerConfig {
    MLDefaultPlayerViewFactory *factory = [self valueForKey:@"_playerViewFactory"];
    return [factory AVPlayerViewForVideo:video playerConfig:playerConfig];
}

- (MLAVPlayerLayerView *)playerViewForVideo:(MLVideo *)video playerConfig:(MLInnerTubePlayerConfig *)playerConfig mediaPlayerResources:(id)mediaPlayerResources {
    MLDefaultPlayerViewFactory *factory = [self valueForKey:@"_playerViewFactory"];
    return [factory AVPlayerViewForVideo:video playerConfig:playerConfig];
}

- (BOOL)canQueuePlayerPlayVideo:(MLVideo *)video playerConfig:(MLInnerTubePlayerConfig *)playerConfig {
    return NO;
}

- (BOOL)canQueuePlayerPlayVideo:(MLVideo *)video playerConfig:(MLInnerTubePlayerConfig *)playerConfig reloadContext:(id)reloadContext {
    return NO;
}

// 21.24.3: added trailing error:(NSError **)
- (BOOL)canQueuePlayerPlayVideo:(MLVideo *)video playerConfig:(MLInnerTubePlayerConfig *)playerConfig reloadContext:(id)reloadContext error:(id *)error {
    return NO;
}

%end

// MLPlayerPool removed in 21.16.2 — MLPlayerPoolImpl handles it

%hook MLDefaultPlayerViewFactory

- (id)hamPlayerViewForVideo:(MLVideo *)video playerConfig:(MLInnerTubePlayerConfig *)playerConfig {
    forceRenderViewType([self valueForKey:@"_hotConfig"]);
    forceRenderViewTypeBase([playerConfig hamplayerConfig]);
    return %orig;
}

- (id)hamPlayerViewForPlayerConfig:(MLInnerTubePlayerConfig *)playerConfig {
    forceRenderViewType([self valueForKey:@"_hotConfig"]);
    forceRenderViewTypeBase([playerConfig hamplayerConfig]);
    return %orig;
}

- (BOOL)canUsePlayerView:(id)playerView forVideo:(MLVideo *)video playerConfig:(MLInnerTubePlayerConfig *)playerConfig {
    forceRenderViewTypeBase([playerConfig hamplayerConfig]);
    return %orig;
}

- (BOOL)canUsePlayerView:(id)playerView forPlayerConfig:(MLInnerTubePlayerConfig *)playerConfig {
    forceRenderViewTypeBase([playerConfig hamplayerConfig]);
    return %orig;
}

%end

%hook MLVideoDecoderFactory

- (void)prepareDecoderForFormatDescription:(id)formatDescription delegateQueue:(id)delegateQueue {
    forceRenderViewTypeHot([self valueForKey:@"_hotConfig"]);
    %orig;
}

- (void)prepareDecoderForFormatDescription:(id)formatDescription setPixelBufferTypeOnlyIfEmpty:(BOOL)setPixelBufferTypeOnlyIfEmpty delegateQueue:(id)delegateQueue {
    forceRenderViewTypeHot([self valueForKey:@"_hotConfig"]);
    %orig;
}

%end

%end

%group Compat

// AVPictureInPictureController not in YouTube binary

%end

#pragma clang diagnostic push
#pragma clang diagnostic ignored "-Wunguarded-availability-new"

%group AVKit_iOS14_2_Up

// AVPictureInPictureControllerContentSource not in YouTube binary

%end

%group AVKit_preiOS14_2

// AVPictureInPictureControllerContentSource not in YouTube binary

// AVPictureInPictureController not in YouTube binary

%end

#pragma clang diagnostic pop

%ctor {
    if (!TweakEnabled()) return;
    NSString *bundlePath = [NSString stringWithFormat:@"%@/Frameworks/Module_Framework.framework", NSBundle.mainBundle.bundlePath];
    NSBundle *bundle = [NSBundle bundleWithPath:bundlePath];
    if (bundle) {
        [bundle load];
        bundlePath = [bundlePath stringByAppendingString:@"/Module_Framework"];
        MSImageRef ref = MSGetImageByName([bundlePath UTF8String]);
        InjectMLPIPController = (MLPIPController *(*)(void))MSFindSymbol(ref, "_InjectMLPIPController");
        if (InjectMLPIPController) {
            InjectYTSystemNotifications = (YTSystemNotifications *(*)(void))MSFindSymbol(ref, "_InjectYTSystemNotifications");
            InjectYTBackgroundabilityPolicy = (YTBackgroundabilityPolicy *(*)(void))MSFindSymbol(ref, "_InjectYTBackgroundabilityPolicy");
            InjectYTPlayerViewControllerConfig = (YTPlayerViewControllerConfig *(*)(void))MSFindSymbol(ref, "_InjectYTPlayerViewControllerConfig");
            InjectYTHotConfig = (YTHotConfig *(*)(void))MSFindSymbol(ref, "_InjectYTHotConfig");
            %init(WithInjection);
        } else
            hasSampleBufferPiP = IS_IOS_OR_NEWER(iOS_14_0);
    } else
        hasSampleBufferPiP = YES;
    if (!IS_IOS_OR_NEWER(iOS_14_0)) {
        %init(Compat);
        isLegacyVersion = YES;
    }
    // The Legacy group rebuilds the player through MLAVPlayer's 4-argument initializer, which
    // 21.41.5 no longer has (unrecognized selector crash) — only install it where it exists.
    if (LegacyPiP() && [%c(MLAVPlayer) instancesRespondToSelector:@selector(initWithVideo:playerConfig:stickySettings:externalPlaybackActive:)]) {
        %init(Legacy);
    }
    if (!IS_IOS_OR_NEWER(iOS_14_0) || IS_IOS_OR_NEWER(iOS_15_0))
        return;
    if (IS_IOS_OR_NEWER(iOS_14_2)) {
        %init(AVKit_iOS14_2_Up);
    } else {
        %init(AVKit_preiOS14_2);
    }
}
