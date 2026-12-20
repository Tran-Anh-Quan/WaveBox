import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import '../core/theme/app_theme.dart';
import '../data/app_database.dart';
import '../models/playlist.dart';
import '../models/song.dart';
import '../player/player_controller.dart';
import '../widgets/ui_kit.dart';
import 'player_screen.dart';

class PlaylistsScreen extends StatefulWidget {
  final List<Song> allSongs;
  final bool embedded;
  const PlaylistsScreen({super.key, required this.allSongs, this.embedded = false});
  @override
  State<PlaylistsScreen> createState() => _PlaylistsScreenState();
}

class _PlaylistsScreenState extends State<PlaylistsScreen> {
  final AppDatabase _db = AppDatabase();
  List<Playlist> _lists = [];

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    _lists = await _db.getPlaylists();
    if (mounted) setState(() {});
  }

  Future<String?> _showPlaylistNameDialog({
    required String title,
    required String subtitle,
    required String hint,
    required String confirmLabel,
    required IconData icon,
    String initialValue = '',
  }) {
    final c = TextEditingController(text: initialValue);
    return showDialog<String>(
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
                  color: const Color(0xFFEC4899).withOpacity(dark ? 0.22 : 0.10),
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
                    GradientArt(size: 40, radius: 13, icon: icon, iconSize: 20),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            title,
                            style: const TextStyle(
                              fontSize: 17,
                              fontWeight: FontWeight.w800,
                            ),
                          ),
                          const SizedBox(height: 2),
                          Text(
                            subtitle,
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
                TextField(
                  controller: c,
                  autofocus: true,
                  textInputAction: TextInputAction.done,
                  onSubmitted: (v) => Navigator.pop(ctx, v.trim()),
                  decoration: InputDecoration(
                    hintText: hint,
                    hintStyle: TextStyle(
                      color: dark ? Colors.white.withOpacity(0.42) : Colors.black45,
                      fontSize: 14,
                    ),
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
                          'Hủy',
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
                          onTap: () => Navigator.pop(ctx, c.text.trim()),
                          child: Ink(
                            padding: const EdgeInsets.symmetric(vertical: 12),
                            decoration: AppTheme.gradientBox(radius: 999),
                            child: Center(
                              child: Text(
                                confirmLabel,
                                style: const TextStyle(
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

  Future<void> _create() async {
    final name = await _showPlaylistNameDialog(
      title: 'Playlist mới',
      subtitle: 'Gom những bài hát hợp tâm trạng của bạn',
      hint: 'Ví dụ: Nhạc chill buổi tối',
      confirmLabel: 'Tạo',
      icon: Icons.queue_music_rounded,
    );
    if (name != null && name.isNotEmpty) {
      await _db.insertPlaylist(name);
      _load();
    }
  }

  @override
  Widget build(BuildContext context) {
    final content = Scaffold(
      backgroundColor: Colors.transparent,
      appBar: AppBar(
        automaticallyImplyLeading: !widget.embedded,
        backgroundColor: Colors.transparent,
        title: Text('Playlist của tôi${_lists.isEmpty ? '' : ' (${_lists.length})'}'),
      ),
      body: _lists.isEmpty
          ? EmptyState(
              icon: Icons.queue_music_rounded,
              title: 'Chưa có playlist nào',
              subtitle: 'Tạo playlist đầu tiên để gom nhạc theo tâm trạng.',
              actionLabel: 'Tạo playlist',
              onAction: _create,
            )
          : ListView.builder(
              padding: const EdgeInsets.only(top: 10, bottom: 24),
              itemCount: _lists.length + 1,
              itemBuilder: (_, i) {
                if (i == _lists.length) {
                  return Padding(
                    padding: const EdgeInsets.only(top: 14, bottom: 8),
                    child: Center(
                      child: GradientPillButton(
                        icon: Icons.add_rounded,
                        label: 'Tạo playlist mới',
                        onTap: _create,
                      ),
                    ),
                  );
                }
                final p = _lists[i];
                return Container(
                  margin: const EdgeInsets.symmetric(horizontal: 14, vertical: 6),
                  decoration: AppTheme.softCard(context, radius: 22),
                  child: ListTile(
                    shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(22)),
                    contentPadding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
                    leading: const GradientArt(
                      size: 52,
                      radius: 15,
                      icon: Icons.queue_music_rounded,
                      iconSize: 26,
                    ),
                    title: Text(p.name,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 15.5)),
                    subtitle: Padding(
                      padding: const EdgeInsets.only(top: 3),
                      child: Text(
                        '${_fmtDate(p.createdAt)}${p.isSynced ? '' : ' • Chờ đồng bộ'}',
                        style: TextStyle(
                          fontSize: 12.5,
                          color: Theme.of(context).brightness == Brightness.dark
                              ? Colors.white.withOpacity(0.55)
                              : Colors.black54,
                        ),
                      ),
                    ),
                    trailing: PopupMenuButton<String>(
                      icon: const Icon(Icons.more_vert_rounded),
                      onSelected: (v) {
                        if (v == 'rename') _rename(p);
                        if (v == 'delete') _confirmDelete(p);
                      },
                      itemBuilder: (_) => const [
                        PopupMenuItem(value: 'rename', child: Text('Đổi tên')),
                        PopupMenuItem(value: 'delete', child: Text('Xóa')),
                      ],
                    ),
                    onTap: () => Navigator.push(
                      context,
                      MaterialPageRoute(
                        builder: (_) => PlaylistDetailScreen(playlist: p, allSongs: widget.allSongs),
                      ),
                    ).then((_) => _load()),
                  ),
                );
              },
            ),
    );
    return widget.embedded ? content : AuroraBackground(child: content);
  }

  Future<void> _rename(Playlist p) async {
    final name = await _showPlaylistNameDialog(
      title: 'Đổi tên playlist',
      subtitle: 'Nhập tên mới cho playlist của bạn',
      hint: 'Tên mới',
      confirmLabel: 'Lưu',
      icon: Icons.edit_rounded,
      initialValue: p.name,
    );
    if (name != null && name.isNotEmpty && p.id != null) {
      await _db.renamePlaylist(p.id!, name);
      _load();
    }
  }

  Future<void> _confirmDelete(Playlist p) async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (_) => AlertDialog(
        title: const Text('Xóa playlist?'),
        content: Text('Xóa "${p.name}" khỏi thư viện? Bài hát gốc vẫn giữ nguyên.'),
        actions: [
          TextButton(onPressed: () => Navigator.pop(context, false), child: const Text('Hủy')),
          FilledButton(onPressed: () => Navigator.pop(context, true), child: const Text('Xóa')),
        ],
      ),
    );
    if (ok == true && p.id != null) {
      await _db.deletePlaylist(p.id!);
      _load();
    }
  }

  String _fmtDate(int ms) {
    final d = DateTime.fromMillisecondsSinceEpoch(ms);
    return '${d.day}/${d.month}/${d.year}';
  }
}

class PlaylistDetailScreen extends StatefulWidget {
  final Playlist playlist;
  final List<Song> allSongs;
  const PlaylistDetailScreen({super.key, required this.playlist, required this.allSongs});
  @override
  State<PlaylistDetailScreen> createState() => _PlaylistDetailScreenState();
}

class _PlaylistDetailScreenState extends State<PlaylistDetailScreen> {
  final AppDatabase _db = AppDatabase();
  List<Song> _songs = [];

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    final loaded = await _db.getPlaylistSongs(widget.playlist.id ?? -1);
    final byId = {for (final s in widget.allSongs) s.id: s};
    _songs = loaded.map((s) {
      if (s.artUri != null && s.artUri!.isNotEmpty) return s;
      final match = byId[s.id];
      return (match?.artUri != null && match!.artUri!.isNotEmpty)
          ? s.copyWith(artUri: match.artUri)
          : s;
    }).toList();
    if (mounted) setState(() {});
  }

  Future<void> _addSongs() async {
    await showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      showDragHandle: true,
      builder: (_) => DraggableScrollableSheet(
        expand: false,
        initialChildSize: 0.85,
        builder: (_, ctrl) {
          if (widget.allSongs.isEmpty) {
            return const EmptyState(icon: Icons.music_off_outlined, title: 'Chưa có bài hát nào');
          }
          return ListView.builder(
            controller: ctrl,
            padding: const EdgeInsets.only(top: 8, bottom: 24),
            itemCount: widget.allSongs.length,
            itemBuilder: (_, i) {
              final s = widget.allSongs[i];
              final added = _songs.any((e) => e.id == s.id);
              return ListTile(
                leading: SongArt(artUri: s.artUri, size: 44, radius: 12, iconSize: 20),
                title: Text(s.title, maxLines: 1, overflow: TextOverflow.ellipsis,
                    style: const TextStyle(fontWeight: FontWeight.w600, fontSize: 14)),
                subtitle: Text(s.artist, maxLines: 1),
                trailing: added
                    ? const Icon(Icons.check_circle_rounded, color: Colors.greenAccent)
                    : const Icon(Icons.add_circle_outline_rounded),
                onTap: added
                    ? null
                    : () async {
                        await _db.addToPlaylist(widget.playlist.id ?? -1, s);
                        _load();
                        if (mounted) Navigator.pop(context);
                      },
              );
            },
          );
        },
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return AuroraBackground(
      child: Scaffold(
        backgroundColor: Colors.transparent,
        appBar: AppBar(
          backgroundColor: Colors.transparent,
          title: Text(widget.playlist.name, maxLines: 1, overflow: TextOverflow.ellipsis),
          actions: [
            Padding(
              padding: const EdgeInsets.only(right: 14),
              child: GradientPillButton(
                icon: Icons.add_rounded,
                label: 'Thêm bài',
                onTap: _addSongs,
              ),
            ),
          ],
        ),
        body: Column(
        children: [
          GradientHeaderCard(
            icon: Icons.queue_music_rounded,
            title: widget.playlist.name,
            subtitle: '${_songs.length} bài hát',
            trailing: IconButton(
              icon: const Icon(Icons.play_circle_fill_rounded, color: Colors.white, size: 46),
              tooltip: _songs.isEmpty ? 'Playlist trống' : 'Phát playlist',
              onPressed: _songs.isEmpty
                  ? null
                  : () {
                      context.read<PlayerController>().setQueue(_songs, startAt: 0);
                      Navigator.push(context, MaterialPageRoute(builder: (_) => const PlayerScreen()));
                    },
            ),
          ),
          Expanded(
            child: _songs.isEmpty
                ? EmptyState(
                    icon: Icons.music_note_outlined,
                    title: 'Playlist trống',
                    subtitle: 'Thêm bài hát yêu thích vào playlist này.',
                    actionLabel: 'Thêm bài',
                    onAction: _addSongs,
                  )
                : ListView.builder(
                    padding: const EdgeInsets.only(bottom: 24),
                    itemCount: _songs.length,
                    itemBuilder: (_, i) {
                      final s = _songs[i];
                      return Dismissible(
                        key: ValueKey('${s.id}_$i'),
                        background: Container(
                            margin: const EdgeInsets.symmetric(horizontal: 12, vertical: 5),
                            decoration: BoxDecoration(color: Colors.redAccent, borderRadius: BorderRadius.circular(20)),
                            alignment: Alignment.centerRight,
                            padding: const EdgeInsets.only(right: 20),
                            child: const Icon(Icons.delete_rounded, color: Colors.white)),
                        direction: DismissDirection.endToStart,
                        onDismissed: (_) async {
                          await _db.removeFromPlaylist(widget.playlist.id ?? -1, s.id);
                          _load();
                        },
                        child: Container(
                          margin: const EdgeInsets.symmetric(horizontal: 12, vertical: 5),
                          decoration: AppTheme.softCard(context),
                          child: ListTile(
                            shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
                            contentPadding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                            leading: Stack(
                              children: [
                                SongArt(artUri: s.artUri, size: 48, radius: 13, iconSize: 22),
                                Positioned(
                                  left: 3,
                                  bottom: 3,
                                  child: Container(
                                    padding: const EdgeInsets.symmetric(horizontal: 5, vertical: 1.5),
                                    decoration: BoxDecoration(
                                      color: Colors.black.withOpacity(0.58),
                                      borderRadius: BorderRadius.circular(999),
                                    ),
                                    child: Text(
                                      '${i + 1}',
                                      style: const TextStyle(
                                        color: Colors.white,
                                        fontSize: 9.5,
                                        fontWeight: FontWeight.w800,
                                      ),
                                    ),
                                  ),
                                ),
                              ],
                            ),
                            title: Text(s.title, maxLines: 1, overflow: TextOverflow.ellipsis,
                                style: const TextStyle(fontWeight: FontWeight.w600, fontSize: 14)),
                            subtitle: Text(s.artist, maxLines: 1),
                            trailing: const Icon(Icons.drag_handle_rounded, size: 18),
                            onTap: () {
                              context.read<PlayerController>().setQueue(_songs, startAt: i);
                              Navigator.push(context,
                                  MaterialPageRoute(builder: (_) => const PlayerScreen()));
                            },
                          ),
                        ),
                      );
                    },
                  ),
          ),
        ],
      ),
    ),
    );
  }
}
