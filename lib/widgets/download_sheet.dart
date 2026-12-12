import 'package:flutter/material.dart';
import '../data/seed_data.dart';
import '../state/app_state.dart';
import '../utils/formatters.dart';

Future<void> showDownloadOptionsSheet(
  BuildContext context, {
  required String title,
  required String url,
  String thumbnailAsset = thumbCinema,
  int durationSec = 0,
}) async {
  final state = AppStateScope.of(context);
  String selectedQuality = state.preferredQuality;
  String selectedFormat = state.preferredFormat;
  bool saveToVault = false;

  final qualities = ['1080p', '720p', '480p', '320 kbps'];

  await showModalBottomSheet(
    context: context,
    backgroundColor: const Color(0xFF1F1F24),
    isScrollControlled: true,
    shape: const RoundedRectangleBorder(
      borderRadius: BorderRadius.vertical(top: Radius.circular(22)),
    ),
    builder: (ctx) => StatefulBuilder(
      builder: (ctx, setSheetState) {
        return Padding(
          padding: EdgeInsets.fromLTRB(
            18,
            18,
            18,
            18 + MediaQuery.of(ctx).viewInsets.bottom,
          ),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  const Icon(Icons.download_for_offline, color: Color(0xFFEF4444)),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      state.tr('Download media as', 'ডাউনলোড অপশন বেছে নিন'),
                      style: const TextStyle(fontSize: 18, fontWeight: FontWeight.bold),
                    ),
                  ),
                  IconButton(
                    icon: const Icon(Icons.close, color: Colors.grey),
                    onPressed: () => Navigator.pop(ctx),
                  ),
                ],
              ),
              Text(
                title,
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(fontSize: 13, color: Colors.white70),
              ),
              const SizedBox(height: 14),
              Text(
                state.tr('Format', 'ফরম্যাট'),
                style: const TextStyle(fontSize: 12, color: Colors.grey, fontWeight: FontWeight.w600),
              ),
              const SizedBox(height: 8),
              Row(
                children: ['MP4', 'MP3'].map((fmt) {
                  final active = selectedFormat == fmt;
                  return Expanded(
                    child: GestureDetector(
                      onTap: () => setSheetState(() {
                        selectedFormat = fmt;
                        if (fmt == 'MP3') selectedQuality = '320 kbps';
                      }),
                      child: Container(
                        margin: EdgeInsets.only(right: fmt == 'MP4' ? 8 : 0),
                        padding: const EdgeInsets.symmetric(vertical: 10),
                        decoration: BoxDecoration(
                          color: active ? const Color(0xFFEF4444) : const Color(0xFF131317),
                          borderRadius: BorderRadius.circular(12),
                          border: Border.all(color: active ? const Color(0xFFEF4444) : Colors.white12),
                        ),
                        child: Center(
                          child: Text(
                            fmt == 'MP4' ? 'MP4 (Video)' : 'MP3 (Audio)',
                            style: TextStyle(
                              fontWeight: FontWeight.bold,
                              color: active ? Colors.white : Colors.white70,
                            ),
                          ),
                        ),
                      ),
                    ),
                  );
                }).toList(),
              ),
              const SizedBox(height: 14),
              Text(
                state.tr('Quality', 'কোয়ালিটি'),
                style: const TextStyle(fontSize: 12, color: Colors.grey, fontWeight: FontWeight.w600),
              ),
              const SizedBox(height: 8),
              Wrap(
                spacing: 8,
                runSpacing: 8,
                children: qualities.map((q) {
                  final active = selectedQuality == q;
                  return ChoiceChip(
                    label: Text(q),
                    selected: active,
                    selectedColor: const Color(0xFFEF4444),
                    backgroundColor: const Color(0xFF131317),
                    labelStyle: TextStyle(color: active ? Colors.white : Colors.white70),
                    onSelected: (_) => setSheetState(() => selectedQuality = q),
                  );
                }).toList(),
              ),
              const SizedBox(height: 8),
              SwitchListTile(
                contentPadding: EdgeInsets.zero,
                value: saveToVault,
                activeColor: const Color(0xFFEF4444),
                onChanged: (v) => setSheetState(() => saveToVault = v),
                title: Text(
                  state.tr('Hide in Private Vault', 'প্রাইভেট ভল্টে লুকিয়ে রাখুন'),
                  style: const TextStyle(fontSize: 14),
                ),
              ),
              const SizedBox(height: 10),
              SizedBox(
                width: double.infinity,
                height: 48,
                child: ElevatedButton.icon(
                  style: ElevatedButton.styleFrom(
                    backgroundColor: const Color(0xFFEF4444),
                    shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
                  ),
                  icon: const Icon(Icons.download_rounded, color: Colors.white),
                  label: Text(
                    state.tr('Download Now', 'এখনই ডাউনলোড করুন'),
                    style: const TextStyle(color: Colors.white, fontWeight: FontWeight.bold),
                  ),
                  onPressed: () async {
                    Navigator.pop(ctx);
                    final outcome = await state.startDownload(
                      title: title,
                      url: url,
                      thumbnailAsset: thumbnailAsset,
                      quality: selectedQuality,
                      format: selectedFormat,
                      durationSec: durationSec,
                      isPrivate: saveToVault,
                    );
                    if (!context.mounted) return;
                    if (outcome == DownloadStartOutcome.started) {
                      showAppSnackBar(
                        context,
                        state.tr('Download started! Check Downloads tab.', 'ডাউনলোড শুরু হয়েছে! Downloads ট্যাবে দেখুন।'),
                      );
                    } else if (outcome == DownloadStartOutcome.alreadyActive) {
                      showAppSnackBar(
                        context,
                        state.tr('This file is already downloading.', 'এই ফাইলটি ইতিমধ্যেই ডাউনলোড হচ্ছে।'),
                      );
                    } else {
                      _showServerOrBrowserHint(context, state, url);
                    }
                  },
                ),
              ),
            ],
          ),
        );
      },
    ),
  );
}

void _showServerOrBrowserHint(BuildContext context, AppState state, String url) {
  showDialog(
    context: context,
    builder: (ctx) => AlertDialog(
      backgroundColor: const Color(0xFF1F1F24),
      title: Text(state.tr('Web Video Link Detected', 'ওয়েব ভিডিও লিংক')),
      content: Text(
        state.tr(
          'Direct .mp4/.mp3 links download on-device immediately. For YouTube/social pages, open in the RJ Vibe Browser to stream & detect direct media, or set your RJ Vibe Server URL in Download Settings.',
          'সরাসরি .mp4/.mp3 লিংক ফোনে সরাসরি ডাউনলোড হয়। YouTube বা সোশ্যাল সাইটের ভিডিওর জন্য ইন-অ্যাপ ব্রাউজারে চালান অথবা Download Settings-এ আপনার RJ Vibe Server URL সেট করুন।',
        ),
        style: const TextStyle(color: Colors.white70, fontSize: 13),
      ),
      actions: [
        TextButton(
          onPressed: () {
            Navigator.pop(ctx);
            Navigator.pushNamed(context, '/download-settings');
          },
          child: Text(state.tr('Server Settings', 'সার্ভার সেটিংস')),
        ),
        ElevatedButton(
          style: ElevatedButton.styleFrom(backgroundColor: const Color(0xFFEF4444)),
          onPressed: () {
            Navigator.pop(ctx);
            state.openInAppBrowser(url);
          },
          child: Text(
            state.tr('Open in Browser', 'ব্রাউজারে খুলুন'),
            style: const TextStyle(color: Colors.white),
          ),
        ),
      ],
    ),
  );
}
