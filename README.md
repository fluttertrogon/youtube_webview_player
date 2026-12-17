# youtube_webview_player

A YouTube player for Flutter built on [`webview_flutter`](https://pub.dev/packages/webview_flutter).
Pass a YouTube link or a video id and get an inline player with fullscreen,
a loading thumbnail, resume-where-you-left-off, and playback callbacks.

```dart
YoutubeWebviewPlayer(video: 'https://youtu.be/aqz-KE-bpKQ', isInline: true)
```

## Features

- **URL or id**: accepts `watch?v=`, `youtu.be/`, `embed/` and `shorts/` links, or a bare 11-character id.
- **Inline and fullscreen**: the fullscreen button moves the *same* webview into a landscape page with a short fade. Playback continues without reloading or re-buffering.
- **Loading thumbnail**: shows the video thumbnail with a spinner until playback starts, instead of a blank box.
- **Faster first load**: `YoutubeWebviewPlayer.prewarm()` opens YouTube's connections and caches its player script before the first video is shown.
- **Resume position**: plug any storage into `YoutubePositionStore` and each video resumes where it was left.
- **Callbacks**: play, progress, pause, ended, completed (once), and dispose. Use them to report progress to your backend or track watch time.
- **Controller**: `play()`, `pause()`, `seekTo()`, plus live `position`, `duration` and `isPlaying`.
- **Simplified player UI**: hides the share and "Watch on YouTube" menu items, the title bar, end-screen suggestions and the pause overlay. Settings and captions stay available.
- **No zoom in fullscreen**: page zoom is locked, so the video always fills the screen at the right size.
- **Error 153 recovery**: reloads automatically when YouTube reports a player configuration error.
- **Privacy-enhanced mode**: loads from `youtube-nocookie.com`.

## Platform support

| Android | iOS   |
|---------|-------|
| SDK 24+ | 13.0+ |

## Installation

```yaml
dependencies:
  youtube_webview_player: ^0.1.1
```

```dart
import 'package:youtube_webview_player/youtube_webview_player.dart';
```

### Android

The app needs internet access. Release builds need this in `android/app/src/main/AndroidManifest.xml`:

```xml
<uses-permission android:name="android.permission.INTERNET" />
```

Set `minSdk` to at least 24 in `android/app/build.gradle`.

### iOS

No extra setup.

## Usage

### Basic inline player

Give the player a size, usually with `AspectRatio`:

```dart
AspectRatio(
  aspectRatio: 16 / 9,
  child: YoutubeWebviewPlayer(
    video: 'https://www.youtube.com/watch?v=aqz-KE-bpKQ',
    isInline: true,
    referer: 'https://com.mycompany.myapp',
  ),
)
```

> **Set `referer`** to an identifier for your app, such as its bundle id in URL
> form. YouTube rejects embeds that arrive without a referer ("error 153").

### Callbacks

All times are in seconds.

```dart
YoutubeWebviewPlayer(
  video: videoUrl,
  isInline: true,
  onPlay: () => watchTimer.start(),
  onProgress: (position, duration) {},       // several times a second
  onPause: (position, duration) => api.saveProgress(position, duration),
  onEnded: (position, duration) {},          // every time the end is reached
  onCompleted: () => markLessonDone(),       // once per player
  onDispose: (position, duration) => api.saveProgress(position, duration),
)
```

### Resume where the user left off

`YoutubePositionStore` works with any storage. Keys look like
`video_progress_<videoId>`.

```dart
final prefs = await SharedPreferences.getInstance();

YoutubeWebviewPlayer(
  video: videoUrl,
  isInline: true,
  positionStore: YoutubePositionStore(
    read: (key) => prefs.getInt(key),
    write: (key, seconds) => prefs.setInt(key, seconds),
  ),
)
```

The position is saved every 5 seconds of playback (`saveEverySeconds`), on
pause, and when the player closes. An explicit `startTime` takes priority over
the stored value. For positions that last only for the app session, use
`YoutubePositionStore.memory()`.

### Faster first load

Call `prewarm` when a screen that shows videos opens, for example while its
list loads:

```dart
@override
void initState() {
  super.initState();
  YoutubeWebviewPlayer.prewarm(referer: 'https://com.mycompany.myapp');
}
```

It loads the embed page once in a hidden webview and streams no video. It
runs once per app session, does nothing on later calls, and never throws.

### Controller

```dart
final controller = YoutubePlayerController();

YoutubeWebviewPlayer(video: videoUrl, isInline: true, controller: controller);

controller.pause();
controller.seekTo(controller.position + 10);

ListenableBuilder(
  listenable: controller,
  builder: (_, _) => Text('${controller.position.toInt()} / ${controller.duration.toInt()}s'),
);
```

Dispose the controller with its owning `State`.

### Fullscreen and orientation

With `isInline: true`, the fullscreen button opens a landscape page on the
root navigator. It covers bottom navigation bars, and the video keeps playing
through the switch. On exit, the player restores the app's orientation
straight away. The default is portrait. If your app allows landscape, for
example on tablets, pass your own:

```dart
YoutubeWebviewPlayer(
  video: videoUrl,
  isInline: true,
  onRestoreOrientation: () => SystemChrome.setPreferredOrientations(DeviceOrientation.values),
)
```

With `isInline: false`, the widget is itself a full black landscape page.
Push it as a route.

### Video ids

```dart
YoutubeUtils.resolveVideoId('https://youtu.be/aqz-KE-bpKQ'); // 'aqz-KE-bpKQ'
YoutubeUtils.resolveVideoId('aqz-KE-bpKQ');                  // 'aqz-KE-bpKQ'
YoutubeUtils.resolveVideoId('https://example.com');          // null
YoutubeUtils.thumbnailUrl('aqz-KE-bpKQ');                    // hqdefault.jpg URL
```

When `video` can't be resolved, the player shows "Invalid YouTube link"
instead of loading.

## Parameters

| Parameter | Type | Default | Description |
|---|---|---|---|
| `video` | `String` | required | YouTube URL or video id |
| `isInline` | `bool` | `false` | Inline in the layout, or a fullscreen landscape page |
| `startTime` | `double` | `0` | Start position in seconds. Overrides `positionStore` when > 0 |
| `autoPlay` | `bool` | `true` | Start playing on load |
| `referer` | `String` | package id | Referer header sent to YouTube. Set your app's id |
| `showFullscreenButton` | `bool` | `true` | Show the fullscreen toggle |
| `showThumbnailWhileLoading` | `bool` | `true` | Thumbnail and spinner until playback starts |
| `loadingIndicator` | `Widget?` | white spinner | Replaces the default spinner |
| `maxErrorRetries` | `int` | `2` | Reloads after YouTube error 153 |
| `controller` | `YoutubePlayerController?` | `null` | External control and state |
| `positionStore` | `YoutubePositionStore?` | `null` | Remember positions; `null` remembers nothing |
| `onPlay` | `VoidCallback?` | | Playback started or resumed |
| `onProgress` | `(pos, dur)` | | Every `timeupdate` |
| `onPause` | `(pos, dur)` | | Playing → paused |
| `onEnded` | `(pos, dur)` | | Reached the end |
| `onCompleted` | `VoidCallback?` | | Reached the end; at most once per player |
| `onDispose` | `(pos, dur)` | | Player closed after playback moved past 0 |
| `onRestoreOrientation` | `Future<void> Function()?` | portrait | Orientation to restore after fullscreen |

## How it works

The player loads the privacy-enhanced embed URL directly in the webview and
injects a script after each page load. The script trims the player UI and
reports video events. It reports them through
`window.flutter_inappwebview.callHandler(name, data)`. A small shim defines
that function on top of a webview_flutter JavaScript channel named
`YTBridge`. The script itself is unchanged from the original in-app version.

## Notes

- **YouTube's terms**: when you embed YouTube in your app, you're responsible for following the [YouTube API Services Terms of Service](https://developers.google.com/youtube/terms/api-services-terms-of-service) and the related developer policies.
- Only public and embeddable videos play. Videos whose owners turned off embedding show YouTube's own error.
- YouTube can change its player page at any time. If it does, parts of the UI trimming may stop working until the package is updated.

## License

MIT. See [LICENSE](LICENSE).
