import 'dart:convert';
import 'dart:typed_data';

import 'package:http/http.dart' as http;

/// Kết quả metadata bài hát tìm được từ iTunes Search API.
class ItunesTrackMatch {
  final String title;
  final String artist;
  final String album;
  final String genre;
  final String? artworkUrl;
  final int durationMs;

  const ItunesTrackMatch({
    required this.title,
    required this.artist,
    required this.album,
    required this.genre,
    this.artworkUrl,
    this.durationMs = 0,
  });
}

/// Tra cứu metadata (tên bài, ca sĩ, album, thể loại, ảnh bìa) qua iTunes Search API.
class ItunesMetadataService {
  ItunesMetadataService._();
  static final ItunesMetadataService instance = ItunesMetadataService._();

  static String cleanQuery(String input) {
    return input
        .replaceAll(RegExp(r'\.(mp3|m4a|wav|flac|ogg)$', caseSensitive: false), '')
        .replaceAll(RegExp(r'\([^)]*\)|\[[^\]]*\]'), ' ')
        .replaceAll(
            RegExp(
              r'\b(official\s*music\s*video|music\s*video|official\s*video|official\s*audio|official\s*mv|lyric\s*video|lyrics\s*video|feat\.?|ft\.?|mv|lyric|lyrics|audio|remix|cover|live|hd|4k|1080p|320kbps|128kbps)\b',
              caseSensitive: false,
            ),
            ' ')
        .replaceAll(RegExp(r'[_|]+'), ' ')
        .replaceAll(RegExp(r'\s+'), ' ')
        .trim();
  }

  Future<List<ItunesTrackMatch>> search(String rawQuery, {int limit = 6}) async {
    final cleaned = cleanQuery(rawQuery);
    final term = cleaned.isNotEmpty ? cleaned : rawQuery.trim();
    if (term.isEmpty) return [];

    final client = http.Client();
    try {
      var list = await _query(client, term, limit: limit, country: 'VN');
      if (list.isEmpty) {
        list = await _query(client, term, limit: limit);
      }
      if (list.isEmpty) {
        final words = term.split(' ').where((w) => w.isNotEmpty).toList();
        if (words.length > 3) {
          list = await _query(client, words.take(3).join(' '),
              limit: limit, country: 'VN');
        }
        if (list.isEmpty && words.length > 2) {
          list = await _query(client, words.take(2).join(' '),
              limit: limit, country: 'VN');
        }
      }
      return list;
    } finally {
      client.close();
    }
  }

  Future<List<ItunesTrackMatch>> _query(
    http.Client client,
    String term, {
    required int limit,
    String? country,
  }) async {
    final params = <String, String>{
      'term': term,
      'entity': 'song',
      'limit': '$limit',
    };
    if (country != null) params['country'] = country;
    final uri = Uri.https('itunes.apple.com', '/search', params);
    final res = await client.get(uri).timeout(const Duration(seconds: 10));
    if (res.statusCode != 200) return [];
    final decoded = jsonDecode(res.body);
    if (decoded is! Map || decoded['results'] is! List) return [];

    final out = <ItunesTrackMatch>[];
    for (final raw in decoded['results'] as List) {
      if (raw is! Map) continue;
      final title = '${raw['trackName'] ?? ''}'.trim();
      final artist = '${raw['artistName'] ?? ''}'.trim();
      if (title.isEmpty) continue;
      final album = '${raw['collectionName'] ?? 'Single'}'.trim();
      final genre = '${raw['primaryGenreName'] ?? 'Pop'}'.trim();
      final art100 = '${raw['artworkUrl100'] ?? ''}'.trim();
      final art600 = art100.isNotEmpty
          ? art100.replaceAll('100x100bb', '600x600bb')
          : null;
      final dur = (raw['trackTimeMillis'] as num?)?.toInt() ?? 0;
      out.add(ItunesTrackMatch(
        title: title,
        artist: artist.isEmpty ? 'Unknown Artist' : artist,
        album: album.isEmpty ? 'Single' : album,
        genre: genre.isEmpty ? 'Pop' : genre,
        artworkUrl: art600,
        durationMs: dur,
      ));
    }
    return out;
  }

  Future<Uint8List?> downloadArtwork(String artworkUrl) async {
    final client = http.Client();
    try {
      final res = await client
          .get(Uri.parse(artworkUrl))
          .timeout(const Duration(seconds: 10));
      if (res.statusCode == 200 && res.bodyBytes.isNotEmpty) {
        return res.bodyBytes;
      }
    } catch (_) {
      return null;
    } finally {
      client.close();
    }
    return null;
  }
}
