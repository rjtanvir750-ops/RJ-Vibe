import 'package:flutter/material.dart';

import '../data/seed_data.dart';
import '../services/youtube_service.dart';
import '../state/app_state.dart';
import '../utils/formatters.dart';

Future<void> showDownloadOptionsSheet(
  BuildContext context, {
  required String title,
  required String url,
  String thumbnailAsset = thumbCinema,
  int durationSec = 0,
}) async {
  await showModalBottomSheet(
    context: context,
    backgroundColor: const Color(0xFF1F1F24),
    isScrollControlled: true,
    shape: const RoundedRectangleBorder(
      borderRadius: BorderRadius.vertical(top: Radius.circular(22)),
    ),
    builder: (_) => _DownloadSheet(
      title: title,
      url: url,
      thumbnailAsset: thumbnailAsset,
      durationSec: durationSec,
    ),
  );
}

class _DownloadSheet extends StatefulWidget {
  const _DownloadSheet({
    required this.title,
    required this.url,
    required this.thumbnailAsset,
    required this.durationSec,
  });

  final String title;
  final String url;
  final String thumbnailAsset;
  final int durationSec;

  @override
  State<_DownloadSheet> createState() => _DownloadSheetState();
}

class _DownloadSheetState extends State<_DownloadSheet> {
  bool _loading = false;
  String? _error;
  List<YoutubeFormat> _formats = [];
  YoutubeFormat? _selected;
  bool _saveToVault = false;
  bool _started = false;

  late bool _isYoutube;
  late bool _isDirect;
  late String _directExt;

  String _quality = '1080p';
  String _format = 'MP4';
  bool _didInit = false;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_didInit) return;
    _didInit = true;
    _isYoutube = extractYouTubeId(widget.url) != null;
    _isDirect = isDirectMediaUrl(widget.url);
    _directExt = _extensionOf(widget.url);
    final state = AppStateScope.of(context);
    _quality = state.preferredQuality;
    _format = state.preferredFormat;
    if (_isYoutube) {
      _loadFormats();
    }
  }

  AppState get _state => AppStateScope.of(context);

  String _extensionOf(String url) {
    final path = Uri.tryParse(url)?.path.toLowerCase() ?? '';
    final dot = path.lastIndexOf('.');
    if (dot >= 0 && dot < path.length - 1) return path.substring(dot + 1);
    return 'mp4';
  }

  Future<void> _loadFormats() async {
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final formats = await _state.youtubeFormats(widget.url);
      if (!mounted) return;
      final videos = formats.where((f) => f.kind == YoutubeFormatKind.video).toList();
      YoutubeFormat? preferred;
      // Honor the quality picked in Download settings (4K -> 2160, etc.);
      // 60fps variants (e.g. 1080p60, 2160p60) match by prefix too.
      final pref = _state.preferredQuality.trim();
      final want = pref == '4K' ? '2160' : (pref.contains('p') ? pref : null);
      if (want != null) {
        for (final f in videos) {
          if (f.label.startsWith(want)) {
            preferred = f;
            break;
          }
        }
      }
      if (preferred == null) {
        final v720 = videos.where((f) => f.label.startsWith('720')).toList();
        if (v720.isNotEmpty) preferred = v720.first;
      }
      if (preferred == null) {
        final v1080 = videos.where((f) => f.label.startsWith('1080')).toList();
        if (v1080.isNotEmpty) preferred = v1080.first;
      }
      preferred ??= videos.isNotEmpty ? videos.first : formats.first;
      setState(() {
        _formats = formats;
        _selected = preferred;
        _loading = false;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _error = e.toString().replaceFirst('Exception: ', '');
        _loading = false;
      });
    }
  }

  Future<void> _start() async {
    if (_started) return;
    _started = true;

    final state = _state;
    final rootContext = Navigator.of(context, rootNavigator: true).context;
    DownloadStartOutcome outcome;
    if (_isYoutube) {
      final choice = _selected;
      if (choice == null) {
        _started = false;
        return;
      }
      outcome = await state.startYoutubeDownload(
        title: widget.title,
        url: widget.url,
        streamTag: choice.tag,
        qualityLabel: choice.label,
        formatExt: choice.ext,
        expectedBytes: choice.bytes,
        thumbnailAsset: widget.thumbnailAsset,
        durationSec: widget.durationSec,
        isPrivate: _saveToVault,
        hls: choice.isHls,
      );
    } else {
      outcome = await state.startDownload(
        title: widget.title,
        url: widget.url,
        thumbnailAsset: widget.thumbnailAsset,
        quality: _quality,
        format: _format,
        durationSec: widget.durationSec,
        isPrivate: _saveToVault,
      );
    }

    if (!mounted) return;
    if (outcome == DownloadStartOutcome.started) {
      state.setTab(1);
      showAppSnackBar(
        context,
        state.tr('Download started — see the Downloads tab.', 'ডাউনলোড শুরু হয়েছে — Downloads ট্যাবে দেখুন।'),
      );
      Navigator.pop(context);
    } else if (outcome == DownloadStartOutcome.alreadyActive) {
      _started = false;
      showAppSnackBar(
        context,
        state.tr('This file is already downloading.', 'এই ফাইলটি ইতিমধ্যেই ডাউনলোড হচ্ছে।'),
      );
      Navigator.pop(context);
    } else {
      _started = false;
      Navigator.pop(context);
      if (rootContext.mounted) {
        _showServerOrBrowserHint(rootContext, state, widget.url);
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final state = _state;
    final videoFormats = _formats.where((f) => f.kind == YoutubeFormatKind.video).toList();
    final audioFormats = _formats.where((f) => f.kind == YoutubeFormatKind.audio).toList();

    return DraggableScrollableSheet(
      expand: false,
      initialChildSize: 0.72,
      maxChildSize: 0.92,
      minChildSize: 0.45,
      builder: (ctx, scrollController) {
        return Padding(
          padding: EdgeInsets.only(bottom: MediaQuery.of(ctx).viewInsets.bottom),
          child: ListView(
            controller: scrollController,
            padding: const EdgeInsets.fromLTRB(18, 10, 18, 18),
            children: [
              Center(
                child: Container(
                  width: 44,
                  height: 4,
                  margin: const EdgeInsets.only(bottom: 12),
                  decoration: BoxDecoration(
                    color: Colors.white24,
                    borderRadius: BorderRadius.circular(4),
                  ),
                ),
              ),
              Row(
                children: [
                  const Icon(Icons.download_for_offline, color: Color(0xFFEF4444)),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      state.tr('Download video as', 'ডাউনলোড অপশন'),
                      style: const TextStyle(fontSize: 19, fontWeight: FontWeight.bold),
                    ),
                  ),
                  IconButton(
                    icon: const Icon(Icons.close, color: Colors.grey),
                    onPressed: () => Navigator.pop(ctx),
                  ),
                ],
              ),
              const SizedBox(height: 4),
              Row(
                children: [
                  ClipRRect(
                    borderRadius: BorderRadius.circular(8),
                    child: Image.asset(
                      widget.thumbnailAsset,
                      width: 74,
                      height: 46,
                      fit: BoxFit.cover,
                      errorBuilder: (_, __, ___) => Container(
                        width: 74,
                        height: 46,
                        color: const Color(0xFF131317),
                      ),
                    ),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          widget.title,
                          maxLines: 2,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w600),
                        ),
                        const SizedBox(height: 2),
                        Text(
                          widget.durationSec > 0
                              ? '${formatDuration(widget.durationSec)} • ${Uri.tryParse(widget.url)?.host ?? ''}'
                              : (Uri.tryParse(widget.url)?.host ?? ''),
                          style: const TextStyle(fontSize: 11, color: Colors.grey),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 14),

              if (_isYoutube) ...[
                if (_loading)
                  Padding(
                    padding: const EdgeInsets.symmetric(vertical: 30),
                    child: Column(
                      children: [
                        const CircularProgressIndicator(color: Color(0xFFEF4444)),
                        const SizedBox(height: 12),
                        Text(
                          state.tr('Reading available formats…', 'ফরম্যাট খোঁজা হচ্ছে…'),
                          style: const TextStyle(color: Colors.grey, fontSize: 12),
                        ),
                      ],
                    ),
                  )
                else if (_error != null)
                  _errorBox(ctx, state)
                else ...[
                  if (videoFormats.isNotEmpty) ...[
                    _sectionTitle(state.tr('Video Quality', 'ভিডিও কোয়ালিটি'), videoFormats.length),
                    const SizedBox(height: 8),
                    ...videoFormats.map((f) => _formatRow(f, state)),
                  ],
                  if (audioFormats.isNotEmpty) ...[
                    const SizedBox(height: 16),
                    _sectionTitle(state.tr('Audio & Music', 'অডিও ও মিউজিক'), audioFormats.length),
                    const SizedBox(height: 8),
                    ...audioFormats.map((f) => _formatRow(f, state)),
                  ],
                  const SizedBox(height: 8),
                  Text(
                    state.tr(
                      'Muxed YouTube streams carry both video and audio. Higher resolutions need audio merging, which this build does not do.',
                      'YouTube-এর একসাথে ভিডিও+অডিও স্ট্রিম ডাউনলোড হবে। বেশি রেজোলিউশনে আলাদা অডিও যোগ করা লাগে, যা এই বিল্ডে নেই।',
                    ),
                    style: const TextStyle(fontSize: 11, color: Colors.grey),
                  ),
                ],
              ] else if (_isDirect) ...[
                _sectionTitle(state.tr('Format', 'ফরম্যাট'), 2),
                const SizedBox(height: 8),
                Row(
                  children: ['MP4', 'MP3'].map((fmt) {
                    final active = _format == fmt;
                    return Expanded(
                      child: GestureDetector(
                        onTap: () => setState(() {
                          _format = fmt;
                          if (fmt == 'MP3') _quality = '320 kbps';
                        }),
                        child: Container(
                          margin: EdgeInsets.only(right: fmt == 'MP4' ? 8 : 0),
                          padding: const EdgeInsets.symmetric(vertical: 10),
                          decoration: BoxDecoration(
                            color: active ? const Color(0xFFEF4444) : const Color(0xFF131317),
                            borderRadius: BorderRadius.circular(12),
                            border: Border.all(color: active ? const Color(0xFFEF4444) : Colors.white12),
                          ),
                          child: Center(
                            child: Text(
                              fmt == 'MP4' ? 'MP4 (Video)' : 'MP3 (Audio)',
                              style: TextStyle(
                                fontWeight: FontWeight.bold,
                                color: active ? Colors.white : Colors.white70,
                              ),
                            ),
                          ),
                        ),
                      ),
                    );
                  }).toList(),
                ),
                const SizedBox(height: 12),
                Text(
                  state.tr(
                    'This is a direct ${_directExt.toUpperCase()} link. The original file is saved as-is.',
                    'এটি সরাসরি ${_directExt.toUpperCase()} লিংক। ফাইলটি যেমন আছে সেভ হবে।',
                  ),
                  style: const TextStyle(fontSize: 11, color: Colors.grey),
                ),
              ] else
                Container(
                  padding: const EdgeInsets.all(12),
                  decoration: BoxDecoration(
                    color: const Color(0xFF131317),
                    borderRadius: BorderRadius.circular(12),
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        state.tr('Web page link', 'ওয়েব পেজ লিংক'),
                        style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 13),
                      ),
                      const SizedBox(height: 4),
                      Text(
                        state.tr(
                          'RJ Vibe will try to find a direct media or HLS stream on this link and download it.',
                          'RJ Vibe এই লিংকে সরাসরি ভিডিও বা HLS স্ট্রিম খুঁজে ডাউনলোড করার চেষ্টা করবে।',
                        ),
                        style: const TextStyle(fontSize: 12, color: Colors.grey),
                      ),
                    ],
                  ),
                ),

              const SizedBox(height: 8),
              SwitchListTile(
                contentPadding: EdgeInsets.zero,
                value: _saveToVault,
                activeColor: const Color(0xFFEF4444),
                onChanged: (v) => setState(() => _saveToVault = v),
                title: Text(
                  state.tr('Hide in Private Vault', 'প্রাইভেট ভল্টে লুকিয়ে রাখুন'),
                  style: const TextStyle(fontSize: 14),
                ),
              ),
              const SizedBox(height: 6),
              SizedBox(
                width: double.infinity,
                height: 50,
                child: ElevatedButton.icon(
                  style: ElevatedButton.styleFrom(
                    backgroundColor: const Color(0xFFEF4444),
                    shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
                  ),
                  icon: const Icon(Icons.download_rounded, color: Colors.white),
                  label: Text(
                    state.tr('Download', 'ডাউনলোড'),
                    style: const TextStyle(color: Colors.white, fontWeight: FontWeight.bold),
                  ),
                  onPressed: (_isYoutube && (_loading || _selected == null)) ? null : _start,
                ),
              ),
            ],
          ),
        );
      },
    );
  }

  Widget _sectionTitle(String text, int count) {
    return Row(
      mainAxisAlignment: MainAxisAlignment.spaceBetween,
      children: [
        Text(text, style: const TextStyle(fontSize: 14, fontWeight: FontWeight.bold)),
        Text('$count', style: const TextStyle(fontSize: 12, color: Colors.grey)),
      ],
    );
  }

  Widget _formatRow(YoutubeFormat f, AppState state) {
    final active = _selected?.tag == f.tag;
    final isAudio = f.kind == YoutubeFormatKind.audio;
    return GestureDetector(
      onTap: () => setState(() => _selected = f),
      child: Container(
        margin: const EdgeInsets.only(bottom: 8),
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
        decoration: BoxDecoration(
          color: active ? const Color(0x33EF4444) : const Color(0xFF131317),
          borderRadius: BorderRadius.circular(12),
          border: Border.all(color: active ? const Color(0xFFEF4444) : Colors.white12),
        ),
        child: Row(
          children: [
            Container(
              width: 44,
              height: 40,
              decoration: BoxDecoration(
                color: isAudio ? const Color(0x33A855F7) : const Color(0x3310B981),
                borderRadius: BorderRadius.circular(8),
              ),
              child: Column(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  Text(
                    isAudio ? 'AUDIO' : 'VIDEO',
                    style: TextStyle(
                      fontSize: 8,
                      fontWeight: FontWeight.w700,
                      color: isAudio ? const Color(0xFFC084FC) : const Color(0xFF34D399),
                    ),
                  ),
                  Text(f.ext.toUpperCase(), style: const TextStyle(fontSize: 9, fontWeight: FontWeight.bold)),
                ],
              ),
            ),
            const SizedBox(width: 10),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(f.label, style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 14)),
                  Text(f.note, style: const TextStyle(fontSize: 11, color: Colors.grey)),
                ],
              ),
            ),
            const SizedBox(width: 6),
            Text(f.sizeText, style: const TextStyle(fontSize: 11, color: Colors.grey)),
            const SizedBox(width: 6),
            Icon(
              active ? Icons.radio_button_checked : Icons.radio_button_off,
              color: active ? const Color(0xFFEF4444) : Colors.grey,
              size: 20,
            ),
          ],
        ),
      ),
    );
  }

  Widget _errorBox(BuildContext ctx, AppState state) {
    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: const Color(0xFF131317),
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: const Color(0x66EF4444)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Row(
            children: [
              Icon(Icons.error_outline, color: Color(0xFFEF4444), size: 20),
              SizedBox(width: 6),
              Text('Formats unavailable', style: TextStyle(fontWeight: FontWeight.bold)),
            ],
          ),
          const SizedBox(height: 6),
          Text(
            '$_error\n\n${state.tr('You can still open the video in the browser or set an extractor server in Download settings.', 'ব্রাউজারে ভিডিও খুলতে পারেন অথবা Download settings-এ extractor server দিতে পারেন।')}',
            style: const TextStyle(fontSize: 12, color: Colors.white70),
          ),
          const SizedBox(height: 10),
          Wrap(
            spacing: 8,
            children: [
              OutlinedButton(
                onPressed: _loadFormats,
                child: Text(state.tr('Retry', 'আবার')),
              ),
              OutlinedButton(
                onPressed: () {
                  Navigator.pop(ctx);
                  state.openInAppBrowser(widget.url);
                },
                child: Text(state.tr('Open in browser', 'ব্রাউজারে খুলুন')),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

void _showServerOrBrowserHint(BuildContext context, AppState state, String url) {
  showDialog(
    context: context,
    builder: (ctx) => AlertDialog(
      backgroundColor: const Color(0xFF1F1F24),
      title: Text(state.tr('Web Video Link Detected', 'ওয়েব ভিডিও লিংক')),
      content: Text(
        state.tr(
          'Direct .mp4/.m3u8 links download on-device immediately, and YouTube links are extracted inside the app. For other sites, open the page in the RJ Vibe Browser and tap the red download button once the video is playing, or set an extractor server in Download Settings.',
          'সরাসরি .mp4/.m3u8 লিংক ও YouTube ভিডিও অ্যাপের ভেতরেই ডাউনলোড হয়। অন্য সাইটের ভিডিও পেজটি RJ Vibe ব্রাউজারে খুলে ভিডিও চলার সময় লাল ডাউনলোড বাটনে চাপুন, অথবা Download Settings-এ extractor server দিন।',
        ),
        style: const TextStyle(color: Colors.white70, fontSize: 13),
      ),
      actions: [
        TextButton(
          onPressed: () {
            Navigator.pop(ctx);
            Navigator.pushNamed(context, '/download-settings');
          },
          child: Text(state.tr('Server Settings', 'সার্ভার সেটিংস')),
        ),
        ElevatedButton(
          style: ElevatedButton.styleFrom(backgroundColor: const Color(0xFFEF4444)),
          onPressed: () {
            Navigator.pop(ctx);
            state.openInAppBrowser(url);
          },
          child: Text(
            state.tr('Open in Browser', 'ব্রাউজারে খুলুন'),
            style: const TextStyle(color: Colors.white),
          ),
        ),
      ],
    ),
  );
}
