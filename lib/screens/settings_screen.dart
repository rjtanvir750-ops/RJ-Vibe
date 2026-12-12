import 'package:flutter/material.dart';
import '../state/app_state.dart';

class SettingsScreen extends StatelessWidget {
  const SettingsScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final state = AppStateScope.of(context);

    return Scaffold(
      appBar: AppBar(
        backgroundColor: const Color(0xFF131317),
        title: Text(state.tr('Settings', 'সেটিংস'), style: const TextStyle(fontWeight: FontWeight.bold)),
        actions: [
          Container(
            margin: const EdgeInsets.only(right: 16),
            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
            decoration: BoxDecoration(color: const Color(0xFF1F1F24), borderRadius: BorderRadius.circular(12)),
            child: const Text('v1.2.6', style: TextStyle(color: Color(0xFFEF4444), fontSize: 12)),
          ),
        ],
      ),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(16, 8, 16, 110),
        children: [
          Card(
            color: const Color(0xFF1F1F24),
            child: ListTile(
              leading: const Icon(Icons.lock, color: Color(0xFFEF4444)),
              title: Text(state.tr('Private Vault', 'প্রাইভেট ভল্ট'), style: const TextStyle(fontWeight: FontWeight.bold)),
              subtitle: Text(
                state.hasVaultPin
                    ? state.tr('PIN protected • Tap to open', 'পিন সুরক্ষিত • খুলতে ট্যাপ করুন')
                    : state.tr('Hide private media behind a PIN', 'গোপন ভিডিও পিন দিয়ে লুকিয়ে রাখুন'),
              ),
              trailing: ElevatedButton(
                style: ElevatedButton.styleFrom(backgroundColor: const Color(0xFFEF4444)),
                onPressed: () => Navigator.pushNamed(context, '/vault'),
                child: Text(
                  state.hasVaultPin ? state.tr('OPEN', 'খুলুন') : state.tr('SET PIN', 'পিন সেট'),
                  style: const TextStyle(color: Colors.white, fontSize: 12),
                ),
              ),
            ),
          ),
          const SizedBox(height: 10),
          Card(
            color: const Color(0xFF1F1F24),
            child: ListTile(
              leading: const Icon(Icons.language, color: Color(0xFFEF4444)),
              title: Text(state.tr('Language / ভাষা', 'ভাষা / Language'), style: const TextStyle(fontWeight: FontWeight.w600)),
              subtitle: Text(state.language == 'bn' ? 'বাংলা (Bangla)' : 'English'),
              trailing: SegmentedButton<String>(
                segments: const [
                  ButtonSegment(value: 'bn', label: Text('বাংলা')),
                  ButtonSegment(value: 'en', label: Text('EN')),
                ],
                selected: {state.language},
                onSelectionChanged: (sel) => state.setLanguage(sel.first),
              ),
            ),
          ),
          const SizedBox(height: 10),
          _settingTile(
            context,
            Icons.download,
            state.tr('Download settings', 'ডাউনলোড সেটিংস'),
            '${state.preferredQuality} • ${state.preferredFormat}',
            '/download-settings',
          ),
          _settingTile(
            context,
            Icons.play_circle,
            state.tr('Player', 'প্লেয়ার সেটিংস'),
            state.tr('Speed, skip interval, gestures', 'স্পিড, স্কিপ ও জেসচার'),
            '/player-settings',
          ),
          _settingTile(
            context,
            Icons.notifications,
            state.tr('Notifications', 'নোটিফিকেশন'),
            state.tr('Download alerts', 'ডাউনলোড অ্যালার্ট'),
            '/notifications',
          ),
          _settingTile(
            context,
            Icons.person,
            state.tr('Accounts', 'অ্যাকাউন্টস'),
            state.profileName,
            '/profile',
          ),
          _settingTile(
            context,
            Icons.shield,
            state.tr('AdBlock & Privacy DNS', 'অ্যাডব্লক ও প্রাইভেসি DNS'),
            state.activeDnsProfile.name,
            '/adblock-dns',
          ),
          _settingTile(
            context,
            Icons.auto_awesome,
            state.tr('50 Free AI Models', '৫০টি ফ্রি AI মডেল'),
            state.tr('ChatGPT, Claude, Gemini, DeepSeek & GitHub', 'ফ্রি AI ও GitHub মডেল ডিরেক্টরি'),
            '/ai-models',
          ),
          _settingTile(
            context,
            Icons.public,
            state.tr('Site Directory (100+ Portals)', 'সাইট ডিরেক্টরি (১০০+ সাইট)'),
            state.tr('Bangla, sports, cinema, music & news', 'বাংলা ও আন্তর্জাতিক মিডিয়া পোর্টাল'),
            '/site-directory',
          ),
        ],
      ),
    );
  }

  Widget _settingTile(BuildContext context, IconData icon, String title, String sub, String route) {
    return Card(
      color: const Color(0xFF1F1F24),
      margin: const EdgeInsets.only(bottom: 8),
      child: ListTile(
        leading: Icon(icon, color: const Color(0xFFEF4444)),
        title: Text(title, style: const TextStyle(fontWeight: FontWeight.w600)),
        subtitle: Text(sub, style: const TextStyle(color: Colors.grey, fontSize: 12)),
        trailing: const Icon(Icons.chevron_right),
        onTap: () => Navigator.pushNamed(context, route),
      ),
    );
  }
}
