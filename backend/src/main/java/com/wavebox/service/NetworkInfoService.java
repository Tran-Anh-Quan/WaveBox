package com.wavebox.service;

import org.springframework.stereotype.Service;

import java.net.Inet4Address;
import java.net.InetAddress;
import java.net.NetworkInterface;
import java.util.ArrayList;
import java.util.Collections;
import java.util.LinkedHashMap;
import java.util.List;
import java.util.Locale;
import java.util.Map;

/**
 * Dò các địa chỉ IPv4 mà máy host có thể dùng để các thiết bị khác
 * (điện thoại, tablet) gọi tới backend Spring Boot.
 *
 * Mục đích: app Flutter không thể tự đoán được IP của máy host, nên host
 * phải tự công bố danh sách IP của mình. App đọc endpoint
 * {@code GET /api/network/interfaces} để lấp đầy các lựa chọn "LAN Wi-Fi"
 * và "LAN Tailscale" trong màn hình cài đặt kết nối.
 *
 * Phân loại:
 * <ul>
 *   <li>{@code tailscale} — interface Tailscale (tên chứa "tailscale") hoặc
 *       IP nằm trong dải CGNAT 100.64.0.0/10 mà Tailscale cấp.</li>
 *   <li>{@code lan} — mọi IPv4 còn lại của adapter vật lý (Wi-Fi, Ethernet):
 *       dùng được khi điện thoại cùng Wi-Fi với máy host. Lưu ý mạng nội bộ
 *       của một số trường / khuôn viên dùng dải "public" (ví dụ 192.171.x.x)
 *       nên không thể chỉ dựa vào dải RFC1918 để nhận diện mạng nội bộ.</li>
 *   <li>{@code other} — IPv4 trên adapter ảo (VPN phụ, container, bridge).</li>
 * </ul>
 */
@Service
public class NetworkInfoService {

    /** Dải CGNAT 100.64.0.0/10 mà Tailscale dùng cho mạng nội bộ. */
    private static final String TAILSCALE_CGNAT_PREFIX = "100.";

    /** Tên interface là adapter vật lý (Wi-Fi / Ethernet) hay adapter ảo. */
    private static final List<String> PHYSICAL_HINTS = List.of(
            "wi-fi", "wifi", "wlan", "wireless", "ethernet", "eth", "en0", "en1", "local area");

    /** Trả về danh sách IPv4 của host kèm phân loại, sắp xếp ưu tiên Tailscale. */
    public List<Map<String, Object>> listInterfaces() {
        Map<String, Map<String, Object>> byAddress = new LinkedHashMap<>();
        try {
            for (NetworkInterface ni : Collections.list(NetworkInterface.getNetworkInterfaces())) {
                if (ni.isLoopback() || !ni.isUp()) {
                    continue;
                }
                for (InetAddress address : Collections.list(ni.getInetAddresses())) {
                    if (!(address instanceof Inet4Address) || address.isLoopbackAddress()) {
                        continue;
                    }
                    String ip = address.getHostAddress();
                    if (ip == null || ip.startsWith("169.254.")) {
                        // 169.254.x.x là APIPA (link-local) -> không dùng được.
                        continue;
                    }
                    if (byAddress.containsKey(ip)) {
                        continue;
                    }
                    Map<String, Object> item = new LinkedHashMap<>();
                    item.put("address", ip);
                    item.put("interfaceName", ni.getName());
                    item.put("displayName", ni.getDisplayName());
                    item.put("type", classify(ni.getName(), ip, ni.isVirtual()));
                    item.put("tailscale", "tailscale".equals(item.get("type")));
                    byAddress.put(ip, item);
                }
            }
        } catch (Exception ignored) {
            // Không đọc được danh sách interface -> trả về danh sách rỗng,
            // app vẫn có thể nhập IP thủ công.
        }

        List<Map<String, Object>> result = new ArrayList<>(byAddress.values());
        result.sort((a, b) -> {
            String ta = String.valueOf(a.get("type"));
            String tb = String.valueOf(b.get("type"));
            if (ta.equals(tb)) {
                return String.valueOf(a.get("address")).compareTo(String.valueOf(b.get("address")));
            }
            // tailscale -> lan -> other
            return Integer.compare(rank(ta), rank(tb));
        });
        return result;
    }

    private static int rank(String type) {
        switch (type) {
            case "tailscale":
                return 0;
            case "lan":
                return 1;
            default:
                return 2;
        }
    }

    /** Phân loại interface/IP thành tailscale | lan | other. */
    private static String classify(String interfaceName, String ip, boolean virtual) {
        if (isTailscale(interfaceName, ip)) {
            return "tailscale";
        }
        if (looksPhysical(interfaceName)) {
            return "lan";
        }
        // Adapter ảo với IP private vẫn có thể là đường vào host qua bridge
        // (ví dụ Docker/WSL) -> coi như LAN để không bỏ sót.
        if (!virtual && isPrivate(ip)) {
            return "lan";
        }
        return "other";
    }

    private static boolean looksPhysical(String interfaceName) {
        if (interfaceName == null) {
            return false;
        }
        String name = interfaceName.toLowerCase(Locale.ROOT);
        for (String hint : PHYSICAL_HINTS) {
            if (name.contains(hint)) {
                return true;
            }
        }
        return false;
    }

    private static boolean isTailscale(String interfaceName, String ip) {
        String name = interfaceName == null ? "" : interfaceName.toLowerCase(Locale.ROOT);
        if (name.contains("tailscale")) {
            return true;
        }
        // Dải CGNAT 100.64.0.0 - 100.127.255.255.
        if (ip != null && ip.startsWith(TAILSCALE_CGNAT_PREFIX)) {
            String[] parts = ip.split("\\.");
            if (parts.length == 4) {
                try {
                    int second = Integer.parseInt(parts[1]);
                    if (second >= 64 && second <= 127) {
                        return true;
                    }
                } catch (NumberFormatException ignored) {
                    // Không parse được -> coi như IP thường.
                }
            }
        }
        return false;
    }

    private static boolean isPrivate(String ip) {
        if (ip == null) {
            return false;
        }
        if (ip.startsWith("192.168.") || ip.startsWith("10.")) {
            return true;
        }
        if (ip.startsWith("172.")) {
            String[] parts = ip.split("\\.");
            if (parts.length == 4) {
                try {
                    int second = Integer.parseInt(parts[1]);
                    return second >= 16 && second <= 31;
                } catch (NumberFormatException ignored) {
                    return false;
                }
            }
        }
        return false;
    }
}
