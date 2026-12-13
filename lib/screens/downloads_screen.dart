import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:open_filex/open_filex.dart';

import '../models/app_models.dart';
import '../state/app_state.dart';
import '../utils/formatters.dart';
import '../widgets/download_sheet.dart';

class DownloadsScreen extends StatefulWidget {
  const DownloadsScreen({super.key});

  @override
  State<DownloadsScreen> createState() => _DownloadsScreenState();
}

class _DownloadsScreenState extends State<DownloadsScreen> {
  String _filter = 'all';
  final TextEditingController _urlController = TextEditingController();

  @override
  void dispose() {
    _urlController.dispose();
    super.dispose();
  }

  void _startDownloadFromUrl(BuildContext context, String rawUrl) {
    final url = rawUrl.trim();
    if (url.isEmpty) return;
    final uri = Uri.tryParse(url);
    final rawName = (uri != null && uri.pathSegments.isNotEmpty)
        ? uri.pathSegments.last.split('.').first
        : 'RJ_Media';
    showDownloadOptionsSheet(
      context,
      title: rawName.isEmpty ? 'RJ_Media' : rawName,
      url: url,
    );
  }

  void _triggerQuickUrlDownload(BuildContext context) {
    _startDownloadFromUrl(context, _urlController.text);
    _urlController.clear();
  }

  Future<void> _showAddLinkDialog(BuildContext context, AppState state) async {
    final ctrl = TextEditingController();
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dctx) => AlertDialog(
        backgroundColor: const Color(0xFF1F1F24),
        title: Text(
          state.tr('Add a link to download', 'ডাউনলোডের লিংক যোগ করুন'),
        ),
        content: TextField(
          controller: ctrl,
          autofocus: true,
          decoration: InputDecoration(
            hintText: state.tr(
              'Paste a video or page link...',
              'ভিডিও বা পেজের লিংক পেস্ট করুন...',
            ),
            prefixIcon: const Icon(Icons.link, color: Color(0xFFEF4444)),
          ),
          onSubmitted: (_) => Navigator.pop(dctx, true),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dctx, false),
            child: Text(state.tr('Cancel', 'বাতিল')),
          ),
          TextButton(
            onPressed: () => Navigator.pop(dctx, true),
            child: Text(
              state.tr('Download', 'ডাউনলোড'),
              style: const TextStyle(color: Color(0xFFEF4444)),
            ),
          ),
        ],
      ),
    );
    final raw = ctrl.text;
    ctrl.dispose();
    if (confirmed == true && mounted) {
      _startDownloadFromUrl(context, raw);
    }
  }

  @override
  Widget build(BuildContext context) {
    final state = AppStateScope.of(context);
    final visibleDownloads = state.downloads.where((d) {
      if (d.isPrivate) return false;
      if (_filter == 'active') {
        return d.status == DownloadStatus.downloading ||
            d.status == DownloadStatus.queued;
      }
      if (_filter == 'completed') {
        return d.status == DownloadStatus.completed;
      }
      return true;
    }).toList();

    final usedBytes = state.totalStorageUsedBytes;
    const quotaBytes = 64 * 1024 * 1024 * 1024;
    final pct = (usedBytes / quotaBytes).clamp(0.0, 1.0);

    return Scaffold(
      appBar: AppBar(
        backgroundColor: const Color(0xFF131317),
        title: Text(
          state.tr('My Files', 'আমার ফাইল'),
          style: const TextStyle(fontWeight: FontWeight.bold),
        ),
        actions: [
          IconButton(
            tooltip: state.tr('Private Vault', 'প্রাইভেট ভল্ট'),
            icon: const Icon(Icons.lock_outline),
            onPressed: () => Navigator.pushNamed(context, '/vault'),
          ),
          IconButton(
            tooltip: state.tr('Download Settings', 'ডাউনলোড সেটিংস'),
            icon: const Icon(Icons.settings_outlined),
            onPressed: () => Navigator.pushNamed(context, '/download-settings'),
          ),
        ],
      ),
      floatingActionButton: Padding(
        padding: const EdgeInsets.only(bottom: 84),
        child: FloatingActionButton.extended(
          heroTag: 'downloadsAddFab',
          onPressed: () => _showAddLinkDialog(context, state),
          backgroundColor: const Color(0xFFEF4444),
          icon: const Icon(Icons.add, color: Colors.white),
          label: Text(
            state.tr('Add', 'যোগ করুন'),
            style: const TextStyle(
              color: Colors.white,
              fontWeight: FontWeight.bold,
            ),
          ),
        ),
      ),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(16, 8, 16, 110),
        children: [
          Text(
            state.tr(
              'Offline videos, music & saved items',
              'অফলাইন ভিডিও, মিউজিক ও সেভ করা আইটেম',
            ),
            style: const TextStyle(color: Colors.grey, fontSize: 13),
          ),
          const SizedBox(height: 14),
          _myFilesCard(
            context,
            icon: Icons.bookmark_outline,
            gradient: const LinearGradient(
              colors: [Color(0xFFEF4444), Color(0xFFEC4899)],
            ),
            title: state.tr('Watch later', 'পরে দেখুন'),
            subtitle: state.tr(
              'Saved videos to watch anytime',
              'যেকোনো সময় দেখার জন্য সেভ করা ভিডিও',
            ),
            onTap: () => setState(() => _filter = 'watch_later'),
          ),
          _myFilesCard(
            context,
            icon: Icons.history,
            color: const Color(0xFF3A151C),
            title: state.tr('Watch History', 'দেখার ইতিহাস'),
            subtitle: state.tr(
              'Recently watched videos & resume points',
              'সাম্প্রতিক দেখা ভিডিও ও resume পয়েন্ট',
            ),
            onTap: () => setState(() => _filter = 'history'),
          ),

          // Storage Card
          Container(
            padding: const EdgeInsets.all(14),
            decoration: BoxDecoration(
              color: const Color(0xFF1F1F24),
              borderRadius: BorderRadius.circular(14),
              border: Border.all(color: Colors.white10),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    Text(
                      '${state.tr('Storage Used', 'ব্যবহৃত স্টোরেজ')}: ${formatBytes(usedBytes)} / 64 GB',
                      style: const TextStyle(
                        fontSize: 13,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                    Text(
                      '${(pct * 100).toStringAsFixed(1)}%',
                      style: const TextStyle(
                        color: Color(0xFFEF4444),
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 8),
                LinearProgressIndicator(
                  value: pct,
                  color: const Color(0xFFEF4444),
                  backgroundColor: Colors.white10,
                ),
              ],
            ),
          ),
          const SizedBox(height: 12),

          // Paste URL to download
          Row(
            children: [
              Expanded(
                child: TextField(
                  controller: _urlController,
                  onSubmitted: (_) => _triggerQuickUrlDownload(context),
                  decoration: InputDecoration(
                    hintText: state.tr(
                      'Paste direct .mp4 / .mp3 URL...',
                      'সরাসরি .mp4 / .mp3 লিংক দিন...',
                    ),
                    prefixIcon: const Icon(
                      Icons.link,
                      color: Color(0xFFEF4444),
                    ),
                    filled: true,
                    fillColor: const Color(0xFF1F1F24),
                    contentPadding: const EdgeInsets.symmetric(
                      horizontal: 14,
                      vertical: 12,
                    ),
                    border: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(14),
                      borderSide: BorderSide.none,
                    ),
                  ),
                ),
              ),
              const SizedBox(width: 8),
              SizedBox(
                height: 48,
                child: ElevatedButton(
                  style: ElevatedButton.styleFrom(
                    backgroundColor: const Color(0xFFEF4444),
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(14),
                    ),
                  ),
                  onPressed: () => _triggerQuickUrlDownload(context),
                  child: const Icon(
                    Icons.download_rounded,
                    color: Colors.white,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 12),

          // Filter Chips
          SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            child: Row(
              children: [
                _filterChip('all', state.tr('All', 'সব')),
                const SizedBox(width: 8),
                _filterChip('active', state.tr('Active', 'চলমান')),
                const SizedBox(width: 8),
                _filterChip('completed', state.tr('Completed', 'সম্পন্ন')),
                const SizedBox(width: 8),
                _filterChip(
                  'watch_later',
                  '${state.tr('Watch Later', 'পরে দেখুন')} (${state.watchLater.length})',
                ),
                const SizedBox(width: 8),
                _filterChip(
                  'history',
                  '${state.tr('History', 'ইতিহাস')} (${state.watchHistory.length})',
                ),
              ],
            ),
          ),
          const SizedBox(height: 14),

          if (_filter == 'history') ...[
            if (state.watchHistory.isEmpty)
              _emptyBox(
                state.tr(
                  'No watch history yet. Videos you play will appear here with resume points.',
                  'এখনো কোনো দেখার ইতিহাস নেই। ভিডিও চালালে resume পয়েন্টসহ এখানে আসবে।',
                ),
              )
            else
              ...state.watchHistory.map((item) {
                final posMs = state.playbackPositionFor(item.url);
                final parts = <String>[
                  if (item.watchedAt.isNotEmpty) item.watchedAt,
                  if (item.durationSec > 0) formatDuration(item.durationSec),
                  if (posMs != null && posMs > 0)
                    '${state.tr('Resume', 'Resume')} ${formatDuration(posMs ~/ 1000)}',
                ];
                return Card(
                  color: const Color(0xFF1F1F24),
                  margin: const EdgeInsets.only(bottom: 10),
                  child: ListTile(
                    leading: ClipRRect(
                      borderRadius: BorderRadius.circular(8),
                      child: Image.asset(
                        item.thumbnailAsset,
                        width: 64,
                        height: 44,
                        fit: BoxFit.cover,
                      ),
                    ),
                    title: Text(
                      item.title,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                        fontWeight: FontWeight.bold,
                        fontSize: 14,
                      ),
                    ),
                    subtitle: Text(
                      parts.join(' • '),
                      style: const TextStyle(color: Colors.grey, fontSize: 12),
                    ),
                    trailing: IconButton(
                      icon: const Icon(
                        Icons.delete_outline,
                        color: Colors.grey,
                      ),
                      onPressed: () => state.removeWatchHistory(item.url),
                    ),
                    onTap: () => Navigator.pushNamed(
                      context,
                      '/player',
                      arguments: PlayerRouteArgs(
                        title: item.title,
                        url: item.url,
                        thumbnailAsset: item.thumbnailAsset,
                        durationSec: item.durationSec,
                        isLocalFile: item.isLocalFile,
                      ),
                    ),
                  ),
                );
              }),
          ] else if (_filter == 'watch_later') ...[
            if (state.watchLater.isEmpty)
              _emptyBox(
                state.tr(
                  'No saved Watch Later videos yet.',
                  'Watch Later-এ এখনো কিছু সেভ করা হয়নি।',
                ),
              )
            else
              ...state.watchLater.map(
                (item) => Card(
                  color: const Color(0xFF1F1F24),
                  margin: const EdgeInsets.only(bottom: 10),
                  child: ListTile(
                    leading: ClipRRect(
                      borderRadius: BorderRadius.circular(8),
                      child: Image.asset(
                        item.thumbnailAsset,
                        width: 64,
                        height: 44,
                        fit: BoxFit.cover,
                      ),
                    ),
                    title: Text(
                      item.title,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                        fontWeight: FontWeight.bold,
                        fontSize: 14,
                      ),
                    ),
                    subtitle: Text(
                      '${formatDuration(item.durationSec)} • ${item.savedAt}',
                      style: const TextStyle(color: Colors.grey, fontSize: 12),
                    ),
                    trailing: IconButton(
                      icon: const Icon(
                        Icons.delete_outline,
                        color: Colors.grey,
                      ),
                      onPressed: () => state.removeWatchLater(item.id),
                    ),
                    onTap: () => Navigator.pushNamed(
                      context,
                      '/player',
                      arguments: PlayerRouteArgs(
                        title: item.title,
                        url: item.url,
                        thumbnailAsset: item.thumbnailAsset,
                        durationSec: item.durationSec,
                      ),
                    ),
                  ),
                ),
              ),
          ] else if (visibleDownloads.isEmpty) ...[
            _emptyBox(
              state.tr(
                'No downloads yet. Videos, music and photos you download appear here.',
                'এখনো কোনো ডাউনলোড নেই। ডাউনলোড করা ভিডিও, মিউজিক ও ছবি এখানে দেখা যাবে।',
              ),
            ),
          ] else ...[
            ...visibleDownloads.map(
              (task) => _buildDownloadCard(context, state, task),
            ),
          ],
        ],
      ),
    );
  }

  Widget _myFilesCard(
    BuildContext context, {
    required IconData icon,
    required String title,
    required String subtitle,
    required VoidCallback onTap,
    Gradient? gradient,
    Color? color,
  }) {
    return Container(
      margin: const EdgeInsets.only(bottom: 10),
      decoration: BoxDecoration(
        color: const Color(0xFF1A1A20),
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: Colors.white10),
      ),
      child: Material(
        type: MaterialType.transparency,
        child: InkWell(
          borderRadius: BorderRadius.circular(16),
          onTap: onTap,
          child: Padding(
            padding: const EdgeInsets.all(14),
            child: Row(
              children: [
                Container(
                  width: 46,
                  height: 46,
                  decoration: BoxDecoration(
                    gradient: gradient,
                    color: gradient == null
                        ? (color ?? const Color(0xFF23232B))
                        : null,
                    borderRadius: BorderRadius.circular(12),
                  ),
                  child: Icon(icon, color: Colors.white, size: 22),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        title,
                        style: const TextStyle(
                          fontWeight: FontWeight.bold,
                          fontSize: 15,
                        ),
                      ),
                      const SizedBox(height: 2),
                      Text(
                        subtitle,
                        style: const TextStyle(
                          color: Colors.grey,
                          fontSize: 12,
                        ),
                      ),
                    ],
                  ),
                ),
                Container(
                  width: 30,
                  height: 30,
                  decoration: const BoxDecoration(
                    color: Color(0xFF23232B),
                    shape: BoxShape.circle,
                  ),
                  child: const Icon(
                    Icons.chevron_right,
                    color: Color(0xFFEF4444),
                    size: 18,
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _filterChip(String id, String label) {
    final selected = _filter == id;
    return ChoiceChip(
      label: Text(label),
      selected: selected,
      selectedColor: const Color(0xFFEF4444),
      backgroundColor: const Color(0xFF1F1F24),
      labelStyle: TextStyle(
        color: selected ? Colors.white : Colors.white70,
        fontWeight: FontWeight.w600,
      ),
      onSelected: (_) => setState(() => _filter = id),
    );
  }

  Widget _emptyBox(String msg) {
    return Container(
      padding: const EdgeInsets.all(24),
      decoration: BoxDecoration(
        color: const Color(0xFF1F1F24),
        borderRadius: BorderRadius.circular(14),
      ),
      child: Center(
        child: Text(
          msg,
          textAlign: TextAlign.center,
          style: const TextStyle(color: Colors.grey, fontSize: 13),
        ),
      ),
    );
  }

  Widget _buildDownloadCard(
    BuildContext context,
    AppState state,
    DownloadTask task,
  ) {
    final isRunning = task.status == DownloadStatus.downloading;
    final isDone = task.status == DownloadStatus.completed;
    final sizeLabel = task.totalBytes > 0
        ? formatBytes(task.totalBytes)
        : formatBytes(task.downloadedBytes);

    return Card(
      color: const Color(0xFF1F1F24),
      margin: const EdgeInsets.only(bottom: 10),
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 4),
        child: Column(
          children: [
            ListTile(
              leading: Stack(
                alignment: Alignment.center,
                children: [
                  ClipRRect(
                    borderRadius: BorderRadius.circular(8),
                    child: Image.asset(
                      task.thumbnailAsset,
                      width: 64,
                      height: 46,
                      fit: BoxFit.cover,
                    ),
                  ),
                  const CircleAvatar(
                    radius: 13,
                    backgroundColor: Colors.black54,
                    child: Icon(
                      Icons.play_arrow,
                      color: Color(0xFFEF4444),
                      size: 18,
                    ),
                  ),
                ],
              ),
              title: Text(
                task.title,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(
                  fontWeight: FontWeight.bold,
                  fontSize: 14,
                ),
              ),
              subtitle: Text(
                isRunning
                    ? '${(task.progress * 100).toStringAsFixed(0)}% • $sizeLabel • ${task.format}'
                    : '${task.quality} • ${task.format} • $sizeLabel • ${task.status.name}',
                style: TextStyle(
                  color: task.status == DownloadStatus.failed
                      ? Colors.orangeAccent
                      : Colors.grey,
                  fontSize: 12,
                ),
              ),
              trailing: PopupMenuButton<String>(
                color: const Color(0xFF282830),
                onSelected: (action) async {
                  if (action == 'play') {
                    Navigator.pushNamed(
                      context,
                      '/player',
                      arguments: PlayerRouteArgs(
                        title: task.title,
                        url: isDone ? task.filePath : task.url,
                        thumbnailAsset: task.thumbnailAsset,
                        durationSec: task.durationSec,
                        isLocalFile: isDone,
                      ),
                    );
                  } else if (action == 'cancel') {
                    state.cancelDownload(task.id);
                  } else if (action == 'retry') {
                    await state.retryDownload(task.id);
                  } else if (action == 'vault') {
                    state.togglePrivateVault(task.id);
                    showAppSnackBar(
                      context,
                      state.tr(
                        'Moved to Private Vault',
                        'প্রাইভেট ভল্টে সরানো হয়েছে',
                      ),
                    );
                  } else if (action == 'open') {
                    final file = File(task.filePath);
                    if (!await file.exists()) {
                      if (context.mounted) {
                        showAppSnackBar(
                          context,
                          state.tr(
                            'File is missing on the device. Retry the download.',
                            'ফাইলটি ফোনে নেই। আবার ডাউনলোড করুন।',
                          ),
                          isError: true,
                        );
                      }
                      return;
                    }
                    await OpenFilex.open(task.filePath);
                  } else if (action == 'copy') {
                    await Clipboard.setData(ClipboardData(text: task.url));
                    if (context.mounted)
                      showAppSnackBar(
                        context,
                        state.tr('URL copied', 'লিংক কপি হয়েছে'),
                      );
                  } else if (action == 'delete') {
                    await state.deleteDownload(task.id);
                    if (context.mounted) {
                      showAppSnackBar(
                        context,
                        state.tr(
                          'Moved to Trash — restore it from Settings.',
                          'ট্র্যাশে সরানো হয়েছে — Settings থেকে ফেরানো যাবে।',
                        ),
                      );
                    }
                  }
                },
                itemBuilder: (_) => [
                  if (isDone)
                    PopupMenuItem(
                      value: 'play',
                      child: Text(state.tr('Play Offline', 'অফলাইনে চালান')),
                    ),
                  if (isDone)
                    PopupMenuItem(
                      value: 'open',
                      child: Text(state.tr('Open with…', 'অন্য অ্যাপে খুলুন')),
                    ),
                  if (isRunning)
                    PopupMenuItem(
                      value: 'cancel',
                      child: Text(state.tr('Cancel', 'বাতিল')),
                    ),
                  if (task.status == DownloadStatus.failed ||
                      task.status == DownloadStatus.paused)
                    PopupMenuItem(
                      value: 'retry',
                      child: Text(state.tr('Retry', 'আবার চেষ্টা করুন')),
                    ),
                  if (isDone)
                    PopupMenuItem(
                      value: 'vault',
                      child: Text(
                        state.tr('Move to Private Vault', 'ভল্টে লুকান'),
                      ),
                    ),
                  PopupMenuItem(
                    value: 'copy',
                    child: Text(state.tr('Copy URL', 'লিংক কপি')),
                  ),
                  PopupMenuItem(
                    value: 'delete',
                    child: Text(
                      state.tr('Move to Trash', 'ট্র্যাশে সরান'),
                      style: const TextStyle(color: Color(0xFFEF4444)),
                    ),
                  ),
                ],
              ),
              onTap: isDone
                  ? () => Navigator.pushNamed(
                      context,
                      '/player',
                      arguments: PlayerRouteArgs(
                        title: task.title,
                        url: task.filePath,
                        thumbnailAsset: task.thumbnailAsset,
                        durationSec: task.durationSec,
                        isLocalFile: true,
                      ),
                    )
                  : null,
            ),
            if (isRunning)
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 0, 16, 8),
                child: LinearProgressIndicator(
                  value: task.progress > 0 ? task.progress : null,
                  color: const Color(0xFFEF4444),
                  backgroundColor: Colors.white10,
                ),
              ),
          ],
        ),
      ),
    );
  }
}
