import 'dart:convert';
import 'dart:io';

import 'package:http/http.dart' as http;
import 'package:path/path.dart' as p;

import '../data/app_database.dart';
import '../models/song.dart';

/// Một dòng lời bài hát, có thể kèm mốc thời gian đồng bộ (.lrc).
class LyricLine {
  final Duration? time;
  final String text;

  const LyricLine({this.time, required this.text});
}

/// Dữ liệu lời bài hát đã phân tích để hiển thị trên trình phát.
class LyricsData {
  final List<LyricLine> lines;
  final String rawText;
  final bool isSynced;
  final String source;

  const LyricsData({
    required this.lines,
    required this.rawText,
    required this.isSynced,
    required this.source,
  });
}

/// Tải, phân tích (.lrc / văn bản thường) và lưu cache lời bài hát.
class LyricsService {
  LyricsService._();
  static final LyricsService instance = LyricsService._();

  static final RegExp _timeTagRe =
      RegExp(r'\[(\d{1,3}):(\d{2})(?:[.:](\d{1,3}))?\]');
  static final RegExp _metaTagRe = RegExp(r'^\[[a-zA-Z]+:.*\]$');

  final AppDatabase _db = AppDatabase();
  final Map<int, LyricsData> _memCache = {};

  /// Phân tích chuỗi LRC hoặc văn bản thuần thành danh sách [LyricLine].
  static List<LyricLine> parse(String raw) {
    final timed = <LyricLine>[];
    final plain = <LyricLine>[];

    for (final rawLine in raw.replaceAll('\r\n', '\n').split('\n')) {
      final line = rawLine.trim();
      if (line.isEmpty) continue;
      final matches = _timeTagRe.allMatches(line).toList();
      if (matches.isEmpty) {
        if (!_metaTagRe.hasMatch(line)) {
          plain.add(LyricLine(text: line));
        }
        continue;
      }
      final lyricText = line.replaceAll(_timeTagRe, '').trim();
      if (lyricText.isEmpty) continue;
      for (final m in matches) {
        final min = int.tryParse(m.group(1) ?? '0') ?? 0;
        final sec = int.tryParse(m.group(2) ?? '0') ?? 0;
        final fracRaw = m.group(3) ?? '0';
        final ms = fracRaw.length == 3
            ? (int.tryParse(fracRaw) ?? 0)
            : fracRaw.length == 2
                ? (int.tryParse(fracRaw) ?? 0) * 10
                : (int.tryParse(fracRaw) ?? 0) * 100;
        timed.add(LyricLine(
          time: Duration(minutes: min, seconds: sec, milliseconds: ms),
          text: lyricText,
        ));
      }
    }

    if (timed.isNotEmpty) {
      timed.sort((a, b) => a.time!.compareTo(b.time!));
      return timed;
    }
    return plain;
  }

  /// Tìm chỉ số dòng lời đang hát ứng với [position].
  static int activeIndex(List<LyricLine> lines, Duration position) {
    if (lines.isEmpty) return -1;
    var lo = 0;
    var hi = lines.length - 1;
    var ans = -1;
    while (lo <= hi) {
      final mid = (lo + hi) >> 1;
      final t = lines[mid].time;
      if (t == null) return -1;
      if (t <= position) {
        ans = mid;
        lo = mid + 1;
      } else {
        hi = mid - 1;
      }
    }
    return ans;
  }

  LyricsData _buildData(String raw, String source) {
    final lines = parse(raw);
    final isSynced = lines.any((e) => e.time != null);
    return LyricsData(
      lines: lines,
      rawText: raw,
      isSynced: isSynced,
      source: source,
    );
  }

  /// Nạp lời bài hát theo thứ tự: bộ nhớ -> file .lrc cạnh file nhạc -> SQLite -> LRCLIB.
  Future<LyricsData?> loadLyrics(Song song, {bool forceRefresh = false}) async {
    if (!forceRefresh && _memCache.containsKey(song.id)) {
      return _memCache[song.id];
    }

    if (!forceRefresh) {
      final localLrc = await _readLocalLrc(song);
      if (localLrc != null) {
        final data = _buildData(localLrc, 'local_lrc');
        if (data.lines.isNotEmpty) {
          _memCache[song.id] = data;
          return data;
        }
      }

      final cached = await _db.getLyrics(song.id);
      if (cached != null) {
        final data = _buildData(cached, 'cache');
        if (data.lines.isNotEmpty) {
          _memCache[song.id] = data;
          return data;
        }
      }
    }

    final fetched = await _fetchFromLrcLib(song);
    if (fetched != null) {
      final data = _buildData(fetched, 'online');
      if (data.lines.isNotEmpty) {
        await _db.saveLyrics(song.id, fetched, source: 'online');
        _memCache[song.id] = data;
        return data;
      }
    }
    return null;
  }

  /// Lưu lời bài hát do người dùng tự dán hoặc chỉnh sửa.
  Future<LyricsData?> saveCustomLyrics(Song song, String rawText) async {
    final trimmed = rawText.trim();
    if (trimmed.isEmpty) return null;
    await _db.saveLyrics(song.id, trimmed, source: 'custom');
    final data = _buildData(trimmed, 'custom');
    if (data.lines.isEmpty) return null;
    _memCache[song.id] = data;
    return data;
  }

  Future<String?> _readLocalLrc(Song song) async {
    if (song.isOnline || song.data.startsWith('http') || song.data.isEmpty) {
      return null;
    }
    try {
      final lrcPath = p.setExtension(song.data, '.lrc');
      final f = File(lrcPath);
      if (await f.exists()) {
        final content = await f.readAsString();
        if (content.trim().isNotEmpty) return content;
      }
    } catch (_) {}
    return null;
  }

  String _cleanQuery(String input) {
    return input
        .replaceAll(RegExp(r'\.(mp3|m4a|wav|flac|ogg)$', caseSensitive: false), '')
        .replaceAll(RegExp(r'\([^)]*\)|\[[^\]]*\]'), ' ')
        .replaceAll(
            RegExp(
              r'\b(official\s*music\s*video|music\s*video|official\s*video|official\s*audio|official\s*mv|lyric\s*video|lyrics\s*video|visualizer|feat\.?|ft\.?|mv|lyric|lyrics|audio|remix|cover|live|hd|4k|1080p|320kbps|128kbps)\b',
              caseSensitive: false,
            ),
            ' ')
        .replaceAll(RegExp(r'[_|]+'), ' ')
        .replaceAll(RegExp(r'\s+'), ' ')
        .trim();
  }

  /// Chuẩn hóa chuỗi để so sánh khớp tên bài / nghệ sĩ (bỏ dấu câu & khoảng trắng thừa).
  String _normalizeForMatch(String input) {
    return _cleanQuery(input)
        .toLowerCase()
        .replaceAll(RegExp(r'[^\p{L}\p{N}\s]', unicode: true), ' ')
        .replaceAll(RegExp(r'\s+'), ' ')
        .trim();
  }

  bool _isGenericArtist(String artist) {
    final lower = artist.trim().toLowerCase();
    return lower.isEmpty ||
        lower.contains('unknown') ||
        lower.contains('backblaze') ||
        lower == 'cloud' ||
        lower == 'various artists';
  }

  Future<String?> _fetchFromLrcLib(Song song) async {
    var rawTitle = song.title.trim();
    if (rawTitle.isEmpty) return null;
    var rawArtist = song.artist.trim();

    // Nhiều file nhạc đặt tên dạng "Nghệ sĩ - Tên bài hát"
    if (rawTitle.contains(' - ') && _isGenericArtist(rawArtist)) {
      final parts = rawTitle.split(' - ');
      if (parts.length >= 2) {
        rawArtist = parts.first.trim();
        rawTitle = parts.sublist(1).join(' - ').trim();
      }
    }

    final cleanTitle = _cleanQuery(rawTitle);
    final titleQuery = cleanTitle.isNotEmpty ? cleanTitle : rawTitle;
    final cleanArtist = _cleanQuery(rawArtist);
    final primaryArtist = cleanArtist.split(RegExp(r'[,/&]')).first.trim();
    final ignoreArtist = _isGenericArtist(cleanArtist);
    final expectedSec = song.durationMs > 0 ? (song.durationMs / 1000).round() : 0;

    final client = http.Client();
    try {
      // 1. Thử khớp chính xác qua /api/get (ưu tiên cao nhất khi có nghệ sĩ & thời lượng)
      if (!ignoreArtist) {
        final params = <String, String>{
          'track_name': titleQuery,
          'artist_name': primaryArtist.isNotEmpty ? primaryArtist : cleanArtist,
        };
        if (expectedSec > 0) {
          params['duration'] = expectedSec.toString();
        }
        final uri = Uri.https('lrclib.net', '/api/get', params);
        final res = await client
            .get(uri, headers: {'User-Agent': 'WaveboxMusicApp/1.0'})
            .timeout(const Duration(seconds: 8));
        if (res.statusCode == 200) {
          final decoded = jsonDecode(res.body);
          if (decoded is Map) {
            final text = _pickBestLyrics(decoded);
            if (text != null) return text;
          }
        }
      }

      // 2. Tìm kiếm kết hợp tên bài + nghệ sĩ và chấm điểm ứng viên
      if (!ignoreArtist) {
        final found = await _searchLrcLib(
          client,
          {'track_name': titleQuery, 'artist_name': primaryArtist},
          targetTitle: titleQuery,
          targetArtist: primaryArtist,
          expectedSec: expectedSec,
        );
        if (found != null) return found;

        final foundQ = await _searchLrcLib(
          client,
          {'q': '$titleQuery $primaryArtist'},
          targetTitle: titleQuery,
          targetArtist: primaryArtist,
          expectedSec: expectedSec,
        );
        if (foundQ != null) return foundQ;
      }

      // 3. Tìm theo tên bài đã làm sạch (vẫn chấm điểm theo thời lượng & độ khớp tên)
      final byTrack = await _searchLrcLib(
        client,
        {'track_name': titleQuery},
        targetTitle: titleQuery,
        targetArtist: ignoreArtist ? '' : primaryArtist,
        expectedSec: expectedSec,
      );
      if (byTrack != null) return byTrack;

      final byQ = await _searchLrcLib(
        client,
        {'q': titleQuery},
        targetTitle: titleQuery,
        targetArtist: ignoreArtist ? '' : primaryArtist,
        expectedSec: expectedSec,
      );
      if (byQ != null) return byQ;

      // 4. Fallback cuối: lyrics.ovh (lời thường không timestamp)
      if (!ignoreArtist) {
        final ovhUri = Uri.https(
          'api.lyrics.ovh',
          '/v1/${Uri.encodeComponent(primaryArtist.isNotEmpty ? primaryArtist : cleanArtist)}/${Uri.encodeComponent(titleQuery)}',
        );
        final ovhRes = await client
            .get(ovhUri)
            .timeout(const Duration(seconds: 8));
        if (ovhRes.statusCode == 200) {
          final decoded = jsonDecode(ovhRes.body);
          if (decoded is Map) {
            final lyr = '${decoded['lyrics'] ?? ''}'.trim();
            if (lyr.isNotEmpty) return lyr;
          }
        }
      }
    } catch (_) {
      return null;
    } finally {
      client.close();
    }
    return null;
  }

  Future<String?> _searchLrcLib(
    http.Client client,
    Map<String, String> params, {
    required String targetTitle,
    required String targetArtist,
    required int expectedSec,
  }) async {
    final searchUri = Uri.https('lrclib.net', '/api/search', params);
    final searchRes = await client
        .get(searchUri, headers: {'User-Agent': 'WaveboxMusicApp/1.0'})
        .timeout(const Duration(seconds: 8));
    if (searchRes.statusCode != 200) return null;
    final list = jsonDecode(searchRes.body);
    if (list is! List || list.isEmpty) return null;

    final normTargetTitle = _normalizeForMatch(targetTitle);
    final normTargetArtist = _normalizeForMatch(targetArtist);

    Map? bestItem;
    var bestScore = -999;

    for (final item in list) {
      if (item is! Map) continue;
      final lyrics = _pickBestLyrics(item);
      if (lyrics == null) continue;

      var score = 0;
      final synced = '${item['syncedLyrics'] ?? ''}'.trim();
      if (synced.isNotEmpty) score += 40;

      final candTitle = _normalizeForMatch('${item['trackName'] ?? ''}');
      final candArtist = _normalizeForMatch('${item['artistName'] ?? ''}');

      // Khớp tên bài hát
      if (candTitle == normTargetTitle) {
        score += 50;
      } else if (candTitle.contains(normTargetTitle) ||
          normTargetTitle.contains(candTitle)) {
        score += 25;
      } else {
        score -= 30;
      }

      // Khớp nghệ sĩ (nếu có)
      if (normTargetArtist.isNotEmpty) {
        if (candArtist == normTargetArtist ||
            candArtist.contains(normTargetArtist) ||
            normTargetArtist.contains(candArtist)) {
          score += 35;
        } else {
          score -= 20;
        }
      }

      // Khớp thời lượng bài hát (tránh lấy nhầm bản remix/cover/cắt ngắn)
      final candDur = (item['duration'] as num?)?.round() ?? 0;
      if (expectedSec > 0 && candDur > 0) {
        final diff = (candDur - expectedSec).abs();
        if (diff <= 4) {
          score += 30;
        } else if (diff <= 12) {
          score += 15;
        } else if (diff > 40) {
          score -= 35;
        }
      }

      // Tránh bản karaoke / slowed / sped up nếu tên gốc không phải vậy
      final rawCandName = '${item['trackName'] ?? ''}'.toLowerCase();
      final rawTargetLower = targetTitle.toLowerCase();
      for (final tag in ['karaoke', 'instrumental', 'sped up', 'slowed']) {
        if (rawCandName.contains(tag) && !rawTargetLower.contains(tag)) {
          score -= 50;
        }
      }

      if (score > bestScore) {
        bestScore = score;
        bestItem = item;
      }
    }

    // Chỉ nhận kết quả đạt ngưỡng khớp tối thiểu để tránh hiện nhầm lời bài khác.
    if (bestItem != null && bestScore >= 20) {
      return _pickBestLyrics(bestItem);
    }
    return null;
  }

  String? _pickBestLyrics(Map item) {
    final synced = '${item['syncedLyrics'] ?? ''}'.trim();
    if (synced.isNotEmpty) return synced;
    final plain = '${item['plainLyrics'] ?? ''}'.trim();
    if (plain.isNotEmpty) return plain;
    return null;
  }
}
