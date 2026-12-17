# Changelog

All notable changes to this package are listed here.
The project follows [Semantic Versioning](https://semver.org/).

## 0.1.1

### Fixed

- **Fullscreen zoom:** the video no longer appears zoomed in when the player goes fullscreen.
  - Page zoom is turned off (`enableZoom(false)`), and the page's viewport is locked to scale 1.
  - The video is sized to the full screen with `object-fit: contain`, and a resize event is sent after the layout changes so YouTube re-measures the player.
- **Progress callbacks not firing:** when YouTube creates the `<video>` element late, its events were never attached, so `onProgress` and `onPause` could stay silent. The player now looks for the element every 500 ms and attaches its listeners once.

## 0.1.0

First public release. The player started as the in-app YouTube player of the
MentorBee app and was extracted into this standalone package.

### Added

- `YoutubeWebviewPlayer` widget, built on `webview_flutter`:
  - accepts a YouTube URL (`watch?v=`, `youtu.be/`, `embed/`, `shorts/`) or a bare video id;
  - inline mode with a fullscreen button, and a standalone landscape page mode;
  - loads the privacy-enhanced `youtube-nocookie.com` embed with a configurable `referer`;
  - simplified player UI: hides the share and "Watch on YouTube" menu items, the title bar, end-screen suggestions and the pause overlay, while settings and captions stay available;
  - automatic reload on YouTube "error 153", up to `maxErrorRetries` times;
  - thumbnail and spinner while loading (`showThumbnailWhileLoading`, `loadingIndicator`), with a black webview background to avoid a white flash.
- Fullscreen moves the existing webview into a fullscreen route instead of creating a second one, so playback continues without reloading or re-buffering.
  - The route fades in and out (150 ms) and opens on the root navigator, so it covers bottom bars.
  - Landscape is set before the route opens, and the app's orientation is restored as soon as the user exits.
- Callbacks: `onPlay`, `onProgress`, `onPause`, `onEnded`, `onCompleted` (once per player), `onDispose`, `onRestoreOrientation`.
- `YoutubePositionStore` for remembering each video's position with any storage, plus `YoutubePositionStore.memory()`.
- `YoutubePlayerController`: `play()`, `pause()`, `seekTo()`, plus `position`, `duration` and `isPlaying` as a `ChangeNotifier`.
- `YoutubeWebviewPlayer.prewarm()` / `YoutubePrewarmer` warm up YouTube connections and the player script cache for a faster first load.
- `YoutubeUtils`: `resolveVideoId`, `extractVideoId`, `isVideoId`, `thumbnailUrl`, `buildEmbedUrl`, `embedHeaders`.
- Example app and unit tests for video id parsing.

### Changed (compared with the original in-app player)

- Moved from `flutter_inappwebview` to `webview_flutter`. The original player script is kept unchanged; a small shim maps its `flutter_inappwebview.callHandler` calls to a webview_flutter JavaScript channel.
- App-specific logic was removed: no storage, network calls or navigation library inside the package. Everything app-specific goes through callbacks and `YoutubePositionStore`.
- Entering fullscreen no longer pauses the video, and leaving it no longer reloads the inline player.
- An inline player no longer resets the app's orientation and system bars when it's disposed. Only the fullscreen page does.
