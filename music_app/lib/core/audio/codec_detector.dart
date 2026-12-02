import 'dart:io';

/// Nhận diện codec thực tế của file .m4a (container MP4).
///
/// Vì sao cần:
///   File .m4a trong thực tế thường là ALAC (Apple Lossless) trong container
///   MP4. Thiết bị Android **không có** decoder `audio/alac` (đã kiểm chứng:
///   danh sách codec của hệ thống chỉ có audio/mp4a-latm, audio/mpeg,
///   audio/flac, audio/vorbis...). Media3 nhận diện đúng codec ALAC nhưng không
///   tìm thấy decoder, rồi fallback sang decoder MP3 → file phát ra **im lặng
///   mà không báo lỗi**, cực kỳ khó chẩn đoán.
///
///   Đọc trực tiếp box `stsd` của track audio cho biết sample entry thật là
///   gì (`mp4a` = AAC, `alac` = Apple Lossless) để app báo lỗi rõ ràng thay vì
///   phát im lặng.
class CodecDetector {
  /// Codec không được Android giải mã được.
  static const String alac = 'alac';

  /// Box MP4 chứa sample entry của track audio.
  static const List<int> _stsd = [0x73, 0x74, 0x73, 0x64];

  /// Các sample entry đã biết trong track audio của MP4.
  static const Map<String, String> _sampleEntryNames = {
    'alac': 'ALAC (Apple Lossless)',
    'mp4a': 'AAC',
    'ac-3': 'AC-3',
    'ec-3': 'E-AC-3',
    'samr': 'AMR',
    'sawb': 'AMR-WB',
    'Opus': 'Opus',
    'fLaC': 'FLAC',
  };

  /// Đọc codec audio của file .m4a.
  ///
  /// Trả về `null` nếu không xác định được (file không phải MP4, hỏng, hoặc
  /// không đọc được). Không ném lỗi: đây là kiểm tra hỗ trợ, lỗi thật sẽ được
  /// báo khi phát.
  static Future<String?> detectAudioCodec(String path) async {
    try {
      final file = File(path);
      if (!await file.exists()) return null;
      final handle = await file.open();
      try {
        // Box stsd nằm ở đầu file (sau ftyp + moov), nên vài chục KB là đủ.
        final head = await handle.read(64 * 1024);
        if (head.length < 8) return null;

        // MP4 bắt đầu bằng box 'ftyp' ở offset 4.
        final hasFtyp = _ascii(head, 4) == 'ftyp';
        if (!hasFtyp) return null;

        final stsdIndex = _indexOf(head, _stsd);
        if (stsdIndex < 0) return null;

        // Cấu trúc box 'stsd' trong MP4:
        //   [size:4]['stsd':4][version+flags:4][entry_count:4]
        //   rồi tới sample entry đầu tiên: [size:4][type:4]...
        // `stsdIndex` trỏ tới chữ 'stsd', nên type của sample entry nằm ở
        // stsdIndex + 12 + 4.
        final entryCount = _uint32(head, stsdIndex + 8);
        if (entryCount < 1) return null;
        final type = _ascii(head, stsdIndex + 16, 4);
        if (type.isEmpty) return null;
        return _sampleEntryNames[type] ?? type.toLowerCase();
      } finally {
        await handle.close();
      }
    } catch (_) {
      return null;
    }
  }

  /// Codec có được Android giải mã được không.
  ///
  /// Trả về false cho ALAC và các codec lossless/đặc biệt mà AOSP không có
  /// decoder. Danh sách dựa trên codec list thực tế của thiết bị.
  static bool isSupportedOnAndroid(String? codec) {
    if (codec == null) return true;
    final c = codec.toLowerCase();
    if (c.startsWith('alac')) return false;
    // Những codec này có trong danh sách decoder của hệ thống.
    const supported = <String>{
      'aac',
      'mp3',
      'flac',
      'vorbis',
      'opus',
      'amr',
      'amr-wb',
      'pcm',
      'raw',
    };
    return supported.any((s) => c.contains(s));
  }

  /// Thông báo lỗi thân thiện cho người dùng khi file dùng codec không hỗ trợ.
  static String unsupportedMessage(String title, String? codec) {
    final name = codec ?? 'ALAC (Apple Lossless)';
    return 'Bài "$title" dùng codec $name, '
        'thiết bị này không có bộ giải mã tương ứng nên không phát được. '
        'Hãy chuyển sang AAC/MP3 rồi thử lại.';
  }

  static String _ascii(List<int> bytes, int start, [int len = 4]) {
    if (start < 0 || start + len > bytes.length) return '';
    final sb = StringBuffer();
    for (var i = start; i < start + len; i++) {
      final c = bytes[i];
      if (c < 32 || c > 126) return '';
      sb.writeCharCode(c);
    }
    return sb.toString();
  }

  /// Đọc số nguyên 4 byte big-endian (format của MP4 box).
  static int _uint32(List<int> bytes, int start) {
    if (start < 0 || start + 4 > bytes.length) return 0;
    return (bytes[start] << 24) |
        (bytes[start + 1] << 16) |
        (bytes[start + 2] << 8) |
        bytes[start + 3];
  }

  static int _indexOf(List<int> data, List<int> pattern) {
    outer:
    for (var i = 0; i + pattern.length <= data.length; i++) {
      for (var j = 0; j < pattern.length; j++) {
        if (data[i + j] != pattern[j]) continue outer;
      }
      return i;
    }
    return -1;
  }
}
