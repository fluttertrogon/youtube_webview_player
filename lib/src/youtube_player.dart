import 'dart:async';
import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:webview_flutter/webview_flutter.dart';
import 'package:webview_flutter_android/webview_flutter_android.dart';
import 'package:webview_flutter_wkwebview/webview_flutter_wkwebview.dart';

import 'youtube_js.dart';
import 'youtube_player_controller.dart';
import 'youtube_position_store.dart';
import 'youtube_prewarm.dart';
import 'youtube_utils.dart';

/// Called with the playback position and video duration, both in seconds.
typedef YoutubeTimeCallback = void Function(double position, double duration);

/// A YouTube player rendered in a webview.
///
/// * [isInline] `true`: renders only the player, sized by its parent. The
///   fullscreen button moves the same webview into a landscape page, so
///   playback continues without reloading.
/// * [isInline] `false`: renders a full black page locked to landscape.
///
/// Pass a [positionStore] to resume each video where it was left. For
/// anything app-specific (API progress saves, analytics) use the callbacks.
class YoutubeWebviewPlayer extends StatefulWidget {
  const YoutubeWebviewPlayer({
    super.key,
    required this.video,
    this.isInline = false,
    this.startTime = 0,
    this.autoPlay = true,
    this.referer = 'https://com.youtube_webview_player.app',
    this.showFullscreenButton = true,
    this.showThumbnailWhileLoading = true,
    this.loadingIndicator,
    this.maxErrorRetries = 2,
    this.controller,
    this.positionStore,
    this.onPlay,
    this.onProgress,
    this.onPause,
    this.onEnded,
    this.onCompleted,
    this.onDispose,
    this.onRestoreOrientation,
  });

  /// A YouTube URL (watch, youtu.be, embed, shorts) or a bare 11-character
  /// video id. URLs have their id extracted; ids are used as-is.
  final String video;

  /// Render inline (inside the parent's layout) or as a fullscreen page.
  final bool isInline;

  /// Position, in seconds, to start playback from. When 0 and a
  /// [positionStore] is given, the saved position is used instead.
  final double startTime;

  final bool autoPlay;

  /// Referer header sent with the embed request. YouTube rejects embeds
  /// without a referer with "error 153", so give your app's id here,
  /// e.g. `https://com.mycompany.myapp`.
  final String referer;

  final bool showFullscreenButton;

  /// Shows the video's thumbnail with [loadingIndicator] until the video
  /// starts playing, instead of a blank box.
  final bool showThumbnailWhileLoading;

  /// Shown over the thumbnail while loading. Defaults to a white spinner.
  final Widget? loadingIndicator;

  /// How many times to reload after YouTube error 153 before giving up.
  final int maxErrorRetries;

  /// Optional controller to play / pause / seek from outside.
  final YoutubePlayerController? controller;

  /// Remembers each video's position so it resumes where it was left.
  /// Null: nothing is remembered.
  final YoutubePositionStore? positionStore;

  /// The video started or resumed playing.
  final VoidCallback? onPlay;

  /// Fires on every `timeupdate` of the video (several times a second).
  final YoutubeTimeCallback? onProgress;

  /// The video went from playing to paused.
  final YoutubeTimeCallback? onPause;

  /// The video played to the end. `position` equals `duration`.
  final YoutubeTimeCallback? onEnded;

  /// The video played to the end. Unlike [onEnded], fires at most once per
  /// player (replays don't fire it again).
  final VoidCallback? onCompleted;

  /// This player instance is being closed (page popped, widget removed, or
  /// the fullscreen page exited). Only called when playback moved past 0.
  /// A good place for a final progress save.
  final YoutubeTimeCallback? onDispose;

  /// Restores the app's orientation when the player is disposed. Defaults to
  /// portrait (up and down). Pass your own when the app allows landscape,
  /// e.g. on tablets.
  final Future<void> Function()? onRestoreOrientation;

  /// Warms up YouTube loading (connections + player script cache) so the
  /// first player opens faster. Call once early, e.g. when a screen with
  /// videos opens. Safe to call many times; it runs once per session and
  /// never throws. See [YoutubePrewarmer].
  static Future<void> prewarm({
    String referer = 'https://com.youtube_webview_player.app',
  }) => YoutubePrewarmer.prewarm(referer: referer);

  @override
  State<YoutubeWebviewPlayer> createState() => _YoutubeWebviewPlayerState();
}

class _YoutubeWebviewPlayerState extends State<YoutubeWebviewPlayer> {
  late final WebViewController _webViewController;
  late final String? _videoId;
  String _embedUrl = '';
  int _retryCount = 0;
  double _currentPosition = 0;
  int _lastStoredSecond = 0;
  bool _hasFiredCompletion = false;

  /// True until the video starts playing. A notifier (not setState) so the
  /// fullscreen route, which is built once, also updates.
  final ValueNotifier<bool> _isLoading = ValueNotifier<bool>(true);
  Timer? _loadingFallbackTimer;

  /// Never keep the thumbnail up longer than this, e.g. when autoplay is
  /// off or YouTube shows an error the user needs to see.
  static const Duration _loadingFallback = Duration(seconds: 12);

  /// Inline mode only: the webview is currently shown by the fullscreen
  /// route, so this widget renders a placeholder instead.
  bool _webViewInFullscreenRoute = false;
  double _duration = 0;

  @override
  void initState() {
    super.initState();
    _videoId = YoutubeUtils.resolveVideoId(widget.video);
    _webViewController = _createWebViewController();
    widget.controller?.attach(_webViewController);
    _startLoading();
    _loadingFallbackTimer = Timer(_loadingFallback, _markLoaded);

    // If it's the dedicated page, start in landscape
    if (!widget.isInline) _enterLandscape();
  }

  /// Picks the start position (explicit startTime, else the stored one)
  /// and loads the embed page.
  Future<void> _startLoading() async {
    final videoId = _videoId;
    if (videoId == null) return;

    double start = widget.startTime > 0 ? widget.startTime : 0;
    final store = widget.positionStore;
    if (start <= 0 && store != null) {
      try {
        final saved = await store.read(store.keyFor(videoId));
        if (saved != null && saved > 0) start = saved.toDouble();
      } catch (_) {}
      if (!mounted) return;
    }

    _currentPosition = start;
    _embedUrl = YoutubeUtils.buildEmbedUrl(
      videoId,
      startTime: start,
      autoPlay: widget.autoPlay,
    );
    _loadUrl(_embedUrl);
  }

  /// Saves the position to [YoutubeWebviewPlayer.positionStore].
  /// With [throttled], only every `saveEverySeconds` seconds of playback.
  void _storePosition({bool throttled = false}) {
    final store = widget.positionStore;
    final videoId = _videoId;
    if (store == null || videoId == null) return;
    final second = _currentPosition.toInt();
    if (second <= 0) return;
    if (throttled) {
      if (second == _lastStoredSecond ||
          second % store.saveEverySeconds != 0) {
        return;
      }
    }
    _lastStoredSecond = second;
    try {
      store.write(store.keyFor(videoId), second);
    } catch (_) {}
  }

  @override
  void didUpdateWidget(covariant YoutubeWebviewPlayer oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.controller != widget.controller) {
      oldWidget.controller?.detach(_webViewController);
      widget.controller?.attach(_webViewController);
    }
  }

  WebViewController _createWebViewController() {
    final PlatformWebViewControllerCreationParams params;
    if (WebViewPlatform.instance is WebKitWebViewPlatform) {
      params = WebKitWebViewControllerCreationParams(
        allowsInlineMediaPlayback: true,
        mediaTypesRequiringUserAction: const <PlaybackMediaTypes>{},
      );
    } else {
      params = const PlatformWebViewControllerCreationParams();
    }

    final controller = WebViewController.fromPlatformCreationParams(params)
      ..setJavaScriptMode(JavaScriptMode.unrestricted)
      // Black instead of the default white flash while the page loads.
      ..setBackgroundColor(Colors.black)
      // No page zoom (see also _lockScaleJs).
      ..enableZoom(false)
      ..addJavaScriptChannel(
        kBridgeChannelName,
        onMessageReceived: _onBridgeMessage,
      )
      ..setNavigationDelegate(
        NavigationDelegate(
          onPageFinished: (_) {
            _injectHideUI();
            // Without autoplay nothing will "play", so show the page now.
            if (!widget.autoPlay) _markLoaded();
          },
          onNavigationRequest: (_) => NavigationDecision.navigate,
        ),
      );

    final platform = controller.platform;
    if (platform is AndroidWebViewController) {
      platform.setMediaPlaybackRequiresUserGesture(false);
    }
    return controller;
  }

  Map<String, String> _getHeaders() => YoutubeUtils.embedHeaders(widget.referer);

  void _markLoaded() {
    _loadingFallbackTimer?.cancel();
    if (_isLoading.value) _isLoading.value = false;
  }

  Future<void> _loadUrl(String url) {
    return _webViewController.loadRequest(
      Uri.parse(url),
      headers: _getHeaders(),
    );
  }

  /// The same webview grows and shrinks between
  /// inline and fullscreen. Keep the page at scale 1, keep the whole picture
  /// inside the view, and have YouTube measure again after each resize.
  static const String _lockScaleJs = """
    (function() {
      var meta = document.querySelector('meta[name=viewport]');
      if (!meta) {
        meta = document.createElement('meta');
        meta.name = 'viewport';
        document.head.appendChild(meta);
      }
      meta.content = 'width=device-width, initial-scale=1, minimum-scale=1, maximum-scale=1, user-scalable=no';

      var style = document.createElement('style');
      style.textContent = '.html5-main-video { position: fixed !important; margin: 0 !important; transform: none !important; width: 100vw !important; height: 100vh !important; left: 0 !important; top: 0 !important; object-fit: contain !important; }';
      document.head.appendChild(style);

      var size = window.innerWidth + 'x' + window.innerHeight;
      setInterval(function() {
        var now = window.innerWidth + 'x' + window.innerHeight;
        if (now === size) return;
        size = now;
        setTimeout(function() { window.dispatchEvent(new Event('resize')); }, 300);
      }, 250);
    })();
  """;

  Future<void> _injectHideUI() async {
    try {
      await _webViewController.runJavaScript(_lockScaleJs);
      await _webViewController.runJavaScript(kBridgeShimJs);
      await _webViewController.runJavaScript(kPlayerJs);
    } catch (_) {}
  }

  // ---- JS bridge ----

  void _onBridgeMessage(JavaScriptMessage message) {
    Map<String, dynamic> payload;
    try {
      payload = jsonDecode(message.message) as Map<String, dynamic>;
    } catch (_) {
      return;
    }
    final handler = payload['handler'];
    final args = payload['args'];
    final data = args is Map ? args : const {};

    switch (handler) {
      case 'onPlayed':
        _markLoaded();
        widget.controller?.update(isPlaying: true);
        widget.onPlay?.call();
        break;

      case 'onPositionChanged':
        if (!data.containsKey('position')) return;
        // Autoplay can start before the script is injected, so the 'play'
        // event may be missed; the first timeupdate also means "playing".
        _markLoaded();
        _currentPosition = (data['position'] as num).toDouble();
        _readDuration(data);
        widget.controller?.update(
          position: _currentPosition,
          duration: _duration,
        );
        _storePosition(throttled: true);
        widget.onProgress?.call(_currentPosition, _duration);
        break;

      case 'onPaused':
        _markLoaded();
        widget.controller?.update(isPlaying: false);
        if (args == null) return;
        _currentPosition =
            (data['position'] as num?)?.toDouble() ?? _currentPosition;
        _readDuration(data);
        _storePosition();
        widget.onPause?.call(_currentPosition, _duration);
        break;

      case 'onEnded':
        _markLoaded();
        _readDuration(data);
        if (_duration > 0) _currentPosition = _duration;
        widget.controller?.update(
          position: _currentPosition,
          duration: _duration,
          isPlaying: false,
        );
        widget.onEnded?.call(_currentPosition, _duration);
        if (!_hasFiredCompletion) {
          _hasFiredCompletion = true;
          widget.onCompleted?.call();
        }
        break;

      case 'onError153':
        if (_retryCount < widget.maxErrorRetries) {
          _retryCount += 1;
          final String cacheBuster = DateTime.now().millisecondsSinceEpoch
              .toString();
          _loadUrl('$_embedUrl&cb=$cacheBuster');
        }
        break;
    }
  }

  void _readDuration(Map data) {
    final duration = data['duration'];
    if (duration is num && duration > 0) _duration = duration.toDouble();
  }

  // ---- Fullscreen ----
  //
  // Inline fullscreen MOVES the existing webview into a fullscreen route
  // instead of creating a second one, so playback continues with no reload,
  // no re-buffering and no position jump. A WebViewController may only be
  // shown by one WebViewWidget at a time, so each hand-over waits a frame
  // for the previous WebViewWidget to be removed before the next one is
  // built (Android otherwise fails with "child already has a parent").

  static const Duration _fullscreenFade = Duration(milliseconds: 150);

  void _enterLandscape() {
    SystemChrome.setPreferredOrientations([
      DeviceOrientation.landscapeRight,
      DeviceOrientation.landscapeLeft,
    ]);
    SystemChrome.setEnabledSystemUIMode(SystemUiMode.immersiveSticky);
  }

  void _restoreOrientation() {
    final restore = widget.onRestoreOrientation;
    if (restore != null) {
      restore();
    } else {
      SystemChrome.setPreferredOrientations([
        DeviceOrientation.portraitUp,
        DeviceOrientation.portraitDown,
      ]);
    }
    SystemChrome.setEnabledSystemUIMode(
      SystemUiMode.manual,
      overlays: [SystemUiOverlay.top, SystemUiOverlay.bottom],
    );
  }

  Future<void> _enterFullscreen() async {
    if (_webViewInFullscreenRoute) return;

    // Rotate first so the route opens already in landscape.
    _enterLandscape();

    // Release the webview from the inline slot, then wait for that frame.
    setState(() => _webViewInFullscreenRoute = true);
    await WidgetsBinding.instance.endOfFrame;
    if (!mounted) return;

    final route = PageRouteBuilder<void>(
      opaque: true,
      transitionDuration: _fullscreenFade,
      reverseTransitionDuration: _fullscreenFade,
      pageBuilder: (routeContext, _, _) => PopScope(
        // Rotate back as soon as the user exits, not after the fade ends.
        onPopInvokedWithResult: (didPop, _) {
          if (didPop) _restoreOrientation();
        },
        child: Scaffold(
          backgroundColor: Colors.black,
          body: SafeArea(
            child: _buildPlayerContent(
              isFullScreen: true,
              onToggle: () => Navigator.of(routeContext).maybePop(),
            ),
          ),
        ),
      ),
      transitionsBuilder: (_, animation, _, child) =>
          FadeTransition(opacity: animation, child: child),
    );

    // Root navigator so the player covers bottom bars of nested navigators.
    await Navigator.of(context, rootNavigator: true).push(route);

    // Popped: wait until the route is gone (fade finished, widget removed)
    // before the inline slot takes the webview back.
    await route.completed;
    await WidgetsBinding.instance.endOfFrame;
    if (!mounted) return;
    setState(() => _webViewInFullscreenRoute = false);
  }

  @override
  void dispose() {
    _loadingFallbackTimer?.cancel();
    _isLoading.dispose();
    widget.controller?.detach(_webViewController);
    if (_currentPosition > 0) {
      _storePosition();
      widget.onDispose?.call(_currentPosition, _duration);
    }
    // Only the dedicated fullscreen page changes orientation; an inline
    // player leaves the app's orientation alone.
    if (!widget.isInline) _restoreOrientation();
    super.dispose();
  }

  // ---- UI ----

  Widget _buildWebView() {
    final platform = _webViewController.platform;
    if (platform is AndroidWebViewController) {
      return WebViewWidget.fromPlatformCreationParams(
        params: AndroidWebViewWidgetCreationParams(
          controller: platform,
          displayWithHybridComposition: true,
        ),
      );
    }
    return WebViewWidget(controller: _webViewController);
  }

  Widget _buildPlayerContent({
    required bool isFullScreen,
    required VoidCallback onToggle,
  }) {
    if (_videoId == null) {
      return const ColoredBox(
        color: Colors.black,
        child: Center(
          child: Text(
            'Invalid YouTube link',
            style: TextStyle(color: Colors.white70),
          ),
        ),
      );
    }

    return Stack(
      children: [
        _buildWebView(),
        if (widget.showThumbnailWhileLoading) _buildLoadingOverlay(),
        if (widget.showFullscreenButton)
          // Fullscreen button overlay at bottom right
          Positioned(
            bottom: 10,
            right: 10,
            child: GestureDetector(
              onTap: onToggle,
              child: Container(
                padding: const EdgeInsets.all(8),
                decoration: BoxDecoration(
                  color: Colors.black.withValues(alpha: 0.6),
                  borderRadius: BorderRadius.circular(8),
                ),
                child: Icon(
                  isFullScreen ? Icons.fullscreen_exit : Icons.fullscreen,
                  color: Colors.white,
                  size: 24,
                ),
              ),
            ),
          ),
      ],
    );
  }

  Widget _buildLoadingOverlay() {
    return ValueListenableBuilder<bool>(
      valueListenable: _isLoading,
      builder: (_, isLoading, _) => IgnorePointer(
        // Taps always reach the webview, even while the overlay shows.
        child: AnimatedOpacity(
          opacity: isLoading ? 1 : 0,
          duration: const Duration(milliseconds: 250),
          child: ColoredBox(
            color: Colors.black,
            child: Stack(
              fit: StackFit.expand,
              children: [
                Image.network(
                  YoutubeUtils.thumbnailUrl(_videoId!),
                  fit: BoxFit.cover,
                  gaplessPlayback: true,
                  errorBuilder: (_, _, _) => const SizedBox.shrink(),
                ),
                Center(
                  child:
                      widget.loadingIndicator ??
                      const SizedBox(
                        width: 36,
                        height: 36,
                        child: CircularProgressIndicator(
                          strokeWidth: 3,
                          color: Colors.white,
                        ),
                      ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    if (widget.isInline) {
      // While fullscreen owns the webview, keep the inline slot black.
      if (_webViewInFullscreenRoute) {
        return const ColoredBox(color: Colors.black, child: SizedBox.expand());
      }
      return _buildPlayerContent(
        isFullScreen: false,
        onToggle: _enterFullscreen,
      );
    }

    return Scaffold(
      backgroundColor: Colors.black,
      body: SafeArea(
        child: _buildPlayerContent(
          isFullScreen: true,
          onToggle: () => Navigator.of(context).maybePop(),
        ),
      ),
    );
  }
}
