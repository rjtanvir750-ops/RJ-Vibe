import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:system_alert_window/system_alert_window.dart';
import 'package:url_launcher/url_launcher.dart';
import 'package:video_player/video_player.dart';
import 'package:wakelock_plus/wakelock_plus.dart';
import 'package:webview_flutter/webview_flutter.dart';
import 'package:webview_flutter_android/webview_flutter_android.dart';

import '../data/seed_data.dart';
import '../models/app_models.dart';
import '../services/youtube_service.dart';
import '../state/app_state.dart';
import '../utils/formatters.dart';
import '../widgets/download_sheet.dart';

const String _desktopUA =
    'Mozilla/5.0 (Linux; Android 13; Pixel 7) AppleWebKit/537.36 (KHTML, like Gecko) Chrome/126.0.0.0 Mobile Safari/537.36';

class _Cue {
  final int startMs;
  final int endMs;
  final String text;
  const _Cue(this.startMs, this.endMs, this.text);
}

class VideoPlayerScreen extends StatefulWidget {
  const VideoPlayerScreen({super.key});

  @override
  State<VideoPlayerScreen> createState() => _VideoPlayerScreenState();
}

class _VideoPlayerScreenState extends State<VideoPlayerScreen> {
  PlayerRouteArgs? _args;
  AppState? _state;
  VideoPlayerController? _videoController;
  WebViewController? _webController;

  bool _initialized = false;
  bool _isWebMode = false;
  bool _audioOnly = false;
  bool _holdingForSpeed = false;
  bool _webLoading = true;
  bool _embedBlocked = false;
  bool _nativeFallbackLoading = false;
  String? _errorText;
  String? _webError;
  double _speed = 1.0;
  Timer? _sleepTimer;
  int _sleepMinutesLeft = 0;
  String? _playUrl;
  bool _isYouTubeNative = false;
  bool _showCaptions = false;
  List<_Cue> _cues = const [];
  String _cueText = '';
  int _lastSavedMs = 0;

  // Page details (views, likes, channel, comments, up next).
  RemoteVideoInfo? _info;
  List<YoutubeSearchResult> _related = const [];
  List<RemoteComment> _comments = const [];
  bool _commentsLoading = false;
  bool _commentsLoaded = false;
  bool _liked = false;
  bool _disliked = false;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _state = AppStateScope.of(context);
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

  /// Details are loaded a moment after the player starts so the extra
  /// request never competes with video startup.
  void _scheduleDetails(AppState state) {
    Future.delayed(const Duration(milliseconds: 1200), () {
      if (mounted && _info == null) unawaited(_loadDetails(state));
    });
  }

  Future<void> _setupPlayer() async {
    final args = _args!;
    final state = _state ?? AppStateScope.of(context);
    _embedBlocked = false;
    _nativeFallbackLoading = false;
    final ytId = extractYouTubeId(args.url);

    state.recordWatch(
      title: args.title,
      url: args.url,
      thumbnailAsset: args.thumbnailAsset,
      durationSec: args.durationSec,
      isLocalFile: args.isLocalFile,
    );

    String? resolvedUrl;
    if (!args.isLocalFile && ytId != null) {
      _speed = state.defaultSpeed;
      // Professional playback: native player with the real HLS stream —
      // no YouTube chrome, no "Open App" button, no embed errors (152).
      resolvedUrl = await state.resolveYoutubePlayback(args.url);
      if (resolvedUrl != null) {
        _isYouTubeNative = true;
        if (state.autoCaptions) {
          _showCaptions = true;
          unawaited(_loadCaptions(state));
        }
      }
      if (resolvedUrl == null) {
        _isWebMode = true;
        _webController = _buildWebController(_youTubeEmbedUrl(ytId, state));
        if (mounted) setState(() => _initialized = true);
        _scheduleDetails(state);
        return;
      }
    }

    if (!args.isLocalFile &&
        !isDirectMediaUrl(args.url) &&
        !args.url.startsWith('/')) {
      _isWebMode = true;
      _speed = state.defaultSpeed;
      _webController = _buildWebController(args.url);
      if (mounted) setState(() => _initialized = true);
      return;
    }

    try {
      if (args.isLocalFile) {
        final file = File(args.url);
        if (!await file.exists()) {
          throw Exception('File not found on device');
        }
        _playUrl = args.url;
        _videoController = VideoPlayerController.file(
          file,
          videoPlayerOptions: VideoPlayerOptions(
            mixWithOthers: state.backgroundPlay,
            allowBackgroundPlayback: state.backgroundPlay,
          ),
        );
      } else {
        _playUrl = resolvedUrl ?? args.url;
        _videoController = VideoPlayerController.networkUrl(
          Uri.parse(resolvedUrl ?? args.url),
          httpHeaders: {
            'User-Agent': _desktopUA,
            'Referer': _refererFor(args.url),
          },
          videoPlayerOptions: VideoPlayerOptions(
            mixWithOthers: state.backgroundPlay,
            allowBackgroundPlayback: state.backgroundPlay,
          ),
        );
      }

      await _videoController!.initialize();
      _videoController!.setLooping(state.loopPlayback);
      await _videoController!.setPlaybackSpeed(_speed);

      final resumeAt = state.autoResume
          ? state.playbackPositionFor(args.url)
          : null;
      if (resumeAt != null &&
          resumeAt < _videoController!.value.duration.inMilliseconds) {
        await _videoController!.seekTo(Duration(milliseconds: resumeAt));
        _lastSavedMs = resumeAt;
      }

      _videoController!.addListener(_onVideoTick);
      await _videoController!.play();

      if (state.keepScreenOn) {
        try {
          await WakelockPlus.enable();
        } catch (_) {}
      }

      if (mounted) setState(() => _initialized = true);
      if (ytId != null) _scheduleDetails(state);
    } catch (e) {
      if (mounted) {
        setState(() {
          _errorText = e.toString().replaceFirst('Exception: ', '');
          _initialized = true;
        });
      }
    }
  }

  String _refererFor(String url) {
    final host = Uri.tryParse(url)?.host ?? '';
    if (host.contains('youtube') || host.contains('googlevideo'))
      return 'https://www.youtube.com/';
    return 'https://$host/';
  }

  String _youTubeEmbedUrl(String id, AppState state) {
    final cc = state.autoCaptions ? '1' : '0';
    final lang = state.captionLang.isEmpty
        ? ''
        : '&cc_lang_pref=${state.captionLang}';
    return 'https://www.youtube-nocookie.com/embed/$id'
        '?autoplay=1&playsinline=1&rel=0&fs=1&modestbranding=1'
        '&hl=en&gl=${state.regionCode}&cc_load_policy=$cc$lang';
  }

  WebViewController _buildWebController(String url) {
    final controller = WebViewController();
    controller
      ..setJavaScriptMode(JavaScriptMode.unrestricted)
      ..setBackgroundColor(Colors.black)
      ..setNavigationDelegate(
        NavigationDelegate(
          onPageFinished: (_) {
            if (mounted) setState(() => _webLoading = false);
            if (url.contains('/embed/')) {
              unawaited(_watchEmbedForErrors(controller));
            }
          },
          onWebResourceError: (error) {
            if (!mounted) return;
            if (error.isForMainFrame ?? true) {
              setState(() {
                _webLoading = false;
                _webError = error.description;
              });
            }
          },
        ),
      );

    final platform = controller.platform;
    if (platform is AndroidWebViewController) {
      platform.setMediaPlaybackRequiresUserGesture(false);
      platform.setUserAgent(_desktopUA);
    }

    controller.loadRequest(
      Uri.parse(url),
      headers: const {'Referer': 'https://www.youtube.com/'},
    );
    return controller;
  }

  /// The embed player shows "Video unavailable" (error 152) when the owner
  /// disabled embedding. The embed is a top-level page, so its text can be
  /// read: watch for the error and offer a native fallback instead of a
  /// dead-end YouTube screen.
  Future<void> _watchEmbedForErrors(WebViewController controller) async {
    for (var attempt = 0; attempt < 10; attempt++) {
      await Future.delayed(const Duration(milliseconds: 1200));
      if (!mounted || !_isWebMode || _embedBlocked) return;
      try {
        final raw = await controller.runJavaScriptReturningResult(
          "document.body ? document.body.innerText : ''",
        );
        final text = raw.toString().toLowerCase();
        final blocked =
            text.contains('video unavailable') ||
            text.contains('this video is unavailable') ||
            text.contains('playback on other websites has been disabled') ||
            text.contains('sign in to confirm');
        if (blocked && mounted && _isWebMode) {
          setState(() {
            _embedBlocked = true;
            _webLoading = false;
          });
          return;
        }
      } catch (_) {
        return;
      }
    }
  }

  /// Resolves the video through the bundled yt-dlp engine and switches the
  /// page from the blocked embed to the native player.
  Future<void> _tryNativeFallback(AppState state) async {
    if (_nativeFallbackLoading) return;
    setState(() => _nativeFallbackLoading = true);
    String? streamUrl;
    try {
      streamUrl = await state.resolveYoutubeViaYtdlp(_args!.url);
    } catch (_) {
      streamUrl = null;
    }
    if (!mounted) return;
    if (streamUrl == null || streamUrl.isEmpty) {
      setState(() => _nativeFallbackLoading = false);
      showAppSnackBar(
        context,
        state.tr(
          'Could not play it in the app. Open it on YouTube instead.',
          'অ্যাপে চালানো যায়নি। ইউটিউবে খুলে দেখুন।',
        ),
      );
      return;
    }
    final controller = VideoPlayerController.networkUrl(
      Uri.parse(streamUrl),
      httpHeaders: {
        'User-Agent': _desktopUA,
        'Referer': 'https://www.youtube.com/',
      },
      videoPlayerOptions: VideoPlayerOptions(
        mixWithOthers: state.backgroundPlay,
        allowBackgroundPlayback: state.backgroundPlay,
      ),
    );
    try {
      await controller.initialize();
      controller.setLooping(state.loopPlayback);
      await controller.setPlaybackSpeed(_speed);
      controller.addListener(_onVideoTick);
      await controller.play();
      if (!mounted) {
        await controller.dispose();
        return;
      }
      setState(() {
        _videoController = controller;
        _playUrl = streamUrl;
        _isWebMode = false;
        _isYouTubeNative = true;
        _embedBlocked = false;
        _nativeFallbackLoading = false;
        _webController = null;
        _webError = null;
        _initialized = true;
        _audioOnly = false;
      });
      if (state.autoCaptions) {
        _showCaptions = true;
        unawaited(_loadCaptions(state));
      }
      _scheduleDetails(state);
    } catch (_) {
      await controller.dispose();
      if (!mounted) return;
      setState(() => _nativeFallbackLoading = false);
      showAppSnackBar(
        context,
        state.tr(
          'Could not play it in the app. Open it on YouTube instead.',
          'অ্যাপে চালানো যায়নি। ইউটিউবে খুলে দেখুন।',
        ),
      );
    }
  }

  Future<void> _loadCaptions(AppState state) async {
    final args = _args;
    if (args == null || _cues.isNotEmpty) return;
    final lang = state.captionLang.isEmpty ? null : state.captionLang;
    final vtt = await state.youtubeCaptions(args.url, lang);
    if (vtt == null || !mounted) return;
    setState(() => _cues = _parseVtt(vtt));
  }

  List<_Cue> _parseVtt(String vtt) {
    int parseMs(String t) {
      final m = RegExp(r'(\d+):(\d+):(\d+)[.,](\d+)').firstMatch(t.trim());
      if (m == null) return -1;
      return int.parse(m.group(1)!) * 3600000 +
          int.parse(m.group(2)!) * 60000 +
          int.parse(m.group(3)!) * 1000 +
          int.parse(m.group(4)!);
    }

    final cues = <_Cue>[];
    for (final block in vtt.split(RegExp(r'\n\s*\n'))) {
      final lines = block
          .split('\n')
          .map((l) => l.trim())
          .where((l) => l.isNotEmpty)
          .toList();
      final timeIdx = lines.indexWhere((l) => l.contains('-->'));
      if (timeIdx < 0 || timeIdx + 1 >= lines.length) continue;
      final parts = lines[timeIdx].split('-->');
      if (parts.length != 2) continue;
      final startMs = parseMs(parts[0]);
      final endMs = parseMs(parts[1].split(' ').first);
      if (startMs < 0 || endMs < 0) continue;
      final text = lines
          .sublist(timeIdx + 1)
          .join('\n')
          .replaceAll(RegExp(r'<[^>]+>'), '')
          .trim();
      if (text.isNotEmpty) cues.add(_Cue(startMs, endMs, text));
    }
    return cues;
  }

  Future<void> _openOverlay(AppState state) async {
    final args = _args;
    if (args == null) return;
    final url = _playUrl ?? args.url;
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setString(
        'rjvibe_overlay',
        jsonEncode({
          'url': url,
          'title': args.title,
          'isLocal': args.isLocalFile,
          'pos':
              _videoController?.value.position.inMilliseconds ?? _lastSavedMs,
        }),
      );
    } catch (_) {}
    bool granted = false;
    try {
      granted =
          await SystemAlertWindow.requestPermissions(
            prefMode: SystemWindowPrefMode.OVERLAY,
          ) ??
          false;
    } catch (_) {}
    if (!mounted) return;
    if (!granted) {
      showAppSnackBar(
        context,
        state.tr(
          'Overlay permission is needed to float the player over other apps.',
          'অন্য অ্যাপের উপরে প্লেয়ার ভাসাতে overlay অনুমতি দরকার।',
        ),
        isError: true,
      );
      return;
    }
    try {
      await SystemAlertWindow.showSystemWindow(
        height: 220,
        width: 340,
        gravity: SystemWindowGravity.BOTTOM,
        prefMode: SystemWindowPrefMode.OVERLAY,
        notificationTitle: 'RJFlix',
        notificationBody: args.title,
      );
    } catch (_) {}
  }

  void _onVideoTick() {
    final vc = _videoController;
    if (vc == null || !vc.value.isInitialized) return;
    final ms = vc.value.position.inMilliseconds;
    if ((ms - _lastSavedMs).abs() > 5000) {
      _lastSavedMs = ms;
      _state?.savePlaybackPosition(_args!.url, ms);
    }
    if (_showCaptions && _cues.isNotEmpty) {
      String? found;
      for (final cue in _cues) {
        if (ms >= cue.startMs && ms <= cue.endMs) {
          found = cue.text;
          break;
        }
      }
      _cueText = found ?? '';
    } else if (_cueText.isNotEmpty) {
      _cueText = '';
    }
    if (mounted) setState(() {});
  }

  /// Tries real Android system PiP (the native MainActivity channel);
  /// falls back to the in-app floating mini player when unavailable.
  Future<void> _enterSystemPipOrMini(AppState state) async {
    final args = _args;
    if (args == null) return;
    var pipOk = false;
    try {
      final ok = await const MethodChannel('rjvibe/pip')
          .invokeMethod<bool>('enterPip');
      pipOk = ok ?? false;
    } catch (_) {
      pipOk = false;
    }
    if (pipOk || !mounted) return;
    state.startMiniPlayer(
      title: args.title,
      url: args.url,
      isLocalFile: args.isLocalFile,
      positionMs: _videoController?.value.position.inMilliseconds ?? 0,
    );
    if (mounted) Navigator.pop(context);
  }

  @override
  void dispose() {
    _sleepTimer?.cancel();
    _state?.savePlaybackPosition(
      _args?.url ?? '',
      _videoController?.value.position.inMilliseconds ?? 0,
    );
    _videoController?.removeListener(_onVideoTick);
    _videoController?.dispose();
    try {
      WakelockPlus.disable();
    } catch (_) {}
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
    const speeds = [0.5, 0.75, 1.0, 1.25, 1.5, 2.0];
    final nextIdx = (speeds.indexOf(_speed) + 1) % speeds.length;
    setState(() => _speed = speeds[nextIdx]);
    _videoController?.setPlaybackSpeed(_speed);
  }

  /// Sleep timer: cycles Off -> 15 -> 30 -> 60 minutes, then pauses.
  void _cycleSleepTimer(AppState state) {
    const options = [0, 15, 30, 60];
    final idx = (options.indexOf(_sleepMinutesLeft) + 1) % options.length;
    final minutes = options[idx];
    _sleepTimer?.cancel();
    setState(() => _sleepMinutesLeft = minutes);
    if (minutes > 0) {
      _sleepTimer = Timer(Duration(minutes: minutes), () async {
        await _videoController?.pause();
        _sleepTimer = null;
        if (mounted) setState(() => _sleepMinutesLeft = 0);
      });
    }
    showAppSnackBar(
      context,
      minutes == 0
          ? state.tr('Sleep timer off', 'স্লিপ টাইমার বন্ধ')
          : state.tr(
              'Playback stops in $minutes min',
              '$minutes মিনিটে প্লেব্যাক বন্ধ হবে',
            ),
    );
  }

  Future<void> _openExternal(String url) async {
    final uri = Uri.parse(url);
    if (await canLaunchUrl(uri)) {
      await launchUrl(uri, mode: LaunchMode.externalApplication);
    }
  }

  void _openFullscreen() {
    final vc = _videoController;
    if (vc == null) return;
    Navigator.of(
      context,
    ).push(MaterialPageRoute(builder: (_) => _FullscreenVideo(controller: vc)));
  }

  @override
  Widget build(BuildContext context) {
    final state = AppStateScope.of(context);
    final args = _args!;
    final saved = state.isSavedWatchLater(args.url);

    return Scaffold(
      appBar: AppBar(
        backgroundColor: Colors.black,
        title: const Text(
          'RJFlix Player',
          style: TextStyle(fontWeight: FontWeight.bold),
        ),
        actions: [
          if (!_isWebMode && _videoController != null)
            TextButton(
              onPressed: _cycleSpeed,
              child: Text(
                '${_speed}x',
                style: const TextStyle(
                  color: Color(0xFFEF4444),
                  fontWeight: FontWeight.bold,
                ),
              ),
            ),
          if (!_isWebMode && _videoController != null)
            IconButton(
              tooltip: state.tr('Sleep timer', 'স্লিপ টাইমার'),
              icon: Icon(
                _sleepMinutesLeft > 0 ? Icons.bedtime : Icons.bedtime_outlined,
                color: _sleepMinutesLeft > 0
                    ? const Color(0xFFEF4444)
                    : Colors.white70,
                size: 20,
              ),
              onPressed: () => _cycleSleepTimer(state),
            ),
          IconButton(
            tooltip: state.tr('Download', 'ডাউনলোড'),
            icon: const Icon(Icons.download_rounded, color: Color(0xFFEF4444)),
            onPressed: () => showDownloadOptionsSheet(
              context,
              title: args.title,
              url: args.url,
              thumbnailAsset: args.thumbnailAsset,
              durationSec: args.durationSec,
            ),
          ),
        ],
      ),
      body: ListView(
        children: [
          _buildViewport(state),
          if (!_isWebMode &&
              _videoController != null &&
              _videoController!.value.isInitialized) ...[
            _buildNativeControls(state),
            if (_videoController!.value.duration.inSeconds > 0)
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 12),
                child: Align(
                  alignment: Alignment.centerRight,
                  child: TextButton.icon(
                    onPressed: _openFullscreen,
                    icon: const Icon(Icons.fullscreen, size: 18),
                    label: Text(state.tr('Fullscreen', 'ফুলস্ক্রিন')),
                  ),
                ),
              ),
          ],
          if (_isWebMode) _buildWebActions(state),
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 14, 16, 0),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  args.title,
                  style: const TextStyle(
                    fontSize: 18,
                    fontWeight: FontWeight.bold,
                    height: 1.3,
                  ),
                ),
                const SizedBox(height: 6),
                Row(
                  children: [
                    Expanded(
                      child: Text(
                        _metaLine(state, args),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(
                          color: Colors.grey,
                          fontSize: 12,
                        ),
                      ),
                    ),
                    if (_info != null && !args.isLocalFile)
                      GestureDetector(
                        onTap: () => _showDetailsSheet(state),
                        child: Text(
                          state.tr('Details', 'বিস্তারিত') + ' ›',
                          style: const TextStyle(
                            color: Color(0xFFEF4444),
                            fontSize: 12,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                      ),
                  ],
                ),
              ],
            ),
          ),
          if (_info != null && _info!.uploader.isNotEmpty)
            _buildChannelRow(state),
          _buildActionRow(state, saved, args),
          if (!args.isLocalFile) _buildCommentsCard(state),
          if (_related.isNotEmpty) ...[
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 18, 16, 6),
              child: Text(
                state.tr('Up next', 'পরবর্তী'),
                style: const TextStyle(
                  fontSize: 16,
                  fontWeight: FontWeight.bold,
                ),
              ),
            ),
            ..._related.map((r) => _buildRelatedTile(state, r)),
          ],
          const SizedBox(height: 20),
        ],
      ),
    );
  }

  Future<void> _loadDetails(AppState state) async {
    final args = _args;
    if (args == null) return;
    final info = await state.fetchVideoInfo(args.url);
    if (!mounted) return;
    setState(() => _info = info);
    unawaited(_loadRelated(state));
  }

  Future<void> _loadRelated(AppState state) async {
    final args = _args;
    if (args == null) return;
    try {
      // YouTube's own related list: one request, no separate search.
      final results = await state
          .relatedVideos(args.url)
          .timeout(const Duration(seconds: 8));
      if (!mounted) return;
      setState(() {
        _related = results
            .where(
              (r) => r.url != args.url && r.id != extractYouTubeId(args.url),
            )
            .take(8)
            .toList();
      });
    } catch (_) {}
  }

  Future<void> _loadComments(AppState state) async {
    if (_commentsLoading || _commentsLoaded) return;
    final args = _args;
    if (args == null) return;
    setState(() => _commentsLoading = true);
    final list = await state.fetchComments(args.url, limit: 5);
    if (!mounted) return;
    setState(() {
      _comments = list;
      _commentsLoading = false;
      _commentsLoaded = true;
    });
  }

  String _metaLine(AppState state, PlayerRouteArgs args) {
    if (args.isLocalFile) {
      return state.tr('Offline Local Media', 'অফলাইন লোকাল মিডিয়া');
    }
    final info = _info;
    if (info == null) {
      return Uri.tryParse(args.url)?.host ?? '';
    }
    final parts = <String>[
      if (info.viewCount > 0)
        '${formatCount(info.viewCount)} ${state.tr('views', 'ভিউ')}',
      if (info.uploadDate.isNotEmpty) relativeFromYmd(info.uploadDate),
    ];
    if (parts.isEmpty) {
      return Uri.tryParse(args.url)?.host ?? '';
    }
    return parts.join(' • ');
  }

  Widget _buildChannelRow(AppState state) {
    final info = _info!;
    final likeCount = info.likeCount + (_liked ? 1 : 0);
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 14, 16, 4),
      child: Row(
        children: [
          CircleAvatar(
            radius: 20,
            backgroundColor: const Color(0xFF27272E),
            child: Text(
              info.uploader.isNotEmpty ? info.uploader[0].toUpperCase() : 'R',
              style: const TextStyle(fontWeight: FontWeight.bold),
            ),
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  info.uploader,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                    fontSize: 14,
                    fontWeight: FontWeight.w600,
                  ),
                ),
                if (info.followerCount > 0)
                  Text(
                    '${formatCount(info.followerCount)} ${state.tr('subscribers', 'সাবস্ক্রাইবার')}',
                    style: const TextStyle(color: Colors.grey, fontSize: 11.5),
                  ),
              ],
            ),
          ),
          _likeChip(
            icon: _liked ? Icons.thumb_up : Icons.thumb_up_outlined,
            label: likeCount > 0
                ? formatCount(likeCount)
                : state.tr('Like', 'লাইক'),
            active: _liked,
            onTap: () => setState(() {
              _liked = !_liked;
              if (_liked) _disliked = false;
            }),
          ),
          const SizedBox(width: 6),
          _likeChip(
            icon: _disliked ? Icons.thumb_down : Icons.thumb_down_outlined,
            label: '',
            active: _disliked,
            onTap: () => setState(() {
              _disliked = !_disliked;
              if (_disliked) _liked = false;
            }),
          ),
        ],
      ),
    );
  }

  Widget _likeChip({
    required IconData icon,
    required String label,
    required bool active,
    required VoidCallback onTap,
  }) {
    return GestureDetector(
      onTap: onTap,
      child: Container(
        padding: EdgeInsets.symmetric(
          horizontal: label.isEmpty ? 10 : 12,
          vertical: 7,
        ),
        decoration: BoxDecoration(
          color: const Color(0xFF1F1F24),
          borderRadius: BorderRadius.circular(20),
        ),
        child: Row(
          children: [
            Icon(
              icon,
              size: 16,
              color: active ? const Color(0xFFEF4444) : Colors.white,
            ),
            if (label.isNotEmpty) ...[
              const SizedBox(width: 6),
              Text(
                label,
                style: TextStyle(
                  fontSize: 12,
                  color: active ? const Color(0xFFEF4444) : Colors.white,
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }

  Widget _buildActionRow(AppState state, bool saved, PlayerRouteArgs args) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(12, 10, 12, 6),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.spaceAround,
        children: [
          _actionBtn(
            saved ? Icons.bookmark : Icons.bookmark_add_outlined,
            state.tr('Save', 'সেভ'),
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
          if (!_isWebMode)
            _actionBtn(
              Icons.picture_in_picture_alt_rounded,
              state.tr('Popup', 'পপআপ'),
              () => _openOverlay(state),
            ),
          if (!_isWebMode)
            _actionBtn(
              _audioOnly ? Icons.videocam : Icons.headphones,
              state.tr('Play Audio', 'অডিও'),
              () => setState(() => _audioOnly = !_audioOnly),
              isPrimary: _audioOnly,
            ),
          if (!_isWebMode && state.pipMode)
            _actionBtn(
              Icons.picture_in_picture_alt_rounded,
              state.tr('PiP', 'পিআইপি'),
              () => _enterSystemPipOrMini(state),
            ),
          _actionBtn(
            Icons.ios_share_rounded,
            state.tr('Share', 'শেয়ার'),
            () => _share(args),
          ),
          if (!args.isLocalFile)
            _actionBtn(
              Icons.download_rounded,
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
    );
  }

  Future<void> _share(PlayerRouteArgs args) async {
    try {
      await const MethodChannel('rjvibe/share').invokeMethod<String>(
        'shareText',
        {'title': args.title, 'url': args.url},
      );
    } catch (_) {
      if (!mounted) return;
      showAppSnackBar(
        context,
        _state!.tr(
          'Could not open the share sheet.',
          'শেয়ার শিট খোলা যায়নি।',
        ),
        isError: true,
      );
    }
  }

  void _showDetailsSheet(AppState state) {
    final info = _info;
    if (info == null) return;
    showModalBottomSheet<void>(
      context: context,
      backgroundColor: const Color(0xFF1A1A20),
      isScrollControlled: true,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
      ),
      builder: (ctx) => DraggableScrollableSheet(
        expand: false,
        initialChildSize: 0.5,
        maxChildSize: 0.9,
        builder: (_, controller) => ListView(
          controller: controller,
          padding: const EdgeInsets.all(18),
          children: [
            Text(
              _args?.title ?? '',
              style: const TextStyle(fontSize: 16, fontWeight: FontWeight.bold),
            ),
            const SizedBox(height: 10),
            Text(
              [
                if (info.viewCount > 0)
                  '${formatCount(info.viewCount)} ${state.tr('views', 'ভিউ')}',
                if (info.likeCount > 0)
                  '${formatCount(info.likeCount)} ${state.tr('likes', 'লাইক')}',
                if (info.uploadDate.isNotEmpty)
                  relativeFromYmd(info.uploadDate),
              ].join(' • '),
              style: const TextStyle(color: Colors.grey, fontSize: 12),
            ),
            const SizedBox(height: 14),
            Text(
              info.description.isEmpty
                  ? state.tr('No description.', 'কোনো বিবরণ নেই।')
                  : info.description,
              style: const TextStyle(fontSize: 13, height: 1.5),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildCommentsCard(AppState state) {
    final count = _info?.commentCount ?? 0;
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 10, 16, 0),
      child: Container(
        padding: const EdgeInsets.all(12),
        decoration: BoxDecoration(
          color: const Color(0xFF1A1A20),
          borderRadius: BorderRadius.circular(14),
          border: Border.all(color: Colors.white10),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Text(
                  state.tr('Comments', 'কমেন্ট'),
                  style: const TextStyle(
                    fontSize: 14.5,
                    fontWeight: FontWeight.bold,
                  ),
                ),
                if (count > 0) ...[
                  const SizedBox(width: 6),
                  Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 7,
                      vertical: 2,
                    ),
                    decoration: BoxDecoration(
                      color: const Color(0xFF27272E),
                      borderRadius: BorderRadius.circular(10),
                    ),
                    child: Text(
                      formatCount(count),
                      style: const TextStyle(
                        fontSize: 11,
                        color: Colors.white70,
                      ),
                    ),
                  ),
                ],
                const Spacer(),
                if (_commentsLoading)
                  const SizedBox(
                    height: 14,
                    width: 14,
                    child: CircularProgressIndicator(strokeWidth: 2),
                  ),
              ],
            ),
            const SizedBox(height: 8),
            if (_comments.isNotEmpty) ...[
              for (final c in _comments.take(3))
                Padding(
                  padding: const EdgeInsets.only(bottom: 8),
                  child: Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      CircleAvatar(
                        radius: 13,
                        backgroundColor: const Color(0xFF27272E),
                        child: Text(
                          c.author.isNotEmpty ? c.author[0].toUpperCase() : '?',
                          style: const TextStyle(fontSize: 11),
                        ),
                      ),
                      const SizedBox(width: 8),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              c.author,
                              style: const TextStyle(
                                fontSize: 11.5,
                                fontWeight: FontWeight.w600,
                              ),
                            ),
                            Text(
                              c.text,
                              maxLines: 2,
                              overflow: TextOverflow.ellipsis,
                              style: const TextStyle(
                                fontSize: 12,
                                color: Colors.white70,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
                ),
            ] else if (!_commentsLoading && !_commentsLoaded)
              GestureDetector(
                onTap: () => _loadComments(state),
                child: Text(
                  state.tr('Load top comments', 'টপ কমেন্ট লোড করুন'),
                  style: const TextStyle(
                    color: Color(0xFFEF4444),
                    fontSize: 12,
                  ),
                ),
              )
            else if (!_commentsLoading)
              Text(
                state.tr(
                  'No comments available.',
                  'কোনো কমেন্ট পাওয়া যায়নি।',
                ),
                style: const TextStyle(color: Colors.grey, fontSize: 12),
              ),
          ],
        ),
      ),
    );
  }

  Widget _buildRelatedTile(AppState state, YoutubeSearchResult r) {
    return InkWell(
      onTap: () => Navigator.pushNamed(
        context,
        '/player',
        arguments: PlayerRouteArgs(
          title: r.title,
          url: r.url,
          durationSec: r.durationSec,
        ),
      ),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
        child: Row(
          children: [
            ClipRRect(
              borderRadius: BorderRadius.circular(8),
              child: SizedBox(
                width: 130,
                height: 74,
                child: Stack(
                  fit: StackFit.expand,
                  children: [
                    Image.network(
                      r.thumbnailUrl,
                      fit: BoxFit.cover,
                      cacheWidth: 320,
                      filterQuality: FilterQuality.low,
                      errorBuilder: (c, e, st) =>
                          Container(color: const Color(0xFF27272E)),
                    ),
                    if (r.durationSec > 0)
                      Positioned(
                        right: 4,
                        bottom: 4,
                        child: Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 4,
                            vertical: 1,
                          ),
                          decoration: BoxDecoration(
                            color: Colors.black.withValues(alpha: 0.8),
                            borderRadius: BorderRadius.circular(4),
                          ),
                          child: Text(
                            formatDuration(r.durationSec),
                            style: const TextStyle(fontSize: 9.5),
                          ),
                        ),
                      ),
                  ],
                ),
              ),
            ),
            const SizedBox(width: 10),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    r.title,
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(
                      fontSize: 12.5,
                      fontWeight: FontWeight.w600,
                      height: 1.25,
                    ),
                  ),
                  const SizedBox(height: 3),
                  Text(
                    [
                      r.author,
                      if (r.viewsText.isNotEmpty) r.viewsText,
                    ].join(' • '),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(color: Colors.grey, fontSize: 11),
                  ),
                ],
              ),
            ),
            IconButton(
              tooltip: state.tr('Download', 'ডাউনলোড'),
              icon: const Icon(
                Icons.download_outlined,
                size: 19,
                color: Colors.white70,
              ),
              onPressed: () => showDownloadOptionsSheet(
                context,
                title: r.title,
                url: r.url,
                thumbnailUrl: r.thumbnailUrl,
                durationSec: r.durationSec,
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildViewport(AppState state) {
    if (_audioOnly && !_isWebMode) {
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
      return AspectRatio(
        aspectRatio: 16 / 9,
        child: Container(
          color: Colors.black,
          child: const Center(
            child: CircularProgressIndicator(color: Color(0xFFEF4444)),
          ),
        ),
      );
    }

    if (_errorText != null) {
      return AspectRatio(
        aspectRatio: 16 / 9,
        child: Container(
          color: Colors.black,
          padding: const EdgeInsets.all(16),
          child: Center(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                const Icon(
                  Icons.error_outline,
                  color: Color(0xFFEF4444),
                  size: 40,
                ),
                const SizedBox(height: 8),
                Text(
                  state.tr(
                    'This video could not be played directly.',
                    'এই ভিডিওটি সরাসরি চালানো যাচ্ছে না।',
                  ),
                  textAlign: TextAlign.center,
                  style: const TextStyle(color: Colors.white70, fontSize: 13),
                ),
                const SizedBox(height: 10),
                Wrap(
                  spacing: 8,
                  children: [
                    ElevatedButton(
                      style: ElevatedButton.styleFrom(
                        backgroundColor: const Color(0xFFEF4444),
                      ),
                      onPressed: () {
                        setState(() {
                          _errorText = null;
                          _initialized = false;
                        });
                        _setupPlayer();
                      },
                      child: Text(state.tr('Try again', 'আবার চেষ্টা')),
                    ),
                    OutlinedButton(
                      onPressed: () => _openExternal(_args!.url),
                      child: Text(
                        state.tr('Open in Browser', 'ব্রাউজারে খুলুন'),
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),
        ),
      );
    }

    if (_isWebMode && _webController != null) {
      return AspectRatio(
        aspectRatio: 16 / 9,
        child: Stack(
          children: [
            WebViewWidget(controller: _webController!),
            if (_webLoading)
              const ColoredBox(
                color: Colors.black,
                child: Center(
                  child: CircularProgressIndicator(color: Color(0xFFEF4444)),
                ),
              ),
            if (_webError != null)
              Positioned.fill(
                child: ColoredBox(
                  color: Colors.black87,
                  child: Center(
                    child: Padding(
                      padding: const EdgeInsets.all(12),
                      child: Column(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          const Icon(
                            Icons.public_off,
                            color: Color(0xFFEF4444),
                            size: 36,
                          ),
                          const SizedBox(height: 8),
                          Text(
                            state.tr(
                              'The site blocked the in-app player.',
                              'সাইটটি ইন-অ্যাপ প্লেয়ারে বাধা দিয়েছে।',
                            ),
                            textAlign: TextAlign.center,
                            style: const TextStyle(fontSize: 12),
                          ),
                          const SizedBox(height: 8),
                          ElevatedButton(
                            style: ElevatedButton.styleFrom(
                              backgroundColor: const Color(0xFFEF4444),
                            ),
                            onPressed: () => _openExternal(_args!.url),
                            child: Text(
                              state.tr('Open in YouTube', 'ইউটিউবে খুলুন'),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
              ),
            if (_embedBlocked && !_webLoading && _webError == null)
              Positioned.fill(
                child: ColoredBox(
                  color: Colors.black87,
                  child: Center(
                    child: Padding(
                      padding: const EdgeInsets.all(14),
                      child: Column(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Text(
                            state.tr(
                              "This video can't play inside the app (embed blocked).",
                              'এই ভিডিওটি অ্যাপের ভেতরে চলছে না (এমবেড বন্ধ)।',
                            ),
                            textAlign: TextAlign.center,
                            style: const TextStyle(fontSize: 13),
                          ),
                          const SizedBox(height: 10),
                          if (_nativeFallbackLoading)
                            const Padding(
                              padding: EdgeInsets.symmetric(vertical: 6),
                              child: CircularProgressIndicator(
                                color: Color(0xFFEF4444),
                              ),
                            )
                          else
                            Wrap(
                              alignment: WrapAlignment.center,
                              spacing: 8,
                              runSpacing: 8,
                              children: [
                                ElevatedButton(
                                  style: ElevatedButton.styleFrom(
                                    backgroundColor: const Color(0xFFEF4444),
                                  ),
                                  onPressed: () => _tryNativeFallback(state),
                                  child: Text(
                                    state.tr(
                                      'Try in-app player',
                                      'অ্যাপ প্লেয়ারে চেষ্টা',
                                    ),
                                  ),
                                ),
                                OutlinedButton(
                                  onPressed: () => _openExternal(_args!.url),
                                  child: Text(
                                    state.tr(
                                      'Open in YouTube',
                                      'ইউটিউবে খুলুন',
                                    ),
                                  ),
                                ),
                              ],
                            ),
                        ],
                      ),
                    ),
                  ),
                ),
              ),
          ],
        ),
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
      onLongPressStart: (_) {
        if (_holdingForSpeed) return;
        setState(() => _holdingForSpeed = true);
        vc.setPlaybackSpeed(state.holdSpeed);
      },
      onLongPressEnd: (_) {
        if (!_holdingForSpeed) return;
        setState(() => _holdingForSpeed = false);
        vc.setPlaybackSpeed(_speed);
      },
      child: Container(
        color: Colors.black,
        child: Stack(
          alignment: Alignment.center,
          children: [
            Center(
              child: AspectRatio(
                aspectRatio: vc.value.aspectRatio > 0
                    ? vc.value.aspectRatio
                    : 16 / 9,
                child: VideoPlayer(vc),
              ),
            ),
            if (_holdingForSpeed)
              Positioned(
                top: 12,
                right: 12,
                child: Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 10,
                    vertical: 4,
                  ),
                  decoration: BoxDecoration(
                    color: Colors.black54,
                    borderRadius: BorderRadius.circular(10),
                  ),
                  child: Text(
                    '${state.holdSpeed}x ▶▶',
                    style: const TextStyle(
                      fontWeight: FontWeight.bold,
                      fontSize: 12,
                    ),
                  ),
                ),
              ),
            if (_showCaptions && _cueText.isNotEmpty)
              Positioned(
                left: 24,
                right: 24,
                bottom: 14,
                child: Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 10,
                    vertical: 6,
                  ),
                  decoration: BoxDecoration(
                    color: Colors.black.withValues(alpha: 0.65),
                    borderRadius: BorderRadius.circular(8),
                  ),
                  child: Text(
                    _cueText,
                    textAlign: TextAlign.center,
                    style: const TextStyle(
                      color: Colors.white,
                      fontSize: 14,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ),
              ),
            if (!vc.value.isPlaying && !_holdingForSpeed)
              const CircleAvatar(
                radius: 28,
                backgroundColor: Color(0xCCEF4444),
                child: Icon(
                  Icons.play_arrow_rounded,
                  size: 38,
                  color: Colors.white,
                ),
              ),
          ],
        ),
      ),
    );
  }

  Widget _buildWebActions(AppState state) {
    final ytId = extractYouTubeId(_args!.url);
    if (ytId == null) return const SizedBox.shrink();
    return Padding(
      padding: const EdgeInsets.fromLTRB(12, 4, 12, 0),
      child: Align(
        alignment: Alignment.centerLeft,
        child: TextButton.icon(
          onPressed: () =>
              _openExternal('https://www.youtube.com/watch?v=$ytId'),
          icon: const Icon(Icons.smart_display_outlined, size: 18),
          label: Text(state.tr('Watch on YouTube', 'ইউটিউবে দেখুন')),
          style: TextButton.styleFrom(foregroundColor: const Color(0xFFEF4444)),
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
              Text(
                formatDuration(pos.inSeconds),
                style: const TextStyle(fontSize: 12, color: Colors.white70),
              ),
              const Spacer(),
              IconButton(
                icon: const Icon(Icons.replay_10, color: Colors.white),
                onPressed: () => _seekRelative(-state.skipIntervalSec),
              ),
              IconButton(
                icon: Icon(
                  vc.value.isPlaying
                      ? Icons.pause_circle_filled
                      : Icons.play_circle_filled,
                  color: const Color(0xFFEF4444),
                  size: 34,
                ),
                onPressed: () => vc.value.isPlaying ? vc.pause() : vc.play(),
              ),
              IconButton(
                icon: const Icon(Icons.forward_10, color: Colors.white),
                onPressed: () => _seekRelative(state.skipIntervalSec),
              ),
              if (_isYouTubeNative)
                IconButton(
                  tooltip: state.tr('Subtitles', 'সাবটাইটেল'),
                  icon: Icon(
                    _showCaptions
                        ? Icons.closed_caption
                        : Icons.closed_caption_outlined,
                    color: _showCaptions
                        ? const Color(0xFFEF4444)
                        : Colors.white,
                  ),
                  onPressed: () {
                    setState(() => _showCaptions = !_showCaptions);
                    if (_showCaptions) _loadCaptions(state);
                  },
                ),
              const Spacer(),
              Text(
                formatDuration(dur.inSeconds),
                style: const TextStyle(fontSize: 12, color: Colors.white70),
              ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _actionBtn(
    IconData icon,
    String label,
    VoidCallback onTap, {
    bool isPrimary = false,
  }) {
    return GestureDetector(
      onTap: onTap,
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
        child: Column(
          children: [
            Icon(
              icon,
              color: isPrimary ? const Color(0xFFEF4444) : Colors.white,
            ),
            const SizedBox(height: 4),
            Text(
              label,
              style: TextStyle(
                fontSize: 12,
                color: isPrimary ? const Color(0xFFEF4444) : Colors.grey,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _FullscreenVideo extends StatefulWidget {
  const _FullscreenVideo({required this.controller});

  final VideoPlayerController controller;

  @override
  State<_FullscreenVideo> createState() => _FullscreenVideoState();
}

class _FullscreenVideoState extends State<_FullscreenVideo> {
  @override
  void initState() {
    super.initState();
    SystemChrome.setEnabledSystemUIMode(SystemUiMode.immersiveSticky);
    SystemChrome.setPreferredOrientations(const [
      DeviceOrientation.landscapeLeft,
      DeviceOrientation.landscapeRight,
    ]);
  }

  @override
  void dispose() {
    SystemChrome.setEnabledSystemUIMode(SystemUiMode.edgeToEdge);
    SystemChrome.setPreferredOrientations(DeviceOrientation.values);
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: Colors.black,
      body: GestureDetector(
        onTap: () {
          final vc = widget.controller;
          vc.value.isPlaying ? vc.pause() : vc.play();
        },
        child: Stack(
          alignment: Alignment.center,
          children: [
            Center(
              child: AspectRatio(
                aspectRatio: widget.controller.value.aspectRatio > 0
                    ? widget.controller.value.aspectRatio
                    : 16 / 9,
                child: VideoPlayer(widget.controller),
              ),
            ),
            Positioned(
              top: 12,
              left: 12,
              child: IconButton(
                icon: const Icon(Icons.close_fullscreen, color: Colors.white),
                onPressed: () => Navigator.pop(context),
              ),
            ),
            if (!widget.controller.value.isPlaying)
              const CircleAvatar(
                radius: 30,
                backgroundColor: Color(0xCCEF4444),
                child: Icon(
                  Icons.play_arrow_rounded,
                  size: 42,
                  color: Colors.white,
                ),
              ),
          ],
        ),
      ),
    );
  }
}
