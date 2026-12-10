import 'dart:async';

/// Where the player remembers each video's resume position.
///
/// The player reads the saved position when it opens (unless an explicit
/// `startTime` is given), saves every [saveEverySeconds] seconds of playback,
/// on pause, and when it closes. Keys are `'$keyPrefix<videoId>'`.
///
/// Plug in any storage:
/// ```dart
/// YoutubePositionStore(
///   read: (key) => prefs.getInt(key),
///   write: (key, seconds) => prefs.setInt(key, seconds),
/// )
/// ```
class YoutubePositionStore {
  const YoutubePositionStore({
    required this.read,
    required this.write,
    this.keyPrefix = 'video_progress_',
    this.saveEverySeconds = 5,
  });

  /// In-memory store: positions survive for the app session only.
  factory YoutubePositionStore.memory({
    String keyPrefix = 'video_progress_',
    int saveEverySeconds = 5,
  }) {
    return YoutubePositionStore(
      read: (key) => _memory[key],
      write: (key, seconds) => _memory[key] = seconds,
      keyPrefix: keyPrefix,
      saveEverySeconds: saveEverySeconds,
    );
  }

  static final Map<String, int> _memory = <String, int>{};

  /// Returns the saved position in whole seconds, or null.
  final FutureOr<int?> Function(String key) read;

  /// Saves the position in whole seconds.
  final FutureOr<void> Function(String key, int seconds) write;

  final String keyPrefix;
  final int saveEverySeconds;

  String keyFor(String videoId) => '$keyPrefix$videoId';
}
