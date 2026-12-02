import 'dart:io' show Platform;
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:just_audio_background/just_audio_background.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'core/network/api_client.dart';
import 'core/network/connectivity_service.dart';
import 'core/theme/app_theme.dart';
import 'widgets/ui_kit.dart' show artBaseUrl;
import 'data/app_database.dart';
import 'features/auth/data/auth_repository.dart';
import 'features/auth/viewmodel/auth_viewmodel.dart';
import 'features/sync/data/sync_service.dart';
import 'player/player_controller.dart';
import 'screens/home_screen.dart';
import 'screens/splash_screen.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  await JustAudioBackground.init(
    androidNotificationChannelId: 'com.nhom17.music_app.channel.audio',
    androidNotificationChannelName: 'Phat nhac',
    androidNotificationOngoing: true,
  );
  final player = PlayerController();
  await player.initSession();
  await player.loadPrefs();
  final prefs = await SharedPreferences.getInstance();
  final savedJwt = prefs.getString('jwt');
  final savedEmail = (savedJwt != null && savedJwt.isNotEmpty) ? prefs.getString('email') : null;
  final savedServerUrl = prefs.getString('server_url');
  await AppDatabase().switchAccount(savedEmail);
  runApp(MusicApp(player: player, initialBaseUrl: savedServerUrl));
}

class MusicApp extends StatefulWidget {
  final PlayerController? player;
  final String? initialBaseUrl;
  const MusicApp({super.key, this.player, this.initialBaseUrl});
  @override
  State<MusicApp> createState() => _MusicAppState();
}

class _MusicAppState extends State<MusicApp> {
  bool _dark = true;
  late final PlayerController _player;
  late final ApiClient _api;
  late final AuthViewModel _auth;
  late final ConnectivityService _connectivity;
  late final SyncService _sync;

  // ThemeData dựng 1 lần thay vì mỗi lần build.
  final ThemeData _darkTheme = AppTheme.dark();
  final ThemeData _lightTheme = AppTheme.light();

  @override
  void initState() {
    super.initState();
    _loadThemePref(); // Khôi phục giao diện đã lưu
    _player = widget.player ?? PlayerController();
    // Base URL của Backend Spring Boot (UC 8.x).
    // Mặc định trỏ về server Cloud trên Render; có thể ghi đè bằng --dart-define=API_BASE_URL=...
    // hoặc đổi trong tab Cá nhân -> Địa chỉ Server.
    String defaultBaseUrl() {
      const fromEnv = String.fromEnvironment('API_BASE_URL');
      if (fromEnv.isNotEmpty) return fromEnv;
      final saved = widget.initialBaseUrl?.trim();
      if (saved != null &&
          saved.isNotEmpty &&
          (!kReleaseMode || saved.startsWith('https://'))) {
        return saved;
      }
      return 'https://wavebox-backend-5riw.onrender.com';
    }

    _api = ApiClient(baseUrl: defaultBaseUrl());
    artBaseUrl = _api.baseUrl;
    _connectivity = ConnectivityService();
    final db = AppDatabase();
    _auth = AuthViewModel(repo: AuthRepository(api: _api), db: db);
    _auth.loadSaved();
    _sync = SyncService(db: db, api: _api, connectivity: _connectivity);
    _sync.startAutoSync();
  }

  /// Đọc lại lựa chọn giao diện đã lưu từ SharedPreferences.
  Future<void> _loadThemePref() async {
    final prefs = await SharedPreferences.getInstance();
    final savedDark = prefs.getBool('dark_mode') ?? true;
    if (savedDark != _dark) {
      setState(() => _dark = savedDark);
    }
  }

  /// Chuyển đổi sáng/tối và lưu lại để lần sau mở app vẫn giữ.
  void _toggleTheme() async {
    setState(() => _dark = !_dark);
    final prefs = await SharedPreferences.getInstance();
    await prefs.setBool('dark_mode', _dark);
  }

  @override
  void dispose() {
    _sync.stop();
    _api.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return MultiProvider(
      providers: [
        ChangeNotifierProvider.value(value: _player),
        ChangeNotifierProvider.value(value: _auth),
        ChangeNotifierProvider.value(value: _connectivity),
        Provider.value(value: _api),
        Provider.value(value: _sync),
      ],
      child: MaterialApp(
        title: 'Wavebox — Nghe nhạc Online + Offline',
        debugShowCheckedModeBanner: false,
        themeMode: _dark ? ThemeMode.dark : ThemeMode.light,
        // ThemeData được dựng lại mỗi lần build là việc tốn kém không cần
        // thiết; cache lại theo chế độ sáng/tối.
        theme: _dark ? _darkTheme : _lightTheme,
        darkTheme: _darkTheme,
        home: SplashScreen(
          nextScreen: HomeScreen(
            dark: _dark,
            onToggleTheme: _toggleTheme,
          ),
        ),
      ),
    );
  }
}
