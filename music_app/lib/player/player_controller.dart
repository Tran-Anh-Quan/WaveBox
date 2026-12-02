import 'dart:async';
import 'dart:io';
import 'package:audio_session/audio_session.dart';
import 'package:flutter/foundation.dart';
import 'package:just_audio/just_audio.dart';
import 'package:just_audio_background/just_audio_background.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../data/app_database.dart';
import '../models/song.dart';
import '../services/audio_cache_service.dart';
import '../core/audio/codec_detector.dart';
import '../core/debug_log.dart';
import '../core/network/api_client.dart'
    show mediaHeadersFor, resolveMediaUrl;
import '../widgets/ui_kit.dart' show resolveArtUrl;

enum PlayRepeat { off, all, one }

/// Lỗi file dùng codec mà thiết bị không có bộ giải mã.
///
/// Ví dụ ALAC (Apple Lossless) trong file .m4a: Android không có decoder
/// `audio/alac`, nên Media3 fallback sang decoder MP3 và phát im lặng mà không
/// báo lỗi. Lớp này giúp app báo rõ nguyên nhân cho người dùng.
class UnsupportedCodecException implements Exception {
  final String message;
  final String codec;

  const UnsupportedCodecException(this.message, {required this.codec});

  @override
  String toString() => message;
}

/// Core audio engine: Play/Pause/Next/Previous/Seek + Shuffle/Repeat,
/// background playback, audio-focus & noisy-event handling via just_audio.
class PlayerController extends ChangeNotifier {
  final AudioPlayer _player = AudioPlayer();
  final AppDatabase _db = AppDatabase();

  List<Song> queue = [];
  int currentIndex = -1;
  bool shuffle = false;
  PlayRepeat repeat = PlayRepeat.off;
  List<int> _shuffleOrder = [];
  int _shufflePos = 0;
  Timer? _sleepTimer;
  DateTime? sleepUntil;

  Duration position = Duration.zero;
  Duration duration = Duration.zero;
  bool playing = false;
  bool loading = false;
  String? error;
  double volume = 1.0;
  bool muted = false;
  int _playSeq = 0;
  int _consecutiveErrors = 0;

  /// Vị trí phát hiện tại, cập nhật liên tục.
  ///
  /// Tách riêng khỏi [notifyListeners] vì position thay đổi ~5 lần/giây. Nếu
  /// đưa nó vào thông báo chung, toàn bộ widget đang `watch` controller sẽ
  /// rebuild liên tục → giật hình. Widget thanh tiến độ chỉ cần lắng nghe
  /// `ValueNotifier` này.
  final ValueNotifier<Duration> positionNotifier = ValueNotifier(Duration.zero);

  /// Thời lượng bài hiện tại, cũng được tách riêng vì lý do tương tự.
  final ValueNotifier<Duration> durationNotifier = ValueNotifier(Duration.zero);

  StreamSubscription<Duration>? _posSub;
  StreamSubscription<Duration?>? _durSub;
  StreamSubscription<PlayerState>? _stateSub;
  // #region agent log
  StreamSubscription<PlaybackEvent>? _eventSub;
  // #endregion

  PlayerController() {
    _posSub = _player.positionStream.listen((p) {
      position = p;
      // Chỉ thông báo cho thanh tiến độ, không rebuild cả cây widget.
      positionNotifier.value = p;
    });
    _durSub = _player.durationStream.listen((d) {
      final next = d ?? Duration.zero;
      if (next == duration) return;
      duration = next;
      durationNotifier.value = next;
      notifyListeners();
    });
    _stateSub = _player.playerStateStream.listen((s) {
      playing = s.playing;
      // #region agent log
      unawaited(DebugLog.instance.write(
        hypothesisId: 'H4-state',
        location: 'player_controller.dart:playerStateStream',
        message: 'player state changed',
        data: {
          'playing': s.playing,
          'processingState': s.processingState.name,
          'current': current?.title,
          'format': current?.format,
          'data': current?.data,
        },
      ));
      // #endregion
      if (s.processingState == ProcessingState.completed) {
        _onCompleted();
      }
      notifyListeners();
    });
    // #region agent log
    _eventSub = _player.playbackEventStream.listen(
      (event) {},
      onError: (Object e, StackTrace st) {
        unawaited(DebugLog.instance.write(
          hypothesisId: 'H5-playback-event-error',
          location: 'player_controller.dart:playbackEventStream',
          message: 'playback event stream error',
          data: {
            'error': e.toString(),
            'errorType': e.runtimeType.toString(),
            'causeChain': _causeChain(e),
            'current': current?.title,
            'format': current?.format,
            'data': current?.data,
          },
        ));
      },
    );
    // #endregion
  }

  Song? get current =>
      (currentIndex >= 0 && currentIndex < queue.length) ? queue[currentIndex] : null;

  Future<void> initSession() async {
    try {
      final session = await AudioSession.instance;
      await session.configure(const AudioSessionConfiguration.music());
      // Ngắt âm thanh (cuộc gọi, app khác) → tạm dừng gọn, tránh tiếng bị cắt/rè.
      session.interruptionEventStream.listen((event) {
        if (event.begin && playing) _player.pause();
      });
      session.becomingNoisyEventStream.listen((_) {
        if (playing) _player.pause();
      });
    } catch (_) {}
  }

  Future<void> loadPrefs() async {
    try {
      final p = await SharedPreferences.getInstance();
      shuffle = p.getBool('shuffle') ?? false;
      repeat = PlayRepeat.values[p.getInt('repeat') ?? 0];
      // Không còn thanh chỉnh âm lượng riêng trong UI nên luôn giữ mức 100%
      // (tránh bị kẹt trạng thái mute/0% đã lưu từ phiên bản trước).
      volume = 1.0;
      muted = false;
      await _player.setVolume(1.0);
      notifyListeners();
    } catch (_) {}
  }

  Future<void> _savePrefs() async {
    try {
      final p = await SharedPreferences.getInstance();
      await p.setBool('shuffle', shuffle);
      await p.setInt('repeat', repeat.index);
      await p.setDouble('volume', volume);
      await p.setBool('muted', muted);
    } catch (_) {}
  }

  /// Lưu cài đặt sau khi ngừng thao tác (debounce).
  ///
  /// Slider volume phát ra hàng chục sự kiện mỗi lần kéo. Nếu ghi
  /// SharedPreferences ngay mỗi lần thì mỗi sự kiện đều là một lần ghi
  /// đĩa → kéo slider bị nghẽn và vòng lặp UI bị chậm.
  Timer? _prefsTimer;

  void _scheduleSavePrefs() {
    _prefsTimer?.cancel();
    _prefsTimer = Timer(const Duration(milliseconds: 400), () {
      unawaited(_savePrefs());
    });
  }

  Future<void> setVolume(double v) async {
    volume = v.clamp(0.0, 1.0);
    if (volume > 0) muted = false;
    await _player.setVolume(muted ? 0.0 : volume);
    _scheduleSavePrefs();
    notifyListeners();
  }

  Future<void> toggleMute() async {
    muted = !muted;
    await _player.setVolume(muted ? 0.0 : volume);
    _scheduleSavePrefs();
    notifyListeners();
  }

  MediaItem _toMediaItem(Song s) {
    final art = s.artUri;
    Uri? artUri;
    if (art != null && art.isNotEmpty) {
      if (art.startsWith('/')) {
        // Ảnh online dạng đường dẫn tương đối: ghép với base URL backend.
        artUri = Uri.parse(resolveArtUrl(art));
      } else if (art.startsWith('http')) {
        artUri = Uri.parse(art);
      } else {
        // Ảnh local (file): dùng URI file để notification/lockscreen hiển thị được.
        artUri = Uri.file(art);
      }
    }
    return MediaItem(
      id: s.data,
      title: s.title,
      artist: s.artist,
      album: s.album,
      duration: s.durationMs > 0 ? Duration(milliseconds: s.durationMs) : null,
      artUri: artUri,
    );
  }

  Future<void> setQueue(List<Song> songs, {int startAt = 0}) async {
    queue = List.of(songs);
    _rebuildShuffle();
    currentIndex = startAt.clamp(0, queue.isEmpty ? 0 : queue.length - 1);
    if (queue.isEmpty) return;
    await _playAt(currentIndex);
  }

  void _rebuildShuffle() {
    _shuffleOrder = List.generate(queue.length, (i) => i)..shuffle();
    _shufflePos = 0;
  }

  Future<void> _playAt(int index) async {
    if (index < 0 || index >= queue.length) return;
    final seq = ++_playSeq;
    currentIndex = index;
    loading = true;
    error = null;
    position = Duration.zero;
    positionNotifier.value = Duration.zero;
    final s = queue[index];
    duration = s.durationMs > 0 ? Duration(milliseconds: s.durationMs) : Duration.zero;
    durationNotifier.value = duration;
    notifyListeners();
    try {
      final source = await _buildSource(s);
      if (seq != _playSeq) return;
      // #region agent log
      unawaited(DebugLog.instance.write(
        hypothesisId: 'H1-source',
        location: 'player_controller.dart:_playAt',
        message: 'AudioSource built for song',
        data: {
          'title': s.title,
          'format': s.format,
          'isOnline': s.isOnline,
          'data': s.data,
          'resolvedUrl': resolveMediaUrl(s.data),
          'sourceType': source.runtimeType.toString(),
          'sourceValue': source.toString(),
        },
      ));
      // #endregion
      // Timeout phải đủ rộng cho file nhạc lớn (.m4a/.flac 40-100 MB) trên
      // đường mạng chậm: ExoPlayer phải đọc tới cuối file để tìm `moov` atom
      // của container MP4 nếu file không được "fast start". Timeout 15 giây
      // khiến player báo lỗi và huỷ request dù file vẫn tải được.
      final loadedDur = await _player
          .setAudioSource(source)
          .timeout(const Duration(seconds: 60));
      if (seq != _playSeq) return;
      if (loadedDur != null && loadedDur > Duration.zero) {
        duration = loadedDur;
        durationNotifier.value = loadedDur;
      }
      _consecutiveErrors = 0;
      loading = false;
      notifyListeners();
      await _player.setVolume(1.0);
      unawaited(_player.play());
      unawaited(_db.pushHistory(s));
      if (s.isOnline || s.data.startsWith('http')) {
        unawaited(AudioCacheService.instance.prefetch(s.data, format: s.format));
      }
      // Tải trước bài kế tiếp để lần chuyển bài sau không phải chờ mạng.
      unawaited(_prefetchNext());
    } on PlayerInterruptedException {
      // Bị ngắt bình thường do người dùng chuyển sang bài khác khi đang load.
      return;
    } catch (e) {
      if (seq != _playSeq) return;
      debugPrint('[PlayerController] Lỗi phát "${s.title}" (${s.data}): $e');
      // #region agent log
      unawaited(DebugLog.instance.write(
        hypothesisId: 'H2-error',
        location: 'player_controller.dart:_playAt/catch',
        message: 'setAudioSource failed',
        data: {
          'title': s.title,
          'format': s.format,
          'data': s.data,
          'error': e.toString(),
          'errorType': e.runtimeType.toString(),
          'causeChain': _causeChain(e),
        },
      ));
      // #endregion
      unawaited(_player.stop());
      // Codec không được hỗ trợ (ví dụ ALAC trong .m4a): báo đúng nguyên nhân
      // để người dùng biết cần chuyển đổi file, không phải lỗi mạng.
      if (e is UnsupportedCodecException) {
        _consecutiveErrors = 0;
        error = e.message;
        notifyListeners();
        return;
      }
      // 401 = backend từ chối vì thiếu/hết hạn token. Báo riêng để người dùng
      // biết cần đăng nhập lại, thay vì báo chung "không tải được nhạc".
      if (_isUnauthorized(e)) {
        _consecutiveErrors = 0;
        error = 'Phiên đăng nhập không hợp lệ hoặc đã hết hạn. '
            'Vui lòng đăng nhập lại để phát nhạc trực tuyến.';
        notifyListeners();
        return;
      }
      _consecutiveErrors++;
      if (_consecutiveErrors < queue.length) {
        error = 'Không phát được "${s.title}". Đang chuyển bài...';
        notifyListeners();
        Future.delayed(const Duration(milliseconds: 600), () {
          if (seq == _playSeq) next();
        });
      } else {
        error = 'Không tải được nhạc (${s.title}). Kiểm tra kết nối hoặc làm mới danh sách.';
        notifyListeners();
      }
    } finally {
      if (seq == _playSeq) {
        loading = false;
        notifyListeners();
      }
    }
  }

  /// Duyệt chuỗi `cause` của lỗi để tìm mã HTTP 401.
  ///
  /// ExoPlayer ném `HttpDataSource.InvalidResponseCodeException` (mã 401) bọc
  /// trong `PlayerException`; lỗi này không xuất hiện trong `toString()` của
  /// lỗi just_audio nên phải duyệt từng lớp bọc để lấy đúng mã.
  static bool _isUnauthorized(Object error) {
    Object? current = error;
    var depth = 0;
    while (current != null && depth < 10) {
      final text = current.toString();
      if (text.contains('InvalidResponseCodeException')) {
        final m = RegExp(r'(?:responseCode|code)[:= ]\s*(\d{3})').firstMatch(text);
        if (m != null) return m.group(1) == '401';
        return true;
      }
      if (text.contains('401')) return true;
      current = _causeOf(current);
      depth++;
    }
    return false;
  }

  /// Lấy `cause` của một lỗi bất kỳ mà không phụ thuộc kiểu just_audio.
  static Object? _causeOf(Object error) {
    try {
      final dynamic e = error;
      return e.cause;
    } catch (_) {
      return null;
    }
  }

  /// #region agent log
  /// Dựng chuỗi mô tả toàn bộ chuỗi `cause` của lỗi, để ghi log debug.
  static String _causeChain(Object error) {
    final parts = <String>[];
    Object? current = error;
    var depth = 0;
    while (current != null && depth < 10) {
      parts.add('${current.runtimeType}: $current');
      current = _causeOf(current);
      depth++;
    }
    return parts.join(' || ');
  }
  // #endregion

  /// Dựng nguồn phát cho một bài.
  ///
  /// Với nhạc online: nếu bản tải đã nằm trong cache thì phát thẳng file
  /// cục bộ (không buffer qua mạng → khởi động tức thì). Nếu chưa có thì
  /// phát từ URL và tải bản cache chạy nền.
  ///
  /// Phát hiện bài online bằng cả [isOnline] lẫn kiểm tra URL thực tế trong
  /// [data], vì một số nguồn (playlist, favorites, history) có thể không giữ
  /// cờ isOnline khi lưu/đọc lại từ DB.
  Future<AudioSource> _buildSource(Song s) async {
    final tag = _toMediaItem(s);
    final downloadedPath = await _db.getDownloadPath(s.id);
    if (downloadedPath != null) {
      final downloadedFile = File(downloadedPath);
      if (await downloadedFile.exists() && await downloadedFile.length() > 0) {
        // #region agent log
        unawaited(DebugLog.instance.write(
          hypothesisId: 'H3-kind',
          location: 'player_controller.dart:_buildSource',
          message: 'Using downloaded file',
          data: {
            'title': s.title,
            'format': s.format,
            'path': downloadedFile.path,
            'bytes': await downloadedFile.length(),
          },
        ));
        // #endregion
        await _guardUnsupportedCodec(s, downloadedFile.path);
        return AudioSource.uri(Uri.file(downloadedFile.path), tag: tag);
      }
    }
    final url = resolveMediaUrl(s.data);
    final isRemote = s.isOnline ||
        s.data.startsWith('http') ||
        s.data.startsWith('/api/');
    if (!isRemote) {
      // #region agent log
      unawaited(DebugLog.instance.write(
        hypothesisId: 'H3-kind',
        location: 'player_controller.dart:_buildSource',
        message: 'Using local device file',
        data: {
          'title': s.title,
          'format': s.format,
          'path': s.data,
          'exists': File(s.data).existsSync(),
        },
      ));
      // #endregion
      await _guardUnsupportedCodec(s, s.data);
      return AudioSource.uri(Uri.file(s.data), tag: tag);
    }
    final cached = await AudioCacheService.instance.cachedFile(url, format: s.format);
    if (cached != null) {
      // #region agent log
      unawaited(DebugLog.instance.write(
        hypothesisId: 'H3-kind',
        location: 'player_controller.dart:_buildSource',
        message: 'Using cached file',
        data: {
          'title': s.title,
          'format': s.format,
          'path': cached.path,
          'bytes': await cached.length(),
        },
      ));
      // #endregion
      await _guardUnsupportedCodec(s, cached.path);
      return AudioSource.uri(Uri.file(cached.path), tag: tag);
    }
    // Backend yêu cầu token để phát nhạc → gắn header Authorization.
    // Chỉ gắn khi URL trỏ về chính backend (URL presigned của B2 đã có
    // chữ ký riêng, thêm header sẽ khiến B2 từ chối).
    final headers = mediaHeadersFor(url);
    // #region agent log
    unawaited(DebugLog.instance.write(
      hypothesisId: 'H3-kind',
      location: 'player_controller.dart:_buildSource',
      message: 'Streaming from URL',
      data: {
        'title': s.title,
        'format': s.format,
        'url': url,
        'hasAuthHeader': headers.isNotEmpty,
      },
    ));
    // #endregion
    return AudioSource.uri(
      Uri.parse(url),
      headers: headers.isEmpty ? null : headers,
      tag: tag,
    );
  }

  /// Chặn phát file dùng codec mà thiết bị không giải mã được.
  ///
  /// Trường hợp điển hình là ALAC (Apple Lossless) trong file .m4a: Android
  /// không có decoder `audio/alac`, nên Media3 fallback sang decoder MP3 và
  /// phát ra im lặng mà **không báo lỗi**. Báo lỗi rõ ràng giúp người dùng
  /// biết cần chuyển đổi file thay vì tưởng app bị treo.
  ///
  /// Ném [UnsupportedCodecException] để luồng phát xử lý như lỗi phát bình
  /// thường (chuyển bài tiếp theo và hiện thông báo).
  Future<void> _guardUnsupportedCodec(Song s, String path) async {
    if (!path.toLowerCase().endsWith('.m4a')) return;
    final codec = await CodecDetector.detectAudioCodec(path);
    if (codec == null) return;
    if (CodecDetector.isSupportedOnAndroid(codec)) return;
    // #region agent log
    unawaited(DebugLog.instance.write(
      hypothesisId: 'H6-unsupported-codec',
      location: 'player_controller.dart:_guardUnsupportedCodec',
      message: 'Unsupported audio codec detected',
      data: {
        'title': s.title,
        'path': path,
        'codec': codec,
      },
    ));
    // #endregion
    throw UnsupportedCodecException(
      CodecDetector.unsupportedMessage(s.title, codec),
      codec: codec,
    );
  }

  /// Tải trước bài sẽ phát kế tiếp (bài online) để chuyển bài không bị đứng.
  Future<void> _prefetchNext() async {
    if (queue.isEmpty) return;
    final nextIndex = shuffle && _shuffleOrder.isNotEmpty
        ? _shuffleOrder[(_shufflePos + 1) % _shuffleOrder.length]
        : (currentIndex + 1) % queue.length;
    if (nextIndex < 0 || nextIndex >= queue.length) return;
    final next = queue[nextIndex];
    if (!next.isOnline && !next.data.startsWith('http')) return;
    final downloadedPath = await _db.getDownloadPath(next.id);
    if (downloadedPath != null) {
      final downloadedFile = File(downloadedPath);
      if (await downloadedFile.exists() && await downloadedFile.length() > 0) {
        return;
      }
    }
    await AudioCacheService.instance.prefetch(next.data, format: next.format);
  }

  Future<void> playSong(Song s) async {
    final i = queue.indexWhere((e) => e.data == s.data && e.id == s.id);
    if (i >= 0) {
      await _playAt(i);
    } else {
      queue = [...queue, s];
      await _playAt(queue.length - 1);
    }
  }

  Future<void> toggle() async {
    if (playing) {
      await _player.pause();
    } else {
      if (_player.processingState == ProcessingState.idle && current != null) {
        await _playAt(currentIndex);
      } else {
        await _player.play();
      }
    }
  }

  Future<void> next() async {
    if (queue.isEmpty) return;
    if (shuffle) {
      _shufflePos = (_shufflePos + 1) % _shuffleOrder.length;
      await _playAt(_shuffleOrder[_shufflePos]);
    } else {
      await _playAt((currentIndex + 1) % queue.length);
    }
  }

  Future<void> previous() async {
    if (queue.isEmpty) return;
    if (position.inSeconds > 3) {
      await seek(Duration.zero);
      return;
    }
    if (shuffle) {
      _shufflePos = (_shufflePos - 1 + _shuffleOrder.length) % _shuffleOrder.length;
      await _playAt(_shuffleOrder[_shufflePos]);
    } else {
      await _playAt((currentIndex - 1 + queue.length) % queue.length);
    }
  }

  Future<void> seek(Duration d) => _player.seek(d);

  void _onCompleted() {
    if (repeat == PlayRepeat.one) {
      _playAt(currentIndex);
    } else if (repeat == PlayRepeat.all) {
      next();
    } else {
      if (shuffle || currentIndex < queue.length - 1) {
        next();
      }
    }
  }

  Future<void> toggleShuffle() async {
    shuffle = !shuffle;
    if (shuffle) _rebuildShuffle();
    await _savePrefs();
    notifyListeners();
  }

  Future<void> cycleRepeat() async {
    repeat = PlayRepeat.values[(repeat.index + 1) % PlayRepeat.values.length];
    await _player.setLoopMode(
        repeat == PlayRepeat.one ? LoopMode.one : LoopMode.off);
    await _savePrefs();
    notifyListeners();
  }

  void setSleepTimer(Duration? d) {
    _sleepTimer?.cancel();
    _sleepTimer = null;
    sleepUntil = null;
    if (d != null) {
      sleepUntil = DateTime.now().add(d);
      _sleepTimer = Timer(d, () async {
        await _player.pause();
        sleepUntil = null;
        notifyListeners();
      });
    }
    notifyListeners();
  }

  @override
  void dispose() {
    _posSub?.cancel();
    _durSub?.cancel();
    _stateSub?.cancel();
    // #region agent log
    _eventSub?.cancel();
    // #endregion
    _sleepTimer?.cancel();
    _prefsTimer?.cancel();
    positionNotifier.dispose();
    durationNotifier.dispose();
    _player.dispose();
    super.dispose();
  }
}

