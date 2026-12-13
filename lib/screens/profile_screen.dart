import 'package:flutter/material.dart';
import 'package:webview_flutter/webview_flutter.dart';

import '../models/app_models.dart';
import '../state/app_state.dart';
import '../utils/formatters.dart';

class ProfileScreen extends StatefulWidget {
  const ProfileScreen({super.key});

  @override
  State<ProfileScreen> createState() => _ProfileScreenState();
}

class _ProfileScreenState extends State<ProfileScreen> {
  final Map<String, bool> _cookieSigned = {};
  bool _checkedCookies = false;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) => _refreshCookieStatus());
  }

  /// Sign-in status comes from the real browser session cookies for each
  /// site, so it matches what the built-in browser is actually logged into.
  Future<void> _refreshCookieStatus() async {
    if (!mounted) return;
    final state = AppStateScope.of(context);
    for (final acc in state.siteAccounts) {
      try {
        final uri = Uri.tryParse(acc.loginUrl);
        if (uri == null) continue;
        final cookies = await WebViewCookieManager().getCookies(domain: uri);
        _cookieSigned[acc.id] = cookies.any((c) {
          final n = c.name.toLowerCase();
          return n.contains('session') ||
              n.contains('sid') ||
              n.contains('auth') ||
              n.contains('c_user') ||
              n.contains('token') ||
              n.contains('login');
        });
      } catch (_) {}
    }
    _checkedCookies = true;
    if (mounted) setState(() {});
  }

  bool _isSigned(AppState state, SiteAccount acc) => _checkedCookies
      ? (_cookieSigned[acc.id] ?? acc.isSignedIn)
      : acc.isSignedIn;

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
              decoration: InputDecoration(
                labelText: state.tr('Email', 'ইমেইল'),
              ),
            ),
          ],
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx),
            child: Text(state.tr('Cancel', 'বাতিল')),
          ),
          ElevatedButton(
            style: ElevatedButton.styleFrom(
              backgroundColor: const Color(0xFFEF4444),
            ),
            onPressed: () {
              state.updateProfile(nameCtrl.text, emailCtrl.text);
              Navigator.pop(ctx);
              showAppSnackBar(
                context,
                state.tr('Profile updated', 'প্রোফাইল আপডেট হয়েছে'),
              );
            },
            child: Text(
              state.tr('Save', 'সেভ'),
              style: const TextStyle(color: Colors.white),
            ),
          ),
        ],
      ),
    );
  }

  Widget _brandTile(SiteAccount acc) {
    IconData icon;
    Color? bg;
    Gradient? gradient;
    switch (acc.id) {
      case 'instagram':
        icon = Icons.camera_alt_rounded;
        gradient = const LinearGradient(
          colors: [Color(0xFFFA7E1E), Color(0xFFD62976), Color(0xFF962FBF)],
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
        );
        break;
      case 'facebook':
        icon = Icons.facebook;
        bg = const Color(0xFF1877F2);
        break;
      case 'tiktok':
        icon = Icons.music_note;
        bg = Colors.black;
        break;
      case 'x':
        icon = Icons.close;
        bg = Colors.black;
        break;
      case 'youtube':
      default:
        icon = Icons.play_circle_fill;
        bg = const Color(0xFFFF0000);
        break;
    }
    return Container(
      width: 46,
      height: 46,
      decoration: BoxDecoration(
        gradient: gradient,
        color: gradient == null ? bg : null,
        borderRadius: BorderRadius.circular(12),
      ),
      child: Icon(icon, color: Colors.white, size: 24),
    );
  }

  @override
  Widget build(BuildContext context) {
    final state = AppStateScope.of(context);

    return Scaffold(
      appBar: AppBar(
        backgroundColor: const Color(0xFF131317),
        title: Text(state.tr('Profile', 'প্রোফাইল')),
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
                  state.profileName.isNotEmpty
                      ? state.profileName[0].toUpperCase()
                      : 'R',
                  style: const TextStyle(
                    color: Colors.white,
                    fontWeight: FontWeight.bold,
                    fontSize: 18,
                  ),
                ),
              ),
              title: Text(
                state.profileName,
                style: const TextStyle(fontWeight: FontWeight.bold),
              ),
              subtitle: Text(
                state.profileEmail,
                style: const TextStyle(color: Colors.grey, fontSize: 12),
              ),
              trailing: IconButton(
                icon: const Icon(Icons.edit_outlined, color: Color(0xFFEF4444)),
                onPressed: () => _editProfileDialog(context, state),
              ),
            ),
          ),
          const SizedBox(height: 12),
          Row(
            children: [
              _statBox(
                state.tr('Downloads', 'ডাউনলোড'),
                '${state.downloads.length}',
              ),
              const SizedBox(width: 10),
              _statBox(
                state.tr('Watch Later', 'পরে দেখুন'),
                '${state.watchLater.length}',
              ),
              const SizedBox(width: 10),
              _statBox(
                state.tr('Storage', 'স্টোরেজ'),
                formatBytes(state.totalStorageUsedBytes),
              ),
            ],
          ),
          const SizedBox(height: 20),

          // Secure session info
          Container(
            padding: const EdgeInsets.all(14),
            decoration: BoxDecoration(
              color: const Color(0xFF1A1A20),
              borderRadius: BorderRadius.circular(16),
              border: Border.all(color: Colors.white10),
            ),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Container(
                  width: 44,
                  height: 44,
                  decoration: BoxDecoration(
                    color: const Color(0xFF172E4D),
                    borderRadius: BorderRadius.circular(12),
                  ),
                  child: const Icon(
                    Icons.shield_outlined,
                    color: Color(0xFF60A5FA),
                    size: 22,
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        state.tr(
                          'Direct & Secure Session',
                          'সরাসরি ও নিরাপদ সেশন',
                        ),
                        style: const TextStyle(
                          fontWeight: FontWeight.bold,
                          fontSize: 15,
                        ),
                      ),
                      const SizedBox(height: 3),
                      Text(
                        state.tr(
                          'Sign-in happens directly on the official site in the built-in browser. Only session cookies stay stored on this device.',
                          'সাইন-ইন বিল্ট-ইন ব্রাউজারে সরাসরি অফিসিয়াল সাইটে হয়। শুধু সেশন কুকি এই ডিভাইসে থাকে।',
                        ),
                        style: const TextStyle(
                          color: Colors.grey,
                          fontSize: 12,
                          height: 1.35,
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 22),

          Row(
            children: [
              Text(
                state.tr('SUPPORTED SITES', 'সাপোর্টেড সাইট'),
                style: const TextStyle(
                  color: Color(0xFFEF4444),
                  fontSize: 12,
                  fontWeight: FontWeight.w800,
                  letterSpacing: 0.8,
                ),
              ),
              const Spacer(),
              Container(
                padding: const EdgeInsets.symmetric(
                  horizontal: 10,
                  vertical: 4,
                ),
                decoration: BoxDecoration(
                  color: const Color(0xFF1F1F24),
                  borderRadius: BorderRadius.circular(20),
                ),
                child: Text(
                  '${state.siteAccounts.length} ${state.tr('platforms', 'টি প্ল্যাটফর্ম')}',
                  style: const TextStyle(color: Colors.grey, fontSize: 11),
                ),
              ),
            ],
          ),
          const SizedBox(height: 10),
          ...state.siteAccounts.map((acc) {
            final signed = _isSigned(state, acc);
            return Container(
              margin: const EdgeInsets.only(bottom: 10),
              padding: const EdgeInsets.all(12),
              decoration: BoxDecoration(
                color: const Color(0xFF1A1A20),
                borderRadius: BorderRadius.circular(16),
                border: Border.all(color: Colors.white10),
              ),
              child: Row(
                children: [
                  _brandTile(acc),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          acc.name,
                          style: const TextStyle(
                            fontWeight: FontWeight.bold,
                            fontSize: 15,
                          ),
                        ),
                        const SizedBox(height: 3),
                        Row(
                          children: [
                            Container(
                              width: 7,
                              height: 7,
                              decoration: BoxDecoration(
                                shape: BoxShape.circle,
                                color: signed
                                    ? Colors.greenAccent
                                    : Colors.grey,
                              ),
                            ),
                            const SizedBox(width: 6),
                            Flexible(
                              child: Text(
                                signed
                                    ? (acc.username.isNotEmpty
                                          ? '${state.tr('Signed in', 'সাইন-ইন করা')} • ${acc.username}'
                                          : state.tr(
                                              'Signed in',
                                              'সাইন-ইন করা',
                                            ))
                                    : state.tr(
                                        'Not signed in',
                                        'সাইন-ইন করা নেই',
                                      ),
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: TextStyle(
                                  color: signed
                                      ? Colors.greenAccent
                                      : Colors.grey,
                                  fontSize: 12,
                                ),
                              ),
                            ),
                          ],
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(width: 8),
                  OutlinedButton(
                    style: OutlinedButton.styleFrom(
                      side: BorderSide(
                        color: signed
                            ? Colors.white24
                            : const Color(0xFFEF4444),
                      ),
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(20),
                      ),
                      padding: const EdgeInsets.symmetric(
                        horizontal: 14,
                        vertical: 6,
                      ),
                      minimumSize: Size.zero,
                      tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                    ),
                    onPressed: () {
                      if (signed) {
                        state.toggleAccountSignedIn(acc.id);
                      } else {
                        state.toggleAccountSignedIn(acc.id);
                        Navigator.popUntil(
                          context,
                          (r) => r.settings.name == '/main' || r.isFirst,
                        );
                        state.openInAppBrowser(acc.loginUrl);
                      }
                    },
                    child: Text(
                      signed
                          ? state.tr('Sign out', 'সাইন আউট')
                          : state.tr('Sign in', 'সাইন ইন'),
                      style: TextStyle(
                        color: signed
                            ? Colors.white70
                            : const Color(0xFFEF4444),
                      ),
                    ),
                  ),
                ],
              ),
            );
          }),

          const SizedBox(height: 8),
          Container(
            padding: const EdgeInsets.all(14),
            decoration: BoxDecoration(
              color: const Color(0xFF1A1A20),
              borderRadius: BorderRadius.circular(16),
              border: Border.all(color: Colors.white10),
            ),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Container(
                  width: 44,
                  height: 44,
                  decoration: BoxDecoration(
                    color: const Color(0xFF3A151C),
                    borderRadius: BorderRadius.circular(12),
                  ),
                  child: const Icon(
                    Icons.public,
                    color: Color(0xFFEF4444),
                    size: 22,
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        state.tr('Any other website', 'অন্য যেকোনো ওয়েবসাইট'),
                        style: const TextStyle(
                          fontWeight: FontWeight.bold,
                          fontSize: 15,
                        ),
                      ),
                      const SizedBox(height: 3),
                      Text(
                        state.tr(
                          'Open any video site in the built-in browser and use its own sign-in. Session cookies are automatically used for downloads.',
                          'বিল্ট-ইন ব্রাউজারে যেকোনো ভিডিও সাইট খুলে নিজে সাইন-ইন করুন। সেশন কুকি ডাউনলোডের জন্য অটোমেটিক ব্যবহার হবে।',
                        ),
                        style: const TextStyle(
                          color: Colors.grey,
                          fontSize: 12,
                          height: 1.35,
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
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
            Text(
              value,
              style: const TextStyle(
                fontWeight: FontWeight.bold,
                fontSize: 16,
                color: Color(0xFFEF4444),
              ),
            ),
            const SizedBox(height: 2),
            Text(
              label,
              style: const TextStyle(fontSize: 11, color: Colors.grey),
            ),
          ],
        ),
      ),
    );
  }
}
