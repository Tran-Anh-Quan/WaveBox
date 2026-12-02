package com.wavebox.controller;

import com.wavebox.service.ConnectionLogService;
import org.springframework.beans.factory.annotation.Autowired;
import org.springframework.http.ResponseEntity;
import org.springframework.security.access.prepost.PreAuthorize;
import org.springframework.web.bind.annotation.DeleteMapping;
import org.springframework.web.bind.annotation.GetMapping;
import org.springframework.web.bind.annotation.RequestMapping;
import org.springframework.web.bind.annotation.RequestParam;
import org.springframework.web.bind.annotation.RestController;

import java.util.Map;

/**
 * Endpoint cho GUI quản lý host xem log kết nối từ app trên điện thoại.
 *
 * <p>Chỉ admin mới đọc được: log chứa địa chỉ IP và tài khoản của client.
 */
@RestController
@RequestMapping("/api/admin/connections")
@PreAuthorize("hasAuthority('ROLE_ADMIN')")
public class AdminConnectionController {

    @Autowired
    private ConnectionLogService connectionLog;

    /**
     * Lấy log kết nối gần đây, mới nhất trước.
     *
     * @param limit số dòng tối đa (mặc định 200)
     */
    @GetMapping
    public ResponseEntity<?> list(@RequestParam(value = "limit", defaultValue = "200") int limit) {
        return ResponseEntity.ok(connectionLog.snapshot(limit));
    }

    /** Xoá log để bắt đầu theo dõi một chuỗi kết nối mới. */
    @DeleteMapping
    public ResponseEntity<?> clear() {
        connectionLog.clear();
        return ResponseEntity.ok(Map.of("message", "Đã xoá log kết nối"));
    }
}
