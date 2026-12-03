import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../core/network/api_client.dart';
import '../core/network/connection_discovery.dart';
import '../core/network/connection_target.dart';
import '../core/theme/app_theme.dart';

/// Màn hình chọn chế độ kết nối tới máy host.
///
/// Ba chế độ chính:
/// - **LAN Tailscale**: dùng IP 100.x của Tailscale — hoạt động ở mọi nơi.
/// - **LAN cùng Wi-Fi**: dùng IP Wi-Fi nội bộ (192.168.x.x / 10.x.x.x).
/// - **Qua cáp USB**: dùng `adb reverse tcp:8080 tcp:8080` rồi trỏ 127.0.0.1.
///
/// Màn hình này chỉ *chọn* địa chỉ; việc áp dụng (đổi base URL, kiểm tra
/// phiên đăng nhập còn hợp lệ hay không) do [HomeScreen] xử lý sau khi
/// nhận lại URL đã chọn.
class ConnectionSettingsScreen extends StatefulWidget {
  const ConnectionSettingsScreen({super.key});

  @override
  State<ConnectionSettingsScreen> createState() => _ConnectionSettingsScreenState();
}

class _ConnectionSettingsScreenState extends State<ConnectionSettingsScreen> {
  final _discovery = ConnectionDiscovery();
  final _manualCtrl = TextEditingController();

  /// Đích đang được chọn (URL đầy đủ).
  String? _selected;

  /// Loại chế độ tương ứng với [_selected].
  ConnectionKind? _selectedKind;

  /// Kết quả dò địa chỉ: url -> trạng thái probe.
  final Map<String, ProbeStatus> _status = {};

  bool _scanning = false;
  String? _scanMessage;
  bool _testing = false;
  String? _testMessage;
  bool? _testOk;

  @override
  void initState() {
    super.initState();
    _selected = context.read<ApiClient>().baseUrl;
    _selectedKind = _selected == null ? null : _kindOf(_selected!);
    _manualCtrl.text = _selected ?? '';
    WidgetsBinding.instance.addPostFrameCallback((_) => _scan());
  }

  @override
  void dispose() {
    _manualCtrl.dispose();
    _discovery.dispose();
    super.dispose();
  }

  /// Dò các địa chỉ có thể kết nối tới.
  ///
  /// Quét cả mạng nội bộ (Wi-Fi hiện tại) nên mất vài giây — màn hình hiển thị
  /// tiến trình trong lúc chờ.
  Future<void> _scan() async {
    setState(() {
      _scanning = true;
      _scanMessage = 'Đang quét mạng nội bộ và dò máy host...';
    });
    final results = await _discovery.discover(
      currentBaseUrl: context.read<ApiClient>().baseUrl,
    );
    if (!mounted) return;
    setState(() {
      _status
        ..clear()
        ..addEntries(results.map((r) => MapEntry(r.target.url, r.status)));
      _scanning = false;
      final online = results.where((r) => r.status == ProbeStatus.online).length;
      _scanMessage = online == 0
          ? 'Không tìm thấy máy host nào trong mạng.'
          : 'Tìm thấy $online địa chỉ phản hồi.';
    });
  }

  /// Kiểm tra một địa chỉ cụ thể có phản hồi hay không.
  Future<void> _test(String url) async {
    final normalized = _normalize(url);
    if (normalized == null) return;
    setState(() {
      _testing = true;
      _testOk = null;
      _testMessage = 'Đang kiểm tra $normalized...';
      _status[normalized] = ProbeStatus.checking;
    });
    final ok = await _discovery.probe(normalized);
    if (!mounted) return;
    setState(() {
      _testing = false;
      _testOk = ok;
      _status[normalized] = ok ? ProbeStatus.online : ProbeStatus.offline;
      _testMessage = ok
          ? 'Kết nối thành công tới $normalized'
          : 'Không kết nối được $normalized';
    });
  }

  /// Chuẩn hóa URL nhập tay: thêm http://, thêm :8080 nếu thiếu port.
  String? _normalize(String raw) {
    var u = raw.trim();
    if (u.isEmpty) return null;
    if (!u.startsWith('http://') && !u.startsWith('https://')) {
      u = 'http://$u';
    }
    final uri = Uri.tryParse(u);
    if (uri == null || uri.host.isEmpty) return null;
    if (!uri.hasPort) {
      u = '$u:8080';
    }
    return u.endsWith('/') ? u.substring(0, u.length - 1) : u;
  }

  /// Gom các đích theo nhóm để hiển thị section.
  Map<ConnectionKind, List<ConnectionTarget>> _grouped() {
    final groups = <ConnectionKind, List<ConnectionTarget>>{};
    void add(ConnectionTarget t) {
      groups.putIfAbsent(t.kind, () => <ConnectionTarget>[]).add(t);
    }

    // Địa chỉ đang dùng luôn nằm trong danh sách.
    final current = context.read<ApiClient>().baseUrl;
    if (current.isNotEmpty) {
      add(ConnectionTarget(
        label: 'Đang dùng',
        detail: Uri.tryParse(current)?.host ?? current,
        url: current,
        kind: _kindOf(current),
      ));
    }

    // Địa chỉ tìm được từ máy host.
    for (final url in _status.keys) {
      if (url == current) continue;
      add(ConnectionTarget(
        label: _labelOf(url),
        detail: Uri.tryParse(url)?.host ?? url,
        url: url,
        kind: _kindOf(url),
      ));
    }

    // Các địa chỉ cố định luôn có mặt.
    const fixed = [
      ConnectionTarget(
        label: 'USB (adb reverse)',
        detail: '127.0.0.1:8080',
        url: ConnectionDiscovery.usbLoopback,
        kind: ConnectionKind.usb,
      ),
      ConnectionTarget(
        label: 'Emulator',
        detail: '10.0.2.2:8080',
        url: ConnectionDiscovery.emulatorHost,
        kind: ConnectionKind.emulator,
      ),
      ConnectionTarget(
        label: 'Cloud Render',
        detail: 'wavebox-backend-5riw.onrender.com',
        url: ConnectionDiscovery.cloudHost,
        kind: ConnectionKind.cloud,
      ),
    ];
    for (final t in fixed) {
      final exists = groups.values.any((list) => list.any((e) => e.url == t.url));
      if (!exists) add(t);
    }

    return groups;
  }

  static ConnectionKind _kindOf(String url) => connectionKindOfUrl(url);

  static String _labelOf(String url) {
    switch (_kindOf(url)) {
      case ConnectionKind.tailscale:
        return 'Tailscale';
      case ConnectionKind.usb:
        return 'USB';
      case ConnectionKind.emulator:
        return 'Emulator';
      case ConnectionKind.cloud:
        return 'Cloud';
      case ConnectionKind.lan:
        return 'Wi-Fi';
      case ConnectionKind.manual:
        return 'Server';
    }
  }

  @override
  Widget build(BuildContext context) {
    final dark = Theme.of(context).brightness == Brightness.dark;
    final groups = _grouped();
    final order = [
      ConnectionKind.tailscale,
      ConnectionKind.lan,
      ConnectionKind.usb,
      ConnectionKind.emulator,
      ConnectionKind.cloud,
    ];

    return Scaffold(
      appBar: AppBar(
        title: const Text('Kết nối máy host'),
        actions: [
          IconButton(
            tooltip: 'Dò lại',
            onPressed: _scanning ? null : _scan,
            icon: const Icon(Icons.refresh_rounded),
          ),
        ],
      ),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(16, 8, 16, 32),
        children: [
          _explanation(),
          const SizedBox(height: 16),
          if (_scanning)
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 8),
              child: Row(
                children: [
                  const SizedBox(
                    width: 16,
                    height: 16,
                    child: CircularProgressIndicator(strokeWidth: 2),
                  ),
                  const SizedBox(width: 10),
                  Text(_scanMessage ?? 'Đang dò...',
                      style: const TextStyle(fontSize: 12)),
                ],
              ),
            )
          else if (_scanMessage != null)
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 4),
              child: Text(_scanMessage!,
                  style: TextStyle(
                      fontSize: 12,
                      color: dark ? Colors.white54 : Colors.black54)),
            ),
          const SizedBox(height: 8),
          for (final kind in order)
            if (groups[kind] != null) ...[
              _sectionTitle(ConnectionTarget.groupTitle(kind)),
              for (final target in groups[kind]!)
                _targetTile(target),
            ],
          const SizedBox(height: 8),
          _sectionTitle('Nhập địa chỉ thủ công'),
          _manualCard(),
        ],
      ),
      bottomNavigationBar: SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(16, 8, 16, 12),
          child: FilledButton.icon(
            style: FilledButton.styleFrom(
              minimumSize: const Size.fromHeight(48),
              backgroundColor: AppTheme.seed,
            ),
            onPressed: _selectedKind == null
                ? null
                : () => Navigator.pop(
                    context, (_selected!, _selectedKind!)),
            icon: const Icon(Icons.check_rounded),
            label: const Text('Dùng chế độ này'),
          ),
        ),
      ),
    );
  }

  Widget _explanation() {
    final dark = Theme.of(context).brightness == Brightness.dark;
    return Container(
      padding: const EdgeInsets.all(14),
      decoration: AppTheme.softCard(context),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Icon(Icons.info_outline_rounded,
              size: 18, color: Color(0xFF38BDF8)),
          const SizedBox(width: 10),
          Expanded(
            child: Text(
              'LAN Tailscale và LAN cùng Wi-Fi dùng chung một máy host nhưng qua '
              'hai đường mạng khác nhau. Qua cáp USB cần chạy lệnh '
              '"adb reverse tcp:8080 tcp:8080" trên máy tính trước.',
              style: TextStyle(
                fontSize: 12,
                height: 1.45,
                color: dark ? Colors.white60 : Colors.black54,
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _sectionTitle(String title) {
    final dark = Theme.of(context).brightness == Brightness.dark;
    return Padding(
      padding: const EdgeInsets.fromLTRB(4, 16, 4, 6),
      child: Text(
        title.toUpperCase(),
        style: TextStyle(
          fontSize: 11,
          fontWeight: FontWeight.w800,
          letterSpacing: 0.6,
          color: dark ? Colors.white.withOpacity(0.45) : Colors.black45,
        ),
      ),
    );
  }

  Widget _targetTile(ConnectionTarget target) {
    final dark = Theme.of(context).brightness == Brightness.dark;
    final selected = _selected == target.url;
    final status = _status[target.url] ?? ProbeStatus.unknown;

    Color statusColor;
    IconData statusIcon;
    String statusText;
    switch (status) {
      case ProbeStatus.online:
        statusColor = Colors.greenAccent;
        statusIcon = Icons.check_circle_rounded;
        statusText = 'Sẵn sàng';
        break;
      case ProbeStatus.offline:
        statusColor = Colors.redAccent;
        statusIcon = Icons.error_rounded;
        statusText = 'Không phản hồi';
        break;
      case ProbeStatus.checking:
        statusColor = Colors.amberAccent;
        statusIcon = Icons.sync_rounded;
        statusText = 'Đang kiểm tra';
        break;
      case ProbeStatus.unknown:
        statusColor = Colors.white38;
        statusIcon = Icons.circle_outlined;
        statusText = 'Chưa kiểm tra';
        break;
    }

    return Container(
      margin: const EdgeInsets.only(bottom: 8),
      decoration: AppTheme.softCard(context),
      child: Material(
        color: Colors.transparent,
        child: InkWell(
          borderRadius: BorderRadius.circular(AppTheme.rLg),
          onTap: () => setState(() {
                _selected = target.url;
                _selectedKind = target.kind;
              }),
          child: Padding(
            padding: const EdgeInsets.fromLTRB(14, 12, 10, 12),
            child: Row(
              children: [
                Container(
                  width: 40,
                  height: 40,
                  decoration: BoxDecoration(
                    color: const Color(0xFF7C3AED).withOpacity(0.14),
                    borderRadius: BorderRadius.circular(12),
                  ),
                  child: Icon(target.icon,
                      size: 20, color: const Color(0xFFA78BFA)),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        children: [
                          Flexible(
                            child: Text(
                              target.label,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: const TextStyle(
                                  fontWeight: FontWeight.w700, fontSize: 14),
                            ),
                          ),
                          const SizedBox(width: 8),
                          Icon(statusIcon, size: 14, color: statusColor),
                          const SizedBox(width: 4),
                          Text(statusText,
                              style: TextStyle(
                                  fontSize: 11, color: statusColor)),
                        ],
                      ),
                      const SizedBox(height: 2),
                      Text(
                        target.detail,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          fontSize: 12,
                          color: dark
                              ? Colors.white.withOpacity(0.55)
                              : Colors.black54,
                        ),
                      ),
                    ],
                  ),
                ),
                IconButton(
                  tooltip: 'Thử kết nối',
                  onPressed: _testing ? null : () => _test(target.url),
                  icon: const Icon(Icons.wifi_tethering_rounded, size: 19),
                  color: const Color(0xFF38BDF8),
                ),
                _SelectionDot(
                  selected: selected,
                  onTap: () => setState(() {
                    _selected = target.url;
                    _selectedKind = target.kind;
                  }),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _manualCard() {
    return Container(
      decoration: AppTheme.softCard(context),
      padding: const EdgeInsets.fromLTRB(14, 14, 14, 14),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          TextField(
            controller: _manualCtrl,
            keyboardType: TextInputType.url,
            decoration: const InputDecoration(
              labelText: 'Địa chỉ Server',
              hintText: 'http://192.168.1.20:8080',
            ),
            onChanged: (_) => setState(() {}),
          ),
          const SizedBox(height: 10),
          Row(
            children: [
              Expanded(
                child: OutlinedButton.icon(
                  onPressed: _testing
                      ? null
                      : () {
                          final normalized = _normalize(_manualCtrl.text);
                          if (normalized == null) {
                            setState(() {
                              _testOk = false;
                              _testMessage = 'Địa chỉ không hợp lệ';
                            });
                            return;
                          }
                          _manualCtrl.text = normalized;
                          _test(normalized);
                        },
                  icon: const Icon(Icons.network_check_rounded, size: 18),
                  label: const Text('Thử kết nối'),
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: FilledButton(
                  onPressed: () {
                    final normalized = _normalize(_manualCtrl.text);
                    if (normalized == null) return;
                    setState(() {
                      _manualCtrl.text = normalized;
                      _selected = normalized;
                      _selectedKind = ConnectionKind.manual;
                    });
                  },
                  child: const Text('Chọn'),
                ),
              ),
            ],
          ),
          if (_testMessage != null) ...[
            const SizedBox(height: 10),
            Text(
              _testMessage!,
              style: TextStyle(
                fontSize: 12,
                fontWeight: FontWeight.w600,
                color: _testOk == true ? Colors.greenAccent : Colors.redAccent,
              ),
            ),
          ],
        ],
      ),
    );
  }
}

/// Chấm tròn chọn (radio) tự vẽ.
///
/// Flutter 3.50 đã bỏ `Radio.groupValue`/`Radio.onChanged` (deprecated từ
/// 3.32) nên dùng `RadioGroup` — màn hình này cần một nút chọn độc lập cho
/// từng dòng địa chỉ, không phải một nhóm radio dùng chung, nên vẽ tay gọn
/// hơn và không phụ thuộc API đang bị loại bỏ.
class _SelectionDot extends StatelessWidget {
  final bool selected;
  final VoidCallback onTap;

  const _SelectionDot({required this.selected, required this.onTap});

  @override
  Widget build(BuildContext context) {
    return Semantics(
      selected: selected,
      button: true,
      label: 'Chọn địa chỉ này',
      child: InkWell(
        onTap: onTap,
        customBorder: const CircleBorder(),
        child: Padding(
          padding: const EdgeInsets.all(6),
          child: Container(
            width: 18,
            height: 18,
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              border: Border.all(
                color: selected ? const Color(0xFFA78BFA) : Colors.white24,
                width: selected ? 2 : 1.2,
              ),
            ),
            child: selected
                ? Center(
                    child: Container(
                      width: 8,
                      height: 8,
                      decoration: const BoxDecoration(
                        shape: BoxShape.circle,
                        color: Color(0xFFA78BFA),
                      ),
                    ),
                  )
                : null,
          ),
        ),
      ),
    );
  }
}

/// Lưu chế độ kết nối đã chọn vào SharedPreferences.
///
/// Tên khoá:
/// - `connection_mode`: loại chế độ (`ConnectionKind.name`) để hiển thị thẻ đang chọn.
/// - `server_url`: URL đầy đủ mà app dùng để gọi API.
Future<void> saveConnectionMode(String url, ConnectionKind kind) async {
  final prefs = await SharedPreferences.getInstance();
  await prefs.setString('connection_mode', kind.name);
  await prefs.setString('server_url', url);
}

/// Đọc loại chế độ đã lưu (có thể null).
Future<ConnectionKind?> loadConnectionMode() async {
  final prefs = await SharedPreferences.getInstance();
  final value = prefs.getString('connection_mode');
  if (value == null || value.isEmpty) return null;
  for (final kind in ConnectionKind.values) {
    if (kind.name == value) return kind;
  }
  return null;
}
