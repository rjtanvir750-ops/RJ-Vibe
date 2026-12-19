import 'dart:io';

import 'package:flutter/material.dart';

import '../data/seed_data.dart';
import '../models/app_models.dart';
import '../state/app_state.dart';
import '../services/youtube_service.dart';
import '../utils/formatters.dart';
import '../widgets/download_sheet.dart';

class HomeScreen extends StatefulWidget {
  const HomeScreen({super.key});

  @override
  State<HomeScreen> createState() => _HomeScreenState();
}

class _HomeScreenState extends State<HomeScreen> {
  int _selectedCategory = 0;
  bool _showSearch = false;
  final TextEditingController _searchController = TextEditingController();
  String _searchQuery = '';
  bool _searching = false;
  List<YoutubeSearchResult> _ytResults = const [];
  String? _ytError;
  String _submittedQuery = '';
  int _searchToken = 0;

  // Fresh videos rail: new YouTube results on every app entry / refresh.
  static const Map<String, List<String>> _categoryTopics = {
    'for_you': ['trending today', 'viral video', 'best of today'],
    'subscriptions': ['new upload today', 'latest video', 'creator upload'],
    'shorts': ['shorts viral', 'funny shorts', 'short video'],
    'music': ['trending music', 'new song 2026', 'hit music video'],
    'podcasts': ['podcast', 'podcast interview', 'new podcast episode'],
    'trending': ['trending now', 'trending 2026', 'viral trending'],
    'global_charts': ['top charts music', 'Billboard top songs', 'global hit'],
    'jiosaavn_desi': ['desi songs', 'hindi songs new', 'bangla song new'],
    'gaming': ['gaming highlights', 'new game trailer', 'esports highlights'],
    'movies': ['movie trailer', 'bangla natok', 'movie scenes'],
    'news': ['latest news', 'breaking news today', 'bd news today'],
    'live': ['live stream', 'live now', 'live cricket'],
  };
  bool _didInitHome = false;
  List<YoutubeSearchResult> _freshVideos = const [];
  bool _freshLoading = true;
  int _topicIndex = 0;

  @override
  void dispose() {
    _searchController.dispose();
    super.dispose();
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_didInitHome) return;
    _didInitHome = true;
    final nowMs = DateTime.now().millisecondsSinceEpoch;
    _topicIndex = nowMs % 3;
    final state = AppStateScope.of(context);
    // Show the last feed immediately; the fresh request runs behind it.
    if (state.cachedFeed.isNotEmpty) {
      _freshVideos = state.cachedFeed;
      _freshLoading = false;
    }
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) _loadFreshVideos(state, firstLoad: true);
    });
  }

  Future<void> _loadFreshVideos(
    AppState state, {
    bool firstLoad = false,
  }) async {
    // Widget tests run with fake async timers; skip the network fetch
    // there so no timers are left pending after the test.
    if (Platform.environment.containsKey('FLUTTER_TEST')) return;
    final catId = feedCategories[_selectedCategory].id;
    final topics = _categoryTopics[catId] ?? _categoryTopics['for_you']!;
    final topic = topics[_topicIndex % topics.length];
    if (mounted) setState(() => _freshLoading = true);
    try {
      // Data saver: fewer items per request so the feed appears fast even
      // on a slow connection.
      // First load reuses the request already started by the splash screen;
      // later loads (refresh / category change) query the new topic.
      final results = firstLoad
          ? await state.homeFeed()
          : await state
                .searchYoutubeVideos(topic, limit: state.dataSaver ? 12 : 20)
                .timeout(const Duration(seconds: 15));
      if (!mounted) return;
      final fresh = results.take(state.dataSaver ? 12 : 20).toList();
      setState(() {
        // A failed/empty search must never wipe the videos already on
        // screen; keep them until a real result arrives.
        if (fresh.isNotEmpty) _freshVideos = fresh;
        _freshLoading = false;
      });
      if (fresh.isNotEmpty) state.cacheFeed(fresh);
    } catch (_) {
      if (!mounted) return;
      setState(() => _freshLoading = false);
    }
  }

  /// Pull-to-refresh / refresh button: next topic + reshuffled feed,
  /// so Home looks new every time.
  Future<void> _refreshHome(AppState state) async {
    _topicIndex++;
    setState(() {});
    await _loadFreshVideos(state);
  }

  void _handleSearchOrUrlSubmit(
    BuildContext context,
    AppState state,
    String raw,
  ) {
    final val = raw.trim();
    if (val.isEmpty) return;

    // No Google/web search on Home: a pasted YouTube or direct-media link
    // plays right here in the app player.
    if (extractYouTubeId(val) != null ||
        isDirectMediaUrl(val) ||
        val.toLowerCase().split('?').first.endsWith('.mpd')) {
      Navigator.pushNamed(
        context,
        '/player',
        arguments: PlayerRouteArgs(
          title: extractYouTubeId(val) != null
              ? state.tr('YouTube Video', 'ইউটিউব ভিডিও')
              : state.tr('Direct Stream', 'সরাসরি স্ট্রিম'),
          url: val,
        ),
      );
      return;
    }

    // A pasted website link opens inside the app player (web mode),
    // still without leaving Home for a search engine.
    final looksLikeDomain =
        !val.contains(' ') && val.contains('.') && !val.endsWith('.');
    if (val.startsWith('http://') ||
        val.startsWith('https://') ||
        looksLikeDomain) {
      final url = val.startsWith('http://') || val.startsWith('https://')
          ? val
          : 'https://$val';
      Navigator.pushNamed(
        context,
        '/player',
        arguments: PlayerRouteArgs(
          title: Uri.tryParse(url)?.host ?? url,
          url: url,
        ),
      );
      return;
    }

    // Plain words: search videos and show the results on this Home page,
    // where every result can be played and downloaded.
    _runYoutubeSearch(state, val);
  }

  void _clearSearch() {
    _searchToken++;
    _searchController.clear();
    setState(() {
      _searchQuery = '';
      _submittedQuery = '';
      _searching = false;
      _ytError = null;
      _ytResults = const [];
    });
  }

  Future<void> _runYoutubeSearch(AppState state, String query) async {
    state.recordSearch(query);
    final token = ++_searchToken;
    setState(() {
      _searching = true;
      _ytError = null;
      _submittedQuery = query;
      _ytResults = const [];
    });
    try {
      final results = await state.searchYoutubeVideos(query);
      if (!mounted || token != _searchToken) return;
      setState(() {
        _ytResults = results;
        _searching = false;
        if (results.isEmpty) {
          _ytError = state.tr(
            'No videos found. Try different words.',
            'কোনো ভিডিও পাওয়া যায়নি। অন্য শব্দ দিয়ে চেষ্টা করুন।',
          );
        }
      });
    } catch (_) {
      if (!mounted || token != _searchToken) return;
      setState(() {
        _searching = false;
        _ytError = state.tr(
          'Search failed. Check your internet and try again.',
          'সার্চ করা যায়নি। ইন্টারনেট দেখে আবার চেষ্টা করুন।',
        );
      });
    }
  }

  /// Lighter thumbnail variant (mqdefault ~320px) instead of 720p/1080p
  /// artwork — big saving on mobile data with no visible difference in a
  /// list.
  String _thumbUrl(String url, bool dataSaver) {
    if (!dataSaver) return url;
    return url
        .replaceAll('/maxresdefault.jpg', '/mqdefault.jpg')
        .replaceAll('/sddefault.jpg', '/mqdefault.jpg')
        .replaceAll('/hqdefault.jpg', '/mqdefault.jpg')
        .replaceAll('/hq720.jpg', '/mqdefault.jpg');
  }

  /// Professional YouTube-style card: edge-to-edge real thumbnail,
  /// duration badge, channel row below. No fake badges or play button.
  Widget _buildYtResultCard(
    BuildContext context,
    AppState state,
    YoutubeSearchResult r,
  ) {
    final meta = [
      r.author,
      if (r.viewsText.isNotEmpty) r.viewsText,
    ].join(' • ');
    return GestureDetector(
      onTap: () => Navigator.pushNamed(
        context,
        '/player',
        arguments: PlayerRouteArgs(
          title: r.title,
          url: r.url,
          thumbnailAsset: thumbCinema,
          durationSec: r.durationSec,
        ),
      ),
      child: Padding(
        padding: const EdgeInsets.only(top: 4, bottom: 14),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            AspectRatio(
              aspectRatio: 16 / 9,
              child: Stack(
                fit: StackFit.expand,
                children: [
                  Image.network(
                    _thumbUrl(r.thumbnailUrl, state.dataSaver),
                    fit: BoxFit.cover,
                    cacheWidth: state.dataSaver ? 480 : 720,
                    filterQuality: FilterQuality.low,
                    errorBuilder: (c, e, st) =>
                        Image.asset(thumbCinema, fit: BoxFit.cover),
                  ),
                  if (r.durationSec > 0)
                    Positioned(
                      right: 8,
                      bottom: 8,
                      child: Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 6,
                          vertical: 2,
                        ),
                        decoration: BoxDecoration(
                          color: Colors.black.withValues(alpha: 0.8),
                          borderRadius: BorderRadius.circular(6),
                        ),
                        child: Text(
                          formatDuration(r.durationSec),
                          style: const TextStyle(
                            fontSize: 11,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                      ),
                    ),
                ],
              ),
            ),
            const SizedBox(height: 10),
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 12),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  CircleAvatar(
                    radius: 18,
                    backgroundColor: const Color(0xFF27272E),
                    child: Text(
                      r.author.isNotEmpty ? r.author[0].toUpperCase() : 'R',
                      style: const TextStyle(
                        color: Colors.white70,
                        fontSize: 13,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          r.title,
                          maxLines: 2,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(
                            fontSize: 15,
                            fontWeight: FontWeight.w600,
                            height: 1.25,
                          ),
                        ),
                        const SizedBox(height: 3),
                        Text(
                          meta,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(
                            color: Colors.grey,
                            fontSize: 12,
                          ),
                        ),
                      ],
                    ),
                  ),
                  IconButton(
                    tooltip: state.tr('Download', 'ডাউনলোড'),
                    icon: const Icon(
                      Icons.download_outlined,
                      color: Colors.white70,
                      size: 20,
                    ),
                    constraints: const BoxConstraints(
                      minWidth: 36,
                      minHeight: 36,
                    ),
                    onPressed: () => showDownloadOptionsSheet(
                      context,
                      title: r.title,
                      url: r.url,
                      thumbnailAsset: thumbCinema,
                      thumbnailUrl: r.thumbnailUrl,
                      durationSec: r.durationSec,
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildSkeletonCard() {
    Widget bar(double w, double h) => Container(
      width: w,
      height: h,
      decoration: BoxDecoration(
        color: const Color(0xFF1F1F24),
        borderRadius: BorderRadius.circular(6),
      ),
    );
    return Padding(
      padding: const EdgeInsets.only(top: 4, bottom: 14),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          AspectRatio(
            aspectRatio: 16 / 9,
            child: Container(color: const Color(0xFF1F1F24)),
          ),
          const SizedBox(height: 10),
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const CircleAvatar(
                radius: 18,
                backgroundColor: Color(0xFF1F1F24),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    bar(240, 14),
                    const SizedBox(height: 6),
                    bar(160, 12),
                  ],
                ),
              ),
            ],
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
        elevation: 0,
        title: Row(
          children: [
            Container(
              padding: const EdgeInsets.all(6),
              decoration: BoxDecoration(
                color: const Color(0xFFEF4444),
                borderRadius: BorderRadius.circular(8),
              ),
              child: const Icon(
                Icons.play_arrow_rounded,
                color: Colors.white,
                size: 18,
              ),
            ),
            const SizedBox(width: 8),
            const Text(
              'RJFlix',
              style: TextStyle(fontWeight: FontWeight.bold, fontSize: 20),
            ),
          ],
        ),
        actions: [
          IconButton(
            tooltip: state.tr('Search or Paste URL', 'খুঁজুন বা লিংক দিন'),
            icon: Icon(_showSearch ? Icons.close : Icons.search),
            onPressed: () {
              setState(() {
                _showSearch = !_showSearch;
                if (!_showSearch) {
                  _clearSearch();
                }
              });
            },
          ),
          IconButton(
            tooltip: state.tr('Refresh — new videos', 'রিফ্রেশ — নতুন ভিডিও'),
            icon: const Icon(Icons.refresh_rounded),
            onPressed: () => _refreshHome(state),
          ),
          IconButton(
            tooltip: state.tr('Tools & Playlists', 'টুলস ও প্লেলিস্ট'),
            icon: const Icon(Icons.grid_view_rounded),
            onPressed: () => Navigator.pushNamed(context, '/tools'),
          ),
          Stack(
            alignment: Alignment.center,
            children: [
              IconButton(
                tooltip: state.tr('Downloads', 'ডাউনলোড'),
                icon: const Icon(Icons.download_outlined),
                onPressed: () => state.setTab(1),
              ),
              if (state.activeDownloadCount > 0)
                Positioned(
                  top: 8,
                  right: 8,
                  child: Container(
                    padding: const EdgeInsets.all(4),
                    decoration: const BoxDecoration(
                      color: Color(0xFFEF4444),
                      shape: BoxShape.circle,
                    ),
                    child: Text(
                      '${state.activeDownloadCount}',
                      style: const TextStyle(
                        fontSize: 9,
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                  ),
                ),
            ],
          ),
          IconButton(
            tooltip: state.tr('Profile & Accounts', 'প্রোফাইল'),
            icon: const Icon(Icons.person_outline),
            onPressed: () => Navigator.pushNamed(context, '/profile'),
          ),
        ],
      ),
      body: RefreshIndicator(
        color: const Color(0xFFEF4444),
        onRefresh: () => _refreshHome(state),
        child: ListView(
          padding: const EdgeInsets.only(bottom: 110),
          children: [
            if (_showSearch)
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 4, 16, 10),
                child: TextField(
                  controller: _searchController,
                  autofocus: true,
                  onChanged: (v) => setState(() => _searchQuery = v),
                  onSubmitted: (v) =>
                      _handleSearchOrUrlSubmit(context, state, v),
                  decoration: InputDecoration(
                    hintText: state.tr(
                      'Search any video... or paste a link',
                      'যেকোনো ভিডিও খুঁজুন... বা লিংক পেস্ট করুন',
                    ),
                    prefixIcon: const Icon(
                      Icons.search,
                      color: Color(0xFFEF4444),
                    ),
                    suffixIcon: _searchQuery.isNotEmpty
                        ? IconButton(
                            icon: const Icon(Icons.clear, size: 18),
                            onPressed: _clearSearch,
                          )
                        : null,
                    filled: true,
                    fillColor: const Color(0xFF1F1F24),
                    border: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(14),
                      borderSide: BorderSide.none,
                    ),
                  ),
                ),
              ),

            if (_showSearch && state.searchHistory.isNotEmpty) ...[
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 0, 16, 10),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        Text(
                          state.tr('Recent searches', 'সাম্প্রতিক খোঁজ'),
                          style: const TextStyle(
                            fontSize: 12,
                            color: Colors.grey,
                          ),
                        ),
                        GestureDetector(
                          onTap: state.clearSearchHistory,
                          child: Text(
                            state.tr('Clear', 'মুছুন'),
                            style: const TextStyle(
                              fontSize: 12,
                              color: Color(0xFFEF4444),
                            ),
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 6),
                    Wrap(
                      spacing: 6,
                      runSpacing: 6,
                      children: [
                        for (final h in state.searchHistory.take(10))
                          GestureDetector(
                            onTap: () {
                              _searchController.text = h;
                              setState(() => _searchQuery = h);
                              _runYoutubeSearch(state, h);
                            },
                            child: Container(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 10,
                                vertical: 6,
                              ),
                              decoration: BoxDecoration(
                                color: const Color(0xFF27272E),
                                borderRadius: BorderRadius.circular(16),
                              ),
                              child: Row(
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  const Icon(
                                    Icons.history,
                                    size: 13,
                                    color: Colors.grey,
                                  ),
                                  const SizedBox(width: 4),
                                  Text(h, style: const TextStyle(fontSize: 12)),
                                ],
                              ),
                            ),
                          ),
                      ],
                    ),
                  ],
                ),
              ),
            ],

            if (_searching || _ytResults.isNotEmpty || _ytError != null) ...[
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 6, 16, 2),
                child: Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    Flexible(
                      child: Text(
                        '${state.tr('Search results', 'সার্চের ফলাফল')}: $_submittedQuery',
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(
                          fontSize: 16,
                          fontWeight: FontWeight.bold,
                        ),
                      ),
                    ),
                    if (!_searching)
                      Text(
                        '${_ytResults.length} ${state.tr('videos', 'টি ভিডিও')}',
                        style: const TextStyle(
                          fontSize: 12,
                          color: Colors.grey,
                        ),
                      ),
                  ],
                ),
              ),
              if (_searching)
                const Padding(
                  padding: EdgeInsets.all(28),
                  child: Center(
                    child: CircularProgressIndicator(color: Color(0xFFEF4444)),
                  ),
                )
              else if (_ytError != null && _ytResults.isEmpty)
                Padding(
                  padding: const EdgeInsets.all(24),
                  child: Center(
                    child: Text(
                      _ytError!,
                      style: const TextStyle(color: Colors.grey),
                      textAlign: TextAlign.center,
                    ),
                  ),
                )
              else
                ..._ytResults.map((r) => _buildYtResultCard(context, state, r)),
            ],

            // Media categories (For you / Subscriptions / Shorts / Music ...)
            SizedBox(
              height: 54,
              child: ListView.builder(
                scrollDirection: Axis.horizontal,
                padding: const EdgeInsets.symmetric(horizontal: 12),
                itemCount: feedCategories.length,
                itemBuilder: (context, index) {
                  final cat = feedCategories[index];
                  final isSelected = _selectedCategory == index;
                  return GestureDetector(
                    onTap: () {
                      setState(() {
                        _selectedCategory = index;
                        _topicIndex = DateTime.now().millisecondsSinceEpoch % 3;
                        _freshVideos = const [];
                      });
                      _loadFreshVideos(state);
                    },
                    child: Container(
                      margin: const EdgeInsets.symmetric(
                        horizontal: 4,
                        vertical: 8,
                      ),
                      padding: const EdgeInsets.fromLTRB(6, 4, 14, 4),
                      decoration: BoxDecoration(
                        color: isSelected
                            ? Colors.white
                            : const Color(0xFF1F1F24),
                        borderRadius: BorderRadius.circular(24),
                        border: Border.all(
                          color: isSelected ? Colors.white : Colors.white10,
                        ),
                      ),
                      child: Row(
                        children: [
                          Container(
                            width: 24,
                            height: 24,
                            decoration: BoxDecoration(
                              shape: BoxShape.circle,
                              color: isSelected
                                  ? const Color(0xFFEF4444)
                                        .withValues(alpha: 0.12)
                                  : const Color(0xFF27272E),
                            ),
                            child: Icon(
                              cat.icon,
                              size: 14,
                              color: isSelected
                                  ? const Color(0xFFEF4444)
                                  : cat.color,
                            ),
                          ),
                          const SizedBox(width: 7),
                          Text(
                            cat.name,
                            style: TextStyle(
                              color: isSelected ? Colors.black : Colors.white,
                              fontWeight: FontWeight.w600,
                              fontSize: 13,
                            ),
                          ),
                        ],
                      ),
                    ),
                  );
                },
              ),
            ),

            // Quick Tools Row (AI Models, 100+ Sites, Private Vault)
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 10, 16, 4),
              child: Row(
                children: [
                  _quickTile(
                    context,
                    icon: Icons.auto_awesome,
                    color: Colors.amber,
                    label: state.tr('200 AI Tools', '২০০ AI টুলস'),
                    onTap: () => Navigator.pushNamed(context, '/ai-models'),
                  ),
                  const SizedBox(width: 8),
                  _quickTile(
                    context,
                    icon: Icons.public,
                    color: const Color(0xFFEF4444),
                    label: state.tr('100+ Portals', '১০০+ সাইট'),
                    onTap: () =>
                        Navigator.pushNamed(context, '/site-directory'),
                  ),
                  const SizedBox(width: 8),
                  _quickTile(
                    context,
                    icon: Icons.lock_outline,
                    color: Colors.greenAccent,
                    label: state.tr('Vault', 'ভল্ট'),
                    onTap: () => Navigator.pushNamed(context, '/vault'),
                  ),
                ],
              ),
            ),

            // Feed header (real videos for the selected category)
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 16, 16, 8),
              child: Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Expanded(
                    child: Text(
                      feedCategories[_selectedCategory].name,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                        fontSize: 18,
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                  ),
                  if (_freshLoading && _freshVideos.isNotEmpty)
                    const SizedBox(
                      width: 14,
                      height: 14,
                      child: CircularProgressIndicator(
                        strokeWidth: 2,
                        color: Color(0xFFEF4444),
                      ),
                    ),
                  if (!_freshLoading && _freshVideos.isNotEmpty)
                    Text(
                      '${_freshVideos.length} ${state.tr('videos', 'টি ভিডিও')}',
                      style: const TextStyle(fontSize: 12, color: Colors.grey),
                    ),
                ],
              ),
            ),
            if (_freshLoading && _freshVideos.isEmpty)
              ...List.generate(4, (_) => _buildSkeletonCard())
            else if (_freshVideos.isNotEmpty)
              ..._freshVideos.map((r) => _buildYtResultCard(context, state, r))
            else
              Padding(
                padding: const EdgeInsets.all(32),
                child: Column(
                  children: [
                    const Icon(
                      Icons.cloud_off_outlined,
                      size: 44,
                      color: Colors.grey,
                    ),
                    const SizedBox(height: 12),
                    Text(
                      state.tr(
                        'Could not load fresh videos. Check your internet and pull down to refresh.',
                        'নতুন ভিডিও লোড করা যায়নি। ইন্টারনেট দেখে নিচে টেনে রিফ্রেশ করুন।',
                      ),
                      textAlign: TextAlign.center,
                      style: const TextStyle(color: Colors.grey, fontSize: 13),
                    ),
                    const SizedBox(height: 14),
                    OutlinedButton.icon(
                      onPressed: () {
                        state.resetHomeFeed();
                        _loadFreshVideos(state, firstLoad: true);
                      },
                      icon: const Icon(Icons.refresh, size: 18),
                      label: Text(state.tr('Retry', 'আবার চেষ্টা করুন')),
                    ),
                  ],
                ),
              ),
          ],
        ),
      ),
    );
  }

  Widget _quickTile(
    BuildContext context, {
    required IconData icon,
    required Color color,
    required String label,
    required VoidCallback onTap,
  }) {
    return Expanded(
      child: GestureDetector(
        onTap: onTap,
        child: Container(
          padding: const EdgeInsets.symmetric(vertical: 10, horizontal: 8),
          decoration: BoxDecoration(
            color: const Color(0xFF1F1F24),
            borderRadius: BorderRadius.circular(12),
            border: Border.all(color: Colors.white10),
          ),
          child: Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Icon(icon, color: color, size: 17),
              const SizedBox(width: 6),
              Flexible(
                child: Text(
                  label,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                    fontSize: 12,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
