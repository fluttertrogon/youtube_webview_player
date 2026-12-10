import 'dart:async';

import 'package:webview_flutter/webview_flutter.dart';

import 'youtube_utils.dart';

/// Warms up YouTube loading so the first player opens faster.
///
/// Loads one embed page (autoplay off, so no video data is streamed) in a
/// hidden webview, then throws it away. Afterwards:
/// * DNS and TLS connections to YouTube's hosts are already open;
/// * YouTube's player JavaScript (1–2 MB) is in the shared webview cache.
///
/// Runs once per app session; extra calls are free no-ops.
class YoutubePrewarmer {
  YoutubePrewarmer._();

  /// YouTube's own IFrame API sample video. Any public video works: only
  /// the embed page and player script are fetched.
  static const String defaultVideoId = 'M7lc1UVf-VE';

  static Future<void>? _running;
  static bool _done = false;

  /// Whether a warm-up already completed in this session.
  static bool get isWarm => _done;

  static Future<void> prewarm({
    required String referer,
    String videoId = defaultVideoId,
    Duration timeout = const Duration(seconds: 15),
  }) {
    if (_done) return Future<void>.value();
    return _running ??= _run(referer, videoId, timeout).whenComplete(() {
      _running = null;
    });
  }

  static Future<void> _run(
    String referer,
    String videoId,
    Duration timeout,
  ) async {
    final pageLoaded = Completer<void>();
    final controller = WebViewController()
      ..setJavaScriptMode(JavaScriptMode.unrestricted)
      ..setNavigationDelegate(
        NavigationDelegate(
          onPageFinished: (_) {
            if (!pageLoaded.isCompleted) pageLoaded.complete();
          },
        ),
      );

    try {
      await controller.loadRequest(
        Uri.parse(YoutubeUtils.buildEmbedUrl(videoId, autoPlay: false)),
        headers: YoutubeUtils.embedHeaders(referer),
      );
      await pageLoaded.future.timeout(timeout);
      _done = true;
    } catch (_) {
      // Offline or slow: nothing is lost, the real player loads as usual.
    } finally {
      // Stop any remaining work and free the page.
      try {
        await controller.loadHtmlString('<html></html>');
      } catch (_) {}
    }
  }
}
