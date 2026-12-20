import 'dart:io';
import 'package:flutter/material.dart';
import 'package:http/http.dart' as http;
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';

import '../core/theme/app_theme.dart';
import '../data/app_database.dart';
import '../models/song.dart';
import '../widgets/ui_kit.dart';
import 'artwork_cache_service.dart';
import 'audio_cache_service.dart';

class DownloadService {
  /// Thông báo toàn app mỗi khi có bài hát được tải về hoặc xóa bản tải.
  static final ValueNotifier<int> changes = ValueNotifier<int>(0);

  final AppDatabase db;
  DownloadService({required this.db});

  Future<String> downloadSong(Song s) async {
    final dir = await getApplicationDocumentsDirectory();
    if (!await dir.exists()) {
      await dir.create(recursive: true);
    }
    final ext = _extOf(s);
    var safe = s.title
        .replaceAll(RegExp(r'[\\/:*?"<>|]'), '_')
        .replaceAll(RegExp(r'\s+'), '_')
        .trim();
    if (safe.isEmpty) safe = 'song';
    if (safe.length > 50) safe = safe.substring(0, 50);
    final fileName = '${s.id}_$safe.$ext';
    final filePath = p.join(dir.path, fileName);

    final existing = File(filePath);
    if (await existing.exists() && await existing.length() > 0) {
      final localArt = await _cacheCoverForSong(s, filePath);
      await db.saveDownload(
          songId: s.id,
          filePath: filePath,
          format: ext,
          fileSize: await existing.length());
      await db.upsertSongCache(
          s.copyWith(isDownloaded: true, artUri: localArt ?? s.artUri));
      changes.value++;
      return filePath;
    }

    // Nếu bài hát đã được cache trọn vẹn khi phát online thì chép thẳng sang
    // thư mục downloads, vừa nhanh vừa hoạt động kể cả khi mạng chập chờn.
    final cached = await AudioCacheService.instance.cachedFile(s.data);
    if (cached != null && await cached.exists() && await cached.length() > 0) {
      await cached.copy(filePath);
    } else {
      final uri = Uri.tryParse(s.data.trim());
      if (uri == null || !uri.hasScheme) {
        throw Exception('Đường dẫn bài hát không hợp lệ');
      }

      // Tải theo luồng (streaming) thay vì gom toàn bộ file vào RAM.
      final tempFile = File('$filePath.part');
      final client = http.Client();
      try {
        final req = http.Request('GET', uri);
        final res = await client.send(req).timeout(const Duration(seconds: 30));
        if (res.statusCode < 200 || res.statusCode >= 300) {
          throw Exception('Tải thất bại (HTTP ${res.statusCode})');
        }
        final sink = tempFile.openWrite();
        try {
          await for (final chunk
              in res.stream.timeout(const Duration(seconds: 45))) {
            sink.add(chunk);
          }
          await sink.flush();
        } finally {
          await sink.close();
        }
        if (!await tempFile.exists() || await tempFile.length() <= 0) {
          throw Exception('Tệp tải về bị rỗng');
        }
        if (await existing.exists()) {
          await existing.delete();
        }
        await tempFile.rename(filePath);
      } catch (_) {
        if (await tempFile.exists()) {
          try {
            await tempFile.delete();
          } catch (_) {}
        }
        rethrow;
      } finally {
        client.close();
      }
    }
    final size = await File(filePath).length();
    final localArt = await _cacheCoverForSong(s, filePath);
    await db.saveDownload(
        songId: s.id, filePath: filePath, format: ext, fileSize: size);
    await db.upsertSongCache(
        s.copyWith(isDownloaded: true, artUri: localArt ?? s.artUri));
    await db.enqueueSync('DOWNLOAD_SONG', {
      'songId': s.id,
      'filePath': filePath,
      'fileSize': size,
      'format': ext,
    });
    changes.value++;
    return filePath;
  }

  Future<String?> _cacheCoverForSong(Song s, String audioFilePath) async {
    final fromUrl =
        await ArtworkCacheService.instance.downloadAndCache(s.id, s.artUri);
    if (fromUrl != null) return fromUrl;
    final embedded =
        await ArtworkCacheService.instance.extractId3Cover(audioFilePath);
    if (embedded != null && embedded.isNotEmpty) {
      return await ArtworkCacheService.instance.saveArtBytes(s.id, embedded);
    }
    return null;
  }

  Future<void> deleteDownload(Song s) async {
    final all = await db.getDownloads();
    final match =
        all.where((e) => (e['songId'] as num).toInt() == s.id).toList();
    for (final m in match) {
      final fp = '${m['filePath'] ?? ''}';
      try {
        final f = File(fp);
        if (fp.isNotEmpty && await f.exists()) await f.delete();
      } catch (_) {}
    }
    await ArtworkCacheService.instance.deleteArt(s.id);
    await db.removeDownload(s.id);
    await db.enqueueSync('DELETE_DOWNLOAD', {'songId': s.id});
    changes.value++;
  }

  String _extOf(Song s) {
    final fromData = s.data.split('.').isNotEmpty
        ? s.data.split('.').last.split('?').first.toLowerCase()
        : 'mp3';
    if (['mp3', 'wav', 'm4a', 'flac', 'ogg'].contains(fromData)) {
      return fromData;
    }
    return (s.format ?? 'mp3').toLowerCase();
  }

  static Future<Map<String, String>> fileInfo(String path) async {
    try {
      final f = File(path);
      final exists = await f.exists();
      if (!exists) return {'Tệp': 'không tồn tại', 'Đường dẫn': path};
      final size = await f.length();
      final ext = path.split('.').last.toUpperCase();
      return {
        'Đường dẫn': path,
        'Định dạng': ext,
        'Dung lượng': _fmtSize(size),
      };
    } catch (e) {
      return {'Lỗi': '$e'};
    }
  }

  static String _fmtSize(int bytes) {
    if (bytes <= 0) return '0 B';
    if (bytes < 1024) return '$bytes B';
    if (bytes < 1048576) return '${(bytes / 1024).toStringAsFixed(1)} KB';
    return '${(bytes / 1048576).toStringAsFixed(1)} MB';
  }
}

class SongDetailScreen extends StatefulWidget {
  final Song song;
  final bool isFavorite;
  final VoidCallback? onToggleFavorite;
  const SongDetailScreen(
      {super.key,
      required this.song,
      this.isFavorite = false,
      this.onToggleFavorite});

  @override
  State<SongDetailScreen> createState() => _SongDetailScreenState();
}

class _SongDetailScreenState extends State<SongDetailScreen> {
  Map<String, String>? _fileRows;
  bool _busy = false;
  late bool _isDownloaded;

  @override
  void initState() {
    super.initState();
    _isDownloaded = widget.song.isDownloaded;
    _load();
  }

  Future<void> _load() async {
    final downloadedPath = await AppDatabase().getDownloadPath(widget.song.id);
    if (downloadedPath != null) {
      final rows = await DownloadService.fileInfo(downloadedPath);
      if (mounted) {
        setState(() {
          _isDownloaded = true;
          _fileRows = rows;
        });
      }
      return;
    }
    if (widget.song.isOnline) return;
    final rows = await DownloadService.fileInfo(widget.song.data);
    if (mounted) setState(() => _fileRows = rows);
  }

  String get _duration {
    final d = Duration(milliseconds: widget.song.durationMs);
    final m = d.inMinutes.remainder(60).toString().padLeft(2, '0');
    final sec = d.inSeconds.remainder(60).toString().padLeft(2, '0');
    return '$m:$sec';
  }

  @override
  Widget build(BuildContext context) {
    final s = widget.song;
    final dark = Theme.of(context).brightness == Brightness.dark;
    return AuroraBackground(
      child: Scaffold(
        backgroundColor: Colors.transparent,
        appBar: AppBar(
          backgroundColor: Colors.transparent,
          title: const Text('Chi tiết bài hát'),
          actions: [
            IconButton(
              icon: Icon(
                  widget.isFavorite
                      ? Icons.favorite_rounded
                      : Icons.favorite_border_rounded,
                  color: widget.isFavorite ? const Color(0xFFEC4899) : null),
              onPressed: widget.onToggleFavorite,
              tooltip: widget.isFavorite ? 'Bỏ thích' : 'Thích',
            ),
          ],
        ),
        body: ListView(
          padding: const EdgeInsets.only(bottom: 28),
          children: [
            Container(
              margin: const EdgeInsets.fromLTRB(16, 8, 16, 0),
              height: 200,
              decoration: AppTheme.softCard(context, radius: 24),
              child: ClipRRect(
                borderRadius: BorderRadius.circular(24),
                child: Stack(
                  fit: StackFit.expand,
                  children: [
                    SongArt(
                      artUri: s.artUri,
                      size: 200,
                      radius: 24,
                      iconSize: 72,
                    ),
                    Container(
                      decoration: BoxDecoration(
                        gradient: LinearGradient(
                          colors: [
                            Colors.transparent,
                            Colors.black.withOpacity(0.45),
                          ],
                          begin: Alignment.topCenter,
                          end: Alignment.bottomCenter,
                        ),
                      ),
                    ),
                    Positioned(
                      left: 14,
                      bottom: 14,
                      child: SourcePill(
                          isOnline: s.isOnline, isDownloaded: _isDownloaded),
                    ),
                    Positioned(
                      right: 14,
                      top: 14,
                      child: Container(
                        padding: const EdgeInsets.symmetric(
                            horizontal: 10, vertical: 5),
                        decoration: BoxDecoration(
                            color: Colors.black.withOpacity(0.45),
                            borderRadius: BorderRadius.circular(999)),
                        child: Text(
                            (s.format ??
                                    s.data.split('.').last.split('?').first)
                                .toUpperCase(),
                            style: const TextStyle(
                                color: Colors.white,
                                fontSize: 11,
                                fontWeight: FontWeight.w700)),
                      ),
                    ),
                  ],
                ),
              ),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(20, 16, 20, 0),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(s.title,
                      style: const TextStyle(
                          fontSize: 22,
                          fontWeight: FontWeight.w800,
                          height: 1.25)),
                  const SizedBox(height: 4),
                  Text('${s.artist} • ${s.album}',
                      style: TextStyle(
                          fontSize: 14,
                          color: dark ? Colors.white60 : Colors.black54)),
                ],
              ),
            ),
            Container(
              margin: const EdgeInsets.fromLTRB(16, 14, 16, 0),
              padding: const EdgeInsets.fromLTRB(16, 10, 16, 10),
              decoration: AppTheme.softCard(context, radius: 22),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Text('Thông tin',
                      style:
                          TextStyle(fontWeight: FontWeight.w800, fontSize: 14)),
                  const SizedBox(height: 4),
                  DetailRow(
                      label: 'Nguồn',
                      value: s.isOnline
                          ? 'Trực tuyến — streaming'
                          : 'Bộ nhớ máy — offline'),
                  DetailRow(label: 'Nghệ sĩ', value: s.artist),
                  DetailRow(label: 'Album', value: s.album),
                  DetailRow(label: 'Thời lượng', value: _duration),
                  if (s.fileSize > 0)
                    DetailRow(
                        label: 'Dung lượng',
                        value: DownloadService._fmtSize(s.fileSize)),
                  DetailRow(
                      label: 'Trạng thái',
                      value: _isDownloaded
                          ? 'Đã tải về máy'
                          : 'Chưa tải về máy'),
                ],
              ),
            ),
            if (_fileRows != null)
              Container(
                margin: const EdgeInsets.fromLTRB(16, 10, 16, 0),
                padding: const EdgeInsets.fromLTRB(16, 10, 16, 10),
                decoration: AppTheme.softCard(context, radius: 22),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const Text('Tệp trên thiết bị',
                        style: TextStyle(
                            fontWeight: FontWeight.w800, fontSize: 14)),
                    const SizedBox(height: 4),
                    for (final e in _fileRows!.entries)
                      DetailRow(label: e.key, value: e.value),
                  ],
                ),
              ),
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 18, 16, 0),
              child: SizedBox(
                width: double.infinity,
                height: 50,
                child: Material(
                  color: Colors.transparent,
                  child: InkWell(
                    borderRadius: BorderRadius.circular(999),
                    onTap: _busy ? null : _onMainAction,
                    child: Ink(
                      decoration: _isDownloaded
                          ? BoxDecoration(
                              color: Colors.redAccent.withOpacity(0.16),
                              borderRadius: BorderRadius.circular(999),
                              border: Border.all(
                                  color: Colors.redAccent.withOpacity(0.5)),
                            )
                          : AppTheme.gradientBox(radius: 999),
                      child: Row(
                        mainAxisAlignment: MainAxisAlignment.center,
                        children: [
                          Icon(
                            _isDownloaded
                                ? Icons.delete_outline_rounded
                                : Icons.download_rounded,
                            color:
                                _isDownloaded ? Colors.redAccent : Colors.white,
                            size: 20,
                          ),
                          const SizedBox(width: 8),
                          Text(
                            _busy
                                ? 'Đang xử lý...'
                                : (_isDownloaded
                                    ? 'Xóa bản tải'
                                    : 'Tải về máy'),
                            style: TextStyle(
                              color: _isDownloaded
                                  ? Colors.redAccent
                                  : Colors.white,
                              fontWeight: FontWeight.w700,
                              fontSize: 15,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
              ),
            ),
            if (!s.isOnline && !_isDownloaded)
              Padding(
                padding: const EdgeInsets.fromLTRB(20, 10, 20, 0),
                child: Text('Bài này đã nằm trên máy nên không cần tải thêm.',
                    textAlign: TextAlign.center,
                    style: TextStyle(
                        fontSize: 12,
                        color: dark ? Colors.white54 : Colors.black54)),
              ),
          ],
        ),
      ),
    );
  }

  Future<void> _onMainAction() async {
    final s = widget.song;
    setState(() => _busy = true);
    try {
      final svc = DownloadService(db: AppDatabase());
      if (_isDownloaded) {
        await svc.deleteDownload(s);
        if (mounted) {
          setState(() {
            _isDownloaded = false;
            _fileRows = null;
          });
          ScaffoldMessenger.of(context).showSnackBar(const SnackBar(
              content: Text('Đã xóa bản tải để giải phóng bộ nhớ')));
          Navigator.pop(context, 'deleted');
        }
      } else {
        if (!s.isOnline) {
          if (mounted) {
            ScaffoldMessenger.of(context).showSnackBar(const SnackBar(
                content:
                    Text('Bài này đã nằm trên máy, không cần tải thêm')));
          }
        } else {
          await svc.downloadSong(s);
          if (mounted) {
            setState(() => _isDownloaded = true);
            ScaffoldMessenger.of(context).showSnackBar(const SnackBar(
                content: Text('Đã tải về máy để nghe offline')));
            Navigator.pop(context, 'downloaded');
          }
        }
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context)
            .showSnackBar(SnackBar(content: Text('Lỗi: $e')));
      }
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }
}
