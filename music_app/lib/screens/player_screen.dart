import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:provider/provider.dart';
import '../core/theme/app_theme.dart';
import '../data/app_database.dart';
import '../models/catalog.dart';
import '../models/song.dart';
import '../player/player_controller.dart';
import '../services/download_service.dart';
import '../services/lyrics_service.dart';
import '../widgets/mini_player.dart';
import '../widgets/ui_kit.dart';

class PlayerScreen extends StatefulWidget {
  const PlayerScreen({super.key});
  @override
  State<PlayerScreen> createState() => _PlayerScreenState();
}

class _PlayerScreenState extends State<PlayerScreen>
    with SingleTickerProviderStateMixin {
  int _page = 1;
  PageController? _pageCtrl;
  AnimationController? _discCtrl;

  PageController get _pager => _pageCtrl ??= PageController(initialPage: 1);
  AnimationController get _disc => _discCtrl ??= AnimationController(
        vsync: this,
        duration: const Duration(seconds: 18),
      );

  Set<int> _favIds = {};
  List<Genre> _genres = [];
  List<Song> _suggestedPool = [];

  @override
  void initState() {
    super.initState();
    _pager;
    _disc;
    _loadMeta();
    Future.delayed(const Duration(seconds: 30), _tick);
  }

  Future<void> _loadMeta() async {
    final db = AppDatabase();
    final favs = await db.getFavoriteIds();
    final genres = await db.getGenres();
    final cached = await db.searchCache('');
    if (!mounted) return;
    setState(() {
      _favIds = favs;
      _genres = genres;
      _suggestedPool = cached;
    });
  }

  void _tick() {
    if (!mounted) return;
    setState(() {});
    Future.delayed(const Duration(seconds: 30), _tick);
  }

  @override
  void dispose() {
    _pageCtrl?.dispose();
    _discCtrl?.dispose();
    super.dispose();
  }

  Future<void> _toggleFav(Song s) async {
    final next = !_favIds.contains(s.id);
    await AppDatabase().toggleFavorite(s, next);
    if (!mounted) return;
    setState(() {
      if (next) {
        _favIds.add(s.id);
      } else {
        _favIds.remove(s.id);
      }
    });
  }

  String _genreName(int? id) {
    if (id == null) return 'Chưa phân loại';
    for (final g in _genres) {
      if (g.id == id) return g.name;
    }
    return 'V-Pop / Nhạc trẻ';
  }

  List<Song> _buildSuggestions(PlayerController pc, Song current) {
    final seen = <int>{current.id};
    final out = <Song>[];
    for (final q in pc.queue) {
      if (seen.add(q.id)) out.add(q);
    }
    for (final s in _suggestedPool) {
      if (seen.add(s.id)) out.add(s);
      if (out.length >= 12) break;
    }
    return out;
  }

  @override
  Widget build(BuildContext context) {
    final pc = context.watch<PlayerController>();
    final s = pc.current;
    final dark = Theme.of(context).brightness == Brightness.dark;

    if (s == null) {
      _discCtrl?.stop();
      return AuroraBackground(
        child: Scaffold(
          backgroundColor: Colors.transparent,
          appBar: AppBar(
            backgroundColor: Colors.transparent,
            title: const Text('Đang phát'),
          ),
          body: const EmptyState(
            icon: Icons.music_off_outlined,
            title: 'Chưa có bài nào',
            subtitle: 'Hãy chọn một bài hát để bắt đầu phát.',
          ),
        ),
      );
    }

    // Điều khiển đĩa xoay theo trạng thái phát nhạc (chỉ xoay khi thực sự đang phát)
    final disc = _disc;
    if (pc.playing && !pc.loading && pc.error == null) {
      if (!disc.isAnimating) disc.repeat();
    } else {
      if (disc.isAnimating) disc.stop();
    }

    final remain =
        pc.sleepUntil == null ? null : pc.sleepUntil!.difference(DateTime.now());

    return AuroraBackground(
      child: Scaffold(
        backgroundColor: Colors.transparent,
        body: SafeArea(
          child: Column(
            children: [
              // ── 1. Header cố định + chỉ báo 2 trang ──
              Padding(
                padding: const EdgeInsets.fromLTRB(14, 6, 10, 0),
                child: Row(
                  children: [
                    IconButton(
                      onPressed: () => Navigator.pop(context),
                      icon: const Icon(Icons.keyboard_arrow_down_rounded,
                          size: 30),
                      tooltip: 'Thu gọn',
                    ),
                    Expanded(
                      child: Column(
                        children: [
                          Text(
                            _page == 1
                                ? 'PHÁT TỪ'
                                : (_page == 0 ? 'Thông tin' : 'Lời bài hát'),
                            style: TextStyle(
                              fontSize: _page == 1 ? 11 : 15,
                              letterSpacing: _page == 1 ? 2 : 0.2,
                              fontWeight:
                                  _page == 1 ? FontWeight.w600 : FontWeight.w800,
                              color: _page == 1
                                  ? (dark ? Colors.white60 : Colors.black54)
                                  : null,
                            ),
                          ),
                          if (_page == 1) ...[
                            const SizedBox(height: 1),
                            const Text(
                              'Wavebox Player',
                              style: TextStyle(
                                  fontWeight: FontWeight.w800, fontSize: 14),
                            ),
                          ],
                          const SizedBox(height: 5),
                          // Chỉ báo 3 trang (Thông tin - Đĩa nhạc - Lời bài hát)
                          Row(
                            mainAxisAlignment: MainAxisAlignment.center,
                            children: [
                              _pageDot(_page == 0, dark),
                              const SizedBox(width: 5),
                              _pageDot(_page == 1, dark),
                              const SizedBox(width: 5),
                              _pageDot(_page == 2, dark),
                            ],
                          ),
                        ],
                      ),
                    ),
                    IconButton(
                      icon: const Icon(Icons.more_horiz_rounded),
                      tooltip: 'Tùy chọn',
                      onPressed: () => _openMenuSheet(context, pc, s),
                    ),
                  ],
                ),
              ),

              // ── 2. PageView 3 trang: Thông tin <-> Đĩa tròn quay (giữa) <-> Lời bài hát ──
              Expanded(
                child: PageView(
                  controller: _pager,
                  onPageChanged: (i) => setState(() => _page = i),
                  children: [
                    _buildInfoPage(context, pc, s, dark),
                    _buildDiscPage(context, pc, s, dark),
                    _LyricsPage(song: s, pc: pc),
                  ],
                ),
              ),

              // ── 3. Thanh tua & Điều khiển phát nhạc cố định bên dưới ──
              Padding(
                padding: const EdgeInsets.fromLTRB(20, 4, 20, 14),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    if (pc.error != null)
                      Container(
                        margin: const EdgeInsets.only(bottom: 8),
                        padding: const EdgeInsets.symmetric(
                            horizontal: 12, vertical: 8),
                        decoration: BoxDecoration(
                          color: Colors.red.withOpacity(0.14),
                          borderRadius: BorderRadius.circular(12),
                        ),
                        child: Text(
                          pc.error!,
                          textAlign: TextAlign.center,
                          style: const TextStyle(
                              color: Colors.redAccent, fontSize: 12),
                        ),
                      ),
                    _SeekBar(pc: pc),
                    const SizedBox(height: 8),
                    Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      crossAxisAlignment: CrossAxisAlignment.center,
                      children: [
                        _roundBtn(
                          context,
                          icon: Icons.shuffle_rounded,
                          active: pc.shuffle,
                          tooltip: 'Phát ngẫu nhiên',
                          onTap: pc.toggleShuffle,
                        ),
                        IconButton(
                          icon: const Icon(Icons.skip_previous_rounded,
                              size: 38),
                          tooltip: 'Bài trước',
                          onPressed: pc.previous,
                        ),
                        GestureDetector(
                          onTap: pc.toggle,
                          child: Container(
                            width: 64,
                            height: 64,
                            decoration: BoxDecoration(
                              shape: BoxShape.circle,
                              gradient: AppTheme.brandGradient,
                              border: Border.all(
                                color: Colors.white.withOpacity(0.55),
                                width: 2,
                              ),
                              boxShadow: [
                                BoxShadow(
                                  color: const Color(0xFFEC4899)
                                      .withOpacity(0.40),
                                  blurRadius: 20,
                                  offset: const Offset(0, 4),
                                ),
                              ],
                            ),
                            child: Icon(
                              pc.loading
                                  ? Icons.hourglass_bottom_rounded
                                  : (pc.playing
                                      ? Icons.pause_rounded
                                      : Icons.play_arrow_rounded),
                              color: Colors.white,
                              size: 36,
                            ),
                          ),
                        ),
                        IconButton(
                          icon: const Icon(Icons.skip_next_rounded, size: 38),
                          tooltip: 'Bài tiếp',
                          onPressed: pc.next,
                        ),
                        _roundBtn(
                          context,
                          icon: pc.repeat == PlayRepeat.one
                              ? Icons.repeat_one_rounded
                              : Icons.repeat_rounded,
                          active: pc.repeat != PlayRepeat.off,
                          tooltip: 'Chế độ lặp',
                          onTap: pc.cycleRepeat,
                        ),
                      ],
                    ),
                    if (remain != null)
                      Padding(
                        padding: const EdgeInsets.only(top: 8),
                        child: GestureDetector(
                          onTap: () => pc.setSleepTimer(null),
                          child: Container(
                            padding: const EdgeInsets.symmetric(
                                horizontal: 12, vertical: 4),
                            decoration: AppTheme.softCard(context, radius: 999),
                            child: Text(
                              'Hẹn giờ ngủ: còn ${remain.inMinutes + 1} phút (${_fmtTime(pc.sleepUntil!)}) • Chạm để hủy',
                              style: TextStyle(
                                fontSize: 11.5,
                                color: dark ? Colors.white70 : Colors.black54,
                              ),
                            ),
                          ),
                        ),
                      ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _pageDot(bool active, bool dark) {
    return AnimatedContainer(
      duration: const Duration(milliseconds: 220),
      width: active ? 16 : 6,
      height: 4,
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(999),
        color: active
            ? (dark ? Colors.white : AppTheme.seed)
            : (dark ? Colors.white30 : Colors.black26),
      ),
    );
  }

  /// Trang 0: Đĩa tròn quay + Tên bài hát + Yêu thích
  Widget _buildDiscPage(
      BuildContext context, PlayerController pc, Song s, bool dark) {
    final isFav = _favIds.contains(s.id);
    final size = (MediaQuery.of(context).size.width * 0.68).clamp(210.0, 285.0);

    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 24),
      child: Column(
        children: [
          const Spacer(flex: 2),
          // ── Đĩa tròn quay ──
          Hero(
            tag: 'art_${s.id}',
            child: RotationTransition(
              turns: _disc,
              child: Container(
                width: size,
                height: size,
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  border: Border.all(
                    color: dark
                        ? Colors.white.withOpacity(0.22)
                        : Colors.black.withOpacity(0.10),
                    width: 2.5,
                  ),
                  boxShadow: [
                    BoxShadow(
                      color: const Color(0xFFEC4899)
                          .withOpacity(dark ? 0.25 : 0.14),
                      blurRadius: 36,
                      spreadRadius: 4,
                    ),
                    BoxShadow(
                      color: Colors.black.withOpacity(0.35),
                      blurRadius: 24,
                      offset: const Offset(0, 12),
                    ),
                  ],
                ),
                child: Stack(
                  alignment: Alignment.center,
                  children: [
                    SongArt(
                      artUri: s.artUri,
                      size: size - 5,
                      radius: size,
                      iconSize: 88,
                    ),
                    // Lỗ tâm đĩa CD nhỏ tinh tế
                    Container(
                      width: 22,
                      height: 22,
                      decoration: BoxDecoration(
                        shape: BoxShape.circle,
                        color: dark
                            ? const Color(0xFF0A0614).withOpacity(0.85)
                            : Colors.white.withOpacity(0.9),
                        border: Border.all(
                          color: Colors.white.withOpacity(0.35),
                          width: 2,
                        ),
                      ),
                    ),
                    if (pc.loading)
                      Container(
                        decoration: BoxDecoration(
                          shape: BoxShape.circle,
                          color: Colors.black.withOpacity(0.35),
                        ),
                        child: const Center(
                          child: CircularProgressIndicator(color: Colors.white),
                        ),
                      ),
                  ],
                ),
              ),
            ),
          ),
          const Spacer(flex: 2),
          // ── Tên bài hát, Ca sĩ & nút Yêu thích ──
          Row(
            children: [
              IconButton(
                onPressed: () => _pager.animateToPage(
                  1,
                  duration: const Duration(milliseconds: 280),
                  curve: Curves.easeOutCubic,
                ),
                icon: Icon(
                  Icons.info_outline_rounded,
                  color: dark ? Colors.white60 : Colors.black54,
                ),
                tooltip: 'Thông tin & Gợi ý',
              ),
              Expanded(
                child: Column(
                  children: [
                    Text(
                      s.title,
                      textAlign: TextAlign.center,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                        fontSize: 20,
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                    const SizedBox(height: 4),
                    Text(
                      s.artist,
                      textAlign: TextAlign.center,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        fontSize: 14,
                        color: dark ? Colors.white60 : Colors.black54,
                      ),
                    ),
                  ],
                ),
              ),
              IconButton(
                onPressed: () => _toggleFav(s),
                icon: Icon(
                  isFav ? Icons.favorite_rounded : Icons.favorite_border_rounded,
                  color: isFav
                      ? const Color(0xFFEC4899)
                      : (dark ? Colors.white60 : Colors.black54),
                ),
                tooltip: isFav ? 'Bỏ yêu thích' : 'Yêu thích',
              ),
            ],
          ),
          const SizedBox(height: 8),
        ],
      ),
    );
  }

  /// Trang 1 (vuốt sang trái): Thông tin bài hát + Có thể bạn muốn nghe
  Widget _buildInfoPage(
      BuildContext context, PlayerController pc, Song s, bool dark) {
    final suggestions = _buildSuggestions(pc, s);
    return ListView(
      padding: const EdgeInsets.fromLTRB(16, 12, 16, 16),
      children: [
        // ── Card Thông tin bài hát ──
        Container(
          padding: const EdgeInsets.all(16),
          decoration: AppTheme.softCard(context, radius: 22),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  SongArt(artUri: s.artUri, size: 56, radius: 14, iconSize: 26),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          s.title,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(
                              fontWeight: FontWeight.w800, fontSize: 16),
                        ),
                        const SizedBox(height: 3),
                        Text(
                          s.artist,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                            fontSize: 13,
                            color: dark ? Colors.white60 : Colors.black54,
                          ),
                        ),
                        const SizedBox(height: 6),
                        SourcePill(
                            isOnline: s.isOnline, isDownloaded: s.isDownloaded),
                      ],
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 14),
              Divider(
                height: 1,
                color: dark
                    ? Colors.white.withOpacity(0.10)
                    : Colors.black.withOpacity(0.06),
              ),
              const SizedBox(height: 12),
              _metaRow('Album', s.album.isEmpty ? 'Single' : s.album, dark),
              _metaRow('Thể loại', _genreName(s.genreId), dark),
              _metaRow(
                  'Định dạng',
                  (s.format?.isNotEmpty == true ? s.format! : 'mp3')
                      .toUpperCase(),
                  dark),
              _metaRow(
                  'Cung cấp',
                  s.isOnline ? 'Backblaze B2 Cloud' : 'Thư viện thiết bị',
                  dark),
              if (s.fileSize > 0)
                _metaRow(
                    'Dung lượng',
                    '${(s.fileSize / 1048576).toStringAsFixed(1)} MB',
                    dark),
            ],
          ),
        ),

        const SizedBox(height: 20),

        // ── Có thể bạn muốn nghe ──
        Row(
          children: [
            const Text(
              'Có thể bạn muốn nghe',
              style: TextStyle(fontWeight: FontWeight.w800, fontSize: 17),
            ),
            const Spacer(),
            Text(
              '${suggestions.length} bài',
              style: TextStyle(
                fontSize: 12,
                color: dark ? Colors.white54 : Colors.black45,
              ),
            ),
          ],
        ),
        const SizedBox(height: 10),
        if (suggestions.isEmpty)
          Container(
            padding: const EdgeInsets.all(20),
            decoration: AppTheme.softCard(context, radius: 20),
            child: Text(
              'Chưa có bài hát gợi ý thêm.',
              textAlign: TextAlign.center,
              style: TextStyle(
                fontSize: 13,
                color: dark ? Colors.white54 : Colors.black45,
              ),
            ),
          )
        else
          for (var i = 0; i < suggestions.length; i++)
            Builder(builder: (_) {
              final item = suggestions[i];
              return Container(
                margin: const EdgeInsets.only(bottom: 8),
                decoration: AppTheme.softCard(context, radius: 18),
                child: ListTile(
                  shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(18)),
                  contentPadding:
                      const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                  leading: SongArt(
                    artUri: item.artUri,
                    size: 46,
                    radius: 12,
                    iconSize: 22,
                  ),
                  title: Text(
                    item.title,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(
                        fontWeight: FontWeight.w700, fontSize: 14),
                  ),
                  subtitle: Text(
                    item.artist,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      fontSize: 12,
                      color: dark ? Colors.white60 : Colors.black54,
                    ),
                  ),
                  trailing: IconButton(
                    icon: const Icon(Icons.play_circle_outline_rounded,
                        size: 24),
                    tooltip: 'Phát ngay',
                    onPressed: () =>
                        pc.setQueue([s, ...suggestions], startAt: i + 1),
                  ),
                  onTap: () => pc.setQueue([s, ...suggestions], startAt: i + 1),
                ),
              );
            }),
      ],
    );
  }

  Widget _metaRow(String label, String value, bool dark) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 4),
      child: Row(
        children: [
          SizedBox(
            width: 90,
            child: Text(
              label,
              style: TextStyle(
                fontSize: 13,
                color: dark ? Colors.white54 : Colors.black45,
              ),
            ),
          ),
          Expanded(
            child: Text(
              value,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w600),
            ),
          ),
        ],
      ),
    );
  }

  Widget _roundBtn(BuildContext context,
      {required IconData icon,
      required bool active,
      required String tooltip,
      required VoidCallback onTap}) {
    return Container(
      decoration: active
          ? BoxDecoration(
              color: const Color(0xFFEC4899).withOpacity(0.18),
              shape: BoxShape.circle)
          : null,
      child: IconButton(
        icon: Icon(icon,
            color: active
                ? const Color(0xFFEC4899)
                : (Theme.of(context).brightness == Brightness.dark
                    ? Colors.white70
                    : Colors.black54)),
        tooltip: tooltip,
        onPressed: onTap,
      ),
    );
  }

  String _fmtTime(DateTime t) =>
      '${t.hour.toString().padLeft(2, '0')}:${t.minute.toString().padLeft(2, '0')}';

  void _openMenuSheet(BuildContext context, PlayerController pc, Song s) {
    showModalBottomSheet(
      context: context,
      backgroundColor: Colors.transparent,
      builder: (ctx) {
        final dark = Theme.of(ctx).brightness == Brightness.dark;
        return Container(
          margin: const EdgeInsets.fromLTRB(12, 0, 12, 16),
          padding: const EdgeInsets.fromLTRB(16, 12, 16, 12),
          decoration: BoxDecoration(
            color: dark
                ? const Color(0xFF17112B).withOpacity(0.96)
                : Colors.white.withOpacity(0.97),
            borderRadius: BorderRadius.circular(26),
            border: Border.all(
              color: dark
                  ? Colors.white.withOpacity(0.16)
                  : Colors.black.withOpacity(0.08),
            ),
            boxShadow: [
              BoxShadow(
                color: const Color(0xFFEC4899).withOpacity(dark ? 0.22 : 0.10),
                blurRadius: 28,
                offset: const Offset(0, 8),
              ),
            ],
          ),
          child: SafeArea(
            top: false,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Container(
                  width: 38,
                  height: 4,
                  decoration: BoxDecoration(
                    color: dark ? Colors.white24 : Colors.black12,
                    borderRadius: BorderRadius.circular(999),
                  ),
                ),
                const SizedBox(height: 14),
                Row(
                  children: [
                    SongArt(
                        artUri: s.artUri, size: 46, radius: 12, iconSize: 22),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            s.title,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: const TextStyle(
                                fontWeight: FontWeight.w800, fontSize: 15),
                          ),
                          const SizedBox(height: 2),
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
                  ],
                ),
                const SizedBox(height: 12),
                Divider(
                  height: 1,
                  color: dark
                      ? Colors.white.withOpacity(0.08)
                      : Colors.black.withOpacity(0.06),
                ),
                const SizedBox(height: 6),
                _sheetItem(
                  ctx,
                  icon: _page == 1
                      ? Icons.info_outline_rounded
                      : Icons.album_rounded,
                  color: const Color(0xFFA78BFA),
                  title: _page == 1
                      ? 'Xem thông tin & gợi ý'
                      : 'Quay lại đĩa nhạc',
                  onTap: () {
                    Navigator.pop(ctx);
                    _pager.animateToPage(
                      _page == 1 ? 0 : 1,
                      duration: const Duration(milliseconds: 280),
                      curve: Curves.easeOutCubic,
                    );
                  },
                ),
                _sheetItem(
                  ctx,
                  icon: Icons.lyrics_outlined,
                  color: const Color(0xFFFDE047),
                  title: 'Lời bài hát',
                  onTap: () {
                    Navigator.pop(ctx);
                    _pager.animateToPage(
                      2,
                      duration: const Duration(milliseconds: 280),
                      curve: Curves.easeOutCubic,
                    );
                  },
                ),
                _sheetItem(
                  ctx,
                  icon: Icons.download_for_offline_outlined,
                  color: const Color(0xFF38BDF8),
                  title: 'Chi tiết & Tải về',
                  onTap: () {
                    Navigator.pop(ctx);
                    Navigator.push(
                      context,
                      MaterialPageRoute(
                        builder: (_) => SongDetailScreen(
                          song: s,
                          isFavorite: _favIds.contains(s.id),
                          onToggleFavorite: () => _toggleFav(s),
                        ),
                      ),
                    ).then((_) => _loadMeta());
                  },
                ),
                _sheetItem(
                  ctx,
                  icon: Icons.bedtime_outlined,
                  color: const Color(0xFFEC4899),
                  title: 'Hẹn giờ tắt nhạc',
                  onTap: () {
                    Navigator.pop(ctx);
                    _sleepDialog(context, pc);
                  },
                ),
              ],
            ),
          ),
        );
      },
    );
  }

  Widget _sheetItem(
    BuildContext context, {
    required IconData icon,
    required Color color,
    required String title,
    required VoidCallback onTap,
  }) {
    return ListTile(
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
      leading: Container(
        width: 38,
        height: 38,
        decoration: BoxDecoration(
          color: color.withOpacity(0.14),
          borderRadius: BorderRadius.circular(11),
        ),
        child: Icon(icon, color: color, size: 20),
      ),
      title: Text(
        title,
        style: const TextStyle(fontWeight: FontWeight.w600, fontSize: 14.5),
      ),
      trailing: const Icon(Icons.chevron_right_rounded, size: 20),
      onTap: onTap,
    );
  }

  void _sleepDialog(BuildContext context, PlayerController pc) {
    final custom = TextEditingController();
    showDialog(
      context: context,
      builder: (ctx) {
        final dark = Theme.of(ctx).brightness == Brightness.dark;
        return Dialog(
          backgroundColor: Colors.transparent,
          insetPadding: const EdgeInsets.symmetric(horizontal: 24),
          child: Container(
            padding: const EdgeInsets.fromLTRB(20, 20, 20, 18),
            decoration: BoxDecoration(
              color: dark
                  ? const Color(0xFF17112B).withOpacity(0.95)
                  : Colors.white.withOpacity(0.97),
              borderRadius: BorderRadius.circular(26),
              border: Border.all(
                color: dark
                    ? Colors.white.withOpacity(0.16)
                    : Colors.black.withOpacity(0.08),
              ),
              boxShadow: [
                BoxShadow(
                  color:
                      const Color(0xFFEC4899).withOpacity(dark ? 0.22 : 0.10),
                  blurRadius: 32,
                  offset: const Offset(0, 12),
                ),
              ],
            ),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Row(
                  children: [
                    const GradientArt(
                      size: 40,
                      radius: 13,
                      icon: Icons.bedtime_rounded,
                      iconSize: 20,
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          const Text(
                            'Hẹn giờ tắt nhạc',
                            style: TextStyle(
                              fontSize: 17,
                              fontWeight: FontWeight.w800,
                            ),
                          ),
                          const SizedBox(height: 2),
                          Text(
                            'Tự động dừng phát sau khoảng thời gian',
                            style: TextStyle(
                              fontSize: 12,
                              color: dark ? Colors.white60 : Colors.black54,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 16),
                Text(
                  'Chọn nhanh',
                  style: TextStyle(
                    fontWeight: FontWeight.w700,
                    fontSize: 12.5,
                    color: dark ? Colors.white70 : Colors.black54,
                  ),
                ),
                const SizedBox(height: 8),
                Wrap(
                  spacing: 8,
                  runSpacing: 8,
                  children: [
                    for (final m in [15, 30, 45, 60])
                      Material(
                        color: Colors.transparent,
                        child: InkWell(
                          borderRadius: BorderRadius.circular(999),
                          onTap: () {
                            pc.setSleepTimer(Duration(minutes: m));
                            Navigator.pop(ctx);
                          },
                          child: Container(
                            padding: const EdgeInsets.symmetric(
                                horizontal: 14, vertical: 8),
                            decoration: BoxDecoration(
                              color: dark
                                  ? Colors.white.withOpacity(0.08)
                                  : Colors.black.withOpacity(0.04),
                              borderRadius: BorderRadius.circular(999),
                              border: Border.all(
                                color: dark
                                    ? Colors.white.withOpacity(0.16)
                                    : Colors.black.withOpacity(0.08),
                              ),
                            ),
                            child: Text(
                              '$m phút',
                              style: const TextStyle(
                                fontSize: 13,
                                fontWeight: FontWeight.w600,
                              ),
                            ),
                          ),
                        ),
                      ),
                  ],
                ),
                const SizedBox(height: 14),
                Text(
                  'Tùy chỉnh',
                  style: TextStyle(
                    fontWeight: FontWeight.w700,
                    fontSize: 12.5,
                    color: dark ? Colors.white70 : Colors.black54,
                  ),
                ),
                const SizedBox(height: 8),
                TextField(
                  controller: custom,
                  keyboardType: TextInputType.number,
                  decoration: InputDecoration(
                    hintText: 'Nhập số phút, ví dụ 90',
                    hintStyle: TextStyle(
                      color:
                          dark ? Colors.white.withOpacity(0.42) : Colors.black45,
                      fontSize: 14,
                    ),
                    prefixIcon: const Icon(Icons.timer_outlined, size: 20),
                    filled: true,
                    fillColor: dark
                        ? Colors.white.withOpacity(0.06)
                        : Colors.black.withOpacity(0.03),
                    contentPadding: const EdgeInsets.symmetric(
                        horizontal: 16, vertical: 14),
                    enabledBorder: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(16),
                      borderSide: BorderSide(
                        color: dark
                            ? Colors.white.withOpacity(0.14)
                            : Colors.black.withOpacity(0.08),
                      ),
                    ),
                    focusedBorder: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(16),
                      borderSide: const BorderSide(
                          color: Color(0xFFEC4899), width: 1.5),
                    ),
                  ),
                ),
                const SizedBox(height: 18),
                Row(
                  children: [
                    Expanded(
                      child: OutlinedButton(
                        style: OutlinedButton.styleFrom(
                          shape: const StadiumBorder(),
                          padding: const EdgeInsets.symmetric(vertical: 12),
                          side: BorderSide(
                            color: dark
                                ? Colors.white.withOpacity(0.18)
                                : Colors.black.withOpacity(0.12),
                          ),
                        ),
                        onPressed: () => Navigator.pop(ctx),
                        child: Text(
                          'Đóng',
                          style: TextStyle(
                            fontWeight: FontWeight.w600,
                            color: dark ? Colors.white70 : Colors.black87,
                          ),
                        ),
                      ),
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: Material(
                        color: Colors.transparent,
                        child: InkWell(
                          borderRadius: BorderRadius.circular(999),
                          onTap: () {
                            final m = int.tryParse(custom.text.trim());
                            if (m != null && m > 0) {
                              pc.setSleepTimer(Duration(minutes: m));
                              Navigator.pop(ctx);
                            }
                          },
                          child: Ink(
                            padding: const EdgeInsets.symmetric(vertical: 12),
                            decoration: AppTheme.gradientBox(radius: 999),
                            child: const Center(
                              child: Text(
                                'Bắt đầu',
                                style: TextStyle(
                                  color: Colors.white,
                                  fontWeight: FontWeight.w700,
                                  fontSize: 14,
                                ),
                              ),
                            ),
                          ),
                        ),
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),
        );
      },
    );
  }
}

/// Thanh tua bài.
class _SeekBar extends StatefulWidget {
  final PlayerController pc;
  const _SeekBar({required this.pc});

  @override
  State<_SeekBar> createState() => _SeekBarState();
}

class _SeekBarState extends State<_SeekBar> {
  double? _dragValue;

  @override
  Widget build(BuildContext context) {
    final pc = widget.pc;
    final dark = Theme.of(context).brightness == Brightness.dark;
    return ValueListenableBuilder<Duration>(
      valueListenable: pc.positionNotifier,
      builder: (context, position, _) {
        final duration = pc.duration;
        final total = duration.inMilliseconds;
        final max = (total == 0 ? 1 : total).toDouble();
        final value = _dragValue ??
            (total == 0
                ? 0.0
                : position.inMilliseconds.clamp(0, total).toDouble());
        return Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            SliderTheme(
              data: SliderTheme.of(context).copyWith(
                trackHeight: 3,
                activeTrackColor: dark ? Colors.white : AppTheme.seed,
                inactiveTrackColor: dark
                    ? Colors.white.withOpacity(0.22)
                    : Colors.black.withOpacity(0.12),
                thumbColor: dark ? Colors.white : AppTheme.seed,
                thumbShape: const RoundSliderThumbShape(enabledThumbRadius: 6),
              ),
              child: Slider(
                value: value.clamp(0.0, max),
                max: max,
                onChanged: (v) => setState(() => _dragValue = v),
                onChangeEnd: (v) {
                  setState(() => _dragValue = null);
                  pc.seek(Duration(milliseconds: v.toInt()));
                },
              ),
            ),
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 6),
              child: Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Text(
                    fmt(Duration(milliseconds: value.toInt())),
                    style: TextStyle(
                      fontSize: 12,
                      fontWeight: FontWeight.w600,
                      color: dark ? Colors.white70 : Colors.black54,
                    ),
                  ),
                  Text(
                    fmt(duration),
                    style: TextStyle(
                      fontSize: 12,
                      fontWeight: FontWeight.w600,
                      color: dark ? Colors.white70 : Colors.black54,
                    ),
                  ),
                ],
              ),
            ),
          ],
        );
      },
    );
  }
}

/// Trang 2 (vuốt sang trái tiếp): Lời bài hát đồng bộ theo thời gian phát.
class _LyricsPage extends StatefulWidget {
  final Song song;
  final PlayerController pc;
  const _LyricsPage({required this.song, required this.pc});

  @override
  State<_LyricsPage> createState() => _LyricsPageState();
}

class _LyricsPageState extends State<_LyricsPage> {
  final ScrollController _scroll = ScrollController();
  LyricsData? _data;
  bool _loading = true;
  int _lastActive = -1;
  List<GlobalKey> _lineKeys = [];
  bool _userScrolling = false;
  Timer? _resumeScrollTimer;

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void didUpdateWidget(covariant _LyricsPage oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.song.id != widget.song.id) {
      _lastActive = -1;
      _load();
    }
  }

  @override
  void dispose() {
    _resumeScrollTimer?.cancel();
    _scroll.dispose();
    super.dispose();
  }

  Future<void> _load({bool forceRefresh = false}) async {
    final targetId = widget.song.id;
    setState(() => _loading = true);
    LyricsData? res;
    try {
      res = await LyricsService.instance
          .loadLyrics(widget.song, forceRefresh: forceRefresh);
    } catch (_) {
      res = null;
    }
    if (!mounted || widget.song.id != targetId) return;
    setState(() {
      _data = res;
      _lineKeys = List.generate(res?.lines.length ?? 0, (_) => GlobalKey());
      _loading = false;
      _lastActive = -1;
    });
  }

  void _scrollToActive(int idx) {
    if (_userScrolling || idx < 0 || idx >= _lineKeys.length) return;
    final ctx = _lineKeys[idx].currentContext;
    if (ctx == null) return;
    Scrollable.ensureVisible(
      ctx,
      alignment: 0.45,
      duration: const Duration(milliseconds: 380),
      curve: Curves.easeOutCubic,
    );
  }

  Future<void> _editLyricsDialog() async {
    final ctrl = TextEditingController(text: _data?.rawText ?? '');
    final saved = await showDialog<String>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Dán / Sửa lời bài hát'),
        content: SizedBox(
          width: double.maxFinite,
          child: TextField(
            controller: ctrl,
            maxLines: 12,
            minLines: 6,
            decoration: const InputDecoration(
              hintText:
                  'Dán lời bài hát hoặc định dạng .lrc\nVí dụ:\n[00:12.50] Câu hát đầu tiên...',
              border: OutlineInputBorder(),
            ),
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx),
            child: const Text('Hủy'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(ctx, ctrl.text),
            child: const Text('Lưu'),
          ),
        ],
      ),
    );
    Future.delayed(const Duration(milliseconds: 500), ctrl.dispose);
    if (saved == null || saved.trim().isEmpty) return;
    final res = await LyricsService.instance.saveCustomLyrics(widget.song, saved);
    if (!mounted || res == null) return;
    setState(() {
      _data = res;
      _lineKeys = List.generate(res.lines.length, (_) => GlobalKey());
      _lastActive = -1;
    });
  }

  @override
  Widget build(BuildContext context) {
    final dark = Theme.of(context).brightness == Brightness.dark;
    final s = widget.song;

    return Padding(
      padding: const EdgeInsets.fromLTRB(20, 8, 20, 8),
      child: Column(
        children: [
          // ── Thẻ bài hát thu gọn + nút sửa / tải lại lời ──
          Row(
            children: [
              SongArt(artUri: s.artUri, size: 46, radius: 10, iconSize: 22),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      s.title,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                          fontWeight: FontWeight.w800, fontSize: 15),
                    ),
                    const SizedBox(height: 2),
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
                icon: const Icon(Icons.edit_note_rounded, size: 22),
                tooltip: 'Dán / sửa lời bài hát',
                onPressed: _editLyricsDialog,
              ),
              IconButton(
                icon: const Icon(Icons.refresh_rounded, size: 20),
                tooltip: 'Tìm lại lời online',
                onPressed: _loading ? null : () => _load(forceRefresh: true),
              ),
            ],
          ),
          const SizedBox(height: 12),
          Expanded(child: _buildBody(dark)),
        ],
      ),
    );
  }

  Widget _buildBody(bool dark) {
    if (_loading) {
      return const Center(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            CircularProgressIndicator(strokeWidth: 2.5),
            SizedBox(height: 12),
            Text('Đang tìm lời bài hát...'),
          ],
        ),
      );
    }

    final data = _data;
    if (data == null || data.lines.isEmpty) {
      return Center(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(
              Icons.lyrics_outlined,
              size: 52,
              color: dark ? Colors.white38 : Colors.black38,
            ),
            const SizedBox(height: 12),
            Text(
              'Chưa tìm thấy lời bài hát',
              style: TextStyle(
                fontSize: 16,
                fontWeight: FontWeight.w700,
                color: dark ? Colors.white70 : Colors.black87,
              ),
            ),
            const SizedBox(height: 6),
            Text(
              'Bạn có thể thử tìm lại hoặc tự dán lời bài hát.',
              textAlign: TextAlign.center,
              style: TextStyle(
                fontSize: 13,
                color: dark ? Colors.white54 : Colors.black54,
              ),
            ),
            const SizedBox(height: 16),
            Wrap(
              spacing: 10,
              children: [
                OutlinedButton.icon(
                  onPressed: () => _load(forceRefresh: true),
                  icon: const Icon(Icons.refresh_rounded, size: 18),
                  label: const Text('Tìm lại'),
                ),
                FilledButton.icon(
                  onPressed: _editLyricsDialog,
                  icon: const Icon(Icons.edit_note_rounded, size: 18),
                  label: const Text('Thêm lời'),
                ),
              ],
            ),
          ],
        ),
      );
    }

    return ValueListenableBuilder<Duration>(
      valueListenable: widget.pc.positionNotifier,
      builder: (context, pos, _) {
        final active =
            data.isSynced ? LyricsService.activeIndex(data.lines, pos) : -1;
        if (active != _lastActive) {
          _lastActive = active;
          WidgetsBinding.instance.addPostFrameCallback((_) {
            if (mounted) _scrollToActive(active);
          });
        }

        return LayoutBuilder(
          builder: (context, constraints) {
            final topPad = constraints.maxHeight * 0.40;
            final bottomPad = constraints.maxHeight * 0.46;
            final activeColor =
                dark ? const Color(0xFFFDE047) : const Color(0xFFEC4899);
            final inactiveColor = dark ? Colors.white54 : Colors.black45;

            return ShaderMask(
              shaderCallback: (rect) => const LinearGradient(
                begin: Alignment.topCenter,
                end: Alignment.bottomCenter,
                colors: [
                  Colors.transparent,
                  Colors.white,
                  Colors.white,
                  Colors.transparent,
                ],
                stops: [0.0, 0.08, 0.88, 1.0],
              ).createShader(rect),
              blendMode: BlendMode.dstIn,
              child: NotificationListener<UserScrollNotification>(
                onNotification: (n) {
                  if (n.direction != ScrollDirection.idle) {
                    _userScrolling = true;
                    _resumeScrollTimer?.cancel();
                    _resumeScrollTimer = Timer(const Duration(seconds: 4), () {
                      _userScrolling = false;
                    });
                  }
                  return false;
                },
                child: SingleChildScrollView(
                  controller: _scroll,
                  padding: EdgeInsets.only(top: topPad, bottom: bottomPad),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      for (var i = 0; i < data.lines.length; i++)
                        GestureDetector(
                          key: _lineKeys[i],
                          behavior: HitTestBehavior.opaque,
                          onTap: data.lines[i].time == null
                              ? null
                              : () {
                                  _userScrolling = false;
                                  _resumeScrollTimer?.cancel();
                                  widget.pc.seek(data.lines[i].time!);
                                },
                          child: Container(
                            width: double.infinity,
                            padding: const EdgeInsets.symmetric(vertical: 8),
                            child: AnimatedDefaultTextStyle(
                              duration: const Duration(milliseconds: 220),
                              style: TextStyle(
                                fontSize: i == active ? 20 : 17.5,
                                height: 1.4,
                                fontWeight: i == active
                                    ? FontWeight.w800
                                    : FontWeight.w600,
                                color:
                                    i == active ? activeColor : inactiveColor,
                              ),
                              child: Text(data.lines[i].text),
                            ),
                          ),
                        ),
                    ],
                  ),
                ),
              ),
            );
          },
        );
      },
    );
  }
}
