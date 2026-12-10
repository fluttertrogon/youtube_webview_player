/// A reusable YouTube player built on webview_flutter.
///
/// ```dart
/// import 'package:youtube_webview_player/youtube_webview_player.dart';
///
/// YoutubeWebviewPlayer(
///   video: url,                          // URL or bare id
///   isInline: true,
///   onProgress: (position, duration) {},
///   onEnded: (position, duration) {},
/// )
/// ```
library;

export 'src/youtube_player.dart';
export 'src/youtube_player_controller.dart';
export 'src/youtube_position_store.dart';
export 'src/youtube_prewarm.dart';
export 'src/youtube_utils.dart';
