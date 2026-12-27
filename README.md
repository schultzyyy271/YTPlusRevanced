# YouTube Plus Revanced (ex. YTLite)
A flexible enhancer for YouTube on iOS, featuring over a hundred customizable options.

## Supported YouTube Version

| | |
|---|---|
| **Latest confirmed** | 21.51.1 (hooks audited against the binary; device test pending) |
| **Date ported** | December 24, 2026 |
| **YouTube Plus Revanced version** | beta6 |

---

## Main Features

* Ad blocking (video ads, banner ads, interstitials, promossheet ads)
* Save captions, thumbnails, posts, and profile pictures (video and audio downloads: see the limitation below)
* Copy video, comment, and post information
* Interface customization: Remove feed elements, hide or add tabs, and use Shorts-only mode
* Player settings: Gestures, default quality, auto-speed, auto-fullscreen
* Shorts controls: Open shorts as regular videos, hide shorts elements, shorts progress bar
* Export, import and reset settings. Clear cache once or automatically on app startup
* Built-in SponsorBlock
* And much, much more

> YouTube Plus preferences can be found in the YouTube Settings

### Video and audio downloads do not work on recent versions

YouTube's servers no longer send per-format file links to app versions from 21.30 or so onwards, only a
streaming endpoint. The download manager needs those links, so **Download video** and **Download audio**
report "YouTube sends no download links to this app version". Captions, thumbnails and copying video
information still work.

If you have YouTube Premium, turn off **Download manager** (Player settings) to get YouTube's own
offline downloads back.

---

## Integrated Tweaks

| Tweak | Author | Description |
|---|---|---|
| **YouPiP** | [PoomSmart](https://github.com/PoomSmart) | Native Picture-in-Picture for YouTube videos |
| **YTUHD** | [PoomSmart](https://github.com/PoomSmart) | Unlocks 1440p (2K) and 2160p (4K) resolutions |
| **Return YouTube Dislikes** | [PoomSmart](https://github.com/PoomSmart) | Restores dislike counts via the ReturnYoutubeDislike API |
| **YouQuality** | [PoomSmart](https://github.com/PoomSmart) | Video quality picker directly in the video overlay |
| **YTVideoOverlay** | [PoomSmart](https://github.com/PoomSmart) | Player overlay button registry (used by YouPiP/YouQuality) |
| **DontEatMyContent** | [PoomSmart](https://github.com/PoomSmart) | Prevents notch/Dynamic Island from covering video content |
| **Gonerino** | [castdrian](https://github.com/castdrian) | Block channels, videos and keywords in feeds |
| **YTweaks** | [PoomSmart](https://github.com/PoomSmart) | Night-mode dimming, force fullscreen, hide AI summaries, virtual bezel |
| **YouGroupSettings** | [PoomSmart](https://github.com/PoomSmart) | Settings grouping |
| **iSponsorBlock** | [Galactic-Dev](https://github.com/Galactic-Dev) | Auto-skip sponsored segments |

---

## YouTube 21.51.1 port

Every hook, called selector and KVC key was compared between the 21.41.5 and 21.51.1 binaries.

| Feature | 21.51.1 change | Fix |
|---|---|---|
| Video overlay buttons (YouPiP, YouQuality) — **crash** | `YTInlinePlayerBarContainerView` lost `enter/exitFullscreenButton`, `rightIcons` and `init` | Buttons are created in `initWithParentResponder:` and placed next to `enterExitFullscreenButton` |
| YTUHD — **crash** | `YTIHamplayerConfig.streamFilter` removed | Only used where it exists |
| iSponsorBlock modified time, `videoEndTime` — **crash** | `durationLabel` moved from the player bar to `WatchTimestampView` | Appended in `-[WatchTimestampView setDuration:isOffsetFromLive:]` |
| `noAds` (context decorator) | `decorateContext:` → `decorateContext:serviceType:`; account-scoped class → `…Impl` | Hooks the new signature on both classes |
| Interstitial promos | `YTInterstitialPromoViewController` → `…Impl` | Hooks both names |
| `noSearchHistory`, `noVoiceSearchButton` | `YTSearchViewController`, `YTPersonalizedSuggestionsCacheProvider` → `…Impl` | Hooks both names |
| `hideShortsSubscriptions` | `YTReelPausedStateCarouselView` → `YTReelAccessoryView` | Hooks both names |
| `noRelatedWatchNexts` | The player overlay now shows description/teaser panels through the same class | Those two panels are left alone |
| YouPiP | PiP can be refused by default through a server flag | Flag forced off |
| `playlistOldMinibar` | ⚠️ The old minibar layout is gone from the app | None — the toggle only works up to 21.41.5 |
| All Shorts features | The server switches Shorts to a new container that bypasses the hooked classes | That container is turned off, which brings back the classic one |
| `hideShortsSearch`, `hideShortsMore` | The Shorts top bar is one ELM element | Removed at the protobuf level like the action bar |
| `hideShortsLogo`, `hideShortsCamera` | ⚠️ Neither exists in the Shorts top bar any more | Shown as N/A |
| Tab bar toggles on iOS 26.1+ | The floating tab bar is a separate class, and its tabs are icon-only items | Handles both |
| Startup page → Subscriptions | YouTube can leave the Subscriptions tab out of the bar | Opens the page without showing a tab for it |
| `noAds` | Videos whose response still listed ads failed to play, and a Shorts refresh could crash | Uses YouTube's own no-op ads coordinator; ads are filtered from a copy |
| `dontSnapToChapter`, `premiumYTLogo` | The hooked methods no longer take effect | Hook the current player bar and logo controller |
| DontEatMyContent | The video view is created later than the hook ran, so nothing happened | Set up once the video is active |
| iSponsorBlock seek-bar colours | The bar views the markers were placed on are gone | Placed on the bar's own frame |
| Gonerino | Blocking could crash the feed; keywords had no UI | Entries are removed from the feed's model; keyword, channel and video lists are in settings |
| Return YouTube Dislike | Submitted votes were wrong (a dislike was sent as a like, a like as no vote) | Uses YouTube's status values |
| Recommended videos sometimes missing | One ad, Shorts shelf or merch shelf in a feed section removed the whole section | Only that entry is removed |
| Miniplayer sometimes did not expand on tap | iSponsorBlock let the player take touches YouTube had turned off | Limited to the SponsorBlock screen |
| "Something went wrong. Refresh and try again later" after seeking or on the next video | The server can refuse its normal streams to sideloaded apps | Switches to the video's HLS streams (up to 1080p) when that happens; **Player → Fix playback errors** always uses them |
| Premium promos on the watch page | They arrive through `YTWatchNextUpsellControllerImpl` and `YTPlaybackUpsellControllerImpl` | Both are blocked |

## YouTube 21.41.5 port

Every hook was re-audited against the 21.41.5 binary (IDA). What changed and how it was fixed:

| Feature | 21.41.5 change | Fix |
|---|---|---|
| Download manager | `YTGetDownloadActionCommandHandler` → `…Impl` | Hooks both names |
| YouPiP | `MLPIPController` → `MLPIPControllerImpl` | Hooks both names (normal + Legacy mode) |
| `noAds` (context decorator) | `YTAdsInnerTubeContextDecorator` → `…Impl` + `YTAccountScopedAdsInnerTubeContextDecorator` | Hooks all three |
| `noAds` (Shorts level 7) | `-[YTReelDataSource makeContentModelForEntry:]` → `+[YTReelContentModel makeContentModelForEntry:]` | Hooks the class method; `videoType` read as `int` |
| `shortsOnlyMode` | `showPivotBar` moved to `YTAppViewControllerImpl` | Hooks both |
| `redProgressBar` | buffered colour moved to `YTPlayerBarSegmentView` | Hooks both |
| Native share | GPB extension accessors became stripped C functions; `GPBUnknownFieldSet` replaced by `GPBUnknownFields` | Looks extensions up by field number via `-[GPBMessage messageForFieldNumber:messageClass:]`; parses with either protobuf API |
| YTUHD | libvpx (software VP9) removed — VP9 with `SupportsCodec`=NO now fails with HAM error 2103; `SupportsCodec` gained a 2nd argument | VP9 gets the real hardware answer when no software decoder exists (AV1 uses hardware where available, else dav1d); pattern lookup no longer needs `libundirect.dylib` |
| Shorts header (`hideShortsChannelName`, `Description`, `AudioTrack`, `Source`, `Thanks`, `PromoCards`) | `YTReelWatchHeaderView` setters removed; the header is one ELM element rendered in C++ | Items are removed from the overlay's ELM element (protobuf wire level) before it renders |
| Shorts action bar (`hideShortsLike`, `Dislike`, `Comments`, `Share`, `Remix`) | Same ELM element; buttons carry stable `id.reel_*_button` IDs | Removed at the protobuf level — locale-independent, no longer ⚠️. `hideShortsShare` had no implementation before |
| Sideloading | `OGLPhenotypeFlagServiceImpl` removed | Also spoofs `-[SSOBundleIdServiceImpl bundleId]` |
| iSponsorBlock | `segmentablePlayerBar` removed | Fallback guarded (`modularPlayerBar` is used) |

Still unbound on 21.41.5 by design: the older-version fallbacks listed in the audit (old `MLPlayerPoolImpl`/decoder-factory signatures, `YTLikeService`, `YTReelWatchHeaderView`, `YTVideoZoomOverlayView`, …) — each has a current-version sibling that binds. `hideShortsAvatars` stays ⚠️: the Shorts action bar no longer has an avatar button.

**Shorts field numbers** used by the pruner are documented next to it in `YTPlus.x` and were checked against live `reel_item_watch` responses (`?alt=proto`) for 48 Shorts.

## Toggle Status (YouTube 21.24.3)

The toggles below broke on 21.16.2 when YouTube removed the methods they hooked. They were re-fixed for 21.24.3 by re-deriving the new hook points from the binary (IDA). Status:

| Toggle | Feature | 21.24.3 fix |
|---|---|---|
| `noFreeZoom` | Disable pinch-to-zoom | ✅ Config renamed → now hooks `YTColdConfig.videoZoomFreeZoomEnabled` |
| `hideSortComments` | Hide comment sort chips | ✅ Hides `YTCommentsHeaderView.sortMenuButton` (config gone) |
| `stockVolumeHUD` | Use stock iOS volume HUD | ✅ Forces `YTWatchLayerViewController.volumeBarViewCanDisplayVolumeBar:` → NO, suppressing YT's custom bar |
| `disableRTL` | Disable right-to-left text | 🟡 Partial — hooks `YTFormattedStringLabel.forceRTLTextAlignment` (covers YT formatted labels only; `NSParagraphStyle` methods stay removed) |
| `hideShortsLike` / `Dislike` / `Comments` / `Remix` | Hide Shorts action-bar buttons | ✅ on 21.41.5 (protobuf-level, see above); the 21.24.3 `accessibilityLabel` walker remains as a fallback |
| `hideShortsAvatars` | Hide avatars on shorts | ⚠️ Disabled — the Shorts action bar no longer has an avatar button |

---

## Build Instructions

Requires macOS with [Theos](https://theos.dev) installed.

Theos currently ships Logos `777925d`, which drops everything after `%orig` on a line and breaks this
project's one-line hooks. Pin the previous Logos once (CI does the same):

```bash
git -C "$THEOS/vendor/logos" checkout a62370066a97e36d59b200a9fa10c5091f5e8972
```

```bash
THEOS_PACKAGE_SCHEME=rootless make clean package DEBUG=0 FINALPACKAGE=1
```

After building, verify the dylib:

```bash
python3 VERIFY_FIX.py .theos/obj/YouTubePlusRevanced.dylib
```

## Sideloading

Use [Sideloadly](https://sideloadly.io) to inject the dylibs and bundles into a decrypted YouTube 21.51.1 IPA. The `.deb` contains:

* `YouTubePlusRevanced.dylib` + `.plist` — main tweak
* `YouTubePlusRevanced.bundle` — localization and assets

---

## Diagnostic log (verifying runtime-dependent features)

Some fixes (Shorts button hiding, RYD Shorts dislikes, the comments/volume hooks) depend on
runtime behavior that can't be confirmed from the binary alone. To record what happens on the device:

1. Turn on **YouTube settings → YouTube Plus Revanced → Diagnostic log**, then close and reopen YouTube.
2. Open a normal video, open its **comments**, open a **Short**, and open **YouTube Settings**.
3. **Shake the device while the problem is on screen.** The share sheet opens with
   `YTPlusDiag.log`; send that file to the dev.

The log can contain text from the screen, such as video titles. It stays on the device unless you
share it, and turning the switch off deletes it. It includes:

* **Hook binding self-check** (~4s after launch or after turning the log on): iterates every app hook in the project
  (`YTPDiagHooks.h`, auto-generated) and verifies each `(class, selector)` still resolves to a
  method in the installed YouTube binary. Prints `UNBOUND`/`MISSING CLASS` for any dead hook and
  a `bound / unbound / missing-class` summary. ⚠️ Intentional version-fallback hooks (old
  `MLPlayerPoolImpl` signatures, `YTLikeService`, the pre-21.24.3 init variants, etc.) appear
  `UNBOUND` *by design* — what matters is that each feature's **current-signature** hook binds.
* **Fire logs** for the behaviorally-uncertain hooks (hideSortComments, stockVolumeHUD,
  disableRTL, RYD Shorts, YouPiP autonav) with their key values.
* **Feed entries**: the template name of each entry, whether it was hidden (`hidden`), links to
  Premium (`premium`) or opens the Shorts player (`reel`), its thumbnail names (`thumbs`), and the
  text of likely Premium promos.
* **Playback errors**: the full error, and whether the server refused the video's streams.
* **Tab bar**: the tabs left after editing, `(icon)` marking those YouTube sent as icon-only. With
  `hidden=1` the last one has no button and is only there to open on.
* **On-screen dump**: the labels and identifiers of everything on screen at the moment of the shake.
* **Shorts action-bar dump**: every button's class / `accessibilityLabel` / `accessibilityIdentifier`,
  so the Shorts-hide match strings can be set to the real values.

Lines are written to `<app sandbox>/Documents/YTPlusDiag.log` and `NSLog`'d with `[YTPDIAG]`. Repeated
lines are skipped, and a log over 1 MB is started again at the next launch.

To regenerate `YTPDiagHooks.h` after adding/removing hooks, re-run the awk extractor over the
project sources (the same one used to audit hooks) and rebuild the `kYTPHookPairs` array.

---

## Credits

Based on [YTLite](https://github.com/dayanch96/YTLite) by [@dayanch96](https://github.com/dayanch96). Tweak sources by [PoomSmart](https://github.com/PoomSmart) and community contributors.
