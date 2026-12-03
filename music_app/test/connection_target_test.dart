import 'package:flutter_test/flutter_test.dart';
import 'package:music_app/core/network/connection_target.dart';

/// Kiểm tra phân loại chế độ kết nối từ URL.
///
/// Đây là phần quyết định app hiển thị nhãn "LAN Tailscale" hay "LAN cùng
/// Wi-Fi" bên cạnh địa chỉ server — sai phân loại sẽ khiến người dùng tưởng
/// đang dùng đường mạng nào.
void main() {
  group('connectionKindOfUrl', () {
    test('IP Tailscale (dải 100.64.0.0/10) là chế độ tailscale', () {
      expect(connectionKindOfUrl('http://100.85.226.49:8080'),
          ConnectionKind.tailscale);
      expect(connectionKindOfUrl('http://100.64.0.1:8080'),
          ConnectionKind.tailscale);
      expect(connectionKindOfUrl('http://100.127.255.254:8080'),
          ConnectionKind.tailscale);
    });

    test('IP 100.x ngoài dải Tailscale vẫn là tailscale', () {
      // 100.128.0.0 nằm ngoài 100.64/10 nhưng host có thể dùng dải này cho
      // CGNAT — vẫn coi là "Tailscale" vì đây là đường mạng nội bộ.
      expect(connectionKindOfUrl('http://100.128.0.1:8080'),
          ConnectionKind.tailscale);
    });

    test('IP LAN nội bộ là chế độ lan', () {
      expect(connectionKindOfUrl('http://192.171.8.35:8080'),
          ConnectionKind.lan);
      expect(connectionKindOfUrl('http://192.168.1.20:8080'),
          ConnectionKind.lan);
      expect(connectionKindOfUrl('http://10.0.0.5:8080'), ConnectionKind.lan);
    });

    test('127.0.0.1 là chế độ USB (adb reverse)', () {
      expect(connectionKindOfUrl('http://127.0.0.1:8080'),
          ConnectionKind.usb);
      expect(connectionKindOfUrl('http://localhost:8080'),
          ConnectionKind.usb);
    });

    test('10.0.2.2 là emulator, onrender.com là cloud', () {
      expect(connectionKindOfUrl('http://10.0.2.2:8080'),
          ConnectionKind.emulator);
      expect(
        connectionKindOfUrl('https://wavebox-backend-5riw.onrender.com'),
        ConnectionKind.cloud,
      );
    });
  });

  group('connectionKindLabel', () {
    test('mỗi loại chế độ có nhãn tiếng Việt riêng', () {
      expect(connectionKindLabel(ConnectionKind.tailscale), 'LAN Tailscale');
      expect(connectionKindLabel(ConnectionKind.lan), 'LAN cùng Wi-Fi');
      expect(connectionKindLabel(ConnectionKind.usb), 'Qua cáp USB');
      expect(connectionKindLabel(ConnectionKind.emulator), 'Emulator');
      expect(connectionKindLabel(ConnectionKind.cloud), 'Cloud');
      expect(connectionKindLabel(ConnectionKind.manual), 'Nhập tay');
    });
  });

  group('ConnectionTarget', () {
    test('mỗi chế độ có icon riêng', () {
      const tailscale = ConnectionTarget(
        label: 'Tailscale',
        detail: '100.85.226.49',
        url: 'http://100.85.226.49:8080',
        kind: ConnectionKind.tailscale,
      );
      const usb = ConnectionTarget(
        label: 'USB',
        detail: '127.0.0.1:8080',
        url: 'http://127.0.0.1:8080',
        kind: ConnectionKind.usb,
      );
      expect(tailscale.icon, isNot(usb.icon));
    });

    test('groupTitle trả về tiêu đề nhóm hiển thị', () {
      expect(ConnectionTarget.groupTitle(ConnectionKind.tailscale),
          'LAN Tailscale');
      expect(ConnectionTarget.groupTitle(ConnectionKind.lan), 'LAN cùng Wi-Fi');
      expect(ConnectionTarget.groupTitle(ConnectionKind.usb), 'Qua cáp USB');
    });
  });
}
