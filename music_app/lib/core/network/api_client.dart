import 'dart:async';
import 'dart:convert';
import 'package:http/http.dart' as http;
import 'package:http_parser/http_parser.dart';

/// Lỗi trả về từ backend: giữ lại HTTP status để ViewModel map sang thông báo tiếng Việt.
class ApiException implements Exception {
  final int statusCode;
  final String message;

  ApiException(this.statusCode, this.message);

  bool get isUnauthorized => statusCode == 401;
  bool get isConflict => statusCode == 409;
  bool get isBadRequest => statusCode == 400;

  @override
  String toString() => message;
}

/// Base URL dùng cho các tài nguyên media (stream, ảnh bìa, tải về) được
/// backend trả về dưới dạng **đường dẫn tương đối** (ví dụ
/// `/api/songs/12/stream`).
///
/// Biến này được đồng bộ với [ApiClient.baseUrl] mỗi khi người dùng đổi
/// server, nên client ở máy khác (điện thoại qua LAN) ghép được URL đúng
/// với server đang trỏ tới thay vì `localhost` của chính thiết bị đó.
String mediaBaseUrl = 'https://wavebox-backend-5riw.onrender.com';

/// Token JWT hiện tại, dùng cho các request media ngoài [ApiClient]
/// (just_audio, Image.network, http client của download/cache).
String? mediaAuthToken;

/// Header Authorization cho request media.
Map<String, String> mediaAuthHeaders() {
  final token = mediaAuthToken;
  if (token == null || token.isEmpty) return const <String, String>{};
  return <String, String>{'Authorization': 'Bearer $token'};
}

/// Chuyển URL media tương đối thành URL tuyệt đối theo [mediaBaseUrl].
///
/// URL đã là tuyệt đối (http/https) thì giữ nguyên — đó là trường hợp
/// backend đã cấp presigned URL của Backblaze B2.
///
/// Chỉ ghép với base URL khi đường dẫn là đường dẫn của backend
/// (`/api/...`, `/covers/...`, `/songs/...`). Đường dẫn file cục bộ trên
/// Android cũng bắt đầu bằng `/` (ví dụ `/storage/emulated/0/Music/...`) nên
/// tuyệt đối không được ghép — nếu không app sẽ không tìm thấy file nhạc đã
/// quét trong máy.
String resolveMediaUrl(String raw) {
  final value = raw.trim();
  if (value.isEmpty) return value;
  if (value.startsWith('http://') || value.startsWith('https://')) return value;
  final isBackendPath = value.startsWith('/api/') ||
      value.startsWith('/covers/') ||
      value.startsWith('/songs/');
  if (!isBackendPath) return value;
  final base = mediaBaseUrl.endsWith('/')
      ? mediaBaseUrl.substring(0, mediaBaseUrl.length - 1)
      : mediaBaseUrl;
  return '$base$value';
}

/// Header Authorization chỉ áp dụng khi URL trỏ về chính backend của app.
///
/// URL presigned của Backblaze B2 đã có chữ ký riêng; gửi kèm header
/// `Authorization` sẽ khiến B2 từ chối request ("only one auth mechanism").
Map<String, String> mediaHeadersFor(String url) {
  final base = mediaBaseUrl.endsWith('/')
      ? mediaBaseUrl.substring(0, mediaBaseUrl.length - 1)
      : mediaBaseUrl;
  if (!url.startsWith(base)) return const <String, String>{};
  return mediaAuthHeaders();
}

/// RESTful API client (JSON) cho Backend Spring Boot.
/// Kèm JWT (Spring Security) gắn vào header Authorization.
class ApiClient {
  String baseUrl;
  final Duration timeout;
  String? _jwt;

  /// Dùng chung một client cho mọi request.
  ///
  /// `http.get(...)` tạo một [http.Client] mới cho mỗi lần gọi → mỗi lần là
  /// một TCP connection + TLS handshake mới. Với app gọi API liên tục (đồng bộ,
  /// tải danh sách) thì phần này tốn thời gian và độ trễ đáng kể.
  final http.Client _client = http.Client();

  ApiClient({required this.baseUrl, String? jwt, this.timeout = const Duration(seconds: 15)})
      : _jwt = jwt;

  void setBaseUrl(String url) {
    final trimmed = url.trim();
    if (trimmed.isEmpty) return;
    baseUrl = trimmed.endsWith('/') ? trimmed.substring(0, trimmed.length - 1) : trimmed;
    // Đồng bộ base URL media để các URL tương đối từ backend ghép đúng host.
    mediaBaseUrl = baseUrl;
  }

  void setToken(String? token) {
    _jwt = token;
    // Token media dùng chung cho just_audio / Image.network / http client.
    mediaAuthToken = (token == null || token.isEmpty) ? null : token;
  }
  String? get token => _jwt;

  Map<String, String> get _headers => {
        'Content-Type': 'application/json',
        if (_jwt != null && _jwt!.isNotEmpty) 'Authorization': 'Bearer $_jwt',
      };

  Future<dynamic> get(String path) async {
    final res = await _client
        .get(Uri.parse('$baseUrl$path'), headers: _headers)
        .timeout(timeout);
    return _decode(res);
  }

  Future<dynamic> post(String path, Map<String, dynamic> body) async {
    final res = await _client
        .post(Uri.parse('$baseUrl$path'), headers: _headers, body: jsonEncode(body))
        .timeout(timeout);
    return _decode(res);
  }

  Future<dynamic> put(String path, Map<String, dynamic> body) async {
    final res = await _client
        .put(Uri.parse('$baseUrl$path'), headers: _headers, body: jsonEncode(body))
        .timeout(timeout);
    return _decode(res);
  }

  Future<dynamic> delete(String path) async {
    final res = await _client
        .delete(Uri.parse('$baseUrl$path'), headers: _headers)
        .timeout(timeout);
    return _decode(res);
  }

  /// Tải file nhị phân (Multipart / form-data) lên Backend
  Future<dynamic> uploadMultipart({
    required String path,
    required List<int> fileBytes,
    required String filename,
    String fileField = 'file',
    Map<String, String>? fields,
    List<http.MultipartFile>? extraFiles,
  }) async {
    final uri = Uri.parse('$baseUrl$path');
    final req = http.MultipartRequest('POST', uri);
    if (_jwt != null && _jwt!.isNotEmpty) {
      req.headers['Authorization'] = 'Bearer $_jwt';
    }
    if (fields != null) {
      req.fields.addAll(fields);
    }
    req.files.add(http.MultipartFile.fromBytes(
      fileField,
      fileBytes,
      filename: filename,
      contentType: _mediaTypeFor(filename),
    ));
    if (extraFiles != null) {
      req.files.addAll(extraFiles);
    }

    final streamedResponse = await req.send().timeout(const Duration(minutes: 2));
    final res = await http.Response.fromStream(streamedResponse);
    return _decode(res);
  }

  /// MIME đúng theo đuôi file: backend kiểm tra `audio/mpeg` cho .mp3 (MediaValidation).
  static MediaType _mediaTypeFor(String filename) {
    final ext = filename.contains('.')
        ? filename.substring(filename.lastIndexOf('.') + 1).toLowerCase()
        : '';
    switch (ext) {
      case 'mp3':
        return MediaType('audio', 'mpeg');
      case 'wav':
        return MediaType('audio', 'wav');
      case 'flac':
        return MediaType('audio', 'flac');
      case 'ogg':
        return MediaType('audio', 'ogg');
      case 'm4a':
        return MediaType('audio', 'mp4');
      case 'jpg':
      case 'jpeg':
        return MediaType('image', 'jpeg');
      case 'png':
        return MediaType('image', 'png');
      case 'webp':
        return MediaType('image', 'webp');
      default:
        return MediaType('application', 'octet-stream');
    }
  }

  void dispose() => _client.close();

  dynamic _decode(http.Response res) {
    if (res.body.isEmpty) {
      if (res.statusCode >= 200 && res.statusCode < 300) return null;
      throw ApiException(res.statusCode, 'HTTP ${res.statusCode}');
    }
    dynamic data;
    try {
      data = jsonDecode(res.body);
    } catch (_) {
      throw ApiException(res.statusCode, 'HTTP ${res.statusCode}: phản hồi không hợp lệ');
    }
    if (res.statusCode >= 200 && res.statusCode < 300) return data;
    final msg = (data is Map && data['message'] != null)
        ? data['message'].toString()
        : 'HTTP ${res.statusCode}';
    throw ApiException(res.statusCode, msg);
  }
}
