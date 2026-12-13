import 'dart:io';

import 'package:flutter/material.dart';
import 'package:video_player/video_player.dart';

import '../models/app_models.dart';
import '../state/app_state.dart';

/// In-app mini player (PiP-style overlay): keeps a native video playing in a
/// small floating window over every tab after the full player is closed.
/// Tap the expand icon to go back to the full player, X to stop.
class MiniPlayer extends StatefulWidget {
  const MiniPlayer({
    super.key,
    required this.title,
    required this.url,
    required this.isLocalFile,
    required this.positionMs,
  });

  final String title;
  final String url;
  final bool isLocalFile;
  final int positionMs;

  @override
  State<MiniPlayer> createState() => _MiniPlayerState();
}

class _MiniPlayerState extends State<MiniPlayer> {
  VideoPlayerController? _controller;
  bool _failed = false;

  @override
  void initState() {
    super.initState();
    _start();
  }

  Future<void> _start() async {
    final controller = widget.isLocalFile
        ? VideoPlayerController.file(
            File(widget.url),
            videoPlayerOptions: VideoPlayerOptions(mixWithOthers: true),
          )
        : VideoPlayerController.networkUrl(
            Uri.parse(widget.url),
            httpHeaders: const {
              'User-Agent': 'Mozilla/5.0 (Linux; Android 13; Pixel 7) AppleWebKit/537.36 (KHTML, like Gecko) Chrome/126.0.0.0 Mobile Safari/537.36',
            },
            videoPlayerOptions: VideoPlayerOptions(mixWithOthers: true),
          );
    try {
      await controller.initialize();
      if (widget.positionMs > 0 &&
          widget.positionMs < controller.value.duration.inMilliseconds) {
        await controller.seekTo(Duration(milliseconds: widget.positionMs));
      }
      await controller.play();
      if (!mounted) {
        controller.dispose();
        return;
      }
      controller.addListener(_onTick);
      setState(() => _controller = controller);
    } catch (_) {
      controller.dispose();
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

  void _expand(BuildContext context) {
    final state = AppStateScope.of(context);
    final url = widget.url;
    final title = widget.title;
    final isLocal = widget.isLocalFile;
    state.clearMiniPlayer();
    Navigator.pushNamed(
      context,
      '/player',
      arguments: PlayerRouteArgs(title: title, url: url, isLocalFile: isLocal),
    );
  }

  @override
  Widget build(BuildContext context) {
    final state = AppStateScope.of(context);
    final c = _controller;
    final playing = c != null && c.value.isInitialized && c.value.isPlaying;

    return Material(
      elevation: 10,
      borderRadius: BorderRadius.circular(14),
      clipBehavior: Clip.antiAlias,
      color: const Color(0xFF1F1F24),
      child: SizedBox(
        width: 196,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            GestureDetector(
              onTap: () {
                if (c == null || !c.value.isInitialized) return;
                if (c.value.isPlaying) {
                  c.pause();
                } else {
                  c.play();
                }
              },
              child: Stack(
                children: [
                  AspectRatio(
                    aspectRatio: 16 / 9,
                    child: _failed
                        ? Container(
                            color: Colors.black,
                            child: const Center(
                              child: Icon(
                                Icons.error_outline,
                                color: Colors.white38,
                              ),
                            ),
                          )
                        : (c != null && c.value.isInitialized)
                        ? VideoPlayer(c)
                        : Container(
                            color: Colors.black,
                            child: const Center(
                              child: CircularProgressIndicator(
                                color: Color(0xFFEF4444),
                                strokeWidth: 2,
                              ),
                            ),
                          ),
                  ),
                  if (c != null && c.value.isInitialized)
                    Positioned.fill(
                      child: Center(
                        child: Icon(
                          playing
                              ? Icons.pause_circle_filled
                              : Icons.play_circle_fill,
                          color: Colors.white70,
                          size: 36,
                        ),
                      ),
                    ),
                  Positioned(
                    top: 2,
                    right: 2,
                    child: IconButton(
                      tooltip: state.tr(
                        'Close mini player',
                        'মিনি প্লেয়ার বন্ধ করুন',
                      ),
                      icon: const Icon(
                        Icons.close,
                        size: 16,
                        color: Colors.white,
                      ),
                      style: IconButton.styleFrom(
                        backgroundColor: Colors.black54,
                        padding: EdgeInsets.zero,
                        minimumSize: const Size(28, 28),
                      ),
                      onPressed: state.clearMiniPlayer,
                    ),
                  ),
                ],
              ),
            ),
            Container(
              color: const Color(0xFF1F1F24),
              padding: const EdgeInsets.fromLTRB(10, 6, 4, 6),
              child: Row(
                children: [
                  Expanded(
                    child: Text(
                      widget.title,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                        fontSize: 11,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ),
                  IconButton(
                    tooltip: state.tr(
                      'Open full player',
                      'বড় প্লেয়ারে খুলুন',
                    ),
                    icon: const Icon(
                      Icons.open_in_full,
                      size: 16,
                      color: Color(0xFFEF4444),
                    ),
                    padding: EdgeInsets.zero,
                    constraints: const BoxConstraints(
                      minWidth: 32,
                      minHeight: 32,
                    ),
                    onPressed: () => _expand(context),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}
