/// Helpers for YouTube ids and embed URLs.
class YoutubeUtils {
  YoutubeUtils._();

  static final RegExp _idRegex = RegExp(
    r'(?:youtube\.com\/(?:[^\/\n\s]+\/\S+\/|(?:v|e(?:mbed)?|shorts)\/|\S*?[?&]v=)|youtu\.be\/)([a-zA-Z0-9_-]{11})',
  );

  static final RegExp _bareIdRegex = RegExp(r'^[a-zA-Z0-9_-]{11}$');

  /// Extracts the 11-character video id from any common YouTube URL
  /// (watch, youtu.be, embed, shorts, v/). Returns null when none is found.
  static String? extractVideoId(String url) {
    return _idRegex.firstMatch(url)?.group(1);
  }

  /// Whether [value] is already a bare 11-character video id.
  static bool isVideoId(String value) => _bareIdRegex.hasMatch(value.trim());

  /// Accepts either a YouTube URL or a bare video id and returns the id.
  /// A bare id is returned as-is; a URL has its id extracted. Returns null
  /// when [urlOrId] is neither.
  static String? resolveVideoId(String urlOrId) {
    final value = urlOrId.trim();
    if (value.isEmpty) return null;
    if (isVideoId(value)) return value;
    return extractVideoId(value);
  }

  /// Thumbnail shown while the player loads. `hqdefault` exists for every
  /// public video.
  static String thumbnailUrl(String videoId) =>
      'https://i.ytimg.com/vi/$videoId/hqdefault.jpg';

  /// Headers sent with every embed request. YouTube answers embeds without
  /// a referer with "error 153".
  static Map<String, String> embedHeaders(String referer) => {
    'Referer': referer,
    'Referrer-Policy': 'strict-origin-when-cross-origin',
  };

  /// Builds the privacy-enhanced embed URL used by the player.
  static String buildEmbedUrl(
    String videoId, {
    double startTime = 0,
    bool autoPlay = true,
  }) {
    String url =
        'https://www.youtube-nocookie.com/embed/'
        '$videoId?autoplay=${autoPlay ? 1 : 0}&playsinline=1&controls=1&rel=0&modestbranding=1&iv_load_policy=3&fs=0&disablekb=1&enablejsapi=1&origin=https://www.youtube.com';

    if (startTime > 0) {
      url += '&start=${startTime.toInt()}';
    }
    return url;
  }
}
