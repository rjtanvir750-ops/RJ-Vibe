import 'package:flutter/material.dart';
import '../state/app_state.dart';
import '../utils/formatters.dart';

class ProfileScreen extends StatelessWidget {
  const ProfileScreen({super.key});

  void _editProfileDialog(BuildContext context, AppState state) {
    final nameCtrl = TextEditingController(text: state.profileName);
    final emailCtrl = TextEditingController(text: state.profileEmail);

    showDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        backgroundColor: const Color(0xFF1F1F24),
        title: Text(state.tr('Edit Profile', 'প্রোফাইল এডিট')),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            TextField(
              controller: nameCtrl,
              decoration: InputDecoration(labelText: state.tr('Name', 'নাম')),
            ),
            const SizedBox(height: 10),
            TextField(
              controller: emailCtrl,
              decoration: InputDecoration(labelText: state.tr('Email', 'ইমেইল')),
            ),
          ],
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx), child: Text(state.tr('Cancel', 'বাতিল'))),
          ElevatedButton(
            style: ElevatedButton.styleFrom(backgroundColor: const Color(0xFFEF4444)),
            onPressed: () {
              state.updateProfile(nameCtrl.text, emailCtrl.text);
              Navigator.pop(ctx);
              showAppSnackBar(context, state.tr('Profile updated', 'প্রোফাইল আপডেট হয়েছে'));
            },
            child: Text(state.tr('Save', 'সেভ'), style: const TextStyle(color: Colors.white)),
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final state = AppStateScope.of(context);

    return Scaffold(
      appBar: AppBar(
        backgroundColor: const Color(0xFF131317),
        title: Text(state.tr('Profile & Accounts', 'প্রোফাইল ও অ্যাকাউন্টস')),
      ),
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          Card(
            color: const Color(0xFF1F1F24),
            child: ListTile(
              leading: CircleAvatar(
                radius: 24,
                backgroundColor: const Color(0xFFEF4444),
                child: Text(
                  state.profileName.isNotEmpty ? state.profileName[0].toUpperCase() : 'R',
                  style: const TextStyle(color: Colors.white, fontWeight: FontWeight.bold, fontSize: 18),
                ),
              ),
              title: Text(state.profileName, style: const TextStyle(fontWeight: FontWeight.bold)),
              subtitle: Text(state.profileEmail, style: const TextStyle(color: Colors.grey, fontSize: 12)),
              trailing: IconButton(
                icon: const Icon(Icons.edit_outlined, color: Color(0xFFEF4444)),
                onPressed: () => _editProfileDialog(context, state),
              ),
            ),
          ),
          const SizedBox(height: 12),
          Row(
            children: [
              _statBox(state.tr('Downloads', 'ডাউনলোড'), '${state.downloads.length}'),
              const SizedBox(width: 10),
              _statBox(state.tr('Watch Later', 'পরে দেখুন'), '${state.watchLater.length}'),
              const SizedBox(width: 10),
              _statBox(state.tr('Storage', 'স্টোরেজ'), formatBytes(state.totalStorageUsedBytes)),
            ],
          ),
          const SizedBox(height: 20),
          Text(
            state.tr('Connected Platforms', 'সংযুক্ত প্ল্যাটফর্ম'),
            style: const TextStyle(fontSize: 16, fontWeight: FontWeight.bold),
          ),
          const SizedBox(height: 8),
          ...state.siteAccounts.map((acc) => Card(
                color: const Color(0xFF1F1F24),
                margin: const EdgeInsets.only(bottom: 8),
                child: ListTile(
                  title: Text(acc.name, style: const TextStyle(fontWeight: FontWeight.bold)),
                  subtitle: Text(
                    acc.isSignedIn
                        ? '${state.tr('Signed in as', 'সাইন-ইন')}: ${acc.username}'
                        : state.tr('Not signed in', 'সাইন-ইন করা নেই'),
                    style: TextStyle(color: acc.isSignedIn ? Colors.greenAccent : Colors.grey, fontSize: 12),
                  ),
                  trailing: OutlinedButton(
                    style: OutlinedButton.styleFrom(
                      side: BorderSide(color: acc.isSignedIn ? Colors.white24 : const Color(0xFFEF4444)),
                    ),
                    onPressed: () {
                      if (acc.isSignedIn) {
                        state.toggleAccountSignedIn(acc.id);
                      } else {
                        state.toggleAccountSignedIn(acc.id);
                        Navigator.popUntil(context, (r) => r.settings.name == '/main' || r.isFirst);
                        state.openInAppBrowser(acc.loginUrl);
                      }
                    },
                    child: Text(
                      acc.isSignedIn ? state.tr('Sign out', 'সাইন আউট') : state.tr('Sign in', 'সাইন ইন'),
                      style: TextStyle(color: acc.isSignedIn ? Colors.white70 : const Color(0xFFEF4444)),
                    ),
                  ),
                ),
              )),
        ],
      ),
    );
  }

  Widget _statBox(String label, String value) {
    return Expanded(
      child: Container(
        padding: const EdgeInsets.symmetric(vertical: 12, horizontal: 8),
        decoration: BoxDecoration(
          color: const Color(0xFF1F1F24),
          borderRadius: BorderRadius.circular(12),
          border: Border.all(color: Colors.white10),
        ),
        child: Column(
          children: [
            Text(value, style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 16, color: Color(0xFFEF4444))),
            const SizedBox(height: 2),
            Text(label, style: const TextStyle(fontSize: 11, color: Colors.grey)),
          ],
        ),
      ),
    );
  }
}
