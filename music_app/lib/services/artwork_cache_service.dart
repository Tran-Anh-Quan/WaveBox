import 'dart:io';
import 'dart:typed_data';

import 'package:http/http.dart' as http;
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';

import '../widgets/ui_kit.dart';

/// Quản lý cache ảnh bìa bài hát ở bộ nhớ máy để hiển thị offline
/// (dùng chung cho nhạc trên máy, file tự chọn và nhạc tải từ Cloud).
class ArtworkCacheService {
  ArtworkCacheService._();
  static final ArtworkCacheService instance = ArtworkCacheService._();

  Directory? _dir;

  Future<Directory> _artDir() async {
    final existing = _dir;
    if (existing != null) return existing;
    final base = await getApplicationSupportDirectory();
    final dir = Directory(p.join(base.path, 'art_cache'));
    if (!await dir.exists()) {
      await dir.create(recursive: true);
    }
    _dir = dir;
    return dir;
  }

  /// Trả về đường dẫn file ảnh bìa đã lưu nếu tồn tại và không rỗng.
  Future<String?> cachedArtPath(int songId) async {
    try {
      final dir = await _artDir();
      final f = File(p.join(dir.path, '$songId.jpg'));
      if (await f.exists() && await f.length() > 0) {
        return f.path;
      }
    } catch (_) {}
    return null;
  }

  /// Lưu bytes ảnh bìa vào cache và trả về đường dẫn file.
  Future<String?> saveArtBytes(int songId, Uint8List bytes) async {
    if (bytes.isEmpty) return null;
    try {
      final dir = await _artDir();
      final f = File(p.join(dir.path, '$songId.jpg'));
      await f.writeAsBytes(bytes, flush: true);
      return f.path;
    } catch (_) {
      return null;
    }
  }

  /// Tải ảnh bìa từ URL về cache máy để hiển thị khi tắt mạng.
  Future<String?> downloadAndCache(int songId, String? url) async {
    if (url == null || url.trim().isEmpty) return null;
    final trimmed = url.trim();
    final isRemote = trimmed.startsWith('http://') ||
        trimmed.startsWith('https://') ||
        trimmed.startsWith('/covers/') ||
        trimmed.startsWith('/songs/');
    if (!isRemote) {
      final f = File(trimmed);
      if (await f.exists() && await f.length() > 0) return f.path;
      return null;
    }
    final existing = await cachedArtPath(songId);
    if (existing != null) return existing;

    final resolved = resolveArtUrl(trimmed);
    final uri = Uri.tryParse(resolved);
    if (uri == null) return null;

    final client = http.Client();
    try {
      final res = await client.get(uri).timeout(const Duration(seconds: 15));
      if (res.statusCode >= 200 &&
          res.statusCode < 300 &&
          res.bodyBytes.isNotEmpty) {
        return await saveArtBytes(songId, res.bodyBytes);
      }
    } catch (_) {
      return null;
    } finally {
      client.close();
    }
    return null;
  }

  /// Xóa ảnh bìa đã cache của một bài hát.
  Future<void> deleteArt(int songId) async {
    try {
      final dir = await _artDir();
      final f = File(p.join(dir.path, '$songId.jpg'));
      if (await f.exists()) {
        await f.delete();
      }
    } catch (_) {}
  }

  /// Trích xuất ảnh bìa nhúng trong thẻ ID3v2 (frame APIC / PIC) của file MP3.
  Future<Uint8List?> extractId3Cover(String filePath) async {
    if (filePath.isEmpty || !filePath.toLowerCase().endsWith('.mp3')) {
      return null;
    }
    RandomAccessFile? raf;
    try {
      final f = File(filePath);
      if (!await f.exists()) return null;
      final fileLen = await f.length();
      if (fileLen < 20) return null;

      raf = await f.open();
      final header = await raf.read(10);
      if (header.length < 10 ||
          header[0] != 0x49 || // 'I'
          header[1] != 0x44 || // 'D'
          header[2] != 0x33) {
        // '3'
        return null;
      }

      final version = header[3]; // 2, 3, or 4
      final flags = header[5];
      final tagSize = _synchsafeToInt(header, 6);
      if (tagSize <= 0) return null;

      // Giới hạn đọc tối đa 5 MB cho phần header ID3 để tránh tốn RAM.
      final readLen = tagSize.clamp(0, 5 * 1024 * 1024);
      final rawTag = await raf.read(readLen);
      final data = (flags & 0x80) != 0 ? _unsynchronize(rawTag) : rawTag;

      var pos = 0;
      // Bỏ qua Extended Header nếu có (bit 6 ở ID3v2.3/2.4)
      if (version >= 3 && (flags & 0x40) != 0 && data.length >= 4) {
        final extSize = version == 4
            ? _synchsafeToInt(data, 0)
            : _bigEndianToInt(data, 0) + 4;
        if (extSize > 0 && extSize < data.length) {
          pos += extSize;
        }
      }

      if (version == 2) {
        // ID3v2.2: 3-byte ID + 3-byte size
        while (pos + 6 <= data.length) {
          if (data[pos] == 0) break;
          final frameId = String.fromCharCodes(data.sublist(pos, pos + 3));
          final frameSize =
              (data[pos + 3] << 16) | (data[pos + 4] << 8) | data[pos + 5];
          pos += 6;
          if (frameSize <= 0 || pos + frameSize > data.length) break;
          if (frameId == 'PIC') {
            return _parsePicV2(data.sublist(pos, pos + frameSize));
          }
          pos += frameSize;
        }
      } else {
        // ID3v2.3 / ID3v2.4: 4-byte ID + 4-byte size + 2-byte flags
        while (pos + 10 <= data.length) {
          if (data[pos] == 0) break;
          final frameId = String.fromCharCodes(data.sublist(pos, pos + 4));
          final frameSize = version == 4
              ? _synchsafeToInt(data, pos + 4)
              : _bigEndianToInt(data, pos + 4);
          pos += 10;
          if (frameSize <= 0 || pos + frameSize > data.length) break;
          if (frameId == 'APIC') {
            return _parseApic(data.sublist(pos, pos + frameSize));
          }
          pos += frameSize;
        }
      }
    } catch (_) {
      return null;
    } finally {
      try {
        await raf?.close();
      } catch (_) {}
    }
    return null;
  }

  static int _synchsafeToInt(List<int> b, int offset) =>
      ((b[offset] & 0x7f) << 21) |
      ((b[offset + 1] & 0x7f) << 14) |
      ((b[offset + 2] & 0x7f) << 7) |
      (b[offset + 3] & 0x7f);

  static int _bigEndianToInt(List<int> b, int offset) =>
      (b[offset] << 24) |
      (b[offset + 1] << 16) |
      (b[offset + 2] << 8) |
      b[offset + 3];

  static Uint8List _unsynchronize(Uint8List src) {
    final out = <int>[];
    for (var i = 0; i < src.length; i++) {
      out.add(src[i]);
      if (src[i] == 0xFF && i + 1 < src.length && src[i + 1] == 0x00) {
        i++;
      }
    }
    return Uint8List.fromList(out);
  }

  static Uint8List? _parsePicV2(Uint8List frame) {
    if (frame.length < 6) return null;
    final encoding = frame[0];
    // 1 byte encoding + 3 bytes image format + 1 byte picture type + description
    var i = 5;
    i = _skipString(frame, i, encoding);
    if (i < 0 || i >= frame.length) return null;
    return Uint8List.sublistView(frame, i);
  }

  static Uint8List? _parseApic(Uint8List frame) {
    if (frame.length < 4) return null;
    final encoding = frame[0];
    // Bỏ qua MIME type (kết thúc bằng 0x00)
    var i = 1;
    while (i < frame.length && frame[i] != 0x00) {
      i++;
    }
    i++; // qua byte 0x00
    if (i >= frame.length) return null;
    i++; // qua byte picture type
    i = _skipString(frame, i, encoding);
    if (i < 0 || i >= frame.length) return null;
    return Uint8List.sublistView(frame, i);
  }

  static int _skipString(Uint8List data, int start, int encoding) {
    var i = start;
    if (encoding == 1 || encoding == 2) {
      // UTF-16: kết thúc bằng 0x00 0x00
      while (i + 1 < data.length) {
        if (data[i] == 0 && data[i + 1] == 0) return i + 2;
        i += 2;
      }
      return -1;
    }
    // ISO-8859-1 hoặc UTF-8: kết thúc bằng 0x00
    while (i < data.length && data[i] != 0) {
      i++;
    }
    return i < data.length ? i + 1 : -1;
  }
}
