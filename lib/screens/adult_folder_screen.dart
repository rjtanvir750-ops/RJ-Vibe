import 'package:flutter/material.dart';
import 'package:url_launcher/url_launcher.dart';

import '../data/seed_data.dart';
import '../state/app_state.dart';
import '../utils/adult_gate.dart';
import 'browser_screen.dart';

/// Hidden browser folder with the built-in 18+ site list. It is only shown
/// after the user confirms they are an adult and enables the folder.
class AdultFolderScreen extends StatefulWidget {
  const AdultFolderScreen({super.key});

  @override
  State<AdultFolderScreen> createState() => _AdultFolderScreenState();
}

class _AdultFolderScreenState extends State<AdultFolderScreen> {
  String _query = '';

  @override
  Widget build(BuildContext context) {
    final state = AppStateScope.of(context);

    if (!state.showAdultSites) {
      return Scaffold(
        appBar: AppBar(
          backgroundColor: const Color(0xFF131317),
          title: Text(
            state.tr('18+ Adult Folder', '১৮+ অ্যাডাল্ট ফোল্ডার'),
            style: const TextStyle(fontWeight: FontWeight.bold),
          ),
        ),
        body: Center(
          child: Padding(
            padding: const EdgeInsets.all(32),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                const Icon(
                  Icons.visibility_off_outlined,
                  size: 54,
                  color: Colors.grey,
                ),
                const SizedBox(height: 14),
                Text(
                  state.tr(
                    'This folder is hidden.',
                    'এই ফোল্ডারটি লুকানো আছে।',
                  ),
                  style: const TextStyle(
                    fontSize: 16,
                    fontWeight: FontWeight.bold,
                  ),
                ),
                const SizedBox(height: 8),
                Text(
                  state.tr(
                    'It contains 50 adult websites for users 18 and older.',
                    'এতে ১৮ বছরের বেশি বয়সীদের জন্য ৫০টি অ্যাডাল্ট ওয়েবসাইট আছে।',
                  ),
                  textAlign: TextAlign.center,
                  style: const TextStyle(fontSize: 12, color: Colors.grey),
                ),
                const SizedBox(height: 18),
                FilledButton(
                  style: FilledButton.styleFrom(
                    backgroundColor: const Color(0xFFEF4444),
                  ),
                  onPressed: () => confirmAdultAccess(context, state),
                  child: Text(state.tr('Show 18+ folder', '১৮+ ফোল্ডার দেখান')),
                ),
              ],
            ),
          ),
        ),
      );
    }

    final q = _query.trim().toLowerCase();
    final sites = adultPortalSites.where((s) {
      return q.isEmpty ||
          s.name.toLowerCase().contains(q) ||
          s.description.contains(q);
    }).toList();

    return Scaffold(
      appBar: AppBar(
        backgroundColor: const Color(0xFF131317),
        title: Text(
          state.tr('18+ Adult Folder (50)', '১৮+ অ্যাডাল্ট ফোল্ডার (৫০)'),
          style: const TextStyle(fontWeight: FontWeight.bold),
        ),
        actions: [
          IconButton(
            tooltip: state.tr('Hide folder', 'ফোল্ডার লুকান'),
            icon: const Icon(Icons.visibility_off_outlined),
            onPressed: () {
              state.setShowAdultSites(false);
              Navigator.pop(context);
            },
          ),
        ],
      ),
      body: Column(
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 8, 16, 6),
            child: Container(
              padding: const EdgeInsets.all(10),
              decoration: BoxDecoration(
                color: const Color(0xFF2A1113),
                borderRadius: BorderRadius.circular(10),
                border: Border.all(color: const Color(0x66EF4444)),
              ),
              child: Row(
                children: [
                  const Icon(
                    Icons.warning_amber_rounded,
                    color: Color(0xFFEF4444),
                    size: 18,
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      state.tr(
                        'Adults only (18+). Safe content filter still blocks these sites when it is on.',
                        'শুধু প্রাপ্তবয়স্কদের জন্য (১৮+)। সেফ কনটেন্ট ফিল্টার চালু থাকলে সাইটগুলো ব্লক থাকবে।',
                      ),
                      style: const TextStyle(fontSize: 10, color: Colors.grey),
                    ),
                  ),
                ],
              ),
            ),
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 4, 16, 8),
            child: TextField(
              onChanged: (v) => setState(() => _query = v),
              decoration: InputDecoration(
                hintText: state.tr(
                  'Search 50 adult sites...',
                  '৫০টি সাইটের মধ্যে খুঁজুন...',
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
              padding: const EdgeInsets.fromLTRB(16, 0, 16, 24),
              gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
                crossAxisCount: 2,
                crossAxisSpacing: 12,
                mainAxisSpacing: 12,
                childAspectRatio: 1.32,
              ),
              itemCount: sites.length,
              itemBuilder: (ctx, i) {
                final site = sites[i];
                return InkWell(
                  borderRadius: BorderRadius.circular(14),
                  onTap: () {
                    Navigator.push(
                      context,
                      MaterialPageRoute(
                        builder: (_) => BrowserScreen(initialUrl: site.url),
                      ),
                    );
                  },
                  onLongPress: () => launchUrl(
                    Uri.parse(site.url),
                    mode: LaunchMode.externalApplication,
                  ),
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
                                '${site.number}',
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
                          site.name,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(
                            fontWeight: FontWeight.bold,
                            fontSize: 13,
                          ),
                        ),
                        const SizedBox(height: 3),
                        Text(
                          site.description,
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
