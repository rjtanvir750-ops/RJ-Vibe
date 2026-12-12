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
        showAppSnackBar(context, state.tr('Vault PIN saved!', 'ভল্ট পিন সেভ হয়েছে!'));
      } else {
        setState(() {
          _errorMsg = state.tr('PINs did not match. Try again.', 'পিন মেলেনি। আবার চেষ্টা করুন।');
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
          Text(headline, style: const TextStyle(fontSize: 22, fontWeight: FontWeight.bold)),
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
                ? Text(_errorMsg!, style: const TextStyle(color: Color(0xFFEF4444), fontSize: 13))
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
        child: Text(digit, style: const TextStyle(fontSize: 22, color: Colors.white, fontWeight: FontWeight.w600)),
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
            child: Text(state.tr('Change PIN', 'পিন বদলান'), style: const TextStyle(color: Color(0xFFEF4444))),
          ),
          IconButton(
            tooltip: state.tr('Lock Vault', 'লক করুন'),
            icon: const Icon(Icons.lock),
            onPressed: () => setState(() => _unlocked = false),
          ),
        ],
      ),
      body: privateItems.isEmpty
          ? Center(
              child: Padding(
                padding: const EdgeInsets.all(24),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    const Icon(Icons.lock_open, size: 52, color: Colors.greenAccent),
                    const SizedBox(height: 12),
                    Text(
                      state.tr('Vault is empty', 'ভল্ট খালি আছে'),
                      style: const TextStyle(fontSize: 18, fontWeight: FontWeight.bold),
                    ),
                    const SizedBox(height: 6),
                    Text(
                      state.tr(
                        'Move any downloaded video to the Private Vault from the Downloads tab.',
                        'Downloads ট্যাব থেকে যেকোনো ভিডিও Move to Private Vault করে এখানে রাখতে পারবেন।',
                      ),
                      textAlign: TextAlign.center,
                      style: const TextStyle(color: Colors.grey, fontSize: 13),
                    ),
                  ],
                ),
              ),
            )
          : ListView.builder(
              padding: const EdgeInsets.all(16),
              itemCount: privateItems.length,
              itemBuilder: (ctx, i) {
                final item = privateItems[i];
                final isDone = item.status == DownloadStatus.completed;
                return Card(
                  color: const Color(0xFF1F1F24),
                  margin: const EdgeInsets.only(bottom: 10),
                  child: ListTile(
                    leading: ClipRRect(
                      borderRadius: BorderRadius.circular(8),
                      child: Image.asset(item.thumbnailAsset, width: 60, height: 44, fit: BoxFit.cover),
                    ),
                    title: Text(item.title, maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(fontWeight: FontWeight.bold)),
                    subtitle: Text('${item.quality} • ${formatBytes(item.totalBytes)}', style: const TextStyle(color: Colors.grey, fontSize: 12)),
                    trailing: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        IconButton(
                          tooltip: state.tr('Unhide', 'ভল্ট থেকে বের করুন'),
                          icon: const Icon(Icons.visibility, color: Colors.white70),
                          onPressed: () => state.togglePrivateVault(item.id),
                        ),
                        IconButton(
                          tooltip: state.tr('Delete', 'ডিলিট'),
                          icon: const Icon(Icons.delete_outline, color: Color(0xFFEF4444)),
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
              },
            ),
    );
  }
}
