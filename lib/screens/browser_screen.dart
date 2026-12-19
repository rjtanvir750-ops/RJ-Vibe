import 'dart:async';
import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:url_launcher/url_launcher.dart';
import 'package:webview_flutter/webview_flutter.dart';
import 'package:webview_flutter_android/webview_flutter_android.dart';

import '../data/seed_data.dart';
import '../models/app_models.dart';
import '../state/app_state.dart';
import '../utils/adult_gate.dart';
import '../utils/formatters.dart';
import '../widgets/download_sheet.dart';

class _BrowserTab {
  String url = '';
  String title = 'RJFlix Browser';
  bool incognito;
  WebViewController? controller;
  bool loadedOnce = false;
  _BrowserTab({this.incognito = false});
}

class BrowserScreen extends StatefulWidget {
  const BrowserScreen({super.key, this.initialUrl});

  /// When set, the browser opens this URL immediately. Used by the AI and
  /// 18+ directories so a tap always lands on the site instead of relying on
  /// a tab-switch hand-off.
  final String? initialUrl;

  @override
  State<BrowserScreen> createState() => _BrowserScreenState();
}

class _BrowserScreenState extends State<BrowserScreen> {
  final TextEditingController _addressController = TextEditingController();

  bool _isWebViewOpen = false;
  bool _desktopMode = false;
  bool _incognito = false;
  int _loadingProgress = 0;
  String _currentUrl = '';
  String _currentTitle = 'RJFlix Browser';
  String? _webError;
  bool _didApplyInitialUrl = false;
  String? _detectedMediaUrl;
  List<String> _mediaImages = [];
  List<String> _mediaCandidates = [];
  AppState? _attachedState;
  final List<_BrowserTab> _tabs = [_BrowserTab()];
  int _activeTab = 0;

  _BrowserTab get _tab => _tabs[_activeTab];

  void _saveTabState() {
    _tab.url = _currentUrl;
    _tab.title = _currentTitle;
    _tab.incognito = _incognito;
  }

  void _applyTab() {
    final t = _tab;
    setState(() {
      _incognito = t.incognito;
      _currentUrl = t.url;
      _currentTitle = t.title.isEmpty ? 'RJFlix Browser' : t.title;
      _addressController.text = t.url;
      _detectedMediaUrl = (t.url.isNotEmpty && isDirectMediaUrl(t.url))
          ? t.url
          : null;
      _mediaCandidates = [];
      _mediaImages = const [];
      _isWebViewOpen = t.url.isNotEmpty;
    });
    if (t.url.isNotEmpty && !t.loadedOnce) {
      t.loadedOnce = true;
      _controllerForTab(t).loadRequest(Uri.parse(t.url));
    }
  }

  WebViewController _ensureWebController() => _controllerForTab(_tab);

  /// Each tab owns a live WebViewController so switching tabs preserves
  /// page state (scroll, JS, back stack) instead of reloading.
  WebViewController _controllerForTab(_BrowserTab tab) {
    final existing = tab.controller;
    if (existing != null) return existing;
    late final WebViewController controller;
    controller = WebViewController()
      ..setJavaScriptMode(JavaScriptMode.unrestricted)
      ..setBackgroundColor(const Color(0xFF131317))
      ..setNavigationDelegate(
        NavigationDelegate(
          onProgress: (progress) {
            if (mounted && identical(_tab, tab)) {
              setState(() => _loadingProgress = progress);
            }
          },
          onPageStarted: (url) {
            tab.url = url;
            if (!mounted || !identical(_tab, tab)) return;
            setState(() {
              _webError = null;
              _currentUrl = url;
              _addressController.text = url;
              _detectedMediaUrl = isDirectMediaUrl(url) ? url : null;
              _mediaCandidates = [];
              _mediaImages = const [];
            });
          },
          onPageFinished: (url) async {
            final title = await controller.getTitle() ?? url;
            tab.url = url;
            tab.title = title;
            if (!mounted) return;
            if (!tab.incognito) _attachedState?.recordHistory(url, title);
            if (!identical(_tab, tab)) return;
            setState(() {
              _webError = null;
              _currentUrl = url;
              _currentTitle = title;
              _addressController.text = url;
            });
            _scanForVideoSources();
          },
          onWebResourceError: (error) {
            if (!mounted || !identical(_tab, tab)) return;
            if (error.isForMainFrame ?? true) {
              setState(() {
                _webError = error.description;
                _loadingProgress = 0;
              });
            }
          },
          onNavigationRequest: (request) {
            // Share links like snssdk1233://aweme/... open an app, not a web
            // page. Unsupported schemes used to land on a WebView
            // "ERR_UNKNOWN_URL_SCHEME" error page; instead unwrap the real
            // https link when present, else hand it to the matching app.
            final reqUri = Uri.tryParse(request.url);
            final scheme = (reqUri?.scheme ?? '').toLowerCase();
            const webSchemes = {
              'http',
              'https',
              'about',
              'file',
              'data',
              'blob',
              '',
            };
            if (!webSchemes.contains(scheme)) {
              final target =
                  reqUri?.queryParameters['params_url'] ??
                  reqUri?.queryParameters['url'] ??
                  reqUri?.queryParameters['target'];
              if (target != null && target.startsWith('http')) {
                controller.loadRequest(Uri.parse(target));
              } else {
                unawaited(_openExternalLink(request.url));
              }
              return NavigationDecision.prevent;
            }
            final state = _attachedState;
            if (state != null && state.shouldBlockUrl(request.url)) {
              if (mounted) {
                showAppSnackBar(
                  context,
                  request.url.contains('porn') || request.url.contains('xxx')
                      ? 'Blocked by Safe content filter'
                      : 'Blocked by AdBlock shield',
                );
              }
              return NavigationDecision.prevent;
            }
            if (isDirectMediaUrl(request.url) &&
                identical(_tab, tab) &&
                mounted) {
              setState(() => _detectedMediaUrl = request.url);
            }
            return NavigationDecision.navigate;
          },
        ),
      );

    final platform = controller.platform;
    if (platform is AndroidWebViewController) {
      platform.setMediaPlaybackRequiresUserGesture(false);
      // A plain mobile-Chrome UA (without the WebView "wv" marker): sites
      // like X and Google refuse sign-ins from marked WebView agents
      // ("you are not allowed to log in at this time").
      platform.setUserAgent(
        _desktopMode
            ? 'Mozilla/5.0 (X11; Linux x86_64) AppleWebKit/537.36 (KHTML, like Gecko) Chrome/126.0.0.0 Safari/537.36'
            : 'Mozilla/5.0 (Linux; Android 13; Pixel 7) AppleWebKit/537.36 (KHTML, like Gecko) Chrome/126.0.0.0 Mobile Safari/537.36',
      );
    }
    tab.controller = controller;
    return controller;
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
    final initial = widget.initialUrl;
    if (!_didApplyInitialUrl && initial != null && initial.trim().isNotEmpty) {
      _didApplyInitialUrl = true;
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) _navigateToInput(initial);
      });
    }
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

  Future<void> _scanForVideoSources() async {
    final wc = _tab.controller;
    if (wc == null) return;

    const script = '''
(function(){
  var urls = [];
  function push(u){ if(!u) return; if(u.indexOf('blob:')===0 || u.indexOf('data:')===0) return; if(urls.indexOf(u)<0) urls.push(u); }
  var imgs = [];
  function pushImg(u){ if(!u) return; if(u.indexOf('data:')===0) return; if(imgs.indexOf(u)<0) imgs.push(u); }
  document.querySelectorAll('video').forEach(function(v){
    try { v.setAttribute('playsinline',''); v.setAttribute('autoplay',''); if(v.paused) { v.play().catch(function(){}); } } catch(e){}
    push(v.currentSrc); push(v.src);
  });
  document.querySelectorAll('video source').forEach(function(s){ push(s.src); });
  document.querySelectorAll('img').forEach(function(im){ try{ pushImg(im.currentSrc || im.src); }catch(e){} });
  try {
    performance.getEntriesByType('resource').forEach(function(r){
      if(/\\.(mp4|m3u8|mpd|webm|m4a|mp3)(\\?|#|\$)/i.test(r.name) || r.name.indexOf('video.twimg.com')>=0) push(r.name);
    });
  } catch(e){}
  return JSON.stringify({v: urls.slice(0, 12), i: imgs.slice(0, 12)});
})()
''';

    try {
      final raw = await wc.runJavaScriptReturningResult(script);
      var text = raw.toString();
      if (text.startsWith('"') && text.endsWith('"')) {
        text = text.substring(1, text.length - 1);
        text = text.replaceAll(r'\"', '"');
      }
      final decoded = jsonDecode(text);
      List<dynamic> urls = [];
      List<dynamic> imgs = [];
      if (decoded is Map) {
        urls = (decoded['v'] as List?) ?? [];
        imgs = (decoded['i'] as List?) ?? [];
      } else if (decoded is List) {
        urls = decoded;
      }
      final videoUrls = urls
          .map((e) => e.toString())
          .where((e) => e.startsWith('http'))
          .toList();
      final imageUrls = imgs
          .map((e) => e.toString())
          .where((e) => e.startsWith('http'))
          .toList();
      if (!mounted) return;
      setState(() {
        _mediaCandidates = videoUrls;
        _mediaImages = imageUrls;
        if (videoUrls.isNotEmpty) {
          _detectedMediaUrl = videoUrls.firstWhere(
            (u) =>
                u.toLowerCase().contains('.m3u8') ||
                u.toLowerCase().contains('.mp4'),
            orElse: () => videoUrls.first,
          );
        }
      });
    } catch (_) {}
  }

  void _navigateToInput(String rawInput) {
    final trimmed = rawInput.trim();
    if (trimmed.isEmpty) return;

    final state = _attachedState;
    String targetUrl;
    if (trimmed.startsWith('http://') || trimmed.startsWith('https://')) {
      targetUrl = trimmed;
    } else if (!trimmed.contains(' ') && trimmed.contains('.')) {
      targetUrl = 'https://$trimmed';
    } else {
      final engine = state?.activeSearchEngine ?? searchEngines.first;
      targetUrl = engine.queryUrl(trimmed);
    }

    final wc = _ensureWebController();
    _tab.url = targetUrl;
    setState(() {
      _isWebViewOpen = true;
      _webError = null;
      _currentUrl = targetUrl;
      _addressController.text = targetUrl;
      _detectedMediaUrl = isDirectMediaUrl(targetUrl) ? targetUrl : null;
      _mediaCandidates = [];
    });
    _tab.loadedOnce = true;
    wc.loadRequest(Uri.parse(targetUrl));
  }

  Future<void> _toggleDesktopMode() async {
    setState(() => _desktopMode = !_desktopMode);
    final ua = _desktopMode
        ? 'Mozilla/5.0 (X11; Linux x86_64) AppleWebKit/537.36 (KHTML, like Gecko) Chrome/126.0.0.0 Safari/537.36'
        : null;
    for (final t in _tabs) {
      await t.controller?.setUserAgent(ua);
    }
    if (_isWebViewOpen) {
      await _tab.controller?.reload();
    }
  }

  void _goHomeTab() {
    _tab.url = '';
    _tab.title = 'RJFlix Browser';
    _applyTab();
  }

  void _newTab({bool incognito = false}) {
    _saveTabState();
    setState(() {
      _tabs.add(_BrowserTab(incognito: incognito));
      _activeTab = _tabs.length - 1;
    });
    _applyTab();
  }

  void _switchTab(int index) {
    if (index < 0 || index >= _tabs.length || index == _activeTab) return;
    _saveTabState();
    setState(() => _activeTab = index);
    _applyTab();
  }

  void _closeTab(int index) {
    if (index < 0 || index >= _tabs.length) return;
    final wasActive = index == _activeTab;
    if (_tabs.length <= 1) {
      final keepIncognito = _tabs[index].incognito;
      setState(() {
        _tabs[index] = _BrowserTab(incognito: keepIncognito);
      });
      if (wasActive) _applyTab();
      return;
    }
    setState(() {
      _tabs.removeAt(index);
      if (_activeTab > index) {
        _activeTab--;
      } else if (wasActive) {
        _activeTab = index.clamp(0, _tabs.length - 1);
      }
    });
    if (wasActive) _applyTab();
  }

  Future<void> _showTabsSheet(BuildContext context, AppState state) async {
    _saveTabState();
    await showModalBottomSheet<void>(
      context: context,
      backgroundColor: const Color(0xFF1F1F24),
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
      ),
      builder: (ctx) => SafeArea(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 14, 8, 8),
              child: Row(
                children: [
                  Text(
                    '${state.tr('Tabs', 'ট্যাব')} (${_tabs.length})',
                    style: const TextStyle(
                      fontSize: 16,
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                  const Spacer(),
                  TextButton.icon(
                    onPressed: () {
                      Navigator.pop(ctx);
                      _newTab();
                    },
                    icon: const Icon(Icons.add, size: 18),
                    label: Text(state.tr('New tab', 'নতুন ট্যাব')),
                    style: TextButton.styleFrom(
                      foregroundColor: const Color(0xFFEF4444),
                    ),
                  ),
                  TextButton.icon(
                    onPressed: () {
                      Navigator.pop(ctx);
                      _newTab(incognito: true);
                    },
                    icon: const Icon(Icons.visibility_off_outlined, size: 18),
                    label: Text(state.tr('Incognito', 'ইনকগনিটো')),
                    style: TextButton.styleFrom(
                      foregroundColor: const Color(0xFFC084FC),
                    ),
                  ),
                ],
              ),
            ),
            SizedBox(
              height: 330,
              child: GridView.builder(
                padding: const EdgeInsets.all(12),
                gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
                  crossAxisCount: 2,
                  crossAxisSpacing: 10,
                  mainAxisSpacing: 10,
                  childAspectRatio: 1.35,
                ),
                itemCount: _tabs.length,
                itemBuilder: (c, i) {
                  final tab = _tabs[i];
                  final isActive = i == _activeTab;
                  final host = Uri.tryParse(tab.url)?.host ?? tab.url;
                  return GestureDetector(
                    onTap: () {
                      Navigator.pop(ctx);
                      _switchTab(i);
                    },
                    child: Container(
                      padding: const EdgeInsets.all(10),
                      decoration: BoxDecoration(
                        color: isActive
                            ? const Color(0xFF3A151C)
                            : const Color(0xFF15151C),
                        borderRadius: BorderRadius.circular(14),
                        border: Border.all(
                          color: isActive
                              ? const Color(0xFFEF4444)
                              : Colors.white10,
                        ),
                      ),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Row(
                            children: [
                              if (tab.incognito)
                                const Icon(
                                  Icons.visibility_off,
                                  color: Color(0xFFC084FC),
                                  size: 14,
                                ),
                              if (tab.incognito) const SizedBox(width: 4),
                              Expanded(
                                child: Text(
                                  tab.title.isEmpty ? host : tab.title,
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: const TextStyle(
                                    fontSize: 12,
                                    fontWeight: FontWeight.w600,
                                  ),
                                ),
                              ),
                              GestureDetector(
                                onTap: () => _closeTab(i),
                                child: const Icon(
                                  Icons.close,
                                  color: Colors.grey,
                                  size: 16,
                                ),
                              ),
                            ],
                          ),
                          const SizedBox(height: 6),
                          Text(
                            host.isEmpty
                                ? state.tr('New tab', 'নতুন ট্যাব')
                                : host,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: const TextStyle(
                              color: Colors.grey,
                              fontSize: 11,
                            ),
                          ),
                        ],
                      ),
                    ),
                  );
                },
              ),
            ),
            const SizedBox(height: 8),
          ],
        ),
      ),
    );
    if (mounted) setState(() {});
  }

  Future<void> _clearCache() async {
    for (final t in _tabs) {
      await t.controller?.clearCache();
      await t.controller?.clearLocalStorage();
    }
    await WebViewCookieManager().clearCookies();
    if (mounted) showAppSnackBar(context, 'Browser cache & cookies cleared');
  }

  /// The link used by the always-visible download button.
  String get _downloadTarget {
    if (_detectedMediaUrl != null && _detectedMediaUrl!.isNotEmpty)
      return _detectedMediaUrl!;
    if (_mediaCandidates.isNotEmpty) return _mediaCandidates.first;
    return _currentUrl;
  }

  Future<void> _showImagePicker(BuildContext context, AppState state) async {
    final picked = await showDialog<String>(
      context: context,
      builder: (dctx) => AlertDialog(
        backgroundColor: const Color(0xFF1F1F24),
        title: Text(state.tr('Download image', 'ছবি ডাউনলোড করুন')),
        content: SizedBox(
          width: 420,
          height: 330,
          child: GridView.builder(
            gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
              crossAxisCount: 3,
              crossAxisSpacing: 6,
              mainAxisSpacing: 6,
            ),
            itemCount: _mediaImages.length,
            itemBuilder: (c, i) => GestureDetector(
              onTap: () => Navigator.pop(dctx, _mediaImages[i]),
              child: ClipRRect(
                borderRadius: BorderRadius.circular(8),
                child: Image.network(
                  _mediaImages[i],
                  fit: BoxFit.cover,
                  errorBuilder: (_, __, ___) => const Icon(
                    Icons.broken_image_outlined,
                    color: Colors.grey,
                  ),
                ),
              ),
            ),
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dctx),
            child: Text(state.tr('Cancel', 'বাতিল')),
          ),
        ],
      ),
    );
    if (picked == null || !mounted) return;
    final name = Uri.tryParse(picked)?.pathSegments.isNotEmpty == true
        ? Uri.parse(picked).pathSegments.last
        : 'image';
    showDownloadOptionsSheet(context, title: name, url: picked);
  }

  void _openDownloadSheet(BuildContext context, AppState state, {String? url}) {
    if (url == null &&
        (_detectedMediaUrl == null || _detectedMediaUrl!.isEmpty) &&
        _mediaCandidates.isEmpty &&
        _mediaImages.isNotEmpty) {
      _showImagePicker(context, state);
      return;
    }
    final target = url ?? _downloadTarget;
    if (target.isEmpty) {
      showAppSnackBar(
        context,
        state.tr('Open a page or video first.', 'আগে কোনো পেজ বা ভিডিও খুলুন।'),
      );
      return;
    }
    showDownloadOptionsSheet(
      context,
      title: _currentTitle.isEmpty ? 'RJFlix video' : _currentTitle,
      url: target,
    );
  }

  Future<void> _openExternalLink(String url) async {
    final uri = Uri.tryParse(url);
    if (uri == null) return;
    try {
      final ok = await launchUrl(uri, mode: LaunchMode.externalApplication);
      if (!ok && mounted) {
        showAppSnackBar(context, 'No app can open this link', isError: true);
      }
    } catch (_) {
      if (mounted) {
        showAppSnackBar(context, 'No app can open this link', isError: true);
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final state = AppStateScope.of(context);
    final bookmarked =
        _currentUrl.isNotEmpty && state.isBookmarked(_currentUrl);
    final engine = state.activeSearchEngine;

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
              hintText: state.tr(
                'Search ${engine.name} or type URL',
                '${engine.name}-এ খুঁজুন বা URL লিখুন',
              ),
              prefixIcon: GestureDetector(
                onTap: () => _showEnginePicker(context, state),
                child: Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 8),
                  child: _engineBadge(engine),
                ),
              ),
              suffixIcon: const Icon(Icons.search, size: 18),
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
          if (_incognito)
            const Padding(
              padding: EdgeInsets.only(right: 4),
              child: Icon(
                Icons.visibility_off,
                color: Color(0xFFC084FC),
                size: 18,
              ),
            ),
          IconButton(
            tooltip: state.tr('Tabs', 'ট্যাব'),
            icon: Container(
              padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 2),
              decoration: BoxDecoration(
                border: Border.all(color: Colors.white54),
                borderRadius: BorderRadius.circular(6),
              ),
              child: Text(
                '${_tabs.length}',
                style: const TextStyle(
                  fontSize: 12,
                  fontWeight: FontWeight.bold,
                ),
              ),
            ),
            onPressed: () => _showTabsSheet(context, state),
          ),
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
            child: _isWebViewOpen
                ? _buildWebViewBody(state)
                : _buildSpeedDialHome(context, state),
          ),
        ],
      ),
      floatingActionButton: Padding(
        padding: const EdgeInsets.only(bottom: 76),
        child: FloatingActionButton.extended(
          heroTag: 'browserDownloadFab',
          backgroundColor: const Color(0xFFEF4444),
          icon: const Icon(Icons.download_rounded, color: Colors.white),
          label: Text(
            _detectedMediaUrl != null
                ? state.tr('Download this video', 'এই ভিডিও ডাউনলোড')
                : state.tr('Download', 'ডাউনলোড'),
            style: const TextStyle(
              color: Colors.white,
              fontWeight: FontWeight.bold,
            ),
          ),
          onPressed: () => _isWebViewOpen
              ? _openDownloadSheet(context, state)
              : _askForLink(context, state),
        ),
      ),
    );
  }

  Future<void> _askForLink(BuildContext context, AppState state) async {
    final controller = TextEditingController(text: _currentUrl);
    final link = await showDialog<String>(
      context: context,
      builder: (ctx) => AlertDialog(
        backgroundColor: const Color(0xFF1F1F24),
        title: Text(state.tr('Download from a link', 'লিংক থেকে ডাউনলোড')),
        content: TextField(
          controller: controller,
          autofocus: true,
          decoration: InputDecoration(
            hintText: 'https://… .mp4 / .m3u8 / video page',
            fillColor: const Color(0xFF131317),
            filled: true,
            border: OutlineInputBorder(borderRadius: BorderRadius.circular(12)),
          ),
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
            onPressed: () => Navigator.pop(ctx, controller.text.trim()),
            child: Text(
              state.tr('Continue', 'চালিয়ে যান'),
              style: const TextStyle(color: Colors.white),
            ),
          ),
        ],
      ),
    );
    controller.dispose();
    if (link == null || link.isEmpty || !context.mounted) return;
    final parsed = Uri.tryParse(link);
    final segments = parsed?.pathSegments ?? const <String>[];
    final rawName = segments.isNotEmpty ? segments.last.split('.').first : '';
    showDownloadOptionsSheet(
      context,
      title: rawName.isEmpty ? 'RJFlix video' : rawName,
      url: link,
    );
  }

  Widget _engineBadge(SearchEngineEntry engine) {
    final color = _hexColor(engine.color);
    return Container(
      width: 26,
      height: 26,
      decoration: BoxDecoration(
        color: Colors.white,
        shape: BoxShape.circle,
        border: Border.all(color: color.withValues(alpha: 0.5)),
      ),
      child: Center(
        child: Text(
          engine.name.substring(0, 1),
          style: TextStyle(
            color: color,
            fontWeight: FontWeight.w800,
            fontSize: 14,
          ),
        ),
      ),
    );
  }

  Color _hexColor(String hex) {
    final cleaned = hex.replaceFirst('#', '');
    return Color(int.parse('FF$cleaned', radix: 16));
  }

  Widget _buildWebViewBody(AppState state) {
    final wc = _ensureWebController();
    return Column(
      children: [
        Expanded(
          child: Stack(
            children: [
              for (var i = 0; i < _tabs.length; i++)
                Offstage(
                  offstage: i != _activeTab,
                  child: WebViewWidget(controller: _controllerForTab(_tabs[i])),
                ),
              if (_webError != null)
                Positioned.fill(
                  child: Container(
                    color: const Color(0xFF131317),
                    padding: const EdgeInsets.all(28),
                    child: Column(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        const Icon(
                          Icons.wifi_off_rounded,
                          size: 48,
                          color: Colors.grey,
                        ),
                        const SizedBox(height: 14),
                        Text(
                          state.tr(
                            'This site could not load.',
                            'এই সাইটটি লোড হয়নি।',
                          ),
                          style: const TextStyle(
                            fontSize: 16,
                            fontWeight: FontWeight.bold,
                          ),
                          textAlign: TextAlign.center,
                        ),
                        const SizedBox(height: 6),
                        Text(
                          _webError!,
                          maxLines: 2,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(
                            fontSize: 11,
                            color: Colors.grey,
                          ),
                          textAlign: TextAlign.center,
                        ),
                        const SizedBox(height: 18),
                        FilledButton.icon(
                          style: FilledButton.styleFrom(
                            backgroundColor: const Color(0xFFEF4444),
                          ),
                          onPressed: () {
                            setState(() => _webError = null);
                            wc.reload();
                          },
                          icon: const Icon(Icons.refresh, size: 18),
                          label: Text(state.tr('Try again', 'আবার চেষ্টা')),
                        ),
                        const SizedBox(height: 8),
                        OutlinedButton.icon(
                          onPressed: () {
                            final url = _currentUrl.isNotEmpty
                                ? _currentUrl
                                : _tab.url;
                            if (url.isNotEmpty) {
                              launchUrl(
                                Uri.parse(url),
                                mode: LaunchMode.externalApplication,
                              );
                            }
                          },
                          icon: const Icon(Icons.open_in_new, size: 18),
                          label: Text(
                            state.tr('Open in browser', 'ব্রাউজারে খুলুন'),
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
            ],
          ),
        ),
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
                onPressed: _goHomeTab,
              ),
              IconButton(
                icon: const Icon(Icons.refresh),
                onPressed: () => wc.reload(),
              ),
              IconButton(
                icon: const Icon(
                  Icons.download_for_offline,
                  color: Color(0xFFEF4444),
                ),
                onPressed: () => _openDownloadSheet(context, state),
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
        if (_incognito)
          Container(
            margin: const EdgeInsets.only(bottom: 10),
            padding: const EdgeInsets.all(10),
            decoration: BoxDecoration(
              color: const Color(0x332A1A3E),
              borderRadius: BorderRadius.circular(12),
              border: Border.all(color: const Color(0x66C084FC)),
            ),
            child: const Row(
              children: [
                Icon(Icons.visibility_off, size: 16, color: Color(0xFFC084FC)),
                SizedBox(width: 8),
                Text(
                  'Incognito mode — history is not saved',
                  style: TextStyle(fontSize: 12),
                ),
              ],
            ),
          ),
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
                color: state.isAdBlockEnabled
                    ? Colors.greenAccent
                    : Colors.grey,
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      state.activeDnsProfile.name,
                      style: const TextStyle(
                        fontWeight: FontWeight.bold,
                        fontSize: 13,
                      ),
                    ),
                    Text(
                      '${state.adsBlockedCount} ${state.tr('ads/trackers blocked', 'টি অ্যাড/ট্র্যাকার ব্লক হয়েছে')}${state.safeContent ? ' • Safe filter ON' : ''}',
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
            _siteIcon(
              context,
              'YouTube',
              Icons.play_circle_fill,
              const Color(0xFFFF0000),
              url: 'https://www.youtube.com',
            ),
            _siteIcon(
              context,
              'Instagram',
              Icons.camera_alt_rounded,
              Colors.pinkAccent,
              gradient: const LinearGradient(
                colors: [
                  Color(0xFFFA7E1E),
                  Color(0xFFD62976),
                  Color(0xFF962FBF),
                ],
                begin: Alignment.topLeft,
                end: Alignment.bottomRight,
              ),
              url: 'https://www.instagram.com',
            ),
            _siteIcon(
              context,
              'Facebook',
              Icons.facebook,
              const Color(0xFF1877F2),
              url: 'https://www.facebook.com',
            ),
            _siteIcon(
              context,
              'TikTok',
              Icons.music_note,
              Colors.black,
              url: 'https://www.tiktok.com',
            ),
            _siteIcon(
              context,
              'Twitter/X',
              Icons.close,
              Colors.black,
              url: 'https://x.com',
            ),
            _siteIcon(
              context,
              'SoundCloud',
              Icons.cloud,
              const Color(0xFFFF5500),
              url: 'https://soundcloud.com',
            ),
            _siteIcon(
              context,
              'Status Saver',
              Icons.chat_bubble_rounded,
              const Color(0xFF25D366),
              route: '/status-saver',
            ),
            ...state.customShortcuts.map(
              (e) => _siteIcon(
                context,
                e.title,
                Icons.public,
                const Color(0xFF27272E),
                url: e.url,
                onLongPress: () => _confirmRemoveShortcut(context, state, e),
              ),
            ),
            _siteIcon(
              context,
              state.tr('Add site', 'সাইট যোগ করুন'),
              Icons.add,
              const Color(0xFF1F1F24),
              onTap: () => _showAddSiteDialog(context, state),
            ),
            _siteIcon(
              context,
              '100+ Sites',
              Icons.public,
              const Color(0xFF1F1F24),
              iconColor: const Color(0xFFEF4444),
              route: '/site-directory',
            ),
            _siteIcon(
              context,
              'AI Models',
              Icons.auto_awesome,
              const Color(0xFF2A2110),
              iconColor: Colors.amber,
              route: '/ai-models',
            ),
            _siteIcon(
              context,
              'AdBlock',
              Icons.shield,
              const Color(0xFF142B1C),
              iconColor: Colors.greenAccent,
              route: '/adblock-dns',
            ),
          ],
        ),
        if (state.showAdultSites) ...[
          const SizedBox(height: 16),
          Card(
            color: const Color(0xFF1F1F24),
            child: ListTile(
              leading: const Icon(
                Icons.folder_special,
                color: Color(0xFFEF4444),
              ),
              title: Text(
                state.tr('18+ Adult folder (50)', '১৮+ অ্যাডাল্ট ফোল্ডার (৫০)'),
                style: const TextStyle(fontWeight: FontWeight.w600),
              ),
              subtitle: Text(
                state.tr(
                  'Hidden folder · 50 adult sites',
                  'লুকানো ফোল্ডার · ৫০টি অ্যাডাল্ট সাইট',
                ),
                style: const TextStyle(fontSize: 11, color: Colors.grey),
              ),
              trailing: const Icon(Icons.chevron_right),
              onTap: () => Navigator.pushNamed(context, '/adult-folder'),
            ),
          ),
        ],
        if (state.bookmarks.isNotEmpty) ...[
          const SizedBox(height: 18),
          Text(
            state.tr('Bookmarks', 'বুকমার্কস'),
            style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 15),
          ),
          const SizedBox(height: 8),
          ...state.bookmarks.map(
            (b) => Card(
              color: const Color(0xFF1F1F24),
              margin: const EdgeInsets.only(bottom: 8),
              child: ListTile(
                leading: const Icon(Icons.star, color: Colors.amber, size: 20),
                title: Text(
                  b.title,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                    fontSize: 13,
                    fontWeight: FontWeight.w600,
                  ),
                ),
                subtitle: Text(
                  b.url,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(fontSize: 11, color: Colors.grey),
                ),
                onTap: () => _navigateToInput(b.url),
              ),
            ),
          ),
        ],
        const SizedBox(height: 18),
        Row(
          children: [
            _quickCard(
              Icons.bookmark_rounded,
              const Color(0xFFEF4444),
              state.tr('Bookmarks', 'বুকমার্কস'),
              () => _showBookmarksSheet(context, state),
            ),
            const SizedBox(width: 10),
            _quickCard(
              Icons.history_rounded,
              const Color(0xFFEF4444),
              state.tr('History', 'ইতিহাস'),
              () => _showHistorySheet(context, state),
            ),
            const SizedBox(width: 10),
            _quickCard(
              Icons.public,
              const Color(0xFFEF4444),
              state.tr('Sites', 'সাইটসমূহ'),
              () => Navigator.pushNamed(context, '/site-directory'),
            ),
          ],
        ),
        if (state.browserHistory.isNotEmpty) ...[
          const SizedBox(height: 20),
          Row(
            children: [
              Text(
                state.tr('Recent', 'সাম্প্রতিক'),
                style: const TextStyle(
                  fontWeight: FontWeight.bold,
                  fontSize: 15,
                ),
              ),
              const Spacer(),
              TextButton(
                onPressed: () => _showHistorySheet(context, state),
                style: TextButton.styleFrom(
                  foregroundColor: const Color(0xFFEF4444),
                ),
                child: Text(state.tr('See all', 'সব দেখুন')),
              ),
            ],
          ),
          ...state.browserHistory.take(5).map((h) {
            final host = Uri.tryParse(h.url)?.host ?? h.url;
            final bare = host.startsWith('www.') ? host.substring(4) : host;
            final initial = bare.isNotEmpty ? bare[0].toUpperCase() : '•';
            return Container(
              margin: const EdgeInsets.only(bottom: 8),
              decoration: BoxDecoration(
                color: const Color(0xFF1A1A20),
                borderRadius: BorderRadius.circular(14),
                border: Border.all(color: Colors.white10),
              ),
              child: Material(
                type: MaterialType.transparency,
                child: InkWell(
                  borderRadius: BorderRadius.circular(14),
                  onTap: () => _navigateToInput(h.url),
                  child: Padding(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 12,
                      vertical: 10,
                    ),
                    child: Row(
                      children: [
                        CircleAvatar(
                          radius: 16,
                          backgroundColor: const Color(0xFF3A151C),
                          child: Text(
                            initial,
                            style: const TextStyle(
                              color: Color(0xFFEF4444),
                              fontWeight: FontWeight.bold,
                              fontSize: 13,
                            ),
                          ),
                        ),
                        const SizedBox(width: 12),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                h.title,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: const TextStyle(
                                  fontWeight: FontWeight.w600,
                                  fontSize: 13,
                                ),
                              ),
                              Text(
                                host,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: const TextStyle(
                                  color: Colors.grey,
                                  fontSize: 11,
                                ),
                              ),
                            ],
                          ),
                        ),
                        const Icon(
                          Icons.chevron_right,
                          color: Colors.grey,
                          size: 18,
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            );
          }),
        ],
      ],
    );
  }

  Widget _quickCard(
    IconData icon,
    Color color,
    String label,
    VoidCallback onTap,
  ) {
    return Expanded(
      child: GestureDetector(
        onTap: onTap,
        child: Container(
          padding: const EdgeInsets.symmetric(vertical: 16),
          decoration: BoxDecoration(
            color: const Color(0xFF1A1A20),
            borderRadius: BorderRadius.circular(14),
            border: Border.all(color: Colors.white10),
          ),
          child: Column(
            children: [
              Icon(icon, color: color, size: 22),
              const SizedBox(height: 6),
              Text(
                label,
                style: const TextStyle(
                  fontSize: 12,
                  fontWeight: FontWeight.w600,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Future<void> _showAddSiteDialog(BuildContext context, AppState state) async {
    final nameCtrl = TextEditingController();
    final urlCtrl = TextEditingController();
    final saved = await showDialog<bool>(
      context: context,
      builder: (dctx) => AlertDialog(
        backgroundColor: const Color(0xFF1F1F24),
        title: Text(state.tr('Add site', 'সাইট যোগ করুন')),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            TextField(
              controller: nameCtrl,
              decoration: InputDecoration(
                labelText: state.tr('Name (optional)', 'নাম (ঐচ্ছিক)'),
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
    state.addCustomShortcut(rawName, rawUrl);
    if (!mounted) return;
    showAppSnackBar(context, state.tr('Site added', 'সাইট যোগ হয়েছে'));
  }

  Future<void> _confirmRemoveShortcut(
    BuildContext context,
    AppState state,
    BrowserEntry entry,
  ) async {
    final yes = await showDialog<bool>(
      context: context,
      builder: (dctx) => AlertDialog(
        backgroundColor: const Color(0xFF1F1F24),
        title: Text(state.tr('Remove shortcut?', 'শর্টকাট সরাবেন?')),
        content: Text(entry.title),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dctx, false),
            child: Text(state.tr('Cancel', 'বাতিল')),
          ),
          TextButton(
            onPressed: () => Navigator.pop(dctx, true),
            child: Text(
              state.tr('Remove', 'সরান'),
              style: const TextStyle(color: Color(0xFFEF4444)),
            ),
          ),
        ],
      ),
    );
    if (yes == true) state.removeCustomShortcut(entry);
  }

  Widget _siteIcon(
    BuildContext context,
    String label,
    IconData icon,
    Color color, {
    String? url,
    String? route,
    Gradient? gradient,
    Color? iconColor,
    VoidCallback? onTap,
    VoidCallback? onLongPress,
  }) {
    return GestureDetector(
      onTap:
          onTap ??
          () {
            if (route != null) {
              Navigator.pushNamed(context, route);
            } else if (url != null) {
              _navigateToInput(url);
            }
          },
      onLongPress: onLongPress,
      child: Column(
        children: [
          Container(
            width: 52,
            height: 52,
            decoration: BoxDecoration(
              gradient: gradient,
              color: gradient == null ? color : null,
              borderRadius: BorderRadius.circular(14),
            ),
            child: Icon(icon, color: iconColor ?? Colors.white, size: 26),
          ),
          const SizedBox(height: 5),
          Text(
            label,
            style: const TextStyle(fontSize: 11),
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            textAlign: TextAlign.center,
          ),
        ],
      ),
    );
  }

  void _showEnginePicker(BuildContext context, AppState state) {
    showModalBottomSheet(
      context: context,
      backgroundColor: const Color(0xFF1F1F24),
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
      ),
      builder: (ctx) => ListView(
        shrinkWrap: true,
        padding: const EdgeInsets.symmetric(vertical: 8),
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 8, 16, 4),
            child: Text(
              state.tr('CHOOSE SEARCH ENGINE', 'সার্চ ইঞ্জিন বাছুন'),
              style: const TextStyle(
                fontSize: 11,
                fontWeight: FontWeight.bold,
                letterSpacing: 0.8,
                color: Colors.grey,
              ),
            ),
          ),
          ...searchEngines.map((engine) {
            final selected = engine.id == state.searchEngineId;
            return ListTile(
              leading: _engineBadge(engine),
              title: Text(
                engine.name,
                style: const TextStyle(fontWeight: FontWeight.w600),
              ),
              subtitle: Text(
                engine.host,
                style: const TextStyle(fontSize: 11, color: Colors.grey),
              ),
              trailing: selected
                  ? const Icon(Icons.check, color: Color(0xFFEF4444))
                  : null,
              onTap: () {
                state.setSearchEngine(engine.id);
                Navigator.pop(ctx);
              },
            );
          }),
        ],
      ),
    );
  }

  void _showBrowserMenu(BuildContext context, AppState state) {
    showModalBottomSheet(
      context: context,
      backgroundColor: const Color(0xFF1F1F24),
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
      ),
      builder: (ctx) => ListView(
        shrinkWrap: true,
        children: [
          ListTile(
            leading: const Icon(Icons.tab_outlined, color: Colors.white70),
            title: Text('${state.tr('Tabs', 'ট্যাব')} (${_tabs.length})'),
            onTap: () {
              Navigator.pop(ctx);
              _showTabsSheet(context, state);
            },
          ),
          ListTile(
            leading: const Icon(Icons.add, color: Colors.white70),
            title: Text(state.tr('New tab', 'নতুন ট্যাব')),
            onTap: () {
              Navigator.pop(ctx);
              _newTab();
            },
          ),
          SwitchListTile(
            value: _incognito,
            activeColor: const Color(0xFFC084FC),
            secondary: const Icon(Icons.visibility_off, color: Colors.white70),
            title: Text(state.tr('Incognito mode', 'ইনকগনিটো মোড')),
            subtitle: Text(
              state.tr('No history is saved', 'ইতিহাস সেভ হবে না'),
              style: const TextStyle(fontSize: 11, color: Colors.grey),
            ),
            onChanged: (v) {
              setState(() => _incognito = v);
              _tab.incognito = v;
              if (!v) _clearCache();
              Navigator.pop(ctx);
            },
          ),
          ListTile(
            leading: const Icon(Icons.download_outlined, color: Colors.white70),
            title: Text(state.tr('Downloads', 'ডাউনলোড')),
            onTap: () {
              Navigator.pop(ctx);
              state.setTab(1);
            },
          ),
          ListTile(
            leading: const Icon(Icons.history, color: Colors.white70),
            title: Text(
              '${state.tr('History', 'ইতিহাস')} (${state.browserHistory.length})',
            ),
            onTap: () {
              Navigator.pop(ctx);
              _showHistorySheet(context, state);
            },
          ),
          ListTile(
            leading: const Icon(Icons.star, color: Colors.white70),
            title: Text(
              '${state.tr('Bookmarks', 'বুকমার্কস')} (${state.bookmarks.length})',
            ),
            onTap: () {
              Navigator.pop(ctx);
              _showBookmarksSheet(context, state);
            },
          ),
          ListTile(
            leading: const Icon(Icons.public, color: Color(0xFFEF4444)),
            title: Text(state.tr('Supported sites', 'সাপোর্টেড সাইট')),
            onTap: () {
              Navigator.pop(ctx);
              Navigator.pushNamed(context, '/site-directory');
            },
          ),
          ListTile(
            leading: const Icon(Icons.person, color: Colors.white70),
            title: Text(state.tr('Site accounts', 'সাইট অ্যাকাউন্ট')),
            onTap: () {
              Navigator.pop(ctx);
              Navigator.pushNamed(context, '/profile');
            },
          ),
          ListTile(
            leading: const Icon(Icons.shield, color: Colors.green),
            title: Text(state.tr('AdBlock DNS', 'অ্যাডব্লক DNS')),
            subtitle: Text(
              state.isAdBlockEnabled
                  ? state.activeDnsProfile.name
                  : state.tr('Off', 'বন্ধ'),
              style: const TextStyle(fontSize: 11, color: Colors.grey),
            ),
            onTap: () {
              Navigator.pop(ctx);
              Navigator.pushNamed(context, '/adblock-dns');
            },
          ),
          SwitchListTile(
            value: state.safeContent,
            activeColor: const Color(0xFFEF4444),
            secondary: const Icon(Icons.lock_outline, color: Colors.white70),
            title: Text(state.tr('Safe content filter', 'সেফ কনটেন্ট ফিল্টার')),
            onChanged: (v) {
              state.setSafeContent(v);
              Navigator.pop(ctx);
            },
          ),
          SwitchListTile(
            value: state.showAdultSites,
            activeColor: const Color(0xFFEF4444),
            secondary: const Icon(Icons.folder_special, color: Colors.white70),
            title: Text(state.tr('18+ adult folder', '১৮+ অ্যাডাল্ট ফোল্ডার')),
            subtitle: Text(
              state.tr(
                '50 sites · hidden by default',
                '৫০টি সাইট · ডিফল্টে লুকানো',
              ),
              style: const TextStyle(fontSize: 11, color: Colors.grey),
            ),
            onChanged: (v) {
              Navigator.pop(ctx);
              if (v) {
                confirmAdultAccess(context, state);
              } else {
                state.setShowAdultSites(false);
              }
            },
          ),
          ListTile(
            leading: const Icon(Icons.cleaning_services, color: Colors.white70),
            title: Text(state.tr('Clear cache', 'ক্যাশে মুছুন')),
            onTap: () {
              Navigator.pop(ctx);
              _clearCache();
            },
          ),
          SwitchListTile(
            value: _desktopMode,
            activeColor: const Color(0xFFEF4444),
            secondary: const Icon(Icons.desktop_windows, color: Colors.white70),
            title: Text(state.tr('Desktop mode', 'ডেস্কটপ মোড')),
            onChanged: (_) {
              Navigator.pop(ctx);
              _toggleDesktopMode();
            },
          ),
        ],
      ),
    );
  }

  void _showBookmarksSheet(BuildContext context, AppState state) {
    showModalBottomSheet(
      context: context,
      backgroundColor: const Color(0xFF1F1F24),
      builder: (ctx) => Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          ListTile(
            title: Text(
              state.tr('Bookmarks', 'বুকমার্কস'),
              style: const TextStyle(fontWeight: FontWeight.bold),
            ),
          ),
          if (state.showAdultSites)
            ListTile(
              leading: const Icon(
                Icons.folder_special,
                color: Color(0xFFEF4444),
              ),
              title: Text(
                state.tr('18+ Adult folder (50)', '১৮+ অ্যাডাল্ট ফোল্ডার (৫০)'),
              ),
              subtitle: Text(
                state.tr(
                  'Tap to open the hidden folder',
                  'লুকানো ফোল্ডার খুলতে ট্যাপ করুন',
                ),
                style: const TextStyle(fontSize: 11, color: Colors.grey),
              ),
              trailing: const Icon(Icons.chevron_right),
              onTap: () {
                Navigator.pop(ctx);
                Navigator.pushNamed(context, '/adult-folder');
              },
            ),
          if (state.bookmarks.isEmpty)
            Padding(
              padding: const EdgeInsets.all(24),
              child: Text(
                state.tr('No bookmarks yet.', 'কোনো বুকমার্ক নেই।'),
                style: const TextStyle(color: Colors.grey),
              ),
            )
          else
            Flexible(
              child: ListView.builder(
                shrinkWrap: true,
                itemCount: state.bookmarks.length,
                itemBuilder: (_, i) {
                  final entry = state.bookmarks[i];
                  return ListTile(
                    title: Text(
                      entry.title,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                    subtitle: Text(
                      entry.url,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(fontSize: 11, color: Colors.grey),
                    ),
                    trailing: IconButton(
                      icon: const Icon(
                        Icons.delete_outline,
                        color: Colors.grey,
                      ),
                      onPressed: () =>
                          state.toggleBookmark(entry.url, entry.title),
                    ),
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

  void _showHistorySheet(BuildContext context, AppState state) {
    showModalBottomSheet(
      context: context,
      backgroundColor: const Color(0xFF1F1F24),
      builder: (ctx) => Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          ListTile(
            title: Text(
              state.tr('Browsing History', 'ব্রাউজিং ইতিহাস'),
              style: const TextStyle(fontWeight: FontWeight.bold),
            ),
            trailing: TextButton(
              onPressed: () {
                state.clearHistory();
                Navigator.pop(ctx);
              },
              child: Text(
                state.tr('Clear All', 'সব মুছুন'),
                style: const TextStyle(color: Color(0xFFEF4444)),
              ),
            ),
          ),
          if (state.browserHistory.isEmpty)
            Padding(
              padding: const EdgeInsets.all(24),
              child: Text(
                state.tr('No history yet.', 'কোনো ইতিহাস নেই।'),
                style: const TextStyle(color: Colors.grey),
              ),
            )
          else
            Flexible(
              child: ListView.builder(
                shrinkWrap: true,
                itemCount: state.browserHistory.length,
                itemBuilder: (_, i) {
                  final entry = state.browserHistory[i];
                  return ListTile(
                    title: Text(
                      entry.title,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                    subtitle: Text(
                      entry.url,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(fontSize: 11, color: Colors.grey),
                    ),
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

/// Opens [url] in a full-screen in-app browser route. Unlike the bottom-tab
/// hand-off this always lands on the requested site, from any screen.
Future<void> openBrowserPage(BuildContext context, String url) {
  return Navigator.of(context).push<void>(browserPageRoute(url));
}

/// The browser route used by [openBrowserPage] and by sheets that want to
/// replace themselves instead of stacking another route.
Route<void> browserPageRoute(String url) =>
    MaterialPageRoute<void>(builder: (_) => BrowserScreen(initialUrl: url));
