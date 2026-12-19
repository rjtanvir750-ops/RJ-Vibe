import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:dio/dio.dart';
import 'package:flutter/services.dart' show MethodChannel;
import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:flutter/material.dart';
import 'package:path_provider/path_provider.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:webview_flutter/webview_flutter.dart';

import '../data/seed_data.dart';
import '../models/app_models.dart';
import '../services/hls_downloader.dart';
import '../services/media_converter.dart';
import '../services/page_media_extractor.dart';
import '../services/youtube_service.dart';
import '../utils/formatters.dart';

enum DownloadStartOutcome { started, needsBrowserOrServer, alreadyActive }

class _DownloadCancelled implements Exception {
  const _DownloadCancelled();
}

class AppState extends ChangeNotifier {
  static const _kLanguage = 'rjv_language';
  static const _kProfileName = 'rjv_profile_name';
  static const _kProfileEmail = 'rjv_profile_email';
  static const _kPreferredQuality = 'rjv_pref_quality';
  static const _kPreferredFormat = 'rjv_pref_format';
  static const _kMobileData = 'rjv_mobile_data';
  static const _kBackendUrl = 'rjv_backend_url';
  static const _kBackgroundPlay = 'rjv_bg_play';
  static const _kPipMode = 'rjv_pip_mode';
  static const _kDoubleTapSkip = 'rjv_double_tap_skip';
  static const _kAutoResume = 'rjv_auto_resume';
  static const _kSkipInterval = 'rjv_skip_interval';
  static const _kNotifyProgress = 'rjv_notify_progress';
  static const _kNotifyComplete = 'rjv_notify_complete';
  static const _kNotifyRecommended = 'rjv_notify_recommended';
  static const _kNotifyTools = 'rjv_notify_tools';
  static const _kDnsId = 'rjv_dns_id';
  static const _kAdsBlocked = 'rjv_ads_blocked';
  static const _kVaultPin = 'rjv_vault_pin';
  static const _kDownloads = 'rjv_downloads';
  static const _kTrash = 'rjv_trash';
  static const _kWatchLater = 'rjv_watch_later';
  static const _kHistory = 'rjv_browser_history';
  static const _kBookmarks = 'rjv_bookmarks';
  static const _kAccounts = 'rjv_site_accounts';
  static const _kRegion = 'rjv_region';
  static const _kCaptionLang = 'rjv_caption_lang';
  static const _kDownloadCaptions = 'rjv_download_captions';
  static const _kAutoCaptions = 'rjv_auto_captions';
  static const _kSearchEngine = 'rjv_search_engine';
  static const _kSafeContent = 'rjv_safe_content';
  static const _kShowAdultSites = 'rjv_show_adult_sites';
  static const _kDataSaver = 'rjv_data_saver';
  static const _kFeedCache = 'rjv_feed_cache';
  static const _kSearchHistory = 'rjv_search_history';
  static const _kAiFavourites = 'rjv_ai_favourites';
  static const _kKeepScreenOn = 'rjv_keep_screen_on';
  static const _kLoopPlayback = 'rjv_loop_playback';
  static const _kDefaultSpeed = 'rjv_default_speed';
  static const _kHoldSpeed = 'rjv_hold_speed';
  static const _kSaveHistory = 'rjv_save_playback_history';
  static const _kPlaybackPositions = 'rjv_playback_positions';
  static const _kWatchHistory = 'rjv_watch_history';
  static const _kPreferredCodec = 'rjv_pref_codec';
  static const _kAutoSelectFormat = 'rjv_auto_select_format';
  static const _kMaxDownloads = 'rjv_max_downloads';
  static const _kSpeedLimit = 'rjv_speed_limit';
  static const _kVaultSites = 'rjv_vault_sites';
  static const _kCustomShortcuts = 'rjv_custom_shortcuts';

  SharedPreferences? _prefs;
  final Dio _dio = Dio(
    BaseOptions(
      connectTimeout: const Duration(seconds: 20),
      receiveTimeout: const Duration(minutes: 30),
      followRedirects: true,
      headers: {
        'User-Agent': 'Mozilla/5.0 (Linux; Android 13) AppleWebKit/537.36 (KHTML, like Gecko) Chrome/126.0.0.0 Mobile Safari/537.36',
      },
    ),
  );
  final Map<String, CancelToken> _cancelTokens = {};
  Timer? _scheduleTimer;
  final Set<String> _cancelledIds = {};
  final YoutubeService _youtube = YoutubeService();
  final MediaConverter _converter = MediaConverter();
  final FlutterLocalNotificationsPlugin _notifications =
      FlutterLocalNotificationsPlugin();
  bool _notificationsReady = false;
  static const MethodChannel _dlServiceChannel = MethodChannel(
    'rjvibe/downloadService',
  );
  static const MethodChannel _storageChannel = MethodChannel('rjvibe/storage');
  static const MethodChannel _ytdlpChannel = MethodChannel('rjvibe/ytdlp');
  bool _dlServiceRunning = false;
  int _lastServiceSyncMs = 0;
  late final HlsDownloader _hls = HlsDownloader(_dio);
  late final PageMediaExtractor _extractor = PageMediaExtractor(
    _dio,
    ytdlpExtract: _ytdlpExtract,
  );
  bool _initialized = false;
  int _lastProgressNotifyMs = 0;

  int _currentTabIndex = 0;
  String? _pendingBrowserUrl;

  String language = 'bn';
  String profileName = 'Tanvir Hossan Rashed';
  String profileEmail = 'rjtanvir750@gmail.com';
  String preferredQuality = '1080p';
  String preferredFormat = 'MP4';
  String preferredCodec = 'Default';
  bool autoSelectFormat = true;
  int maxConcurrentDownloads = 3;
  int downloadSpeedLimitBps = 0;
  bool downloadViaMobileData = true;
  String backendServerUrl = '';

  bool backgroundPlay = true;
  bool pipMode = true;
  bool doubleTapSkip = true;
  bool autoResume = true;
  int skipIntervalSec = 10;
  bool keepScreenOn = true;
  bool loopPlayback = false;
  double defaultSpeed = 1.0;
  double holdSpeed = 2.0;
  bool savePlaybackHistory = true;

  bool notifyProgress = true;
  bool notifyComplete = true;
  bool notifyRecommended = true;
  bool notifyTools = true;

  String selectedDnsId = 'adguard';
  int adsBlockedCount = 0;
  String vaultPin = '';

  String regionCode = 'BD';
  String captionLang = '';
  bool downloadCaptions = false;
  bool autoCaptions = false;
  String searchEngineId = 'google';
  bool safeContent = false;

  /// Shows the built-in 18+ browser folder. Hidden by default so the folder
  /// never appears for users who did not opt in.
  bool showAdultSites = false;

  /// Saves mobile data: lower video quality, lighter thumbnails,
  /// fewer feed items per request.
  bool dataSaver = true;

  /// Last successfully loaded Home feed, restored instantly on launch so the
  /// first screen is never empty while the network call is running.
  List<YoutubeSearchResult> cachedFeed = const [];

  List<DownloadTask> downloads = [];
  List<DownloadTask> trash = [];
  List<WatchLaterItem> watchLater = [];
  List<BrowserEntry> browserHistory = [];
  List<BrowserEntry> bookmarks = [];
  List<WatchHistoryItem> watchHistory = [];
  List<String> searchHistory = [];
  Set<String> aiFavourites = {};
  List<SiteAccount> siteAccounts = List<SiteAccount>.from(defaultSiteAccounts);
  // Private 18+ sites inside the Vault: up to 50 links the user adds
  // themselves. Nothing is bundled into the app; these stay on-device
  // behind the vault PIN.
  List<BrowserEntry> vaultSites = [];
  List<BrowserEntry> customShortcuts = [];

  // In-app mini player (PiP-style floating window inside the app).
  String? miniPlayerUrl;
  String? miniPlayerTitle;
  bool miniPlayerIsLocal = false;
  int miniPlayerPositionMs = 0;

  bool get hasMiniPlayer => miniPlayerUrl != null && miniPlayerUrl!.isNotEmpty;

  void startMiniPlayer({
    required String title,
    required String url,
    bool isLocalFile = false,
    int positionMs = 0,
  }) {
    miniPlayerTitle = title;
    miniPlayerUrl = url;
    miniPlayerIsLocal = isLocalFile;
    miniPlayerPositionMs = positionMs;
    notifyListeners();
  }

  void clearMiniPlayer() {
    if (!hasMiniPlayer) return;
    miniPlayerUrl = null;
    miniPlayerTitle = null;
    miniPlayerIsLocal = false;
    miniPlayerPositionMs = 0;
    notifyListeners();
  }

  final Map<String, int> playbackPositions = {};

  bool get isInitialized => _initialized;
  int get currentTabIndex => _currentTabIndex;
  String? get pendingBrowserUrl => _pendingBrowserUrl;
  bool get hasVaultPin => vaultPin.length == 4;
  bool get isAdBlockEnabled => selectedDnsId != 'off';

  String tr(String en, String bn) => language == 'bn' ? bn : en;

  int get activeDownloadCount => downloads
      .where(
        (d) =>
            d.status == DownloadStatus.downloading ||
            d.status == DownloadStatus.queued,
      )
      .length;

  int get completedDownloadCount =>
      downloads.where((d) => d.status == DownloadStatus.completed).length;

  int get totalStorageUsedBytes {
    int total = 0;
    for (final d in downloads) {
      if (d.status == DownloadStatus.completed) {
        total += d.totalBytes > 0 ? d.totalBytes : d.downloadedBytes;
      }
    }
    return total;
  }

  DnsProfile get activeDnsProfile => dnsProfiles.firstWhere(
    (d) => d.id == selectedDnsId,
    orElse: () => dnsProfiles.first,
  );

  SearchEngineEntry get activeSearchEngine => searchEngineById(searchEngineId);

  ContentRegionEntry get activeRegion => contentRegionByCode(regionCode);

  String get captionLanguageName {
    for (final row in captionLanguages) {
      if (row[0] == captionLang) return row[1];
    }
    return captionLanguages.first[1];
  }

  Future<void> init() async {
    if (_initialized) return;
    _prefs = await SharedPreferences.getInstance();

    language = _prefs?.getString(_kLanguage) ?? 'bn';
    profileName = _prefs?.getString(_kProfileName) ?? 'Tanvir Hossan Rashed';
    profileEmail = _prefs?.getString(_kProfileEmail) ?? 'rjtanvir750@gmail.com';
    preferredQuality = _prefs?.getString(_kPreferredQuality) ?? '1080p';
    preferredCodec = _prefs?.getString(_kPreferredCodec) ?? 'Default';
    autoSelectFormat = _prefs?.getBool(_kAutoSelectFormat) ?? true;
    maxConcurrentDownloads = _prefs?.getInt(_kMaxDownloads) ?? 3;
    downloadSpeedLimitBps = _prefs?.getInt(_kSpeedLimit) ?? 0;
    preferredFormat = _prefs?.getString(_kPreferredFormat) ?? 'MP4';
    downloadViaMobileData = _prefs?.getBool(_kMobileData) ?? true;
    backendServerUrl = _prefs?.getString(_kBackendUrl) ?? '';

    backgroundPlay = _prefs?.getBool(_kBackgroundPlay) ?? true;
    pipMode = _prefs?.getBool(_kPipMode) ?? true;
    doubleTapSkip = _prefs?.getBool(_kDoubleTapSkip) ?? true;
    autoResume = _prefs?.getBool(_kAutoResume) ?? true;
    skipIntervalSec = _prefs?.getInt(_kSkipInterval) ?? 10;
    keepScreenOn = _prefs?.getBool(_kKeepScreenOn) ?? true;
    loopPlayback = _prefs?.getBool(_kLoopPlayback) ?? false;
    defaultSpeed = _prefs?.getDouble(_kDefaultSpeed) ?? 1.0;
    holdSpeed = _prefs?.getDouble(_kHoldSpeed) ?? 2.0;
    savePlaybackHistory = _prefs?.getBool(_kSaveHistory) ?? true;

    notifyProgress = _prefs?.getBool(_kNotifyProgress) ?? true;
    notifyComplete = _prefs?.getBool(_kNotifyComplete) ?? true;
    notifyRecommended = _prefs?.getBool(_kNotifyRecommended) ?? true;
    notifyTools = _prefs?.getBool(_kNotifyTools) ?? true;

    selectedDnsId = _prefs?.getString(_kDnsId) ?? 'adguard';
    adsBlockedCount = _prefs?.getInt(_kAdsBlocked) ?? 0;
    vaultPin = _prefs?.getString(_kVaultPin) ?? '';

    regionCode = _prefs?.getString(_kRegion) ?? 'BD';
    captionLang = _prefs?.getString(_kCaptionLang) ?? '';
    downloadCaptions = _prefs?.getBool(_kDownloadCaptions) ?? false;
    autoCaptions = _prefs?.getBool(_kAutoCaptions) ?? false;
    searchEngineId = _prefs?.getString(_kSearchEngine) ?? 'google';
    safeContent = _prefs?.getBool(_kSafeContent) ?? false;
    showAdultSites = _prefs?.getBool(_kShowAdultSites) ?? false;
    dataSaver = _prefs?.getBool(_kDataSaver) ?? true;

    final feedRaw = _prefs?.getString(_kFeedCache);
    if (feedRaw != null && feedRaw.isNotEmpty) {
      try {
        final decodedFeed = jsonDecode(feedRaw);
        if (decodedFeed is List) {
          cachedFeed = decodedFeed
              .whereType<Map>()
              .map(
                (m) => YoutubeSearchResult(
                  id: m['id']?.toString() ?? '',
                  title: m['ti']?.toString() ?? '',
                  author: m['au']?.toString() ?? '',
                  durationSec: (m['du'] as num?)?.toInt() ?? 0,
                  viewCount: (m['vi'] as num?)?.toInt() ?? 0,
                  thumbnailUrl: m['th']?.toString() ?? '',
                  url: m['ur']?.toString() ?? '',
                ),
              )
              .where((v) => v.url.isNotEmpty && v.title.isNotEmpty)
              .toList();
        }
      } catch (_) {}
    }

    downloads = _decodeList(_kDownloads, DownloadTask.fromJson);
    trash = _decodeList(_kTrash, DownloadTask.fromJson);
    watchLater = _decodeList(_kWatchLater, WatchLaterItem.fromJson);
    browserHistory = _decodeList(_kHistory, BrowserEntry.fromJson);
    bookmarks = _decodeList(_kBookmarks, BrowserEntry.fromJson);
    vaultSites = _decodeList(_kVaultSites, BrowserEntry.fromJson);
    customShortcuts = _decodeList(_kCustomShortcuts, BrowserEntry.fromJson);
    watchHistory = _decodeList(_kWatchHistory, WatchHistoryItem.fromJson);
    searchHistory = _prefs?.getStringList(_kSearchHistory) ?? [];
    aiFavourites = (_prefs?.getStringList(_kAiFavourites) ?? []).toSet();

    final savedPositions = _prefs?.getString(_kPlaybackPositions);
    if (savedPositions != null && savedPositions.isNotEmpty) {
      try {
        final decoded = jsonDecode(savedPositions) as Map<String, dynamic>;
        decoded.forEach((k, v) {
          if (v is num) playbackPositions[k] = v.toInt();
        });
      } catch (_) {}
    }

    final savedAccounts = _decodeList(_kAccounts, SiteAccount.fromJson);
    if (savedAccounts.isNotEmpty) {
      siteAccounts = savedAccounts;
    }

    if (bookmarks.isEmpty) {
      bookmarks = const [
        BrowserEntry(
          url: 'https://www.youtube.com',
          title: 'YouTube',
          timestamp: 'Pinned',
        ),
        BrowserEntry(
          url: 'https://archive.org/details/movies',
          title: 'Internet Archive Cinema',
          timestamp: 'Pinned',
        ),
      ];
    }

    _initialized = true;
    // Startup must never wait for the notification plugin or its permission
    // dialog; notifications are wired up in the background.
    unawaited(_initNotifications());
    if (!Platform.environment.containsKey('FLUTTER_TEST')) {
      _scheduleTimer = Timer.periodic(
        const Duration(seconds: 30),
        (_) => _pumpQueue(),
      );
    }
    notifyListeners();
  }

  List<T> _decodeList<T>(
    String key,
    T Function(Map<String, dynamic>) fromJson,
  ) {
    final raw = _prefs?.getString(key);
    if (raw == null || raw.isEmpty) return [];
    try {
      final decoded = jsonDecode(raw) as List<dynamic>;
      return decoded
          .map((e) => fromJson(Map<String, dynamic>.from(e as Map)))
          .toList();
    } catch (_) {
      return [];
    }
  }

  Future<void> _saveList<T>(
    String key,
    List<T> items,
    Map<String, dynamic> Function(T) toJson,
  ) async {
    await _prefs?.setString(key, jsonEncode(items.map(toJson).toList()));
  }

  void setTab(int index) {
    if (_currentTabIndex == index) return;
    _currentTabIndex = index;
    notifyListeners();
  }

  void openInAppBrowser(String url) {
    _pendingBrowserUrl = url;
    _currentTabIndex = 2;
    notifyListeners();
  }

  String? consumePendingBrowserUrl() {
    final url = _pendingBrowserUrl;
    _pendingBrowserUrl = null;
    return url;
  }

  void setLanguage(String lang) {
    language = lang;
    _prefs?.setString(_kLanguage, lang);
    notifyListeners();
  }

  void updateProfile(String name, String email) {
    profileName = name.trim().isEmpty ? profileName : name.trim();
    profileEmail = email.trim().isEmpty ? profileEmail : email.trim();
    _prefs?.setString(_kProfileName, profileName);
    _prefs?.setString(_kProfileEmail, profileEmail);
    notifyListeners();
  }

  void updateDownloadSettings({
    String? quality,
    String? format,
    bool? mobileData,
    String? serverUrl,
    String? codec,
    bool? autoSelect,
    int? maxTasks,
    int? speedLimitBps,
  }) {
    if (quality != null) {
      preferredQuality = quality;
      _prefs?.setString(_kPreferredQuality, quality);
    }
    if (format != null) {
      preferredFormat = format;
      _prefs?.setString(_kPreferredFormat, format);
    }
    if (mobileData != null) {
      downloadViaMobileData = mobileData;
      _prefs?.setBool(_kMobileData, mobileData);
    }
    if (serverUrl != null) {
      backendServerUrl = serverUrl.trim().replaceAll(RegExp(r'/+$'), '');
      _prefs?.setString(_kBackendUrl, backendServerUrl);
    }
    if (codec != null) {
      preferredCodec = codec;
      _prefs?.setString(_kPreferredCodec, codec);
    }
    if (autoSelect != null) {
      autoSelectFormat = autoSelect;
      _prefs?.setBool(_kAutoSelectFormat, autoSelect);
    }
    if (maxTasks != null) {
      maxConcurrentDownloads = maxTasks.clamp(1, 6);
      _prefs?.setInt(_kMaxDownloads, maxConcurrentDownloads);
      _pumpQueue();
    }
    if (speedLimitBps != null) {
      downloadSpeedLimitBps = speedLimitBps;
      _prefs?.setInt(_kSpeedLimit, speedLimitBps);
    }
    notifyListeners();
  }

  void updatePlayerSettings({
    bool? bgPlay,
    bool? pip,
    bool? dtSkip,
    bool? resume,
    int? skipSec,
    bool? keepAwake,
    bool? loop,
    double? speed,
    double? holdSpeedValue,
    bool? saveHistory,
  }) {
    if (bgPlay != null) {
      backgroundPlay = bgPlay;
      _prefs?.setBool(_kBackgroundPlay, bgPlay);
    }
    if (pip != null) {
      pipMode = pip;
      _prefs?.setBool(_kPipMode, pip);
    }
    if (dtSkip != null) {
      doubleTapSkip = dtSkip;
      _prefs?.setBool(_kDoubleTapSkip, dtSkip);
    }
    if (resume != null) {
      autoResume = resume;
      _prefs?.setBool(_kAutoResume, resume);
    }
    if (skipSec != null) {
      skipIntervalSec = skipSec;
      _prefs?.setInt(_kSkipInterval, skipSec);
    }
    if (keepAwake != null) {
      keepScreenOn = keepAwake;
      _prefs?.setBool(_kKeepScreenOn, keepAwake);
    }
    if (loop != null) {
      loopPlayback = loop;
      _prefs?.setBool(_kLoopPlayback, loop);
    }
    if (speed != null) {
      defaultSpeed = speed;
      _prefs?.setDouble(_kDefaultSpeed, speed);
    }
    if (holdSpeedValue != null) {
      holdSpeed = holdSpeedValue;
      _prefs?.setDouble(_kHoldSpeed, holdSpeedValue);
    }
    if (saveHistory != null) {
      savePlaybackHistory = saveHistory;
      _prefs?.setBool(_kSaveHistory, saveHistory);
    }
    notifyListeners();
  }

  void updateNotifications({
    bool? progress,
    bool? complete,
    bool? recommended,
    bool? tools,
  }) {
    if (progress != null) {
      notifyProgress = progress;
      _prefs?.setBool(_kNotifyProgress, progress);
    }
    if (complete != null) {
      notifyComplete = complete;
      _prefs?.setBool(_kNotifyComplete, complete);
    }
    if (recommended != null) {
      notifyRecommended = recommended;
      _prefs?.setBool(_kNotifyRecommended, recommended);
    }
    if (tools != null) {
      notifyTools = tools;
      _prefs?.setBool(_kNotifyTools, tools);
    }
    notifyListeners();
  }

  void setDnsProfile(String dnsId) {
    selectedDnsId = dnsId;
    _prefs?.setString(_kDnsId, dnsId);
    notifyListeners();
  }

  void setRegion(String code) {
    regionCode = code;
    _prefs?.setString(_kRegion, code);
    notifyListeners();
  }

  void setCaptionLanguage(String code) {
    captionLang = code;
    _prefs?.setString(_kCaptionLang, code);
    notifyListeners();
  }

  void setSubtitlePreferences({bool? download, bool? autoShow}) {
    if (download != null) {
      downloadCaptions = download;
      _prefs?.setBool(_kDownloadCaptions, download);
    }
    if (autoShow != null) {
      autoCaptions = autoShow;
      _prefs?.setBool(_kAutoCaptions, autoShow);
    }
    notifyListeners();
  }

  void setSearchEngine(String id) {
    searchEngineId = id;
    _prefs?.setString(_kSearchEngine, id);
    notifyListeners();
  }

  void setDataSaver(bool value) {
    dataSaver = value;
    _prefs?.setBool(_kDataSaver, value);
    notifyListeners();
  }

  void setSafeContent(bool enabled) {
    safeContent = enabled;
    _prefs?.setBool(_kSafeContent, enabled);
    if (enabled && selectedDnsId == 'off') {
      setDnsProfile('adguard');
    }
    notifyListeners();
  }

  void setShowAdultSites(bool enabled) {
    showAdultSites = enabled;
    _prefs?.setBool(_kShowAdultSites, enabled);
    // The user explicitly confirmed 18+ access; keeping the Safe content
    // filter on silently blocks every site in this folder, so turn it off.
    if (enabled && safeContent) {
      safeContent = false;
      _prefs?.setBool(_kSafeContent, false);
    }
    notifyListeners();
  }

  bool shouldBlockUrl(String url) {
    final host = Uri.tryParse(url)?.host.toLowerCase() ?? '';
    if (host.isEmpty) return false;

    if (safeContent) {
      for (final ad in adultDomains) {
        if (host == ad || host.endsWith('.$ad')) {
          return true;
        }
      }
    }

    if (!isAdBlockEnabled) return false;
    for (final ad in adTrackerDomains) {
      if (host == ad || host.endsWith('.$ad')) {
        adsBlockedCount++;
        _prefs?.setInt(_kAdsBlocked, adsBlockedCount);
        notifyListeners();
        return true;
      }
    }
    return false;
  }

  static const int maxVaultSites = 50;

  void addVaultSite(String title, String url) {
    final clean = url.trim();
    if (clean.isEmpty || vaultSites.length >= maxVaultSites) return;
    vaultSites.insert(
      0,
      BrowserEntry(
        url: clean,
        title: title.trim().isEmpty
            ? Uri.tryParse(clean)?.host ?? clean
            : title.trim(),
        timestamp: DateTime.now().millisecondsSinceEpoch.toString(),
      ),
    );
    _saveList(_kVaultSites, vaultSites, (e) => e.toJson());
    notifyListeners();
  }

  void removeVaultSite(BrowserEntry entry) {
    vaultSites.remove(entry);
    _saveList(_kVaultSites, vaultSites, (e) => e.toJson());
    notifyListeners();
  }

  void addCustomShortcut(String title, String url) {
    final clean = url.trim();
    if (clean.isEmpty) return;
    final normalized =
        (clean.startsWith('http://') || clean.startsWith('https://'))
        ? clean
        : 'https://$clean';
    customShortcuts.insert(
      0,
      BrowserEntry(
        url: normalized,
        title: title.trim().isEmpty
            ? (Uri.tryParse(normalized)?.host ?? normalized)
            : title.trim(),
        timestamp: 'custom',
      ),
    );
    _saveList(_kCustomShortcuts, customShortcuts, (e) => e.toJson());
    notifyListeners();
  }

  void removeCustomShortcut(BrowserEntry entry) {
    customShortcuts.remove(entry);
    _saveList(_kCustomShortcuts, customShortcuts, (e) => e.toJson());
    notifyListeners();
  }

  void setVaultPin(String pin) {
    vaultPin = pin;
    _prefs?.setString(_kVaultPin, pin);
    notifyListeners();
  }

  bool verifyVaultPin(String pin) => vaultPin.isNotEmpty && vaultPin == pin;

  bool isSavedWatchLater(String url) => watchLater.any((w) => w.url == url);

  void toggleWatchLater({
    required String title,
    required String url,
    required String thumbnailAsset,
    int durationSec = 0,
  }) {
    final existingIdx = watchLater.indexWhere((w) => w.url == url);
    if (existingIdx >= 0) {
      watchLater.removeAt(existingIdx);
    } else {
      watchLater.insert(
        0,
        WatchLaterItem(
          id: DateTime.now().millisecondsSinceEpoch.toString(),
          title: title,
          url: url,
          thumbnailAsset: thumbnailAsset,
          durationSec: durationSec,
          savedAt: _nowStamp(),
        ),
      );
    }
    _saveList(_kWatchLater, watchLater, (w) => w.toJson());
    notifyListeners();
  }

  void removeWatchLater(String id) {
    watchLater.removeWhere((w) => w.id == id);
    _saveList(_kWatchLater, watchLater, (w) => w.toJson());
    notifyListeners();
  }

  void recordHistory(String url, String title) {
    if (url.isEmpty || url == 'about:blank') return;
    browserHistory.removeWhere((h) => h.url == url);
    browserHistory.insert(
      0,
      BrowserEntry(
        url: url,
        title: title.trim().isEmpty ? url : title.trim(),
        timestamp: _nowStamp(),
      ),
    );
    if (browserHistory.length > 50) {
      browserHistory = browserHistory.sublist(0, 50);
    }
    _saveList(_kHistory, browserHistory, (b) => b.toJson());
    notifyListeners();
  }

  void clearHistory() {
    browserHistory.clear();
    _saveList(_kHistory, browserHistory, (b) => b.toJson());
    notifyListeners();
  }

  bool isBookmarked(String url) => bookmarks.any((b) => b.url == url);

  void toggleBookmark(String url, String title) {
    final idx = bookmarks.indexWhere((b) => b.url == url);
    if (idx >= 0) {
      bookmarks.removeAt(idx);
    } else {
      bookmarks.insert(
        0,
        BrowserEntry(
          url: url,
          title: title.trim().isEmpty ? url : title.trim(),
          timestamp: _nowStamp(),
        ),
      );
    }
    _saveList(_kBookmarks, bookmarks, (b) => b.toJson());
    notifyListeners();
  }

  void toggleAccountSignedIn(String id, {String? username}) {
    siteAccounts = siteAccounts.map((acc) {
      if (acc.id != id) return acc;
      final nextState = !acc.isSignedIn;
      return acc.copyWith(
        isSignedIn: nextState,
        username: nextState ? (username ?? profileName) : '',
      );
    }).toList();
    _saveList(_kAccounts, siteAccounts, (a) => a.toJson());
    notifyListeners();
  }

  // ---------------------------------------------------------------------------
  // Playback history
  // ---------------------------------------------------------------------------
  void recordWatch({
    required String title,
    required String url,
    String thumbnailAsset = 'assets/images/cinema.jpg',
    int durationSec = 0,
    bool isLocalFile = false,
  }) {
    if (!savePlaybackHistory || url.trim().isEmpty) return;
    watchHistory.removeWhere((h) => h.url == url);
    watchHistory.insert(
      0,
      WatchHistoryItem(
        title: title,
        url: url,
        thumbnailAsset: thumbnailAsset,
        durationSec: durationSec,
        watchedAt: _nowStamp(),
        isLocalFile: isLocalFile,
      ),
    );
    if (watchHistory.length > 50) {
      watchHistory = watchHistory.sublist(0, 50);
    }
    _saveList(_kWatchHistory, watchHistory, (h) => h.toJson());
    notifyListeners();
  }

  void removeWatchHistory(String url) {
    watchHistory.removeWhere((h) => h.url == url);
    _saveList(_kWatchHistory, watchHistory, (h) => h.toJson());
    notifyListeners();
  }

  void clearWatchHistory() {
    watchHistory = [];
    _saveList(_kWatchHistory, watchHistory, (h) => h.toJson());
    notifyListeners();
  }

  int? playbackPositionFor(String url) {
    final pos = playbackPositions[url];
    if (pos == null || pos < 2000) return null;
    return pos;
  }

  void savePlaybackPosition(String url, int milliseconds) {
    if (!savePlaybackHistory || url.isEmpty) return;
    if (milliseconds < 2000) return;
    playbackPositions[url] = milliseconds;
    if (playbackPositions.length > 300) {
      final firstKey = playbackPositions.keys.first;
      playbackPositions.remove(firstKey);
    }
    _prefs?.setString(_kPlaybackPositions, jsonEncode(playbackPositions));
  }

  void clearPlaybackHistory() {
    playbackPositions.clear();
    _prefs?.remove(_kPlaybackPositions);
    notifyListeners();
  }

  // ---------------------------------------------------------------------------
  // Downloads
  // ---------------------------------------------------------------------------
  Future<Directory> downloadsDirectory() async {
    if (await isAllFilesAccessGranted()) {
      final pub = Directory('/storage/emulated/0/Download/RJFlix');
      try {
        if (!await pub.exists()) await pub.create(recursive: true);
        return pub;
      } catch (_) {}
    }
    Directory? base;
    try {
      base = await getExternalStorageDirectory();
    } catch (_) {
      base = null;
    }
    base ??= await getApplicationDocumentsDirectory();
    final dir = Directory('${base.path}/RJFlix');
    if (!await dir.exists()) {
      await dir.create(recursive: true);
    }
    return dir;
  }

  String _safeFileBase(String title, String id) {
    final safeName = title
        .replaceAll(RegExp(r'[^\w\s-]+'), '')
        .trim()
        .replaceAll(RegExp(r'\s+'), '_');
    return safeName.isEmpty ? 'rjvibe_$id' : safeName;
  }

  /// Lists the streams available for a YouTube link (used by the download sheet).
  Future<List<YoutubeFormat>> youtubeFormats(String url) =>
      _youtube.fetchFormats(url);

  /// WebVTT captions text for a YouTube link (native subtitle overlay).
  Future<String?> youtubeCaptions(String url, String? languageCode) =>
      _youtube.fetchCaptionsText(url, languageCode: languageCode);

  /// Best playable HLS playlist URL for a YouTube link (native playback).
  Future<String?> youtubeHlsUrl(String url, {bool? lowData}) =>
      _youtube.bestHlsPlaylistUrl(url, lowData: lowData ?? dataSaver);

  /// Playable HLS stream for a YouTube link. This is the fast path only:
  /// if it can't resolve quickly the player switches straight to the
  /// embedded player instead of waiting for the slow Python engine.
  Future<String?> resolveYoutubePlayback(String url) async {
    try {
      final hls = await _youtube
          .bestHlsPlaylistUrl(url, lowData: dataSaver)
          .timeout(const Duration(seconds: 7));
      if (hls != null && hls.isNotEmpty) return hls;
    } catch (_) {}
    return null;
  }

  /// Last-resort native stream for videos whose YouTube embed is blocked
  /// ("Video unavailable", error 152). Runs the bundled yt-dlp engine with
  /// the browser cookies and returns a muxed (video+audio) stream URL that
  /// the native player can play without the embed.
  Future<String?> resolveYoutubeViaYtdlp(String url) async {
    final cookie = await _browserCookieHeader(url);
    final data = await _ytdlpBridge('extract', url, cookie: cookie);
    final raw = data?['formats'];
    if (raw is! List) return null;

    final muxed = <Map<String, dynamic>>[];
    for (final item in raw.whereType<Map>()) {
      final f = item.cast<String, dynamic>();
      final link = (f['url'] ?? '').toString();
      if (!link.startsWith('http')) continue;
      final vcodec = (f['vcodec'] ?? '').toString();
      final acodec = (f['acodec'] ?? '').toString();
      if (vcodec == 'none' || acodec == 'none') continue;
      // Skip storyboard images and other non-playable pseudo formats.
      final note = (f['format_note'] ?? '').toString().toLowerCase();
      if (note.contains('storyboard')) continue;
      muxed.add(f);
    }
    if (muxed.isEmpty) return null;

    int heightOf(Map<String, dynamic> f) =>
        f['height'] is num ? (f['height'] as num).toInt() : 0;
    double tbrOf(Map<String, dynamic> f) =>
        f['tbr'] is num ? (f['tbr'] as num).toDouble() : 0;

    muxed.sort((a, b) {
      final byHeight = heightOf(b).compareTo(heightOf(a));
      if (byHeight != 0) return byHeight;
      return tbrOf(b).compareTo(tbrOf(a));
    });

    // Data saver / slow networks: stay at 480p or below when possible.
    final cap = dataSaver ? 480 : 720;
    final capped = muxed.where((f) {
      final h = heightOf(f);
      return h > 0 && h <= cap;
    }).toList();
    final chosen = capped.isNotEmpty ? capped.first : muxed.first;
    return chosen['url']?.toString();
  }

  /// Fast watch-page metadata (views, likes, channel, description).
  Future<RemoteVideoInfo?> fetchVideoInfo(String url) =>
      _youtube.fetchVideoInfo(url);

  /// YouTube's built-in related videos for the "Up next" row.
  Future<List<YoutubeSearchResult>> relatedVideos(String url) =>
      _youtube.relatedVideos(url);

  Future<List<YoutubeSearchResult>>? _homeFeedFuture;

  /// The Home feed is requested once and shared between the splash prefetch
  /// and the Home screen, so it starts loading before the UI appears.
  Future<List<YoutubeSearchResult>> homeFeed() {
    final running = _homeFeedFuture;
    if (running != null) return running;
    final future = () async {
      // Try a few topics in turn: one blocked/empty query must not leave
      // the Home feed empty forever.
      const topics = ['trending today', 'viral video', 'trending now'];
      for (final topic in topics) {
        if (Platform.environment.containsKey('FLUTTER_TEST')) break;
        try {
          final items = await searchYoutubeVideos(
            topic,
            limit: dataSaver ? 12 : 20,
          ).timeout(const Duration(seconds: 20));
          if (items.isNotEmpty) {
            cacheFeed(items);
            return items;
          }
        } catch (_) {}
      }
      _homeFeedFuture = null;
      return cachedFeed;
    }();
    _homeFeedFuture = future;
    return future;
  }

  /// Starts loading the Home feed while the splash screen is still visible.
  void prefetchHomeFeed() {
    unawaited(homeFeed());
  }

  void resetHomeFeed() {
    _homeFeedFuture = null;
  }

  /// Saves the current Home feed for instant display next launch.
  void cacheFeed(List<YoutubeSearchResult> items) {
    if (items.isEmpty) return;
    cachedFeed = items.take(12).toList();
    try {
      _prefs?.setString(
        _kFeedCache,
        jsonEncode(
          cachedFeed
              .map(
                (v) => {
                  'id': v.id,
                  'ti': v.title,
                  'au': v.author,
                  'du': v.durationSec,
                  'vi': v.viewCount,
                  'th': v.thumbnailUrl,
                  'ur': v.url,
                },
              )
              .toList(),
        ),
      );
    } catch (_) {}
  }

  /// Searches videos for the Home page (results stay on Home, downloadable).
  /// Primary path is youtube_explode; when YouTube blocks it (bot checks
  /// are common on some networks) the bundled yt-dlp engine searches
  /// instead, so the feed and search never end up permanently empty.
  Future<List<YoutubeSearchResult>> searchYoutubeVideos(
    String query, {
    int? limit,
  }) async {
    // Widget tests run with fake async timers; never start timers or
    // network calls there (matches HomeScreen's existing guard).
    if (Platform.environment.containsKey('FLUTTER_TEST')) return const [];
    final lim = limit ?? 20;
    try {
      final items = await _youtube
          .searchVideos(query, limit: lim)
          .timeout(const Duration(seconds: 12));
      if (items.isNotEmpty) return items;
    } catch (_) {}
    final data = await _ytdlpBridge('search', query, limit: lim);
    final raw = data?['entries'];
    if (raw is! List) return const [];
    return raw
        .whereType<Map>()
        .map((e) => e.cast<String, dynamic>())
        .where((e) => (e['url'] ?? '').toString().isNotEmpty)
        .map(
          (e) => YoutubeSearchResult(
            id: (e['id'] ?? '').toString(),
            title: (e['title'] ?? '').toString(),
            author: (e['uploader'] ?? '').toString(),
            durationSec: (e['duration'] is num)
                ? (e['duration'] as num).toInt()
                : 0,
            viewCount: (e['view_count'] is num)
                ? (e['view_count'] as num).toInt()
                : 0,
            thumbnailUrl: (e['thumbnail'] ?? '').toString(),
            url: (e['url'] ?? '').toString(),
          ),
        )
        .where((v) => v.title.isNotEmpty)
        .take(lim)
        .toList();
  }

  void recordSearch(String query) {
    final q = query.trim();
    if (q.isEmpty) return;
    searchHistory.removeWhere((s) => s.toLowerCase() == q.toLowerCase());
    searchHistory.insert(0, q);
    if (searchHistory.length > 20) {
      searchHistory = searchHistory.sublist(0, 20);
    }
    _prefs?.setStringList(_kSearchHistory, searchHistory);
    notifyListeners();
  }

  void clearSearchHistory() {
    searchHistory = [];
    _prefs?.remove(_kSearchHistory);
    notifyListeners();
  }

  bool isAiFavourite(String key) => aiFavourites.contains(key);

  void toggleAiFavourite(String key) {
    if (!aiFavourites.remove(key)) aiFavourites.add(key);
    _prefs?.setStringList(_kAiFavourites, aiFavourites.toList());
    notifyListeners();
  }

  String _extensionFromUrl(String url) {
    final path = Uri.tryParse(url)?.path.toLowerCase() ?? '';
    final dot = path.lastIndexOf('.');
    if (dot >= 0 && dot < path.length - 1) {
      final ext = path.substring(dot + 1);
      if (ext.length <= 5 && RegExp(r'^[a-z0-9]+$').hasMatch(ext)) return ext;
    }
    return 'mp4';
  }

  /// Runs the bundled yt-dlp (Python) engine on a page URL and returns
  /// its JSON info string, or null when unavailable/fails.
  Future<String?> _ytdlpExtract(String url, String? cookieHeader) async {
    try {
      return await _ytdlpChannel
          .invokeMethod<String>('extract', {'url': url, 'cookie': cookieHeader})
          .timeout(const Duration(seconds: 90));
    } catch (_) {
      return null;
    }
  }

  /// Generic call into the bundled Python yt-dlp bridge.
  Future<Map<String, dynamic>?> _ytdlpBridge(
    String method,
    String url, {
    String? cookie,
    int limit = 0,
  }) async {
    try {
      final raw = await _ytdlpChannel
          .invokeMethod<String>(method, {
            'url': url,
            'cookie': cookie,
            'limit': limit,
          })
          .timeout(Duration(seconds: method == 'extract' ? 90 : 150));
      if (raw == null || raw.isEmpty) return null;
      final decoded = jsonDecode(raw);
      if (decoded is! Map<String, dynamic>) return null;
      if (decoded['error'] != null) return null;
      return decoded;
    } catch (_) {
      return null;
    }
  }

  /// Views / likes / channel / date of a video page, for the player page.
  Future<RemoteVideoInfo?> fetchRemoteInfo(String url) async {
    if (url.trim().isEmpty) return null;
    final cookie = await _browserCookieHeader(url);
    final data = await _ytdlpBridge('extract', url, cookie: cookie);
    if (data == null) return null;
    return RemoteVideoInfo.fromJson(data);
  }

  /// Items of a YouTube playlist, channel uploads or album link.
  Future<List<PlaylistEntryItem>> fetchPlaylist(
    String url, {
    int limit = 100,
  }) async {
    if (url.trim().isEmpty) return const [];
    final cookie = await _browserCookieHeader(url);
    final data = await _ytdlpBridge(
      'playlist',
      url,
      cookie: cookie,
      limit: limit,
    );
    final raw = data?['entries'];
    if (raw is! List) return const [];
    return raw
        .whereType<Map>()
        .map((e) => PlaylistEntryItem.fromJson(e.cast<String, dynamic>()))
        .where((e) => e.url.isNotEmpty && e.title.isNotEmpty)
        .toList();
  }

  /// Top comments of a video (best effort).
  Future<List<RemoteComment>> fetchComments(String url, {int limit = 5}) async {
    if (url.trim().isEmpty) return const [];
    final cookie = await _browserCookieHeader(url);
    final data = await _ytdlpBridge(
      'comments',
      url,
      cookie: cookie,
      limit: limit,
    );
    final raw = data?['comments'];
    if (raw is! List) return const [];
    return raw.whereType<Map>().map((c) {
      final m = c.cast<String, dynamic>();
      return RemoteComment(
        author: m['author']?.toString() ?? '',
        text: m['text']?.toString() ?? '',
        likes: m['likes'] is num ? (m['likes'] as num).toInt() : 0,
      );
    }).toList();
  }

  /// Cookie header from the in-app browser session for [url], so page
  /// extraction works on signed-in pages (e.g. Facebook/Instagram).
  Future<String?> _browserCookieHeader(String url) async {
    try {
      final uri = Uri.tryParse(url);
      if (uri == null) return null;
      final cookies = await WebViewCookieManager().getCookies(domain: uri);
      if (cookies.isEmpty) return null;
      return cookies.map((c) => '${c.name}=${c.value}').join('; ');
    } catch (_) {
      return null;
    }
  }

  Future<DownloadStartOutcome> startDownload({
    required String title,
    required String url,
    String thumbnailAsset = thumbCinema,
    String? quality,
    String? format,
    int durationSec = 0,
    bool isPrivate = false,
    int trimStartSec = 0,
    int trimEndSec = 0,
    int scheduledAtMs = 0,
  }) async {
    unawaited(ensureNotificationPermission());
    final cleanUrl = url.trim();
    if (cleanUrl.isEmpty) return DownloadStartOutcome.needsBrowserOrServer;

    final alreadyRunning = downloads.any(
      (d) =>
          d.url == cleanUrl &&
          (d.status == DownloadStatus.downloading ||
              d.status == DownloadStatus.queued),
    );
    if (alreadyRunning) return DownloadStartOutcome.alreadyActive;

    final hasBackend = backendServerUrl.isNotEmpty;
    final direct =
        isDirectMediaUrl(cleanUrl) ||
        isImageUrl(cleanUrl) ||
        cleanUrl.toLowerCase().split('?').first.endsWith('.mpd');
    final ytId = extractYouTubeId(cleanUrl);

    if (ytId != null) {
      // Resolve the best muxed stream on-device (works without a server).
      try {
        final streams = await _youtube.fetchFormats(cleanUrl);
        final video = streams
            .where((f) => f.kind == YoutubeFormatKind.video)
            .toList();
        final chosen = video.isNotEmpty ? video.first : streams.first;
        return await startYoutubeDownload(
          title: title,
          url: cleanUrl,
          streamTag: chosen.tag,
          qualityLabel: chosen.label,
          formatExt: chosen.ext,
          expectedBytes: chosen.bytes,
          thumbnailAsset: thumbnailAsset,
          durationSec: durationSec,
          isPrivate: isPrivate,
          hls: chosen.isHls,
          trimStartSec: trimStartSec,
          trimEndSec: trimEndSec,
          scheduledAtMs: scheduledAtMs,
        );
      } catch (_) {
        return DownloadStartOutcome.needsBrowserOrServer;
      }
    }

    // Not a direct file and not YouTube: read the page and pull out the real
    // stream (HLS playlist or MP4) so "download from any site" works without
    // running a separate extractor server.
    var sourceUrl = cleanUrl;
    String? mergedAudioUrl;
    var resolvedTitle = title;
    if (!direct && !hasBackend) {
      final cookieHeader = await _browserCookieHeader(cleanUrl);
      final extracted = await _extractor.extract(
        cleanUrl,
        cookieHeader: cookieHeader,
      );
      if (extracted == null) return DownloadStartOutcome.needsBrowserOrServer;
      sourceUrl = extracted.url;
      mergedAudioUrl = extracted.audioUrl;
      if (resolvedTitle.trim().isEmpty && extracted.title != null) {
        resolvedTitle = extracted.title!;
      }
    }

    final chosenFormat = format ?? preferredFormat;
    final chosenQuality = quality ?? preferredQuality;
    final id = DateTime.now().millisecondsSinceEpoch.toString();
    final dir = await downloadsDirectory();
    final isHls = _hls.matches(sourceUrl);
    final isDirectResolved =
        isDirectMediaUrl(sourceUrl) || isImageUrl(sourceUrl);
    final isDash = sourceUrl.toLowerCase().split('?').first.endsWith('.mpd');
    final ext = mergedAudioUrl != null
        ? 'mp4'
        : isHls
        ? 'ts'
        : isDash
        ? 'mp4'
        : (isDirectResolved
              ? _extensionFromUrl(sourceUrl)
              : (chosenFormat.toUpperCase() == 'MP3' ? 'mp3' : 'mp4'));
    final savePath = '${dir.path}/${_safeFileBase(resolvedTitle, id)}_$id.$ext';

    final scheduledFuture =
        scheduledAtMs > DateTime.now().millisecondsSinceEpoch;
    final overLimit =
        scheduledFuture ||
        downloads.where((d) => d.status == DownloadStatus.downloading).length >=
            maxConcurrentDownloads;
    final task = DownloadTask(
      id: id,
      title: resolvedTitle.isEmpty ? 'Media_$id' : resolvedTitle,
      url: sourceUrl,
      filePath: savePath,
      thumbnailAsset: thumbnailAsset,
      quality: chosenQuality,
      format: ext.toUpperCase(),
      totalBytes: 0,
      downloadedBytes: 0,
      progress: 0,
      status: overLimit ? DownloadStatus.queued : DownloadStatus.downloading,
      createdAt: _nowStamp(),
      isPrivate: isPrivate,
      durationSec: durationSec,
      source: mergedAudioUrl != null
          ? 'merged'
          : isDash
          ? 'dash'
          : isHls
          ? 'hls'
          : (hasBackend && !isDirectResolved ? 'backend' : 'direct'),
      audioUrl: mergedAudioUrl,
      trimStartSec: trimStartSec,
      trimEndSec: trimEndSec,
      scheduledAtMs: scheduledAtMs,
    );

    downloads.insert(0, task);
    await _saveList(_kDownloads, downloads, (d) => d.toJson());
    notifyListeners();

    if (!overLimit) _launchTask(task);
    unawaited(_syncDownloadService());
    if (scheduledFuture) unawaited(_scheduleNativeAlarm(task));
    return DownloadStartOutcome.started;
  }

  /// Audio-only download (music playlist): resolves the best audio stream
  /// with yt-dlp and saves it without the video track.
  Future<DownloadStartOutcome> startAudioDownload({
    required String title,
    required String url,
    int durationSec = 0,
    bool isPrivate = false,
    String thumbnailAsset = thumbCinema,
  }) async {
    unawaited(ensureNotificationPermission());
    final cleanUrl = url.trim();
    if (cleanUrl.isEmpty) return DownloadStartOutcome.needsBrowserOrServer;
    final alreadyRunning = downloads.any(
      (d) =>
          d.url == cleanUrl &&
          (d.status == DownloadStatus.downloading ||
              d.status == DownloadStatus.queued),
    );
    if (alreadyRunning) return DownloadStartOutcome.alreadyActive;

    final cookie = await _browserCookieHeader(cleanUrl);
    final media = await _extractor.extractAudioOnly(
      cleanUrl,
      cookieHeader: cookie,
    );
    if (media == null) return DownloadStartOutcome.needsBrowserOrServer;

    final id = DateTime.now().millisecondsSinceEpoch.toString();
    final dir = await downloadsDirectory();
    final lower = media.url.toLowerCase().split('?').first;
    final ext = lower.endsWith('.webm')
        ? 'webm'
        : lower.endsWith('.mp3')
        ? 'mp3'
        : 'm4a';
    final savePath =
        '${dir.path}/${_safeFileBase(media.title ?? title, id)}_$id.$ext';

    final overLimit =
        downloads.where((d) => d.status == DownloadStatus.downloading).length >=
        maxConcurrentDownloads;
    final task = DownloadTask(
      id: id,
      title: media.title?.isNotEmpty == true ? media.title! : title,
      url: media.url,
      filePath: savePath,
      thumbnailAsset: thumbnailAsset,
      quality: 'Audio only',
      format: ext.toUpperCase(),
      totalBytes: 0,
      downloadedBytes: 0,
      progress: 0,
      status: overLimit ? DownloadStatus.queued : DownloadStatus.downloading,
      createdAt: _nowStamp(),
      isPrivate: isPrivate,
      durationSec: durationSec,
      source: 'audio',
    );

    downloads.insert(0, task);
    await _saveList(_kDownloads, downloads, (d) => d.toJson());
    notifyListeners();

    if (!overLimit) _launchTask(task);
    unawaited(_syncDownloadService());
    return DownloadStartOutcome.started;
  }

  Future<DownloadStartOutcome> startYoutubeDownload({
    required String title,
    required String url,
    required int streamTag,
    required String qualityLabel,
    required String formatExt,
    int expectedBytes = 0,
    String thumbnailAsset = thumbCinema,
    int durationSec = 0,
    bool isPrivate = false,
    bool hls = false,
    int trimStartSec = 0,
    int trimEndSec = 0,
    int scheduledAtMs = 0,
  }) async {
    unawaited(ensureNotificationPermission());
    final cleanUrl = url.trim();
    final alreadyRunning = downloads.any(
      (d) =>
          d.url == cleanUrl &&
          (d.status == DownloadStatus.downloading ||
              d.status == DownloadStatus.queued),
    );
    if (alreadyRunning) return DownloadStartOutcome.alreadyActive;

    final id = DateTime.now().millisecondsSinceEpoch.toString();
    final dir = await downloadsDirectory();
    final savePath = '${dir.path}/${_safeFileBase(title, id)}_$id.$formatExt';

    final scheduledFuture =
        scheduledAtMs > DateTime.now().millisecondsSinceEpoch;
    final overLimit =
        scheduledFuture ||
        downloads.where((d) => d.status == DownloadStatus.downloading).length >=
            maxConcurrentDownloads;
    final task = DownloadTask(
      id: id,
      title: title.isEmpty ? 'YouTube_$id' : title,
      url: cleanUrl,
      filePath: savePath,
      thumbnailAsset: thumbnailAsset,
      quality: qualityLabel,
      format: formatExt.toUpperCase(),
      totalBytes: expectedBytes,
      downloadedBytes: 0,
      progress: 0,
      status: overLimit ? DownloadStatus.queued : DownloadStatus.downloading,
      createdAt: _nowStamp(),
      isPrivate: isPrivate,
      durationSec: durationSec,
      streamTag: streamTag,
      source: hls ? 'youtube_hls' : 'youtube',
      trimStartSec: trimStartSec,
      trimEndSec: trimEndSec,
      scheduledAtMs: scheduledAtMs,
    );

    downloads.insert(0, task);
    await _saveList(_kDownloads, downloads, (d) => d.toJson());
    notifyListeners();

    if (!overLimit) _launchTask(task);
    unawaited(_syncDownloadService());
    if (scheduledFuture) unawaited(_scheduleNativeAlarm(task));
    return DownloadStartOutcome.started;
  }

  Future<void> _downloadYoutubeStream(DownloadTask task) async {
    _cancelledIds.remove(task.id);
    int lastNotifyMs = 0;
    try {
      final finished = await _youtube.download(
        urlOrId: task.url,
        tag: task.streamTag,
        path: task.filePath,
        isCancelled: () => _cancelledIds.contains(task.id),
        hls: task.source == 'youtube_hls',
        bytesPerSecond: downloadSpeedLimitBps,
        onProgress: (received, total) {
          final nowMs = DateTime.now().millisecondsSinceEpoch;
          if (nowMs - lastNotifyMs < 300 && received < total) return;
          lastNotifyMs = nowMs;
          final overall = total > 0 ? total : task.totalBytes;
          final progress = overall > 0
              ? (received / overall).clamp(0.0, 1.0)
              : 0.0;
          _updateTask(
            task.id,
            (t) => t.copyWith(
              downloadedBytes: received,
              totalBytes: overall > 0 ? overall : received,
              progress: progress,
              status: DownloadStatus.downloading,
            ),
            persist: false,
          );
        },
      );

      if (!finished) {
        _updateTask(
          task.id,
          (t) => t.copyWith(
            status: DownloadStatus.paused,
            errorMessage: 'Cancelled',
          ),
          persist: true,
        );
        return;
      }

      final file = File(task.filePath);
      final actualSize = await file.exists() ? await file.length() : 0;
      _updateTask(
        task.id,
        (t) => t.copyWith(
          totalBytes: actualSize > 0 ? actualSize : t.totalBytes,
          downloadedBytes: actualSize > 0 ? actualSize : t.downloadedBytes,
          progress: 1.0,
          status: DownloadStatus.completed,
        ),
        persist: true,
      );

      await _tryRemuxToMp4(task);
      await _tryTrim(task);

      if (downloadCaptions) {
        await _youtube.downloadCaptions(
          urlOrId: task.url,
          videoPath: task.filePath,
          languageCode: captionLang,
        );
      }
    } catch (e) {
      _updateTask(
        task.id,
        (t) => t.copyWith(
          status: DownloadStatus.failed,
          errorMessage: _shortError(e),
        ),
        persist: true,
      );
    } finally {
      _cancelledIds.remove(task.id);
    }
  }

  /// After an HLS download finishes as .ts, remux it into a single .mp4
  /// (stream copy via FFmpegKit, no re-encode). Keeps the .ts when the
  /// conversion is not possible on the device.
  /// Trims a finished download to the range picked in the download
  /// sheet (stream copy via FFmpegKit). Keeps the full file on failure.
  Future<void> _tryTrim(DownloadTask task) async {
    final start = task.trimStartSec;
    final end = task.trimEndSec;
    if (end <= start || start < 0) return;
    final result = await _converter.trimFile(task.filePath, start, end);
    if (result == null) return;
    _updateTask(
      task.id,
      (t) => t.copyWith(durationSec: end - start),
      persist: true,
    );
  }

  Future<void> _tryRemuxToMp4(DownloadTask task) async {
    if (!task.filePath.toLowerCase().endsWith('.ts')) return;
    final mp4 = await _converter.remuxTsToMp4(task.filePath);
    if (mp4 == null) return;
    try {
      await File(task.filePath).delete();
    } catch (_) {}
    _updateTask(
      task.id,
      (t) => t.copyWith(filePath: mp4, format: 'MP4'),
      persist: true,
    );
  }

  Future<void> _downloadHlsStream(DownloadTask task) async {
    _cancelledIds.remove(task.id);
    var lastNotifyMs = 0;
    try {
      final finished = await _hls.download(
        url: task.url,
        savePath: task.filePath,
        isCancelled: () => _cancelledIds.contains(task.id),
        bytesPerSecond: downloadSpeedLimitBps,
        onProgress: (received, total) {
          final nowMs = DateTime.now().millisecondsSinceEpoch;
          if (nowMs - lastNotifyMs < 300 && received < total) return;
          lastNotifyMs = nowMs;
          final progress = total > 0 ? (received / total).clamp(0.0, 1.0) : 0.0;
          _updateTask(
            task.id,
            (t) => t.copyWith(
              downloadedBytes: received,
              totalBytes: total > 0 ? total : received,
              progress: progress,
              status: DownloadStatus.downloading,
            ),
            persist: false,
          );
        },
      );

      if (!finished) {
        _updateTask(
          task.id,
          (t) => t.copyWith(
            status: DownloadStatus.paused,
            errorMessage: 'Cancelled',
          ),
          persist: true,
        );
        return;
      }

      final file = File(task.filePath);
      final actualSize = await file.exists() ? await file.length() : 0;
      _updateTask(
        task.id,
        (t) => t.copyWith(
          totalBytes: actualSize > 0 ? actualSize : t.totalBytes,
          downloadedBytes: actualSize > 0 ? actualSize : t.downloadedBytes,
          progress: 1.0,
          status: DownloadStatus.completed,
        ),
        persist: true,
      );
      await _tryRemuxToMp4(task);
      await _tryTrim(task);
    } catch (e) {
      _updateTask(
        task.id,
        (t) => t.copyWith(
          status: DownloadStatus.failed,
          errorMessage: _shortError(e),
        ),
        persist: true,
      );
    } finally {
      _cancelledIds.remove(task.id);
    }
  }

  Future<void> _downloadToFile(
    String taskId,
    String url,
    String savePath,
    Map<String, String> headers,
    double startFraction,
    double span,
  ) async {
    final response = await _dio.get<ResponseBody>(
      url,
      options: Options(
        responseType: ResponseType.stream,
        headers: headers.isEmpty ? null : headers,
      ),
    );
    final total =
        int.tryParse(
          response.headers.value(HttpHeaders.contentLengthHeader) ?? '',
        ) ??
        0;
    final file = File(savePath);
    await file.parent.create(recursive: true);
    final sink = file.openWrite();
    var received = 0;
    var lastNotifyMs = 0;
    try {
      await for (final chunk in response.data!.stream) {
        if (_cancelledIds.contains(taskId)) {
          throw const _DownloadCancelled();
        }
        sink.add(chunk);
        received += chunk.length;
        final nowMs = DateTime.now().millisecondsSinceEpoch;
        if (nowMs - lastNotifyMs > 250) {
          lastNotifyMs = nowMs;
          final frac = total > 0 ? (received / total).clamp(0.0, 1.0) : 0.0;
          _updateTask(
            taskId,
            (t) => t.copyWith(
              status: DownloadStatus.downloading,
              downloadedBytes: received,
              progress: startFraction + frac * span,
            ),
            persist: false,
          );
        }
      }
      await sink.flush();
    } finally {
      await sink.close();
    }
  }

  Future<void> _downloadMergedStream(DownloadTask task) async {
    _cancelledIds.remove(task.id);
    final videoTmp = '${task.filePath}.video.mp4';
    final audioTmp = '${task.filePath}.audio.m4a';
    try {
      final cookie = await _browserCookieHeader(task.url);
      final headers = <String, String>{
        if (cookie != null && cookie.isNotEmpty) 'Cookie': cookie,
      };
      await _downloadToFile(task.id, task.url, videoTmp, headers, 0.0, 0.7);
      await _downloadToFile(
        task.id,
        task.audioUrl!,
        audioTmp,
        headers,
        0.7,
        0.3,
      );
      _updateTask(
        task.id,
        (t) => t.copyWith(status: DownloadStatus.downloading, progress: 0.95),
        persist: false,
      );
      final ok = await _converter.mergeAudioVideo(
        videoTmp,
        audioTmp,
        task.filePath,
      );
      if (!ok) {
        throw Exception(
          'Could not merge video and audio. Try another quality.',
        );
      }
      final file = File(task.filePath);
      final actualSize = await file.exists() ? await file.length() : 0;
      _updateTask(
        task.id,
        (t) => t.copyWith(
          totalBytes: actualSize > 0 ? actualSize : t.totalBytes,
          downloadedBytes: actualSize > 0 ? actualSize : t.downloadedBytes,
          progress: 1.0,
          status: DownloadStatus.completed,
        ),
        persist: true,
      );
      await _tryTrim(task);
    } on _DownloadCancelled {
      _updateTask(
        task.id,
        (t) => t.copyWith(
          status: DownloadStatus.paused,
          errorMessage: 'Cancelled',
        ),
        persist: true,
      );
    } catch (e) {
      _updateTask(
        task.id,
        (t) => t.copyWith(
          status: DownloadStatus.failed,
          errorMessage: _shortError(e),
        ),
        persist: true,
      );
    } finally {
      _cancelledIds.remove(task.id);
      for (final p in [videoTmp, audioTmp]) {
        try {
          final f = File(p);
          if (await f.exists()) await f.delete();
        } catch (_) {}
      }
    }
  }

  Future<void> _downloadDashStream(DownloadTask task) async {
    _cancelledIds.remove(task.id);
    try {
      _updateTask(
        task.id,
        (t) => t.copyWith(status: DownloadStatus.downloading, progress: 0.0),
        persist: false,
      );
      final cookie = await _browserCookieHeader(task.url);
      final ok = await _converter.downloadDashToMp4(
        task.url,
        task.filePath,
        userAgent: 'Mozilla/5.0 (Linux; Android 13) AppleWebKit/537.36 (KHTML, like Gecko) Chrome/126.0.0.0 Mobile Safari/537.36',
        cookieHeader: cookie,
      );
      if (_cancelledIds.contains(task.id)) {
        try {
          final f = File(task.filePath);
          if (await f.exists()) await f.delete();
        } catch (_) {}
        _updateTask(
          task.id,
          (t) => t.copyWith(
            status: DownloadStatus.paused,
            errorMessage: 'Cancelled',
          ),
          persist: true,
        );
        return;
      }
      if (!ok) {
        throw Exception(
          'DASH download failed. Try the browser download button on the page.',
        );
      }
      final file = File(task.filePath);
      final actualSize = await file.exists() ? await file.length() : 0;
      _updateTask(
        task.id,
        (t) => t.copyWith(
          totalBytes: actualSize > 0 ? actualSize : t.totalBytes,
          downloadedBytes: actualSize > 0 ? actualSize : t.downloadedBytes,
          progress: 1.0,
          status: DownloadStatus.completed,
        ),
        persist: true,
      );
      await _tryTrim(task);
    } catch (e) {
      _updateTask(
        task.id,
        (t) => t.copyWith(
          status: DownloadStatus.failed,
          errorMessage: _shortError(e),
        ),
        persist: true,
      );
    } finally {
      _cancelledIds.remove(task.id);
    }
  }

  Future<void> _downloadDirectFile(DownloadTask task, String sourceUrl) async {
    final cancelToken = CancelToken();
    _cancelTokens[task.id] = cancelToken;
    int lastNotifyMs = 0;

    try {
      final directCookie = await _browserCookieHeader(sourceUrl);
      await _dio.download(
        sourceUrl,
        task.filePath,
        cancelToken: cancelToken,
        options: Options(
          headers: {
            if (directCookie != null && directCookie.isNotEmpty)
              'Cookie': directCookie,
          },
        ),
        onReceiveProgress: (received, total) {
          final nowMs = DateTime.now().millisecondsSinceEpoch;
          if (nowMs - lastNotifyMs < 250 && received != total) return;
          lastNotifyMs = nowMs;

          final progress = total > 0 ? (received / total).clamp(0.0, 1.0) : 0.0;
          _updateTask(
            task.id,
            (t) => t.copyWith(
              downloadedBytes: received,
              totalBytes: total > 0 ? total : received,
              progress: progress,
              status: DownloadStatus.downloading,
            ),
            persist: false,
          );
        },
      );

      final file = File(task.filePath);
      final actualSize = await file.exists() ? await file.length() : 0;
      _updateTask(
        task.id,
        (t) => t.copyWith(
          totalBytes: actualSize > 0 ? actualSize : t.totalBytes,
          downloadedBytes: actualSize > 0 ? actualSize : t.downloadedBytes,
          progress: 1.0,
          status: DownloadStatus.completed,
        ),
        persist: true,
      );
      await _tryTrim(task);
    } on DioException catch (e) {
      if (CancelToken.isCancel(e)) {
        _updateTask(
          task.id,
          (t) => t.copyWith(
            status: DownloadStatus.paused,
            errorMessage: 'Cancelled',
          ),
          persist: true,
        );
      } else {
        _updateTask(
          task.id,
          (t) => t.copyWith(
            status: DownloadStatus.failed,
            errorMessage: _shortError(e),
          ),
          persist: true,
        );
      }
    } catch (e) {
      _updateTask(
        task.id,
        (t) => t.copyWith(
          status: DownloadStatus.failed,
          errorMessage: _shortError(e),
        ),
        persist: true,
      );
    } finally {
      _cancelTokens.remove(task.id);
    }
  }

  String _shortError(Object e) {
    var text = e.toString();
    text = text.replaceFirst('Exception: ', '');
    if (text.length > 180) text = '${text.substring(0, 180)}…';
    return text;
  }

  Future<void> _downloadViaBackend(DownloadTask task) async {
    try {
      final startRes = await _dio.post(
        '$backendServerUrl/api/download/start',
        data: {
          'url': task.url,
          'title': task.title,
          'quality': task.quality,
          'format': task.format,
        },
      );
      final data = startRes.data as Map<String, dynamic>;
      final jobId = data['jobId']?.toString();
      if (jobId == null || jobId.isEmpty) {
        throw Exception('Invalid server jobId');
      }

      for (int i = 0; i < 300; i++) {
        if (_cancelledIds.contains(task.id)) {
          _updateTask(
            task.id,
            (t) => t.copyWith(
              status: DownloadStatus.paused,
              errorMessage: 'Cancelled',
            ),
            persist: true,
          );
          return;
        }
        await Future.delayed(const Duration(seconds: 2));
        final statusRes = await _dio.get(
          '$backendServerUrl/api/download/status/$jobId',
        );
        final statusData = statusRes.data as Map<String, dynamic>;
        final st = statusData['status']?.toString() ?? '';
        final pct =
            ((statusData['progress'] as num?)?.toDouble() ?? 0.0) / 100.0;

        if (st == 'completed') {
          await _downloadDirectFile(
            task,
            '$backendServerUrl/api/download/file/$jobId',
          );
          return;
        }
        if (st == 'failed') {
          throw Exception(
            statusData['error']?.toString() ?? 'Server extraction failed',
          );
        }
        _updateTask(
          task.id,
          (t) => t.copyWith(
            progress: pct.clamp(0.0, 0.95),
            status: DownloadStatus.downloading,
          ),
          persist: false,
        );
      }
      throw Exception('Server download timed out');
    } catch (e) {
      _updateTask(
        task.id,
        (t) => t.copyWith(
          status: DownloadStatus.failed,
          errorMessage: _shortError(e),
        ),
        persist: true,
      );
    }
  }

  void cancelDownload(String id) {
    _cancelledIds.add(id);
    _cancelTokens[id]?.cancel('Cancelled by user');
  }

  Future<void> retryDownload(String id) async {
    final idx = downloads.indexWhere((d) => d.id == id);
    if (idx < 0) return;
    final old = downloads[idx];
    downloads.removeAt(idx);
    await _saveList(_kDownloads, downloads, (d) => d.toJson());
    notifyListeners();

    if (old.source.startsWith('youtube')) {
      await startYoutubeDownload(
        title: old.title,
        url: old.url,
        streamTag: old.streamTag,
        qualityLabel: old.quality,
        formatExt: old.format.toLowerCase(),
        expectedBytes: old.totalBytes,
        thumbnailAsset: old.thumbnailAsset,
        durationSec: old.durationSec,
        isPrivate: old.isPrivate,
        hls: old.source == 'youtube_hls',
      );
    } else {
      await startDownload(
        title: old.title,
        url: old.url,
        thumbnailAsset: old.thumbnailAsset,
        quality: old.quality,
        format: old.format,
        durationSec: old.durationSec,
        isPrivate: old.isPrivate,
      );
    }
  }

  void togglePrivateVault(String id) {
    _updateTask(id, (t) => t.copyWith(isPrivate: !t.isPrivate), persist: true);
  }

  /// Moves a download to Trash. The file is kept so it can be restored.
  Future<void> deleteDownload(String id) async {
    final idx = downloads.indexWhere((d) => d.id == id);
    if (idx < 0) return;
    _cancelledIds.add(id);
    _cancelTokens[id]?.cancel();
    final task = downloads.removeAt(idx);
    if (task.status == DownloadStatus.completed) {
      trash.insert(0, task);
    } else {
      final file = File(task.filePath);
      if (await file.exists()) {
        await file.delete();
      }
    }
    await _saveList(_kDownloads, downloads, (d) => d.toJson());
    await _saveList(_kTrash, trash, (d) => d.toJson());
    notifyListeners();
  }

  Future<void> restoreDownload(String id) async {
    final idx = trash.indexWhere((d) => d.id == id);
    if (idx < 0) return;
    final task = trash.removeAt(idx);
    final file = File(task.filePath);
    final exists = await file.exists();
    downloads.insert(
      0,
      task.copyWith(
        status: exists ? DownloadStatus.completed : DownloadStatus.failed,
        errorMessage: exists
            ? null
            : 'File was removed from the device. Retry to download again.',
      ),
    );
    await _saveList(_kDownloads, downloads, (d) => d.toJson());
    await _saveList(_kTrash, trash, (d) => d.toJson());
    notifyListeners();
  }

  Future<void> deleteFromTrash(String id) async {
    final idx = trash.indexWhere((d) => d.id == id);
    if (idx < 0) return;
    final task = trash.removeAt(idx);
    final file = File(task.filePath);
    if (await file.exists()) {
      await file.delete();
    }
    await _saveList(_kTrash, trash, (d) => d.toJson());
    notifyListeners();
  }

  Future<void> emptyTrash() async {
    for (final task in trash) {
      final file = File(task.filePath);
      if (await file.exists()) {
        await file.delete();
      }
    }
    trash.clear();
    await _saveList(_kTrash, trash, (d) => d.toJson());
    notifyListeners();
  }

  Future<void> _initNotifications() async {
    try {
      await _notifications.initialize(
        settings: const InitializationSettings(
          android: AndroidInitializationSettings('@mipmap/ic_launcher'),
        ),
      );
      _notificationsReady = true;
    } catch (_) {
      _notificationsReady = false;
    }
  }

  bool _notificationPermissionAsked = false;

  /// Asked once, the first time the user starts a download — never on app
  /// launch (a startup permission dialog used to hold the splash screen).
  Future<void> ensureNotificationPermission() async {
    if (_notificationPermissionAsked || !_notificationsReady) return;
    _notificationPermissionAsked = true;
    try {
      final androidImpl = _notifications
          .resolvePlatformSpecificImplementation<
            AndroidFlutterLocalNotificationsPlugin
          >();
      await androidImpl?.requestNotificationsPermission();
    } catch (_) {}
  }

  Future<void> _showDownloadCompleteNotification(DownloadTask task) async {
    if (!_notificationsReady || !notifyComplete) return;
    try {
      await _notifications.show(
        id: task.id.hashCode & 0x7fffffff,
        title: tr('Download complete', 'ডাউনলোড সম্পূর্ণ'),
        body: task.title,
        notificationDetails: NotificationDetails(
          android: AndroidNotificationDetails(
            'rjvibe_downloads',
            'Downloads',
            channelDescription: 'Download completion alerts',
            importance: Importance.high,
            priority: Priority.high,
          ),
        ),
      );
    } catch (_) {}
  }

  /// Keeps the native foreground download service in sync: starts it
  /// while anything is downloading/queued so downloads continue with the
  /// app in the background, updates its progress notification, and stops
  /// it when the queue empties. Best-effort (missing plugin in tests).
  Future<void> _syncDownloadService() async {
    try {
      final active = downloads
          .where(
            (d) =>
                d.status == DownloadStatus.downloading ||
                d.status == DownloadStatus.queued,
          )
          .toList();
      if (active.isEmpty) {
        if (_dlServiceRunning) {
          _dlServiceRunning = false;
          await _dlServiceChannel.invokeMethod<dynamic>('stop');
        }
        return;
      }
      final first = active.first;
      final pct = first.progress > 0 ? (first.progress * 100).round() : -1;
      final nowMs = DateTime.now().millisecondsSinceEpoch;
      if (!_dlServiceRunning) {
        _dlServiceRunning = true;
        _lastServiceSyncMs = nowMs;
        await _dlServiceChannel.invokeMethod<dynamic>('start', {
          'title': 'RJFlix downloading',
          'text': first.title,
          'progress': pct,
        });
      } else if (nowMs - _lastServiceSyncMs > 1000) {
        _lastServiceSyncMs = nowMs;
        await _dlServiceChannel.invokeMethod<dynamic>('update', {
          'title': 'RJFlix downloading',
          'text': first.title,
          'progress': pct,
        });
      }
    } catch (_) {}
  }

  Future<bool> isAllFilesAccessGranted() async {
    try {
      return await _storageChannel.invokeMethod<bool>('isAllFilesGranted') ??
          false;
    } catch (_) {
      return false;
    }
  }

  Future<void> openAllFilesAccessSettings() async {
    try {
      await _storageChannel.invokeMethod<dynamic>('openAllFilesSettings');
    } catch (_) {}
  }

  /// Asks Android (AlarmManager) to wake the app at the scheduled time;
  /// a boot receiver re-arms alarms for queued tasks after a reboot.
  Future<void> _scheduleNativeAlarm(DownloadTask task) async {
    if (task.scheduledAtMs <= 0) return;
    try {
      await _dlServiceChannel.invokeMethod<dynamic>('scheduleAlarm', {
        'id': task.id,
        'at': task.scheduledAtMs,
      });
    } catch (_) {}
  }

  void _launchTask(DownloadTask task) {
    switch (task.source) {
      case 'youtube':
      case 'youtube_hls':
        unawaited(_downloadYoutubeStream(task));
        break;
      case 'hls':
        unawaited(_downloadHlsStream(task));
        break;
      case 'dash':
        unawaited(_downloadDashStream(task));
        break;
      case 'merged':
        unawaited(_downloadMergedStream(task));
        break;
      case 'backend':
        unawaited(_downloadViaBackend(task));
        break;
      default:
        unawaited(_downloadDirectFile(task, task.url));
    }
  }

  /// Starts queued downloads while there is a free slot
  /// (maxConcurrentDownloads setting).
  void _pumpQueue() {
    int running() =>
        downloads.where((d) => d.status == DownloadStatus.downloading).length;
    while (running() < maxConcurrentDownloads) {
      final nowMs = DateTime.now().millisecondsSinceEpoch;
      DownloadTask? next;
      for (final t in downloads) {
        if (t.status == DownloadStatus.queued &&
            (t.scheduledAtMs == 0 || t.scheduledAtMs <= nowMs)) {
          next = t;
          break;
        }
      }
      if (next == null) return;
      _updateTask(
        next.id,
        (t) => t.copyWith(status: DownloadStatus.downloading),
        persist: true,
      );
      _launchTask(next);
    }
  }

  void _updateTask(
    String id,
    DownloadTask Function(DownloadTask) updater, {
    required bool persist,
  }) {
    final idx = downloads.indexWhere((d) => d.id == id);
    if (idx < 0) return;
    final previousStatus = downloads[idx].status;
    downloads[idx] = updater(downloads[idx]);
    if (previousStatus != DownloadStatus.completed &&
        downloads[idx].status == DownloadStatus.completed) {
      unawaited(_showDownloadCompleteNotification(downloads[idx]));
    }
    if (previousStatus == DownloadStatus.downloading &&
        (downloads[idx].status == DownloadStatus.completed ||
            downloads[idx].status == DownloadStatus.failed ||
            downloads[idx].status == DownloadStatus.paused)) {
      _pumpQueue();
    }
    unawaited(_syncDownloadService());
    if (persist) {
      _saveList(_kDownloads, downloads, (d) => d.toJson());
    }
    // Progress ticks change every few hundred ms; rebuilding the whole UI
    // that often makes scrolling janky, so non-essential updates are
    // coalesced.
    final nowMs = DateTime.now().millisecondsSinceEpoch;
    final statusChanged = previousStatus != downloads[idx].status;
    if (persist || statusChanged || nowMs - _lastProgressNotifyMs >= 350) {
      _lastProgressNotifyMs = nowMs;
      notifyListeners();
    }
  }

  String _nowStamp() {
    final now = DateTime.now();
    final m = now.month.toString().padLeft(2, '0');
    final d = now.day.toString().padLeft(2, '0');
    final h = now.hour.toString().padLeft(2, '0');
    final min = now.minute.toString().padLeft(2, '0');
    return '${now.year}-$m-$d $h:$min';
  }

  @override
  void dispose() {
    _scheduleTimer?.cancel();
    _youtube.dispose();
    super.dispose();
  }
}

class AppStateScope extends InheritedNotifier<AppState> {
  const AppStateScope({
    super.key,
    required AppState appState,
    required super.child,
  }) : super(notifier: appState);

  static AppState of(BuildContext context) {
    final scope = context.dependOnInheritedWidgetOfExactType<AppStateScope>();
    assert(scope != null, 'AppStateScope not found in widget tree');
    return scope!.notifier!;
  }
}
