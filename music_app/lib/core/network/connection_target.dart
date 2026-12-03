import 'package:flutter/material.dart';

/// Nhóm chế độ kết nối mà người dùng có thể chọn trong màn hình cài đặt.
enum ConnectionKind {
  /// LAN qua mạng Tailscale (100.64.0.0/10) — dùng được ở mọi nơi, kể cả
  /// khi không cùng Wi-Fi với máy host.
  tailscale,

  /// LAN cùng Wi-Fi với máy host (192.168.x.x / 10.x.x.x).
  lan,

  /// Kết nối trực tiếp qua cáp USB bằng `adb reverse tcp:8080 tcp:8080`.
  usb,

  /// Emulator Android trên cùng máy (10.0.2.2).
  emulator,

  /// Backend cloud trên Render.
  cloud,

  /// Người dùng tự nhập địa chỉ.
  manual,
}

/// Một "đích kết nối" cụ thể: nhãn hiển thị + URL đầy đủ + loại chế độ.
///
/// Mỗi chế độ (Tailscale / LAN Wi-Fi / USB / ...) có thể sinh ra nhiều đích
/// vì máy host có thể có nhiều card mạng. Ví dụ host có cả Wi-Fi 192.168.1.20
/// và Tailscale 100.85.226.49 → hai đích riêng biệt.
class ConnectionTarget {
  /// Nhãn ngắn hiển thị trên chip, ví dụ "Tailscale".
  final String label;

  /// Mô tả chi tiết, ví dụ "100.85.226.49:8080".
  final String detail;

  /// URL đầy đủ dùng cho [ApiClient.baseUrl].
  final String url;

  /// Chế độ mà đích này thuộc về.
  final ConnectionKind kind;

  const ConnectionTarget({
    required this.label,
    required this.detail,
    required this.url,
    required this.kind,
  });

  IconData get icon {
    switch (kind) {
      case ConnectionKind.tailscale:
        return Icons.vpn_lock_outlined;
      case ConnectionKind.lan:
        return Icons.wifi_outlined;
      case ConnectionKind.usb:
        return Icons.usb_outlined;
      case ConnectionKind.emulator:
        return Icons.phone_android_outlined;
      case ConnectionKind.cloud:
        return Icons.cloud_outlined;
      case ConnectionKind.manual:
        return Icons.edit_outlined;
    }
  }

  /// Nhãn nhóm để hiển thị tiêu đề section.
  static String groupTitle(ConnectionKind kind) {
    switch (kind) {
      case ConnectionKind.tailscale:
        return 'LAN Tailscale';
      case ConnectionKind.lan:
        return 'LAN cùng Wi-Fi';
      case ConnectionKind.usb:
        return 'Qua cáp USB';
      case ConnectionKind.emulator:
        return 'Emulator';
      case ConnectionKind.cloud:
        return 'Cloud';
      case ConnectionKind.manual:
        return 'Nhập tay';
    }
  }
}

/// Trạng thái kiểm tra kết nối tới một [ConnectionTarget].
enum ProbeStatus { unknown, checking, online, offline }

/// Suy ra loại chế độ kết nối từ một URL.
///
/// Dùng để hiển thị nhãn "Tailscale / Wi-Fi / USB" bên cạnh địa chỉ server
/// mà không cần người dùng phải nhớ mình đang ở chế độ nào.
ConnectionKind connectionKindOfUrl(String url) {
  final host = Uri.tryParse(url)?.host ?? '';
  if (host == '10.0.2.2') return ConnectionKind.emulator;
  if (host == '127.0.0.1' || host == 'localhost') return ConnectionKind.usb;
  if (host.contains('onrender.com')) return ConnectionKind.cloud;
  if (host.startsWith('100.')) return ConnectionKind.tailscale;
  return ConnectionKind.lan;
}

/// Nhãn ngắn của loại chế độ.
String connectionKindLabel(ConnectionKind kind) {
  switch (kind) {
    case ConnectionKind.tailscale:
      return 'LAN Tailscale';
    case ConnectionKind.lan:
      return 'LAN cùng Wi-Fi';
    case ConnectionKind.usb:
      return 'Qua cáp USB';
    case ConnectionKind.emulator:
      return 'Emulator';
    case ConnectionKind.cloud:
      return 'Cloud';
    case ConnectionKind.manual:
      return 'Nhập tay';
  }
}
