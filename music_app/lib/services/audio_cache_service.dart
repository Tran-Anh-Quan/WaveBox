import 'dart:async';
import 'dart:io';

import 'package:http/http.dart' as http;
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';

import '../core/network/api_client.dart'
    show mediaHeadersFor, resolveMediaUrl;
import '../core/debug_log.dart';

/// Cache đĩa cho nhạc trực tuyến.
///
/// Vấn đề: mỗi lần chuyển sang một bài online, app gọi `setAudioSource` với
/// URL và tải lại từ đầu → có độ trễ (buffering) rõ rệt, nghe "lag".
/// Lớp này tải trước bài kế tiếp vào thư mục cache, để khi người dùng bấm
/// "bài tiếp" thì phát bằng file cục bộ → cắt ngay, không chờ mạng.
///
/// Cơ chế an toàn:
/// - Tải vào file tạm `.part`, xong mới đổi tên sang file chính
///   (phát trên file chính luôn là file đã tải trọn vẹn).
/// - Giới hạn kích thước 1 file và tổng dung lượng cache.
class AudioCacheService {
  AudioCacheService._();
  static final AudioCacheService instance = AudioCacheService._();

  /// Dung lượng tối đa cho một file (60 MB).
  static const int maxFileBytes = 60 * 1024 * 1024;

  /// Tổng dung lượng cache tối đa (400 MB).
  static const int maxTotalBytes = 400 * 1024 * 1024;

  Directory? _dir;
  final Map<String, Future<File?>> _inFlight = {};

  Future<Directory> _cacheDir() async {
    final existing = _dir;
    if (existing != null) return existing;
    final base = await getApplicationSupportDirectory();
    final dir = Directory(p.join(base.path, 'audio_cache'));
    if (!await dir.exists()) {
      await dir.create(recursive: true);
    }
    _dir = dir;
    return dir;
  }

  /// Khoá tên file ổn định theo URL (FNV-1a 64-bit, tự cài đặt để không
  /// phụ thuộc thêm package crypto).
  ///
  /// Dùng `BigInt` vì FNV-1a 64-bit cần số nguyên 64 bit, mà Dart web
  /// (JavaScript) chỉ có số nguyên chính xác tới 53 bit — nên literal
  /// `0xFFFFFFFFFFFFFFFF` không compile cho web. `BigInt` có sẵn trong cả
  /// native lẫn web (dart2js hỗ trợ BigInt), và kết quả băm **giống hệt**
  /// bản native: cùng tên file cache cho cùng một URL.
  String _keyFor(String url) {
    // offset basis 0xcbf29ce484222325, FNV prime 0x100000001b3.
    final mask64 = BigInt.parse('0xFFFFFFFFFFFFFFFF');
    final prime = BigInt.parse('0x100000001b3');
    var hash = BigInt.parse('0xcbf29ce484222325');
    for (final unit in url.codeUnits) {
      hash = (hash ^ BigInt.from(unit)) & mask64;
      hash = (hash * prime) & mask64;
    }
    return hash.toRadixString(16).padLeft(16, '0');
  }

  /// Đuôi file của một định dạng nhạc, dùng để đặt tên file cache.
  ///
  /// File cache phải giữ đúng đuôi gốc: ExoPlayer chọn bộ giải mã theo cả
  /// đuôi file lẫn MIME type. Nếu lưu thành `.audio` (đuôi không xác định),
  /// container MP4/M4A và FLAC có thể không được nhận diện → player báo lỗi
  /// "không phát được" dù file tải về đầy đủ.
  static const Map<String, String> _formatExtensions = {
    'mp3': 'mp3',
    'm4a': 'm4a',
    'mp4': 'm4a',
    'aac': 'aac',
    'wav': 'wav',
    'flac': 'flac',
    'ogg': 'ogg',
    'opus': 'ogg',
    'webm': 'webm',
  };

  /// Suy ra đuôi file cache từ định dạng của bài nhạc.
  ///
  /// Ưu tiên định dạng do backend trả về (`format`). Nếu không có, thử đuôi
  /// trong URL; cuối cùng mới mặc định `mp3`.
  static String extensionFor(String url, String? format) {
    final f = (format ?? '').trim().toLowerCase();
    final known = _formatExtensions[f];
    if (known != null) return known;
    try {
      final path = Uri.parse(url).path.toLowerCase();
      final dot = path.lastIndexOf('.');
      if (dot >= 0) {
        final ext = path.substring(dot + 1);
        if (_formatExtensions.containsKey(ext)) return _formatExtensions[ext]!;
      }
    } catch (_) {}
    return 'mp3';
  }

  /// Trả về file cache đã tải xong, hoặc null nếu chưa có.
  ///
  /// URL có thể là đường dẫn tương đối của backend (`/api/songs/1/stream`)
  /// nên được ghép với base URL trước khi tra cứu key cache.
  Future<File?> cachedFile(String url, {String? format}) async {
    final resolved = resolveMediaUrl(url);
    if (resolved.isEmpty || !resolved.startsWith('http')) return null;
    try {
      final dir = await _cacheDir();
      final f = File(p.join(dir.path, _fileName(resolved, format)));
      if (!await f.exists()) return null;
      final len = await f.length();
      if (len <= 0) return null;
      return f;
    } catch (_) {
      return null;
    }
  }

  /// Tên file cache: hash URL + đuôi đúng định dạng.
  String _fileName(String resolvedUrl, String? format) =>
      '${_keyFor(resolvedUrl)}.${extensionFor(resolvedUrl, format)}';

  /// Tải trước một bài về cache (bỏ qua nếu đã có hoặc đang tải).
  Future<void> prefetch(String url, {String? format}) async {
    final resolved = resolveMediaUrl(url);
    if (resolved.isEmpty || !resolved.startsWith('http')) return;
    if (_inFlight.containsKey(resolved)) return;
    final future = _download(resolved, format);
    _inFlight[resolved] = future;
    try {
      await future;
    } catch (_) {
      // Bỏ qua lỗi mạng: cache là tối ưu, không được phá app.
    } finally {
      _inFlight.remove(resolved);
    }
  }

  Future<File?> _download(String url, String? format) async {
    final existing = await cachedFile(url, format: format);
    if (existing != null) return existing;

    final dir = await _cacheDir();
    final target = File(p.join(dir.path, _fileName(url, format)));
    final temp = File('${target.path}.part');

    final client = http.Client();
    try {
      final request = http.Request('GET', Uri.parse(url));
      // Backend yêu cầu token cho endpoint stream → gửi kèm Authorization.
      request.headers.addAll(mediaHeadersFor(url));
      final response = await client.send(request).timeout(
            const Duration(seconds: 45),
          );
      if (response.statusCode < 200 || response.statusCode >= 300) return null;

      // #region agent log
      unawaited(DebugLog.instance.write(
        hypothesisId: 'H6-download',
        location: 'audio_cache_service.dart:_download',
        message: 'media download response',
        data: {
          'url': url,
          'format': format,
          'status': response.statusCode,
          'contentType': response.headers['content-type'],
          'contentLength': response.headers['content-length'],
          'contentRange': response.headers['content-range'],
          'acceptRanges': response.headers['accept-ranges'],
        },
      ));
      // #endregion

      var written = 0;
      final sink = temp.openWrite();
      try {
        await for (final chunk in response.stream) {
          written += chunk.length;
          if (written > maxFileBytes) {
            await sink.close();
            if (await temp.exists()) await temp.delete();
            return null;
          }
          sink.add(chunk);
        }
        await sink.flush();
      } finally {
        await sink.close();
      }

      if (await temp.exists()) {
        await temp.rename(target.path);
        unawaited(_enforceQuota());
        return target;
      }
      return null;
    } catch (_) {
      if (await temp.exists()) {
        try {
          await temp.delete();
        } catch (_) {}
      }
      return null;
    } finally {
      client.close();
    }
  }

  /// Xoá file cache cũ nhất khi vượt quota.
  Future<void> _enforceQuota() async {
    try {
      final dir = await _cacheDir();
      final files = await dir
          .list()
          .where((e) => e is File && !e.path.endsWith('.part'))
          .cast<File>()
          .toList();
      var total = 0;
      final withSize = <MapEntry<File, int>>[];
      for (final f in files) {
        final len = await f.length();
        withSize.add(MapEntry(f, len));
        total += len;
      }
      if (total <= maxTotalBytes) return;
      withSize.sort((a, b) => a.value.compareTo(b.value));
      var excess = total - maxTotalBytes;
      for (final entry in withSize) {
        if (excess <= 0) break;
        try {
          await entry.key.delete();
          excess -= entry.value;
        } catch (_) {}
      }
    } catch (_) {}
  }

  /// Xoá toàn bộ cache (dùng khi người dùng muốn giải phóng bộ nhớ).
  Future<void> clear() async {
    try {
      final dir = await _cacheDir();
      if (await dir.exists()) {
        await dir.delete(recursive: true);
      }
      _dir = null;
    } catch (_) {}
  }
}
