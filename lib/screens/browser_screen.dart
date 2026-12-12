import 'package:flutter/material.dart';
import 'package:webview_flutter/webview_flutter.dart';

import '../state/app_state.dart';
import '../utils/formatters.dart';
import '../widgets/download_sheet.dart';

class BrowserScreen extends StatefulWidget {
  const BrowserScreen({super.key});

  @override
  State<BrowserScreen> createState() => _BrowserScreenState();
}

class _BrowserScreenState extends State<BrowserScreen> {
  final TextEditingController _addressController = TextEditingController();
  WebViewController? _webController;

  bool _isWebViewOpen = false;
  bool _desktopMode = false;
  int _loadingProgress = 0;
  String _currentUrl = '';
  String _currentTitle = 'RJ Vibe Browser';
  String? _detectedMediaUrl;
  AppState? _attachedState;

  WebViewController _ensureWebController() {
    if (_webController != null) return _webController!;
    _webController = WebViewController()
      ..setJavaScriptMode(JavaScriptMode.unrestricted)
      ..setBackgroundColor(const Color(0xFF131317))
      ..setNavigationDelegate(
        NavigationDelegate(
          onProgress: (progress) {
            if (mounted) setState(() => _loadingProgress = progress);
          },
          onPageStarted: (url) {
            if (!mounted) return;
            setState(() {
              _currentUrl = url;
              _addressController.text = url;
              _detectedMediaUrl = isDirectMediaUrl(url) ? url : null;
            });
          },
          onPageFinished: (url) async {
            final title = await _webController?.getTitle() ?? url;
            if (!mounted) return;
            _attachedState?.recordHistory(url, title);
            setState(() {
              _currentUrl = url;
              _currentTitle = title;
              _addressController.text = url;
            });
            _scanForVideoSource();
          },
          onNavigationRequest: (request) {
            final state = _attachedState;
            if (state != null && state.shouldBlockUrl(request.url)) {
              return NavigationDecision.prevent;
            }
            if (isDirectMediaUrl(request.url)) {
              if (mounted) setState(() => _detectedMediaUrl = request.url);
            }
            return NavigationDecision.navigate;
          },
        ),
      );
    return _webController!;
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final state = AppStateScope.of(context);
    if (_attachedState != state) {
      _attachedState?.removeListener(_onStateChanged);
      _attachedState = state;
      _attachedState?.addListener(_onStateChanged);
    }
    _checkPendingUrl();
  }

  void _onStateChanged() {
    _checkPendingUrl();
  }

  void _checkPendingUrl() {
    final pending = _attachedState?.consumePendingBrowserUrl();
    if (pending != null && pending.isNotEmpty) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) _navigateToInput(pending);
      });
    }
  }

  @override
  void dispose() {
    _attachedState?.removeListener(_onStateChanged);
    _addressController.dispose();
    super.dispose();
  }

  Future<void> _scanForVideoSource() async {
    final wc = _webController;
    if (wc == null) return;
    try {
      final res = await wc.runJavaScriptReturningResult(
        '(function(){var v=document.querySelector("video");if(v&&v.currentSrc&&v.currentSrc.indexOf("http")===0)return v.currentSrc;var s=document.querySelector("video source");if(s&&s.src&&s.src.indexOf("http")===0)return s.src;return "";})()',
      );
      var clean = res.toString();
      if (clean.startsWith('"') && clean.endsWith('"') && clean.length >= 2) {
        clean = clean.substring(1, clean.length - 1);
      }
      if (clean.startsWith('http') && mounted) {
        setState(() => _detectedMediaUrl = clean);
      }
    } catch (_) {}
  }

  void _navigateToInput(String rawInput) {
    final trimmed = rawInput.trim();
    if (trimmed.isEmpty) return;

    String targetUrl;
    if (trimmed.startsWith('http://') || trimmed.startsWith('https://')) {
      targetUrl = trimmed;
    } else if (!trimmed.contains(' ') && trimmed.contains('.')) {
      targetUrl = 'https://$trimmed';
    } else {
      targetUrl = 'https://www.google.com/search?q=${Uri.encodeComponent(trimmed)}';
    }

    final wc = _ensureWebController();
    setState(() {
      _isWebViewOpen = true;
      _currentUrl = targetUrl;
      _addressController.text = targetUrl;
      _detectedMediaUrl = isDirectMediaUrl(targetUrl) ? targetUrl : null;
    });
    wc.loadRequest(Uri.parse(targetUrl));
  }

  Future<void> _toggleDesktopMode() async {
    setState(() => _desktopMode = !_desktopMode);
    final wc = _webController;
    if (wc == null) return;
    await wc.setUserAgent(
      _desktopMode
          ? 'Mozilla/5.0 (X11; Linux x86_64) AppleWebKit/537.36 (KHTML, like Gecko) Chrome/126.0.0.0 Safari/537.36'
          : null,
    );
    if (_isWebViewOpen) {
      await wc.reload();
    }
  }

  @override
  Widget build(BuildContext context) {
    final state = AppStateScope.of(context);
    final bookmarked = _currentUrl.isNotEmpty && state.isBookmarked(_currentUrl);

    return Scaffold(
      appBar: AppBar(
        backgroundColor: const Color(0xFF131317),
        titleSpacing: 8,
        title: SizedBox(
          height: 40,
          child: TextField(
            controller: _addressController,
            textInputAction: TextInputAction.go,
            onSubmitted: _navigateToInput,
            style: const TextStyle(fontSize: 13),
            decoration: InputDecoration(
              hintText: state.tr('Search Google or type URL...', 'গুগলে খুঁজুন বা URL লিখুন...'),
              prefixIcon: Icon(
                state.isAdBlockEnabled ? Icons.shield : Icons.search,
                size: 18,
                color: state.isAdBlockEnabled ? Colors.greenAccent : Colors.grey,
              ),
              contentPadding: const EdgeInsets.symmetric(horizontal: 12),
              filled: true,
              fillColor: const Color(0xFF1F1F24),
              border: OutlineInputBorder(
                borderRadius: BorderRadius.circular(24),
                borderSide: BorderSide.none,
              ),
            ),
          ),
        ),
        actions: [
          if (_isWebViewOpen)
            IconButton(
              icon: Icon(
                bookmarked ? Icons.star : Icons.star_border,
                color: bookmarked ? Colors.amber : Colors.white70,
              ),
              onPressed: () => state.toggleBookmark(_currentUrl, _currentTitle),
            ),
          IconButton(
            icon: const Icon(Icons.more_vert),
            onPressed: () => _showBrowserMenu(context, state),
          ),
        ],
      ),
      body: Column(
        children: [
          if (_isWebViewOpen && _loadingProgress > 0 && _loadingProgress < 100)
            LinearProgressIndicator(
              value: _loadingProgress / 100.0,
              minHeight: 2.5,
              color: const Color(0xFFEF4444),
              backgroundColor: Colors.transparent,
            ),
          Expanded(
            child: _isWebViewOpen ? _buildWebViewBody(state) : _buildSpeedDialHome(context, state),
          ),
        ],
      ),
      floatingActionButton: _isWebViewOpen && _detectedMediaUrl != null
          ? Padding(
              padding: const EdgeInsets.only(bottom: 76),
              child: FloatingActionButton.extended(
                backgroundColor: const Color(0xFFEF4444),
                icon: const Icon(Icons.download_rounded, color: Colors.white),
                label: Text(
                  state.tr('Media Detected', 'মিডিয়া পাওয়া গেছে'),
                  style: const TextStyle(color: Colors.white, fontWeight: FontWeight.bold),
                ),
                onPressed: () => showDownloadOptionsSheet(
                  context,
                  title: _currentTitle,
                  url: _detectedMediaUrl!,
                ),
              ),
            )
          : null,
    );
  }

  Widget _buildWebViewBody(AppState state) {
    final wc = _ensureWebController();
    return Column(
      children: [
        Expanded(child: WebViewWidget(controller: wc)),
        Container(
          color: const Color(0xFF1A1A20),
          padding: const EdgeInsets.only(bottom: 84, top: 4),
          child: Row(
            mainAxisAlignment: MainAxisAlignment.spaceAround,
            children: [
              IconButton(
                icon: const Icon(Icons.arrow_back_ios_new, size: 18),
                onPressed: () async {
                  if (await wc.canGoBack()) {
                    await wc.goBack();
                  } else if (mounted) {
                    setState(() => _isWebViewOpen = false);
                  }
                },
              ),
              IconButton(
                icon: const Icon(Icons.arrow_forward_ios, size: 18),
                onPressed: () async {
                  if (await wc.canGoForward()) {
                    await wc.goForward();
                  }
                },
              ),
              IconButton(
                icon: const Icon(Icons.home_outlined),
                onPressed: () => setState(() {
                  _isWebViewOpen = false;
                  _addressController.clear();
                }),
              ),
              IconButton(
                icon: const Icon(Icons.refresh),
                onPressed: () => wc.reload(),
              ),
              IconButton(
                icon: const Icon(Icons.download_for_offline, color: Color(0xFFEF4444)),
                onPressed: () => showDownloadOptionsSheet(
                  context,
                  title: _currentTitle,
                  url: _detectedMediaUrl ?? _currentUrl,
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }

  Widget _buildSpeedDialHome(BuildContext context, AppState state) {
    return ListView(
      padding: const EdgeInsets.fromLTRB(16, 12, 16, 110),
      children: [
        Container(
          padding: const EdgeInsets.all(12),
          decoration: BoxDecoration(
            color: const Color(0xFF1F1F24),
            borderRadius: BorderRadius.circular(14),
            border: Border.all(color: Colors.white10),
          ),
          child: Row(
            children: [
              Icon(
                Icons.shield,
                color: state.isAdBlockEnabled ? Colors.greenAccent : Colors.grey,
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      state.activeDnsProfile.name,
                      style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 13),
                    ),
                    Text(
                      '${state.adsBlockedCount} ${state.tr('ads/trackers blocked', 'টি অ্যাড/ট্র্যাকার ব্লক হয়েছে')}',
                      style: const TextStyle(fontSize: 11, color: Colors.grey),
                    ),
                  ],
                ),
              ),
              TextButton(
                onPressed: () => Navigator.pushNamed(context, '/adblock-dns'),
                child: Text(state.tr('DNS', 'DNS')),
              ),
            ],
          ),
        ),
        const SizedBox(height: 18),
        GridView.count(
          shrinkWrap: true,
          physics: const NeverScrollableScrollPhysics(),
          crossAxisCount: 4,
          mainAxisSpacing: 14,
          crossAxisSpacing: 14,
          children: [
            _siteIcon(context, 'YouTube', Icons.play_circle_fill, Colors.red, url: 'https://www.youtube.com'),
            _siteIcon(context, 'TikTok', Icons.music_note, Colors.white, url: 'https://www.tiktok.com'),
            _siteIcon(context, 'Facebook', Icons.facebook, Colors.blue, url: 'https://www.facebook.com/watch'),
            _siteIcon(context, 'Archive', Icons.movie_filter, Colors.orangeAccent, url: 'https://archive.org/details/movies'),
            _siteIcon(context, 'Instagram', Icons.camera_alt, Colors.pinkAccent, url: 'https://www.instagram.com'),
            _siteIcon(context, '100+ Sites', Icons.public, const Color(0xFFEF4444), route: '/site-directory'),
            _siteIcon(context, 'AI Models', Icons.auto_awesome, Colors.amber, route: '/ai-models'),
            _siteIcon(context, 'AdBlock', Icons.shield, Colors.green, route: '/adblock-dns'),
          ],
        ),
        if (state.bookmarks.isNotEmpty) ...[
          const SizedBox(height: 18),
          Text(
            state.tr('Bookmarks', 'বুকমার্কস'),
            style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 15),
          ),
          const SizedBox(height: 8),
          ...state.bookmarks.map((b) => Card(
                color: const Color(0xFF1F1F24),
                margin: const EdgeInsets.only(bottom: 8),
                child: ListTile(
                  leading: const Icon(Icons.star, color: Colors.amber, size: 20),
                  title: Text(b.title, maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w600)),
                  subtitle: Text(b.url, maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(fontSize: 11, color: Colors.grey)),
                  onTap: () => _navigateToInput(b.url),
                ),
              )),
        ],
      ],
    );
  }

  Widget _siteIcon(
    BuildContext context,
    String label,
    IconData icon,
    Color color, {
    String? url,
    String? route,
  }) {
    return GestureDetector(
      onTap: () {
        if (route != null) {
          Navigator.pushNamed(context, route);
        } else if (url != null) {
          _navigateToInput(url);
        }
      },
      child: Column(
        children: [
          Container(
            padding: const EdgeInsets.all(12),
            decoration: BoxDecoration(color: const Color(0xFF1F1F24), borderRadius: BorderRadius.circular(14)),
            child: Icon(icon, color: color, size: 26),
          ),
          const SizedBox(height: 4),
          Text(label, style: const TextStyle(fontSize: 11), overflow: TextOverflow.ellipsis),
        ],
      ),
    );
  }

  void _showBrowserMenu(BuildContext context, AppState state) {
    showModalBottomSheet(
      context: context,
      backgroundColor: const Color(0xFF1F1F24),
      builder: (ctx) => ListView(
        shrinkWrap: true,
        children: [
          SwitchListTile(
            value: _desktopMode,
            activeColor: const Color(0xFFEF4444),
            secondary: const Icon(Icons.desktop_windows, color: Colors.white70),
            title: Text(state.tr('Desktop Mode', 'ডেস্কটপ মোড')),
            onChanged: (_) {
              Navigator.pop(ctx);
              _toggleDesktopMode();
            },
          ),
          ListTile(
            leading: const Icon(Icons.history, color: Colors.white70),
            title: Text('${state.tr('History', 'ইতিহাস')} (${state.browserHistory.length})'),
            onTap: () {
              Navigator.pop(ctx);
              _showHistorySheet(context, state);
            },
          ),
          ListTile(
            leading: const Icon(Icons.auto_awesome, color: Colors.amber),
            title: const Text('50 Free Viral AI & GitHub Models'),
            onTap: () {
              Navigator.pop(ctx);
              Navigator.pushNamed(context, '/ai-models');
            },
          ),
          ListTile(
            leading: const Icon(Icons.public, color: Color(0xFFEF4444)),
            title: const Text('Site Directory (100+ Portals)'),
            onTap: () {
              Navigator.pop(ctx);
              Navigator.pushNamed(context, '/site-directory');
            },
          ),
          ListTile(
            leading: const Icon(Icons.shield, color: Colors.green),
            title: const Text('AdBlock & Privacy DNS'),
            onTap: () {
              Navigator.pop(ctx);
              Navigator.pushNamed(context, '/adblock-dns');
            },
          ),
        ],
      ),
    );
  }

  void _showHistorySheet(BuildContext context, AppState state) {
    showModalBottomSheet(
      context: context,
      backgroundColor: const Color(0xFF1F1F24),
      builder: (ctx) => Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          ListTile(
            title: Text(state.tr('Browsing History', 'ব্রাউজিং ইতিহাস'), style: const TextStyle(fontWeight: FontWeight.bold)),
            trailing: TextButton(
              onPressed: () {
                state.clearHistory();
                Navigator.pop(ctx);
              },
              child: Text(state.tr('Clear All', 'সব মুছুন'), style: const TextStyle(color: Color(0xFFEF4444))),
            ),
          ),
          if (state.browserHistory.isEmpty)
            Padding(
              padding: const EdgeInsets.all(24),
              child: Text(state.tr('No history yet.', 'কোনো ইতিহাস নেই।'), style: const TextStyle(color: Colors.grey)),
            )
          else
            Flexible(
              child: ListView.builder(
                shrinkWrap: true,
                itemCount: state.browserHistory.length,
                itemBuilder: (_, i) {
                  final entry = state.browserHistory[i];
                  return ListTile(
                    title: Text(entry.title, maxLines: 1, overflow: TextOverflow.ellipsis),
                    subtitle: Text(entry.url, maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(fontSize: 11, color: Colors.grey)),
                    onTap: () {
                      Navigator.pop(ctx);
                      _navigateToInput(entry.url);
                    },
                  );
                },
              ),
            ),
        ],
      ),
    );
  }
}
