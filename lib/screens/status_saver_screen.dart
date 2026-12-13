import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:photo_manager/photo_manager.dart';

import '../models/app_models.dart';
import '../state/app_state.dart';
import '../utils/formatters.dart';

/// WhatsApp Status Saver: finds viewed statuses (photos/videos) through
/// the media library and lets the user watch or save them into RJ Video.
class StatusSaverScreen extends StatefulWidget {
  const StatusSaverScreen({super.key});

  @override
  State<StatusSaverScreen> createState() => _StatusSaverScreenState();
}

class _StatusSaverScreenState extends State<StatusSaverScreen> {
  List<AssetEntity> _assets = const [];
  bool _loading = true;
  bool _denied = false;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    if (mounted) setState(() => _loading = true);
    try {
      final ps = await PhotoManager.requestPermissionExtend();
      final ok =
          ps == PermissionState.authorized || ps == PermissionState.limited;
      if (!ok) {
        if (mounted) {
          setState(() {
            _denied = true;
            _loading = false;
          });
        }
        return;
      }

      final paths = await PhotoManager.getAssetPathList(
        hasAll: false,
        type: RequestType.all,
      );
      final found = <AssetEntity>[];
      for (final path in paths) {
        String? rel;
        try {
          rel = await path.relativePathAsync;
        } catch (_) {}
        final isStatus = rel != null && rel.toLowerCase().contains('.statuses');
        if (!isStatus) continue;
        var page = 0;
        while (page < 5) {
          final list = await path.getAssetListPaged(page: page, size: 100);
          if (list.isEmpty) break;
          found.addAll(
            list.where(
              (a) => a.type == AssetType.video || a.type == AssetType.image,
            ),
          );
          if (list.length < 100) break;
          page++;
        }
      }
      found.sort((a, b) => b.createDateTime.compareTo(a.createDateTime));
      if (!mounted) return;
      setState(() {
        _assets = found;
        _denied = false;
        _loading = false;
      });
    } catch (_) {
      if (mounted) setState(() => _loading = false);
    }
  }

  Future<void> _openAsset(AssetEntity asset) async {
    final file = await asset.file;
    if (!mounted) return;
    if (file == null) {
      showAppSnackBar(context, 'Could not open this status.', isError: true);
      return;
    }
    Navigator.pushNamed(
      context,
      '/player',
      arguments: PlayerRouteArgs(
        title: (asset.title != null && asset.title!.isNotEmpty)
            ? asset.title!
            : 'WhatsApp Status',
        url: file.path,
        durationSec: asset.duration,
        isLocalFile: true,
      ),
    );
  }

  Future<void> _saveAsset(AppState state, AssetEntity asset) async {
    try {
      final file = await asset.file;
      if (file == null) throw Exception('missing');
      final dir = await state.downloadsDirectory();
      var name = asset.title?.trim() ?? '';
      final dot = file.path.lastIndexOf('.');
      final ext = dot > 0 ? file.path.substring(dot) : '';
      if (name.isEmpty) {
        name = 'status_${DateTime.now().millisecondsSinceEpoch}$ext';
      } else if (!name.contains('.') && ext.isNotEmpty) {
        name = '$name$ext';
      }
      name = name.replaceAll(RegExp(r'[^\w.\-]+'), '_');
      await file.copy('${dir.path}/$name');
      if (!mounted) return;
      showAppSnackBar(
        context,
        state.tr('Saved to downloads', 'ডাউনলোডে সেভ হয়েছে'),
      );
    } catch (_) {
      if (!mounted) return;
      showAppSnackBar(
        context,
        state.tr('Could not save this status.', 'এই স্ট্যাটাস সেভ করা যায়নি।'),
        isError: true,
      );
    }
  }

  void _showAssetOptions(AppState state, AssetEntity asset) {
    showModalBottomSheet<void>(
      context: context,
      backgroundColor: const Color(0xFF1F1F24),
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
      ),
      builder: (ctx) => SafeArea(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            ListTile(
              leading: const Icon(
                Icons.play_circle_outline,
                color: Color(0xFFEF4444),
              ),
              title: Text(state.tr('Watch', 'দেখুন')),
              onTap: () {
                Navigator.pop(ctx);
                _openAsset(asset);
              },
            ),
            ListTile(
              leading: const Icon(
                Icons.download_rounded,
                color: Color(0xFFEF4444),
              ),
              title: Text(state.tr('Save to downloads', 'ডাউনলোডে সেভ করুন')),
              onTap: () {
                Navigator.pop(ctx);
                _saveAsset(state, asset);
              },
            ),
          ],
        ),
      ),
    );
  }

  Widget _thumb(AssetEntity asset) {
    return FutureBuilder<Uint8List?>(
      future: asset.thumbnailDataWithSize(const ThumbnailSize(240, 240)),
      builder: (ctx, snap) {
        if (snap.data != null) {
          return Image.memory(snap.data!, fit: BoxFit.cover);
        }
        return Container(color: const Color(0xFF1F1F24));
      },
    );
  }

  @override
  Widget build(BuildContext context) {
    final state = AppStateScope.of(context);

    return Scaffold(
      appBar: AppBar(
        backgroundColor: const Color(0xFF131317),
        title: Text(state.tr('Status Saver', 'স্ট্যাটাস সেভার')),
        actions: [
          IconButton(
            tooltip: state.tr('Refresh', 'রিফ্রেশ'),
            icon: const Icon(Icons.refresh),
            onPressed: _load,
          ),
        ],
      ),
      body: _loading
          ? const Center(
              child: CircularProgressIndicator(color: Color(0xFFEF4444)),
            )
          : _denied
          ? _deniedView(state)
          : RefreshIndicator(
              color: const Color(0xFFEF4444),
              onRefresh: _load,
              child: _assets.isEmpty
                  ? ListView(
                      children: [
                        const SizedBox(height: 120),
                        Center(
                          child: Container(
                            width: 84,
                            height: 84,
                            decoration: const BoxDecoration(
                              color: Color(0xFF142B1C),
                              shape: BoxShape.circle,
                            ),
                            child: const Icon(
                              Icons.chat_bubble_outline_rounded,
                              color: Color(0xFF25D366),
                              size: 38,
                            ),
                          ),
                        ),
                        const SizedBox(height: 18),
                        Text(
                          state.tr(
                            'No statuses found',
                            'কোনো স্ট্যাটাস পাওয়া যায়নি',
                          ),
                          textAlign: TextAlign.center,
                          style: const TextStyle(
                            fontSize: 17,
                            fontWeight: FontWeight.bold,
                          ),
                        ),
                        const SizedBox(height: 8),
                        Padding(
                          padding: const EdgeInsets.symmetric(horizontal: 36),
                          child: Text(
                            state.tr(
                              'Open WhatsApp, view a few statuses, then pull down to refresh.',
                              'WhatsApp খুলে কয়েকটা স্ট্যাটাস দেখুন, তারপর নিচে টেনে রিফ্রেশ করুন।',
                            ),
                            textAlign: TextAlign.center,
                            style: const TextStyle(
                              color: Colors.grey,
                              fontSize: 13,
                            ),
                          ),
                        ),
                      ],
                    )
                  : GridView.builder(
                      padding: const EdgeInsets.all(4),
                      gridDelegate:
                          const SliverGridDelegateWithFixedCrossAxisCount(
                            crossAxisCount: 3,
                            crossAxisSpacing: 4,
                            mainAxisSpacing: 4,
                          ),
                      itemCount: _assets.length,
                      itemBuilder: (ctx, i) {
                        final asset = _assets[i];
                        final isVideo = asset.type == AssetType.video;
                        return GestureDetector(
                          onTap: () => _openAsset(asset),
                          onLongPress: () => _showAssetOptions(state, asset),
                          child: Stack(
                            fit: StackFit.expand,
                            children: [
                              _thumb(asset),
                              if (isVideo) ...[
                                const Center(
                                  child: Icon(
                                    Icons.play_circle_fill,
                                    color: Colors.white70,
                                    size: 30,
                                  ),
                                ),
                                Positioned(
                                  left: 6,
                                  bottom: 6,
                                  child: Container(
                                    padding: const EdgeInsets.symmetric(
                                      horizontal: 6,
                                      vertical: 2,
                                    ),
                                    decoration: BoxDecoration(
                                      color: Colors.black.withValues(
                                        alpha: 0.75,
                                      ),
                                      borderRadius: BorderRadius.circular(6),
                                    ),
                                    child: Text(
                                      formatDuration(asset.duration),
                                      style: const TextStyle(
                                        fontSize: 10,
                                        fontWeight: FontWeight.w600,
                                      ),
                                    ),
                                  ),
                                ),
                              ],
                            ],
                          ),
                        );
                      },
                    ),
            ),
    );
  }

  Widget _deniedView(AppState state) {
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(28),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const Icon(
              Icons.photo_library_outlined,
              size: 52,
              color: Colors.grey,
            ),
            const SizedBox(height: 16),
            Text(
              state.tr(
                'Photo & video access needed',
                'ছবি ও ভিডিও অ্যাক্সেস দরকার',
              ),
              textAlign: TextAlign.center,
              style: const TextStyle(fontSize: 16, fontWeight: FontWeight.bold),
            ),
            const SizedBox(height: 8),
            Text(
              state.tr(
                'Allow media access so RJ Video can find your viewed WhatsApp statuses.',
                'আপনার দেখা WhatsApp স্ট্যাটাস খুঁজতে মিডিয়া অ্যাক্সেস দিন।',
              ),
              textAlign: TextAlign.center,
              style: const TextStyle(color: Colors.grey, fontSize: 13),
            ),
            const SizedBox(height: 18),
            ElevatedButton(
              style: ElevatedButton.styleFrom(
                backgroundColor: const Color(0xFF25D366),
              ),
              onPressed: () async {
                await PhotoManager.openSetting();
                if (mounted) _load();
              },
              child: Text(
                state.tr('Open Settings', 'সেটিংস খুলুন'),
                style: const TextStyle(
                  color: Colors.white,
                  fontWeight: FontWeight.bold,
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
