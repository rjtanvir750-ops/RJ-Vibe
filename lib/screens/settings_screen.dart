import 'dart:io';

import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:path_provider/path_provider.dart';
import 'package:url_launcher/url_launcher.dart';

import '../data/seed_data.dart';
import '../state/app_state.dart';
import '../utils/adult_gate.dart';
import '../utils/formatters.dart';

const String appVersion = '1.8.0';

class SettingsScreen extends StatelessWidget {
  const SettingsScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final state = AppStateScope.of(context);

    return Scaffold(
      appBar: AppBar(
        backgroundColor: const Color(0xFF131317),
        title: Row(
          children: [
            Text(
              state.tr('Settings', 'সেটিংস'),
              style: const TextStyle(fontWeight: FontWeight.bold),
            ),
          ],
        ),
        actions: [
          Container(
            margin: const EdgeInsets.only(right: 16),
            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
            decoration: BoxDecoration(
              color: const Color(0xFF1F1F24),
              borderRadius: BorderRadius.circular(12),
            ),
            child: const Text(
              'v$appVersion',
              style: TextStyle(color: Color(0xFFEF4444), fontSize: 12),
            ),
          ),
        ],
      ),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(16, 8, 16, 110),
        children: [
          // Private vault hero card
          Container(
            padding: const EdgeInsets.all(14),
            decoration: BoxDecoration(
              gradient: const LinearGradient(
                colors: [Color(0xFF3A1113), Color(0xFF1F1F24)],
              ),
              borderRadius: BorderRadius.circular(16),
              border: Border.all(color: const Color(0x66EF4444)),
            ),
            child: Row(
              children: [
                Container(
                  padding: const EdgeInsets.all(10),
                  decoration: BoxDecoration(
                    color: const Color(0xFFEF4444),
                    borderRadius: BorderRadius.circular(12),
                  ),
                  child: const Icon(Icons.lock, color: Colors.white, size: 22),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        state.tr('Private Vault', 'প্রাইভেট ভল্ট'),
                        style: const TextStyle(
                          fontWeight: FontWeight.bold,
                          fontSize: 16,
                        ),
                      ),
                      Text(
                        state.hasVaultPin
                            ? state.tr(
                                'PIN protected • Tap to open',
                                'পিন সুরক্ষিত • খুলতে ট্যাপ করুন',
                              )
                            : state.tr(
                                'Hide private media behind a PIN',
                                'গোপন ভিডিও পিন দিয়ে লুকিয়ে রাখুন',
                              ),
                        style: const TextStyle(
                          fontSize: 12,
                          color: Colors.white70,
                        ),
                      ),
                    ],
                  ),
                ),
                ElevatedButton(
                  style: ElevatedButton.styleFrom(
                    backgroundColor: const Color(0xFFEF4444),
                    padding: const EdgeInsets.symmetric(horizontal: 12),
                  ),
                  onPressed: () => Navigator.pushNamed(context, '/vault'),
                  child: Text(
                    state.hasVaultPin
                        ? state.tr('OPEN', 'খুলুন')
                        : state.tr('SET PIN', 'পিন সেট'),
                    style: const TextStyle(
                      color: Colors.white,
                      fontSize: 11,
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 10),
          Row(
            children: [
              Expanded(
                child: _quickCard(
                  context,
                  icon: Icons.delete_outline,
                  color: const Color(0xFFF59E0B),
                  title: state.tr('Trash', 'ট্র্যাশ'),
                  subtitle: '${state.trash.length} ${state.tr('items', 'টি')}',
                  onTap: () => Navigator.pushNamed(context, '/trash'),
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: _quickCard(
                  context,
                  icon: Icons.storage,
                  color: const Color(0xFF38BDF8),
                  title: state.tr('Storage', 'স্টোরেজ'),
                  subtitle: formatBytes(state.totalStorageUsedBytes),
                  onTap: () => state.setTab(1),
                ),
              ),
            ],
          ),
          const SizedBox(height: 10),
          Container(
            decoration: BoxDecoration(
              gradient: const LinearGradient(
                colors: [Color(0xFF3B1D5E), Color(0xFF1F1F24)],
              ),
              borderRadius: BorderRadius.circular(16),
              border: Border.all(color: Colors.white10),
            ),
            child: Material(
              type: MaterialType.transparency,
              child: ListTile(
                leading: const Icon(
                  Icons.school_outlined,
                  color: Color(0xFFC084FC),
                ),
                title: Text(
                  state.tr('How to download', 'কীভাবে ডাউনলোড করবেন'),
                  style: const TextStyle(fontWeight: FontWeight.bold),
                ),
                subtitle: Text(
                  state.tr(
                    '3-step guide for social apps & sites',
                    'সোশ্যাল অ্যাপ ও সাইটের জন্য ৩ ধাপের গাইড',
                  ),
                  style: const TextStyle(fontSize: 12, color: Colors.white70),
                ),
                trailing: const Icon(Icons.chevron_right),
                onTap: () => Navigator.pushNamed(context, '/how-to-download'),
              ),
            ),
          ),

          _sectionLabel(state.tr('SAVED & WATCH LATER', 'সেভ ও পরে দেখুন')),
          _settingTile(
            context,
            Icons.bookmark_border,
            const Color(0xFFEF4444),
            state.tr('Watch later', 'পরে দেখুন'),
            '${state.watchLater.length} ${state.tr('videos saved for later', 'টি ভিডিও সেভ করা আছে')}',
            onTap: () => state.setTab(1),
          ),

          _sectionLabel(state.tr('GENERAL & PLAYBACK', 'সাধারণ ও প্লেব্যাক')),
          _switchTile(
            state,
            Icons.data_saver_on,
            const Color(0xFF22C55E),
            state.tr('Data saver', 'কম ইন্টারনেট মোড'),
            state.tr(
              'Lower quality & lighter thumbnails on slow networks',
              'স্লো ইন্টারনেটে কম ডাটা, দ্রুত লোড',
            ),
            state.dataSaver,
            (v) => state.setDataSaver(v),
          ),
          _settingTile(
            context,
            Icons.download,
            const Color(0xFFEF4444),
            state.tr('Download settings', 'ডাউনলোড সেটিংস'),
            '${state.preferredQuality} • ${state.preferredFormat}',
            onTap: () => Navigator.pushNamed(context, '/download-settings'),
          ),
          _settingTile(
            context,
            Icons.play_circle_outline,
            const Color(0xFF8B5CF6),
            state.tr('Player', 'প্লেয়ার'),
            state.tr(
              'Resume, gestures, background & screen',
              'রিজিউম, জেসচার, ব্যাকগ্রাউন্ড ও স্ক্রিন',
            ),
            onTap: () => Navigator.pushNamed(context, '/player-settings'),
          ),
          _settingTile(
            context,
            Icons.notifications_none,
            const Color(0xFFF59E0B),
            state.tr('Notifications', 'নোটিফিকেশন'),
            state.tr(
              'Download alerts & update notices',
              'ডাউনলোড অ্যালার্ট ও আপডেট',
            ),
            onTap: () => Navigator.pushNamed(context, '/notifications'),
          ),
          _settingTile(
            context,
            Icons.person_outline,
            const Color(0xFF3B82F6),
            state.tr('Accounts', 'অ্যাকাউন্টস'),
            state.tr('YouTube and site sign-ins', 'YouTube ও সাইট সাইন-ইন'),
            onTap: () => Navigator.pushNamed(context, '/profile'),
          ),
          _settingTile(
            context,
            Icons.public,
            const Color(0xFF10B981),
            state.tr('Site settings', 'সাইট সেটিংস'),
            state.tr('Manage & arrange saved sites', 'সেভ করা সাইট সাজান'),
            onTap: () => Navigator.pushNamed(context, '/site-directory'),
          ),

          _sectionLabel(state.tr('REGION', 'রিজিয়ন')),
          _settingTile(
            context,
            Icons.language,
            const Color(0xFF0EA5E9),
            state.tr('Content region', 'কনটেন্ট রিজিয়ন'),
            '${state.tr('Auto', 'অটো')} (${state.activeRegion.code}) — ${state.activeRegion.name}',
            onTap: () => _pickRegion(context, state),
          ),

          _sectionLabel(
            state.tr('SUBTITLES & CAPTIONS', 'সাবটাইটেল ও ক্যাপশন'),
          ),
          _settingTile(
            context,
            Icons.translate,
            const Color(0xFF8B5CF6),
            state.tr('Preferred language', 'পছন্দের ভাষা'),
            state.captionLanguageName,
            onTap: () => _pickCaptionLanguage(context, state),
          ),
          _switchTile(
            state,
            Icons.subtitles_outlined,
            const Color(0xFF3B82F6),
            state.tr('Download subtitles', 'সাবটাইটেল ডাউনলোড'),
            state.tr(
              'Save caption tracks beside videos',
              'ভিডিওর সাথে ক্যাপশন সেভ করুন',
            ),
            state.downloadCaptions,
            (v) => state.setSubtitlePreferences(download: v),
          ),
          _switchTile(
            state,
            Icons.closed_caption,
            const Color(0xFFC084FC),
            state.tr('Auto-show captions', 'অটো ক্যাপশন'),
            state.tr(
              'Turn subtitles on when playback starts',
              'চালু হলেই ক্যাপশন দেখান',
            ),
            state.autoCaptions,
            (v) => state.setSubtitlePreferences(autoShow: v),
          ),

          _sectionLabel(state.tr('HISTORY & PRIVACY', 'ইতিহাস ও প্রাইভেসি')),
          _settingTile(
            context,
            Icons.restore_from_trash,
            const Color(0xFF10B981),
            state.tr('Deleted downloads', 'মুছে ফেলা ডাউনলোড'),
            '${state.trash.length} ${state.tr('items in Trash', 'টি ট্র্যাশে আছে')}',
            onTap: () => Navigator.pushNamed(context, '/trash'),
          ),
          _settingTile(
            context,
            Icons.shield_outlined,
            const Color(0xFF22C55E),
            state.tr('AdBlock & Privacy DNS', 'অ্যাডব্লক ও প্রাইভেসি DNS'),
            state.activeDnsProfile.name,
            onTap: () => Navigator.pushNamed(context, '/adblock-dns'),
          ),
          _switchTile(
            state,
            Icons.folder_special,
            const Color(0xFFDC2626),
            state.tr('18+ Adult folder', '১৮+ অ্যাডাল্ট ফোল্ডার'),
            state.tr(
              '50 sites · hidden by default',
              '৫০টি সাইট · ডিফল্টে লুকানো',
            ),
            state.showAdultSites,
            (v) async {
              if (v) {
                await confirmAdultAccess(context, state);
              } else {
                state.setShowAdultSites(false);
              }
            },
          ),
          if (state.showAdultSites)
            _settingTile(
              context,
              Icons.folder_open,
              const Color(0xFFDC2626),
              state.tr('Open 18+ folder', '১৮+ ফোল্ডার খুলুন'),
              state.tr('50 adult sites', '৫০টি অ্যাডাল্ট সাইট'),
              onTap: () => Navigator.pushNamed(context, '/adult-folder'),
            ),

          _sectionLabel(state.tr('APP & SUPPORT', 'অ্যাপ ও সাপোর্ট')),
          _settingTile(
            context,
            Icons.system_update_alt,
            const Color(0xFFEF4444),
            state.tr('Check for updates', 'আপডেট চেক করুন'),
            '${state.tr('Installed', 'ইনস্টলড')}: v$appVersion',
            onTap: () => _checkUpdates(context, state),
          ),
          _settingTile(
            context,
            Icons.feedback_outlined,
            const Color(0xFF8B5CF6),
            state.tr('Send feedback', 'ফিডব্যাক পাঠান'),
            state.tr(
              'Report bugs or request features',
              'বাগ রিপোর্ট বা ফিচার রিকোয়েস্ট',
            ),
            onTap: () => _sendFeedback(state),
          ),
          _sectionLabel(state.tr('CONTACT', 'যোগাযোগ')),
          _settingTile(
            context,
            Icons.chat_bubble_outline,
            const Color(0xFF25D366),
            'WhatsApp',
            '01577102273',
            onTap: () => _openExternal('https://wa.me/8801577102273'),
          ),
          _settingTile(
            context,
            Icons.send_outlined,
            const Color(0xFF229ED9),
            'Telegram',
            '01577102273',
            onTap: () => _openExternal('https://t.me/+8801577102273'),
          ),
          _settingTile(
            context,
            Icons.mail_outline,
            const Color(0xFFEA4335),
            'Gmail',
            'rjtanvir750@gmail.com',
            onTap: () => _openExternal('mailto:rjtanvir750@gmail.com'),
          ),
          _settingTile(
            context,
            Icons.ios_share,
            const Color(0xFF06B6D4),
            state.tr('Share RJ Video', 'RJ Video শেয়ার করুন'),
            state.tr('Recommend to friends', 'বন্ধুদের জানান'),
            onTap: () => _shareApp(context, state),
          ),
          _settingTile(
            context,
            Icons.info_outline,
            Colors.grey,
            state.tr('About RJ Video', 'RJ Video সম্পর্কে'),
            state.tr(
              'Video streaming & downloader',
              'ভিডিও স্ট্রিমিং ও ডাউনলোডার',
            ),
            onTap: () => _showAbout(context, state),
          ),
          _settingTile(
            context,
            Icons.translate,
            const Color(0xFFEF4444),
            state.tr('Language / ভাষা', 'ভাষা / Language'),
            state.language == 'bn' ? 'বাংলা (Bangla)' : 'English',
            trailing: SegmentedButton<String>(
              segments: const [
                ButtonSegment(value: 'bn', label: Text('বাংলা')),
                ButtonSegment(value: 'en', label: Text('EN')),
              ],
              selected: {state.language},
              onSelectionChanged: (sel) => state.setLanguage(sel.first),
            ),
          ),
        ],
      ),
    );
  }

  Widget _sectionLabel(String text) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(4, 18, 4, 8),
      child: Text(
        text,
        style: const TextStyle(
          fontSize: 11,
          fontWeight: FontWeight.bold,
          letterSpacing: 1,
          color: Color(0xFFEF4444),
        ),
      ),
    );
  }

  Widget _quickCard(
    BuildContext context, {
    required IconData icon,
    required Color color,
    required String title,
    required String subtitle,
    required VoidCallback onTap,
  }) {
    return GestureDetector(
      onTap: onTap,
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
              children: [
                Container(
                  padding: const EdgeInsets.all(7),
                  decoration: BoxDecoration(
                    color: color.withValues(alpha: 0.15),
                    borderRadius: BorderRadius.circular(9),
                  ),
                  child: Icon(icon, color: color, size: 18),
                ),
                const Spacer(),
                const Icon(Icons.chevron_right, size: 18, color: Colors.grey),
              ],
            ),
            const SizedBox(height: 10),
            Text(
              title,
              style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 14),
            ),
            Text(
              subtitle,
              style: const TextStyle(fontSize: 11, color: Colors.grey),
            ),
          ],
        ),
      ),
    );
  }

  Widget _settingTile(
    BuildContext context,
    IconData icon,
    Color color,
    String title,
    String subtitle, {
    VoidCallback? onTap,
    Widget? trailing,
  }) {
    return Card(
      margin: const EdgeInsets.only(bottom: 8),
      color: const Color(0xFF1F1F24),
      elevation: 0,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(14),
        side: const BorderSide(color: Colors.white10),
      ),
      child: ListTile(
        leading: Container(
          padding: const EdgeInsets.all(8),
          decoration: BoxDecoration(
            color: color.withValues(alpha: 0.15),
            borderRadius: BorderRadius.circular(10),
          ),
          child: Icon(icon, color: color, size: 20),
        ),
        title: Text(
          title,
          style: const TextStyle(fontWeight: FontWeight.w600, fontSize: 14),
        ),
        subtitle: Text(
          subtitle,
          style: const TextStyle(color: Colors.grey, fontSize: 11),
        ),
        trailing: trailing ?? const Icon(Icons.chevron_right, size: 20),
        onTap: trailing != null ? null : onTap,
      ),
    );
  }

  Widget _switchTile(
    AppState state,
    IconData icon,
    Color color,
    String title,
    String subtitle,
    bool value,
    ValueChanged<bool> onChanged,
  ) {
    return Card(
      margin: const EdgeInsets.only(bottom: 8),
      color: const Color(0xFF1F1F24),
      elevation: 0,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(14),
        side: const BorderSide(color: Colors.white10),
      ),
      child: SwitchListTile(
        value: value,
        activeColor: const Color(0xFFEF4444),
        secondary: Container(
          padding: const EdgeInsets.all(8),
          decoration: BoxDecoration(
            color: color.withValues(alpha: 0.15),
            borderRadius: BorderRadius.circular(10),
          ),
          child: Icon(icon, color: color, size: 20),
        ),
        title: Text(
          title,
          style: const TextStyle(fontWeight: FontWeight.w600, fontSize: 14),
        ),
        subtitle: Text(
          subtitle,
          style: const TextStyle(color: Colors.grey, fontSize: 11),
        ),
        onChanged: onChanged,
      ),
    );
  }

  void _pickRegion(BuildContext context, AppState state) {
    showModalBottomSheet(
      context: context,
      backgroundColor: const Color(0xFF1F1F24),
      builder: (ctx) => ListView(
        shrinkWrap: true,
        children: [
          Padding(
            padding: const EdgeInsets.all(14),
            child: Text(
              state.tr('Content region', 'কনটেন্ট রিজিয়ন'),
              style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 16),
            ),
          ),
          ...contentRegions.map((region) {
            final selected = region.code == state.regionCode;
            return ListTile(
              leading: Icon(
                selected ? Icons.radio_button_checked : Icons.radio_button_off,
                color: selected ? const Color(0xFFEF4444) : Colors.grey,
              ),
              title: Text('${region.name} (${region.code})'),
              onTap: () {
                state.setRegion(region.code);
                Navigator.pop(ctx);
              },
            );
          }),
        ],
      ),
    );
  }

  void _pickCaptionLanguage(BuildContext context, AppState state) {
    showModalBottomSheet(
      context: context,
      backgroundColor: const Color(0xFF1F1F24),
      builder: (ctx) => ListView(
        shrinkWrap: true,
        children: [
          Padding(
            padding: const EdgeInsets.all(14),
            child: Text(
              state.tr('Preferred language', 'পছন্দের ভাষা'),
              style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 16),
            ),
          ),
          ...captionLanguages.map((row) {
            final selected = row[0] == state.captionLang;
            return ListTile(
              leading: Icon(
                selected ? Icons.radio_button_checked : Icons.radio_button_off,
                color: selected ? const Color(0xFFEF4444) : Colors.grey,
              ),
              title: Text(row[1]),
              onTap: () {
                state.setCaptionLanguage(row[0]);
                Navigator.pop(ctx);
              },
            );
          }),
        ],
      ),
    );
  }

  Future<void> _checkUpdates(BuildContext context, AppState state) async {
    showDialog(
      context: context,
      barrierDismissible: false,
      builder: (_) => const Center(
        child: CircularProgressIndicator(color: Color(0xFFEF4444)),
      ),
    );
    String latest = '';
    String? apkUrl;
    String? error;
    try {
      final res = await Dio().get(
        'https://api.github.com/repos/rjtanvir750-ops/RJ-Vibe/releases/latest',
        options: Options(
          headers: {'Accept': 'application/vnd.github+json'},
          receiveTimeout: const Duration(seconds: 12),
        ),
      );
      final data = res.data as Map<String, dynamic>;
      latest = (data['tag_name'] ?? data['name'] ?? '').toString();
      final assets = data['assets'];
      if (assets is List) {
        for (final a in assets) {
          if (a is Map && (a['name']?.toString().endsWith('.apk') ?? false)) {
            apkUrl = a['browser_download_url']?.toString();
            break;
          }
        }
      }
    } catch (e) {
      error = e.toString();
    }
    if (!context.mounted) return;
    Navigator.pop(context);

    final isNewer =
        latest.replaceAll('v', '').isNotEmpty &&
        latest.replaceAll('v', '') != appVersion;
    showDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        backgroundColor: const Color(0xFF1F1F24),
        title: Text(state.tr('Check for updates', 'আপডেট চেক করুন')),
        content: Text(
          error != null
              ? state.tr(
                  'Could not reach GitHub. Installed version: v$appVersion.',
                  'GitHub-এ পৌঁছানো যায়নি। ইনস্টলড ভার্সন: v$appVersion।',
                )
              : latest.isEmpty
              ? state.tr(
                  'No published release yet. Installed version: v$appVersion.',
                  'এখনো কোনো রিলিজ প্রকাশ হয়নি। ইনস্টলড ভার্সন: v$appVersion।',
                )
              : state.tr(
                  'Installed: v$appVersion\nLatest release: $latest${isNewer ? '\n\nA newer build is available.' : '\n\nYou are up to date.'}',
                  'ইনস্টলড: v$appVersion\nসর্বশেষ রিলিজ: $latest${isNewer ? '\n\nনতুন বিল্ড পাওয়া গেছে।' : '\n\nআপনি আপডেটেড।'}',
                ),
          style: const TextStyle(fontSize: 13),
        ),
        actions: [
          if (isNewer && apkUrl != null)
            TextButton(
              onPressed: () {
                Navigator.pop(ctx);
                _downloadAndInstallUpdate(context, state, apkUrl!);
              },
              child: Text(
                state.tr('Download & install', 'ডাউনলোড ও ইন্সটল করুন'),
                style: const TextStyle(
                  color: Color(0xFFEF4444),
                  fontWeight: FontWeight.bold,
                ),
              ),
            ),
          TextButton(
            onPressed: () async {
              Navigator.pop(ctx);
              final uri = Uri.parse(
                'https://github.com/rjtanvir750-ops/RJ-Vibe/releases',
              );
              if (await canLaunchUrl(uri)) {
                await launchUrl(uri, mode: LaunchMode.externalApplication);
              }
            },
            child: Text(state.tr('Open releases', 'রিলিজ খুলুন')),
          ),
          TextButton(
            onPressed: () => Navigator.pop(ctx),
            child: Text(state.tr('Close', 'বন্ধ')),
          ),
        ],
      ),
    );
  }

  Future<void> _downloadAndInstallUpdate(
    BuildContext context,
    AppState state,
    String apkUrl,
  ) async {
    final dir = await getTemporaryDirectory();
    final file = File('${dir.path}/rjvibe-update.apk');
    final cancelToken = CancelToken();
    var progress = -1.0;
    StateSetter? dialogSetState;

    if (!context.mounted) return;
    showDialog<void>(
      context: context,
      barrierDismissible: false,
      builder: (dctx) => StatefulBuilder(
        builder: (dctx, setDialogState) {
          dialogSetState = setDialogState;
          return AlertDialog(
            backgroundColor: const Color(0xFF1F1F24),
            title: Text(state.tr('Downloading update', 'আপডেট ডাউনলোড হচ্ছে')),
            content: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                LinearProgressIndicator(
                  value: progress < 0 ? null : progress,
                  color: const Color(0xFFEF4444),
                ),
                const SizedBox(height: 10),
                Text(
                  progress < 0
                      ? state.tr('Downloading…', 'ডাউনলোড হচ্ছে…')
                      : '${(progress * 100).round()}%',
                  style: const TextStyle(fontSize: 12, color: Colors.grey),
                ),
              ],
            ),
            actions: [
              TextButton(
                onPressed: () {
                  cancelToken.cancel('Cancelled');
                  Navigator.pop(dctx);
                },
                child: Text(state.tr('Cancel', 'বাতিল')),
              ),
            ],
          );
        },
      ),
    );

    bool downloaded = false;
    try {
      await Dio().download(
        apkUrl,
        file.path,
        cancelToken: cancelToken,
        onReceiveProgress: (received, total) {
          if (total > 0) {
            dialogSetState?.call(() {
              progress = received / total;
            });
          }
        },
      );
      downloaded = await file.exists() && await file.length() > 0;
    } catch (_) {
      downloaded = false;
    }
    if (!context.mounted) return;
    Navigator.pop(context);

    if (!downloaded) {
      showAppSnackBar(
        context,
        state.tr(
          'Update download failed. Try again from the releases page.',
          'আপডেট ডাউনলোড ব্যর্থ। রিলিজ পেজ থেকে আবার চেষ্টা করুন।',
        ),
        isError: true,
      );
      return;
    }

    var ok = false;
    try {
      ok =
          await const MethodChannel('rjvibe/update')
              .invokeMethod<bool>('installApk', {'path': file.path}) ??
          false;
    } catch (_) {
      ok = false;
    }
    if (!ok && context.mounted) {
      showAppSnackBar(
        context,
        state.tr(
          'Could not open the installer. Opening the releases page…',
          'ইন্সটলার খোলা যায়নি। রিলিজ পেজ খোলা হচ্ছে…',
        ),
        isError: true,
      );
      final uri = Uri.parse(
        'https://github.com/rjtanvir750-ops/RJ-Vibe/releases',
      );
      if (await canLaunchUrl(uri)) {
        await launchUrl(uri, mode: LaunchMode.externalApplication);
      }
    }
  }

  Future<void> _openExternal(String url) async {
    final uri = Uri.parse(url);
    if (await canLaunchUrl(uri)) {
      await launchUrl(uri, mode: LaunchMode.externalApplication);
    }
  }

  Future<void> _sendFeedback(AppState state) async {
    final uri = Uri.parse(
      'mailto:rjtanvir750@gmail.com?subject=RJ%20Video%20feedback%20v$appVersion',
    );
    if (await canLaunchUrl(uri)) {
      await launchUrl(uri);
    }
  }

  Future<void> _shareApp(BuildContext context, AppState state) async {
    const text =
        'RJ Video — stream & download videos from any site. '
        'https://github.com/rjtanvir750-ops/RJ-Vibe';
    await Clipboard.setData(const ClipboardData(text: text));
    if (!context.mounted) return;
    showAppSnackBar(
      context,
      state.tr(
        'Invite link copied — paste it in WhatsApp or Messenger.',
        'ইনভাইট লিংক কপি হয়েছে — WhatsApp-এ পেস্ট করুন।',
      ),
    );
  }

  void _showAbout(BuildContext context, AppState state) {
    showDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        backgroundColor: const Color(0xFF1F1F24),
        title: Row(
          children: [
            Container(
              padding: const EdgeInsets.all(6),
              decoration: BoxDecoration(
                color: const Color(0xFFEF4444),
                borderRadius: BorderRadius.circular(8),
              ),
              child: const Icon(
                Icons.play_arrow_rounded,
                color: Colors.white,
                size: 18,
              ),
            ),
            const SizedBox(width: 8),
            const Text('RJ Video'),
          ],
        ),
        content: Text(
          state.tr(
            'Version v$appVersion\n\nA dark video browser, player and downloader: YouTube streams are extracted on-device, direct MP4 links and HLS (.m3u8) streams download without a server, and private media stays behind a PIN.\n\nCreated by Tanvir Hossan Rashed.\nWhatsApp / Telegram: 01577102273\nGmail: rjtanvir750@gmail.com',
            'ভার্সন v$appVersion\n\nডার্ক ভিডিও ব্রাউজার, প্লেয়ার ও ডাউনলোডার: YouTube স্ট্রিম ফোনেই বের করা হয়, সরাসরি MP4 ও HLS (.m3u8) স্ট্রিম সার্ভার ছাড়াই ডাউনলোড হয়, প্রাইভেট মিডিয়া পিনে সুরক্ষিত থাকে।\n\nনির্মাতা: Tanvir Hossan Rashed।\nWhatsApp / Telegram: 01577102273\nGmail: rjtanvir750@gmail.com',
          ),
          style: const TextStyle(fontSize: 13),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx),
            child: Text(state.tr('Close', 'বন্ধ')),
          ),
        ],
      ),
    );
  }
}
