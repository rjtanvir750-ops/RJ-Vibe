import 'dart:io';

import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:open_filex/open_filex.dart';
import 'package:url_launcher/url_launcher.dart';

import '../models/app_models.dart';
import '../services/media_converter.dart';
import '../state/app_state.dart';
import '../utils/formatters.dart';

/// Tools hub — playlists, bulk queue, torrents, audio extraction, trim.
class ToolsScreen extends StatefulWidget {
  const ToolsScreen({super.key});

  @override
  State<ToolsScreen> createState() => _ToolsScreenState();
}

class _ToolsScreenState extends State<ToolsScreen> {
  final TextEditingController _playlistCtrl = TextEditingController();
  final GlobalKey _playlistKey = GlobalKey();
  List<PlaylistEntryItem> _playlist = const [];
  bool _loadingPlaylist = false;
  bool _audioMode = false;
  String? _playlistError;
  bool _batchRunning = false;
  int _batchDone = 0;

  @override
  void dispose() {
    _playlistCtrl.dispose();
    super.dispose();
  }

  Future<void> _loadPlaylist(AppState state, {bool audio = false}) async {
    final url = _playlistCtrl.text.trim();
    if (url.isEmpty) {
      showAppSnackBar(
        context,
        state.tr(
          'Paste a playlist link first.',
          'আগে প্লেলিস্ট লিংক পেস্ট করুন।',
        ),
        isError: true,
      );
      return;
    }
    setState(() {
      _loadingPlaylist = true;
      _playlistError = null;
      _playlist = const [];
      _audioMode = audio;
    });
    final items = await state.fetchPlaylist(url);
    if (!mounted) return;
    setState(() {
      _loadingPlaylist = false;
      _playlist = items;
      if (items.isEmpty) {
        _playlistError = state.tr(
          'Playlist could not be loaded. Check the link.',
          'প্লেলিস্ট লোড হয়নি। লিংকটা দেখে নিন।',
        );
      }
    });
  }

  Future<void> _downloadPlaylist(AppState state) async {
    if (_playlist.isEmpty || _batchRunning) return;
    setState(() {
      _batchRunning = true;
      _batchDone = 0;
    });
    var started = 0;
    for (final item in _playlist) {
      if (!mounted) return;
      DownloadStartOutcome outcome;
      if (_audioMode) {
        outcome = await state.startAudioDownload(
          title: item.title,
          url: item.url,
          durationSec: item.durationSec,
        );
      } else {
        outcome = await state.startDownload(
          title: item.title,
          url: item.url,
          durationSec: item.durationSec,
          quality: state.preferredQuality,
        );
      }
      if (outcome == DownloadStartOutcome.started) started++;
      if (!mounted) return;
      setState(() => _batchDone++);
    }
    if (!mounted) return;
    setState(() => _batchRunning = false);
    showAppSnackBar(
      context,
      state.tr(
        '$started of ${_playlist.length} added to the download queue.',
        '${_playlist.length}টির মধ্যে $startedটি ডাউনলোড কিউতে যোগ হয়েছে।',
      ),
    );
  }

  void _openDownloads() {
    Navigator.pop(context);
    AppStateScope.of(context).setTab(1);
  }

  @override
  Widget build(BuildContext context) {
    final state = AppStateScope.of(context);
    final offline = state.downloads
        .where(
          (d) =>
              d.status == DownloadStatus.completed && _isVideoFormat(d.format),
        )
        .toList();

    return Scaffold(
      appBar: AppBar(
        backgroundColor: const Color(0xFF131317),
        elevation: 0,
        title: Text(
          state.tr('Tools', 'টুলস'),
          style: const TextStyle(fontWeight: FontWeight.bold),
        ),
        actions: [
          TextButton.icon(
            onPressed: _openDownloads,
            icon: const Icon(Icons.download_rounded, size: 18),
            label: Text(state.tr('Downloads', 'ডাউনলোড')),
            style: TextButton.styleFrom(
              foregroundColor: const Color(0xFFEF4444),
            ),
          ),
          TextButton.icon(
            onPressed: _openDownloads,
            icon: const Icon(Icons.downloading_rounded, size: 18),
            label: Text(state.tr('Queue', 'কিউ')),
            style: TextButton.styleFrom(
              foregroundColor: const Color(0xFFEF4444),
            ),
          ),
        ],
      ),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(16, 8, 16, 110),
        children: [
          Row(
            children: [
              Expanded(
                child: _toolCard(
                  context,
                  icon: Icons.playlist_play_rounded,
                  color: const Color(0xFFF87171),
                  title: state.tr('Videos Playlist', 'ভিডিও প্লেলিস্ট'),
                  subtitle: state.tr(
                    'Queue & play video lists',
                    'ভিডিও লিস্ট কিউ ও প্লে',
                  ),
                  highlight: true,
                  onTap: () => _scrollToPlaylist(audio: false),
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: _toolCard(
                  context,
                  icon: Icons.queue_music_rounded,
                  color: const Color(0xFFA78BFA),
                  title: state.tr('Music Playlist', 'মিউজিক প্লেলিস্ট'),
                  subtitle: state.tr(
                    'Audio only downloads',
                    'শুধু অডিও ডাউনলোড',
                  ),
                  onTap: () => _scrollToPlaylist(audio: true),
                ),
              ),
            ],
          ),
          const SizedBox(height: 12),
          Row(
            children: [
              Expanded(
                child: _toolCard(
                  context,
                  icon: Icons.checklist_rounded,
                  color: const Color(0xFF38BDF8),
                  title: state.tr('Bulk Download', 'বাল্ক ডাউনলোড'),
                  subtitle: state.tr(
                    'Multi-link batch saver',
                    'একসাথে অনেক লিংক',
                  ),
                  onTap: () => _openBulkSheet(context, state),
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: _toolCard(
                  context,
                  icon: Icons.download_for_offline_rounded,
                  color: const Color(0xFFFBBF24),
                  title: state.tr('.torrent Download', '.টরেন্ট ডাউনলোড'),
                  subtitle: state.tr(
                    'Magnet & .torrent files',
                    'ম্যাগনেট ও টরেন্ট ফাইল',
                  ),
                  onTap: () => _openTorrentSheet(context, state),
                ),
              ),
            ],
          ),
          const SizedBox(height: 12),
          Row(
            children: [
              Expanded(
                child: _toolCard(
                  context,
                  icon: Icons.audio_file_rounded,
                  color: const Color(0xFF34D399),
                  title: state.tr('Video to Audio', 'ভিডিও থেকে অডিও'),
                  subtitle: state.tr(
                    'MP3 / M4A from downloads',
                    'ডাউনলোড থেকে MP3 / M4A',
                  ),
                  onTap: () => Navigator.push(
                    context,
                    MaterialPageRoute(
                      builder: (_) => const _AudioExtractScreen(),
                    ),
                  ),
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: _toolCard(
                  context,
                  icon: Icons.content_cut_rounded,
                  color: const Color(0xFFF472B6),
                  title: state.tr('Trim & Cut', 'ট্রিম ও কাট'),
                  subtitle: state.tr('Cut video & audio', 'ভিডিও/অডিও কাটুন'),
                  onTap: () => Navigator.push(
                    context,
                    MaterialPageRoute(builder: (_) => const _TrimScreen()),
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 22),

          // Playlist loader
          Container(
            key: _playlistKey,
            padding: const EdgeInsets.all(14),
            decoration: BoxDecoration(
              color: const Color(0xFF1A1A20),
              borderRadius: BorderRadius.circular(16),
              border: Border.all(color: Colors.white10),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Expanded(
                      child: Text(
                        _audioMode
                            ? state.tr(
                                'Download Music Playlist',
                                'মিউজিক প্লেলিস্ট ডাউনলোড',
                              )
                            : state.tr(
                                'Download Videos Playlist',
                                'ভিডিও প্লেলিস্ট ডাউনলোড',
                              ),
                        style: const TextStyle(
                          fontSize: 16,
                          fontWeight: FontWeight.bold,
                        ),
                      ),
                    ),
                    if (_audioMode)
                      Chip(
                        label: Text(
                          state.tr('Audio', 'অডিও'),
                          style: const TextStyle(fontSize: 11),
                        ),
                        backgroundColor: const Color(0xFF27272E),
                      ),
                  ],
                ),
                const SizedBox(height: 10),
                TextField(
                  controller: _playlistCtrl,
                  keyboardType: TextInputType.url,
                  decoration: InputDecoration(
                    hintText: state.tr(
                      'Paste YouTube / supported playlist URL...',
                      'ইউটিউব / সাপোর্টেড প্লেলিস্ট URL পেস্ট করুন...',
                    ),
                    prefixIcon: const Icon(Icons.link_rounded, size: 20),
                    suffixIcon: IconButton(
                      tooltip: state.tr('Clear', 'মুছুন'),
                      icon: const Icon(Icons.close, size: 18),
                      onPressed: () => setState(() {
                        _playlistCtrl.clear();
                        _playlist = const [];
                        _playlistError = null;
                      }),
                    ),
                    filled: true,
                    fillColor: const Color(0xFF202027),
                    border: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(12),
                      borderSide: BorderSide.none,
                    ),
                  ),
                  onSubmitted: (_) => _loadPlaylist(state, audio: _audioMode),
                ),
                const SizedBox(height: 12),
                SizedBox(
                  width: double.infinity,
                  child: ElevatedButton(
                    onPressed: _loadingPlaylist
                        ? null
                        : () => _loadPlaylist(state, audio: _audioMode),
                    style: ElevatedButton.styleFrom(
                      backgroundColor: const Color(0xFF27272E),
                      padding: const EdgeInsets.symmetric(vertical: 14),
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(12),
                      ),
                    ),
                    child: _loadingPlaylist
                        ? const SizedBox(
                            height: 18,
                            width: 18,
                            child: CircularProgressIndicator(strokeWidth: 2),
                          )
                        : Text(
                            state.tr('Load Playlist', 'প্লেলিস্ট লোড করুন'),
                            style: const TextStyle(fontWeight: FontWeight.bold),
                          ),
                  ),
                ),
                if (_playlistError != null) ...[
                  const SizedBox(height: 10),
                  Text(
                    _playlistError!,
                    style: const TextStyle(
                      color: Color(0xFFF87171),
                      fontSize: 12,
                    ),
                  ),
                ],
                if (_playlist.isNotEmpty) ...[
                  const SizedBox(height: 14),
                  Row(
                    children: [
                      Expanded(
                        child: Text(
                          '${_playlist.length} ${state.tr('items', 'টি আইটেম')}',
                          style: const TextStyle(
                            color: Colors.grey,
                            fontSize: 12,
                          ),
                        ),
                      ),
                      if (_batchRunning)
                        Text(
                          '$_batchDone/${_playlist.length}',
                          style: const TextStyle(
                            color: Colors.grey,
                            fontSize: 12,
                          ),
                        ),
                    ],
                  ),
                  const SizedBox(height: 8),
                  SizedBox(
                    width: double.infinity,
                    child: ElevatedButton.icon(
                      onPressed: _batchRunning
                          ? null
                          : () => _downloadPlaylist(state),
                      icon: const Icon(Icons.download_rounded, size: 18),
                      label: Text(
                        _batchRunning
                            ? state.tr(
                                'Adding to queue...',
                                'কিউতে যোগ হচ্ছে...',
                              )
                            : state.tr('Download all', 'সব ডাউনলোড'),
                      ),
                      style: ElevatedButton.styleFrom(
                        backgroundColor: const Color(0xFFEF4444),
                        foregroundColor: Colors.white,
                        padding: const EdgeInsets.symmetric(vertical: 12),
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(12),
                        ),
                      ),
                    ),
                  ),
                ],
              ],
            ),
          ),
          if (_playlist.isNotEmpty)
            Padding(
              padding: const EdgeInsets.only(top: 12),
              child: Column(
                children: _playlist
                    .take(30)
                    .map((e) => _playlistTile(e))
                    .toList(),
              ),
            ),

          const SizedBox(height: 24),
          Text(
            state.tr('Offline Video Playlist', 'অফলাইন ভিডিও প্লেলিস্ট'),
            style: const TextStyle(fontSize: 16, fontWeight: FontWeight.bold),
          ),
          const SizedBox(height: 8),
          if (offline.isEmpty)
            Text(
              state.tr(
                'No downloaded files yet',
                'এখনো কোনো ডাউনলোড করা ফাইল নেই',
              ),
              style: const TextStyle(color: Colors.grey, fontSize: 13),
            )
          else
            ...offline
                .take(20)
                .map(
                  (t) => ListTile(
                    contentPadding: EdgeInsets.zero,
                    leading: const Icon(
                      Icons.play_circle_outline,
                      color: Color(0xFFEF4444),
                    ),
                    title: Text(
                      t.title,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                    subtitle: Text(
                      '${t.format} • ${formatBytes(t.totalBytes)}',
                      style: const TextStyle(fontSize: 12),
                    ),
                    onTap: () => Navigator.pushNamed(
                      context,
                      '/player',
                      arguments: PlayerRouteArgs(
                        title: t.title,
                        url: t.filePath,
                        thumbnailAsset: t.thumbnailAsset,
                        durationSec: t.durationSec,
                        isLocalFile: true,
                      ),
                    ),
                  ),
                ),

          const SizedBox(height: 24),
          Text(
            state.tr('More Utilities', 'আরও ইউটিলিটি'),
            style: const TextStyle(fontSize: 16, fontWeight: FontWeight.bold),
          ),
          const SizedBox(height: 10),
          Row(
            children: [
              Expanded(
                child: _utility(
                  context,
                  icon: Icons.image_rounded,
                  label: state.tr('Status Saver', 'স্ট্যাটাস সেভার'),
                  onTap: () => Navigator.pushNamed(context, '/status-saver'),
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: _utility(
                  context,
                  icon: Icons.lock_rounded,
                  label: state.tr('Private Vault', 'প্রাইভেট ভল্ট'),
                  onTap: () => Navigator.pushNamed(context, '/vault'),
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: _utility(
                  context,
                  icon: Icons.delete_outline_rounded,
                  label: state.tr('Recycle Bin', 'রিসাইকেল বিন'),
                  onTap: () => Navigator.pushNamed(context, '/trash'),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }

  void _scrollToPlaylist({required bool audio}) {
    setState(() => _audioMode = audio);
    WidgetsBinding.instance.addPostFrameCallback((_) {
      final ctx = _playlistKey.currentContext;
      if (ctx != null) {
        Scrollable.ensureVisible(
          ctx,
          duration: const Duration(milliseconds: 350),
          curve: Curves.easeOut,
        );
      }
    });
  }

  Widget _playlistTile(PlaylistEntryItem e) {
    return ListTile(
      contentPadding: const EdgeInsets.symmetric(horizontal: 4),
      leading: ClipRRect(
        borderRadius: BorderRadius.circular(6),
        child: SizedBox(
          width: 76,
          height: 44,
          child: e.thumbnailUrl.isEmpty
              ? Container(color: const Color(0xFF27272E))
              : Image.network(
                  e.thumbnailUrl,
                  fit: BoxFit.cover,
                  errorBuilder: (c, err, st) =>
                      Container(color: const Color(0xFF27272E)),
                ),
        ),
      ),
      title: Text(
        e.title,
        maxLines: 2,
        overflow: TextOverflow.ellipsis,
        style: const TextStyle(fontSize: 13),
      ),
      subtitle: Text(
        [
          if (e.uploader.isNotEmpty) e.uploader,
          if (e.durationSec > 0) formatDuration(e.durationSec),
        ].join(' • '),
        style: const TextStyle(fontSize: 11, color: Colors.grey),
      ),
      trailing: Icon(Icons.play_arrow_rounded, color: Colors.grey.shade400),
      onTap: () => Navigator.pushNamed(
        context,
        '/player',
        arguments: PlayerRouteArgs(
          title: e.title,
          url: e.url,
          durationSec: e.durationSec,
        ),
      ),
    );
  }

  Widget _toolCard(
    BuildContext context, {
    required IconData icon,
    required Color color,
    required String title,
    required String subtitle,
    required VoidCallback onTap,
    bool highlight = false,
  }) {
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(16),
      child: Container(
        padding: const EdgeInsets.all(14),
        decoration: BoxDecoration(
          color: const Color(0xFF1A1A20),
          borderRadius: BorderRadius.circular(16),
          border: Border.all(
            color: highlight ? const Color(0xFFF87171) : Colors.white10,
            width: highlight ? 1.4 : 1,
          ),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Container(
              padding: const EdgeInsets.all(9),
              decoration: BoxDecoration(
                color: color,
                borderRadius: BorderRadius.circular(10),
              ),
              child: Icon(icon, size: 20, color: Colors.black),
            ),
            const SizedBox(height: 12),
            Text(
              title,
              style: const TextStyle(
                fontSize: 14.5,
                fontWeight: FontWeight.bold,
              ),
            ),
            const SizedBox(height: 3),
            Text(
              subtitle,
              style: const TextStyle(
                fontSize: 11.5,
                color: Colors.grey,
                height: 1.2,
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _utility(
    BuildContext context, {
    required IconData icon,
    required String label,
    required VoidCallback onTap,
  }) {
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(14),
      child: Container(
        padding: const EdgeInsets.symmetric(vertical: 16, horizontal: 6),
        decoration: BoxDecoration(
          color: const Color(0xFF1A1A20),
          borderRadius: BorderRadius.circular(14),
          border: Border.all(color: Colors.white10),
        ),
        child: Column(
          children: [
            CircleAvatar(
              radius: 18,
              backgroundColor: const Color(0xFF2A1A1D),
              child: Icon(icon, size: 18, color: const Color(0xFFF87171)),
            ),
            const SizedBox(height: 8),
            Text(
              label,
              textAlign: TextAlign.center,
              maxLines: 2,
              style: const TextStyle(
                fontSize: 11.5,
                fontWeight: FontWeight.w600,
              ),
            ),
          ],
        ),
      ),
    );
  }

  void _openBulkSheet(BuildContext context, AppState state) {
    showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      backgroundColor: const Color(0xFF1A1A20),
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
      ),
      builder: (ctx) => Padding(
        padding: EdgeInsets.only(
          left: 16,
          right: 16,
          top: 16,
          bottom: MediaQuery.of(ctx).viewInsets.bottom + 16,
        ),
        child: _BulkDownloadSheet(state: state),
      ),
    );
  }

  void _openTorrentSheet(BuildContext context, AppState state) {
    showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      backgroundColor: const Color(0xFF1A1A20),
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
      ),
      builder: (ctx) => Padding(
        padding: EdgeInsets.only(
          left: 16,
          right: 16,
          top: 16,
          bottom: MediaQuery.of(ctx).viewInsets.bottom + 16,
        ),
        child: _TorrentSheet(state: state),
      ),
    );
  }
}

class _BulkDownloadSheet extends StatefulWidget {
  const _BulkDownloadSheet({required this.state});

  final AppState state;

  @override
  State<_BulkDownloadSheet> createState() => _BulkDownloadSheetState();
}

class _BulkDownloadSheetState extends State<_BulkDownloadSheet> {
  final TextEditingController _ctrl = TextEditingController();
  bool _running = false;

  @override
  void dispose() {
    _ctrl.dispose();
    super.dispose();
  }

  Future<void> _start() async {
    final lines = _ctrl.text
        .split(RegExp(r'[\n\s]+'))
        .map((e) => e.trim())
        .where((e) => e.startsWith('http'))
        .toSet()
        .toList();
    if (lines.isEmpty) {
      showAppSnackBar(
        context,
        widget.state.tr('Paste at least one link.', 'অন্তত একটা লিংক দিন।'),
        isError: true,
      );
      return;
    }
    setState(() => _running = true);
    var started = 0;
    for (final url in lines) {
      final outcome = await widget.state.startDownload(
        title: url,
        url: url,
        quality: widget.state.preferredQuality,
      );
      if (outcome == DownloadStartOutcome.started) started++;
    }
    if (!mounted) return;
    final messenger = ScaffoldMessenger.of(context);
    setState(() => _running = false);
    Navigator.pop(context);
    messenger.showSnackBar(
      SnackBar(
        content: Text(
          widget.state.tr(
            '$started links added to the queue.',
            '$startedটি লিংক কিউতে যোগ হয়েছে।',
          ),
        ),
        backgroundColor: const Color(0xFF27272E),
        behavior: SnackBarBehavior.floating,
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          widget.state.tr('Bulk Download', 'বাল্ক ডাউনলোড'),
          style: const TextStyle(fontSize: 18, fontWeight: FontWeight.bold),
        ),
        const SizedBox(height: 6),
        Text(
          widget.state.tr(
            'One link per line — every supported site works.',
            'প্রতি লাইনে একটা লিংক — সব সাপোর্টেড সাইট চলবে।',
          ),
          style: const TextStyle(color: Colors.grey, fontSize: 12),
        ),
        const SizedBox(height: 12),
        TextField(
          controller: _ctrl,
          keyboardType: TextInputType.multiline,
          maxLines: 6,
          minLines: 4,
          decoration: InputDecoration(
            hintText: 'https://...\nhttps://...',
            filled: true,
            fillColor: const Color(0xFF202027),
            border: OutlineInputBorder(
              borderRadius: BorderRadius.circular(12),
              borderSide: BorderSide.none,
            ),
          ),
        ),
        const SizedBox(height: 12),
        SizedBox(
          width: double.infinity,
          child: ElevatedButton.icon(
            onPressed: _running ? null : _start,
            icon: const Icon(Icons.download_rounded, size: 18),
            label: Text(
              _running
                  ? widget.state.tr('Adding...', 'যোগ হচ্ছে...')
                  : widget.state.tr('Start download', 'ডাউনলোড শুরু'),
            ),
            style: ElevatedButton.styleFrom(
              backgroundColor: const Color(0xFFEF4444),
              foregroundColor: Colors.white,
              padding: const EdgeInsets.symmetric(vertical: 14),
            ),
          ),
        ),
      ],
    );
  }
}

class _TorrentSheet extends StatefulWidget {
  const _TorrentSheet({required this.state});

  final AppState state;

  @override
  State<_TorrentSheet> createState() => _TorrentSheetState();
}

class _TorrentSheetState extends State<_TorrentSheet> {
  final TextEditingController _ctrl = TextEditingController();
  bool _busy = false;

  @override
  void dispose() {
    _ctrl.dispose();
    super.dispose();
  }

  Future<void> _handle() async {
    final value = _ctrl.text.trim();
    if (value.isEmpty) return;
    final state = widget.state;
    setState(() => _busy = true);
    try {
      if (value.startsWith('magnet:')) {
        final ok = await launchUrl(
          Uri.parse(value),
          mode: LaunchMode.externalApplication,
        );
        if (!ok) throw Exception('no app');
      } else if (value.startsWith('http')) {
        final dir = await state.downloadsDirectory();
        final torrentDir = Directory('${dir.path}/torrents');
        await torrentDir.create(recursive: true);
        final name = value.split('/').last.split('?').first;
        final path =
            '${torrentDir.path}/${name.isEmpty ? 'file.torrent' : name}';
        await Dio().download(value, path);
        await OpenFilex.open(path, type: 'application/x-bittorrent');
      } else {
        throw Exception('bad link');
      }
      if (!mounted) return;
      Navigator.pop(context);
      showAppSnackBar(
        context,
        state.tr(
          'Opened in your torrent app.',
          'আপনার টরেন্ট অ্যাপে খোলা হয়েছে।',
        ),
      );
    } catch (_) {
      if (!mounted) return;
      showAppSnackBar(
        context,
        state.tr(
          'No torrent app could handle it. Install one from Play Store.',
          'টরেন্ট অ্যাপ পাওয়া যায়নি। Play Store থেকে ইনস্টল করুন।',
        ),
        isError: true,
      );
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          widget.state.tr('.torrent Download', '.টরেন্ট ডাউনলোড'),
          style: const TextStyle(fontSize: 18, fontWeight: FontWeight.bold),
        ),
        const SizedBox(height: 6),
        Text(
          widget.state.tr(
            'Magnet link or .torrent URL. It opens in your installed torrent client (BitTorrent/uTorrent/Flud).',
            'ম্যাগনেট লিংক বা .টরেন্ট URL। আপনার ইনস্টল করা টরেন্ট অ্যাপে (BitTorrent/uTorrent/Flud) খুলবে।',
          ),
          style: const TextStyle(color: Colors.grey, fontSize: 12),
        ),
        const SizedBox(height: 12),
        TextField(
          controller: _ctrl,
          keyboardType: TextInputType.url,
          maxLines: 3,
          minLines: 1,
          decoration: InputDecoration(
            hintText: 'magnet:?xt=...  /  https://.../file.torrent',
            filled: true,
            fillColor: const Color(0xFF202027),
            border: OutlineInputBorder(
              borderRadius: BorderRadius.circular(12),
              borderSide: BorderSide.none,
            ),
          ),
        ),
        const SizedBox(height: 12),
        SizedBox(
          width: double.infinity,
          child: ElevatedButton.icon(
            onPressed: _busy ? null : _handle,
            icon: const Icon(Icons.download_for_offline_rounded, size: 18),
            label: Text(
              _busy
                  ? widget.state.tr('Opening...', 'খোলা হচ্ছে...')
                  : widget.state.tr('Open torrent', 'টরেন্ট খুলুন'),
            ),
            style: ElevatedButton.styleFrom(
              backgroundColor: const Color(0xFFEF4444),
              foregroundColor: Colors.white,
              padding: const EdgeInsets.symmetric(vertical: 14),
            ),
          ),
        ),
      ],
    );
  }
}

class _AudioExtractScreen extends StatefulWidget {
  const _AudioExtractScreen();

  @override
  State<_AudioExtractScreen> createState() => _AudioExtractScreenState();
}

class _AudioExtractScreenState extends State<_AudioExtractScreen> {
  final Set<String> _selected = {};
  bool _busy = false;
  final MediaConverter _converter = MediaConverter();

  @override
  Widget build(BuildContext context) {
    final state = AppStateScope.of(context);
    final completed = state.downloads
        .where((d) => d.status == DownloadStatus.completed)
        .where((d) => _isVideoFormat(d.format))
        .toList();

    return Scaffold(
      appBar: AppBar(
        backgroundColor: const Color(0xFF131317),
        title: Text(state.tr('Video to Audio', 'ভিডিও থেকে অডিও')),
      ),
      body: completed.isEmpty
          ? Center(
              child: Padding(
                padding: const EdgeInsets.all(24),
                child: Text(
                  state.tr(
                    'Download a video first, then convert it here.',
                    'আগে একটা ভিডিও ডাউনলোড করুন, তারপর এখানে কনভার্ট করুন।',
                  ),
                  textAlign: TextAlign.center,
                  style: const TextStyle(color: Colors.grey),
                ),
              ),
            )
          : ListView(
              padding: const EdgeInsets.fromLTRB(12, 8, 12, 110),
              children: [
                for (final t in completed)
                  CheckboxListTile(
                    value: _selected.contains(t.id),
                    onChanged: _busy
                        ? null
                        : (v) => setState(() {
                            if (v == true) {
                              _selected.add(t.id);
                            } else {
                              _selected.remove(t.id);
                            }
                          }),
                    title: Text(
                      t.title,
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                    ),
                    subtitle: Text(
                      '${t.format} • ${formatBytes(t.totalBytes)}',
                      style: const TextStyle(fontSize: 12),
                    ),
                    activeColor: const Color(0xFFEF4444),
                  ),
              ],
            ),
      bottomNavigationBar: completed.isEmpty
          ? null
          : SafeArea(
              child: Padding(
                padding: const EdgeInsets.fromLTRB(16, 8, 16, 12),
                child: ElevatedButton.icon(
                  onPressed: _busy || _selected.isEmpty
                      ? null
                      : () => _convert(state),
                  icon: _busy
                      ? const SizedBox(
                          height: 16,
                          width: 16,
                          child: CircularProgressIndicator(strokeWidth: 2),
                        )
                      : const Icon(Icons.audio_file_rounded, size: 18),
                  label: Text(
                    state.tr('Convert selected', 'সিলেক্টেড কনভার্ট'),
                  ),
                  style: ElevatedButton.styleFrom(
                    backgroundColor: const Color(0xFFEF4444),
                    foregroundColor: Colors.white,
                    minimumSize: const Size.fromHeight(48),
                  ),
                ),
              ),
            ),
    );
  }

  Future<void> _convert(AppState state) async {
    setState(() => _busy = true);
    var ok = 0;
    for (final id in _selected.toList()) {
      final matches = state.downloads.where((d) => d.id == id);
      if (matches.isEmpty) continue;
      final task = matches.first;
      final result = await _converter.extractAudio(
        task.filePath,
        task.filePath.replaceAll(RegExp(r'\.[^.]+$'), '') + '_audio',
      );
      if (result != null) ok++;
    }
    if (!mounted) return;
    setState(() => _busy = false);
    showAppSnackBar(
      context,
      state.tr('$ok audio file(s) saved.', '$okটি অডিও ফাইল সেভ হয়েছে।'),
    );
  }
}

class _TrimScreen extends StatefulWidget {
  const _TrimScreen();

  @override
  State<_TrimScreen> createState() => _TrimScreenState();
}

class _TrimScreenState extends State<_TrimScreen> {
  final MediaConverter _converter = MediaConverter();
  String? _selectedId;
  bool _busy = false;

  @override
  Widget build(BuildContext context) {
    final state = AppStateScope.of(context);
    final completed = state.downloads
        .where((d) => d.status == DownloadStatus.completed)
        .toList();
    final selectedMatches = completed
        .where((d) => d.id == _selectedId)
        .toList();
    final selected = selectedMatches.isEmpty ? null : selectedMatches.first;

    return Scaffold(
      appBar: AppBar(
        backgroundColor: const Color(0xFF131317),
        title: Text(state.tr('Trim & Cut', 'ট্রিম ও কাট')),
      ),
      body: completed.isEmpty
          ? Center(
              child: Padding(
                padding: const EdgeInsets.all(24),
                child: Text(
                  state.tr(
                    'Download a video or audio file first.',
                    'আগে একটা ভিডিও বা অডিও ফাইল ডাউনলোড করুন।',
                  ),
                  textAlign: TextAlign.center,
                  style: const TextStyle(color: Colors.grey),
                ),
              ),
            )
          : ListView(
              padding: const EdgeInsets.fromLTRB(12, 8, 12, 24),
              children: [
                for (final t in completed)
                  ListTile(
                    selected: t.id == _selectedId,
                    leading: const Icon(Icons.movie_rounded),
                    title: Text(
                      t.title,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                    subtitle: Text(
                      t.format,
                      style: const TextStyle(fontSize: 12),
                    ),
                    onTap: () => setState(() => _selectedId = t.id),
                  ),
                if (selected != null) ...[
                  const SizedBox(height: 12),
                  _TrimPanel(
                    key: ValueKey(selected.id),
                    state: state,
                    filePath: selected.filePath,
                    durationSec: selected.durationSec > 0
                        ? selected.durationSec
                        : _estimateDuration(selected.totalBytes),
                    busy: _busy,
                    onTrim: (start, end) async {
                      setState(() => _busy = true);
                      final out = await _converter.trimFile(
                        selected.filePath,
                        start,
                        end,
                      );
                      if (!mounted) return;
                      setState(() => _busy = false);
                      showAppSnackBar(
                        context,
                        out != null
                            ? state.tr(
                                'Trimmed successfully.',
                                'সফলভাবে ট্রিম হয়েছে।',
                              )
                            : state.tr('Trim failed.', 'ট্রিম হয়নি।'),
                        isError: out == null,
                      );
                    },
                  ),
                ],
              ],
            ),
    );
  }

  int _estimateDuration(int bytes) {
    // Rough 1.5 Mbps video: used only when the task has no duration.
    final sec = (bytes * 8 / 1500000).round();
    return sec > 1 ? sec : 60;
  }
}

class _TrimPanel extends StatefulWidget {
  const _TrimPanel({
    super.key,
    required this.state,
    required this.filePath,
    required this.durationSec,
    required this.busy,
    required this.onTrim,
  });

  final AppState state;
  final String filePath;
  final int durationSec;
  final bool busy;
  final Future<void> Function(int start, int end) onTrim;

  @override
  State<_TrimPanel> createState() => _TrimPanelState();
}

class _TrimPanelState extends State<_TrimPanel> {
  late RangeValues _range = RangeValues(
    0,
    widget.durationSec.toDouble().clamp(1.0, 86400.0).toDouble(),
  );

  @override
  Widget build(BuildContext context) {
    final max = widget.durationSec.toDouble().clamp(1.0, 86400.0).toDouble();
    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: const Color(0xFF1A1A20),
        borderRadius: BorderRadius.circular(16),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            '${formatDuration(_range.start.round())} — ${formatDuration(_range.end.round())}',
            style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 15),
          ),
          RangeSlider(
            values: _range,
            min: 0,
            max: max,
            activeColor: const Color(0xFFEF4444),
            onChanged: widget.busy ? null : (v) => setState(() => _range = v),
          ),
          SizedBox(
            width: double.infinity,
            child: ElevatedButton.icon(
              onPressed: widget.busy
                  ? null
                  : () =>
                        widget.onTrim(_range.start.round(), _range.end.round()),
              icon: const Icon(Icons.content_cut_rounded, size: 18),
              label: Text(widget.state.tr('Cut this range', 'এই অংশ কাটুন')),
              style: ElevatedButton.styleFrom(
                backgroundColor: const Color(0xFFEF4444),
                foregroundColor: Colors.white,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

bool _isVideoFormat(String format) {
  final f = format.toLowerCase();
  return f == 'mp4' ||
      f == 'ts' ||
      f == 'webm' ||
      f == 'm4v' ||
      f == 'mov' ||
      f == 'mkv' ||
      f == '3gp';
}
