import 'package:flutter/material.dart';

import '../models/app_models.dart';
import '../state/app_state.dart';
import '../utils/formatters.dart';

class PrivateVaultScreen extends StatefulWidget {
  const PrivateVaultScreen({super.key});

  @override
  State<PrivateVaultScreen> createState() => _PrivateVaultScreenState();
}

class _PrivateVaultScreenState extends State<PrivateVaultScreen> {
  String _enteredPin = '';
  String? _firstPinDraft;
  bool _unlocked = false;
  bool _changingPin = false;
  String? _errorMsg;

  void _onDigit(AppState state, String digit) {
    if (_enteredPin.length >= 4) return;
    setState(() {
      _errorMsg = null;
      _enteredPin += digit;
    });

    if (_enteredPin.length == 4) {
      _handleCompletePin(state);
    }
  }

  void _handleCompletePin(AppState state) {
    final isCreating = !state.hasVaultPin || _changingPin;
    if (isCreating) {
      if (_firstPinDraft == null) {
        setState(() {
          _firstPinDraft = _enteredPin;
          _enteredPin = '';
        });
      } else if (_firstPinDraft == _enteredPin) {
        state.setVaultPin(_enteredPin);
        setState(() {
          _unlocked = true;
          _changingPin = false;
          _firstPinDraft = null;
          _enteredPin = '';
        });
        showAppSnackBar(
          context,
          state.tr('Vault PIN saved!', 'ভল্ট পিন সেভ হয়েছে!'),
        );
      } else {
        setState(() {
          _errorMsg = state.tr(
            'PINs did not match. Try again.',
            'পিন মেলেনি। আবার চেষ্টা করুন।',
          );
          _firstPinDraft = null;
          _enteredPin = '';
        });
      }
      return;
    }

    if (state.verifyVaultPin(_enteredPin)) {
      setState(() {
        _unlocked = true;
        _enteredPin = '';
        _errorMsg = null;
      });
    } else {
      setState(() {
        _errorMsg = state.tr('Incorrect PIN', 'ভুল পিন');
        _enteredPin = '';
      });
    }
  }

  void _onBackspace() {
    if (_enteredPin.isEmpty) return;
    setState(() {
      _enteredPin = _enteredPin.substring(0, _enteredPin.length - 1);
    });
  }

  @override
  Widget build(BuildContext context) {
    final state = AppStateScope.of(context);

    if (_unlocked && !_changingPin) {
      return _buildUnlockedVault(context, state);
    }

    String headline;
    if (!state.hasVaultPin || _changingPin) {
      headline = _firstPinDraft == null
          ? state.tr('Create a 4-digit PIN', '৪ সংখ্যার পিন তৈরি করুন')
          : state.tr('Confirm your 4-digit PIN', 'পিনটি আবার লিখুন');
    } else {
      headline = state.tr('Enter Vault PIN', 'ভল্ট পিন লিখুন');
    }

    return Scaffold(
      appBar: AppBar(
        backgroundColor: const Color(0xFF131317),
        title: Text(state.tr('Private Vault', 'প্রাইভেট ভল্ট')),
      ),
      body: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          const Icon(Icons.lock, size: 48, color: Color(0xFFEF4444)),
          const SizedBox(height: 16),
          Text(
            headline,
            style: const TextStyle(fontSize: 22, fontWeight: FontWeight.bold),
          ),
          const SizedBox(height: 16),
          Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: List.generate(4, (i) {
              final filled = i < _enteredPin.length;
              return Container(
                margin: const EdgeInsets.symmetric(horizontal: 10),
                width: 16,
                height: 16,
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  color: filled ? const Color(0xFFEF4444) : Colors.white24,
                ),
              );
            }),
          ),
          const SizedBox(height: 12),
          SizedBox(
            height: 20,
            child: _errorMsg != null
                ? Text(
                    _errorMsg!,
                    style: const TextStyle(
                      color: Color(0xFFEF4444),
                      fontSize: 13,
                    ),
                  )
                : null,
          ),
          const SizedBox(height: 20),
          SizedBox(
            width: 260,
            child: Wrap(
              spacing: 22,
              runSpacing: 16,
              alignment: WrapAlignment.center,
              children: [
                ...List.generate(9, (i) => _numKey(state, '${i + 1}')),
                _actionKey(Icons.refresh, () {
                  setState(() {
                    _enteredPin = '';
                    _firstPinDraft = null;
                    _errorMsg = null;
                  });
                }),
                _numKey(state, '0'),
                _actionKey(Icons.backspace_outlined, _onBackspace),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _numKey(AppState state, String digit) {
    return InkWell(
      borderRadius: BorderRadius.circular(32),
      onTap: () => _onDigit(state, digit),
      child: CircleAvatar(
        radius: 32,
        backgroundColor: const Color(0xFF1F1F24),
        child: Text(
          digit,
          style: const TextStyle(
            fontSize: 22,
            color: Colors.white,
            fontWeight: FontWeight.w600,
          ),
        ),
      ),
    );
  }

  Widget _actionKey(IconData icon, VoidCallback onTap) {
    return InkWell(
      borderRadius: BorderRadius.circular(32),
      onTap: onTap,
      child: CircleAvatar(
        radius: 32,
        backgroundColor: const Color(0xFF1A1A20),
        child: Icon(icon, color: Colors.white70),
      ),
    );
  }

  Widget _buildVaultSitesSection(BuildContext context, AppState state) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            Expanded(
              child: Text(
                state.tr('18+ Private Sites', '১৮+ প্রাইভেট সাইট'),
                style: const TextStyle(
                  fontSize: 16,
                  fontWeight: FontWeight.bold,
                ),
              ),
            ),
            Text(
              '${state.vaultSites.length}/${AppState.maxVaultSites}',
              style: const TextStyle(color: Colors.grey, fontSize: 12),
            ),
          ],
        ),
        const SizedBox(height: 4),
        Text(
          state.tr(
            'Up to 50 private sites, only visible after your PIN. Tap an empty slot to add your own link — it opens privately as a browser tab.',
            'সর্বোচ্চ ৫০টি প্রাইভেট সাইট, পিনের পরেই দেখা যাবে। খালি স্লটে ট্যাপ করে নিজের লিংক যোগ করুন — প্রাইভেট ব্রাউজার ট্যাবে খুলবে।',
          ),
          style: const TextStyle(color: Colors.grey, fontSize: 12),
        ),
        const SizedBox(height: 10),
        GridView.builder(
          shrinkWrap: true,
          physics: const NeverScrollableScrollPhysics(),
          itemCount: AppState.maxVaultSites,
          gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
            crossAxisCount: 2,
            crossAxisSpacing: 8,
            mainAxisSpacing: 8,
            childAspectRatio: 2.0,
          ),
          itemBuilder: (ctx, i) {
            if (i >= state.vaultSites.length) {
              return Card(
                color: const Color(0xFF1F1F24),
                elevation: 0,
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(14),
                  side: const BorderSide(color: Colors.white10),
                ),
                child: InkWell(
                  borderRadius: BorderRadius.circular(14),
                  onTap: () => _showAddVaultSiteDialog(context, state),
                  child: Center(
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        const Icon(
                          Icons.add_circle_outline,
                          color: Color(0xFFEF4444),
                          size: 20,
                        ),
                        const SizedBox(height: 2),
                        Text(
                          state.tr('Add site', 'সাইট যোগ করুন'),
                          style: const TextStyle(
                            fontSize: 11,
                            color: Colors.grey,
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              );
            }

            final entry = state.vaultSites[i];
            final host = Uri.tryParse(entry.url)?.host ?? entry.url;
            return Card(
              color: const Color(0xFF1F1F24),
              elevation: 0,
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(14),
                side: const BorderSide(color: Colors.white10),
              ),
              child: InkWell(
                borderRadius: BorderRadius.circular(14),
                onTap: () {
                  final url = entry.url;
                  Navigator.of(context).popUntil((route) => route.isFirst);
                  state.openInAppBrowser(url);
                },
                child: Padding(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 10,
                    vertical: 8,
                  ),
                  child: Row(
                    children: [
                      Expanded(
                        child: Column(
                          mainAxisAlignment: MainAxisAlignment.center,
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              entry.title,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: const TextStyle(
                                fontSize: 13,
                                fontWeight: FontWeight.w600,
                              ),
                            ),
                            const SizedBox(height: 2),
                            Text(
                              host,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: const TextStyle(
                                fontSize: 11,
                                color: Colors.grey,
                              ),
                            ),
                          ],
                        ),
                      ),
                      IconButton(
                        tooltip: state.tr('Remove site', 'সাইট সরান'),
                        icon: const Icon(
                          Icons.close,
                          size: 18,
                          color: Colors.white54,
                        ),
                        padding: EdgeInsets.zero,
                        constraints: const BoxConstraints(
                          minWidth: 32,
                          minHeight: 32,
                        ),
                        onPressed: () {
                          state.removeVaultSite(entry);
                          showAppSnackBar(
                            context,
                            state.tr(
                              'Site removed from Vault',
                              'ভল্ট থেকে সাইট সরানো হয়েছে',
                            ),
                          );
                        },
                      ),
                    ],
                  ),
                ),
              ),
            );
          },
        ),
      ],
    );
  }

  Future<void> _showAddVaultSiteDialog(
    BuildContext context,
    AppState state,
  ) async {
    final nameCtrl = TextEditingController();
    final urlCtrl = TextEditingController();
    final saved = await showDialog<bool>(
      context: context,
      builder: (dctx) => AlertDialog(
        backgroundColor: const Color(0xFF1F1F24),
        title: Text(state.tr('Add private site', 'প্রাইভেট সাইট যোগ করুন')),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            TextField(
              controller: nameCtrl,
              decoration: InputDecoration(
                labelText: state.tr('Name (optional)', 'নাম (ঐচ্ছিক)'),
                hintText: state.tr('My private site', 'আমার প্রাইভেট সাইট'),
              ),
            ),
            const SizedBox(height: 12),
            TextField(
              controller: urlCtrl,
              autofocus: true,
              decoration: InputDecoration(
                labelText: state.tr('Website link', 'ওয়েবসাইট লিংক'),
                hintText: 'example.com',
              ),
            ),
          ],
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dctx, false),
            child: Text(state.tr('Cancel', 'বাতিল')),
          ),
          TextButton(
            onPressed: () => Navigator.pop(dctx, true),
            child: Text(
              state.tr('Add', 'যোগ করুন'),
              style: const TextStyle(color: Color(0xFFEF4444)),
            ),
          ),
        ],
      ),
    );

    final rawName = nameCtrl.text;
    final rawUrl = urlCtrl.text.trim();
    nameCtrl.dispose();
    urlCtrl.dispose();
    if (saved != true || rawUrl.isEmpty || !mounted) return;

    final String normalized;
    if (rawUrl.contains(' ')) {
      normalized = state.activeSearchEngine.queryUrl(rawUrl);
    } else if (rawUrl.startsWith('http://') || rawUrl.startsWith('https://')) {
      normalized = rawUrl;
    } else {
      normalized = 'https://$rawUrl';
    }

    state.addVaultSite(rawName, normalized);
    if (!mounted) return;
    showAppSnackBar(
      context,
      '${state.tr('Site added to Vault', 'ভল্টে সাইট যোগ হয়েছে')} (${state.vaultSites.length}/${AppState.maxVaultSites})',
    );
  }

  Widget _buildUnlockedVault(BuildContext context, AppState state) {
    final privateItems = state.downloads.where((d) => d.isPrivate).toList();

    return Scaffold(
      appBar: AppBar(
        backgroundColor: const Color(0xFF131317),
        title: Text(state.tr('Private Vault', 'প্রাইভেট ভল্ট')),
        actions: [
          TextButton(
            onPressed: () {
              setState(() {
                _changingPin = true;
                _firstPinDraft = null;
                _enteredPin = '';
              });
            },
            child: Text(
              state.tr('Change PIN', 'পিন বদলান'),
              style: const TextStyle(color: Color(0xFFEF4444)),
            ),
          ),
          IconButton(
            tooltip: state.tr('Lock Vault', 'লক করুন'),
            icon: const Icon(Icons.lock),
            onPressed: () => setState(() => _unlocked = false),
          ),
        ],
      ),
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          _buildVaultSitesSection(context, state),
          const SizedBox(height: 24),
          Text(
            state.tr('Private downloads', 'প্রাইভেট ডাউনলোড'),
            style: const TextStyle(fontSize: 16, fontWeight: FontWeight.bold),
          ),
          const SizedBox(height: 10),
          if (privateItems.isEmpty)
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 24),
              child: Column(
                children: [
                  const Icon(
                    Icons.lock_open,
                    size: 40,
                    color: Colors.greenAccent,
                  ),
                  const SizedBox(height: 10),
                  Text(
                    state.tr(
                      'No private downloads yet. Move any downloaded video to the Private Vault from the Downloads tab.',
                      'এখনো কোনো প্রাইভেট ডাউনলোড নেই। Downloads ট্যাব থেকে Move to Private Vault করে এখানে রাখতে পারবেন।',
                    ),
                    textAlign: TextAlign.center,
                    style: const TextStyle(color: Colors.grey, fontSize: 13),
                  ),
                ],
              ),
            )
          else
            ...privateItems.map((item) {
              final isDone = item.status == DownloadStatus.completed;
              return Card(
                color: const Color(0xFF1F1F24),
                margin: const EdgeInsets.only(bottom: 10),
                child: ListTile(
                  leading: ClipRRect(
                    borderRadius: BorderRadius.circular(8),
                    child: Image.asset(
                      item.thumbnailAsset,
                      width: 60,
                      height: 44,
                      fit: BoxFit.cover,
                    ),
                  ),
                  title: Text(
                    item.title,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(fontWeight: FontWeight.bold),
                  ),
                  subtitle: Text(
                    '${item.quality} • ${formatBytes(item.totalBytes)}',
                    style: const TextStyle(color: Colors.grey, fontSize: 12),
                  ),
                  trailing: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      IconButton(
                        tooltip: state.tr('Unhide', 'ভল্ট থেকে বের করুন'),
                        icon: const Icon(
                          Icons.visibility,
                          color: Colors.white70,
                        ),
                        onPressed: () => state.togglePrivateVault(item.id),
                      ),
                      IconButton(
                        tooltip: state.tr('Delete', 'ডিলিট'),
                        icon: const Icon(
                          Icons.delete_outline,
                          color: Color(0xFFEF4444),
                        ),
                        onPressed: () => state.deleteDownload(item.id),
                      ),
                    ],
                  ),
                  onTap: () => Navigator.pushNamed(
                    context,
                    '/player',
                    arguments: PlayerRouteArgs(
                      title: item.title,
                      url: isDone ? item.filePath : item.url,
                      thumbnailAsset: item.thumbnailAsset,
                      durationSec: item.durationSec,
                      isLocalFile: isDone,
                    ),
                  ),
                ),
              );
            }),
        ],
      ),
    );
  }
}
