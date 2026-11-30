import 'dart:async';

import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import '../core/theme/app_theme.dart';
import '../data/app_database.dart';
import '../models/catalog.dart';
import '../models/song.dart';
import '../player/player_controller.dart';
import '../services/download_service.dart';
import '../widgets/ui_kit.dart';
import 'player_screen.dart';

class SearchScreen extends StatefulWidget {
  final List<Song> songs;
  const SearchScreen({super.key, required this.songs});
  @override
  State<SearchScreen> createState() => _SearchScreenState();
}

class _SearchScreenState extends State<SearchScreen> with SingleTickerProviderStateMixin {
  late TabController _tabs;
  final TextEditingController _queryCtrl = TextEditingController();
  String q = '';
  int? genreId;
  List<Genre> genres = [];
  List<Song> cacheResult = [];

  /// Debounce cho truy vấn DB: gõ mỗi ký tự sẽ gọi `searchCache` vào SQLite.
  /// Chờ ngừng 300ms mới query để tránh dội DB khi gõ nhanh.
  Timer? _searchDebounce;

  @override
  void initState() {
    super.initState();
    _tabs = TabController(length: 4, vsync: this);
    AppDatabase().getGenres().then((g) {
      if (mounted) setState(() => genres = g);
    });
  }

  @override
  void dispose() {
    _searchDebounce?.cancel();
    _queryCtrl.dispose();
    _tabs.dispose();
    super.dispose();
  }

  /// Kết quả lọc trong bộ nhớ.
  ///
  /// Được tính 1 lần mỗi lần build thay vì mỗi tab gọi lại (4 lần quét
  /// toàn bộ danh sách cho cùng một từ khoá).
  List<Song>? _memCache;
  String _memKey = '';

  List<Song> get _inMemory {
    final k = q.trim().toLowerCase();
    final key = '$k|$genreId|${widget.songs.length}';
    final cached = _memCache;
    if (cached != null && _memKey == key) return cached;
    final result = widget.songs
        .where((s) =>
            (k.isEmpty ||
                s.title.toLowerCase().contains(k) ||
                s.artist.toLowerCase().contains(k) ||
                s.album.toLowerCase().contains(k)) &&
            (genreId == null || s.genreId == genreId))
        .toList();
    _memCache = result;
    _memKey = key;
    return result;
  }

  /// Lên lịch truy vấn DB sau một khoảng lặng ngắn.
  void _scheduleSearchCache() {
    _searchDebounce?.cancel();
    _searchDebounce = Timer(const Duration(milliseconds: 300), _searchCache);
  }

  Future<void> _searchCache() async {
    final keyword = q;
    final genre = genreId;
    final r = await AppDatabase().searchCache(keyword, genreId: genre);
    if (!mounted) return;
    // Bỏ qua kết quả đã lỗi thời (người dùng đã gõ tiếp).
    if (keyword != q || genre != genreId) return;
    setState(() => cacheResult = r);
  }

  List<Song> _byTab(int tab) {
    final src = _inMemory;
    final k = q.trim().toLowerCase();
    switch (tab) {
      case 1:
        return src.where((s) => s.artist.toLowerCase().contains(k)).toList();
      case 2:
        return src.where((s) => s.album.toLowerCase().contains(k)).toList();
      case 3:
        return cacheResult;
      default:
        return src.where((s) => s.title.toLowerCase().contains(k) || k.isEmpty).toList();
    }
  }

  static const _tabLabels = ['Bài hát', 'Nghệ sĩ', 'Album', 'Đã lưu'];

  @override
  Widget build(BuildContext context) {
    final dark = Theme.of(context).brightness == Brightness.dark;
    return AuroraBackground(
      child: Scaffold(
        backgroundColor: Colors.transparent,
        appBar: AppBar(
          backgroundColor: Colors.transparent,
          title: const Text('Tìm kiếm'),
        ),
        body: Column(
          children: [
            // ── Ô tìm kiếm kính mờ ──
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 4, 16, 6),
              child: TextField(
                controller: _queryCtrl,
                autofocus: true,
                textInputAction: TextInputAction.search,
                decoration: InputDecoration(
                  prefixIcon: Icon(
                    Icons.search_rounded,
                    color: dark ? Colors.white60 : Colors.black54,
                  ),
                  hintText: 'Tên bài hát, nghệ sĩ, album...',
                  hintStyle: TextStyle(
                    color: dark
                        ? Colors.white.withOpacity(0.45)
                        : Colors.black45,
                  ),
                  filled: true,
                  fillColor: dark
                      ? Colors.white.withOpacity(0.07)
                      : Colors.white.withOpacity(0.88),
                  contentPadding:
                      const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
                  enabledBorder: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(18),
                    borderSide: BorderSide(
                      color: dark
                          ? Colors.white.withOpacity(0.15)
                          : Colors.black.withOpacity(0.08),
                    ),
                  ),
                  focusedBorder: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(18),
                    borderSide: const BorderSide(
                        color: Color(0xFFEC4899), width: 1.4),
                  ),
                  suffixIcon: q.isEmpty
                      ? null
                      : IconButton(
                          icon: const Icon(Icons.clear_rounded, size: 18),
                          onPressed: () {
                            _queryCtrl.clear();
                            setState(() => q = '');
                            _searchCache();
                          },
                        ),
                ),
                onChanged: (v) {
                  setState(() => q = v);
                  _scheduleSearchCache();
                },
              ),
            ),

            // ── Hàng Tab phân loại (Bài hát / Nghệ sĩ / Album / Đã lưu) ──
            AnimatedBuilder(
              animation: _tabs,
              builder: (_, __) => SizedBox(
                height: 46,
                child: ListView.builder(
                  scrollDirection: Axis.horizontal,
                  padding:
                      const EdgeInsets.symmetric(horizontal: 16, vertical: 5),
                  itemCount: _tabLabels.length,
                  itemBuilder: (_, i) => _pillChip(
                    _tabLabels[i],
                    _tabs.index == i,
                    () => _tabs.animateTo(i),
                    dark,
                  ),
                ),
              ),
            ),

            // ── Hàng Tag lọc thể loại ──
            SizedBox(
              height: 46,
              child: ListView(
                scrollDirection: Axis.horizontal,
                padding:
                    const EdgeInsets.symmetric(horizontal: 16, vertical: 5),
                children: [
                  _pillChip(
                    'Tất cả thể loại',
                    genreId == null,
                    () {
                      setState(() => genreId = null);
                      _searchCache();
                    },
                    dark,
                  ),
                  for (final g in genres)
                    _pillChip(
                      g.name,
                      genreId == g.id,
                      () {
                        setState(() => genreId = g.id);
                        _searchCache();
                      },
                      dark,
                    ),
                ],
              ),
            ),

            Expanded(
              child: TabBarView(
                controller: _tabs,
                children: [for (var t = 0; t < 4; t++) _resultList(_byTab(t), t)],
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _pillChip(String label, bool selected, VoidCallback onTap, bool dark) {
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
            child: Center(
              child: Text(
                label,
                style: TextStyle(
                  fontSize: 13,
                  fontWeight: selected ? FontWeight.w700 : FontWeight.w500,
                  color: selected
                      ? Colors.white
                      : (dark ? Colors.white.withOpacity(0.85) : Colors.black87),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }

  Widget _resultList(List<Song> res, int tab) {
    if (q.trim().isEmpty && tab != 3) {
      return const EmptyState(
        icon: Icons.search_rounded,
        title: 'Tìm nhạc bạn thích',
        subtitle: 'Nhập tên bài hát, nghệ sĩ hoặc album ở khung phía trên.',
      );
    }
    if (res.isEmpty) {
      return EmptyState(
        icon: Icons.sentiment_dissatisfied_outlined,
        title: 'Không tìm thấy kết quả',
        subtitle: 'Thử từ khóa khác hoặc bỏ lọc thể loại.',
        actionLabel: 'Xóa lọc',
        onAction: () {
          setState(() => genreId = null);
          _searchCache();
        },
      );
    }
    return ListView.builder(
      padding: const EdgeInsets.only(top: 8, bottom: 16),
      itemCount: res.length,
      itemBuilder: (_, i) {
        final s = res[i];
        return SongTile(
          song: s,
          index: i,
          isFav: false,
          onPlay: () {
            context.read<PlayerController>().setQueue(res, startAt: i);
            Navigator.push(context, MaterialPageRoute(builder: (_) => const PlayerScreen()));
          },
          onToggleFav: () {},
          onDetail: () {
            Navigator.push(context, MaterialPageRoute(builder: (_) => SongDetailScreen(song: s)));
          },
        );
      },
    );
  }
}
