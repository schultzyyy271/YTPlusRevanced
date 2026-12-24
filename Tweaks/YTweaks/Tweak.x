#import "YTweaks_Compat.h"
#import <UIKit/UIKit.h>
#import <objc/message.h>

// Forward declarations
@class YTWatchViewController;
@class YTMainAppVideoPlayerOverlayView;

// Night mode overlay
static UIView *nightModeOverlay = nil;

static void ensureOverlayOnMainWindow(void) {
    UIWindow *mainWindow = [[[UIApplication sharedApplication] delegate] window];
    if (!mainWindow) return;

    if (!nightModeOverlay) {
        nightModeOverlay = [[UIView alloc] initWithFrame:mainWindow.bounds];
        nightModeOverlay.backgroundColor = [UIColor blackColor];
        nightModeOverlay.alpha = 0.0;
        nightModeOverlay.userInteractionEnabled = NO;
        nightModeOverlay.autoresizingMask = UIViewAutoresizingFlexibleWidth | UIViewAutoresizingFlexibleHeight;
        nightModeOverlay.layer.zPosition = FLT_MAX;   // the documented maximum
    }

    if (nightModeOverlay.window != mainWindow) {
        [nightModeOverlay removeFromSuperview];
        [mainWindow addSubview:nightModeOverlay];
    }
}

// nightMode_level: 0 = Off, 1 = Low, 2 = Medium, 3 = High, 4 = Maximum
static void updateNightModeOverlay(void) {
    if (![NSThread isMainThread]) {
        dispatch_async(dispatch_get_main_queue(), ^{ updateNightModeOverlay(); });
        return;
    }

    NSInteger level = [[NSUserDefaults standardUserDefaults] integerForKey:@"nightMode_level"];
    CGFloat opacityValues[] = {0.0, 0.3, 0.5, 0.7, 0.9};
    CGFloat opacity = (level >= 0 && level <= 4) ? opacityValues[level] : 0.0;

    if (level > 0) {
        ensureOverlayOnMainWindow();
        if (nightModeOverlay) {
            nightModeOverlay.hidden = NO;
            [UIView animateWithDuration:0.3 animations:^{ nightModeOverlay.alpha = opacity; }];
        }
    } else if (nightModeOverlay) {
        [UIView animateWithDuration:0.3 animations:^{
            nightModeOverlay.alpha = 0.0;
        } completion:^(BOOL finished) {
            if (finished) nightModeOverlay.hidden = YES;
        }];
    }
}


// Forward declaration for recursive summary finder
static BOOL findSummaryInNodeController(id nodeController, NSArray <NSString *> *identifiers);

%hook YTAppDelegate

- (BOOL)application:(id)arg1 didFinishLaunchingWithOptions:(id)arg2 {
    BOOL result = %orig;

    [[NSNotificationCenter defaultCenter] addObserverForName:@"YTWKSNightModeChanged"
        object:nil queue:[NSOperationQueue mainQueue]
        usingBlock:^(NSNotification *note) { updateNightModeOverlay(); }];

    // 3 second delay before applying setting on fresh launch
    dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(3 * NSEC_PER_SEC)),
        dispatch_get_main_queue(), ^{ updateNightModeOverlay(); });
    
    return result;
}

%end

// Fullscreen Mode (iPhone-Exclusive) - @arichornlover & @bhackel
// WARNING: Please turn off any "Portrait Fullscreen" or "iPad Layout" Options while Fullscreen Mode is enabled.
// fullscreen_mode: 0 = Off, 1 = Left, 2 = Right
%hook YTWatchViewController
- (UIInterfaceOrientationMask)allowedFullScreenOrientations {
    NSUserDefaults *defaults = [NSUserDefaults standardUserDefaults];
    NSInteger fullscreenMode = [defaults integerForKey:@"fullscreen_mode"];
    if (fullscreenMode == 1) {
        return UIInterfaceOrientationMaskLandscapeLeft;
    }
    if (fullscreenMode == 2) {
        return UIInterfaceOrientationMaskLandscapeRight;
    }
    return %orig;
}
%end

// With YouTube's rotation setting on, fullscreen (layout 3) stays in this controller and the
// method above is never asked.
%hook YTWatchLayerViewController
- (UIInterfaceOrientationMask)supportedInterfaceOrientations {
    NSInteger fullscreenMode = [[NSUserDefaults standardUserDefaults] integerForKey:@"fullscreen_mode"];
    if (fullscreenMode != 0 && ((NSInteger (*)(id, SEL))objc_msgSend)(self, @selector(watchViewLayout)) == 3) {
        if (fullscreenMode == 1) return UIInterfaceOrientationMaskLandscapeLeft;
        if (fullscreenMode == 2) return UIInterfaceOrientationMaskLandscapeRight;
    }
    return %orig;
}
%end

// Virtual bezel in landscape mode to prevent accidental video scrubbing
%hook YTMainAppVideoPlayerOverlayView
- (void)layoutSubviews {
    %orig;
    
    NSUserDefaults *defaults = [NSUserDefaults standardUserDefaults];
    if (![defaults boolForKey:@"virtualBezel_enabled"]) {
        // Remove blocking views if feature is disabled
        UIView *view = (UIView *)self;
        UIView *leftBlocker = [view viewWithTag:999998];
        UIView *rightBlocker = [view viewWithTag:999999];
        if (leftBlocker) [leftBlocker removeFromSuperview];
        if (rightBlocker) [rightBlocker removeFromSuperview];
        return;
    }
    
    // Check if we're in landscape orientation
    UIInterfaceOrientation orientation = UIInterfaceOrientationUnknown;
    UIWindowScene *scene = (UIWindowScene *)[[[UIApplication sharedApplication] connectedScenes] anyObject];
    if ([scene isKindOfClass:[UIWindowScene class]]) {
        orientation = scene.interfaceOrientation;
    } else {
        // fallback for older iOS
        #pragma clang diagnostic push
        #pragma clang diagnostic ignored "-Wdeprecated-declarations"
        orientation = [[UIApplication sharedApplication] statusBarOrientation];
        #pragma clang diagnostic pop
    }
    BOOL isLandscape = UIInterfaceOrientationIsLandscape(orientation);
    
    if (!isLandscape) {
        // Remove blocking views if they exist when not in landscape
        UIView *view = (UIView *)self;
        UIView *leftBlocker = [view viewWithTag:999998];
        UIView *rightBlocker = [view viewWithTag:999999];
        if (leftBlocker) [leftBlocker removeFromSuperview];
        if (rightBlocker) [rightBlocker removeFromSuperview];
        return;
    }
    
    // Get screen dimensions
    UIView *view = (UIView *)self;
    CGRect screenBounds = view.bounds;
    CGFloat screenWidth = screenBounds.size.width;
    CGFloat screenHeight = screenBounds.size.height;
    
    // Calculate 2177:1179 aspect ratio for clickable area (touchable region)
    // This ratio extends the clickable area just enough to reach the settings button
    CGFloat clickableAspectRatio = 2177.0 / 1179.0;
    CGFloat clickableWidth, clickableHeight;
    
    // Calculate clickable area based on aspect ratio
    // In landscape, we want the clickable area to match the aspect ratio
    if (screenWidth / screenHeight > clickableAspectRatio) {
        // Screen is wider than 2177:1179, so clickable height matches screen height
        clickableHeight = screenHeight;
        clickableWidth = clickableHeight * clickableAspectRatio;
    } else {
        // Screen is taller than 2177:1179, so clickable width matches screen width
        clickableWidth = screenWidth;
        clickableHeight = clickableWidth / clickableAspectRatio;
    }
    
    // Center the clickable region
    CGFloat clickableX = (screenWidth - clickableWidth) / 2.0;
    
    // Only create blocking views if there's space on the sides
    if (clickableX > 0) {
        // Create or update left blocking view
        UIView *leftBlocker = [view viewWithTag:999998];
        if (!leftBlocker) {
            leftBlocker = [[UIControl alloc] init];   // the overlay's long press only skips UIControls
            leftBlocker.tag = 999998;
            leftBlocker.backgroundColor = [UIColor clearColor];
            leftBlocker.userInteractionEnabled = YES;
            leftBlocker.autoresizingMask = UIViewAutoresizingFlexibleRightMargin | UIViewAutoresizingFlexibleHeight;
            [view addSubview:leftBlocker];
        }
        leftBlocker.frame = CGRectMake(0, 0, clickableX, screenHeight);
    } else {
        // Remove left blocker if no space
        UIView *leftBlocker = [view viewWithTag:999998];
        if (leftBlocker) [leftBlocker removeFromSuperview];
    }
    
    CGFloat rightBlockerX = clickableX + clickableWidth;
    CGFloat rightBlockerWidth = screenWidth - rightBlockerX;
    if (rightBlockerWidth > 0) {
        // Create or update right blocking view
        UIView *rightBlocker = [view viewWithTag:999999];
        if (!rightBlocker) {
            rightBlocker = [[UIControl alloc] init];
            rightBlocker.tag = 999999;
            rightBlocker.backgroundColor = [UIColor clearColor];
            rightBlocker.userInteractionEnabled = YES;
            rightBlocker.autoresizingMask = UIViewAutoresizingFlexibleLeftMargin | UIViewAutoresizingFlexibleHeight;
            [view addSubview:rightBlocker];
        }
        rightBlocker.frame = CGRectMake(rightBlockerX, 0, rightBlockerWidth, screenHeight);
    } else {
        // Remove right blocker if no space
        UIView *rightBlocker = [view viewWithTag:999999];
        if (rightBlocker) [rightBlocker removeFromSuperview];
    }
}
%end

// Hide AI Summaries - Filter at element data level and remove cells
%hook YTIElementRenderer
- (NSData *)elementData {
    NSUserDefaults *defaults = [NSUserDefaults standardUserDefaults];
    if (![defaults boolForKey:@"hideAISummaries_enabled"]) {
        return %orig;
    }
    
    NSString *description = [self description];
    
    // Check for AI summary related strings in element description
    // Expanded patterns based on common YouTube element naming
    NSArray *summaryPatterns = @[
        @"summary.eml",
        @"ai_summary",
        @"video_summary",
        @"gemini",
        @"summary_button",
        @"summary_card",
        @"summary_shelf",
        @"video_summary_card",
        @"gemini_summary",
        @"summary_card.eml",
        @"video_summary_button",
        @"ai_summary_card",
        @"gemini_button"
    ];
    
    for (NSString *pattern in summaryPatterns) {
        if ([description containsString:pattern]) {
            return nil;
        }
    }
    
    return %orig;
}
%end

// Recursive function to find summary elements in node hierarchy
static BOOL findSummaryInNodeController(id nodeController, NSArray <NSString *> *identifiers) {
    if (!nodeController) return NO;
    
    // Check if nodeController has children method
    if (![nodeController respondsToSelector:@selector(children)]) {
        return NO;
    }
    
    NSArray *children = [nodeController performSelector:@selector(children)];
    if (!children) return NO;
    
    for (id child in children) {
        // Check ELMNodeController children
        Class ELMNodeControllerClass = objc_lookUpClass("ELMNodeController");
        if (ELMNodeControllerClass && [child isKindOfClass:ELMNodeControllerClass]) {
            if ([child respondsToSelector:@selector(children)]) {
                NSArray *elmChildren = [child performSelector:@selector(children)];
                if (elmChildren) {
                    Class ELMComponentClass = objc_lookUpClass("ELMComponent");
                    for (id elmChild in elmChildren) {
                        if (ELMComponentClass && [elmChild isKindOfClass:ELMComponentClass]) {
                            NSString *desc = [elmChild description];
                            for (NSString *identifier in identifiers) {
                                if (desc && [desc containsString:identifier]) {
                                    return YES;
                                }
                            }
                        }
                    }
                }
            }
        }
        
        // Check ASNodeController children
        Class ASNodeControllerClass = objc_lookUpClass("ASNodeController");
        if (ASNodeControllerClass && [child isKindOfClass:ASNodeControllerClass]) {
            // Check yogaChildren for accessibility identifiers
            if ([child respondsToSelector:@selector(node)]) {
                id node = [child performSelector:@selector(node)];
                Class ASDisplayNodeClass = objc_lookUpClass("ASDisplayNode");
                if (ASDisplayNodeClass && [node isKindOfClass:ASDisplayNodeClass]) {
                    if ([node respondsToSelector:@selector(yogaChildren)]) {
                        NSArray *yogaChildren = [node performSelector:@selector(yogaChildren)];
                        if (yogaChildren) {
                            for (id displayNode in yogaChildren) {
                                if ([displayNode respondsToSelector:@selector(accessibilityIdentifier)]) {
                                    NSString *accId = [displayNode accessibilityIdentifier];
                                    for (NSString *identifier in identifiers) {
                                        if (accId && [accId containsString:identifier]) {
                                            return YES;
                                        }
                                    }
                                }
                            }
                        }
                    }
                }
            }
            
            // Recursively search child
            if (findSummaryInNodeController(child, identifiers)) {
                return YES;
            }
        }
    }
    
    return NO;
}

// Hide AI Summaries using ASCollectionView sizeForElement hook
%hook ASCollectionView
- (CGSize)sizeForElement:(id)element {
    NSUserDefaults *defaults = [NSUserDefaults standardUserDefaults];
    if (![defaults boolForKey:@"hideAISummaries_enabled"]) {
        return %orig;
    }
    
    // Get node and controller from element
    if (!element || ![element respondsToSelector:@selector(node)]) {
        return %orig;
    }
    
    id node = [element performSelector:@selector(node)];
    if (!node || ![node respondsToSelector:@selector(controller)]) {
        return %orig;
    }
    
    id nodeController = [node performSelector:@selector(controller)];
    if (!nodeController) {
        return %orig;
    }
    
    // Search for summary identifiers in node hierarchy
    NSArray *summaryIdentifiers = @[
        @"summary",
        @"ai_summary",
        @"video_summary",
        @"gemini",
        @"summary_button",
        @"summary_card",
        @"summary.eml",
        @"video_summary_card",
        @"gemini_summary"
    ];
    
    if (findSummaryInNodeController(nodeController, summaryIdentifiers)) {
        // Return zero size to prevent rendering
        return CGSizeZero;
    }
    
    return %orig;
}
%end

// Fix Casting: https://github.com/arichornlover/uYouEnhanced/issues/606#issuecomment-2098289942
%hook YTColdConfig
- (BOOL)cxClientEnableIosLocalNetworkPermissionReliabilityFixes {
    NSUserDefaults *defaults = [NSUserDefaults standardUserDefaults];
    if ([defaults boolForKey:@"fixCasting_enabled"]) {
        return YES;
    }
    return %orig;
}
- (BOOL)cxClientEnableIosLocalNetworkPermissionUsingSockets {
    NSUserDefaults *defaults = [NSUserDefaults standardUserDefaults];
    if ([defaults boolForKey:@"fixCasting_enabled"]) {
        return NO;
    }
    return %orig;
}
- (BOOL)cxClientEnableIosLocalNetworkPermissionWifiFixes {
    NSUserDefaults *defaults = [NSUserDefaults standardUserDefaults];
    if ([defaults boolForKey:@"fixCasting_enabled"]) {
        return YES;
    }
    return %orig;
}
// 21.41.5: the three flags above are no longer read; this is the remaining local-network
// permission fix YouTube checks (-[MDXFeatureFlags isLocalNetworkPermissionPageDelayFixEnabled],
// used by -[MDXLocalNetworkPermissionsImpl verifyAccessWithCompletion:]).
- (BOOL)cxClientEnableIosLocalNetworkPermissionPageDelayFix {
    return [[NSUserDefaults standardUserDefaults] boolForKey:@"fixCasting_enabled"] ? YES : %orig;
}
%end

%hook YTHotConfig
- (BOOL)isPromptForLocalNetworkPermissionsEnabled {
    NSUserDefaults *defaults = [NSUserDefaults standardUserDefaults];
    if ([defaults boolForKey:@"fixCasting_enabled"]) {
        return YES;
    }
    return %orig;
}
%end

%ctor {
    [[NSBundle bundleWithPath:[NSString stringWithFormat:@"%@/Frameworks/Module_Framework.framework", [[NSBundle mainBundle] bundlePath]]] load];
    %init;
}
