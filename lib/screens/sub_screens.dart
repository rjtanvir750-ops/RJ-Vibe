import 'package:flutter/material.dart';
import 'package:url_launcher/url_launcher.dart';

import '../data/seed_data.dart';
import '../state/app_state.dart';
import '../utils/formatters.dart';

class DownloadSettingsScreen extends StatefulWidget {
  const DownloadSettingsScreen({super.key});

  @override
  State<DownloadSettingsScreen> createState() => _DownloadSettingsScreenState();
}

class _DownloadSettingsScreenState extends State<DownloadSettingsScreen> {
  final TextEditingController _serverCtrl = TextEditingController();
  bool _syncedText = false;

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

  @override
  Widget build(BuildContext context) {
    final state = AppStateScope.of(context);
    const qualities = ['4K', '1080p', '720p', '480p', '320 kbps'];
    const formats = ['MP4', 'MP3'];

    return Scaffold(
      appBar: AppBar(
        backgroundColor: const Color(0xFF131317),
        title: Text(state.tr('Download Settings', 'ডাউনলোড সেটিংস')),
      ),
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          ListTile(
            title: Text(state.tr('Preferred Quality', 'পছন্দের কোয়ালিটি')),
            trailing: DropdownButton<String>(
              value: qualities.contains(state.preferredQuality) ? state.preferredQuality : '1080p',
              dropdownColor: const Color(0xFF1F1F24),
              items: qualities.map((q) => DropdownMenuItem(value: q, child: Text(q))).toList(),
              onChanged: (v) {
                if (v != null) state.updateDownloadSettings(quality: v);
              },
            ),
          ),
          ListTile(
            title: Text(state.tr('Preferred Format', 'পছন্দের ফরম্যাট')),
            trailing: DropdownButton<String>(
              value: formats.contains(state.preferredFormat) ? state.preferredFormat : 'MP4',
              dropdownColor: const Color(0xFF1F1F24),
              items: formats.map((f) => DropdownMenuItem(value: f, child: Text(f))).toList(),
              onChanged: (v) {
                if (v != null) state.updateDownloadSettings(format: v);
              },
            ),
          ),
          SwitchListTile(
            value: state.downloadViaMobileData,
            activeColor: const Color(0xFFEF4444),
            onChanged: (v) => state.updateDownloadSettings(mobileData: v),
            title: Text(state.tr('Download over Mobile Data', 'মোবাইল ডেটা দিয়ে ডাউনলোড')),
          ),
          const Divider(color: Colors.white12, height: 28),
          Text(
            state.tr('Optional RJ Vibe Extractor Server URL', 'ঐচ্ছিক RJ Vibe সার্ভার URL'),
            style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 14),
          ),
          const SizedBox(height: 6),
          Text(
            state.tr(
              'If you host the RJ Vibe Node/Express backend (with yt-dlp), enter its URL here to download YouTube/TikTok links directly.',
              'আপনি যদি yt-dlp সহ RJ Vibe সার্ভার চালান, তাহলে তার URL এখানে দিলে YouTube/TikTok সরাসরি ডাউনলোড করা যাবে।',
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
              border: OutlineInputBorder(borderRadius: BorderRadius.circular(12), borderSide: BorderSide.none),
            ),
          ),
          const SizedBox(height: 10),
          ElevatedButton(
            style: ElevatedButton.styleFrom(backgroundColor: const Color(0xFFEF4444)),
            onPressed: () {
              state.updateDownloadSettings(serverUrl: _serverCtrl.text);
              showAppSnackBar(context, state.tr('Server URL saved', 'সার্ভার URL সেভ হয়েছে'));
            },
            child: Text(state.tr('Save Server URL', 'সার্ভার URL সেভ করুন'), style: const TextStyle(color: Colors.white)),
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
            value: state.pipMode,
            onChanged: (v) => state.updatePlayerSettings(pip: v),
            title: Text(state.tr('Picture-in-Picture', 'পিকচার-ইন-পিকচার')),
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
              value: intervals.contains(state.skipIntervalSec) ? state.skipIntervalSec : 10,
              dropdownColor: const Color(0xFF1F1F24),
              items: intervals.map((s) => DropdownMenuItem(value: s, child: Text('${s}s'))).toList(),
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
            title: Text(state.tr('Download Completed', 'ডাউনলোড সম্পন্ন অ্যালার্ট')),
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
        title: Text(state.tr('AdBlock & Privacy DNS', 'অ্যাডব্লক ও প্রাইভেসি DNS')),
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
                Icon(Icons.shield, color: state.isAdBlockEnabled ? Colors.greenAccent : Colors.grey, size: 30),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        state.isAdBlockEnabled
                            ? state.tr('Browser Ad & Tracker Shield Active', 'ব্রাউজার অ্যাডব্লক শিল্ড চালু')
                            : state.tr('AdBlock Shield Disabled', 'অ্যাডব্লক শিল্ড বন্ধ'),
                        style: const TextStyle(fontWeight: FontWeight.bold),
                      ),
                      Text(
                        '${state.adsBlockedCount} ${state.tr('requests blocked in browser', 'টি রিকোয়েস্ট ব্লক হয়েছে')}',
                        style: const TextStyle(color: Colors.grey, fontSize: 12),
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
                  selected ? Icons.radio_button_checked : Icons.radio_button_off,
                  color: selected ? const Color(0xFFEF4444) : Colors.grey,
                ),
                title: Text(dns.name, style: const TextStyle(fontWeight: FontWeight.bold)),
                subtitle: Text('${dns.endpoint} • ${dns.description}', style: const TextStyle(fontSize: 12, color: Colors.grey)),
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
      return q.isEmpty || p.name.toLowerCase().contains(q) || p.description.toLowerCase().contains(q);
    }).toList();

    return Scaffold(
      appBar: AppBar(
        backgroundColor: const Color(0xFF131317),
        title: Text(state.tr('Site Directory (100 Portals)', 'সাইট ডিরেক্টরি (১০০ পোর্টাল)')),
      ),
      body: Column(
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 8, 16, 8),
            child: TextField(
              onChanged: (v) => setState(() => _query = v),
              decoration: InputDecoration(
                hintText: state.tr('Search 100 portals...', '১০০টি সাইটের মধ্যে খুঁজুন...'),
                prefixIcon: const Icon(Icons.search, color: Color(0xFFEF4444)),
                filled: true,
                fillColor: const Color(0xFF1F1F24),
                border: OutlineInputBorder(borderRadius: BorderRadius.circular(14), borderSide: BorderSide.none),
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
                    Navigator.popUntil(context, (r) => r.settings.name == '/main' || r.isFirst);
                    state.openInAppBrowser(portal.url);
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
                              child: Text('${portal.number}', style: const TextStyle(fontSize: 10, color: Colors.white, fontWeight: FontWeight.bold)),
                            ),
                            const Icon(Icons.open_in_browser, size: 16, color: Colors.white54),
                          ],
                        ),
                        const Spacer(),
                        Text(portal.name, maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 13)),
                        const SizedBox(height: 3),
                        Text(portal.description, maxLines: 2, overflow: TextOverflow.ellipsis, style: const TextStyle(fontSize: 10, color: Colors.grey)),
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
  State<AIModelsDirectoryScreen> createState() => _AIModelsDirectoryScreenState();
}

class _AIModelsDirectoryScreenState extends State<AIModelsDirectoryScreen> {
  String _category = 'All';
  String _query = '';

  static const _categories = ['All', 'LLM', 'Coding', 'Image & Video', 'Audio & Voice', 'Open Source'];

  @override
  Widget build(BuildContext context) {
    final state = AppStateScope.of(context);
    final q = _query.trim().toLowerCase();
    final filtered = freeAiModels.where((m) {
      final catOk = _category == 'All' || m.category == _category;
      final qOk = q.isEmpty ||
          m.name.toLowerCase().contains(q) ||
          m.provider.toLowerCase().contains(q) ||
          m.description.toLowerCase().contains(q);
      return catOk && qOk;
    }).toList();

    return Scaffold(
      appBar: AppBar(
        backgroundColor: const Color(0xFF131317),
        title: Text(state.tr('50 Free Viral AI Models', '৫০টি ফ্রি ভাইরাল AI মডেল')),
      ),
      body: Column(
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 8, 16, 8),
            child: TextField(
              onChanged: (v) => setState(() => _query = v),
              decoration: InputDecoration(
                hintText: state.tr('Search AI & GitHub models...', 'AI ও GitHub মডেল খুঁজুন...'),
                prefixIcon: const Icon(Icons.search, color: Color(0xFFEF4444)),
                filled: true,
                fillColor: const Color(0xFF1F1F24),
                border: OutlineInputBorder(borderRadius: BorderRadius.circular(14), borderSide: BorderSide.none),
              ),
            ),
          ),
          SizedBox(
            height: 44,
            child: ListView.builder(
              scrollDirection: Axis.horizontal,
              padding: const EdgeInsets.symmetric(horizontal: 12),
              itemCount: _categories.length,
              itemBuilder: (_, i) {
                final cat = _categories[i];
                final active = _category == cat;
                return Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 4),
                  child: ChoiceChip(
                    label: Text(cat),
                    selected: active,
                    selectedColor: const Color(0xFFEF4444),
                    backgroundColor: const Color(0xFF1F1F24),
                    labelStyle: TextStyle(color: active ? Colors.white : Colors.white70, fontSize: 12),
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
                      child: Text('${m.id}', style: const TextStyle(color: Colors.white, fontSize: 12, fontWeight: FontWeight.bold)),
                    ),
                    title: Row(
                      children: [
                        Expanded(child: Text(m.name, style: const TextStyle(fontWeight: FontWeight.bold))),
                        Container(
                          padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 2),
                          decoration: BoxDecoration(color: Colors.black38, borderRadius: BorderRadius.circular(8)),
                          child: Text(m.badge, style: const TextStyle(fontSize: 10, color: Color(0xFFEF4444))),
                        ),
                      ],
                    ),
                    subtitle: Text('${m.provider} • ${m.description}', style: const TextStyle(fontSize: 12, color: Colors.grey)),
                    trailing: IconButton(
                      tooltip: 'Open externally',
                      icon: const Icon(Icons.open_in_new, size: 18),
                      onPressed: () async {
                        final uri = Uri.parse(m.url);
                        if (await canLaunchUrl(uri)) {
                          await launchUrl(uri, mode: LaunchMode.externalApplication);
                        }
                      },
                    ),
                    onTap: () {
                      Navigator.popUntil(context, (r) => r.settings.name == '/main' || r.isFirst);
                      state.openInAppBrowser(m.url);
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
