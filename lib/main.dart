import 'dart:async';
import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:receive_sharing_intent/receive_sharing_intent.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'models/app_models.dart';
import 'widgets/download_sheet.dart';
import 'widgets/mini_player.dart';
import 'widgets/overlay_player.dart';

import 'screens/adult_folder_screen.dart';
import 'screens/browser_screen.dart';
import 'screens/downloads_screen.dart';
import 'screens/home_screen.dart';import 'screens/private_vault_screen.dart';
import 'screens/profile_screen.dart';
import 'screens/settings_screen.dart';
import 'screens/splash_screen.dart';
import 'screens/status_saver_screen.dart';
import 'screens/tools_screen.dart';
import 'screens/sub_screens.dart';
import 'screens/video_player_screen.dart';
import 'state/app_state.dart';

void main() {
  WidgetsFlutterBinding.ensureInitialized();
  runApp(const RJVibeApp());
}

/// Entry point for the floating overlay player window
/// (system_alert_window spawns a second Flutter engine for it).
@pragma('vm:entry-point')
void overlayMain() {
  WidgetsFlutterBinding.ensureInitialized();
  runApp(
    const MaterialApp(
      debugShowCheckedModeBanner: false,
      home: OverlayPlayerScreen(),
    ),
  );
}

class RJVibeApp extends StatefulWidget {
  const RJVibeApp({super.key});

  @override
  State<RJVibeApp> createState() => _RJVibeAppState();
}

class _RJVibeAppState extends State<RJVibeApp> with WidgetsBindingObserver {
  final AppState _appState = AppState();
  final GlobalKey<NavigatorState> _navigatorKey = GlobalKey<NavigatorState>();
  StreamSubscription<List<SharedMediaFile>>? _shareSub;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _initShareHandling();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      Future.delayed(const Duration(milliseconds: 900), _checkOverlayExpand);
    });
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState lifecycle) {
    if (lifecycle == AppLifecycleState.resumed) {
      _checkOverlayExpand();
    }
  }

  /// When the floating overlay player expands, it leaves a pending
  /// request here; on resume we open that video in the full player.
  Future<void> _checkOverlayExpand() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final raw = prefs.getString('rjvibe_overlay_expand');
      if (raw == null || raw.isEmpty) return;
      await prefs.remove('rjvibe_overlay_expand');
      final data = jsonDecode(raw) as Map<String, dynamic>;
      final url = data['url']?.toString() ?? '';
      if (url.isEmpty) return;
      final pos = (data['pos'] as num?)?.toInt() ?? 0;
      if (pos > 0) _appState.savePlaybackPosition(url, pos);
      await Future.delayed(const Duration(milliseconds: 300));
      final ctx = _navigatorKey.currentContext;
      if (ctx == null || !mounted) return;
      Navigator.of(ctx).pushNamed(
        '/player',
        arguments: PlayerRouteArgs(
          title: data['title']?.toString() ?? '',
          url: url,
          isLocalFile: data['isLocal'] == true,
        ),
      );
    } catch (_) {}
  }

  void _initShareHandling() {
    try {
      ReceiveSharingIntent.instance
          .getInitialMedia()
          .then((media) {
            if (media.isNotEmpty) _handleSharedMedia(media);
          })
          .catchError((Object _) {});
      _shareSub = ReceiveSharingIntent.instance.getMediaStream().listen((
        media,
      ) {
        if (media.isNotEmpty) _handleSharedMedia(media);
      }, onError: (Object _) {});
    } catch (_) {}
  }

  void _handleSharedMedia(List<SharedMediaFile> media) {
    final ctx = _navigatorKey.currentContext;
    if (ctx == null) return;
    final state = AppStateScope.of(ctx);
    for (final m in media) {
      if (m.type == SharedMediaType.text) {
        final match = RegExp(r'https?://[^\s]+').firstMatch(m.path);
        if (match != null) {
          showDownloadOptionsSheet(
            ctx,
            title: state.tr('Shared link', 'শেয়ার করা লিংক'),
            url: match.group(0)!,
          );
          return;
        }
      }
      if ((m.type == SharedMediaType.video ||
              m.type == SharedMediaType.image) &&
          m.path.isNotEmpty) {
        Navigator.of(ctx).pushNamed(
          '/player',
          arguments: PlayerRouteArgs(
            title: state.tr('Shared media', 'শেয়ার করা মিডিয়া'),
            url: m.path,
            isLocalFile: true,
          ),
        );
        return;
      }
    }
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _shareSub?.cancel();
    _appState.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return AppStateScope(
      appState: _appState,
      child: MaterialApp(
        navigatorKey: _navigatorKey,
        title: 'RJ Video',
        debugShowCheckedModeBanner: false,
        theme: ThemeData(
          brightness: Brightness.dark,
          scaffoldBackgroundColor: const Color(0xFF131317),
          primaryColor: const Color(0xFFEF4444),
          colorScheme: const ColorScheme.dark(
            primary: Color(0xFFEF4444),
            surface: Color(0xFF131317),
            surfaceContainer: Color(0xFF1F1F24),
            onSurface: Colors.white,
          ),
          // System font: no runtime font download on launch.
          textTheme: ThemeData.dark().textTheme,
          useMaterial3: true,
        ),
        initialRoute: '/',
        routes: {
          '/': (context) => const SplashScreen(),
          '/main': (context) => const MainNavigationShell(),
          '/player': (context) => const VideoPlayerScreen(),
          '/tools': (context) => const ToolsScreen(),
          '/vault': (context) => const PrivateVaultScreen(),
          '/status-saver': (context) => const StatusSaverScreen(),
          '/profile': (context) => const ProfileScreen(),
          '/download-settings': (context) => const DownloadSettingsScreen(),
          '/player-settings': (context) => const PlayerSettingsScreen(),
          '/notifications': (context) => const NotificationsScreen(),
          '/adblock-dns': (context) => const AdBlockDnsScreen(),
          '/site-directory': (context) => const SiteDirectoryScreen(),
          '/ai-models': (context) => const AIModelsDirectoryScreen(),
          '/adult-folder': (context) => const AdultFolderScreen(),
          '/trash': (context) => const TrashScreen(),
          '/how-to-download': (context) => const HowToDownloadScreen(),
        },
      ),
    );
  }
}

class MainNavigationShell extends StatefulWidget {
  const MainNavigationShell({super.key});

  @override
  State<MainNavigationShell> createState() => _MainNavigationShellState();
}

class _MainNavigationShellState extends State<MainNavigationShell> {
  static const List<Widget> _screens = [
    HomeScreen(),
    DownloadsScreen(),
    BrowserScreen(),
    SettingsScreen(),
  ];

  /// Tabs are built the first time they are opened. Building all four up
  /// front made the app feel heavy right after launch.
  final Set<int> _builtTabs = <int>{0};

  @override
  Widget build(BuildContext context) {
    final state = AppStateScope.of(context);
    final selectedIndex = state.currentTabIndex;
    _builtTabs.add(selectedIndex);

    return Scaffold(
      body: Stack(
        children: [
          IndexedStack(
            index: selectedIndex,
            children: [
              for (var i = 0; i < _screens.length; i++)
                if (_builtTabs.contains(i))
                  _screens[i]
                else
                  const SizedBox.shrink(),
            ],
          ),
          if (state.hasMiniPlayer)
            Positioned(
              bottom: 96,
              right: 12,
              child: MiniPlayer(
                key: ValueKey(state.miniPlayerUrl),
                title: state.miniPlayerTitle ?? '',
                url: state.miniPlayerUrl!,
                isLocalFile: state.miniPlayerIsLocal,
                positionMs: state.miniPlayerPositionMs,
              ),
            ),
          Positioned(
            bottom: 16,
            left: 16,
            right: 16,
            child: Container(
              height: 64,
              decoration: BoxDecoration(
                color: const Color(0xF21F1F24),
                borderRadius: BorderRadius.circular(32),
                border: Border.all(color: Colors.white10),
              ),
              child: Row(
                mainAxisAlignment: MainAxisAlignment.spaceAround,
                children: [
                  _navItem(
                    state,
                    Icons.home_rounded,
                    state.tr('Home', 'হোম'),
                    0,
                  ),
                  _navItem(
                    state,
                    Icons.download_rounded,
                    state.tr('My Files', 'ফাইল'),
                    1,
                    badgeCount: state.activeDownloadCount,
                  ),
                  _navItem(
                    state,
                    Icons.public_rounded,
                    state.tr('Browser', 'ব্রাউজার'),
                    2,
                  ),
                  _navItem(
                    state,
                    Icons.settings_rounded,
                    state.tr('Settings', 'সেটিংস'),
                    3,
                  ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _navItem(
    AppState state,
    IconData icon,
    String label,
    int index, {
    int badgeCount = 0,
  }) {
    final isSelected = state.currentTabIndex == index;
    return GestureDetector(
      onTap: () => state.setTab(index),
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
        decoration: BoxDecoration(
          color: isSelected ? const Color(0xFF39393D) : Colors.transparent,
          borderRadius: BorderRadius.circular(24),
        ),
        child: Stack(
          clipBehavior: Clip.none,
          children: [
            Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Icon(
                  icon,
                  color: isSelected ? const Color(0xFFEF4444) : Colors.grey,
                  size: 22,
                ),
                Text(
                  label,
                  style: TextStyle(
                    fontSize: 10,
                    color: isSelected ? Colors.white : Colors.grey,
                    fontWeight: isSelected
                        ? FontWeight.bold
                        : FontWeight.normal,
                  ),
                ),
              ],
            ),
            if (badgeCount > 0)
              Positioned(
                top: -4,
                right: -6,
                child: Container(
                  padding: const EdgeInsets.all(4),
                  decoration: const BoxDecoration(
                    color: Color(0xFFEF4444),
                    shape: BoxShape.circle,
                  ),
                  child: Text(
                    '$badgeCount',
                    style: const TextStyle(
                      fontSize: 9,
                      fontWeight: FontWeight.bold,
                      color: Colors.white,
                    ),
                  ),
                ),
              ),
          ],
        ),
      ),
    );
  }
}
