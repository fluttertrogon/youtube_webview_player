import 'package:flutter_test/flutter_test.dart';
import 'package:youtube_webview_player/youtube_webview_player.dart';

void main() {
  test('resolveVideoId accepts URLs and bare ids', () {
    const id = 'aqz-KE-bpKQ';
    expect(YoutubeUtils.resolveVideoId(id), id);
    expect(YoutubeUtils.resolveVideoId(' $id '), id);
    expect(YoutubeUtils.resolveVideoId('https://www.youtube.com/watch?v=$id&t=5'), id);
    expect(YoutubeUtils.resolveVideoId('https://youtu.be/$id'), id);
    expect(YoutubeUtils.resolveVideoId('https://www.youtube.com/embed/$id'), id);
    expect(YoutubeUtils.resolveVideoId('https://youtube.com/shorts/$id'), id);
    expect(YoutubeUtils.resolveVideoId(''), isNull);
    expect(YoutubeUtils.resolveVideoId('https://example.com/video'), isNull);
  });
}
