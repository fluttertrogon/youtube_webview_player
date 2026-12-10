import 'package:flutter/material.dart';
import 'package:youtube_webview_player/youtube_webview_player.dart';

void main() => runApp(const MaterialApp(home: DemoPage()));

class DemoPage extends StatefulWidget {
  const DemoPage({super.key});

  @override
  State<DemoPage> createState() => _DemoPageState();
}

class _DemoPageState extends State<DemoPage> {
  final _controller = YoutubePlayerController();

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('YouTube webview player')),
      body: Column(
        children: [
          AspectRatio(
            aspectRatio: 16 / 9,
            child: YoutubeWebviewPlayer(
              video: 'https://youtu.be/aqz-KE-bpKQ', // or just 'aqz-KE-bpKQ'
              isInline: true,
              referer: 'https://com.example.youtube_demo',
              controller: _controller,
              onPause: (pos, dur) => debugPrint('paused at $pos / $dur'),
              onEnded: (pos, dur) => debugPrint('ended'),
            ),
          ),
          ListenableBuilder(
            listenable: _controller,
            builder: (_, _) => Text(
              '${_controller.position.toStringAsFixed(0)}s / '
              '${_controller.duration.toStringAsFixed(0)}s',
            ),
          ),
          Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              IconButton(onPressed: _controller.play, icon: const Icon(Icons.play_arrow)),
              IconButton(onPressed: _controller.pause, icon: const Icon(Icons.pause)),
              IconButton(
                onPressed: () => _controller.seekTo(_controller.position + 10),
                icon: const Icon(Icons.forward_10),
              ),
            ],
          ),
        ],
      ),
    );
  }
}
