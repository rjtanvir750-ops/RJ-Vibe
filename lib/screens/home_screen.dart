import 'dart:io';

import 'package:flutter/material.dart';
import '../data/seed_data.dart';
import '../models/app_models.dart';
import '../state/app_state.dart';
import '../services/youtube_service.dart';
import '../utils/formatters.dart';
import '../widgets/download_sheet.dart';
import '../widgets/hero_video.dart';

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
  static const List<String> _freshTopics = [
    'trending music video',
    'bangla natok',
    'viral video',
    'sports highlights',
    'movie trailer',
    'funny moments',
    'travel documentary',
    'tech review',
  ];
  bool _didInitHome = false;
  List<YoutubeSearchResult> _freshVideos = const [];
  bool _freshLoading = false;
  int _topicIndex = 0;
  int _feedOffset = 0;
  int _heroIndex = 0;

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
    _feedOffset = nowMs % 1000;
    _topicIndex = nowMs % _freshTopics.length;
    final state = AppStateScope.of(context);
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) _loadFreshVideos(state);
    });
  }

  Future<void> _loadFreshVideos(AppState state) async {
    // Widget tests run with fake async timers; skip the network fetch
    // there so no timers are left pending after the test.
    if (Platform.environment.containsKey('FLUTTER_TEST')) return;
    final topic = _freshTopics[_topicIndex % _freshTopics.length];
    if (mounted) setState(() => _freshLoading = true);
    try {
      final results = await state
          .searchYoutubeVideos(topic)
          .timeout(const Duration(seconds: 10));
      if (!mounted) return;
      setState(() {
        _freshVideos = results.take(12).toList();
        _freshLoading = false;
      });
    } catch (_) {
      if (!mounted) return;
      setState(() => _freshLoading = false);
    }
  }

  /// Pull-to-refresh / refresh button: next topic, reshuffled feed,
  /// next hero clip — so Home looks new every time.
  Future<void> _refreshHome(AppState state) async {
    _topicIndex++;
    _feedOffset += 7;
    _heroIndex = (_heroIndex + 1) % heroPreviewUrls.length;
    setState(() {});
    await _loadFreshVideos(state);
  }

  List<MediaItem> _filteredItems() {
    final selectedCatId = feedCategories[_selectedCategory].id;
    final q = _searchQuery.trim().toLowerCase();

    var items = homeFeedItems;
    if (_feedOffset > 0 && items.length > 1) {
      final off = _feedOffset % items.length;
      items = [...items.sublist(off), ...items.sublist(0, off)];
    }
    return items.where((item) {
      final matchesCat = selectedCatId == 'for_you' || item.category == selectedCatId;
      final matchesQuery = q.isEmpty ||
          item.title.toLowerCase().contains(q) ||
          item.channel.toLowerCase().contains(q) ||
          item.category.toLowerCase().contains(q);
      return matchesCat && matchesQuery;
    }).toList();
  }

  void _openPlayer(BuildContext context, MediaItem item) {
    Navigator.pushNamed(
      context,
      '/player',
      arguments: PlayerRouteArgs(
        title: item.title,
        url: item.playableUrl,
        thumbnailAsset: item.thumbnailAsset,
        durationSec: item.durationSec,
      ),
    );
  }

  void _openHero(BuildContext context) {
    Navigator.pushNamed(
      context,
      '/player',
      arguments: const PlayerRouteArgs(
        title: heroPreviewTitle,
        url: heroPreviewUrl,
        durationSec: 15,
      ),
    );
  }

  void _handleSearchOrUrlSubmit(BuildContext context, AppState state, String raw) {
    final val = raw.trim();
    if (val.isEmpty) return;

    // No Google/web search on Home: a pasted YouTube or direct-media link
    // plays right here in the app player.
    if (extractYouTubeId(val) != null || isDirectMediaUrl(val)) {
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

  Widget _buildFreshCard(BuildContext context, AppState state, YoutubeSearchResult r) {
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
      child: Container(
        width: 262,
        margin: const EdgeInsets.symmetric(horizontal: 6),
        decoration: BoxDecoration(
          color: const Color(0xFF1F1F24),
          borderRadius: BorderRadius.circular(14),
          border: Border.all(color: Colors.white10),
        ),
        child: Column(
          children: [
            Expanded(
              child: Stack(
                fit: StackFit.expand,
                children: [
                  ClipRRect(
                    borderRadius: const BorderRadius.vertical(top: Radius.circular(14)),
                    child: Image.network(
                      r.thumbnailUrl,
                      fit: BoxFit.cover,
                      errorBuilder: (c, e, st) => Image.asset(thumbCinema, fit: BoxFit.cover),
                    ),
                  ),
                  const Center(
                    child: CircleAvatar(
                      radius: 20,
                      backgroundColor: Color(0xCCEF4444),
                      child: Icon(Icons.play_arrow_rounded, color: Colors.white),
                    ),
                  ),
                  if (r.durationSec > 0)
                    Positioned(
                      bottom: 6,
                      right: 6,
                      child: Container(
                        padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                        decoration: BoxDecoration(
                          color: Colors.black87,
                          borderRadius: BorderRadius.circular(6),
                        ),
                        child: Text(
                          formatDuration(r.durationSec),
                          style: const TextStyle(fontSize: 10, fontWeight: FontWeight.w600),
                        ),
                      ),
                    ),
                ],
              ),
            ),
            Padding(
              padding: const EdgeInsets.all(8),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    r.title,
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(fontWeight: FontWeight.w600, fontSize: 12),
                  ),
                  Row(
                    children: [
                      Expanded(
                        child: Text(
                          r.author,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(fontSize: 10, color: Colors.grey),
                        ),
                      ),
                      IconButton(
                        tooltip: state.tr('Download', 'ডাউনলোড'),
                        icon: const Icon(Icons.download_for_offline, color: Color(0xFFEF4444), size: 20),
                        padding: EdgeInsets.zero,
                        constraints: const BoxConstraints(minWidth: 34, minHeight: 34),
                        onPressed: () => showDownloadOptionsSheet(
                          context,
                          title: r.title,
                          url: r.url,
                          thumbnailAsset: thumbCinema,
                          durationSec: r.durationSec,
                        ),
                      ),
                    ],
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildYtResultCard(BuildContext context, AppState state, YoutubeSearchResult r) {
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
      child: Container(
        margin: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
        decoration: BoxDecoration(
          color: const Color(0xFF1F1F24),
          borderRadius: BorderRadius.circular(16),
          border: Border.all(color: Colors.white10),
        ),
        child: Column(
          children: [
            Stack(
              children: [
                ClipRRect(
                  borderRadius: const BorderRadius.vertical(top: Radius.circular(16)),
                  child: AspectRatio(
                    aspectRatio: 16 / 9,
                    child: Image.network(
                      r.thumbnailUrl,
                      fit: BoxFit.cover,
                      width: double.infinity,
                      errorBuilder: (c, e, st) => Image.asset(
                        thumbCinema,
                        fit: BoxFit.cover,
                        width: double.infinity,
                      ),
                    ),
                  ),
                ),
                const Positioned.fill(
                  child: Center(
                    child: CircleAvatar(
                      backgroundColor: Color(0xD9EF4444),
                      child: Icon(Icons.play_arrow_rounded, color: Colors.white),
                    ),
                  ),
                ),
                if (r.durationSec > 0)
                  Positioned(
                    bottom: 10,
                    right: 10,
                    child: Container(
                      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                      decoration: BoxDecoration(
                        color: Colors.black87,
                        borderRadius: BorderRadius.circular(6),
                      ),
                      child: Text(
                        formatDuration(r.durationSec),
                        style: const TextStyle(fontSize: 11, fontWeight: FontWeight.w600),
                      ),
                    ),
                  ),
              ],
            ),
            ListTile(
              leading: CircleAvatar(
                backgroundColor: const Color(0xFFEF4444),
                child: Text(
                  r.author.isNotEmpty ? r.author[0].toUpperCase() : 'R',
                  style: const TextStyle(color: Colors.white, fontWeight: FontWeight.bold),
                ),
              ),
              title: Text(
                r.title,
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 14),
              ),
              subtitle: Text(
                r.viewsText.isEmpty ? r.author : '${r.author} • ${r.viewsText}',
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(color: Colors.grey, fontSize: 12),
              ),
              trailing: IconButton(
                tooltip: state.tr('Download', 'ডাউনলোড'),
                icon: const Icon(Icons.download_for_offline, color: Color(0xFFEF4444)),
                onPressed: () => showDownloadOptionsSheet(
                  context,
                  title: r.title,
                  url: r.url,
                  thumbnailAsset: thumbCinema,
                  durationSec: r.durationSec,
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final state = AppStateScope.of(context);
    final filtered = _filteredItems();
    final directClips = homeFeedItems.where((e) => e.directStreamUrl != null).toList();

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
              child: const Icon(Icons.play_arrow_rounded, color: Colors.white, size: 18),
            ),
            const SizedBox(width: 8),
            const Text('RJ Vibe', style: TextStyle(fontWeight: FontWeight.bold, fontSize: 20)),
          ],
        ),
        actions: [
          IconButton(
            tooltip: state.tr('Refresh — new videos', 'রিফ্রেশ — নতুন ভিডিও'),
            icon: const Icon(Icons.refresh),
            onPressed: () => _refreshHome(state),
          ),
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
            tooltip: state.tr('Switch Language', 'ভাষা পরিবর্তন'),
            icon: Text(
              state.language == 'bn' ? 'বাং' : 'EN',
              style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 12, color: Color(0xFFEF4444)),
            ),
            onPressed: () => state.setLanguage(state.language == 'bn' ? 'en' : 'bn'),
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
                    decoration: const BoxDecoration(color: Color(0xFFEF4444), shape: BoxShape.circle),
                    child: Text(
                      '${state.activeDownloadCount}',
                      style: const TextStyle(fontSize: 9, fontWeight: FontWeight.bold),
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
          if (!_searching && _ytResults.isEmpty)
            HeroVideo(
              key: ValueKey(_heroIndex),
              url: heroPreviewUrls[_heroIndex],
              onOpen: () => _openHero(context),
            ),
          if (_showSearch)
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 4, 16, 10),
              child: TextField(
                controller: _searchController,
                autofocus: true,
                onChanged: (v) => setState(() => _searchQuery = v),
                onSubmitted: (v) => _handleSearchOrUrlSubmit(context, state, v),
                decoration: InputDecoration(
                  hintText: state.tr('Search any video... or paste a link', 'যেকোনো ভিডিও খুঁজুন... বা লিংক পেস্ট করুন'),
                  prefixIcon: const Icon(Icons.search, color: Color(0xFFEF4444)),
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

          if (!_searching &&
              _ytResults.isEmpty &&
              (_freshLoading || _freshVideos.isNotEmpty)) ...[
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 14, 16, 8),
              child: Row(
                children: [
                  Expanded(
                    child: Text(
                      state.tr('Fresh videos for you', 'আপনার জন্য নতুন ভিডিও'),
                      style: const TextStyle(fontSize: 16, fontWeight: FontWeight.bold),
                    ),
                  ),
                  TextButton.icon(
                    onPressed: () => _refreshHome(state),
                    icon: const Icon(Icons.refresh, size: 16),
                    label: Text(state.tr('Refresh', 'রিফ্রেশ')),
                    style: TextButton.styleFrom(foregroundColor: const Color(0xFFEF4444)),
                  ),
                ],
              ),
            ),
            if (_freshLoading && _freshVideos.isEmpty)
              const Padding(
                padding: EdgeInsets.all(24),
                child: Center(
                  child: CircularProgressIndicator(color: Color(0xFFEF4444)),
                ),
              )
            else
              SizedBox(
                height: 198,
                child: ListView.builder(
                  scrollDirection: Axis.horizontal,
                  padding: const EdgeInsets.symmetric(horizontal: 12),
                  itemCount: _freshVideos.length,
                  itemBuilder: (c, i) => _buildFreshCard(context, state, _freshVideos[i]),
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
                      style: const TextStyle(fontSize: 16, fontWeight: FontWeight.bold),
                    ),
                  ),
                  if (!_searching)
                    Text(
                      '${_ytResults.length} ${state.tr('videos', 'টি ভিডিও')}',
                      style: const TextStyle(fontSize: 12, color: Colors.grey),
                    ),
                ],
              ),
            ),
            if (_searching)
              const Padding(
                padding: EdgeInsets.all(28),
                child: Center(child: CircularProgressIndicator(color: Color(0xFFEF4444))),
              )
            else if (_ytError != null && _ytResults.isEmpty)
              Padding(
                padding: const EdgeInsets.all(24),
                child: Center(
                  child: Text(_ytError!, style: const TextStyle(color: Colors.grey), textAlign: TextAlign.center),
                ),
              )
            else
              ..._ytResults.map((r) => _buildYtResultCard(context, state, r)),
          ],

          // 12 Media Categories
          SizedBox(
            height: 48,
            child: ListView.builder(
              scrollDirection: Axis.horizontal,
              padding: const EdgeInsets.symmetric(horizontal: 12),
              itemCount: feedCategories.length,
              itemBuilder: (context, index) {
                final cat = feedCategories[index];
                final isSelected = _selectedCategory == index;
                return GestureDetector(
                  onTap: () => setState(() => _selectedCategory = index),
                  child: Container(
                    margin: const EdgeInsets.symmetric(horizontal: 4, vertical: 6),
                    padding: const EdgeInsets.symmetric(horizontal: 14),
                    decoration: BoxDecoration(
                      color: isSelected ? Colors.white : const Color(0xFF1F1F24),
                      borderRadius: BorderRadius.circular(20),
                    ),
                    child: Row(
                      children: [
                        Icon(cat.icon, size: 16, color: isSelected ? Colors.black : cat.color),
                        const SizedBox(width: 6),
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
                  label: state.tr('50 AI Models', '৫০টি AI মডেল'),
                  onTap: () => Navigator.pushNamed(context, '/ai-models'),
                ),
                const SizedBox(width: 8),
                _quickTile(
                  context,
                  icon: Icons.public,
                  color: const Color(0xFFEF4444),
                  label: state.tr('100+ Portals', '১০০+ সাইট'),
                  onTap: () => Navigator.pushNamed(context, '/site-directory'),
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

          // Instant Direct-Play Cinema Row
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 16, 16, 8),
            child: Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Text(
                  state.tr('Instant Stream & Download', 'তাৎক্ষণিক স্ট্রিম ও ডাউনলোড'),
                  style: const TextStyle(fontSize: 17, fontWeight: FontWeight.bold),
                ),
                GestureDetector(
                  onTap: () => Navigator.pushNamed(context, '/site-directory'),
                  child: Text(
                    state.tr('Explore Sites >', 'সব সাইট >'),
                    style: const TextStyle(color: Color(0xFFEF4444), fontSize: 13, fontWeight: FontWeight.w600),
                  ),
                ),
              ],
            ),
          ),
          SizedBox(
            height: 192,
            child: ListView.builder(
              scrollDirection: Axis.horizontal,
              padding: const EdgeInsets.symmetric(horizontal: 12),
              itemCount: directClips.length,
              itemBuilder: (context, i) {
                final item = directClips[i];
                return GestureDetector(
                  onTap: () => _openPlayer(context, item),
                  child: Container(
                    width: 158,
                    margin: const EdgeInsets.symmetric(horizontal: 6),
                    decoration: BoxDecoration(
                      color: const Color(0xFF1F1F24),
                      borderRadius: BorderRadius.circular(14),
                      border: Border.all(color: Colors.white10),
                    ),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Expanded(
                          child: Stack(
                            fit: StackFit.expand,
                            children: [
                              ClipRRect(
                                borderRadius: const BorderRadius.vertical(top: Radius.circular(14)),
                                child: Image.asset(item.thumbnailAsset, fit: BoxFit.cover),
                              ),
                              const Center(
                                child: CircleAvatar(
                                  radius: 18,
                                  backgroundColor: Color(0xCCEF4444),
                                  child: Icon(Icons.play_arrow_rounded, color: Colors.white),
                                ),
                              ),
                              Positioned(
                                bottom: 6,
                                right: 6,
                                child: Container(
                                  padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                                  decoration: BoxDecoration(
                                    color: Colors.black87,
                                    borderRadius: BorderRadius.circular(6),
                                  ),
                                  child: Text(
                                    formatDuration(item.durationSec),
                                    style: const TextStyle(fontSize: 10, fontWeight: FontWeight.bold),
                                  ),
                                ),
                              ),
                            ],
                          ),
                        ),
                        Padding(
                          padding: const EdgeInsets.all(8.0),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                item.title,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 12),
                              ),
                              const SizedBox(height: 2),
                              Text(
                                '${item.channel} • ${item.quality}',
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: const TextStyle(fontSize: 10, color: Colors.grey),
                              ),
                            ],
                          ),
                        ),
                      ],
                    ),
                  ),
                );
              },
            ),
          ),

          // Main Filtered Feed
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 20, 16, 10),
            child: Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Text(
                  feedCategories[_selectedCategory].name,
                  style: const TextStyle(fontSize: 18, fontWeight: FontWeight.bold),
                ),
                Text(
                  '${filtered.length} ${state.tr('items', 'টি আইটেম')}',
                  style: const TextStyle(fontSize: 12, color: Colors.grey),
                ),
              ],
            ),
          ),
          if (filtered.isEmpty)
            Padding(
              padding: const EdgeInsets.all(24),
              child: Center(
                child: Text(
                  state.tr('No matching items found.', 'কোনো মিল পাওয়া যায়নি।'),
                  style: const TextStyle(color: Colors.grey),
                ),
              ),
            )
          else
            ...filtered.map((item) {
              final saved = state.isSavedWatchLater(item.url);
              return GestureDetector(
                onTap: () => _openPlayer(context, item),
                child: Container(
                  margin: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
                  decoration: BoxDecoration(
                    color: const Color(0xFF1F1F24),
                    borderRadius: BorderRadius.circular(16),
                    border: Border.all(color: Colors.white10),
                  ),
                  child: Column(
                    children: [
                      Stack(
                        children: [
                          ClipRRect(
                            borderRadius: const BorderRadius.vertical(top: Radius.circular(16)),
                            child: AspectRatio(
                              aspectRatio: 16 / 9,
                              child: Image.asset(item.thumbnailAsset, fit: BoxFit.cover, width: double.infinity),
                            ),
                          ),
                          Positioned.fill(
                            child: Container(
                              decoration: const BoxDecoration(
                                gradient: LinearGradient(
                                  begin: Alignment.topCenter,
                                  end: Alignment.bottomCenter,
                                  colors: [Colors.transparent, Color(0x99000000)],
                                ),
                              ),
                              child: const Center(
                                child: CircleAvatar(
                                  radius: 26,
                                  backgroundColor: Color(0xD9EF4444),
                                  child: Icon(Icons.play_arrow_rounded, size: 34, color: Colors.white),
                                ),
                              ),
                            ),
                          ),
                          Positioned(
                            top: 10,
                            left: 10,
                            child: Container(
                              padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                              decoration: BoxDecoration(
                                color: item.isLive ? const Color(0xFFEF4444) : Colors.black87,
                                borderRadius: BorderRadius.circular(8),
                              ),
                              child: Text(
                                item.isLive ? 'LIVE' : item.quality,
                                style: const TextStyle(fontSize: 11, fontWeight: FontWeight.bold),
                              ),
                            ),
                          ),
                          Positioned(
                            bottom: 10,
                            right: 10,
                            child: Container(
                              padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                              decoration: BoxDecoration(
                                color: Colors.black87,
                                borderRadius: BorderRadius.circular(6),
                              ),
                              child: Text(
                                formatDuration(item.durationSec),
                                style: const TextStyle(fontSize: 11, fontWeight: FontWeight.w600),
                              ),
                            ),
                          ),
                        ],
                      ),
                      ListTile(
                        leading: CircleAvatar(
                          backgroundColor: const Color(0xFFEF4444),
                          child: Text(
                            item.channel.isNotEmpty ? item.channel[0].toUpperCase() : 'R',
                            style: const TextStyle(color: Colors.white, fontWeight: FontWeight.bold),
                          ),
                        ),
                        title: Text(
                          item.title,
                          maxLines: 2,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 14),
                        ),
                        subtitle: Text(
                          '${item.channel} • ${item.views} • ${item.publishedAt}',
                          style: const TextStyle(color: Colors.grey, fontSize: 12),
                        ),
                        trailing: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            IconButton(
                              tooltip: state.tr('Save for later', 'পরে দেখার জন্য সেভ করুন'),
                              icon: Icon(
                                saved ? Icons.bookmark : Icons.bookmark_border,
                                color: saved ? const Color(0xFFEF4444) : Colors.white70,
                              ),
                              onPressed: () {
                                state.toggleWatchLater(
                                  title: item.title,
                                  url: item.url,
                                  thumbnailAsset: item.thumbnailAsset,
                                  durationSec: item.durationSec,
                                );
                                showAppSnackBar(
                                  context,
                                  saved
                                      ? state.tr('Removed from Watch Later', 'Watch Later থেকে সরানো হয়েছে')
                                      : state.tr('Saved to Watch Later', 'Watch Later-এ সেভ হয়েছে'),
                                );
                              },
                            ),
                            IconButton(
                              tooltip: state.tr('Download', 'ডাউনলোড'),
                              icon: const Icon(Icons.download_for_offline, color: Color(0xFFEF4444)),
                              onPressed: () => showDownloadOptionsSheet(
                                context,
                                title: item.title,
                                url: item.playableUrl,
                                thumbnailAsset: item.thumbnailAsset,
                                durationSec: item.durationSec,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
                ),
              );
            }),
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
                  style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w600),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
