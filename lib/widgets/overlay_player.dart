import 'dart:convert';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:android_intent_plus/android_intent.dart';
import 'package:android_intent_plus/flag.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:system_alert_window/system_alert_window.dart';
import 'package:video_player/video_player.dart';

/// Floating overlay player UI. Runs in the separate overlay Flutter
/// engine (entry point: overlayMain in main.dart). The video is passed
/// through SharedPreferences ('rjvibe_overlay' JSON) by the main app.
class OverlayPlayerScreen extends StatefulWidget {
  const OverlayPlayerScreen({super.key});

  @override
  State<OverlayPlayerScreen> createState() => _OverlayPlayerScreenState();
}

class _OverlayPlayerScreenState extends State<OverlayPlayerScreen> {
  VideoPlayerController? _controller;
  String _title = '';
  String _url = '';
  bool _isLocal = false;
  bool _failed = false;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final raw = prefs.getString('rjvibe_overlay');
      if (raw == null || raw.isEmpty) {
        if (mounted) setState(() => _failed = true);
        return;
      }
      final data = jsonDecode(raw) as Map<String, dynamic>;
      final url = data['url']?.toString() ?? '';
      final isLocal = data['isLocal'] == true;
      final posMs = (data['pos'] as num?)?.toInt() ?? 0;
      if (url.isEmpty) {
        if (mounted) setState(() => _failed = true);
        return;
      }
      _title = data['title']?.toString() ?? '';
      _url = url;
      _isLocal = isLocal;

      final controller = isLocal
          ? VideoPlayerController.file(File(url))
          : VideoPlayerController.networkUrl(
              Uri.parse(url),
              httpHeaders: const {
                'User-Agent': 'Mozilla/5.0 (Linux; Android 13; Pixel 7) AppleWebKit/537.36 (KHTML, like Gecko) Chrome/126.0.0.0 Mobile Safari/537.36',
                'Referer': 'https://www.youtube.com/',
              },
            );
      await controller.initialize();
      if (posMs > 0 && posMs < controller.value.duration.inMilliseconds) {
        await controller.seekTo(Duration(milliseconds: posMs));
      }
      await controller.play();
      if (!mounted) {
        controller.dispose();
        return;
      }
      controller.addListener(_onTick);
      setState(() => _controller = controller);
    } catch (_) {
      if (mounted) setState(() => _failed = true);
    }
  }

  void _onTick() {
    if (mounted) setState(() {});
  }

  @override
  void dispose() {
    _controller?.removeListener(_onTick);
    _controller?.dispose();
    super.dispose();
  }

  Future<void> _expand() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setString(
        'rjvibe_overlay_expand',
        jsonEncode({
          'url': _url,
          'title': _title,
          'isLocal': _isLocal,
          'pos': _controller?.value.position.inMilliseconds ?? 0,
        }),
      );
    } catch (_) {}
    await _close();
    try {
      await AndroidIntent(
        action: 'android.intent.action.MAIN',
        package: 'com.rjvibe.app',
        componentName: 'com.rjvibe.app/com.rjvibe.app.MainActivity',
        flags: [Flag.FLAG_ACTIVITY_NEW_TASK, Flag.FLAG_ACTIVITY_SINGLE_TOP],
      ).launch();
    } catch (_) {}
  }

  Future<void> _close() async {
    try {
      await SystemAlertWindow.closeSystemWindow(
        prefMode: SystemWindowPrefMode.OVERLAY,
      );
    } catch (_) {}
  }

  @override
  Widget build(BuildContext context) {
    final c = _controller;
    final playing = c != null && c.value.isInitialized && c.value.isPlaying;
    return Material(
      color: Colors.black,
      child: GestureDetector(
        onTap: () {
          if (c == null || !c.value.isInitialized) return;
          if (c.value.isPlaying) {
            c.pause();
          } else {
            c.play();
          }
        },
        child: Stack(
          fit: StackFit.expand,
          children: [
            if (_failed)
              const Center(
                child: Icon(
                  Icons.error_outline,
                  color: Colors.white38,
                  size: 36,
                ),
              )
            else if (c != null && c.value.isInitialized)
              FittedBox(
                fit: BoxFit.cover,
                child: SizedBox(
                  width: c.value.size.width,
                  height: c.value.size.height,
                  child: VideoPlayer(c),
                ),
              )
            else
              const Center(
                child: CircularProgressIndicator(
                  color: Color(0xFFEF4444),
                  strokeWidth: 2,
                ),
              ),
            if (!playing && c != null && c.value.isInitialized)
              const Center(
                child: Icon(
                  Icons.play_circle_fill,
                  color: Colors.white70,
                  size: 44,
                ),
              ),
            Positioned(
              top: 4,
              left: 4,
              child: IconButton(
                icon: const Icon(
                  Icons.open_in_full,
                  color: Colors.white,
                  size: 18,
                ),
                style: IconButton.styleFrom(
                  backgroundColor: Colors.black54,
                  padding: EdgeInsets.zero,
                  minimumSize: const Size(30, 30),
                ),
                onPressed: _expand,
              ),
            ),
            Positioned(
              top: 4,
              right: 4,
              child: IconButton(
                icon: const Icon(Icons.close, color: Colors.white, size: 18),
                style: IconButton.styleFrom(
                  backgroundColor: Colors.black54,
                  padding: EdgeInsets.zero,
                  minimumSize: const Size(30, 30),
                ),
                onPressed: _close,
              ),
            ),
            if (_title.isNotEmpty)
              Positioned(
                left: 8,
                right: 40,
                bottom: 6,
                child: Text(
                  _title,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                    color: Colors.white,
                    fontSize: 11,
                    fontWeight: FontWeight.w600,
                    shadows: [Shadow(color: Colors.black, blurRadius: 6)],
                  ),
                ),
              ),
          ],
        ),
      ),
    );
  }
}
