import 'package:flutter/foundation.dart';
import 'package:webview_flutter/webview_flutter.dart';

/// Optional controller for driving a [YoutubeWebviewPlayer] from outside.
///
/// Create one, pass it to the player, and call [play], [pause] or [seekTo]
/// once the player is on screen. [position] and [duration] (in seconds)
/// update while the video plays.
class YoutubePlayerController extends ChangeNotifier {
  WebViewController? _webViewController;

  double _position = 0;
  double _duration = 0;
  bool _isPlaying = false;

  /// Current playback position in seconds.
  double get position => _position;

  /// Video length in seconds (0 until known).
  double get duration => _duration;

  /// Whether the video is currently playing.
  bool get isPlaying => _isPlaying;

  /// Whether a player is attached to this controller.
  bool get isAttached => _webViewController != null;

  Future<void> play() => _run("var v = document.querySelector('video'); if(v) v.play();");

  Future<void> pause() => _run("var v = document.querySelector('video'); if(v) v.pause();");

  Future<void> seekTo(double seconds) =>
      _run("var v = document.querySelector('video'); if(v) v.currentTime = $seconds;");

  Future<void> _run(String js) async {
    final controller = _webViewController;
    if (controller == null) return;
    try {
      await controller.runJavaScript(js);
    } catch (_) {}
  }

  // ---- Internal API used by the player widget ----

  /// Used by the player widget; not for app code.
  void attach(WebViewController controller) => _webViewController = controller;

  /// Used by the player widget; not for app code.
  void detach(WebViewController controller) {
    if (identical(_webViewController, controller)) _webViewController = null;
  }

  /// Used by the player widget; not for app code.
  void update({double? position, double? duration, bool? isPlaying}) {
    if (position != null) _position = position;
    if (duration != null && duration > 0) _duration = duration;
    if (isPlaying != null) _isPlaying = isPlaying;
    notifyListeners();
  }
}
