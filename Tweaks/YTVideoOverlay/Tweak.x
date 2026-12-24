// YouTubeHeader/ pkg is not present in this build environment.
// All the YT classes used below are declared in YTVideoOverlay_Compat.h
// (included via Header.h -> Init.h).
#import "Header.h"
#import "Init.h"

static const NSInteger YTVideoOverlaySection = 1222;

static NSString *const FrostedGlassBottomKey = @"YTVideoOverlay-FrostedGlassBottom";

NSMutableDictionary <NSString *, NSDictionary *> *tweaksMetadata;
NSMutableArray <NSString *> *topButtons;
NSMutableArray <NSString *> *bottomButtons;

Class YTFrostedGlassViewClass;
BOOL hasFrostedGlass = NO;

static NSBundle *TweakBundle(NSString *name) {
    NSString *tweakBundlePath = [[NSBundle mainBundle] pathForResource:name ofType:@"bundle"];
    return [NSBundle bundleWithPath:tweakBundlePath ?: [NSString stringWithFormat:PS_ROOT_PATH_NS(@"/Library/Application Support/%@.bundle"), name]];
}

static NSString *EnabledKey(NSString *name) {
    return tweaksMetadata[name][ToggleKey] ?: [NSString stringWithFormat:@"YTVideoOverlay-%@-Enabled", name];
}

static BOOL TweakEnabled(NSString *name) {
    return [[NSUserDefaults standardUserDefaults] boolForKey:EnabledKey(name)];
}

static BOOL FrostedGlassEnabled() {
    return hasFrostedGlass && [[NSUserDefaults standardUserDefaults] boolForKey:FrostedGlassBottomKey];
}

static NSString *PositionKey(NSString *name) {
    return [NSString stringWithFormat:@"YTVideoOverlay-%@-Position", name];
}

static int ButtonPosition(NSString *name) {
    return [[NSUserDefaults standardUserDefaults] integerForKey:PositionKey(name)];
}

static NSString *OrderKey(NSString *name) {
    return [NSString stringWithFormat:@"YTVideoOverlay-%@-Order", name];
}

static int ButtonOrder(NSString *name) {
    return [[NSUserDefaults standardUserDefaults] integerForKey:OrderKey(name)];
}

static BOOL UseTopButton(NSString *name) {
    return TweakEnabled(name) && ButtonPosition(name) == 0;
}

static BOOL UseBottomButton(NSString *name) {
    return TweakEnabled(name) && ButtonPosition(name) == 1;
}

static NSMutableArray *topControls(YTMainAppControlsOverlayView *self, NSMutableArray *controls) {
    for (NSString *name in topButtons) {
        if (UseTopButton(name))
            [controls insertObject:self.overlayButtons[name] atIndex:0];
    }
    return controls;
}

static YTFrostedGlassView *createFrostedGlassView() {
    NSInteger blurEffectStyle = [YTFrostedGlassViewClass respondsToSelector:@selector(frostedGlassBlurEffectStyle)] ? [YTFrostedGlassViewClass frostedGlassBlurEffectStyle] : 17;
    @try {
        return [[YTFrostedGlassViewClass alloc] initWithBlurEffectStyle:blurEffectStyle alpha:1];
    } @catch (id ex) {
        return [[YTFrostedGlassViewClass alloc] initWithBlurEffectStyle:blurEffectStyle];
    }
}

__attribute__((unused)) static void maybeApplyToView(YTFrostedGlassView *frostedGlassView, UIView *view) {
    if ([frostedGlassView respondsToSelector:@selector(maybeApplyToView:)]) {
        [frostedGlassView maybeApplyToView:view];
        return;
    }
    if (!frostedGlassView || !view || frostedGlassView.superview == view) return;
    UIColor *backgroundColor = [%c(YTColor) blackPureAlpha0];
    view.layer.backgroundColor = backgroundColor.CGColor;
    frostedGlassView.cornerRadius = view.layer.cornerRadius;
    frostedGlassView.frame = view.bounds;
    frostedGlassView.autoresizingMask = UIViewAutoresizingFlexibleWidth | UIViewAutoresizingFlexibleHeight;
    [view insertSubview:frostedGlassView atIndex:0];
}

static void setDefaultTextStyle(YTQTMButton *button) {
    button.customTitleColor = [%c(YTColor) white1];
    YTDefaultTypeStyle *defaultTypeStyle = [%c(YTTypeStyle) defaultTypeStyle];
    UIFont *font = [defaultTypeStyle respondsToSelector:@selector(ytSansFontOfSize:weight:)]
        ? [defaultTypeStyle ytSansFontOfSize:10 weight:UIFontWeightSemibold]
        : [defaultTypeStyle fontOfSize:9.5 weight:UIFontWeightSemibold];
    button.titleLabel.font = font;
    button.titleLabel.textAlignment = NSTextAlignmentCenter;
    [button yt_setWidth:OVERLAY_BUTTON_SIZE];
}

static YTQTMButton *createButtonTop(BOOL isText, YTMainAppControlsOverlayView *self, NSString *buttonId, NSString *accessibilityLabel, SEL selector) {
    if (!self) return nil;
    CGFloat padding = [[self class] topButtonAdditionalPadding];
    YTQTMButton *button;
    if (isText) {
        button = [%c(YTQTMButton) textButton];
        button.accessibilityLabel = accessibilityLabel;
        button.verticalContentPadding = padding;
        setDefaultTextStyle(button);
    } else {
        UIImage *image = [self buttonImage:buttonId];
        button = [self buttonWithImage:image accessibilityLabel:accessibilityLabel verticalContentPadding:padding];
    }
    button.hidden = YES;
    button.alpha = 0;
    [button addTarget:self action:selector forControlEvents:UIControlEventTouchUpInside];
    if (![topButtons containsObject:buttonId])
        [topButtons addObject:buttonId];
    @try {
        [[self valueForKey:@"_topControlsAccessibilityContainerView"] addSubview:button];
    } @catch (id ex) {
        [self addSubview:button];
    }
    return button;
}

// Just above the peekable view, i.e. below the scrubber's touch area, like YouTube's own bottom buttons
static void addBottomButton(YTInlinePlayerBarContainerView *self, UIView *button) {
    UIView *peekableView = [self peekableView];
    if (peekableView.superview == self)
        [self insertSubview:button aboveSubview:peekableView];
    else
        [self addSubview:button];
}

// YouTube lets the chapter title run up to its own bottom buttons, which end right of ours
static void shortenChapterTitle(YTInlinePlayerBarContainerView *self, CGFloat maxX) {
    if (![self respondsToSelector:@selector(currentTimeTitleView)]) return;
    UIView *pill = [self currentTimeTitleView], *title = [self currentTimeTitleLabel], *chevron = [self tappableChevronIconView];
    CGFloat overflow = CGRectGetMaxX(pill.frame) + 8 - maxX;
    if (overflow <= 0 || title.frame.size.width <= overflow) return;
    CGRect frame = title.frame;
    frame.size.width -= overflow;
    title.frame = frame;
    frame = pill.frame;
    frame.size.width -= overflow;
    pill.frame = frame;
    chevron.frame = CGRectOffset(chevron.frame, -overflow, 0);
}

static YTQTMButton *createButtonBottom(BOOL isText, YTInlinePlayerBarContainerView *self, NSString *buttonId, NSString *accessibilityLabel, SEL selector) {
    if (!self) return nil;
    YTQTMButton *button;
    if (isText) {
        button = [%c(YTQTMButton) textButton];
        button.accessibilityLabel = accessibilityLabel;
        setDefaultTextStyle(button);
    } else {
        UIImage *image = [self buttonImage:buttonId];
        button = [%c(YTQTMButton) iconButton];
        [button setImage:image forState:UIControlStateNormal];
        [button sizeToFit];
    }
    button.hidden = YES;
    button.exclusiveTouch = YES;
    button.alpha = 0;
    button.minHitTargetSize = 60;
    button.accessibilityLabel = accessibilityLabel;
    [button addTarget:self action:selector forControlEvents:UIControlEventTouchUpInside];
    if (![bottomButtons containsObject:buttonId])
        [bottomButtons addObject:buttonId];
    addBottomButton(self, button);
    return button;
}

%group Top

%hook YTMainAppVideoPlayerOverlayViewController

- (void)updateTopRightButtonAvailability {
    %orig;
    @try {
        YTMainAppVideoPlayerOverlayView *v = [self videoPlayerOverlayView];
        YTMainAppControlsOverlayView *c = [v valueForKey:@"controlsOverlayView"];
        if (c && [c respondsToSelector:@selector(overlayButtons)]) {
            for (NSString *name in topButtons)
                c.overlayButtons[name].hidden = !UseTopButton(name);
            [c setNeedsLayout];
        }
    } @catch (id ex) {}
}

%end

static NSMutableDictionary <NSString *, YTQTMButton *> *createOverlayButtons(BOOL isTop, id self) {
    NSMutableDictionary <NSString *, YTQTMButton *> *overlayButtons = [NSMutableDictionary dictionary];
    NSMutableDictionary <NSString *, YTFrostedGlassView *> *overlayGlasses = isTop ? nil : [NSMutableDictionary dictionary];
    for (NSString *name in [tweaksMetadata allKeys]) {
        NSDictionary *metadata = tweaksMetadata[name];
        SEL selector = NSSelectorFromString(metadata[SelectorKey]);
        BOOL asText = [metadata[AsTextKey] boolValue];
        NSString *accessibilityLabel = metadata[AccessibilityLabelKey];
        YTQTMButton *button;
        if (isTop)
            button = createButtonTop(asText, (YTMainAppControlsOverlayView *)self, name, accessibilityLabel, selector);
        else
            button = createButtonBottom(asText, (YTInlinePlayerBarContainerView *)self, name, accessibilityLabel, selector);
        overlayButtons[name] = button;
        if (!isTop && FrostedGlassEnabled()) {
            YTFrostedGlassView *frostedGlassView = createFrostedGlassView();
            overlayGlasses[name] = frostedGlassView;
        }
    }
    if (!isTop)
        ((YTInlinePlayerBarContainerView *)self).overlayGlasses = overlayGlasses;
    return overlayButtons;
}

static void sortButtons(NSMutableArray <NSString *> *buttons) {
    [buttons sortUsingComparator:^NSComparisonResult (NSString *a, NSString *b) {
        int orderA = ButtonOrder(a);
        int orderB = ButtonOrder(b);
        if (orderA == 0 && orderB == 0)
            return [a caseInsensitiveCompare:b];
        if (orderA == 0)
            return NSOrderedDescending;
        if (orderB == 0)
            return NSOrderedAscending;
        return orderA < orderB ? NSOrderedAscending : NSOrderedDescending;
    }];
}

%hook YTMainAppControlsOverlayView

%property (retain, nonatomic) NSMutableDictionary *overlayButtons;

- (id)initWithDelegate:(id)delegate {
    self = %orig;
    @try {
        self.overlayButtons = createOverlayButtons(YES, self);
        sortButtons(topButtons);
    } @catch (id ex) {}
    return self;
}

- (id)initWithDelegate:(id)delegate autoplaySwitchEnabled:(BOOL)autoplaySwitchEnabled {
    self = %orig;
    self.overlayButtons = createOverlayButtons(YES, self);
    sortButtons(topButtons);
    return self;
}

%new(@@:@)
- (UIImage *)buttonImage:(NSString *)tweakId {
    return nil;
}

- (NSMutableArray *)topControls {
    return topControls(self, %orig);
}


- (void)setTopOverlayVisible:(BOOL)visible isAutonavCanceledState:(BOOL)canceledState {
    CGFloat alpha = canceledState || !visible ? 0.0 : 1.0;
    for (NSString *name in topButtons) {
        YTQTMButton *button = self.overlayButtons[name];
        button.alpha = UseTopButton(name) ? alpha : 0;
        if (tweaksMetadata[name][UpdateImageOnVisibleKey])
            [button setImage:[self buttonImage:name] forState:UIControlStateNormal];
    }
    %orig;
}

%end

%end

%group Bottom

%hook YTInlinePlayerBarContainerView

%property (retain, nonatomic) NSMutableDictionary *overlayButtons;
%property (retain, nonatomic) NSMutableDictionary *overlayGlasses;

- (id)init {
    self = %orig;
    @try {
        self.overlayButtons = createOverlayButtons(NO, self);
        sortButtons(bottomButtons);
    } @catch (id ex) {}
    return self;
}

// 21.51.1: init → initWithParentResponder:
- (id)initWithParentResponder:(id)parentResponder {
    self = %orig;
    @try {
        self.overlayButtons = createOverlayButtons(NO, self);
        sortButtons(bottomButtons);
    } @catch (id ex) {}
    return self;
}

%new(@@:@)
- (UIImage *)buttonImage:(NSString *)tweakId {
    return nil;
}

- (NSMutableArray *)rightIcons {
    NSMutableArray *icons = %orig;
    for (NSString *name in bottomButtons) {
        if (UseBottomButton(name)) {
            YTQTMButton *button = self.overlayButtons[name];
            [icons insertObject:button atIndex:0];
        }
    }
    return icons;
}

- (void)updateIconVisibilityAndLayout {
    %orig;
    for (NSString *name in bottomButtons) {
        if (UseBottomButton(name)) {
            YTQTMButton *button = self.overlayButtons[name];
            button.hidden = NO;
            if (tweaksMetadata[name][UpdateImageOnVisibleKey])
                [button setImage:[self buttonImage:name] forState:UIControlStateNormal];
        }
    }
}

- (void)updateIconsHiddenAttribute {
    %orig;
    for (NSString *name in bottomButtons) {
        if (UseBottomButton(name)) {
            YTQTMButton *button = self.overlayButtons[name];
            button.hidden = NO;
            if (tweaksMetadata[name][UpdateImageOnVisibleKey])
                [button setImage:[self buttonImage:name] forState:UIControlStateNormal];
        }
    }
}

- (void)hideScrubber {
    %orig;
    for (NSString *name in bottomButtons) {
        if (UseBottomButton(name))
            self.overlayButtons[name].alpha = 0;
    }
}

- (void)setPeekableViewVisible:(BOOL)visible {
    %orig;
    CGFloat alpha = visible ? 1 : 0;
    for (NSString *name in bottomButtons) {
        if (UseBottomButton(name))
            self.overlayButtons[name].alpha = alpha;
    }
}

- (void)setPeekableViewVisible:(BOOL)visible fullscreenButtonVisibleShouldMatchPeekableView:(BOOL)match {
    %orig;
    for (NSString *name in bottomButtons) {
        if (UseBottomButton(name))
            self.overlayButtons[name].alpha = visible ? 1 : 0;
    }
}

- (void)peekWithShowScrubber:(BOOL)scrubber setControlsAbovePlayerBarVisible:(BOOL)visible {
    %orig;
    for (NSString *name in bottomButtons) {
        if (UseBottomButton(name))
            self.overlayButtons[name].alpha = visible ? 1 : 0;
    }
}

- (void)layoutSubviews {
    %orig;
    CGFloat multiFeedWidth = [self respondsToSelector:@selector(multiFeedElementView)] ? [self multiFeedElementView].frame.size.width : 0;
    UIView *peekableView = [self peekableView];
    BOOL grouped = NO;
    // 21.51.1 removed enter/exitFullscreenButton; both states share one view in the right icons group
    YTQTMButton *enter = [self respondsToSelector:@selector(enterFullscreenButton)] ? [self enterFullscreenButton] : nil;
    CGFloat cornerRadius = enter.layer.cornerRadius;
    CGFloat fullscreenButtonWidth = 0;
    CGFloat fullscreenImageWidth = 0;
    CGRect frame = CGRectZero;
    if ([enter yt_isVisible]) {
        frame = enter.frame;
        fullscreenButtonWidth = frame.size.width;
        fullscreenImageWidth = enter.currentImage.size.width;
    } else {
        YTQTMButton *exit = [self respondsToSelector:@selector(exitFullscreenButton)] ? [self exitFullscreenButton] : nil;
        if ([exit yt_isVisible]) {
            cornerRadius = exit.layer.cornerRadius;
            frame = exit.frame;
            fullscreenButtonWidth = frame.size.width;
            fullscreenImageWidth = exit.currentImage.size.width;
        } else if ([self respondsToSelector:@selector(enterExitFullscreenButton)]) {
            YTEnterExitFullscreenButtonView *enterExit = [self enterExitFullscreenButton];
            UIView *group = enterExit.superview;
            if (group && [enterExit yt_isVisible]) {
                // The buttons below live in peekableView while fullscreen, so measure in that space
                UIView *host = self.layout == 3 ? peekableView : self;
                [group layoutIfNeeded];
                grouped = YES;
                cornerRadius = enterExit.layer.cornerRadius;
                frame = [group convertRect:enterExit.frame toView:host];
                fullscreenButtonWidth = frame.size.width;
                fullscreenImageWidth = [enterExit enterExitFullscreenButton].currentImage.size.width;
                // Mute and multiview sit left of the fullscreen button in the same group
                multiFeedWidth = CGRectGetMinX(frame) - CGRectGetMinX([group convertRect:group.bounds toView:host]);
            }
        }
    }
    // The group may sit slightly above the container's top edge
    if (CGRectIsEmpty(frame) || frame.origin.x <= 0 || (!grouped && frame.origin.y < -4)) return;
    CGFloat gap = fullscreenButtonWidth > fullscreenImageWidth ? 12 : fullscreenButtonWidth;
    frame.origin.x -= gap + multiFeedWidth + fullscreenButtonWidth;
    CGFloat leftmostX = CGFLOAT_MAX;
    for (NSString *name in bottomButtons) {
        if (UseBottomButton(name)) {
            YTQTMButton *button = self.overlayButtons[name];
            YTFrostedGlassView *frostedGlassView = self.overlayGlasses[name];
            if (self.layout == 3 && button.superview == self) {
                [button removeFromSuperview];
                [frostedGlassView removeFromSuperview];
                [peekableView addSubview:button];
            }
            if (self.layout != 3 && button.superview == peekableView) {
                [button removeFromSuperview];
                [frostedGlassView removeFromSuperview];
                addBottomButton(self, button);
            }
            button.layer.cornerRadius = cornerRadius;
            maybeApplyToView(frostedGlassView, button);
            button.frame = frame;
            leftmostX = frame.origin.x;
            frame.origin.x -= frame.size.width + gap;
            if (frame.origin.x < 0) frame.origin.x = 0;
        }
    }
    if (leftmostX != CGFLOAT_MAX) shortenChapterTitle(self, leftmostX);
}

%end

%end

%group Settings

// YTVideoOverlay's own settings section is disabled — all tweak toggles
// are handled by Settings.x under YouTube Plus Revanced > Tweaks.
// The %group is still initialized so the registerTweak:metadata: and
// updateYTVideoOverlaySectionWithEntry: methods are installed.

%hook YTSettingsGroupData

- (NSArray <NSNumber *> *)orderedCategories {
    // Don't inject YTVideoOverlaySection into the top-level settings list
    return %orig;
}

%end

%hook YTAppSettingsPresentationData

+ (NSArray <NSNumber *> *)settingsCategoryOrder {
    // Don't inject YTVideoOverlaySection into the settings order
    return %orig;
}

%end

%hook YTSettingsSectionItemManager

%new(v@:@@)
+ (void)registerTweak:(NSString *)tweakId metadata:(NSDictionary *)metadata {
    tweaksMetadata[tweakId] = metadata;
}

%new(v@:@)
- (void)updateYTVideoOverlaySectionWithEntry:(id)entry {
    NSMutableArray *sectionItems = [NSMutableArray array];
    NSBundle *tweakBundle = TweakBundle(@"YTVideoOverlay");
    Class YTSettingsSectionItemClass = %c(YTSettingsSectionItem);
    YTSettingsViewController *settingsViewController = [self valueForKey:@"_settingsViewControllerDelegate"];

    if (hasFrostedGlass) {
        YTSettingsSectionItem *enableFrostedGlass = [YTSettingsSectionItemClass switchItemWithTitle:LOC(@"ENABLE_FROSTED_GLASS_BOTTOM")
            titleDescription:LOC(@"ENABLE_FROSTED_GLASS_BOTTOM_DESC")
            accessibilityIdentifier:nil
            switchOn:FrostedGlassEnabled()
            switchBlock:^BOOL (YTSettingsCell *cell, BOOL enabled) {
                [[NSUserDefaults standardUserDefaults] setBool:enabled forKey:FrostedGlassBottomKey];
                return YES;
            }
            settingItemId:0];
        [sectionItems addObject:enableFrostedGlass];
    }

    if (sectionItems.count) {
        YTSettingsSectionItem *globalHeader = [YTSettingsSectionItemClass itemWithTitle:LOC(@"GLOBAL_SETTINGS")
            accessibilityIdentifier:nil
            detailTextBlock:nil
            selectBlock:nil];
        globalHeader.enabled = NO;
        [sectionItems insertObject:globalHeader atIndex:0];
    }

    NSArray <NSString *> *sortedKeys = [[tweaksMetadata allKeys] sortedArrayUsingSelector:@selector(caseInsensitiveCompare:)];
    for (NSString *name in sortedKeys) {
        NSBundle *bundle = TweakBundle(name);
        YTSettingsSectionItem *header = [YTSettingsSectionItemClass itemWithTitle:name
            accessibilityIdentifier:nil
            detailTextBlock:nil
            selectBlock:nil];
        header.enabled = NO;
        [sectionItems addObject:header];
        NSDictionary *metadata = tweaksMetadata[name];

        // Toggle
        if (metadata[ToggleKey] == nil) {
            YTSettingsSectionItem *master = [YTSettingsSectionItemClass switchItemWithTitle:_LOC(bundle, @"ENABLED")
                titleDescription:nil
                accessibilityIdentifier:nil
                switchOn:TweakEnabled(name)
                switchBlock:^BOOL (YTSettingsCell *cell, BOOL enabled) {
                    [[NSUserDefaults standardUserDefaults] setBool:enabled forKey:EnabledKey(name)];
                    return YES;
                }
                settingItemId:0];
            [sectionItems addObject:master];
        }

        // Position
        NSString *topText = LOC(@"TOP");
        NSString *bottomText = LOC(@"BOTTOM");
        YTSettingsSectionItem *position = [YTSettingsSectionItemClass itemWithTitle:_LOC(bundle, @"POSITION")
            accessibilityIdentifier:nil
            detailTextBlock:^NSString *() {
                return ButtonPosition(name) ? bottomText : topText;
            }
            selectBlock:^BOOL (YTSettingsCell *cell, NSUInteger arg1) {
                NSArray <YTSettingsSectionItem *> *rows = @[
                    [YTSettingsSectionItemClass checkmarkItemWithTitle:topText titleDescription:LOC(@"TOP_DESC") selectBlock:^BOOL (YTSettingsCell *top, NSUInteger arg1) {
                        [[NSUserDefaults standardUserDefaults] setInteger:0 forKey:PositionKey(name)];
                        [settingsViewController reloadData];
                        return YES;
                    }],
                    [YTSettingsSectionItemClass checkmarkItemWithTitle:bottomText titleDescription:LOC(@"BOTTOM_DESC") selectBlock:^BOOL (YTSettingsCell *bottom, NSUInteger arg1) {
                        [[NSUserDefaults standardUserDefaults] setInteger:1 forKey:PositionKey(name)];
                        [settingsViewController reloadData];
                        return YES;
                    }]
                ];
                YTSettingsPickerViewController *picker = [[%c(YTSettingsPickerViewController) alloc] initWithNavTitle:_LOC(bundle, @"POSITION") pickerSectionTitle:nil rows:rows selectedItemIndex:ButtonPosition(name) parentResponder:[self parentResponder]];
                [settingsViewController pushViewController:picker];
                return YES;
            }];
        [sectionItems addObject:position];

        // Order
        NSString *orderText = LOC(@"ORDER");
        NSString *orderNoneText = LOC(@"ORDER_NONE");
        YTSettingsSectionItem *order = [YTSettingsSectionItemClass itemWithTitle:orderText
            accessibilityIdentifier:nil
            detailTextBlock:^NSString *() {
                int orderValue = ButtonOrder(name);
                return orderValue ? [NSString stringWithFormat:@"%d", orderValue] : orderNoneText;
            }
            selectBlock:^BOOL (YTSettingsCell *cell, NSUInteger arg1) {
                int count = tweaksMetadata.count;
                NSMutableArray <YTSettingsSectionItem *> *rows = [NSMutableArray arrayWithCapacity:count + 1];
                for (int i = 0; i <= count; ++i) {
                    NSString *title = i == 0 ? orderNoneText : [NSString stringWithFormat:@"%d", i];
                    [rows addObject:[YTSettingsSectionItemClass checkmarkItemWithTitle:title titleDescription:nil selectBlock:^BOOL (YTSettingsCell *cell, NSUInteger arg1) {
                        [[NSUserDefaults standardUserDefaults] setInteger:i forKey:OrderKey(name)];
                        [settingsViewController reloadData];
                        sortButtons(topButtons);
                        sortButtons(bottomButtons);
                        return YES;
                    }]];
                }
                int selectedItemIndex = ButtonOrder(name);;
                if (selectedItemIndex >= count) selectedItemIndex = 0;
                NSString *pickerTitle = [NSString stringWithFormat:@"%@ - %@", orderText, name];
                YTSettingsPickerViewController *picker = [[%c(YTSettingsPickerViewController) alloc] initWithNavTitle:pickerTitle pickerSectionTitle:nil rows:rows selectedItemIndex:selectedItemIndex parentResponder:[self parentResponder]];
                [settingsViewController pushViewController:picker];
                return YES;
            }];
        [sectionItems addObject:order];

        // Extra boolean settings
        if (metadata[ExtraBooleanKeys]) {
            for (NSString *key in metadata[ExtraBooleanKeys]) {
                NSString *titleKey = [NSString stringWithFormat:@"%@_KEY", key];
                NSString *descriptionKey = [NSString stringWithFormat:@"%@_KEY_DESC", key];
                YTSettingsSectionItem *extra = [YTSettingsSectionItemClass switchItemWithTitle:_LOC(bundle, titleKey)
                    titleDescription:_LOC(bundle, descriptionKey)
                    accessibilityIdentifier:nil
                    switchOn:[[NSUserDefaults standardUserDefaults] boolForKey:key]
                    switchBlock:^BOOL (YTSettingsCell *cell, BOOL enabled) {
                        [[NSUserDefaults standardUserDefaults] setBool:enabled forKey:key];
                        return YES;
                    }
                    settingItemId:0];
                [sectionItems addObject:extra];
            }
        }
    }
    NSString *title = LOC(@"VIDEO_OVERLAY");
    if ([settingsViewController respondsToSelector:@selector(setSectionItems:forCategory:title:icon:titleDescription:headerHidden:)]) {
        YTIIcon *icon = [%c(YTIIcon) new];
        icon.iconType = YT_TV;
        [settingsViewController setSectionItems:sectionItems forCategory:YTVideoOverlaySection title:title icon:icon titleDescription:nil headerHidden:NO];
    } else
        [settingsViewController setSectionItems:sectionItems forCategory:YTVideoOverlaySection title:title titleDescription:nil headerHidden:NO];
}

- (void)updateSectionForCategory:(NSUInteger)category withEntry:(id)entry {
    if (category == YTVideoOverlaySection) {
        [self updateYTVideoOverlaySectionWithEntry:entry];
        return;
    }
    %orig;
}

%end

%end

%ctor {
    tweaksMetadata = [NSMutableDictionary dictionary];
    topButtons = [NSMutableArray array];
    bottomButtons = [NSMutableArray array];
    YTFrostedGlassViewClass = objc_getClass("YTFrostedGlassView");
    hasFrostedGlass = YTFrostedGlassViewClass != nil;
    %init(Settings);
    %init(Top);
    %init(Bottom);
}

%dtor {
    [tweaksMetadata removeAllObjects];
    [topButtons removeAllObjects];
    [bottomButtons removeAllObjects];
}
