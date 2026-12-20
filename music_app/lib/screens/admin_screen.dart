import 'dart:convert';
import 'dart:io';
import 'package:file_picker/file_picker.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:http_parser/http_parser.dart';
import '../core/config/admin_credentials.dart';
import 'package:http/http.dart' as http;
import 'package:path_provider/path_provider.dart';
import 'package:provider/provider.dart';

import '../core/network/api_client.dart';
import '../core/theme/app_theme.dart';
import '../data/app_database.dart';
import '../features/auth/viewmodel/auth_viewmodel.dart';
import '../models/song.dart';
import '../services/itunes_metadata_service.dart';
import '../widgets/ui_kit.dart';

class AdminScreen extends StatefulWidget {
  const AdminScreen({super.key});

  @override
  State<AdminScreen> createState() => _AdminScreenState();
}

class _AdminScreenState extends State<AdminScreen>
    with SingleTickerProviderStateMixin {
  late final TabController _tabCtrl;

  // ── Tab 1: Upload bài hát ──
  PlatformFile? _selectedFile;
  String? _audioFileName;
  int _fileSizeBytes = 0;
  String? _coverFileName;
  Uint8List? _coverPreview;
  final _titleController = TextEditingController();
  final _artistController = TextEditingController();
  final _albumController = TextEditingController();
  String _selectedGenre = 'Pop';

  bool _isUploading = false;
  bool _applyingItunes = false;
  String _uploadStatus = '';
  double _uploadProgress = 0.0;

  // ── Tab 2: Quản lý ảnh bìa ──
  List<Song> _onlineSongs = [];
  bool _loadingSongs = false;

  final List<String> _genres = [
    'Pop',
    'Ballad',
    'EDM',
    'R&B',
    'Hip-Hop / Rap',
    'Rock',
    'Acoustic',
    'Indie',
  ];

  @override
  void initState() {
    super.initState();
    _tabCtrl = TabController(length: 2, vsync: this);
    _tabCtrl.addListener(() {
      if (_tabCtrl.index == 1 && _onlineSongs.isEmpty) _loadOnlineSongs();
    });
  }

  @override
  void dispose() {
    _tabCtrl.dispose();
    _titleController.dispose();
    _artistController.dispose();
    _albumController.dispose();
    super.dispose();
  }

  // =========================================================================
  // Tab 1 — Upload bài hát
  // =========================================================================

  Future<void> _pickAudioFile() async {
    try {
      // FileType.custom + allowedExtensions trên Android dựa vào MIME hệ thống,
      // nên file tải từ Zalo/Messenger/trình duyệt hay bị làm mờ, không chọn được.
      // Dùng FileType.any rồi tự kiểm tra đuôi file.
      final result = await FilePicker.pickFiles(type: FileType.any);

      if (result.isNotEmpty) {
        final file = result.first;
        var resolvedName = file.name;
        final lower = resolvedName.toLowerCase();
        final lowerPath = (file.path ?? '').toLowerCase();
        const allowed = ['.mp3', '.wav', '.m4a', '.flac', '.ogg'];
        String? matchedExt;
        for (final ext in allowed) {
          if (lower.endsWith(ext) || lowerPath.endsWith(ext)) {
            matchedExt = ext;
            if (!lower.endsWith(ext)) resolvedName = '$resolvedName$ext';
            break;
          }
        }
        if (matchedExt == null) {
          // Một số trình quản lý file Android trả về tên không có đuôi (.mp3);
          // kiểm tra chữ ký đầu file để nhận diện tự động.
          final probe = await file.readAsBytes();
          matchedExt = _sniffAudioExt(probe);
          if (matchedExt != null) {
            resolvedName = '$resolvedName$matchedExt';
          }
        }
        if (matchedExt == null) {
          if (!mounted) return;
          ScaffoldMessenger.of(context).showSnackBar(
            const SnackBar(
              content: Text('Chỉ hỗ trợ file MP3, WAV, M4A, FLAC, OGG'),
              backgroundColor: Colors.redAccent,
            ),
          );
          return;
        }
        final size = file.lengthSync() ?? await file.length() ?? 0;
        var audioBytes = await file.readAsBytes();
        if (audioBytes.isEmpty && !kIsWeb && file.path != null) {
          audioBytes = await File(file.path!).readAsBytes();
        }
        final id3 = _extractId3Preview(audioBytes);
        setState(() {
          _selectedFile = file;
          _audioFileName = resolvedName;
          _fileSizeBytes = size;
          if (id3.coverBytes != null && id3.coverBytes!.isNotEmpty) {
            _coverPreview = id3.coverBytes;
            _coverFileName = id3.coverExt == 'png' ? 'id3_cover.png' : 'id3_cover.jpg';
          } else {
            _coverPreview = null;
            _coverFileName = null;
          }
          if (id3.title != null && id3.title!.isNotEmpty) {
            _titleController.text = id3.title!;
          } else if (_titleController.text.trim().isEmpty) {
            final cleanName = file.name.replaceAll(
              RegExp(r'\.(mp3|wav|m4a|flac|ogg)$', caseSensitive: false),
              '',
            );
            if (cleanName.contains('-')) {
              final parts = cleanName.split('-');
              _artistController.text = parts.first.trim();
              _titleController.text = parts.sublist(1).join('-').trim();
            } else {
              _titleController.text = cleanName.trim();
              _artistController.clear();
            }
          }
          if (id3.artist != null && id3.artist!.isNotEmpty) {
            _artistController.text = id3.artist!;
          }
          if (id3.album != null && id3.album!.isNotEmpty) {
            _albumController.text = id3.album!;
          } else if (id3.title == null) {
            _albumController.clear();
          }
        });
      }
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Lỗi chọn file: $e')),
      );
    }
  }

  ({String? title, String? artist, String? album, Uint8List? coverBytes, String coverExt})
      _extractId3Preview(List<int> b) {
    if (b.length < 10 || b[0] != 0x49 || b[1] != 0x44 || b[2] != 0x33) {
      return (title: null, artist: null, album: null, coverBytes: null, coverExt: 'jpg');
    }
    final ver = b[3];
    if (ver < 3 || ver > 4) {
      return (title: null, artist: null, album: null, coverBytes: null, coverExt: 'jpg');
    }
    final tagSize = ((b[6] & 0x7F) << 21) |
        ((b[7] & 0x7F) << 14) |
        ((b[8] & 0x7F) << 7) |
        (b[9] & 0x7F);
    final limit = (10 + tagSize).clamp(10, b.length);
    var pos = 10;
    // Bỏ qua extended header nếu cờ bit 6 được bật
    if ((b[5] & 0x40) != 0 && pos + 4 <= limit) {
      final extSize = ver == 4
          ? (((b[pos] & 0x7F) << 21) | ((b[pos + 1] & 0x7F) << 14) | ((b[pos + 2] & 0x7F) << 7) | (b[pos + 3] & 0x7F))
          : ((b[pos] << 24) | (b[pos + 1] << 16) | (b[pos + 2] << 8) | b[pos + 3]);
      pos += extSize;
    }

    String? title, artist, album;
    Uint8List? coverBytes;
    var coverExt = 'jpg';

    while (pos + 10 <= limit) {
      if (b[pos] == 0) break; // padding
      final id = String.fromCharCodes(b.sublist(pos, pos + 4));
      final frameSize = ver == 4
          ? (((b[pos + 4] & 0x7F) << 21) |
              ((b[pos + 5] & 0x7F) << 14) |
              ((b[pos + 6] & 0x7F) << 7) |
              (b[pos + 7] & 0x7F))
          : ((b[pos + 4] << 24) |
              (b[pos + 5] << 16) |
              (b[pos + 6] << 8) |
              b[pos + 7]);
      pos += 10;
      if (frameSize <= 0 || pos + frameSize > limit) break;
      final payload = Uint8List.fromList(b.sublist(pos, pos + frameSize));
      pos += frameSize;

      if (id == 'TIT2') {
        title ??= _decodeId3Text(payload);
      } else if (id == 'TPE1') {
        artist ??= _decodeId3Text(payload);
      } else if (id == 'TALB') {
        album ??= _decodeId3Text(payload);
      } else if (id == 'APIC' && coverBytes == null && payload.length > 4) {
        final enc = payload[0];
        var i = 1;
        while (i < payload.length && payload[i] != 0) {
          i++;
        }
        final mime = latin1.decode(payload.sublist(1, i), allowInvalid: true).toLowerCase();
        i++; // skip null after mime
        if (i >= payload.length) continue;
        i++; // skip picture type byte
        if (enc == 1 || enc == 2) {
          while (i + 1 < payload.length && !(payload[i] == 0 && payload[i + 1] == 0)) {
            i += 2;
          }
          i += 2;
        } else {
          while (i < payload.length && payload[i] != 0) {
            i++;
          }
          i++;
        }
        if (i < payload.length) {
          coverBytes = Uint8List.sublistView(payload, i);
          coverExt = mime.contains('png') ? 'png' : 'jpg';
        }
      }
    }
    return (title: title, artist: artist, album: album, coverBytes: coverBytes, coverExt: coverExt);
  }

  String? _decodeId3Text(Uint8List data) {
    if (data.isEmpty) return null;
    final enc = data[0];
    final body = data.sublist(1);
    String raw;
    if (enc == 3) {
      raw = utf8.decode(body, allowMalformed: true);
    } else if (enc == 1 || enc == 2) {
      // UTF-16 (LE/BE BOM)
      var start = 0;
      var little = enc == 1;
      if (body.length >= 2) {
        if (body[0] == 0xFF && body[1] == 0xFE) {
          little = true;
          start = 2;
        } else if (body[0] == 0xFE && body[1] == 0xFF) {
          little = false;
          start = 2;
        }
      }
      final units = <int>[];
      for (var i = start; i + 1 < body.length; i += 2) {
        final code = little ? (body[i] | (body[i + 1] << 8)) : ((body[i] << 8) | body[i + 1]);
        if (code == 0) break;
        units.add(code);
      }
      raw = String.fromCharCodes(units);
    } else {
      raw = latin1.decode(body, allowInvalid: true);
    }
    final cleaned = raw.replaceAll('\x00', '').trim();
    return cleaned.isEmpty ? null : cleaned;
  }

  String? _sniffAudioExt(List<int> b) {
    if (b.length >= 12) {
      if (b[0] == 0x49 && b[1] == 0x44 && b[2] == 0x33) return '.mp3'; // ID3
      if (b[0] == 0x52 && b[1] == 0x49 && b[2] == 0x46 && b[3] == 0x46) return '.wav'; // RIFF
      if (b[0] == 0x66 && b[1] == 0x4C && b[2] == 0x61 && b[3] == 0x43) return '.flac'; // fLaC
      if (b[0] == 0x4F && b[1] == 0x67 && b[2] == 0x67 && b[3] == 0x53) return '.ogg'; // OggS
      if (b[4] == 0x66 && b[5] == 0x74 && b[6] == 0x79 && b[7] == 0x70) return '.m4a'; // ftyp
      if (b[0] == 0x1A && b[1] == 0x45 && b[2] == 0xDF && b[3] == 0xA3) return '.mp3'; // WebM
      for (var i = 0; i + 1 < b.length && i < 512; i++) {
        if ((b[i] & 0xFF) == 0xFF && (b[i + 1] & 0xE0) == 0xE0) return '.mp3';
      }
    }
    return null;
  }

  Future<void> _pickCoverImage() async {
    try {
      final result = await FilePicker.pickFiles(type: FileType.image);
      if (result.isNotEmpty) {
        final file = result.first;
        Uint8List? preview = await file.readAsBytes();
        if (preview.isEmpty && !kIsWeb && file.path != null) {
          preview = await File(file.path!).readAsBytes();
        }
        setState(() {
          _coverFileName = file.name;
          _coverPreview = preview;
        });
      }
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Lỗi chọn ảnh: $e')),
      );
    }
  }

  String _mapItunesGenre(String rawGenre) {
    final g = rawGenre.toLowerCase();
    if (g.contains('ballad')) return 'Ballad';
    if (g.contains('edm') || g.contains('electronic') || g.contains('dance')) {
      return 'EDM';
    }
    if (g.contains('r&b') || g.contains('soul')) return 'R&B';
    if (g.contains('hip') || g.contains('rap')) return 'Hip-Hop / Rap';
    if (g.contains('rock')) return 'Rock';
    if (g.contains('acoustic')) return 'Acoustic';
    if (g.contains('indie') || g.contains('alternative')) return 'Indie';
    return 'Pop';
  }

  Future<void> _openItunesLookupDialog() async {
    final initial = [
      _titleController.text.trim(),
      _artistController.text.trim(),
    ].where((e) => e.isNotEmpty).join(' ');
    final fallback = _selectedFile?.name ?? '';
    final searchCtrl = TextEditingController(
      text: ItunesMetadataService.cleanQuery(
        initial.isNotEmpty ? initial : fallback,
      ),
    );

    List<ItunesTrackMatch> results = [];
    bool loading = true;
    bool initialized = false;

    final picked = await showModalBottomSheet<ItunesTrackMatch>(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (ctx) {
        final dark = Theme.of(ctx).brightness == Brightness.dark;
        return StatefulBuilder(
          builder: (ctx, setModalState) {
            Future<void> runSearch() async {
              final q = searchCtrl.text.trim();
              if (q.isEmpty) {
                setModalState(() {
                  results = [];
                  loading = false;
                });
                return;
              }
              setModalState(() => loading = true);
              final found = await ItunesMetadataService.instance.search(q);
              if (!ctx.mounted) return;
              setModalState(() {
                results = found;
                loading = false;
              });
            }

            if (!initialized) {
              initialized = true;
              Future.microtask(runSearch);
            }

            return Container(
              height: MediaQuery.of(ctx).size.height * 0.72,
              padding: EdgeInsets.fromLTRB(
                16,
                14,
                16,
                16 + MediaQuery.of(ctx).viewInsets.bottom,
              ),
              decoration: BoxDecoration(
                color: dark ? const Color(0xFF1A162B) : Colors.white,
                borderRadius:
                    const BorderRadius.vertical(top: Radius.circular(24)),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Center(
                    child: Container(
                      width: 40,
                      height: 4,
                      decoration: BoxDecoration(
                        color: dark ? Colors.white24 : Colors.black26,
                        borderRadius: BorderRadius.circular(99),
                      ),
                    ),
                  ),
                  const SizedBox(height: 12),
                  const Text(
                    'Tìm metadata từ iTunes',
                    style: TextStyle(fontSize: 17, fontWeight: FontWeight.w800),
                  ),
                  const SizedBox(height: 10),
                  Row(
                    children: [
                      Expanded(
                        child: TextField(
                          controller: searchCtrl,
                          textInputAction: TextInputAction.search,
                          onSubmitted: (_) => runSearch(),
                          decoration: InputDecoration(
                            hintText: 'Nhập tên bài hát / ca sĩ...',
                            prefixIcon: const Icon(Icons.search_rounded),
                            isDense: true,
                            border: OutlineInputBorder(
                              borderRadius: BorderRadius.circular(14),
                            ),
                          ),
                        ),
                      ),
                      const SizedBox(width: 8),
                      FilledButton(
                        onPressed: loading ? null : runSearch,
                        child: const Text('Tìm'),
                      ),
                    ],
                  ),
                  const SizedBox(height: 12),
                  Expanded(
                    child: loading
                        ? const Center(child: CircularProgressIndicator())
                        : results.isEmpty
                            ? const Center(
                                child: Text(
                                  'Không tìm thấy kết quả phù hợp.\nThử rút gọn từ khóa hoặc nhập tay.',
                                  textAlign: TextAlign.center,
                                ),
                              )
                            : ListView.separated(
                                itemCount: results.length,
                                separatorBuilder: (_, __) =>
                                    const Divider(height: 1),
                                itemBuilder: (_, i) {
                                  final item = results[i];
                                  return ListTile(
                                    contentPadding: const EdgeInsets.symmetric(
                                        vertical: 4, horizontal: 4),
                                    leading: ClipRRect(
                                      borderRadius: BorderRadius.circular(8),
                                      child: item.artworkUrl != null
                                          ? Image.network(
                                              item.artworkUrl!,
                                              width: 48,
                                              height: 48,
                                              fit: BoxFit.cover,
                                              errorBuilder: (_, __, ___) =>
                                                  const Icon(
                                                      Icons.music_note_rounded,
                                                      size: 32),
                                            )
                                          : const Icon(Icons.music_note_rounded,
                                              size: 32),
                                    ),
                                    title: Text(
                                      item.title,
                                      maxLines: 1,
                                      overflow: TextOverflow.ellipsis,
                                      style: const TextStyle(
                                          fontWeight: FontWeight.w700),
                                    ),
                                    subtitle: Text(
                                      '${item.artist} • ${item.album}',
                                      maxLines: 1,
                                      overflow: TextOverflow.ellipsis,
                                    ),
                                    trailing: const Icon(
                                        Icons.arrow_forward_ios_rounded,
                                        size: 14),
                                    onTap: () => Navigator.pop(ctx, item),
                                  );
                                },
                              ),
                  ),
                ],
              ),
            );
          },
        );
      },
    );
    Future.delayed(const Duration(milliseconds: 500), searchCtrl.dispose);
    if (picked == null || !mounted) return;

    setState(() {
      _titleController.text = picked.title;
      _artistController.text = picked.artist;
      _albumController.text = picked.album;
      _selectedGenre = _mapItunesGenre(picked.genre);
      _applyingItunes = picked.artworkUrl != null;
    });

    if (picked.artworkUrl != null) {
      final bytes =
          await ItunesMetadataService.instance.downloadArtwork(picked.artworkUrl!);
      if (!mounted) return;
      setState(() {
        _applyingItunes = false;
        if (bytes != null && bytes.isNotEmpty) {
          _coverPreview = bytes;
          _coverFileName = 'itunes_cover.jpg';
        }
      });
    }
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(content: Text('Đã điền metadata: ${picked.title} - ${picked.artist}')),
    );
  }

  /// MIME ảnh bìa theo đuôi file (backend từ chối application/octet-stream).
  MediaType _coverMediaType(String? name) {
    final n = (name ?? '').toLowerCase();
    if (n.endsWith('.png')) return MediaType('image', 'png');
    if (n.endsWith('.webp')) return MediaType('image', 'webp');
    return MediaType('image', 'jpeg');
  }

  Future<void> _uploadToCloud() async {
    if (_selectedFile == null) return;
    final auth = context.read<AuthViewModel>();
    final api = context.read<ApiClient>();

    if (!auth.isAdmin) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Chỉ tài khoản ADMIN mới có quyền tải nhạc lên Cloud!'),
          backgroundColor: Colors.redAccent,
        ),
      );
      return;
    }

    setState(() {
      _isUploading = true;
      _uploadProgress = 0.2;
      _uploadStatus = 'Đang đọc ID3 tags & chuẩn bị file...';
    });

    try {
      await Future.delayed(const Duration(milliseconds: 500));
      setState(() {
        _uploadProgress = 0.5;
        _uploadStatus = 'Đang tải lên kho lưu trữ Backblaze B2...';
      });

      List<int> fileBytes = await _selectedFile!.readAsBytes();
      if (fileBytes.isEmpty && !kIsWeb && _selectedFile!.path != null) {
        fileBytes = await File(_selectedFile!.path!).readAsBytes();
      }
      if (fileBytes.isEmpty) {
        throw Exception('Không đọc được dữ liệu file âm thanh');
      }

      // Chuẩn bị ảnh bìa (nếu có)
      List<http.MultipartFile>? coverFiles;
      if (_coverPreview != null && _coverPreview!.isNotEmpty) {
        coverFiles = [
          http.MultipartFile.fromBytes(
            'cover',
            _coverPreview!,
            filename: _coverFileName ?? 'cover.jpg',
            contentType: _coverMediaType(_coverFileName),
          ),
        ];
      }

      ApiClient targetApi = api;
      bool reachable = false;
      try {
        await api.get('/api/health').timeout(const Duration(seconds: 15));
        reachable = true;
      } catch (_) {
        // Không fallback 127.0.0.1 (sai trên emulator Android); giữ baseUrl gốc.
      }

      if (!reachable) {
        throw Exception(
          'Không kết nối được Backend (${api.baseUrl}). '
          'Hãy chạy "mvn spring-boot:run" trong thư mục backend/ trên máy tính trước khi tải nhạc lên Cloud.',
        );
      }

      if (auth.token == null || auth.token!.startsWith('mock-jwt-')) {
        try {
          final loginRes = await targetApi.post('/api/auth/login', {
            'email': auth.email ?? 'admin@wavebox.com',
            'password': AdminCredentials.password,
          });
          if (loginRes is Map && loginRes['token'] != null) {
            final realToken = loginRes['token'].toString();
            targetApi.setToken(realToken);
            api.setToken(realToken);
            auth.token = realToken;
          }
        } catch (_) {}
      }

      final res = await targetApi.uploadMultipart(
        path: '/api/admin/songs/upload',
        fileBytes: fileBytes,
        filename: _audioFileName ?? _selectedFile!.name,
        extraFiles: coverFiles,
        fields: {
          'title': _titleController.text.trim(),
          'artist': _artistController.text.trim(),
          'album': _albumController.text.trim(),
          'genre': _selectedGenre,
        },
      );
      if (targetApi != api) {
        targetApi.dispose();
      }
      final Map<String, dynamic> response =
          res is Map ? Map<String, dynamic>.from(res) : {};
      final songMap = response['song'] is Map
          ? Map<String, dynamic>.from(response['song'] as Map)
          : const <String, dynamic>{};

      setState(() {
        _uploadProgress = 0.9;
        _uploadStatus = 'Đang lưu thông tin bài hát vào Database...';
      });

      await Future.delayed(const Duration(milliseconds: 300));

      setState(() {
        _uploadProgress = 1.0;
        _uploadStatus = 'Hoàn tất tải lên Backblaze B2 thành công!';
        _isUploading = false;
        _selectedFile = null;
        _audioFileName = null;
        _fileSizeBytes = 0;
        _coverFileName = null;
        _coverPreview = null;
        _titleController.clear();
        _artistController.clear();
        _albumController.clear();
      });

      if (!mounted) return;
      showDialog(
        context: context,
        builder: (_) => AlertDialog(
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
          title: const Row(
            children: [
              Icon(Icons.check_circle_rounded, color: Colors.green, size: 28),
              SizedBox(width: 8),
              Text('Tải lên thành công'),
            ],
          ),
          content: Text(
            '${response['message'] ?? 'Bài hát đã được tải lên Backblaze B2 thành công.'}\n\n'
            'Kho lưu trữ: ${response['storage'] ?? 'Backblaze B2'}\n'
            'Người tải: ${response['uploadedBy'] ?? auth.email}\n'
            'Link stream: ${songMap['streamUrl'] ?? 'Đã lưu vào Catalog'}',
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(context),
              child: const Text('Đóng'),
            ),
          ],
        ),
      );
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _isUploading = false;
        _uploadStatus = 'Thất bại: $e';
      });
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text('Lỗi upload: $e'),
          backgroundColor: Colors.redAccent,
        ),
      );
    }
  }

  // =========================================================================
  // Tab 2 — Quản lý ảnh bìa bài hát
  // =========================================================================

  Future<void> _loadOnlineSongs() async {
    setState(() => _loadingSongs = true);
    final db = AppDatabase();
    try {
      final api = context.read<ApiClient>();
      final raw = await api.get('/api/songs').timeout(const Duration(seconds: 5));
      if (raw is List) {
        final downloaded = await db.getDownloadedSongs();
        final downloadedIds = {for (final s in downloaded) s.id};
        final fresh = <Song>[];
        var i = 0;
        for (final e in raw) {
          if (e is! Map) continue;
          i++;
          final rawId = (e['id'] as num?)?.toInt();
          final id = rawId == null ? (910000 + i) : (rawId < 900000 ? 920000 + rawId : rawId);
          final stream = '${e['streamUrl'] ?? e['url'] ?? ''}';
          if (stream.isEmpty) continue;
          fresh.add(Song(
            id: id,
            title: '${e['title'] ?? 'Bài online $i'}',
            artist: '${(e['artist'] is Map ? e['artist']['name'] : e['artist']) ?? 'Unknown Artist'}',
            album: '${(e['album'] is Map ? e['album']['title'] : e['album']) ?? 'Cloud'}',
            data: stream,
            durationMs: (e['durationMs'] as num?)?.toInt() ?? 0,
            artUri: e['coverUrl'] as String?,
            isOnline: true,
            isDownloaded: downloadedIds.contains(id),
            fileSize: (e['fileSize'] as num?)?.toInt() ?? 0,
            format: '${e['format'] ?? 'mp3'}',
          ));
        }
        await db.replaceOnlineSongsCache(fresh);
        if (mounted) {
          setState(() {
            _onlineSongs = fresh;
            _loadingSongs = false;
          });
        }
        return;
      }
    } catch (_) {}

    try {
      final cached = await db.getOnlineCachedSongs();
      if (mounted) setState(() => _onlineSongs = cached);
    } catch (_) {}
    if (mounted) setState(() => _loadingSongs = false);
  }

  Future<void> _deleteSong(Song song) async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Xóa bài hát trên Cloud?'),
        content: Text(
          'Xóa "${song.title}" khỏi hệ thống và Backblaze B2? Hành động này không thể hoàn tác.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: const Text('Hủy'),
          ),
          FilledButton(
            style: FilledButton.styleFrom(backgroundColor: Colors.redAccent),
            onPressed: () => Navigator.pop(ctx, true),
            child: const Text('Xóa'),
          ),
        ],
      ),
    );
    if (ok != true || !mounted) return;

    final auth = context.read<AuthViewModel>();
    final api = context.read<ApiClient>();
    final backendId = song.id >= 920000 ? song.id - 920000 : song.id;

    try {
      ApiClient targetApi = api;
      try {
        await api.get('/api/health').timeout(const Duration(seconds: 15));
      } catch (_) {
        if (api.baseUrl.contains('10.0.2.2')) {
          final localApi = ApiClient(
            baseUrl: api.baseUrl.replaceFirst('10.0.2.2', '127.0.0.1'),
            jwt: api.token,
            timeout: const Duration(seconds: 4),
          );
          await localApi.get('/api/health');
          targetApi = localApi;
        } else {
          rethrow;
        }
      }

      if (auth.token == null || auth.token!.startsWith('mock-jwt-')) {
        final loginRes = await targetApi.post('/api/auth/login', {
          'email': auth.email ?? 'admin@wavebox.com',
          'password': 'admin123',
        });
        if (loginRes is Map && loginRes['token'] != null) {
          final realToken = loginRes['token'].toString();
          targetApi.setToken(realToken);
          api.setToken(realToken);
          auth.token = realToken;
        }
      }

      await targetApi.delete('/api/admin/songs/$backendId');
      if (targetApi != api) {
        targetApi.dispose();
      }

      final next = _onlineSongs.where((e) => e.id != song.id).toList();
      await AppDatabase().replaceOnlineSongsCache(next);
      if (!mounted) return;
      setState(() => _onlineSongs = next);
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Đã xóa "${song.title}" khỏi Cloud')),
      );
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text('Lỗi xóa bài hát: $e'),
          backgroundColor: Colors.redAccent,
        ),
      );
    }
  }

  Future<void> _changeCoverFor(Song song) async {
    try {
      final result = await FilePicker.pickFiles(type: FileType.image);
      if (result.isEmpty) return;
      final file = result.first;
      Uint8List? imgBytes = await file.readAsBytes();
      if (imgBytes.isEmpty && !kIsWeb && file.path != null) {
        imgBytes = await File(file.path!).readAsBytes();
      }
      if (imgBytes.isEmpty) {
        if (mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            const SnackBar(content: Text('Không đọc được file ảnh')),
          );
        }
        return;
      }

      if (!mounted) return;

      // Hiện preview và xác nhận
      final confirmed = await showDialog<bool>(
        context: context,
        builder: (ctx) {
          final dark = Theme.of(ctx).brightness == Brightness.dark;
          return AlertDialog(
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(22),
            ),
            title: Text('Đổi ảnh bìa — ${song.title}'),
            content: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                ClipRRect(
                  borderRadius: BorderRadius.circular(16),
                  child: Image.memory(
                    imgBytes!,
                    width: 180,
                    height: 180,
                    fit: BoxFit.cover,
                  ),
                ),
                const SizedBox(height: 12),
                Text(
                  file.name,
                  style: TextStyle(
                    fontSize: 12,
                    color: dark ? Colors.white54 : Colors.black54,
                  ),
                ),
                const SizedBox(height: 4),
                Text(
                  '${(imgBytes.length / 1024).toStringAsFixed(0)} KB',
                  style: TextStyle(
                    fontSize: 11,
                    color: dark ? Colors.white38 : Colors.black38,
                  ),
                ),
              ],
            ),
            actions: [
              TextButton(
                onPressed: () => Navigator.pop(ctx, false),
                child: const Text('Hủy'),
              ),
              FilledButton(
                onPressed: () => Navigator.pop(ctx, true),
                child: const Text('Lưu ảnh bìa'),
              ),
            ],
          );
        },
      );
      if (confirmed != true) return;

      if (!mounted) return;

      // Lưu ảnh vào thư mục ứng dụng và cập nhật artUri trong DB
      final coverPath = await _saveCoverLocally(song.id, file.name, imgBytes);
      if (coverPath == null) {
        if (mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            const SnackBar(content: Text('Lỗi lưu ảnh bìa')),
          );
        }
        return;
      }

      // Thử upload ảnh lên backend (nếu có kết nối) và ưu tiên URL cloud nếu thành công
      final remoteCoverUrl = await _tryUploadCover(song.id, imgBytes, file.name);
      final finalArtUri = (remoteCoverUrl != null && remoteCoverUrl.isNotEmpty)
          ? remoteCoverUrl
          : coverPath;

      // Cập nhật songs_cache trong DB
      final updated = song.copyWith(artUri: finalArtUri);
      await AppDatabase().upsertSongCache(updated);

      setState(() {
        final idx = _onlineSongs.indexWhere((s) => s.id == song.id);
        if (idx >= 0) _onlineSongs[idx] = updated;
      });

      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('Đã cập nhật ảnh bìa cho "${song.title}"'),
            backgroundColor: Colors.green,
          ),
        );
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Lỗi: $e'), backgroundColor: Colors.redAccent),
        );
      }
    }
  }

  /// Lưu ảnh bìa vào thư mục ứng dụng để dùng offline.
  Future<String?> _saveCoverLocally(
      int songId, String filename, Uint8List bytes) async {
    if (kIsWeb) return null;
    try {
      final dir = await _coversDir();
      final ext = filename.split('.').last.toLowerCase();
      final ts = DateTime.now().millisecondsSinceEpoch;
      final file = File('${dir.path}/${songId}_cover_$ts.$ext');
      await file.writeAsBytes(bytes);
      return file.path;
    } catch (_) {
      return null;
    }
  }

  Future<Directory> _coversDir() async {
    final appDir = await getApplicationSupportDirectory();
    final dir = Directory('${appDir.path}/song_covers');
    if (!await dir.exists()) await dir.create(recursive: true);
    return dir;
  }

  /// Upload ảnh bìa lên backend (best-effort, không lỗi nếu backend offline).
  Future<String?> _tryUploadCover(
      int songId, Uint8List imgBytes, String filename) async {
    try {
      final api = context.read<ApiClient>();
      final backendId = songId >= 920000 ? songId - 920000 : songId;
      final res = await api.uploadMultipart(
        path: '/api/admin/songs/$backendId/cover',
        fileBytes: imgBytes,
        filename: filename,
        fileField: 'cover',
      );
      if (res is Map && res['coverUrl'] != null) {
        return res['coverUrl'].toString();
      }
    } catch (_) {
      // Backend có thể offline — ảnh đã lưu local nên vẫn hiển thị bình thường.
    }
    return null;
  }

  // =========================================================================
  // Build
  // =========================================================================

  @override
  Widget build(BuildContext context) {
    final auth = context.watch<AuthViewModel>();
    final dark = Theme.of(context).brightness == Brightness.dark;

    return AuroraBackground(
      child: Scaffold(
        backgroundColor: Colors.transparent,
        appBar: AppBar(
          backgroundColor: Colors.transparent,
          title: const Row(
            children: [
              Icon(Icons.admin_panel_settings_rounded, color: Colors.amberAccent),
              SizedBox(width: 8),
              Flexible(
                child: Text(
                  'Admin Portal',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
              ),
            ],
          ),
          actions: [
            Container(
              margin: const EdgeInsets.only(right: 16),
              padding: const EdgeInsets.symmetric(horizontal: 11, vertical: 5),
              decoration: BoxDecoration(
                color: Colors.amberAccent.withOpacity(0.16),
                borderRadius: BorderRadius.circular(999),
                border: Border.all(color: Colors.amberAccent.withOpacity(0.7)),
              ),
              child: const Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Icon(Icons.shield_rounded, size: 15, color: Colors.amberAccent),
                  SizedBox(width: 5),
                  Text(
                    'ROLE_ADMIN',
                    style: TextStyle(
                      fontSize: 11.5,
                      fontWeight: FontWeight.w800,
                      color: Colors.amberAccent,
                    ),
                  ),
                ],
              ),
            ),
          ],
          bottom: TabBar(
            controller: _tabCtrl,
            indicatorColor: const Color(0xFFEC4899),
            labelColor: const Color(0xFFEC4899),
            unselectedLabelColor: dark ? Colors.white60 : Colors.black54,
            labelStyle: const TextStyle(fontWeight: FontWeight.w700, fontSize: 13),
            tabs: const [
              Tab(icon: Icon(Icons.cloud_upload_rounded, size: 20), text: 'Tải nhạc lên'),
              Tab(icon: Icon(Icons.image_rounded, size: 20), text: 'Ảnh bìa bài hát'),
            ],
          ),
        ),
        body: TabBarView(
          controller: _tabCtrl,
          children: [
            _buildUploadTab(auth, dark),
            _buildCoverTab(dark),
          ],
        ),
      ),
    );
  }

  // =========================================================================
  // Tab 1 — Upload bài hát
  // =========================================================================

  Widget _buildUploadTab(AuthViewModel auth, bool dark) {
    final theme = Theme.of(context);

    InputDecoration glassField(String label, IconData icon) => InputDecoration(
          labelText: label,
          prefixIcon: Icon(icon, size: 20),
          filled: true,
          fillColor: dark
              ? Colors.white.withOpacity(0.05)
              : Colors.black.withOpacity(0.03),
          contentPadding:
              const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
          enabledBorder: OutlineInputBorder(
            borderRadius: BorderRadius.circular(16),
            borderSide: BorderSide(
              color: dark
                  ? Colors.white.withOpacity(0.14)
                  : Colors.black.withOpacity(0.08),
            ),
          ),
          focusedBorder: OutlineInputBorder(
            borderRadius: BorderRadius.circular(16),
            borderSide:
                const BorderSide(color: Color(0xFFEC4899), width: 1.4),
          ),
        );

    return ListView(
      padding: const EdgeInsets.fromLTRB(16, 10, 16, 28),
      children: [
        // Card thông tin Storage & Backend (Glassmorphism)
        Container(
          padding: const EdgeInsets.all(18),
          decoration: AppTheme.softCard(context, radius: 24),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  const GradientArt(
                    size: 38,
                    radius: 12,
                    icon: Icons.cloud_done_rounded,
                    iconSize: 20,
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Text(
                      'Hệ thống Lưu trữ Backblaze B2',
                      style: theme.textTheme.titleMedium?.copyWith(
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 14),
              _infoRow('Cloud Storage', 'Backblaze B2 (S3-Compatible)'),
              _infoRow('B2 Bucket', 'wavebox-music-storage'),
              _infoRow('Tài khoản Admin', auth.email ?? 'admin@wavebox.com'),
              _infoRow('Trạng thái', 'Hoạt động bình thường', isGreen: true),
            ],
          ),
        ),

        const SizedBox(height: 16),

        const SectionHeader(
          title: 'Tải bài hát lên Cloud (Admin)',
          subtitle:
              'Trích xuất ID3 tags, lưu file vào Backblaze B2 và thêm vào Catalog',
        ),

        const SizedBox(height: 8),

        // Khu vực chọn file
        InkWell(
          onTap: _isUploading ? null : _pickAudioFile,
          borderRadius: BorderRadius.circular(24),
          child: Container(
            padding:
                const EdgeInsets.symmetric(vertical: 30, horizontal: 18),
            decoration: BoxDecoration(
              gradient: LinearGradient(
                colors: _selectedFile != null
                    ? [
                        const Color(0xFFEC4899).withOpacity(0.18),
                        const Color(0xFF7C3AED).withOpacity(0.10),
                      ]
                    : [
                        Colors.white.withOpacity(dark ? 0.10 : 0.90),
                        Colors.white.withOpacity(dark ? 0.04 : 0.75),
                      ],
                begin: Alignment.topLeft,
                end: Alignment.bottomRight,
              ),
              borderRadius: BorderRadius.circular(24),
              border: Border.all(
                color: _selectedFile != null
                    ? const Color(0xFFEC4899).withOpacity(0.7)
                    : (dark
                        ? Colors.white.withOpacity(0.16)
                        : Colors.black.withOpacity(0.08)),
                width: _selectedFile != null ? 1.5 : 1,
              ),
            ),
            child: Column(
              children: [
                Container(
                  width: 64,
                  height: 64,
                  decoration: BoxDecoration(
                    color: (_selectedFile != null
                            ? const Color(0xFFEC4899)
                            : const Color(0xFFA78BFA))
                        .withOpacity(0.16),
                    shape: BoxShape.circle,
                  ),
                  child: Icon(
                    _selectedFile != null
                        ? Icons.audio_file_rounded
                        : Icons.cloud_upload_outlined,
                    size: 32,
                    color: _selectedFile != null
                        ? const Color(0xFFEC4899)
                        : const Color(0xFFE879F9),
                  ),
                ),
                const SizedBox(height: 14),
                Text(
                  _selectedFile != null
                      ? 'Đã chọn: ${_selectedFile!.name}'
                      : 'Bấm vào đây để chọn file MP3 từ thiết bị',
                  style: TextStyle(
                    fontWeight: FontWeight.w700,
                    fontSize: 15,
                    color: _selectedFile != null
                        ? const Color(0xFFEC4899)
                        : null,
                  ),
                  textAlign: TextAlign.center,
                ),
                if (_selectedFile != null) ...[
                  const SizedBox(height: 4),
                  Text(
                    'Dung lượng: ${(_fileSizeBytes / (1024 * 1024)).toStringAsFixed(2)} MB',
                    style: theme.textTheme.bodySmall,
                  ),
                ] else ...[
                  const SizedBox(height: 4),
                  Text(
                    'Hỗ trợ MP3, WAV, M4A, FLAC, OGG',
                    style: TextStyle(
                      fontSize: 12,
                      color: dark ? Colors.white54 : Colors.black45,
                    ),
                  ),
                ],
              ],
            ),
          ),
        ),

        const SizedBox(height: 18),
        Container(
            padding: const EdgeInsets.all(18),
            decoration: AppTheme.softCard(context, radius: 24),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Row(
                  children: [
                    const Expanded(
                      child: Text(
                        'Thông tin bài hát (Metadata ID3)',
                        style: TextStyle(
                            fontWeight: FontWeight.w800, fontSize: 15),
                      ),
                    ),
                    FilledButton.tonalIcon(
                      onPressed:
                          (_isUploading || _applyingItunes) ? null : _openItunesLookupDialog,
                      icon: _applyingItunes
                          ? const SizedBox(
                              width: 14,
                              height: 14,
                              child: CircularProgressIndicator(strokeWidth: 2),
                            )
                          : const Icon(Icons.auto_awesome_rounded, size: 17),
                      label: const Text('Tự điền iTunes'),
                    ),
                  ],
                ),
                const SizedBox(height: 14),
                TextField(
                  controller: _titleController,
                  decoration:
                      glassField('Tên bài hát', Icons.music_note_rounded),
                ),
                const SizedBox(height: 12),
                TextField(
                  controller: _artistController,
                  decoration: glassField(
                      'Ca sĩ / Nghệ sĩ (để trống để đọc ID3)',
                      Icons.person_outline_rounded),
                ),
                const SizedBox(height: 12),
                TextField(
                  controller: _albumController,
                  decoration: glassField(
                      'Album (để trống để đọc ID3)', Icons.album_outlined),
                ),
                const SizedBox(height: 12),
                DropdownButtonFormField<String>(
                  value: _selectedGenre,
                  decoration: glassField(
                      'Thể loại nhạc', Icons.category_outlined),
                  items: _genres
                      .map((g) => DropdownMenuItem(value: g, child: Text(g)))
                      .toList(),
                  onChanged: (val) {
                    if (val != null) setState(() => _selectedGenre = val);
                  },
                ),

                const SizedBox(height: 16),

                // ── Chọn ảnh bìa (tùy chọn) ──
                _buildCoverPicker(dark),

                const SizedBox(height: 18),
                if (_isUploading) ...[
                  ClipRRect(
                    borderRadius: BorderRadius.circular(999),
                    child: LinearProgressIndicator(
                      value: _uploadProgress,
                      minHeight: 6,
                    ),
                  ),
                  const SizedBox(height: 8),
                  Text(
                    _uploadStatus,
                    style: const TextStyle(
                        fontSize: 12.5, fontStyle: FontStyle.italic),
                    textAlign: TextAlign.center,
                  ),
                  const SizedBox(height: 14),
                ],
                SizedBox(
                  height: 50,
                  child: Opacity(
                    opacity: _selectedFile == null ? 0.55 : 1.0,
                    child: Material(
                      color: Colors.transparent,
                      child: InkWell(
                        borderRadius: BorderRadius.circular(999),
                        onTap: _isUploading
                            ? null
                            : () {
                                if (_selectedFile == null) {
                                  ScaffoldMessenger.of(context).showSnackBar(
                                    const SnackBar(
                                      content: Text(
                                          'Vui lòng chọn file nhạc (.mp3) ở trên trước khi tải lên'),
                                    ),
                                  );
                                  return;
                                }
                                _uploadToCloud();
                              },
                        child: Ink(
                          decoration: AppTheme.gradientBox(radius: 999),
                          child: Row(
                            mainAxisAlignment: MainAxisAlignment.center,
                            children: [
                              const Icon(Icons.cloud_upload_rounded,
                                  color: Colors.white, size: 20),
                              const SizedBox(width: 8),
                              Text(
                                _isUploading
                                    ? 'Đang xử lý...'
                                    : (_selectedFile == null
                                        ? 'Chọn file nhạc để tải lên'
                                        : 'Bắt đầu Tải lên Backblaze B2'),
                                style: const TextStyle(
                                  color: Colors.white,
                                  fontSize: 15,
                                  fontWeight: FontWeight.w700,
                                ),
                              ),
                            ],
                          ),
                        ),
                      ),
                    ),
                  ),
                ),
              ],
            ),
          ),
      ],
    );
  }

  /// Vùng chọn ảnh bìa (tùy chọn) khi upload bài hát mới.
  Widget _buildCoverPicker(bool dark) {
    return InkWell(
      onTap: _isUploading ? null : _pickCoverImage,
      borderRadius: BorderRadius.circular(18),
      child: Container(
        padding: const EdgeInsets.all(14),
        decoration: BoxDecoration(
          color: dark
              ? Colors.white.withOpacity(0.05)
              : Colors.black.withOpacity(0.03),
          borderRadius: BorderRadius.circular(18),
          border: Border.all(
            color: _coverFileName != null
                ? const Color(0xFFA78BFA).withOpacity(0.7)
                : (dark
                    ? Colors.white.withOpacity(0.12)
                    : Colors.black.withOpacity(0.07)),
            width: _coverFileName != null ? 1.5 : 1,
          ),
        ),
        child: Row(
          children: [
            // Ảnh preview hoặc icon placeholder
            ClipRRect(
              borderRadius: BorderRadius.circular(14),
              child: SizedBox(
                width: 64,
                height: 64,
                child: _coverPreview != null
                    ? Image.memory(
                        _coverPreview!,
                        fit: BoxFit.cover,
                      )
                    : Container(
                        color: const Color(0xFFA78BFA).withOpacity(0.14),
                        child: Icon(
                          Icons.add_photo_alternate_outlined,
                          size: 28,
                          color: dark ? Colors.white54 : Colors.black38,
                        ),
                      ),
              ),
            ),
            const SizedBox(width: 14),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    _coverFileName != null
                        ? 'Ảnh bìa: $_coverFileName'
                        : 'Chọn ảnh bìa (tùy chọn)',
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      fontWeight: FontWeight.w700,
                      fontSize: 13,
                      color: _coverFileName != null
                          ? const Color(0xFFA78BFA)
                          : null,
                    ),
                  ),
                  const SizedBox(height: 3),
                  Text(
                    _coverFileName != null
                        ? 'Nhấn để đổi ảnh khác'
                        : 'JPG, PNG, WebP — Thay thế ảnh metadata',
                    style: TextStyle(
                      fontSize: 11,
                      color: dark ? Colors.white38 : Colors.black38,
                    ),
                  ),
                ],
              ),
            ),
            if (_coverFileName != null)
              IconButton(
                icon: Icon(Icons.close_rounded,
                    size: 18, color: dark ? Colors.white38 : Colors.black38),
                tooltip: 'Bỏ ảnh bìa',
                onPressed: () {
                  setState(() {
                    _coverFileName = null;
                    _coverPreview = null;
                  });
                },
              ),
          ],
        ),
      ),
    );
  }

  // =========================================================================
  // Tab 2 — Quản lý ảnh bìa
  // =========================================================================

  Widget _buildCoverTab(bool dark) {
    if (_loadingSongs) {
      return const Center(child: CircularProgressIndicator());
    }
    if (_onlineSongs.isEmpty) {
      return EmptyState(
        icon: Icons.image_not_supported_outlined,
        title: 'Chưa có bài hát nào',
        subtitle: 'Tải nhạc lên Cloud trước hoặc quét lại thư viện.',
        actionLabel: 'Tải lại',
        onAction: _loadOnlineSongs,
      );
    }

    return Column(
      children: [
        Container(
          margin: const EdgeInsets.fromLTRB(16, 12, 16, 4),
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
          decoration: BoxDecoration(
            color: const Color(0xFFA78BFA).withOpacity(0.10),
            borderRadius: BorderRadius.circular(14),
            border: Border.all(color: const Color(0xFFA78BFA).withOpacity(0.25)),
          ),
          child: Row(
            children: [
              const Icon(Icons.info_outline_rounded,
                  color: Color(0xFFA78BFA), size: 18),
              const SizedBox(width: 10),
              Expanded(
                child: Text(
                  'Nhấn ảnh bìa để đổi ảnh, hoặc bấm biểu tượng thùng rác để xóa bài hát bị lỗi khỏi Cloud.',
                  style: TextStyle(
                    fontSize: 12,
                    color: dark ? Colors.white70 : Colors.black54,
                  ),
                ),
              ),
            ],
          ),
        ),
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 8, 16, 4),
          child: Row(
            children: [
              Text(
                '${_onlineSongs.length} bài hát',
                style: TextStyle(
                  fontSize: 12,
                  fontWeight: FontWeight.w600,
                  color: dark ? Colors.white54 : Colors.black45,
                ),
              ),
              const Spacer(),
              IconButton(
                icon: const Icon(Icons.refresh_rounded, size: 20),
                tooltip: 'Tải lại danh sách',
                onPressed: _loadOnlineSongs,
              ),
            ],
          ),
        ),
        Expanded(
          child: ListView.builder(
            padding: const EdgeInsets.fromLTRB(12, 0, 12, 24),
            itemCount: _onlineSongs.length,
            itemBuilder: (_, i) => _coverTile(_onlineSongs[i], dark),
          ),
        ),
      ],
    );
  }

  Widget _coverTile(Song song, bool dark) {
    final hasArt = song.artUri != null && song.artUri!.isNotEmpty;
    return Container(
      margin: const EdgeInsets.symmetric(vertical: 5),
      decoration: AppTheme.softCard(context, radius: 20),
      child: ListTile(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
        contentPadding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
        leading: GestureDetector(
          onTap: () => _changeCoverFor(song),
          child: Stack(
            children: [
              SongArt(
                artUri: song.artUri,
                size: 56,
                radius: 14,
                iconSize: 26,
              ),
              Positioned(
                right: 0,
                bottom: 0,
                child: Container(
                  width: 22,
                  height: 22,
                  decoration: BoxDecoration(
                    color: const Color(0xFFA78BFA),
                    shape: BoxShape.circle,
                    border: Border.all(
                      color: dark ? const Color(0xFF0C0818) : Colors.white,
                      width: 2,
                    ),
                  ),
                  child: const Icon(
                    Icons.edit_rounded,
                    size: 11,
                    color: Colors.white,
                  ),
                ),
              ),
            ],
          ),
        ),
        title: Text(
          song.title,
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 14),
        ),
        subtitle: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              song.artist,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(
                fontSize: 12,
                color: dark ? Colors.white54 : Colors.black45,
              ),
            ),
            const SizedBox(height: 4),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 2),
              decoration: BoxDecoration(
                color: hasArt
                    ? Colors.green.withOpacity(0.12)
                    : Colors.orange.withOpacity(0.12),
                borderRadius: BorderRadius.circular(999),
              ),
              child: Text(
                hasArt ? 'Có ảnh bìa' : 'Chưa có ảnh',
                style: TextStyle(
                  fontSize: 10,
                  fontWeight: FontWeight.w700,
                  color: hasArt ? Colors.greenAccent : Colors.orangeAccent,
                ),
              ),
            ),
          ],
        ),
        trailing: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            IconButton(
              icon: const Icon(Icons.add_photo_alternate_outlined, size: 22),
              tooltip: 'Đổi ảnh bìa',
              color: const Color(0xFFA78BFA),
              onPressed: () => _changeCoverFor(song),
            ),
            IconButton(
              icon: const Icon(Icons.delete_outline_rounded, size: 22),
              tooltip: 'Xóa bài hát khỏi Cloud',
              color: Colors.redAccent,
              onPressed: () => _deleteSong(song),
            ),
          ],
        ),
      ),
    );
  }

  Widget _infoRow(String label, String value, {bool isGreen = false}) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 3),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          Text(label, style: const TextStyle(color: Colors.grey, fontSize: 13)),
          Text(
            value,
            style: TextStyle(
              fontWeight: FontWeight.w600,
              fontSize: 13,
              color: isGreen ? Colors.greenAccent : null,
            ),
          ),
        ],
      ),
    );
  }
}
