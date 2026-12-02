/// Tiện ích ghi log debug NDJSON (chỉ dùng trong quá trình debug).
///
/// Ghi thẳng ra file (không qua HTTP) vì app chạy trên thiết bị Android,
/// không thể gọi được endpoint `127.0.0.1` của máy host. File nằm trong
/// thư mục support của app, sau đó có thể `adb pull` về host để đọc.
library;

import 'dart:convert';
import 'dart:io';

import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';

class DebugLog {
  DebugLog._();
  static final DebugLog instance = DebugLog._();

  static const String sessionId = '0e453f';
  static const String fileName = 'debug-0e453f.log';

  File? _file;
  bool _enabled = true;

  Future<File> _logFile() async {
    final existing = _file;
    if (existing != null) return existing;
    // Ghi ra thư mục external để `adb pull` được không cần root/run-as
    // (Samsung chặn run-as với app debug khi package không thuộc "debuggable"
    //  theo cách chuẩn của shell).
    Directory? dir;
    try {
      dir = await getExternalStorageDirectory();
    } catch (_) {}
    dir ??= await getApplicationSupportDirectory();
    final f = File(p.join(dir.path, fileName));
    _file = f;
    return f;
  }

  /// Ghi một dòng NDJSON với đầy đủ trường chuẩn của debug session.
  Future<void> write({
    required String hypothesisId,
    required String location,
    required String message,
    Map<String, dynamic> data = const {},
    String runId = 'run1',
  }) async {
    if (!_enabled) return;
    try {
      final f = await _logFile();
      final payload = <String, dynamic>{
        'sessionId': sessionId,
        'runId': runId,
        'hypothesisId': hypothesisId,
        'location': location,
        'message': message,
        'data': data,
        'timestamp': DateTime.now().millisecondsSinceEpoch,
        'id': 'log_${DateTime.now().millisecondsSinceEpoch}_${hypothesisId.hashCode.abs()}',
      };
      await f.writeAsString('${jsonEncode(payload)}\n',
          mode: FileMode.append, flush: true);
      // Ghi thêm ra logcat để xem nhanh không cần pull file.
      // ignore: avoid_print
      print('[DEBUG $hypothesisId] $message ${jsonEncode(data)}');
    } catch (_) {
      // Không được để lỗi logging làm hỏng app.
    }
  }
}
