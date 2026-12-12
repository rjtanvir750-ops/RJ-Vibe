import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:path_provider/path_provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../data/seed_data.dart';
import '../models/app_models.dart';
import '../utils/formatters.dart';

enum DownloadStartOutcome {
  started,
  needsBrowserOrServer,
  alreadyActive,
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
  static const _kDnsId = 'rjv_dns_id';
  static const _kAdsBlocked = 'rjv_ads_blocked';
  static const _kVaultPin = 'rjv_vault_pin';
  static const _kDownloads = 'rjv_downloads';
  static const _kWatchLater = 'rjv_watch_later';
  static const _kHistory = 'rjv_browser_history';
  static const _kBookmarks = 'rjv_bookmarks';
  static const _kAccounts = 'rjv_site_accounts';

  SharedPreferences? _prefs;
  final Dio _dio = Dio(
    BaseOptions(
      connectTimeout: const Duration(seconds: 20),
      receiveTimeout: const Duration(minutes: 10),
      followRedirects: true,
    ),
  );
  final Map<String, CancelToken> _cancelTokens = {};
  bool _initialized = false;

  int _currentTabIndex = 0;
  String? _pendingBrowserUrl;

  String language = 'bn';
  String profileName = 'Tanvir Hossain';
  String profileEmail = 'tanvirhossianr@gmail.com';
  String preferredQuality = '1080p';
  String preferredFormat = 'MP4';
  bool downloadViaMobileData = true;
  String backendServerUrl = '';

  bool backgroundPlay = true;
  bool pipMode = true;
  bool doubleTapSkip = true;
  bool autoResume = true;
  int skipIntervalSec = 10;

  bool notifyProgress = true;
  bool notifyComplete = true;

  String selectedDnsId = 'adguard';
  int adsBlockedCount = 0;
  String vaultPin = '';

  List<DownloadTask> downloads = [];
  List<WatchLaterItem> watchLater = [];
  List<BrowserEntry> browserHistory = [];
  List<BrowserEntry> bookmarks = [];
  List<SiteAccount> siteAccounts = List<SiteAccount>.from(defaultSiteAccounts);

  bool get isInitialized => _initialized;
  int get currentTabIndex => _currentTabIndex;
  String? get pendingBrowserUrl => _pendingBrowserUrl;
  bool get hasVaultPin => vaultPin.length == 4;
  bool get isAdBlockEnabled => selectedDnsId != 'off';

  String tr(String en, String bn) => language == 'bn' ? bn : en;

  int get activeDownloadCount =>
      downloads.where((d) => d.status == DownloadStatus.downloading || d.status == DownloadStatus.queued).length;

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

  Future<void> init() async {
    if (_initialized) return;
    _prefs = await SharedPreferences.getInstance();

    language = _prefs?.getString(_kLanguage) ?? 'bn';
    profileName = _prefs?.getString(_kProfileName) ?? 'Tanvir Hossain';
    profileEmail = _prefs?.getString(_kProfileEmail) ?? 'tanvirhossianr@gmail.com';
    preferredQuality = _prefs?.getString(_kPreferredQuality) ?? '1080p';
    preferredFormat = _prefs?.getString(_kPreferredFormat) ?? 'MP4';
    downloadViaMobileData = _prefs?.getBool(_kMobileData) ?? true;
    backendServerUrl = _prefs?.getString(_kBackendUrl) ?? '';

    backgroundPlay = _prefs?.getBool(_kBackgroundPlay) ?? true;
    pipMode = _prefs?.getBool(_kPipMode) ?? true;
    doubleTapSkip = _prefs?.getBool(_kDoubleTapSkip) ?? true;
    autoResume = _prefs?.getBool(_kAutoResume) ?? true;
    skipIntervalSec = _prefs?.getInt(_kSkipInterval) ?? 10;

    notifyProgress = _prefs?.getBool(_kNotifyProgress) ?? true;
    notifyComplete = _prefs?.getBool(_kNotifyComplete) ?? true;

    selectedDnsId = _prefs?.getString(_kDnsId) ?? 'adguard';
    adsBlockedCount = _prefs?.getInt(_kAdsBlocked) ?? 0;
    vaultPin = _prefs?.getString(_kVaultPin) ?? '';

    downloads = _decodeList(_kDownloads, DownloadTask.fromJson);
    watchLater = _decodeList(_kWatchLater, WatchLaterItem.fromJson);
    browserHistory = _decodeList(_kHistory, BrowserEntry.fromJson);
    bookmarks = _decodeList(_kBookmarks, BrowserEntry.fromJson);

    final savedAccounts = _decodeList(_kAccounts, SiteAccount.fromJson);
    if (savedAccounts.isNotEmpty) {
      siteAccounts = savedAccounts;
    }

    if (bookmarks.isEmpty) {
      bookmarks = const [
        BrowserEntry(url: 'https://www.youtube.com', title: 'YouTube', timestamp: 'Pinned'),
        BrowserEntry(url: 'https://archive.org/details/movies', title: 'Internet Archive Cinema', timestamp: 'Pinned'),
      ];
    }

    _initialized = true;
    notifyListeners();
  }

  List<T> _decodeList<T>(String key, T Function(Map<String, dynamic>) fromJson) {
    final raw = _prefs?.getString(key);
    if (raw == null || raw.isEmpty) return [];
    try {
      final decoded = jsonDecode(raw) as List<dynamic>;
      return decoded.map((e) => fromJson(Map<String, dynamic>.from(e as Map))).toList();
    } catch (_) {
      return [];
    }
  }

  Future<void> _saveList<T>(String key, List<T> items, Map<String, dynamic> Function(T) toJson) async {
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
    notifyListeners();
  }

  void updatePlayerSettings({
    bool? bgPlay,
    bool? pip,
    bool? dtSkip,
    bool? resume,
    int? skipSec,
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
    notifyListeners();
  }

  void updateNotifications({bool? progress, bool? complete}) {
    if (progress != null) {
      notifyProgress = progress;
      _prefs?.setBool(_kNotifyProgress, progress);
    }
    if (complete != null) {
      notifyComplete = complete;
      _prefs?.setBool(_kNotifyComplete, complete);
    }
    notifyListeners();
  }

  void setDnsProfile(String dnsId) {
    selectedDnsId = dnsId;
    _prefs?.setString(_kDnsId, dnsId);
    notifyListeners();
  }

  bool shouldBlockUrl(String url) {
    if (!isAdBlockEnabled) return false;
    final host = Uri.tryParse(url)?.host.toLowerCase() ?? '';
    if (host.isEmpty) return false;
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

  Future<DownloadStartOutcome> startDownload({
    required String title,
    required String url,
    String thumbnailAsset = thumbCinema,
    String? quality,
    String? format,
    int durationSec = 0,
    bool isPrivate = false,
  }) async {
    final cleanUrl = url.trim();
    if (cleanUrl.isEmpty) return DownloadStartOutcome.needsBrowserOrServer;

    final alreadyRunning = downloads.any(
      (d) => d.url == cleanUrl && (d.status == DownloadStatus.downloading || d.status == DownloadStatus.queued),
    );
    if (alreadyRunning) return DownloadStartOutcome.alreadyActive;

    final hasBackend = backendServerUrl.isNotEmpty;
    final direct = isDirectMediaUrl(cleanUrl);
    final isWebVideoPage = extractYouTubeId(cleanUrl) != null ||
        cleanUrl.contains('tiktok.com') ||
        cleanUrl.contains('facebook.com') ||
        cleanUrl.contains('instagram.com');

    if (isWebVideoPage && !direct && !hasBackend) {
      return DownloadStartOutcome.needsBrowserOrServer;
    }

    final chosenFormat = format ?? preferredFormat;
    final chosenQuality = quality ?? preferredQuality;
    final id = DateTime.now().millisecondsSinceEpoch.toString();

    final docsDir = await getApplicationDocumentsDirectory();
    final dlDir = Directory('${docsDir.path}/rjvibe_downloads');
    if (!await dlDir.exists()) {
      await dlDir.create(recursive: true);
    }

    final safeName = title
        .replaceAll(RegExp(r'[^\w\s-]+'), '')
        .trim()
        .replaceAll(RegExp(r'\s+'), '_');
    final baseName = safeName.isEmpty ? 'rjvibe_$id' : safeName;
    final ext = chosenFormat.toUpperCase() == 'MP3' ? 'mp3' : 'mp4';
    final savePath = '${dlDir.path}/${baseName}_$id.$ext';

    final task = DownloadTask(
      id: id,
      title: title.isEmpty ? 'Media_$id' : title,
      url: cleanUrl,
      filePath: savePath,
      thumbnailAsset: thumbnailAsset,
      quality: chosenQuality,
      format: chosenFormat,
      totalBytes: 0,
      downloadedBytes: 0,
      progress: 0,
      status: DownloadStatus.downloading,
      createdAt: _nowStamp(),
      isPrivate: isPrivate,
      durationSec: durationSec,
    );

    downloads.insert(0, task);
    await _saveList(_kDownloads, downloads, (d) => d.toJson());
    notifyListeners();

    if (!direct && hasBackend) {
      unawaited(_downloadViaBackend(task));
    } else {
      unawaited(_downloadDirectFile(task, cleanUrl));
    }
    return DownloadStartOutcome.started;
  }

  Future<void> _downloadDirectFile(DownloadTask task, String sourceUrl) async {
    final cancelToken = CancelToken();
    _cancelTokens[task.id] = cancelToken;
    int lastNotifyMs = 0;

    try {
      await _dio.download(
        sourceUrl,
        task.filePath,
        cancelToken: cancelToken,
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
    } on DioException catch (e) {
      if (CancelToken.isCancel(e)) {
        _updateTask(
          task.id,
          (t) => t.copyWith(status: DownloadStatus.paused, errorMessage: 'Cancelled'),
          persist: true,
        );
      } else {
        _updateTask(
          task.id,
          (t) => t.copyWith(
            status: DownloadStatus.failed,
            errorMessage: e.message ?? 'Download failed',
          ),
          persist: true,
        );
      }
    } catch (e) {
      _updateTask(
        task.id,
        (t) => t.copyWith(status: DownloadStatus.failed, errorMessage: e.toString()),
        persist: true,
      );
    } finally {
      _cancelTokens.remove(task.id);
    }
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

      for (int i = 0; i < 120; i++) {
        await Future.delayed(const Duration(seconds: 2));
        final statusRes = await _dio.get('$backendServerUrl/api/download/status/$jobId');
        final statusData = statusRes.data as Map<String, dynamic>;
        final st = statusData['status']?.toString() ?? '';
        final pct = ((statusData['progress'] as num?)?.toDouble() ?? 0.0) / 100.0;

        if (st == 'completed') {
          await _downloadDirectFile(task, '$backendServerUrl/api/download/file/$jobId');
          return;
        }
        if (st == 'failed') {
          throw Exception(statusData['error']?.toString() ?? 'Server extraction failed');
        }
        _updateTask(
          task.id,
          (t) => t.copyWith(progress: pct.clamp(0.0, 0.95), status: DownloadStatus.downloading),
          persist: false,
        );
      }
      throw Exception('Server download timed out');
    } catch (e) {
      _updateTask(
        task.id,
        (t) => t.copyWith(status: DownloadStatus.failed, errorMessage: e.toString()),
        persist: true,
      );
    }
  }

  void cancelDownload(String id) {
    _cancelTokens[id]?.cancel('Cancelled by user');
  }

  Future<void> retryDownload(String id) async {
    final idx = downloads.indexWhere((d) => d.id == id);
    if (idx < 0) return;
    final old = downloads[idx];
    downloads.removeAt(idx);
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

  void togglePrivateVault(String id) {
    _updateTask(id, (t) => t.copyWith(isPrivate: !t.isPrivate), persist: true);
  }

  Future<void> deleteDownload(String id) async {
    _cancelTokens[id]?.cancel();
    final idx = downloads.indexWhere((d) => d.id == id);
    if (idx >= 0) {
      final path = downloads[idx].filePath;
      if (path.isNotEmpty) {
        final file = File(path);
        if (await file.exists()) {
          await file.delete();
        }
      }
      downloads.removeAt(idx);
      await _saveList(_kDownloads, downloads, (d) => d.toJson());
      notifyListeners();
    }
  }

  void _updateTask(
    String id,
    DownloadTask Function(DownloadTask) updater, {
    required bool persist,
  }) {
    final idx = downloads.indexWhere((d) => d.id == id);
    if (idx < 0) return;
    downloads[idx] = updater(downloads[idx]);
    if (persist) {
      _saveList(_kDownloads, downloads, (d) => d.toJson());
    }
    notifyListeners();
  }

  String _nowStamp() {
    final now = DateTime.now();
    final m = now.month.toString().padLeft(2, '0');
    final d = now.day.toString().padLeft(2, '0');
    final h = now.hour.toString().padLeft(2, '0');
    final min = now.minute.toString().padLeft(2, '0');
    return '${now.year}-$m-$d $h:$min';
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
