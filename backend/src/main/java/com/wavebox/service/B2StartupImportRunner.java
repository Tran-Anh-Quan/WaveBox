package com.wavebox.service;

import org.slf4j.Logger;
import org.slf4j.LoggerFactory;
import org.springframework.beans.factory.annotation.Value;
import org.springframework.boot.ApplicationArguments;
import org.springframework.boot.ApplicationRunner;
import org.springframework.stereotype.Component;

/**
 * Tự động quét bucket B2 private khi backend khởi động.
 * Chỉ chạy khi wavebox.storage.import-on-startup=true và B2 thật đã được cấu hình (không chạy ở local mock).
 * Lỗi được nuốt có log để không làm sập ứng dụng.
 */
@Component
public class B2StartupImportRunner implements ApplicationRunner {

    private static final Logger log = LoggerFactory.getLogger(B2StartupImportRunner.class);

    private final B2SongImportService importService;
    private final BackblazeB2Service storage;
    private final boolean enabled;

    public B2StartupImportRunner(B2SongImportService importService, BackblazeB2Service storage,
                                 @Value("${wavebox.storage.import-on-startup:false}") boolean enabled) {
        this.importService = importService;
        this.storage = storage;
        this.enabled = enabled;
    }

    @Override
    public void run(ApplicationArguments args) {
        if (!enabled) return;
        if (!storage.isConnectedToB2()) {
            log.info("B2 import khi khởi động bỏ qua: chưa kết nối B2 thật");
            return;
        }
        try {
            var result = importService.importAll("system@wavebox.local");
            log.info("B2 import khi khởi động: quét {}, thêm {}", result.scanned(), result.inserted());
        } catch (Exception e) {
            log.warn("B2 import khi khởi động thất bại ({})", e.getClass().getSimpleName());
        }
    }
}
