package com.wavebox.controller;

import com.wavebox.service.NetworkInfoService;
import org.springframework.http.ResponseEntity;
import org.springframework.web.bind.annotation.CrossOrigin;
import org.springframework.web.bind.annotation.GetMapping;
import org.springframework.web.bind.annotation.RequestMapping;
import org.springframework.web.bind.annotation.RestController;

import java.util.List;
import java.util.Map;

/**
 * Công bố các địa chỉ IP mà máy host có thể dùng để app Flutter (điện thoại)
 * kết nối tới backend.
 *
 * Endpoint này công khai (permitAll) vì app cần gọi được NGAY cả khi chưa
 * đăng nhập — đó chính là lúc người dùng đang chọn "LAN Wi-Fi" hay "LAN
 * Tailscale" trong màn hình cài đặt kết nối. Nội dung trả về chỉ gồm IP của
 * máy host, không chứa dữ liệu người dùng.
 */
@RestController
@RequestMapping("/api/network")
@CrossOrigin(origins = "*")
public class NetworkController {
    private final NetworkInfoService networkInfo;

    public NetworkController(NetworkInfoService networkInfo) {
        this.networkInfo = networkInfo;
    }

    @GetMapping("/interfaces")
    public ResponseEntity<List<Map<String, Object>>> interfaces() {
        return ResponseEntity.ok(networkInfo.listInterfaces());
    }
}
