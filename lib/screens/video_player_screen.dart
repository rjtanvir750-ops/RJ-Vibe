import 'dart:io';

import 'package:flutter/material.dart';
import 'package:video_player/video_player.dart';
import 'package:webview_flutter/webview_flutter.dart';

import '../data/seed_data.dart';
import '../models/app_models.dart';
import '../state/app_state.dart';
import '../utils/formatters.dart';
import '../widgets/download_sheet.dart';

class VideoPlayerScreen extends StatefulWidget {
  const VideoPlayerScreen({super.key});

  @override
  State<VideoPlayerScreen> createState() => _VideoPlayerScreenState();
}

class _VideoPlayerScreenState extends State<VideoPlayerScreen> {
  PlayerRouteArgs? _args;
  VideoPlayerController? _videoController;
  WebViewController? _webController;

  bool _initialized = false;
  bool _isWebMode = false;
  bool _audioOnly = false;
  String? _errorText;
  double _speed = 1.0;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_args != null) return;

    final routeArgs = ModalRoute.of(context)?.settings.arguments;
    if (routeArgs is PlayerRouteArgs) {
      _args = routeArgs;
    } else {
      final fallback = homeFeedItems.first;
      _args = PlayerRouteArgs(
        title: fallback.title,
        url: fallback.playableUrl,
        thumbnailAsset: fallback.thumbnailAsset,
        durationSec: fallback.durationSec,
      );
    }
    _setupPlayer();
  }

  Future<void> _setupPlayer() async {
    final args = _args!;
    final ytId = extractYouTubeId(args.url);

    if (!args.isLocalFile && ytId != null) {
      _isWebMode = true;
      _webController = WebViewController()
        ..setJavaScriptMode(JavaScriptMode.unrestricted)
        ..setBackgroundColor(Colors.black)
        ..loadRequest(Uri.parse('https://www.youtube.com/embed/$ytId?autoplay=1&playsinline=1'));
      if (mounted) setState(() => _initialized = true);
      return;
    }

    if (!args.isLocalFile && !isDirectMediaUrl(args.url)) {
      _isWebMode = true;
      _webController = WebViewController()
        ..setJavaScriptMode(JavaScriptMode.unrestricted)
        ..setBackgroundColor(Colors.black)
        ..loadRequest(Uri.parse(args.url));
      if (mounted) setState(() => _initialized = true);
      return;
    }

    try {
      if (args.isLocalFile) {
        final file = File(args.url);
        if (!await file.exists()) {
          throw Exception('File not found on device');
        }
        _videoController = VideoPlayerController.file(file);
      } else {
        _videoController = VideoPlayerController.networkUrl(Uri.parse(args.url));
      }

      await _videoController!.initialize();
      _videoController!.addListener(() {
        if (mounted) setState(() {});
      });
      await _videoController!.play();
      if (mounted) setState(() => _initialized = true);
    } catch (e) {
      if (mounted) {
        setState(() {
          _errorText = e.toString();
          _initialized = true;
        });
      }
    }
  }

  @override
  void dispose() {
    _videoController?.dispose();
    super.dispose();
  }

  void _seekRelative(int deltaSeconds) {
    final vc = _videoController;
    if (vc == null || !vc.value.isInitialized) return;
    final current = vc.value.position;
    final duration = vc.value.duration;
    var target = current + Duration(seconds: deltaSeconds);
    if (target < Duration.zero) target = Duration.zero;
    if (target > duration) target = duration;
    vc.seekTo(target);
  }

  void _cycleSpeed() {
    const speeds = [0.75, 1.0, 1.25, 1.5, 2.0];
    final nextIdx = (speeds.indexOf(_speed) + 1) % speeds.length;
    setState(() => _speed = speeds[nextIdx]);
    _videoController?.setPlaybackSpeed(_speed);
  }

  @override
  Widget build(BuildContext context) {
    final state = AppStateScope.of(context);
    final args = _args!;
    final saved = state.isSavedWatchLater(args.url);

    return Scaffold(
      appBar: AppBar(
        backgroundColor: Colors.black,
        title: const Text('RJ Vibe Player', style: TextStyle(fontWeight: FontWeight.bold)),
        actions: [
          if (!_isWebMode && _videoController != null)
            TextButton(
              onPressed: _cycleSpeed,
              child: Text(
                '${_speed}x',
                style: const TextStyle(color: Color(0xFFEF4444), fontWeight: FontWeight.bold),
              ),
            ),
        ],
      ),
      body: ListView(
        children: [
          _buildViewport(state),
          if (!_isWebMode && _videoController != null && _videoController!.value.isInitialized)
            _buildNativeControls(state),
          Padding(
            padding: const EdgeInsets.all(16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(args.title, style: const TextStyle(fontSize: 18, fontWeight: FontWeight.bold)),
                const SizedBox(height: 6),
                Text(
                  args.isLocalFile
                      ? state.tr('Offline Local Media', 'অফলাইন লোকাল মিডিয়া')
                      : args.url,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(color: Colors.grey, fontSize: 12),
                ),
              ],
            ),
          ),
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceAround,
            children: [
              _actionBtn(
                saved ? Icons.bookmark : Icons.bookmark_add_outlined,
                saved ? state.tr('Saved', 'সেভড') : state.tr('Save', 'সেভ'),
                () {
                  state.toggleWatchLater(
                    title: args.title,
                    url: args.url,
                    thumbnailAsset: args.thumbnailAsset,
                    durationSec: args.durationSec,
                  );
                },
                isPrimary: saved,
              ),
              _actionBtn(
                Icons.public,
                state.tr('Browser', 'ব্রাউজার'),
                () {
                  Navigator.pop(context);
                  state.openInAppBrowser(args.url);
                },
              ),
              _actionBtn(
                _audioOnly ? Icons.videocam : Icons.headphones,
                _audioOnly ? state.tr('Video', 'ভিডিও') : state.tr('Audio', 'অডিও'),
                () => setState(() => _audioOnly = !_audioOnly),
                isPrimary: _audioOnly,
              ),
              if (!args.isLocalFile)
                _actionBtn(
                  Icons.download,
                  state.tr('Download', 'ডাউনলোড'),
                  () => showDownloadOptionsSheet(
                    context,
                    title: args.title,
                    url: args.url,
                    thumbnailAsset: args.thumbnailAsset,
                    durationSec: args.durationSec,
                  ),
                  isPrimary: true,
                ),
            ],
          ),
          const SizedBox(height: 20),
        ],
      ),
    );
  }

  Widget _buildViewport(AppState state) {
    if (_audioOnly) {
      return Container(
        height: 220,
        color: const Color(0xFF1A1A22),
        child: Center(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              const CircleAvatar(
                radius: 38,
                backgroundColor: Color(0xFFEF4444),
                child: Icon(Icons.headphones, color: Colors.white, size: 36),
              ),
              const SizedBox(height: 12),
              Text(
                state.tr('Audio Mode Active', 'অডিও মোড চালু আছে'),
                style: const TextStyle(fontWeight: FontWeight.bold),
              ),
            ],
          ),
        ),
      );
    }

    if (!_initialized) {
      return Container(
        height: 230,
        color: Colors.black,
        child: const Center(child: CircularProgressIndicator(color: Color(0xFFEF4444))),
      );
    }

    if (_errorText != null) {
      return Container(
        height: 230,
        color: Colors.black,
        padding: const EdgeInsets.all(16),
        child: Center(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              const Icon(Icons.error_outline, color: Color(0xFFEF4444), size: 40),
              const SizedBox(height: 8),
              Text(
                'Playback error: $_errorText',
                textAlign: TextAlign.center,
                style: const TextStyle(color: Colors.white70, fontSize: 12),
              ),
            ],
          ),
        ),
      );
    }

    if (_isWebMode && _webController != null) {
      return SizedBox(
        height: 240,
        child: WebViewWidget(controller: _webController!),
      );
    }

    final vc = _videoController!;
    return GestureDetector(
      onDoubleTapDown: (details) {
        if (!state.doubleTapSkip) return;
        final width = MediaQuery.of(context).size.width;
        if (details.localPosition.dx < width / 2) {
          _seekRelative(-state.skipIntervalSec);
          showAppSnackBar(context, '-${state.skipIntervalSec}s');
        } else {
          _seekRelative(state.skipIntervalSec);
          showAppSnackBar(context, '+${state.skipIntervalSec}s');
        }
      },
      onTap: () {
        vc.value.isPlaying ? vc.pause() : vc.play();
      },
      child: Container(
        height: 240,
        color: Colors.black,
        child: Stack(
          alignment: Alignment.center,
          children: [
            Center(
              child: AspectRatio(
                aspectRatio: vc.value.aspectRatio > 0 ? vc.value.aspectRatio : 16 / 9,
                child: VideoPlayer(vc),
              ),
            ),
            if (!vc.value.isPlaying)
              const CircleAvatar(
                radius: 28,
                backgroundColor: Color(0xCCEF4444),
                child: Icon(Icons.play_arrow_rounded, size: 38, color: Colors.white),
              ),
          ],
        ),
      ),
    );
  }

  Widget _buildNativeControls(AppState state) {
    final vc = _videoController!;
    final pos = vc.value.position;
    final dur = vc.value.duration;
    final maxMs = dur.inMilliseconds > 0 ? dur.inMilliseconds.toDouble() : 1.0;
    final curMs = pos.inMilliseconds.clamp(0, dur.inMilliseconds).toDouble();

    return Container(
      color: const Color(0xFF1A1A20),
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
      child: Column(
        children: [
          Slider(
            value: curMs,
            max: maxMs,
            activeColor: const Color(0xFFEF4444),
            inactiveColor: Colors.white24,
            onChanged: (val) => vc.seekTo(Duration(milliseconds: val.round())),
          ),
          Row(
            children: [
              Text(formatDuration(pos.inSeconds), style: const TextStyle(fontSize: 12, color: Colors.white70)),
              const Spacer(),
              IconButton(
                icon: const Icon(Icons.replay_10, color: Colors.white),
                onPressed: () => _seekRelative(-state.skipIntervalSec),
              ),
              IconButton(
                icon: Icon(
                  vc.value.isPlaying ? Icons.pause_circle_filled : Icons.play_circle_filled,
                  color: const Color(0xFFEF4444),
                  size: 34,
                ),
                onPressed: () => vc.value.isPlaying ? vc.pause() : vc.play(),
              ),
              IconButton(
                icon: const Icon(Icons.forward_10, color: Colors.white),
                onPressed: () => _seekRelative(state.skipIntervalSec),
              ),
              const Spacer(),
              Text(formatDuration(dur.inSeconds), style: const TextStyle(fontSize: 12, color: Colors.white70)),
            ],
          ),
        ],
      ),
    );
  }

  Widget _actionBtn(IconData icon, String label, VoidCallback onTap, {bool isPrimary = false}) {
    return GestureDetector(
      onTap: onTap,
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
        child: Column(
          children: [
            Icon(icon, color: isPrimary ? const Color(0xFFEF4444) : Colors.white),
            const SizedBox(height: 4),
            Text(label, style: TextStyle(fontSize: 12, color: isPrimary ? const Color(0xFFEF4444) : Colors.grey)),
          ],
        ),
      ),
    );
  }
}
