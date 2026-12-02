import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:music_app/core/audio/codec_detector.dart';

/// Kiểm tra nhận diện codec trong file .m4a (container MP4).
///
/// Vì sao quan trọng: file .m4a thực tế có thể chứa ALAC (Apple Lossless) —
/// codec mà Android **không** có bộ giải mã. Nếu nhận diện sai, app sẽ phát
/// im lặng mà không báo lỗi, hoặc chặn nhầm các file phát được.
void main() {
  /// Tạo file MP4 tối thiểu với sample entry audio cho trước.
  ///
  /// Cấu trúc box 'stsd':
  ///   [size:4]['stsd':4][version+flags:4][entry_count:4]
  ///   rồi tới sample entry: [size:4][type:4]...
  File writeM4a(String name, String sampleEntryType) {
    final dir = Directory.systemTemp.createTempSync('wavebox_codec_test_');
    final file = File('${dir.path}${Platform.pathSeparator}$name');

    final ftyp = <int>[0, 0, 0, 16, ...'ftyp'.codeUnits, ...'M4A '.codeUnits];
    final stsd = <int>[
      0, 0, 0, 28, // size
      ...'stsd'.codeUnits,
      0, 0, 0, 0, // version + flags
      0, 0, 0, 1, // entry_count = 1
      0, 0, 0, 12, // sample entry size
      ...sampleEntryType.codeUnits,
    ];
    file.writeAsBytesSync([...ftyp, ...stsd]);
    return file;
  }

  group('CodecDetector.detectAudioCodec', () {
    test('nhận diện ALAC trong file .m4a', () async {
      final file = writeM4a('alac.m4a', 'alac');
      expect(await CodecDetector.detectAudioCodec(file.path), 'ALAC (Apple Lossless)');
    });

    test('nhận diện AAC trong file .m4a', () async {
      final file = writeM4a('aac.m4a', 'mp4a');
      expect(await CodecDetector.detectAudioCodec(file.path), 'AAC');
    });

    test('trả về null với file không phải MP4', () async {
      final dir = Directory.systemTemp.createTempSync('wavebox_codec_test_');
      final file = File('${dir.path}${Platform.pathSeparator}notmp4.m4a');
      file.writeAsStringSync('this is definitely not an mp4 container');
      expect(await CodecDetector.detectAudioCodec(file.path), isNull);
    });

    test('trả về null với file không tồn tại', () async {
      expect(
        await CodecDetector.detectAudioCodec('/no/such/file.m4a'),
        isNull,
      );
    });

    test('chuỗi "alac" ngoài sample entry không gây báo nhầm', () async {
      final base = writeM4a('base.m4a', 'mp4a');
      final dir = Directory.systemTemp.createTempSync('wavebox_codec_meta_');
      final file = File('${dir.path}${Platform.pathSeparator}meta.m4a');
      final bytes = base.readAsBytesSync();
      file.writeAsBytesSync([
        ...bytes,
        0, 0, 0, 0,
        ...'alac'.codeUnits,
      ]);
      expect(await CodecDetector.detectAudioCodec(file.path), 'AAC');
    });
  });

  group('CodecDetector.isSupportedOnAndroid', () {
    test('AAC và MP3 được hỗ trợ', () {
      expect(CodecDetector.isSupportedOnAndroid('AAC'), isTrue);
      expect(CodecDetector.isSupportedOnAndroid('MP3'), isTrue);
      expect(CodecDetector.isSupportedOnAndroid('FLAC'), isTrue);
    });

    test('ALAC không được hỗ trợ', () {
      expect(CodecDetector.isSupportedOnAndroid('ALAC (Apple Lossless)'), isFalse);
    });

    test('codec lạ -> coi như không hỗ trợ', () {
      expect(CodecDetector.isSupportedOnAndroid('DTS'), isFalse);
    });

    test('null -> không chặn', () {
      expect(CodecDetector.isSupportedOnAndroid(null), isTrue);
    });
  });

  group('CodecDetector.unsupportedMessage', () {
    test('nêu rõ tên bài và codec', () {
      final msg = CodecDetector.unsupportedMessage('Test Song', 'ALAC (Apple Lossless)');
      expect(msg, contains('Test Song'));
      expect(msg, contains('ALAC'));
      expect(msg, contains('AAC/MP3'));
    });
  });
}
