import 'dart:io';
import 'dart:math' as math;
import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';
import '../core/network/api_client.dart';
import '../core/network/connectivity_service.dart';
import '../core/theme/app_theme.dart';
import '../data/app_database.dart';
import '../features/auth/view/login_screen.dart';
import '../features/auth/viewmodel/auth_viewmodel.dart';
import '../features/library/data/song_repository.dart';
import '../features/sync/data/sync_service.dart';
import '../models/catalog.dart';
import '../models/song.dart';
import '../player/player_controller.dart';
import '../services/download_service.dart';
import '../services/library_service.dart';
import '../widgets/mini_player.dart';
import '../widgets/ui_kit.dart';
import 'admin_screen.dart';
import 'catalog_detail.dart';
import 'favorites_screen.dart';
import 'player_screen.dart';
import 'playlists_screen.dart';
import 'search_screen.dart';
import 'video_screen.dart';

class HomeScreen extends StatefulWidget {
  final bool dark;
  final VoidCallback? onToggleTheme;
  const HomeScreen({super.key, this.dark = true, this.onToggleTheme});
  @override
  State<HomeScreen> createState() => _HomeScreenState();
}

class _HomeScreenState extends State<HomeScreen> {
  int _nav = 0;
  final LibraryService _lib = LibraryService();
  final AppDatabase _db = AppDatabase();
  List<Song> _deviceSongs = [];
  List<Song> _picked = [];
  List<Song> _onlineSongs = [];
  List<Song> _downloadedSongs = [];
  Set<int> _favIds = {};
  List<Genre> _genres = [];
  int? _genreFilter;
  bool _loading = true;
  String _status = '';
  ConnectivityService? _conn;
  bool _lastOnline = true;
  int _suggestSeed = 0;
  final PageController _topHitsCtrl = PageController(viewportFraction: 0.88);
  final PageController _suggestCtrl = PageController(viewportFraction: 0.88);
  final PageController _recentCtrl = PageController(viewportFraction: 0.88);
  final PageController _newReleasesCtrl = PageController(viewportFraction: 0.88);

  // ---------------------------------------------------------------------------
  // Cache các Future cho FutureBuilder.
  //
  // `FutureBuilder(future: _db.getHistoryRows())` tạo một Future MỚI ở mỗi
  // lần build. FutureBuilder thấy future đổi nên huỷ đăng ký cũ và đăng ký
  // lại → mỗi lần rebuild lại query DB một vòng → rebuild tiếp → lặp vô hạn.
  // Giữ future trong state và chỉ làm mới khi dữ liệu thực sự đổi.
  // ---------------------------------------------------------------------------
  Future<List<Song>>? _downloadedSongsFuture;
  Future<List<Map<String, dynamic>>>? _historyFuture;
  Future<List<Song>>? _favoritesFuture;
  Future<List<Map<String, dynamic>>>? _downloadsFuture;

  /// Nạp lại các future liên quan tới lịch sử / yêu thích / tải về.
  void _refreshLists() {
    _downloadedSongsFuture = _db.getDownloadedSongs();
    _historyFuture = _db.getHistoryRows();
    _favoritesFuture = _db.getFavorites();
    _downloadsFuture = _db.getDownloads();
  }

  @override
  void initState() {
    super.initState();
    _refreshLists();
    DownloadService.changes.addListener(_onDownloadsChanged);
    _refresh();
    WidgetsBinding.instance.addPostFrameCallback((_) => _fetchOnline());
  }

  Future<void> _onDownloadsChanged() async {
    final downloaded = await _db.getDownloadedSongs();
    if (!mounted) return;
    setState(() {
      _downloadedSongs = downloaded;
      _refreshLists();
      _invalidateLists();
    });
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final conn = context.read<ConnectivityService>();
    if (_conn != conn) {
      _conn?.removeListener(_onConnectivityChanged);
      _conn = conn;
      _lastOnline = conn.isOnline;
      conn.addListener(_onConnectivityChanged);
    }
  }

  @override
  void dispose() {
    DownloadService.changes.removeListener(_onDownloadsChanged);
    _conn?.removeListener(_onConnectivityChanged);
    _topHitsCtrl.dispose();
    _suggestCtrl.dispose();
    _recentCtrl.dispose();
    _newReleasesCtrl.dispose();
    super.dispose();
  }

  void _onConnectivityChanged() {
    final nowOnline = _conn?.isOnline ?? false;
    if (nowOnline && !_lastOnline) {
      _fetchOnline();
    }
    _lastOnline = nowOnline;
    if (mounted) {
      setState(() {
        _invalidateLists();
      });
    }
  }

  int _genreIdFromString(dynamic rawGenre, int fallbackId) {
    if (rawGenre is num) return rawGenre.toInt();
    final name = rawGenre?.toString().trim().toLowerCase() ?? '';
    if (name.isNotEmpty) {
      for (final g in _genres) {
        if (g.name.toLowerCase() == name) return g.id;
      }
      if (name.contains('pop')) return 1;
      if (name.contains('ballad')) return 2;
      if (name.contains('edm')) return 3;
      if (name.contains('r&b')) return 4;
      if (name.contains('hip') || name.contains('rap')) return 5;
      if (name.contains('rock')) return 6;
      if (name.contains('acoustic')) return 7;
      if (name.contains('indie')) return 8;
    }
    return (fallbackId % 6) + 1;
  }

  Future<void> _fetchOnline() async {
    final online = _conn?.isOnline ?? context.read<ConnectivityService>().isOnline;
    if (!online) return;

    final downloaded = await _db.getDownloadedSongs();
    final downloadedIds = {for (final s in downloaded) s.id};

    final valid = <Song>[];
    var serverResponded = false;
    try {
      final api = context.read<ApiClient>();
      final repo = SongRepository(local: _lib, db: _db, api: api);
      final raw = await repo.fetchOnlineSongs();
      serverResponded = true;
      if (raw.isNotEmpty) {
        var i = 0;
        for (final e in raw) {
          if (e is! Map) continue;
          i++;
          final rawId = (e['id'] as num?)?.toInt();
          final id = rawId == null ? (910000 + i) : (rawId < 900000 ? 920000 + rawId : rawId);
          final stream = '${e['streamUrl'] ?? e['url'] ?? ''}';
          if (stream.isEmpty) continue;
          valid.add(Song(
            id: id,
            title: '${e['title'] ?? 'Bài online $i'}',
            artist: '${(e['artist'] is Map ? e['artist']['name'] : e['artist']) ?? 'Unknown Artist'}',
            album: '${(e['album'] is Map ? e['album']['title'] : e['album']) ?? 'Cloud'}',
            data: stream,            durationMs: (e['durationMs'] as num?)?.toInt() ?? 0,
            artUri: e['coverUrl'] as String?,
            isOnline: true,
            isDownloaded: downloadedIds.contains(id),
            fileSize: (e['fileSize'] as num?)?.toInt() ?? 0,
            genreId: _genreIdFromString(e['genreId'] ?? e['genre'], id),
            format: '${e['format'] ?? 'mp3'}',
          ));
        }
      }
    } catch (e) {
      debugPrint('[HomeScreen] _fetchOnline lỗi: $e');
    }

    if (serverResponded) {
      await _db.replaceOnlineSongsCache(valid);
    } else if (valid.isEmpty) {
      final cachedOnline = await _db.getOnlineCachedSongs();
      if (cachedOnline.isNotEmpty) {
        valid.addAll(cachedOnline.map(
          (s) => s.copyWith(isDownloaded: downloadedIds.contains(s.id)),
        ));
      } else {
        valid.addAll(LibraryService.sampleTracks.map(
          (s) => s.copyWith(isDownloaded: downloadedIds.contains(s.id)),
        ));
      }
      if (valid.isNotEmpty) {
        await _db.upsertSongsCache(valid);
      }
    }
    if (mounted) {
      setState(() {
        _downloadedSongs = downloaded;
        _onlineSongs = valid;
        _invalidateLists();
      });
    }
  }

  Future<void> _refresh({bool showLoader = true}) async {
    if (showLoader) {
      setState(() {
        _loading = true;
        _status = 'Đang quét thư viện...';
      });
    }
    await _db.seedGenresIfEmpty();
    final prefs = await SharedPreferences.getInstance();
    final hiddenPaths =
        (prefs.getStringList('hidden_local_paths') ?? const <String>[]).toSet();
    final rawSongs = await _lib.loadDeviceSongs();
    final songs =
        rawSongs.where((s) => !hiddenPaths.contains(s.data)).toList();
    final favs = await _db.getFavoriteIds();
    final genres = await _db.getGenres();
    final downloaded = await _db.getDownloadedSongs();
    await _db.upsertSongsCache(songs);
    if (!mounted) return;
    setState(() {
      _deviceSongs = songs;
      _downloadedSongs = downloaded;
      _favIds = favs;
      _genres = genres;
      _loading = false;
      _refreshLists();
      _invalidateLists();
      _status = songs.isEmpty
          ? 'Chưa thấy nhạc trên máy — thử "Chọn file" hoặc nghe nhạc trên Cloud.'
          : 'Tìm thấy ${songs.length} bài trên thiết bị';
    });
    await _fetchOnline();
  }

  // ---------------------------------------------------------------------------
  // Cache các danh sách được tính toán.
  //
  // Trước đây `_all`, `_filtered`, `_byArtist`, `_byAlbum` được tính lại ở
  // mỗi lần build (và `_byArtist`/`_byAlbum` duyệt toàn bộ thư viện mỗi
  // lần). Với thư viện lớn, mỗi lần vuốt/dổi tab là một lượt duyệt lại toàn
  // bộ → giật. Nay chỉ tính lại khi dữ liệu nguồn thực sự thay đổi.
  // ---------------------------------------------------------------------------

  List<Song>? _cAll;
  List<Song>? _cLocalOnly;
  List<Song>? _cOfflineSongs;
  List<Song>? _cFiltered;
  List<Song>? _cFilteredLocal;
  Map<String, List<Song>>? _cByArtist;
  Map<String, List<Song>>? _cByAlbum;

  void _invalidateLists() {
    _cAll = null;
    _cLocalOnly = null;
    _cOfflineSongs = null;
    _cFiltered = null;
    _cFilteredLocal = null;
    _cByArtist = null;
    _cByAlbum = null;
  }

  bool get _isOnline => _conn?.isOnline ?? true;

  List<Song> get _localOnly => _cLocalOnly ??= [..._picked, ..._deviceSongs];

  List<Song> get _offlineSongs {
    if (_cOfflineSongs != null) return _cOfflineSongs!;
    final ids = <int>{};
    final out = <Song>[];
    for (final s in [..._picked, ..._deviceSongs, ..._downloadedSongs]) {
      if (ids.add(s.id)) out.add(s);
    }
    return _cOfflineSongs = out;
  }

  List<Song> get _all {
    if (_cAll != null) return _cAll!;
    if (!_isOnline) {
      return _cAll = _offlineSongs;
    }
    // Khi online chỉ hiển thị nhạc Cloud (không trộn bài hát trong máy).
    return _cAll = List.of(_onlineSongs);
  }

  List<Song> get _filteredOnline => _genreFilter == null
      ? _onlineSongs
      : _onlineSongs.where((s) => s.genreId == _genreFilter).toList();

  List<Song> get _filtered {
    final cached = _cFiltered;
    if (cached != null) return cached;
    final source = _isOnline ? _all : _offlineSongs;
    final result = _genreFilter == null
        ? source
        : source.where((s) => s.genreId == _genreFilter).toList();
    _cFiltered = result;
    return result;
  }

  List<Song> get _filteredLocal {
    final cached = _cFilteredLocal;
    if (cached != null) return cached;
    final result = _genreFilter == null
        ? _localOnly
        : _localOnly.where((s) => s.genreId == _genreFilter).toList();
    _cFilteredLocal = result;
    return result;
  }

  Map<String, List<Song>> get _byArtist {
    if (_cByArtist != null) return _cByArtist!;
    final m = <String, List<Song>>{};
    for (final s in _all) {
      m.putIfAbsent(s.artist, () => []).add(s);
    }
    return _cByArtist = m;
  }

  Map<String, List<Song>> get _byAlbum {
    if (_cByAlbum != null) return _cByAlbum!;
    final m = <String, List<Song>>{};
    for (final s in _all) {
      m.putIfAbsent(s.album, () => []).add(s);
    }
    return _cByAlbum = m;
  }

  Future<void> _pickFiles({bool autoPlay = false}) async {
    final songs = await _lib.pickAudioFiles();
    if (songs.isNotEmpty) {
      await _db.upsertSongsCache(songs);
      if (!mounted) return;
      setState(() {
        _picked = [...songs, ..._picked];
        _invalidateLists();
      });
      if (autoPlay) {
        final queue = _filteredLocal.any((s) => s.id == songs.first.id)
            ? _filteredLocal
            : songs;
        final startIdx = queue.indexWhere((s) => s.id == songs.first.id);
        _playList(queue, startIdx < 0 ? 0 : startIdx);
      } else {
        ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(content: Text('Đã thêm ${songs.length} bài vào thư viện')));
      }
    }
  }

  Future<void> _toggleFav(Song s) async {
    final fav = !_favIds.contains(s.id);
    await _db.toggleFavorite(s, fav);
    if (!mounted) return;
    setState(() {
      if (fav) {
        _favIds.add(s.id);
      } else {
        _favIds.remove(s.id);
      }
    });
    _refreshLists();
  }

  Future<void> _openLogin() async {
    final wasLoggedIn = context.read<AuthViewModel>().isLoggedIn;
    await Navigator.push(
      context,
      MaterialPageRoute(builder: (_) => const LoginScreen()),
    );
    if (!mounted) return;
    final nowLoggedIn = context.read<AuthViewModel>().isLoggedIn;
    if (nowLoggedIn && !wasLoggedIn) {
      await context.read<SyncService>().restoreFromCloud();
    }
    if (mounted) await _refresh();
  }

  Future<void> _openServerSettings() async {
    final api = context.read<ApiClient>();
    final ctrl = TextEditingController(text: api.baseUrl);
    String? testMsg;
    bool? testOk;
    bool testing = false;

    String normalizeUrl(String raw) {
      var u = raw.trim();
      if (u.isEmpty) return api.baseUrl;
      if (!u.startsWith('http://') && !u.startsWith('https://')) {
        u = 'http://$u';
      }
      final uri = Uri.tryParse(u);
      if (uri != null && !uri.hasPort && !u.contains(':', 7)) {
        u = '$u:8080';
      }
      return u.endsWith('/') ? u.substring(0, u.length - 1) : u;
    }

    final saved = await showDialog<String>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setDialogState) => AlertDialog(
          title: const Text('Địa chỉ Server Backend'),
          content: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Text(
                  'Máy thật dùng IP LAN của máy tính (cùng Wi-Fi) hoặc 127.0.0.1 nếu cắm cáp USB + adb reverse.',
                  style: TextStyle(fontSize: 12),
                ),
                const SizedBox(height: 12),
                TextField(
                  controller: ctrl,
                  decoration: const InputDecoration(
                    labelText: 'Server URL',
                    hintText: 'http://192.168.0.100:8080',
                  ),
                ),
                const SizedBox(height: 10),
                Wrap(
                  spacing: 6,
                  runSpacing: 6,
                  children: [
                    ActionChip(
                      label: const Text('Tailscale 100.116.227.24'),
                      onPressed: () => ctrl.text = 'http://100.116.227.24:8080',
                    ),
                    ActionChip(
                      label: const Text('LAN 192.168.0.100'),
                      onPressed: () => ctrl.text = 'http://192.168.0.100:8080',
                    ),
                    ActionChip(
                      label: const Text('USB 127.0.0.1'),
                      onPressed: () => ctrl.text = 'http://127.0.0.1:8080',
                    ),
                    ActionChip(
                      label: const Text('Emulator 10.0.2.2'),
                      onPressed: () => ctrl.text = 'http://10.0.2.2:8080',
                    ),
                  ],
                ),
                if (testMsg != null) ...[
                  const SizedBox(height: 10),
                  Text(
                    testMsg!,
                    style: TextStyle(
                      fontSize: 12,
                      fontWeight: FontWeight.w600,
                      color: testOk == true ? Colors.greenAccent : Colors.redAccent,
                    ),
                  ),
                ],
              ],
            ),
          ),
          actions: [
            TextButton(
              onPressed: testing
                  ? null
                  : () async {
                      final candidate = normalizeUrl(ctrl.text);
                      ctrl.text = candidate;
                      setDialogState(() {
                        testing = true;
                        testMsg = 'Đang kiểm tra $candidate...';
                        testOk = null;
                      });
                      final probe = ApiClient(
                        baseUrl: candidate,
                        timeout: const Duration(seconds: 3),
                      );
                      try {
                        await probe.get('/api/health');
                        setDialogState(() {
                          testing = false;
                          testOk = true;
                          testMsg = 'Kết nối thành công tới $candidate';
                        });
                      } catch (e) {
                        setDialogState(() {
                          testing = false;
                          testOk = false;
                          testMsg = 'Không kết nối được: $e';
                        });
                      } finally {
                        probe.dispose();
                      }
                    },
              child: const Text('Thử kết nối'),
            ),
            TextButton(
              onPressed: () => Navigator.pop(ctx),
              child: const Text('Hủy'),
            ),
            FilledButton(
              onPressed: () => Navigator.pop(ctx, normalizeUrl(ctrl.text)),
              child: const Text('Lưu'),
            ),
          ],
        ),
      ),
    );

    if (saved == null || saved.isEmpty) return;
    final changed = saved != api.baseUrl;
    api.setBaseUrl(saved);
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString('server_url', api.baseUrl);
    // Token do server cũ cấp có thể không còn hợp lệ trên server mới (khác
    // JWT secret / khác database). Chỉ đăng xuất khi server mới thực sự
    // từ chối token — đổi IP LAN sang IP Tailscale của cùng một server thì
    // phiên vẫn dùng được, không nên buộc đăng nhập lại.
    var needLogin = false;
    if (changed) {
      final auth = context.read<AuthViewModel>();
      if (auth.isLoggedIn) {
        needLogin = !await _sessionStillValid(api);
        if (needLogin) {
          await auth.logout();
        }
      }
    }
    if (mounted) {
      setState(() {});
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(needLogin
              ? 'Đã đổi Server sang ${api.baseUrl}. Phiên cũ không dùng được, '
                  'vui lòng đăng nhập lại.'
              : 'Đã đổi Server sang ${api.baseUrl}'),
        ),
      );
      await _refresh();
    }
  }

  /// Kiểm tra token hiện tại còn được server mới chấp nhận không.
  ///
  /// Gọi `GET /api/auth/me` (endpoint cần xác thực). Nếu server trả 401 thì
  /// token cũ không dùng được trên server này → cần đăng nhập lại.
  Future<bool> _sessionStillValid(ApiClient api) async {
    try {
      await api.get('/api/auth/me');
      return true;
    } on ApiException catch (e) {
      return !e.isUnauthorized;
    } catch (_) {
      // Không gọi được server (mạng, timeout) → giữ phiên, không đăng xuất.
      return true;
    }
  }

  void _openDetail(Song s) async {
    final result = await Navigator.push(
      context,
      MaterialPageRoute(
        builder: (_) => SongDetailScreen(
          song: s,
          isFavorite: _favIds.contains(s.id),
          onToggleFavorite: () => _toggleFav(s),
        ),
      ),
    );
    if (result == 'downloaded' || result == 'deleted') _refresh();
  }

  Future<void> _deleteLocalFile(Song s) async {
    final isAppDownload = s.isOnline || s.isDownloaded;
    final ok = await showDialog<bool>(
      context: context,
      builder: (_) => AlertDialog(
        title: Text(isAppDownload ? 'Xóa bản tải offline?' : 'Gỡ khỏi thư viện app?'),
        content: Text(
          isAppDownload
              ? 'Xóa bản tải offline của "${s.title}" để giải phóng bộ nhớ?'
              : 'Gỡ "${s.title}" khỏi danh sách trong app? File gốc trên máy vẫn được giữ nguyên.',
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(context, false), child: const Text('Hủy')),
          FilledButton(
            onPressed: () => Navigator.pop(context, true),
            child: Text(isAppDownload ? 'Xóa' : 'Gỡ'),
          ),
        ],
      ),
    );
    if (ok != true) return;

    if (isAppDownload) {
      try {
        await DownloadService(db: _db).deleteDownload(s);
      } catch (_) {}
      await _db.upsertSongsCache([s.copyWith(isDownloaded: false)]);
    }

    if (!s.isOnline) {
      final prefs = await SharedPreferences.getInstance();
      final hidden =
          (prefs.getStringList('hidden_local_paths') ?? <String>[]).toSet();
      hidden.add(s.data);
      await prefs.setStringList('hidden_local_paths', hidden.toList());
      await _db.removeSongCache(s.id);
    }

    if (!mounted) return;
    setState(() {
      _picked.removeWhere((e) => e.id == s.id);
      _deviceSongs.removeWhere((e) => e.id == s.id);
      _downloadedSongs.removeWhere((e) => e.id == s.id);
      _invalidateLists();
    });
    _refreshLists();
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(
          isAppDownload
              ? 'Đã xóa bản tải "${s.title}" khỏi app'
              : 'Đã gỡ "${s.title}" khỏi thư viện app (file trên máy vẫn giữ nguyên)',
        ),
      ),
    );
  }

  void _playList(List<Song> list, int i) {
    final song = (i >= 0 && i < list.length) ? list[i] : null;
    // Nhạc online của backend yêu cầu token (ROLE_USER/ROLE_ADMIN). Khách
    // chưa đăng nhập sẽ nhận 401 từ server → hỏi đăng nhập trước khi phát
    // để tránh báo lỗi "không tải được nhạc" khó hiểu.
    if (song != null && _needsLoginForPlayback(song)) {
      _promptLogin();
      return;
    }
    context.read<PlayerController>().setQueue(list, startAt: i);
    Navigator.push(context, MaterialPageRoute(builder: (_) => const PlayerScreen()));
  }

  /// Bài nhạc online cần đăng nhập; bài đã tải về máy thì phát được offline.
  bool _needsLoginForPlayback(Song song) {
    if (context.read<AuthViewModel>().isLoggedIn) return false;
    if (song.isDownloaded) return false;
    final data = song.data;
    return song.isOnline || data.startsWith('http') || data.startsWith('/api/');
  }

  /// Mở màn hình đăng nhập kèm thông báo ngắn cho người dùng.
  Future<void> _promptLogin() async {
    ScaffoldMessenger.of(context).showSnackBar(
      const SnackBar(
        content: Text('Phát nhạc trực tuyến cần đăng nhập. Vui lòng đăng nhập trước.'),
      ),
    );
    await _openLogin();
  }

  @override
  Widget build(BuildContext context) {
    final dark = Theme.of(context).brightness == Brightness.dark;
    return AuroraBackground(
      child: Scaffold(
        backgroundColor: Colors.transparent,
        body: SafeArea(
          child: _loading
              ? const Center(child: CircularProgressIndicator())
              : IndexedStack(
                  index: _nav,
                  children: [
                    _homeTab(),
                    _libraryTab(),
                    _playlistEntry(),
                    _meTab(),
                  ],
                ),
        ),
        bottomNavigationBar: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            MiniPlayer(
              onTap: () => Navigator.push(context,
                  MaterialPageRoute(builder: (_) => const PlayerScreen())),
            ),
            Container(
              decoration: BoxDecoration(
                color: dark
                    ? const Color(0xFF0C0818).withOpacity(0.92)
                    : Colors.white.withOpacity(0.94),
                border: Border(
                  top: BorderSide(
                    color: dark
                        ? Colors.white.withOpacity(0.08)
                        : Colors.black.withOpacity(0.06),
                  ),
                ),
              ),
              child: SafeArea(
                top: false,
                child: Padding(
                  padding: const EdgeInsets.symmetric(vertical: 6),
                  child: Row(
                    mainAxisAlignment: MainAxisAlignment.spaceAround,
                    children: [
                      _navItem(0, Icons.home_outlined, Icons.home_rounded, 'Khám phá', dark),
                      _navItem(1, Icons.library_music_outlined, Icons.library_music_rounded, 'Thư viện', dark),
                      _navItem(2, Icons.queue_music_outlined, Icons.queue_music_rounded, 'Playlist', dark),
                      _navItem(3, Icons.person_outline_rounded, Icons.person_rounded, 'Cá nhân', dark),
                    ],
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _navItem(int index, IconData icon, IconData selectedIcon, String label, bool dark) {
    final selected = _nav == index;
    const activeColor = Color(0xFFEC4899);
    final inactiveColor = dark ? Colors.white60 : Colors.black54;
    return InkWell(
      borderRadius: BorderRadius.circular(14),
      onTap: () => setState(() => _nav = index),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 4),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(
              selected ? selectedIcon : icon,
              size: 24,
              color: selected ? activeColor : inactiveColor,
              shadows: selected
                  ? [
                      Shadow(
                        color: activeColor.withOpacity(0.55),
                        blurRadius: 14,
                      ),
                    ]
                  : null,
            ),
            const SizedBox(height: 3),
            Text(
              label,
              style: TextStyle(
                fontSize: 11.5,
                fontWeight: selected ? FontWeight.w700 : FontWeight.w500,
                color: selected ? activeColor : inactiveColor,
              ),
            ),
            const SizedBox(height: 3),
            AnimatedContainer(
              duration: const Duration(milliseconds: 200),
              width: selected ? 5 : 0,
              height: selected ? 5 : 0,
              decoration: BoxDecoration(
                color: activeColor,
                shape: BoxShape.circle,
                boxShadow: selected
                    ? [
                        BoxShadow(
                          color: activeColor.withOpacity(0.8),
                          blurRadius: 8,
                        ),
                      ]
                    : null,
              ),
            ),
          ],
        ),
      ),
    );
  }

  List<Song> _buildTopHits(bool online) {
    final base = online
        ? (_filteredOnline.isNotEmpty ? _filteredOnline : _filtered)
        : _filtered;
    final sorted = List<Song>.from(base)
      ..sort((a, b) => b.playCount.compareTo(a.playCount));
    return sorted.take(12).toList();
  }

  List<Song> _buildSuggested(List<Song> pool) {
    if (pool.isEmpty) return const [];
    final copy = List<Song>.from(pool);
    if (_suggestSeed > 0) {
      copy.shuffle(math.Random(_suggestSeed));
    } else if (copy.length > 3) {
      // Đảo nhẹ thứ tự so với Top hits để hai mục không trùng nhau hoàn toàn.
      final mid = copy.length ~/ 2;
      return [...copy.sublist(mid), ...copy.sublist(0, mid)].take(12).toList();
    }
    return copy.take(12).toList();
  }

  Widget _homeTab() {
    final online = context.watch<ConnectivityService>().isOnline;
    final topHits = _buildTopHits(online);
    final suggested = _buildSuggested(_filtered);
    final gridItems = _filtered;

    return _pullRefresh(
      CustomScrollView(
        physics: const AlwaysScrollableScrollPhysics(),
        slivers: [
        SliverToBoxAdapter(child: _header()),
        if (!online)
          SliverToBoxAdapter(
            child: Container(
              margin: const EdgeInsets.fromLTRB(16, 8, 16, 0),
              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
              decoration: BoxDecoration(
                color: Colors.orange.withOpacity(0.12),
                borderRadius: BorderRadius.circular(14),
                border: Border.all(color: Colors.orange.withOpacity(0.3)),
              ),
              child: const Row(
                children: [
                  Icon(Icons.wifi_off_rounded, color: Colors.orangeAccent, size: 18),
                  SizedBox(width: 10),
                  Expanded(
                    child: Text(
                      'Đang ngoại tuyến — Chỉ hiển thị nhạc trên máy & bài hát đã tải.',
                      style: TextStyle(fontSize: 12, color: Colors.orangeAccent),
                    ),
                  ),
                ],
              ),
            ),
          ),
        SliverToBoxAdapter(child: _searchBar()),
        SliverToBoxAdapter(child: _genreChips()),

        // ── 1. 🔥 Top hits hôm nay (3 hàng trượt ngang kiểu Zing/YT Music) ──
        SliverToBoxAdapter(
          child: Padding(
            padding: const EdgeInsets.fromLTRB(20, 14, 12, 8),
            child: Row(
              children: [
                const Expanded(
                  child: Text(
                    '🔥 Top hits hôm nay',
                    style: TextStyle(fontWeight: FontWeight.w800, fontSize: 18),
                  ),
                ),
                TextButton(
                  onPressed: () => setState(() => _nav = 1),
                  child: const Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Text('Xem tất cả'),
                      Icon(Icons.chevron_right_rounded, size: 18),
                    ],
                  ),
                ),
              ],
            ),
          ),
        ),
        SliverToBoxAdapter(child: _threeRowShelf(topHits, _topHitsCtrl)),

        // ── 2. Gợi ý bài hát (kèm nút Phát tất cả & Làm mới) ──
        SliverToBoxAdapter(child: _suggestHeader(suggested)),
        SliverToBoxAdapter(child: _threeRowShelf(suggested, _suggestCtrl)),

        // ── 3. Nghệ sĩ nổi bật ──
        if (_byArtist.isNotEmpty) ...[
          SliverToBoxAdapter(
            child: SectionHeader(
              title: 'Nghệ sĩ nổi bật',
              subtitle: 'Khám phá theo giọng hát yêu thích',
              onSeeAll: () => setState(() => _nav = 1),
            ),
          ),
          SliverToBoxAdapter(child: _artistShowcase()),
        ],

        // ── 4. Nghe gần đây (nếu có lịch sử) ──
        SliverToBoxAdapter(child: _recentHistorySection()),

        // ── 5. Mới phát hành & Khám phá ──
        SliverToBoxAdapter(
          child: SectionHeader(
            title: online ? 'Mới phát hành & Khám phá' : 'Có thể nghe ngay khi Offline',
            subtitle: online ? 'Nhạc Cloud và thư viện của bạn' : 'Nhạc máy & bản đã tải về',
            onSeeAll: () => setState(() => _nav = 1),
          ),
        ),
        SliverPadding(
          padding: const EdgeInsets.only(bottom: 24),
          sliver: SliverToBoxAdapter(
            child: _threeRowShelf(
              gridItems.take(12).toList(),
              _newReleasesCtrl,
            ),
          ),
        ),
      ],
    ),
    );
  }

  Widget _header() {
    final online = context.watch<ConnectivityService>().isOnline;
    final isAdmin = context.watch<AuthViewModel>().isAdmin;
    final dark = Theme.of(context).brightness == Brightness.dark;
    final hour = DateTime.now().hour;
    final greet = hour < 11
        ? 'Chào buổi sáng'
        : hour < 14
            ? 'Chào buổi trưa'
            : hour < 18
                ? 'Chào buổi chiều'
                : 'Chào buổi tối';

    Widget actionBtn({
      required IconData icon,
      required String tooltip,
      required VoidCallback? onTap,
      Color? color,
    }) {
      return IconButton(
        icon: Icon(icon, size: 20, color: color),
        tooltip: tooltip,
        onPressed: onTap,
        padding: EdgeInsets.zero,
        constraints: const BoxConstraints(minWidth: 36, minHeight: 36),
        visualDensity: VisualDensity.compact,
      );
    }

    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 10, 16, 4),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              ClipRRect(
                borderRadius: BorderRadius.circular(12),
                child: Image.asset(
                  'assets/images/wavebox_logo.png',
                  width: 38,
                  height: 38,
                  fit: BoxFit.cover,
                ),
              ),
              const SizedBox(width: 10),
              const Text(
                'WAVEBOX',
                style: TextStyle(
                  fontWeight: FontWeight.w800,
                  letterSpacing: 2.2,
                  fontSize: 12.5,
                  color: Color(0xFFA78BFA),
                ),
              ),
              const Spacer(),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                decoration: BoxDecoration(
                  color: dark
                      ? Colors.white.withOpacity(0.10)
                      : Colors.black.withOpacity(0.05),
                  borderRadius: BorderRadius.circular(999),
                  border: Border.all(
                    color: dark
                        ? Colors.white.withOpacity(0.16)
                        : Colors.black.withOpacity(0.08),
                  ),
                ),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    if (isAdmin)
                      actionBtn(
                        icon: Icons.admin_panel_settings_rounded,
                        color: Colors.amberAccent,
                        tooltip: 'Admin Portal (Tải nhạc lên Cloud)',
                        onTap: () {
                          Navigator.push(
                            context,
                            MaterialPageRoute(
                                builder: (_) => const AdminScreen()),
                          ).then((_) => _refresh());
                        },
                      ),
                    actionBtn(
                      icon: Icons.account_circle_outlined,
                      tooltip: 'Tài khoản',
                      onTap: _openLogin,
                    ),
                    actionBtn(
                      icon: widget.dark
                          ? Icons.light_mode_outlined
                          : Icons.dark_mode_outlined,
                      tooltip: 'Đổi giao diện sáng/tối',
                      onTap: widget.onToggleTheme,
                    ),
                    actionBtn(
                      icon: Icons.refresh_rounded,
                      tooltip: 'Quét lại thư viện',
                      onTap: _refresh,
                    ),
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(height: 12),
          Text(
            '$greet, nghe gì nào?',
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: const TextStyle(
              fontWeight: FontWeight.w800,
              fontSize: 22,
              letterSpacing: -0.2,
            ),
          ),
          const SizedBox(height: 4),
          Row(
            children: [
              Icon(
                online ? Icons.cloud_done_rounded : Icons.cloud_off_rounded,
                size: 14,
                color: online ? Colors.greenAccent : Colors.orangeAccent,
              ),
              const SizedBox(width: 6),
              Flexible(
                child: Text(
                  online
                      ? 'Online • Cloud (${_onlineSongs.length} bài)'
                      : 'Offline • Nhạc máy (${_offlineSongs.length} bài)',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    fontSize: 12,
                    fontWeight: FontWeight.w600,
                    color: online ? Colors.greenAccent : Colors.orangeAccent,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 10),
          Divider(
            height: 1,
            color: dark
                ? Colors.white.withOpacity(0.08)
                : Colors.black.withOpacity(0.06),
          ),
        ],
      ),
    );
  }

  Widget _searchBar() {
    final dark = Theme.of(context).brightness == Brightness.dark;
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 12, 16, 6),
      child: InkWell(
        borderRadius: BorderRadius.circular(18),
        onTap: () => Navigator.push(
          context,
          MaterialPageRoute(builder: (_) => SearchScreen(songs: _all)),
        ),
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 13),
          decoration: AppTheme.softCard(context, radius: 18),
          child: Row(
            children: [
              Icon(Icons.search_rounded,
                  size: 21, color: dark ? Colors.white60 : Colors.black54),
              const SizedBox(width: 12),
              Expanded(
                child: Text(
                  'Bài hát, nghệ sĩ, album...',
                  style: TextStyle(
                    fontSize: 14.5,
                    color: dark ? Colors.white.withOpacity(0.5) : Colors.black45,
                  ),
                ),
              ),
              Icon(Icons.mic_outlined,
                  size: 20, color: dark ? Colors.white60 : Colors.black54),
            ],
          ),
        ),
      ),
    );
  }

  Widget _genreChips() {
    return SizedBox(
      height: 50,
      child: ListView(
        scrollDirection: Axis.horizontal,
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 7),
        children: [
          _chip('Tất cả', _genreFilter == null, () {
            setState(() {
              _genreFilter = null;
              _invalidateLists();
            });
          }),
          for (final g in _genres)
            _chip(g.name, _genreFilter == g.id, () {
              setState(() {
                _genreFilter = g.id;
                _invalidateLists();
              });
            }),
          _chip(
            'Video MP4',
            false,
            () {
              Navigator.push(context,
                  MaterialPageRoute(builder: (_) => const VideoScreen()));
            },
            icon: Icons.play_circle_outline_rounded,
          ),
        ],
      ),
    );
  }

  Widget _chip(String label, bool selected, VoidCallback onTap, {IconData? icon}) {
    final dark = Theme.of(context).brightness == Brightness.dark;
    return Padding(
      padding: const EdgeInsets.only(right: 8),
      child: Material(
        color: Colors.transparent,
        child: InkWell(
          borderRadius: BorderRadius.circular(999),
          onTap: onTap,
          child: AnimatedContainer(
            duration: const Duration(milliseconds: 200),
            padding: const EdgeInsets.symmetric(horizontal: 15, vertical: 7),
            decoration: selected
                ? BoxDecoration(
                    gradient: AppTheme.brandGradient,
                    borderRadius: BorderRadius.circular(999),
                    boxShadow: [
                      BoxShadow(
                        color: const Color(0xFFEC4899).withOpacity(0.35),
                        blurRadius: 12,
                        offset: const Offset(0, 3),
                      ),
                    ],
                  )
                : BoxDecoration(
                    color: dark
                        ? Colors.white.withOpacity(0.07)
                        : Colors.white.withOpacity(0.85),
                    borderRadius: BorderRadius.circular(999),
                    border: Border.all(
                      color: dark
                          ? Colors.white.withOpacity(0.14)
                          : Colors.black.withOpacity(0.08),
                    ),
                  ),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                if (icon != null) ...[
                  Icon(
                    icon,
                    size: 15,
                    color: selected
                        ? Colors.white
                        : (dark ? Colors.white70 : Colors.black87),
                  ),
                  const SizedBox(width: 5),
                ],
                Text(
                  label,
                  style: TextStyle(
                    fontSize: 13,
                    fontWeight: selected ? FontWeight.w700 : FontWeight.w500,
                    color: selected
                        ? Colors.white
                        : (dark ? Colors.white.withOpacity(0.85) : Colors.black87),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _suggestHeader(List<Song> suggested) {
    final dark = Theme.of(context).brightness == Brightness.dark;
    final borderColor =
        dark ? Colors.white.withOpacity(0.22) : Colors.black.withOpacity(0.15);
    return Padding(
      padding: const EdgeInsets.fromLTRB(20, 18, 16, 8),
      child: Row(
        children: [
          const Expanded(
            child: Text(
              'Gợi ý bài hát',
              style: TextStyle(fontWeight: FontWeight.w800, fontSize: 18),
            ),
          ),
          InkWell(
            borderRadius: BorderRadius.circular(999),
            onTap: suggested.isEmpty ? null : () => _playList(suggested, 0),
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
              decoration: BoxDecoration(
                borderRadius: BorderRadius.circular(999),
                border: Border.all(color: borderColor),
              ),
              child: const Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Icon(Icons.play_arrow_rounded, size: 17),
                  SizedBox(width: 4),
                  Text(
                    'Phát tất cả',
                    style: TextStyle(fontSize: 12.5, fontWeight: FontWeight.w600),
                  ),
                ],
              ),
            ),
          ),
          const SizedBox(width: 8),
          InkWell(
            borderRadius: BorderRadius.circular(999),
            onTap: () {
              setState(() => _suggestSeed++);
              if (_suggestCtrl.hasClients) {
                _suggestCtrl.animateToPage(
                  0,
                  duration: const Duration(milliseconds: 250),
                  curve: Curves.easeOut,
                );
              }
            },
            child: Container(
              width: 32,
              height: 32,
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                border: Border.all(color: borderColor),
              ),
              child: const Icon(Icons.refresh_rounded, size: 17),
            ),
          ),
        ],
      ),
    );
  }

  /// Danh sách bài hát 3 hàng/cột trượt ngang (kiểu Top hits / Gợi ý bài hát).
  Widget _threeRowShelf(List<Song> songs, PageController controller) {
    if (songs.isEmpty) {
      return EmptyState(
        icon: Icons.music_off_outlined,
        title: 'Chưa có nhạc',
        subtitle: _status,
      );
    }
    final pageCount = (songs.length / 3).ceil();
    final rowsInCol = songs.length < 3 ? songs.length : 3;
    return SizedBox(
      height: rowsInCol * 70.0 + 4,
      child: PageView.builder(
        controller: controller,
        padEnds: false,
        itemCount: pageCount,
        itemBuilder: (_, pageIdx) {
          final start = pageIdx * 3;
          final end = (start + 3).clamp(0, songs.length);
          return Padding(
            padding: const EdgeInsets.only(left: 16, right: 6),
            child: Column(
              children: [
                for (var idx = start; idx < end; idx++)
                  _compactSongRow(songs[idx], idx, songs),
              ],
            ),
          );
        },
      ),
    );
  }

  Widget _compactSongRow(Song s, int index, List<Song> sourceList) {
    final dark = Theme.of(context).brightness == Brightness.dark;
    return InkWell(
      borderRadius: BorderRadius.circular(12),
      onTap: () => _playList(sourceList, index),
      child: SizedBox(
        height: 70,
        child: Row(
          children: [
            SongArt(artUri: s.artUri, size: 54, radius: 10, iconSize: 24),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                mainAxisAlignment: MainAxisAlignment.center,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    s.title,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(
                      fontWeight: FontWeight.w700,
                      fontSize: 14.5,
                    ),
                  ),
                  const SizedBox(height: 3),
                  Text(
                    s.artist,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      fontSize: 12.5,
                      color: dark ? Colors.white60 : Colors.black54,
                    ),
                  ),
                ],
              ),
            ),
            IconButton(
              icon: Icon(
                Icons.more_horiz_rounded,
                size: 20,
                color: dark ? Colors.white54 : Colors.black45,
              ),
              tooltip: 'Tùy chọn',
              onPressed: () => _openDetail(s),
            ),
          ],
        ),
      ),
    );
  }

  Widget _artistShowcase() {
    final dark = Theme.of(context).brightness == Brightness.dark;
    final entries = _byArtist.entries.toList()
      ..sort((a, b) => b.value.length.compareTo(a.value.length));
    final top = entries.take(10).toList();
    return SizedBox(
      height: 112,
      child: ListView.separated(
        scrollDirection: Axis.horizontal,
        padding: const EdgeInsets.symmetric(horizontal: 16),
        itemCount: top.length,
        separatorBuilder: (_, __) => const SizedBox(width: 14),
        itemBuilder: (_, i) {
          final artist = top[i].key;
          final songs = top[i].value;
          final cover = songs
              .map((s) => s.artUri)
              .firstWhere((u) => u != null && u.isNotEmpty, orElse: () => null);
          return InkWell(
            borderRadius: BorderRadius.circular(16),
            onTap: () => Navigator.push(
              context,
              MaterialPageRoute(
                builder: (_) => ArtistDetailScreen(artist: artist, songs: songs),
              ),
            ),
            child: SizedBox(
              width: 78,
              child: Column(
                children: [
                  SongArt(
                    artUri: cover,
                    size: 66,
                    radius: 33,
                    fallbackIcon: Icons.person_rounded,
                    iconSize: 28,
                  ),
                  const SizedBox(height: 6),
                  Text(
                    artist,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    textAlign: TextAlign.center,
                    style: const TextStyle(
                      fontSize: 12,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                  Text(
                    '${songs.length} bài',
                    style: TextStyle(
                      fontSize: 10.5,
                      color: dark ? Colors.white54 : Colors.black45,
                    ),
                  ),
                ],
              ),
            ),
          );
        },
      ),
    );
  }

  Widget _recentHistorySection() {
    return FutureBuilder<List<Map<String, dynamic>>>(
      future: _historyFuture,
      builder: (context, snap) {
        final rows = snap.data ?? const [];
        if (rows.isEmpty) return const SizedBox.shrink();
        final seen = <int>{};
        final recent = <Song>[];
        for (final r in rows) {
          final id = (r['songId'] as num?)?.toInt() ?? 0;
          if (!seen.add(id)) continue;
          final data = (r['songData'] ?? '') as String;
          // Tìm lại bài đầy đủ từ cache để giữ artUri nếu có
          Song? match;
          for (final s in _all) {
            if (s.id == id) {
              match = s;
              break;
            }
          }
          recent.add(
            match ??
                Song(
                  id: id,
                  title: (r['songTitle'] ?? 'Unknown') as String,
                  artist: (r['songArtist'] ?? 'Unknown') as String,
                  album: (r['songAlbum'] ?? '') as String,
                  data: data,
                  durationMs: (r['songDuration'] as num?)?.toInt() ?? 0,
                  isOnline: data.startsWith('http'),
                ),
          );
          if (recent.length >= 12) break;
        }
        if (recent.isEmpty) return const SizedBox.shrink();
        return Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const SectionHeader(
              title: 'Nghe gần đây',
              subtitle: 'Tiếp tục những giai điệu vừa phát',
            ),
            _threeRowShelf(recent, _recentCtrl),
          ],
        );
      },
    );
  }

  Widget _trendingList(List<Song> songs) {
    if (songs.isEmpty) {
      return EmptyState(icon: Icons.music_off_outlined, title: 'Chưa có nhạc', subtitle: _status);
    }
    return SizedBox(
      height: 216,
      child: ListView.separated(
        scrollDirection: Axis.horizontal,
        padding: const EdgeInsets.symmetric(horizontal: 16),
        itemCount: songs.length,
        separatorBuilder: (_, __) => const SizedBox(width: 12),
        itemBuilder: (_, i) => _songCard(songs[i], i, width: 156, sourceList: songs),
      ),
    );
  }

  Widget _songCard(Song s, int i, {double width = double.infinity, List<Song>? sourceList}) {
    final dark = Theme.of(context).brightness == Brightness.dark;
    final fav = _favIds.contains(s.id);
    final playSource = sourceList ?? (_filtered.isEmpty ? _all : _filtered);
    return InkWell(
      borderRadius: BorderRadius.circular(20),
      onTap: () => _playList(playSource, i % playSource.length),
      child: Container(
        width: width == double.infinity ? null : width,
        padding: const EdgeInsets.all(12),
        decoration: AppTheme.softCard(context),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Container(
              height: 92,
              decoration: AppTheme.gradientBox(radius: 14),
              child: Stack(
                children: [
                  const Center(
                      child: Icon(Icons.music_note_rounded, color: Colors.white, size: 40)),
                  if (s.artUri != null && s.artUri!.isNotEmpty && _isOnline)
                    Positioned.fill(
                      child: ClipRRect(
                        borderRadius: BorderRadius.circular(14),
                        child: Image.network(
                          resolveArtUrl(s.artUri!),
                          fit: BoxFit.cover,
                          errorBuilder: (_, __, ___) => const SizedBox.shrink(),
                        ),
                      ),
                    ),
                  Positioned(
                    left: 8,
                    top: 8,
                    child: Container(
                      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                      decoration: BoxDecoration(
                          color: Colors.black.withOpacity(0.45),
                          borderRadius: BorderRadius.circular(999)),
                      child: Text('#${i + 1}',
                          style: const TextStyle(
                              color: Colors.white, fontSize: 11, fontWeight: FontWeight.w700)),
                    ),
                  ),
                  Positioned(
                    right: 6,
                    bottom: 6,
                    child: InkWell(
                      onTap: () => _toggleFav(s),
                      child: Container(
                        padding: const EdgeInsets.all(6),
                        decoration: BoxDecoration(
                            color: Colors.black.withOpacity(0.45), shape: BoxShape.circle),
                        child: Icon(
                            fav ? Icons.favorite_rounded : Icons.favorite_border_rounded,
                            size: 16,
                            color: fav ? Colors.pinkAccent : Colors.white),
                      ),
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 8),
            Text(s.title,
                maxLines: 1, overflow: TextOverflow.ellipsis,
                style: const TextStyle(fontWeight: FontWeight.w700)),
            Text('${s.artist} • ${s.album}',
                maxLines: 1, overflow: TextOverflow.ellipsis,
                style: TextStyle(
                    fontSize: 12,
                    color: dark ? Colors.white.withOpacity(0.55) : Colors.black54)),
            const SizedBox(height: 4),
            SourcePill(isOnline: s.isOnline, isDownloaded: s.isDownloaded),
          ],
        ),
      ),
    );
  }

  Widget _libraryTab() {
    final online = context.watch<ConnectivityService>().isOnline;
    const labels = ['Nhạc Cloud', 'Bài hát máy', 'Đã tải', 'Nghệ sĩ', 'Album'];
    return DefaultTabController(
      length: labels.length,
      child: Column(
        children: [
          const SizedBox(height: 8),
          Builder(
            builder: (ctx) {
              final ctrl = DefaultTabController.of(ctx);
              return AnimatedBuilder(
                animation: ctrl,
                builder: (_, __) => SizedBox(
                  height: 50,
                  child: ListView.builder(
                    scrollDirection: Axis.horizontal,
                    padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 7),
                    itemCount: labels.length,
                    itemBuilder: (_, i) => _chip(
                      labels[i],
                      ctrl.index == i,
                      () => ctrl.animateTo(i),
                    ),
                  ),
                ),
              );
            },
          ),
          Expanded(
            child: TabBarView(
              children: [
                online
                    ? _songListView(_filteredOnline)
                    : const EmptyState(
                        icon: Icons.cloud_off_rounded,
                        title: 'Đang ngoại tuyến',
                        subtitle:
                            'Kết nối mạng để xem và phát nhạc từ Cloud, hoặc chuyển sang tab Bài hát máy / Đã tải.',
                      ),
                _localSongsTab(),
                _downloadedTab(),
                _groupList(_byArtist, 'nghệ sĩ', isArtist: true),
                _groupList(_byAlbum, 'album', isArtist: false),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _localSongsTab() {
    final dark = Theme.of(context).brightness == Brightness.dark;
    if (_filteredLocal.isEmpty) {
      return EmptyState(
        icon: Icons.folder_open_rounded,
        title: 'Chưa có nhạc trên máy',
        subtitle: 'Chọn file âm thanh từ thiết bị để thêm vào thư viện và phát ngay.',
        actionLabel: 'Chọn file phát nhạc',
        onAction: () => _pickFiles(autoPlay: true),
      );
    }
    return Column(
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 8, 16, 4),
          child: Row(
            children: [
              Expanded(
                child: Text(
                  '${_filteredLocal.length} bài hát trên máy',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    fontSize: 13,
                    fontWeight: FontWeight.w600,
                    color: dark ? Colors.white70 : Colors.black54,
                  ),
                ),
              ),
              GradientPillButton(
                label: 'Chọn file phát nhạc',
                icon: Icons.audio_file_rounded,
                onTap: () => _pickFiles(autoPlay: true),
              ),
            ],
          ),
        ),
        Expanded(
          child: _songListView(_filteredLocal, showDeleteLocal: true),
        ),
      ],
    );
  }

  Widget _downloadedTab() {
    return FutureBuilder(
      future: _downloadedSongsFuture,
      builder: (context, snap) {
        final items = snap.data ?? [];
        if (items.isEmpty) {
          return EmptyState(
            icon: Icons.download_outlined,
            title: 'Chưa có bản tải nào',
            subtitle: 'Mở chi tiết bài hát rồi chọn Tải về máy để nghe offline.',
          );
        }
        return _songListView(items, showDeleteLocal: true);
      },
    );
  }

  Widget _pullRefresh(Widget child) {
    return RefreshIndicator(
      color: const Color(0xFFEC4899),
      onRefresh: () => _refresh(showLoader: false),
      child: child,
    );
  }

  Widget _songListView(List<Song> list, {bool showDeleteLocal = false}) {
    if (list.isEmpty) {
      return EmptyState(icon: Icons.music_note_outlined, title: 'Chưa có bài hát', subtitle: _status);
    }
    return _pullRefresh(
      ListView.builder(
        physics: const AlwaysScrollableScrollPhysics(),
        padding: const EdgeInsets.only(top: 8, bottom: 16),
        itemCount: list.length,
        itemBuilder: (_, i) {
          final s = list[i];
          return SongTile(
            song: s,
            index: i,
            isFav: _favIds.contains(s.id),
            onPlay: () => _playList(list, i),
            onToggleFav: () => _toggleFav(s),
            onDetail: () => _openDetail(s),
            onDelete: () => _deleteLocalFile(s),
            showDelete: showDeleteLocal,
          );
        },
      ),
    );
  }

  Widget _groupList(Map<String, List<Song>> groups, String label, {bool isArtist = false}) {
    if (groups.isEmpty) {
      return EmptyState(icon: Icons.album_outlined, title: 'Chưa có $label');
    }
    final keys = groups.keys.toList()..sort();
    return _pullRefresh(
      ListView.builder(
        physics: const AlwaysScrollableScrollPhysics(),
        padding: const EdgeInsets.only(top: 8, bottom: 16),
        itemCount: keys.length,
        itemBuilder: (_, i) {
          final k = keys[i];
          final songs = groups[k]!;
          return MenuCard(
            icon: isArtist ? Icons.mic_outlined : Icons.album_outlined,
            title: k,
            subtitle: '${songs.length} bài',
            onTap: () {
              Navigator.push(
                context,
                MaterialPageRoute(
                  builder: (_) => isArtist
                      ? ArtistDetailScreen(artist: k, songs: songs)
                      : AlbumDetailScreen(album: k, songs: songs),
                ),
              );
            },
          );
        },
      ),
    );
  }

  Widget _playlistEntry() {
    final accountKey = context.watch<AuthViewModel>().email ?? 'guest';
    return PlaylistsScreen(
      key: ValueKey('pl_$accountKey'),
      allSongs: _all,
      embedded: true,
    );
  }

  Widget _meTab() {
    final auth = context.watch<AuthViewModel>();
    final online = context.watch<ConnectivityService>().isOnline;
    final dark = Theme.of(context).brightness == Brightness.dark;
    final initial = (auth.displayName?.isNotEmpty == true
            ? auth.displayName![0]
            : (auth.email?.isNotEmpty == true ? auth.email![0] : '?'))
        .toUpperCase();

    return ListView(
      padding: const EdgeInsets.fromLTRB(16, 14, 16, 28),
      children: [
        // ── 1. Profile Hero Card (Glassmorphism + Gradient Avatar + Gradient Pill Button) ──
        Container(
          padding: const EdgeInsets.all(18),
          decoration: AppTheme.softCard(context, radius: 26),
          child: Column(
            children: [
              Row(
                children: [
                  Container(
                    width: 56,
                    height: 56,
                    decoration: BoxDecoration(
                      shape: BoxShape.circle,
                      gradient: AppTheme.brandGradient,
                      boxShadow: [
                        BoxShadow(
                          color: const Color(0xFFEC4899).withOpacity(0.35),
                          blurRadius: 16,
                          offset: const Offset(0, 4),
                        ),
                      ],
                    ),
                    alignment: Alignment.center,
                    child: Text(
                      initial,
                      style: const TextStyle(
                        color: Colors.white,
                        fontWeight: FontWeight.w800,
                        fontSize: 22,
                      ),
                    ),
                  ),
                  const SizedBox(width: 14),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(
                          children: [
                            Flexible(
                              child: Text(
                                auth.isLoggedIn
                                    ? (auth.displayName ?? auth.email ?? 'Người dùng')
                                    : 'Khách nghe nhạc',
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: TextStyle(
                                  color: dark ? Colors.white : const Color(0xFF1E1B2E),
                                  fontWeight: FontWeight.w800,
                                  fontSize: 18,
                                ),
                              ),
                            ),
                            if (auth.isAdmin) ...[
                              const SizedBox(width: 8),
                              Container(
                                padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 2),
                                decoration: BoxDecoration(
                                  color: Colors.amberAccent.withOpacity(0.22),
                                  borderRadius: BorderRadius.circular(999),
                                  border: Border.all(color: Colors.amberAccent.withOpacity(0.6)),
                                ),
                                child: const Text(
                                  'ADMIN',
                                  style: TextStyle(
                                    color: Colors.amberAccent,
                                    fontSize: 10,
                                    fontWeight: FontWeight.w800,
                                  ),
                                ),
                              ),
                            ],
                          ],
                        ),
                        const SizedBox(height: 4),
                        Row(
                          children: [
                            Icon(
                              online ? Icons.circle : Icons.wifi_off_rounded,
                              size: 8,
                              color: online ? Colors.greenAccent : Colors.orangeAccent,
                            ),
                            const SizedBox(width: 6),
                            Expanded(
                              child: Text(
                                auth.isLoggedIn
                                    ? (auth.email ?? (online ? 'Đang online' : 'Đang offline'))
                                    : 'Đăng nhập để đồng bộ dữ liệu',
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: TextStyle(
                                  color: dark ? Colors.white70 : Colors.black54,
                                  fontSize: 12.5,
                                ),
                              ),
                            ),
                          ],
                        ),
                      ],
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 16),
              if (!auth.isLoggedIn)
                SizedBox(
                  width: double.infinity,
                  height: 48,
                  child: Material(
                    color: Colors.transparent,
                    child: InkWell(
                      borderRadius: BorderRadius.circular(999),
                      onTap: _openLogin,
                      child: Ink(
                        decoration: AppTheme.gradientBox(radius: 999),
                        child: const Row(
                          mainAxisAlignment: MainAxisAlignment.center,
                          children: [
                            Icon(Icons.login_rounded, size: 19, color: Colors.white),
                            SizedBox(width: 8),
                            Text(
                              'Đăng nhập / Đăng ký',
                              style: TextStyle(
                                color: Colors.white,
                                fontWeight: FontWeight.w700,
                                fontSize: 14.5,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                  ),
                )
              else
                Row(
                  children: [
                    Expanded(
                      child: _heroActionBtn(
                        icon: Icons.edit_outlined,
                        label: 'Sửa tên',
                        onTap: () async {
                          final c = TextEditingController(text: auth.displayName ?? '');
                          final name = await showDialog<String>(
                            context: context,
                            builder: (_) => AlertDialog(
                              title: const Text('Cập nhật hồ sơ'),
                              content: TextField(
                                  controller: c,
                                  decoration: const InputDecoration(labelText: 'Tên hiển thị')),
                              actions: [
                                TextButton(
                                    onPressed: () => Navigator.pop(context),
                                    child: const Text('Hủy')),
                                FilledButton(
                                    onPressed: () => Navigator.pop(context, c.text.trim()),
                                    child: const Text('Lưu')),
                              ],
                            ),
                          );
                          if (name != null && name.isNotEmpty) {
                            await auth.updateProfile(name);
                            if (mounted) {
                              ScaffoldMessenger.of(context).showSnackBar(
                                  const SnackBar(content: Text('Đã cập nhật hồ sơ')));
                            }
                            _refresh();
                          }
                        },
                      ),
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: _heroActionBtn(
                        icon: Icons.logout_rounded,
                        label: 'Đăng xuất',
                        onTap: () async {
                          await auth.logout();
                          if (mounted) {
                            ScaffoldMessenger.of(context)
                                .showSnackBar(const SnackBar(content: Text('Đã đăng xuất')));
                          }
                          _refresh();
                        },
                      ),
                    ),
                  ],
                ),
            ],
          ),
        ),

        const SizedBox(height: 16),

        // ── 2. Quick Stats / Shortcuts (3 ô gọn trên 1 hàng) ──
        Row(
          children: [
            Expanded(
              child: FutureBuilder(
                future: _favoritesFuture,
                builder: (context, snap) {
                  final count = (snap.data ?? []).length;
                  return _quickStatTile(
                    icon: Icons.favorite_rounded,
                    color: Colors.pinkAccent,
                    value: '$count',
                    label: 'Yêu thích',
                    onTap: () => Navigator.push(
                      context,
                      MaterialPageRoute(builder: (_) => const FavoritesScreen()),
                    ).then((_) => _refresh()),
                  );
                },
              ),
            ),
            const SizedBox(width: 10),
            Expanded(
              child: FutureBuilder(
                future: _downloadsFuture,
                builder: (context, snap) {
                  final count = (snap.data ?? []).length;
                  return _quickStatTile(
                    icon: Icons.download_done_rounded,
                    color: Colors.greenAccent,
                    value: '$count',
                    label: 'Đã tải',
                    onTap: () async {
                      final songs = await _db.getDownloadedSongs();
                      if (!context.mounted) return;
                      if (songs.isEmpty) {
                        ScaffoldMessenger.of(context).showSnackBar(
                            const SnackBar(content: Text('Chưa có bản tải nào')));
                        return;
                      }
                      _playList(songs, 0);
                    },
                  );
                },
              ),
            ),
            const SizedBox(width: 10),
            Expanded(
              child: _quickStatTile(
                icon: Icons.queue_music_rounded,
                color: const Color(0xFFA78BFA),
                value: 'Mở',
                label: 'Playlist',
                onTap: () => setState(() => _nav = 2),
              ),
            ),
          ],
        ),

        const SizedBox(height: 18),

        // ── 3. Nhóm Tiện ích & Đồng bộ (gom chung 1 card) ──
        _sectionLabel('CÀI ĐẶT & ĐỒNG BỘ', dark),
        const SizedBox(height: 8),
        Container(
          decoration: AppTheme.softCard(context),
          child: Column(
            children: [
              if (auth.isAdmin) ...[
                _groupedTile(
                  icon: Icons.admin_panel_settings_rounded,
                  iconColor: Colors.amberAccent,
                  title: 'Quản trị viên (Admin Cloud)',
                  subtitle: 'Tải nhạc lên Backblaze B2 & quản lý',
                  onTap: () => Navigator.push(
                    context,
                    MaterialPageRoute(builder: (_) => const AdminScreen()),
                  ).then((_) => _refresh()),
                ),
                _thinDivider(dark),
              ],
              if (auth.isLoggedIn) ...[
                _groupedTile(
                  icon: Icons.cloud_sync_outlined,
                  iconColor: const Color(0xFF38BDF8),
                  title: 'Đồng bộ ngay',
                  subtitle: 'Đẩy playlist, yêu thích và lịch sử',
                  trailing: const Icon(Icons.sync_rounded, size: 19),
                  onTap: () async {
                    final n = await context.read<SyncService>().syncNow();
                    if (context.mounted) {
                      ScaffoldMessenger.of(context)
                          .showSnackBar(SnackBar(content: Text('Đã đồng bộ $n thao tác')));
                    }
                    _refresh();
                  },
                ),
                _thinDivider(dark),
                _groupedTile(
                  icon: Icons.cloud_download_outlined,
                  iconColor: const Color(0xFF34D399),
                  title: 'Khôi phục từ đám mây',
                  subtitle: 'Tải lại dữ liệu khi đổi máy',
                  onTap: () async {
                    final ok = await context.read<SyncService>().restoreFromCloud();
                    if (context.mounted) {
                      ScaffoldMessenger.of(context).showSnackBar(SnackBar(
                          content: Text(ok
                              ? 'Đã khôi phục dữ liệu cá nhân'
                              : 'Không khôi phục được, kiểm tra mạng')));
                    }
                    _refresh();
                  },
                ),
                _thinDivider(dark),
              ],
              ListTile(
                shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
                leading: Container(
                  width: 38,
                  height: 38,
                  decoration: BoxDecoration(
                    color: const Color(0xFF7C3AED).withOpacity(0.14),
                    borderRadius: BorderRadius.circular(11),
                  ),
                  child: Icon(
                    widget.dark ? Icons.dark_mode_rounded : Icons.light_mode_rounded,
                    color: const Color(0xFFA78BFA),
                    size: 20,
                  ),
                ),
                title: const Text('Giao diện tối',
                    style: TextStyle(fontWeight: FontWeight.w600, fontSize: 14)),
                subtitle: Text(
                  widget.dark ? 'Đang bật chế độ tối' : 'Đang bật chế độ sáng',
                  style: TextStyle(
                      fontSize: 12,
                      color: dark ? Colors.white.withOpacity(0.55) : Colors.black54),
                ),
                trailing: Switch(
                  value: widget.dark,
                  onChanged: (_) => widget.onToggleTheme?.call(),
                ),
              ),
              _thinDivider(dark),
              _groupedTile(
                icon: Icons.dns_outlined,
                iconColor: const Color(0xFF38BDF8),
                title: 'Địa chỉ Server (Backend IP)',
                subtitle: context.read<ApiClient>().baseUrl,
                onTap: _openServerSettings,
              ),
            ],
          ),
        ),

        const SizedBox(height: 18),

        // ── 4. Nghe gần đây ──
        FutureBuilder(
          future: _historyFuture,
          builder: (context, snap) {
            final rows = snap.data ?? [];
            return Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    _sectionLabel('NGHE GẦN ĐÂY (${rows.length})', dark),
                    const Spacer(),
                    if (rows.isNotEmpty)
                      TextButton.icon(
                        style: TextButton.styleFrom(
                          padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
                          minimumSize: Size.zero,
                          tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                        ),
                        onPressed: () async {
                          await _db.clearHistory();
                          _refreshLists();
                          setState(() {});
                        },
                        icon: const Icon(Icons.delete_sweep_outlined, size: 16),
                        label: const Text('Xóa hết', style: TextStyle(fontSize: 12)),
                      ),
                  ],
                ),
                const SizedBox(height: 8),
                if (rows.isEmpty)
                  Container(
                    width: double.infinity,
                    padding: const EdgeInsets.symmetric(vertical: 22, horizontal: 16),
                    decoration: AppTheme.softCard(context),
                    child: Text(
                      'Chưa có bài hát nào được phát gần đây.',
                      textAlign: TextAlign.center,
                      style: TextStyle(
                        fontSize: 13,
                        color: dark ? Colors.white.withOpacity(0.5) : Colors.black45,
                      ),
                    ),
                  )
                else
                  Container(
                    decoration: AppTheme.softCard(context),
                    child: Column(
                      children: [
                        for (var i = 0; i < rows.length && i < 8; i++)
                          Builder(builder: (_) {
                            final m = rows[i];
                            final s = Song(
                              id: (m['songId'] as num).toInt(),
                              title: '${m['songTitle'] ?? 'Unknown'}',
                              artist: '${m['songArtist'] ?? 'Unknown Artist'}',
                              album: '${m['songAlbum'] ?? ''}',
                              data: '${m['songData'] ?? ''}',
                              durationMs: (m['songDuration'] as num?)?.toInt() ?? 0,
                            );
                            return Column(
                              children: [
                                if (i > 0) _thinDivider(dark),
                                Dismissible(
                                  key: ValueKey('his_${m['id']}_$i'),
                                  direction: DismissDirection.endToStart,
                                  background: Container(
                                    decoration: BoxDecoration(
                                      color: Colors.redAccent,
                                      borderRadius: BorderRadius.circular(16),
                                    ),
                                    alignment: Alignment.centerRight,
                                    padding: const EdgeInsets.only(right: 20),
                                    child: const Icon(Icons.delete_rounded, color: Colors.white),
                                  ),
                                  onDismissed: (_) async {
                                    await _db.deleteHistoryItem((m['id'] as num).toInt());
                                    _refreshLists();
                                    setState(() {});
                                  },
                                  child: ListTile(
                                    dense: true,
                                    leading: const GradientArt(size: 38, radius: 10, iconSize: 18),
                                    title: Text(s.title,
                                        maxLines: 1,
                                        overflow: TextOverflow.ellipsis,
                                        style: const TextStyle(fontWeight: FontWeight.w600, fontSize: 13.5)),
                                    subtitle: Text(s.artist,
                                        maxLines: 1,
                                        overflow: TextOverflow.ellipsis,
                                        style: const TextStyle(fontSize: 12)),
                                    trailing: const Icon(Icons.play_arrow_rounded, size: 20),
                                    onTap: () => _playList([s], 0),
                                  ),
                                ),
                              ],
                            );
                          }),
                      ],
                    ),
                  ),
              ],
            );
          },
        ),
      ],
    );
  }

  Widget _heroActionBtn({
    required IconData icon,
    required String label,
    required VoidCallback onTap,
  }) {
    final dark = Theme.of(context).brightness == Brightness.dark;
    return Material(
      color: dark
          ? Colors.white.withOpacity(0.10)
          : Colors.black.withOpacity(0.05),
      borderRadius: BorderRadius.circular(999),
      child: InkWell(
        borderRadius: BorderRadius.circular(999),
        onTap: onTap,
        child: Container(
          padding: const EdgeInsets.symmetric(vertical: 10),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(999),
            border: Border.all(
              color: dark
                  ? Colors.white.withOpacity(0.16)
                  : Colors.black.withOpacity(0.08),
            ),
          ),
          child: Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Icon(icon, size: 16, color: dark ? Colors.white : Colors.black87),
              const SizedBox(width: 6),
              Text(label,
                  style: TextStyle(
                      color: dark ? Colors.white : Colors.black87,
                      fontWeight: FontWeight.w600,
                      fontSize: 13)),
            ],
          ),
        ),
      ),
    );
  }

  Widget _quickStatTile({
    required IconData icon,
    required Color color,
    required String value,
    required String label,
    required VoidCallback onTap,
  }) {
    final dark = Theme.of(context).brightness == Brightness.dark;
    return InkWell(
      borderRadius: BorderRadius.circular(18),
      onTap: onTap,
      child: Container(
        padding: const EdgeInsets.symmetric(vertical: 14, horizontal: 10),
        decoration: AppTheme.softCard(context),
        child: Column(
          children: [
            Container(
              width: 36,
              height: 36,
              decoration: BoxDecoration(
                color: color.withOpacity(0.16),
                borderRadius: BorderRadius.circular(11),
              ),
              child: Icon(icon, color: color, size: 19),
            ),
            const SizedBox(height: 8),
            Text(value,
                style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 15)),
            const SizedBox(height: 2),
            Text(label,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                    fontSize: 11.5,
                    color: dark ? Colors.white.withOpacity(0.55) : Colors.black54)),
          ],
        ),
      ),
    );
  }

  Widget _sectionLabel(String text, bool dark) {
    return Padding(
      padding: const EdgeInsets.only(left: 4),
      child: Text(
        text,
        style: TextStyle(
          fontSize: 11.5,
          fontWeight: FontWeight.w800,
          letterSpacing: 1.1,
          color: dark ? Colors.white.withOpacity(0.5) : Colors.black45,
        ),
      ),
    );
  }

  Widget _thinDivider(bool dark) {
    return Divider(
      height: 1,
      thickness: 1,
      indent: 64,
      color: dark ? Colors.white.withOpacity(0.06) : Colors.black.withOpacity(0.05),
    );
  }

  Widget _groupedTile({
    required IconData icon,
    required Color iconColor,
    required String title,
    required String subtitle,
    Widget? trailing,
    required VoidCallback onTap,
  }) {
    final dark = Theme.of(context).brightness == Brightness.dark;
    return ListTile(
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
      leading: Container(
        width: 38,
        height: 38,
        decoration: BoxDecoration(
          color: iconColor.withOpacity(0.14),
          borderRadius: BorderRadius.circular(11),
        ),
        child: Icon(icon, color: iconColor, size: 20),
      ),
      title: Text(title, style: const TextStyle(fontWeight: FontWeight.w600, fontSize: 14)),
      subtitle: Text(
        subtitle,
        maxLines: 1,
        overflow: TextOverflow.ellipsis,
        style: TextStyle(
            fontSize: 12,
            color: dark ? Colors.white.withOpacity(0.55) : Colors.black54),
      ),
      trailing: trailing ?? const Icon(Icons.chevron_right_rounded, size: 20),
      onTap: onTap,
    );
  }
}
