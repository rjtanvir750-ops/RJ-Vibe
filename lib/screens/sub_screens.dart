import 'package:flutter/material.dart';
import 'package:url_launcher/url_launcher.dart';

import '../data/seed_data.dart';
import '../models/app_models.dart';
import '../state/app_state.dart';
import '../utils/formatters.dart';
import 'browser_screen.dart';

class DownloadSettingsScreen extends StatefulWidget {
  const DownloadSettingsScreen({super.key});

  @override
  State<DownloadSettingsScreen> createState() => _DownloadSettingsScreenState();
}

class _DownloadSettingsScreenState extends State<DownloadSettingsScreen> {
  final TextEditingController _serverCtrl = TextEditingController();
  bool _syncedText = false;
  bool _allFilesGranted = false;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) async {
      final state = AppStateScope.of(context);
      final granted = await state.isAllFilesAccessGranted();
      if (mounted) setState(() => _allFilesGranted = granted);
    });
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (!_syncedText) {
      _serverCtrl.text = AppStateScope.of(context).backendServerUrl;
      _syncedText = true;
    }
  }

  @override
  void dispose() {
    _serverCtrl.dispose();
    super.dispose();
  }

  Widget _sectionHeader(String text) {
    return Padding(
      padding: const EdgeInsets.only(top: 20, bottom: 8),
      child: Text(
        text,
        style: const TextStyle(
          color: Color(0xFFEF4444),
          fontSize: 12,
          fontWeight: FontWeight.w800,
          letterSpacing: 0.8,
        ),
      ),
    );
  }

  Widget _card(List<Widget> rows) {
    final children = <Widget>[];
    for (var i = 0; i < rows.length; i++) {
      if (i > 0) {
        children.add(
          const Divider(
            color: Colors.white10,
            height: 1,
            indent: 66,
            endIndent: 14,
          ),
        );
      }
      children.add(rows[i]);
    }
    return Container(
      decoration: BoxDecoration(
        color: const Color(0xFF1A1A20),
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: Colors.white10),
      ),
      child: ClipRRect(
        borderRadius: BorderRadius.circular(16),
        child: Column(children: children),
      ),
    );
  }

  Widget _iconBox(IconData icon, Color bg) {
    return Container(
      width: 40,
      height: 40,
      decoration: BoxDecoration(
        color: bg,
        borderRadius: BorderRadius.circular(10),
      ),
      child: Icon(icon, color: Colors.white, size: 20),
    );
  }

  Widget _valueRow({
    required IconData icon,
    required Color iconBg,
    required String title,
    required String subtitle,
    required String value,
    required VoidCallback onTap,
  }) {
    return InkWell(
      onTap: onTap,
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
        child: Row(
          children: [
            _iconBox(icon, iconBg),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    title,
                    style: const TextStyle(
                      fontWeight: FontWeight.bold,
                      fontSize: 14,
                    ),
                  ),
                  const SizedBox(height: 2),
                  Text(
                    subtitle,
                    style: const TextStyle(color: Colors.grey, fontSize: 12),
                  ),
                ],
              ),
            ),
            const SizedBox(width: 8),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
              decoration: BoxDecoration(
                color: const Color(0xFF26262E),
                borderRadius: BorderRadius.circular(20),
              ),
              child: Text(
                value,
                style: const TextStyle(
                  fontSize: 12,
                  fontWeight: FontWeight.w600,
                ),
              ),
            ),
            const SizedBox(width: 4),
            const Icon(Icons.chevron_right, color: Colors.grey, size: 18),
          ],
        ),
      ),
    );
  }

  Widget _switchRow({
    required IconData icon,
    required Color iconBg,
    required String title,
    required String subtitle,
    required bool value,
    required ValueChanged<bool> onChanged,
  }) {
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
      child: Row(
        children: [
          _iconBox(icon, iconBg),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  title,
                  style: const TextStyle(
                    fontWeight: FontWeight.bold,
                    fontSize: 14,
                  ),
                ),
                const SizedBox(height: 2),
                Text(
                  subtitle,
                  style: const TextStyle(color: Colors.grey, fontSize: 12),
                ),
              ],
            ),
          ),
          Switch(
            value: value,
            activeColor: const Color(0xFFEF4444),
            onChanged: onChanged,
          ),
        ],
      ),
    );
  }

  Future<void> _pickOne(
    BuildContext context,
    AppState state,
    String title,
    List<String> options,
    String current,
    void Function(String) onPick,
  ) async {
    final picked = await showDialog<String>(
      context: context,
      builder: (dctx) => AlertDialog(
        backgroundColor: const Color(0xFF1F1F24),
        title: Text(title),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          children: options.map((opt) {
            final selected = opt == current;
            return ListTile(
              dense: true,
              title: Text(
                opt,
                style: TextStyle(
                  fontWeight: selected ? FontWeight.bold : FontWeight.normal,
                ),
              ),
              trailing: Icon(
                selected
                    ? Icons.radio_button_checked
                    : Icons.radio_button_unchecked,
                color: selected ? const Color(0xFFEF4444) : Colors.grey,
                size: 20,
              ),
              onTap: () => Navigator.pop(dctx, opt),
            );
          }).toList(),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dctx),
            child: Text(state.tr('Cancel', 'বাতিল')),
          ),
        ],
      ),
    );
    if (picked != null) onPick(picked);
  }

  Future<void> _showDownloadPath(AppState state) async {
    final dir = await state.downloadsDirectory();
    if (!mounted) return;
    showDialog<void>(
      context: context,
      builder: (dctx) => AlertDialog(
        backgroundColor: const Color(0xFF1F1F24),
        title: Text(state.tr('Download path', 'ডাউনলোড পাথ')),
        content: SelectableText(
          dir.path,
          style: const TextStyle(fontSize: 12, color: Colors.white70),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dctx),
            child: Text(state.tr('Close', 'বন্ধ করুন')),
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final state = AppStateScope.of(context);
    const qualities = ['4K', '1080p', '720p', '480p', '320 kbps'];
    const formats = ['MP4', 'MP3'];
    const codecs = ['Default', 'MP4', 'WebM'];
    const taskOptions = ['1', '2', '3', '4', '5', '6'];

    return Scaffold(
      appBar: AppBar(
        backgroundColor: const Color(0xFF131317),
        title: Text(state.tr('Download Settings', 'ডাউনলোড সেটিংস')),
      ),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(16, 4, 16, 24),
        children: [
          _sectionHeader(state.tr('NEW DOWNLOADS', 'নতুন ডাউনলোড')),
          _card([
            _valueRow(
              icon: Icons.high_quality_outlined,
              iconBg: const Color(0xFF2E1065),
              title: state.tr('Preferred quality', 'পছন্দের কোয়ালিটি'),
              subtitle: state.tr(
                'Auto-selected for new video links',
                'নতুন ভিডিও লিংকের জন্য অটো-সিলেক্ট হবে',
              ),
              value: state.preferredQuality,
              onTap: () => _pickOne(
                context,
                state,
                state.tr('Preferred quality', 'পছন্দের কোয়ালিটি'),
                qualities,
                state.preferredQuality,
                (v) => state.updateDownloadSettings(quality: v),
              ),
            ),
            _valueRow(
              icon: Icons.video_library_outlined,
              iconBg: const Color(0xFF172E4D),
              title: state.tr('Preferred format', 'পছন্দের ফরম্যাট'),
              subtitle: state.tr(
                'Preferred container; falls back to closest if unavailable',
                'পছন্দের কন্টেইনার; না পেলে কাছাকাছি ফরম্যাট নেওয়া হবে',
              ),
              value: state.preferredFormat,
              onTap: () => _pickOne(
                context,
                state,
                state.tr('Preferred format', 'পছন্দের ফরম্যাট'),
                formats,
                state.preferredFormat,
                (v) => state.updateDownloadSettings(format: v),
              ),
            ),
            _valueRow(
              icon: Icons.tune_rounded,
              iconBg: const Color(0xFF14532D),
              title: state.tr('Preferred video codec', 'পছন্দের ভিডিও কোডেক'),
              subtitle: state.tr(
                'Selects matching source stream when available',
                'পাওয়া গেলে মিলিয়ে স্ট্রিম বাছাই করবে',
              ),
              value: state.preferredCodec,
              onTap: () => _pickOne(
                context,
                state,
                state.tr('Preferred video codec', 'পছন্দের ভিডিও কোডেক'),
                codecs,
                state.preferredCodec,
                (v) => state.updateDownloadSettings(codec: v),
              ),
            ),
            _switchRow(
              icon: Icons.download_rounded,
              iconBg: const Color(0xFF4A1626),
              title: state.tr(
                'Auto-select preferred format',
                'পছন্দের ফরম্যাট অটো-সিলেক্ট',
              ),
              subtitle: state.tr(
                'Pre-selects your saved format in the download sheet',
                'ডাউনলোড শিটে আপনার সেভ করা ফরম্যাট আগে থেকে বাছাই করবে',
              ),
              value: state.autoSelectFormat,
              onChanged: (v) => state.updateDownloadSettings(autoSelect: v),
            ),
          ]),
          _sectionHeader(state.tr('STORAGE', 'স্টোরেজ')),
          _card([
            _valueRow(
              icon: Icons.folder_outlined,
              iconBg: const Color(0xFF4A2E10),
              title: state.tr('Download path', 'ডাউনলোড পাথ'),
              subtitle: _allFilesGranted
                  ? state.tr(
                      'Public Download/RJFlix folder',
                      'পাবলিক Download/RJFlix ফোল্ডার',
                    )
                  : state.tr(
                      'Tap to allow the public Download folder',
                      'পাবলিক Download ফোল্ডারের অনুমতি দিতে ট্যাপ করুন',
                    ),
              value: _allFilesGranted
                  ? state.tr('Granted', 'অনুমতি আছে')
                  : state.tr('Internal', 'ইন্টারনাল'),
              onTap: () async {
                if (_allFilesGranted) {
                  _showDownloadPath(state);
                } else {
                  await state.openAllFilesAccessSettings();
                  final granted = await state.isAllFilesAccessGranted();
                  if (mounted) setState(() => _allFilesGranted = granted);
                }
              },
            ),
          ]),
          _sectionHeader(state.tr('NETWORK', 'নেটওয়ার্ক')),
          _card([
            _valueRow(
              icon: Icons.speed_outlined,
              iconBg: const Color(0xFF14342E),
              title: state.tr('Max download tasks', 'সর্বোচ্চ ডাউনলোড টাস্ক'),
              subtitle: state.tr(
                'Downloads running at the same time',
                'একসাথে চলমান ডাউনলোডের সংখ্যা',
              ),
              value: '${state.maxConcurrentDownloads}',
              onTap: () => _pickOne(
                context,
                state,
                state.tr('Max download tasks', 'সর্বোচ্চ ডাউনলোড টাস্ক'),
                taskOptions,
                '${state.maxConcurrentDownloads}',
                (v) => state.updateDownloadSettings(
                  maxTasks: int.tryParse(v) ?? 3,
                ),
              ),
            ),
            _valueRow(
              icon: Icons.speed_outlined,
              iconBg: const Color(0xFF4A2E10),
              title: state.tr('Download speed limit', 'ডাউনলোড স্পিড লিমিট'),
              subtitle: state.tr(
                'Applies to YouTube & stream downloads',
                'YouTube ও স্ট্রিম ডাউনলোডে প্রযোজ্য',
              ),
              value: state.downloadSpeedLimitBps == 0
                  ? state.tr('Unlimited', 'আনলিমিটেড')
                  : state.downloadSpeedLimitBps < 1048576
                  ? '${(state.downloadSpeedLimitBps / 1024).round()} KB/s'
                  : '${(state.downloadSpeedLimitBps / 1048576).toStringAsFixed(state.downloadSpeedLimitBps % 1048576 == 0 ? 0 : 1)} MB/s',
              onTap: () {
                const labels = [
                  'Unlimited',
                  '512 KB/s',
                  '1 MB/s',
                  '2 MB/s',
                  '5 MB/s',
                ];
                const values = [0, 524288, 1048576, 2097152, 5242880];
                final currentLabel = state.downloadSpeedLimitBps == 0
                    ? 'Unlimited'
                    : state.downloadSpeedLimitBps < 1048576
                    ? '512 KB/s'
                    : '${(state.downloadSpeedLimitBps / 1048576).round()} MB/s';
                _pickOne(
                  context,
                  state,
                  state.tr('Download speed limit', 'ডাউনলোড স্পিড লিমিট'),
                  labels,
                  labels.contains(currentLabel) ? currentLabel : 'Unlimited',
                  (v) => state.updateDownloadSettings(
                    speedLimitBps: values[labels.indexOf(v)],
                  ),
                );
              },
            ),
            _switchRow(
              icon: Icons.signal_cellular_alt,
              iconBg: const Color(0xFF4A1626),
              title: state.tr(
                'Download via mobile data',
                'মোবাইল ডেটা দিয়ে ডাউনলোড',
              ),
              subtitle: state.tr(
                'Media will be downloaded using cellular data',
                'সেলুলার ডেটা ব্যবহার করে ডাউনলোড হবে',
              ),
              value: state.downloadViaMobileData,
              onChanged: (v) => state.updateDownloadSettings(mobileData: v),
            ),
          ]),
          _sectionHeader(
            state.tr(
              'EXTRACTOR SERVER (OPTIONAL)',
              'এক্সট্রাক্টর সার্ভার (ঐচ্ছিক)',
            ),
          ),
          Text(
            state.tr(
              'If you host the RJFlix Node/Express backend (with yt-dlp), enter its URL here to download YouTube/TikTok links through it.',
              'আপনি যদি yt-dlp সহ RJFlix সার্ভার চালান, তাহলে তার URL এখানে দিলে YouTube/TikTok সরাসরি ডাউনলোড করা যাবে।',
            ),
            style: const TextStyle(color: Colors.grey, fontSize: 12),
          ),
          const SizedBox(height: 10),
          TextField(
            controller: _serverCtrl,
            decoration: InputDecoration(
              hintText: 'https://your-rjvibe-server.example.com',
              filled: true,
              fillColor: const Color(0xFF1F1F24),
              border: OutlineInputBorder(
                borderRadius: BorderRadius.circular(12),
                borderSide: BorderSide.none,
              ),
            ),
          ),
          const SizedBox(height: 10),
          ElevatedButton(
            style: ElevatedButton.styleFrom(
              backgroundColor: const Color(0xFFEF4444),
            ),
            onPressed: () {
              state.updateDownloadSettings(serverUrl: _serverCtrl.text);
              showAppSnackBar(
                context,
                state.tr('Server URL saved', 'সার্ভার URL সেভ হয়েছে'),
              );
            },
            child: Text(
              state.tr('Save Server URL', 'সার্ভার URL সেভ করুন'),
              style: const TextStyle(color: Colors.white),
            ),
          ),
        ],
      ),
    );
  }
}

class PlayerSettingsScreen extends StatelessWidget {
  const PlayerSettingsScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final state = AppStateScope.of(context);
    const intervals = [5, 10, 15, 30];

    return Scaffold(
      appBar: AppBar(
        backgroundColor: const Color(0xFF131317),
        title: Text(state.tr('Player Settings', 'প্লেয়ার সেটিংস')),
      ),
      body: ListView(
        children: [
          SwitchListTile(
            value: state.backgroundPlay,
            onChanged: (v) => state.updatePlayerSettings(bgPlay: v),
            title: Text(state.tr('Background Play', 'ব্যাকগ্রাউন্ড প্লে')),
            activeColor: const Color(0xFFEF4444),
          ),
          SwitchListTile(
            value: state.keepScreenOn,
            onChanged: (v) => state.updatePlayerSettings(keepAwake: v),
            title: Text(
              state.tr(
                'Keep screen on while playing',
                'চালানোর সময় স্ক্রিন জাগিয়ে রাখুন',
              ),
            ),
            activeColor: const Color(0xFFEF4444),
          ),
          SwitchListTile(
            value: state.loopPlayback,
            onChanged: (v) => state.updatePlayerSettings(loop: v),
            title: Text(state.tr('Loop video', 'ভিডিও লুপ করুন')),
            activeColor: const Color(0xFFEF4444),
          ),
          SwitchListTile(
            value: state.doubleTapSkip,
            onChanged: (v) => state.updatePlayerSettings(dtSkip: v),
            title: Text(state.tr('Double Tap to Skip', 'ডাবল ট্যাপে স্কিপ')),
            activeColor: const Color(0xFFEF4444),
          ),
          SwitchListTile(
            value: state.autoResume,
            onChanged: (v) => state.updatePlayerSettings(resume: v),
            title: Text(state.tr('Auto-Resume Playback', 'অটো-রিজিউম')),
            activeColor: const Color(0xFFEF4444),
          ),
          ListTile(
            title: Text(state.tr('Skip Interval', 'স্কিপ সময়')),
            trailing: DropdownButton<int>(
              value: intervals.contains(state.skipIntervalSec)
                  ? state.skipIntervalSec
                  : 10,
              dropdownColor: const Color(0xFF1F1F24),
              items: intervals
                  .map((s) => DropdownMenuItem(value: s, child: Text('${s}s')))
                  .toList(),
              onChanged: (v) {
                if (v != null) state.updatePlayerSettings(skipSec: v);
              },
            ),
          ),
        ],
      ),
    );
  }
}

class NotificationsScreen extends StatelessWidget {
  const NotificationsScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final state = AppStateScope.of(context);
    return Scaffold(
      appBar: AppBar(
        backgroundColor: const Color(0xFF131317),
        title: Text(state.tr('Notifications', 'নোটিফিকেশন')),
      ),
      body: ListView(
        children: [
          SwitchListTile(
            value: state.notifyProgress,
            onChanged: (v) => state.updateNotifications(progress: v),
            title: Text(state.tr('Download Progress', 'ডাউনলোড অগ্রগতি')),
            activeColor: const Color(0xFFEF4444),
          ),
          SwitchListTile(
            value: state.notifyComplete,
            onChanged: (v) => state.updateNotifications(complete: v),
            title: Text(
              state.tr('Download Completed', 'ডাউনলোড সম্পন্ন অ্যালার্ট'),
            ),
            activeColor: const Color(0xFFEF4444),
          ),
        ],
      ),
    );
  }
}

class AdBlockDnsScreen extends StatelessWidget {
  const AdBlockDnsScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final state = AppStateScope.of(context);
    return Scaffold(
      appBar: AppBar(
        backgroundColor: const Color(0xFF131317),
        title: Text(
          state.tr('AdBlock & Privacy DNS', 'অ্যাডব্লক ও প্রাইভেসি DNS'),
        ),
      ),
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          Container(
            padding: const EdgeInsets.all(14),
            decoration: BoxDecoration(
              color: const Color(0xFF1F1F24),
              borderRadius: BorderRadius.circular(14),
              border: Border.all(color: Colors.white10),
            ),
            child: Row(
              children: [
                Icon(
                  Icons.shield,
                  color: state.isAdBlockEnabled
                      ? Colors.greenAccent
                      : Colors.grey,
                  size: 30,
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        state.isAdBlockEnabled
                            ? state.tr(
                                'Browser Ad & Tracker Shield Active',
                                'ব্রাউজার অ্যাডব্লক শিল্ড চালু',
                              )
                            : state.tr(
                                'AdBlock Shield Disabled',
                                'অ্যাডব্লক শিল্ড বন্ধ',
                              ),
                        style: const TextStyle(fontWeight: FontWeight.bold),
                      ),
                      Text(
                        '${state.adsBlockedCount} ${state.tr('requests blocked in browser', 'টি রিকোয়েস্ট ব্লক হয়েছে')}',
                        style: const TextStyle(
                          color: Colors.grey,
                          fontSize: 12,
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 12),
          ...dnsProfiles.map((dns) {
            final selected = state.selectedDnsId == dns.id;
            return Card(
              color: const Color(0xFF1F1F24),
              margin: const EdgeInsets.only(bottom: 8),
              child: ListTile(
                leading: Icon(
                  selected
                      ? Icons.radio_button_checked
                      : Icons.radio_button_off,
                  color: selected ? const Color(0xFFEF4444) : Colors.grey,
                ),
                title: Text(
                  dns.name,
                  style: const TextStyle(fontWeight: FontWeight.bold),
                ),
                subtitle: Text(
                  '${dns.endpoint} • ${dns.description}',
                  style: const TextStyle(fontSize: 12, color: Colors.grey),
                ),
                onTap: () => state.setDnsProfile(dns.id),
              ),
            );
          }),
        ],
      ),
    );
  }
}

class SiteDirectoryScreen extends StatefulWidget {
  const SiteDirectoryScreen({super.key});

  @override
  State<SiteDirectoryScreen> createState() => _SiteDirectoryScreenState();
}

class _SiteDirectoryScreenState extends State<SiteDirectoryScreen> {
  String _query = '';

  @override
  Widget build(BuildContext context) {
    final state = AppStateScope.of(context);
    final q = _query.trim().toLowerCase();
    final filtered = siteDirectoryPortals.where((p) {
      return q.isEmpty ||
          p.name.toLowerCase().contains(q) ||
          p.description.toLowerCase().contains(q);
    }).toList();

    return Scaffold(
      appBar: AppBar(
        backgroundColor: const Color(0xFF131317),
        title: Text(
          state.tr(
            'Site Directory (100 Portals)',
            'সাইট ডিরেক্টরি (১০০ পোর্টাল)',
          ),
        ),
      ),
      body: Column(
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 8, 16, 8),
            child: TextField(
              onChanged: (v) => setState(() => _query = v),
              decoration: InputDecoration(
                hintText: state.tr(
                  'Search 100 portals...',
                  '১০০টি সাইটের মধ্যে খুঁজুন...',
                ),
                prefixIcon: const Icon(Icons.search, color: Color(0xFFEF4444)),
                filled: true,
                fillColor: const Color(0xFF1F1F24),
                border: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(14),
                  borderSide: BorderSide.none,
                ),
              ),
            ),
          ),
          Expanded(
            child: GridView.builder(
              padding: const EdgeInsets.all(16),
              gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
                crossAxisCount: 2,
                crossAxisSpacing: 12,
                mainAxisSpacing: 12,
                childAspectRatio: 1.32,
              ),
              itemCount: filtered.length,
              itemBuilder: (ctx, i) {
                final portal = filtered[i];
                return InkWell(
                  borderRadius: BorderRadius.circular(14),
                  onTap: () {
                    openBrowserPage(context, portal.url);
                  },
                  child: Container(
                    padding: const EdgeInsets.all(12),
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
                            CircleAvatar(
                              radius: 13,
                              backgroundColor: const Color(0xFFEF4444),
                              child: Text(
                                '${portal.number}',
                                style: const TextStyle(
                                  fontSize: 10,
                                  color: Colors.white,
                                  fontWeight: FontWeight.bold,
                                ),
                              ),
                            ),
                            const Icon(
                              Icons.open_in_browser,
                              size: 16,
                              color: Colors.white54,
                            ),
                          ],
                        ),
                        const Spacer(),
                        Text(
                          portal.name,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(
                            fontWeight: FontWeight.bold,
                            fontSize: 13,
                          ),
                        ),
                        const SizedBox(height: 3),
                        Text(
                          portal.description,
                          maxLines: 2,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(
                            fontSize: 10,
                            color: Colors.grey,
                          ),
                        ),
                      ],
                    ),
                  ),
                );
              },
            ),
          ),
        ],
      ),
    );
  }
}

class AIModelsDirectoryScreen extends StatefulWidget {
  const AIModelsDirectoryScreen({super.key});

  @override
  State<AIModelsDirectoryScreen> createState() =>
      _AIModelsDirectoryScreenState();
}

class _AIModelsDirectoryScreenState extends State<AIModelsDirectoryScreen> {
  String _category = 'All';
  String _query = '';
  int _source = 0;

  static const _websiteCategories = [
    'All',
    'Favourites',
    'Chat',
    'Search',
    'Image',
    'Video',
    'Audio',
    'Coding',
    'Productivity',
  ];
  static const _githubCategories = [
    'All',
    'Favourites',
    'LLM',
    'Frameworks',
    'Coding',
    'Image & Video',
    'Audio & Voice',
    'Agents',
  ];

  List<AIModelEntry> get _entries =>
      _source == 0 ? freeAiWebsites : githubAiModels;

  @override
  Widget build(BuildContext context) {
    final state = AppStateScope.of(context);
    final q = _query.trim().toLowerCase();
    final filtered = _entries.where((m) {
      final favKey = '${_source == 0 ? 'ai' : 'gh'}:${m.url}';
      final catOk =
          _category == 'All' ||
          (_category == 'Favourites' && state.isAiFavourite(favKey)) ||
          m.category == _category;
      final qOk =
          q.isEmpty ||
          m.name.toLowerCase().contains(q) ||
          m.provider.toLowerCase().contains(q) ||
          m.description.toLowerCase().contains(q);
      return catOk && qOk;
    }).toList();

    return Scaffold(
      appBar: AppBar(
        backgroundColor: const Color(0xFF131317),
        title: Text(
          _source == 0
              ? state.tr('100 Free AI Websites', '১০০টি ফ্রি AI ওয়েবসাইট')
              : state.tr('100 GitHub AI Models', '১০০টি GitHub AI মডেল'),
        ),
      ),
      body: Column(
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 8, 16, 0),
            child: SegmentedButton<int>(
              segments: [
                ButtonSegment(
                  value: 0,
                  label: Text(state.tr('Free AI 100', 'ফ্রি AI ১০০')),
                ),
                ButtonSegment(
                  value: 1,
                  label: Text(state.tr('GitHub 100', 'GitHub ১০০')),
                ),
              ],
              selected: {_source},
              onSelectionChanged: (sel) => setState(() {
                _source = sel.first;
                _category = 'All';
              }),
            ),
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 8, 16, 8),
            child: TextField(
              onChanged: (v) => setState(() => _query = v),
              decoration: InputDecoration(
                hintText: state.tr(
                  'Search 200 AI tools...',
                  '২০০টি AI টুলের মধ্যে খুঁজুন...',
                ),
                prefixIcon: const Icon(Icons.search, color: Color(0xFFEF4444)),
                filled: true,
                fillColor: const Color(0xFF1F1F24),
                border: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(14),
                  borderSide: BorderSide.none,
                ),
              ),
            ),
          ),
          SizedBox(
            height: 44,
            child: ListView.builder(
              scrollDirection: Axis.horizontal,
              padding: const EdgeInsets.symmetric(horizontal: 12),
              itemCount: (_source == 0 ? _websiteCategories : _githubCategories)
                  .length,
              itemBuilder: (_, i) {
                final cats = _source == 0
                    ? _websiteCategories
                    : _githubCategories;
                final cat = cats[i];
                final active = _category == cat;
                return Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 4),
                  child: ChoiceChip(
                    label: Text(
                      cat == 'Favourites'
                          ? state.tr('Favourites', 'পছন্দ')
                          : cat,
                    ),
                    selected: active,
                    selectedColor: const Color(0xFFEF4444),
                    backgroundColor: const Color(0xFF1F1F24),
                    labelStyle: TextStyle(
                      color: active ? Colors.white : Colors.white70,
                      fontSize: 12,
                    ),
                    onSelected: (_) => setState(() => _category = cat),
                  ),
                );
              },
            ),
          ),
          Expanded(
            child: ListView.builder(
              padding: const EdgeInsets.all(16),
              itemCount: filtered.length,
              itemBuilder: (ctx, i) {
                final m = filtered[i];
                return Card(
                  color: const Color(0xFF1F1F24),
                  margin: const EdgeInsets.only(bottom: 10),
                  child: ListTile(
                    leading: CircleAvatar(
                      backgroundColor: const Color(0xFFEF4444),
                      child: Text(
                        '${m.id}',
                        style: const TextStyle(
                          color: Colors.white,
                          fontSize: 12,
                          fontWeight: FontWeight.bold,
                        ),
                      ),
                    ),
                    title: Row(
                      children: [
                        Expanded(
                          child: Text(
                            m.name,
                            style: const TextStyle(fontWeight: FontWeight.bold),
                          ),
                        ),
                        Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 7,
                            vertical: 2,
                          ),
                          decoration: BoxDecoration(
                            color: Colors.black38,
                            borderRadius: BorderRadius.circular(8),
                          ),
                          child: Text(
                            m.badge,
                            style: const TextStyle(
                              fontSize: 10,
                              color: Color(0xFFEF4444),
                            ),
                          ),
                        ),
                      ],
                    ),
                    subtitle: Text(
                      '${m.provider} • ${m.description}',
                      style: const TextStyle(fontSize: 12, color: Colors.grey),
                    ),
                    trailing: Builder(
                      builder: (btnCtx) {
                        final favKey = '${_source == 0 ? 'ai' : 'gh'}:${m.url}';
                        final fav = state.isAiFavourite(favKey);
                        return IconButton(
                          tooltip: fav
                              ? state.tr('Remove favourite', 'পছন্দ সরান')
                              : state.tr('Add favourite', 'পছন্দে যোগ করুন'),
                          icon: Icon(
                            fav ? Icons.star : Icons.star_border,
                            size: 20,
                            color: fav ? Colors.amber : Colors.white70,
                          ),
                          onPressed: () => state.toggleAiFavourite(favKey),
                        );
                      },
                    ),
                    onTap: () {
                      Navigator.push(
                        context,
                        MaterialPageRoute(
                          builder: (_) => BrowserScreen(initialUrl: m.url),
                        ),
                      );
                    },
                    onLongPress: () async {
                      // Long-press is the deliberate "open outside" gesture;
                      // a plain tap always stays inside the app browser.
                      final uri = Uri.parse(m.url);
                      if (await canLaunchUrl(uri)) {
                        await launchUrl(
                          uri,
                          mode: LaunchMode.externalApplication,
                        );
                      }
                    },
                  ),
                );
              },
            ),
          ),
        ],
      ),
    );
  }
}

class TrashScreen extends StatelessWidget {
  const TrashScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final state = AppStateScope.of(context);

    return Scaffold(
      appBar: AppBar(
        backgroundColor: const Color(0xFF131317),
        title: Text(
          state.tr('Deleted downloads', 'মুছে ফেলা ডাউনলোড'),
          style: const TextStyle(fontWeight: FontWeight.bold),
        ),
        actions: [
          if (state.trash.isNotEmpty)
            TextButton(
              onPressed: () async {
                final confirmed = await showDialog<bool>(
                  context: context,
                  builder: (ctx) => AlertDialog(
                    backgroundColor: const Color(0xFF1F1F24),
                    title: Text(
                      state.tr('Empty Trash?', 'ট্র্যাশ খালি করবেন?'),
                    ),
                    content: Text(
                      state.tr(
                        'Every file in the Trash will be deleted from this phone.',
                        'ট্র্যাশে থাকা সব ফাইল ফোন থেকে মুছে যাবে।',
                      ),
                      style: const TextStyle(fontSize: 13),
                    ),
                    actions: [
                      TextButton(
                        onPressed: () => Navigator.pop(ctx, false),
                        child: Text(state.tr('Cancel', 'বাতিল')),
                      ),
                      TextButton(
                        onPressed: () => Navigator.pop(ctx, true),
                        child: Text(
                          state.tr('Empty', 'খালি করুন'),
                          style: const TextStyle(color: Color(0xFFEF4444)),
                        ),
                      ),
                    ],
                  ),
                );
                if (confirmed == true) {
                  await state.emptyTrash();
                  if (context.mounted) {
                    showAppSnackBar(
                      context,
                      state.tr('Trash emptied.', 'ট্র্যাশ খালি হয়েছে।'),
                    );
                  }
                }
              },
              child: Text(
                state.tr('Empty', 'খালি করুন'),
                style: const TextStyle(color: Color(0xFFEF4444)),
              ),
            ),
        ],
      ),
      body: state.trash.isEmpty
          ? Center(
              child: Padding(
                padding: const EdgeInsets.all(28),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    const Icon(
                      Icons.delete_outline,
                      size: 52,
                      color: Colors.grey,
                    ),
                    const SizedBox(height: 10),
                    Text(
                      state.tr('Trash is empty', 'ট্র্যাশ খালি'),
                      style: const TextStyle(
                        fontWeight: FontWeight.bold,
                        fontSize: 16,
                      ),
                    ),
                    const SizedBox(height: 6),
                    Text(
                      state.tr(
                        'Deleted downloads stay here so you can restore them.',
                        'মুছে ফেলা ডাউনলোড এখানে থাকে, চাইলে ফিরিয়ে নিতে পারবেন।',
                      ),
                      textAlign: TextAlign.center,
                      style: const TextStyle(fontSize: 12, color: Colors.grey),
                    ),
                  ],
                ),
              ),
            )
          : ListView.builder(
              padding: const EdgeInsets.fromLTRB(14, 10, 14, 30),
              itemCount: state.trash.length,
              itemBuilder: (_, i) {
                final task = state.trash[i];
                return Card(
                  color: const Color(0xFF1F1F24),
                  margin: const EdgeInsets.only(bottom: 10),
                  child: ListTile(
                    leading: ClipRRect(
                      borderRadius: BorderRadius.circular(8),
                      child: Image.asset(
                        task.thumbnailAsset,
                        width: 52,
                        height: 40,
                        fit: BoxFit.cover,
                        errorBuilder: (_, __, ___) => Container(
                          width: 52,
                          height: 40,
                          color: const Color(0xFF131317),
                        ),
                      ),
                    ),
                    title: Text(
                      task.title,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                        fontSize: 13,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                    subtitle: Text(
                      '${task.quality} • ${formatBytes(task.totalBytes)} • ${task.createdAt}',
                      style: const TextStyle(fontSize: 11, color: Colors.grey),
                    ),
                    trailing: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        IconButton(
                          tooltip: state.tr('Restore', 'ফিরিয়ে আনুন'),
                          icon: const Icon(
                            Icons.restore,
                            color: Color(0xFF10B981),
                          ),
                          onPressed: () async {
                            await state.restoreDownload(task.id);
                            if (context.mounted) {
                              showAppSnackBar(
                                context,
                                state.tr(
                                  'Restored to Downloads.',
                                  'ডাউনলোডে ফিরিয়ে আনা হয়েছে।',
                                ),
                              );
                            }
                          },
                        ),
                        IconButton(
                          tooltip: state.tr('Delete forever', 'চিরতরে মুছুন'),
                          icon: const Icon(
                            Icons.delete_forever,
                            color: Color(0xFFEF4444),
                          ),
                          onPressed: () async {
                            await state.deleteFromTrash(task.id);
                            if (context.mounted) {
                              showAppSnackBar(
                                context,
                                state.tr(
                                  'File deleted forever.',
                                  'ফাইলটি চিরতরে মুছে গেছে।',
                                ),
                              );
                            }
                          },
                        ),
                      ],
                    ),
                  ),
                );
              },
            ),
    );
  }
}

class HowToDownloadScreen extends StatelessWidget {
  const HowToDownloadScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final state = AppStateScope.of(context);

    final steps = <List<String>>[
      [
        state.tr(
          'Open the site in the RJFlix Browser',
          'RJFlix ব্রাউজারে সাইটটি খুলুন',
        ),
        state.tr(
          'Tap the Browser tab and paste the video page link, or open it from the speed-dial shortcuts.',
          'ব্রাউজার ট্যাবে গিয়ে ভিডিও পেজের লিংক পেস্ট করুন, অথবা শর্টকাট থেকে সাইট খুলুন।',
        ),
      ],
      [
        state.tr('Play the video once', 'ভিডিওটি একবার চালান'),
        state.tr(
          'RJFlix reads the media stream from the page automatically. A red "Download this video" button appears at the bottom.',
          'RJFlix নিজেই পেজ থেকে ভিডিও স্ট্রিম খুঁজে নেয়। নিচে লাল "এই ভিডিও ডাউনলোড" বাটন দেখাবে।',
        ),
      ],
      [
        state.tr(
          'Pick a quality and tap Download',
          'কোয়ালিটি বেছে Download চাপুন',
        ),
        state.tr(
          'YouTube shows every available video and audio format with real file sizes. Other sites download the best stream found.',
          'YouTube-এ সব ভিডিও ও অডিও ফরম্যাট আসল ফাইল সাইজসহ দেখাবে। অন্য সাইটে পাওয়া সেরা স্ট্রিম ডাউনলোড হবে।',
        ),
      ],
      [
        state.tr(
          'Watch offline from Downloads',
          'Downloads থেকে অফলাইনে দেখুন',
        ),
        state.tr(
          'Finished files play inside RJFlix. Tap "Open with…" to use MX Player or your gallery app.',
          'ডাউনলোড শেষ হলে RJFlix-এ চালাতে পারবেন। MX Player বা গ্যালারিতে খুলতে "অন্য অ্যাপে খুলুন" চাপুন।',
        ),
      ],
    ];

    return Scaffold(
      appBar: AppBar(
        backgroundColor: const Color(0xFF131317),
        title: Text(
          state.tr('How to download', 'কীভাবে ডাউনলোড করবেন'),
          style: const TextStyle(fontWeight: FontWeight.bold),
        ),
      ),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(16, 12, 16, 30),
        children: [
          Container(
            padding: const EdgeInsets.all(14),
            decoration: BoxDecoration(
              gradient: const LinearGradient(
                colors: [Color(0xFF3B1D5E), Color(0xFF1F1F24)],
              ),
              borderRadius: BorderRadius.circular(16),
              border: Border.all(color: Colors.white10),
            ),
            child: Row(
              children: [
                const Icon(
                  Icons.download_for_offline,
                  color: Color(0xFFC084FC),
                  size: 30,
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Text(
                    state.tr(
                      'Everything downloads on this phone — no server, no extra app.',
                      'সবকিছু এই ফোনেই ডাউনলোড হয় — কোনো সার্ভার বা আলাদা অ্যাপ লাগে না।',
                    ),
                    style: const TextStyle(
                      fontSize: 13,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 16),
          for (var i = 0; i < steps.length; i++)
            Container(
              margin: const EdgeInsets.only(bottom: 12),
              padding: const EdgeInsets.all(14),
              decoration: BoxDecoration(
                color: const Color(0xFF1F1F24),
                borderRadius: BorderRadius.circular(14),
                border: Border.all(color: Colors.white10),
              ),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  CircleAvatar(
                    radius: 14,
                    backgroundColor: const Color(0xFFEF4444),
                    child: Text(
                      '${i + 1}',
                      style: const TextStyle(
                        fontSize: 12,
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          steps[i][0],
                          style: const TextStyle(
                            fontWeight: FontWeight.bold,
                            fontSize: 14,
                          ),
                        ),
                        const SizedBox(height: 4),
                        Text(
                          steps[i][1],
                          style: const TextStyle(
                            fontSize: 12,
                            color: Colors.grey,
                            height: 1.4,
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
          const SizedBox(height: 6),
          Text(
            state.tr('Supported right now', 'এখন যে সাইটগুলো কাজ করে'),
            style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 15),
          ),
          const SizedBox(height: 8),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children:
                const [
                      'YouTube',
                      'Facebook',
                      'TikTok',
                      'Instagram',
                      'Dailymotion',
                      'Vimeo',
                      'Archive.org',
                      'Twitter / X',
                      '.mp4 links',
                      'HLS (.m3u8)',
                    ]
                    .map(
                      (name) => Chip(
                        label: Text(name, style: const TextStyle(fontSize: 11)),
                        backgroundColor: const Color(0xFF1F1F24),
                        side: const BorderSide(color: Colors.white12),
                      ),
                    )
                    .toList(),
          ),
          const SizedBox(height: 18),
          OutlinedButton.icon(
            onPressed: () {
              Navigator.popUntil(
                context,
                (r) => r.settings.name == '/main' || r.isFirst,
              );
              state.setTab(1);
            },
            icon: const Icon(Icons.download_rounded, color: Color(0xFFEF4444)),
            label: Text(state.tr('Open Downloads', 'ডাউনলোড খুলুন')),
          ),
        ],
      ),
    );
  }
}
