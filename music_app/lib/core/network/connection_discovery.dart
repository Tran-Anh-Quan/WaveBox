import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:http/http.dart' as http;

import 'connection_target.dart';

/// Dò các đích kết nối có thể dùng từ điện thoại tới máy host.
///
/// Vì điện thoại không biết IP của máy host, có ba cách tìm ra:
///
/// 1. **Quét mạng nội bộ** — [scanLocalSubnet] quét các địa chỉ trong
///    /24 của Wi-Fi đang kết nối, tìm host trả về `/api/health`. Đây là
///    cách dùng được khi điện thoại và máy host cùng một mạng Wi-Fi.
/// 2. **Hỏi chính máy host** — [fetchHostInterfaces] gọi
///    `GET /api/network/interfaces` (endpoint công khai) để lấy danh sách IP
///    thật của host, gồm cả IP Tailscale. Cần có ít nhất một đường đi tới
///    host trước đó (qua USB, qua IP nhập tay, hoặc sau khi quét mạng thành
///    công).
/// 3. **Địa chỉ cố định** — 127.0.0.1 (adb reverse), 10.0.2.2 (emulator).
class ConnectionDiscovery {
  /// Địa chỉ luôn sẵn sàng thử: cáp USB (`adb reverse`) và emulator.
  static const String usbLoopback = 'http://127.0.0.1:8080';
  static const String emulatorHost = 'http://10.0.2.2:8080';
  static const String cloudHost = 'https://wavebox-backend-5riw.onrender.com';

  /// Cổng backend Spring Boot trên máy host.
  static const int hostPort = 8080;

  static const Duration _probeTimeout = Duration(seconds: 3);

  /// Timeout ngắn khi quét mạng nội bộ (phải nhanh vì quét nhiều host).
  static const Duration _scanTimeout = Duration(milliseconds: 700);

  /// Số host quét song song trong một lượt quét mạng.
  static const int _scanConcurrency = 32;

  final http.Client _client;

  ConnectionDiscovery({http.Client? client}) : _client = client ?? http.Client();

  /// Đóng client sau khi dò xong.
  void dispose() => _client.close();

  /// Kiểm tra một URL có phản hồi `/api/health` hay không.
  Future<bool> probe(String url) async {
    try {
      final res = await _client.get(Uri.parse('$url/api/health')).timeout(_probeTimeout);
      return res.statusCode == 200;
    } catch (_) {
      return false;
    }
  }

  /// Trả về các địa chỉ IPv4 của chính thiết bị đang chạy app.
  ///
  /// Dùng để suy ra subnet mà máy host nhiều khả năng cùng nằm trong đó.
  static Future<List<String>> localIPv4Addresses() async {
    try {
      final interfaces = await NetworkInterface.list(
        includeLoopback: false,
        includeLinkLocal: false,
        type: InternetAddressType.IPv4,
      );
      final addresses = <String>[];
      for (final ni in interfaces) {
        for (final addr in ni.addresses) {
          if (addr.type == InternetAddressType.IPv4 && !addr.isLoopback) {
            addresses.add(addr.address);
          }
        }
      }
      return addresses;
    } catch (_) {
      return const [];
    }
  }

  /// Quét mạng nội bộ để tìm máy host đang chạy WaveBox backend.
  ///
  /// Duyệt các /24 mà thiết bị đang nằm trong đó, gọi `/api/health` trên cổng
  /// [hostPort]. Trả về danh sách URL tìm thấy (thường chỉ có một máy host).
  Future<List<String>> scanLocalSubnet({int port = hostPort}) async {
    final localAddresses = await localIPv4Addresses();
    final prefixes = <String>{};
    for (final address in localAddresses) {
      final parts = address.split('.');
      if (parts.length != 4) continue;
      // Bỏ qua dải Tailscale (100.64/10) — quét /24 trong đó vô nghĩa và
      // tốn thời gian; chế độ Tailscale dùng IP do host công bố.
      if (parts[0] == '100') continue;
      prefixes.add('${parts[0]}.${parts[1]}.${parts[2]}');
    }
    if (prefixes.isEmpty) return const [];

    // Dựng danh sách ứng viên rồi quét song song — quét tuần tự 254 địa chỉ
    // với timeout 700ms sẽ mất tới vài phút.
    final candidates = <String>[];
    for (final prefix in prefixes) {
      for (var host = 1; host <= 254; host++) {
        candidates.add('http://$prefix.$host:$port');
      }
    }
    return scanHosts(candidates);
  }

  /// Quét nhiều URL cùng lúc với giới hạn số kết nối song song.
  Future<List<String>> scanHosts(List<String> urls) async {
    final found = <String>[];
    var index = 0;
    Future<void> worker() async {
      while (true) {
        final i = index++;
        if (i >= urls.length) return;
        final url = urls[i];
        if (await _scanHost(url)) {
          found.add(url);
        }
      }
    }

    final workers = List.generate(
      _scanConcurrency,
      (_) => worker(),
    );
    await Future.wait(workers);
    return found;
  }

  /// Kiểm tra nhanh một host có phản hồi `/api/health` không.
  Future<bool> _scanHost(String url) async {
    try {
      final res = await _client
          .get(Uri.parse('$url/api/health'))
          .timeout(_scanTimeout);
      return res.statusCode == 200;
    } catch (_) {
      return false;
    }
  }

  /// Hỏi máy host về danh sách IP của nó.
  ///
  /// Trả về danh sách target đã gom theo loại (tailscale / lan), hoặc rỗng nếu
  /// URL không trả lời được.
  Future<List<ConnectionTarget>> fetchHostInterfaces(String url) async {
    try {
      final res = await _client
          .get(Uri.parse('$url/api/network/interfaces'))
          .timeout(_probeTimeout);
      if (res.statusCode != 200) {
        return const [];
      }
      final decoded = jsonDecode(utf8.decode(res.bodyBytes));
      if (decoded is! List) {
        return const [];
      }
      final targets = <ConnectionTarget>[];
      for (final item in decoded) {
        if (item is! Map) continue;
        final address = item['address']?.toString() ?? '';
        final type = item['type']?.toString() ?? 'other';
        if (address.isEmpty) continue;
        final kind = type == 'tailscale'
            ? ConnectionKind.tailscale
            : (type == 'lan' ? ConnectionKind.lan : ConnectionKind.manual);
        targets.add(ConnectionTarget(
          label: kind == ConnectionKind.tailscale ? 'Tailscale' : 'Wi-Fi',
          detail: address,
          url: 'http://$address:$hostPort',
          kind: kind,
        ));
      }
      return targets;
    } catch (_) {
      return const [];
    }
  }

  /// Dò toàn bộ đích kết nối.
  ///
  /// [currentBaseUrl] là địa chỉ đang dùng (có thể rỗng). Quy trình:
  /// 1. Quét mạng nội bộ để tìm máy host cùng Wi-Fi.
  /// 2. Thử các địa chỉ cố định (USB, emulator) và địa chỉ hiện tại.
  /// 3. Với mỗi địa chỉ phản hồi được, hỏi host về IP thật của nó — nhờ vậy
  ///    mới biết được IP Tailscale của host.
  ///
  /// Trả về danh sách target, mỗi target kèm trạng thái probe.
  Future<List<({ConnectionTarget target, ProbeStatus status})>> discover({
    String? currentBaseUrl,
    bool scanSubnet = true,
  }) async {
    final results = <({ConnectionTarget target, ProbeStatus status})>[];

    // Cloud luôn là một lựa chọn hợp lệ.
    final cloud = await probe(cloudHost);
    results.add((
      target: const ConnectionTarget(
        label: 'Cloud Render',
        detail: 'wavebox-backend-5riw.onrender.com',
        url: cloudHost,
        kind: ConnectionKind.cloud,
      ),
      status: cloud ? ProbeStatus.online : ProbeStatus.offline,
    ));

    // 1. Quét mạng nội bộ (chỉ khi điện thoại có IP Wi-Fi riêng).
    final scanned = <String>[];
    if (scanSubnet) {
      scanned.addAll(await scanLocalSubnet());
    }

    // 2. Các địa chỉ cố định + địa chỉ đang dùng.
    final seeds = <String>{
      if (currentBaseUrl != null && currentBaseUrl.isNotEmpty) currentBaseUrl,
      ...scanned,
      usbLoopback,
      emulatorHost,
    };

    final reachable = <String>[];
    for (final seed in seeds) {
      if (await probe(seed)) {
        reachable.add(seed);
      }
    }

    // 3. Hỏi host về IP thật (biết cả IP Tailscale của host).
    final discovered = <String, ConnectionTarget>{};
    for (final seed in reachable) {
      for (final target in await fetchHostInterfaces(seed)) {
        discovered.putIfAbsent(target.url, () => target);
      }
      if (!discovered.containsKey(seed)) {
        final address = _hostOf(seed);
        if (address != null) {
          discovered[seed] = ConnectionTarget(
            label: _labelFor(seed),
            detail: address,
            url: seed,
            kind: _kindFor(seed),
          );
        }
      }
    }

    for (final target in discovered.values) {
      results.add((target: target, status: ProbeStatus.online));
    }

    // 127.0.0.1 / 10.0.2.2 luôn hiển thị để người dùng có thể thử tay khi
    // trạng thái probe bị lỗi mạng tạm thời.
    for (final fixed in const [
      ConnectionTarget(
        label: 'USB (adb reverse)',
        detail: '127.0.0.1:8080',
        url: usbLoopback,
        kind: ConnectionKind.usb,
      ),
      ConnectionTarget(
        label: 'Emulator',
        detail: '10.0.2.2:8080',
        url: emulatorHost,
        kind: ConnectionKind.emulator,
      ),
    ]) {
      if (results.any((r) => r.target.url == fixed.url)) continue;
      results.add((target: fixed, status: ProbeStatus.unknown));
    }

    return results;
  }

  static String? _hostOf(String url) {
    final uri = Uri.tryParse(url);
    if (uri == null || uri.host.isEmpty) return null;
    return uri.hasPort ? '${uri.host}:${uri.port}' : uri.host;
  }

  static String _labelFor(String url) {
    final host = Uri.tryParse(url)?.host ?? '';
    if (host.startsWith('100.')) return 'Tailscale';
    if (host == '10.0.2.2') return 'Emulator';
    if (host == '127.0.0.1' || host == 'localhost') return 'USB';
    return 'Wi-Fi';
  }

  static ConnectionKind _kindFor(String url) {
    final host = Uri.tryParse(url)?.host ?? '';
    if (host.startsWith('100.')) return ConnectionKind.tailscale;
    if (host == '10.0.2.2') return ConnectionKind.emulator;
    if (host == '127.0.0.1' || host == 'localhost') return ConnectionKind.usb;
    return ConnectionKind.lan;
  }
}
