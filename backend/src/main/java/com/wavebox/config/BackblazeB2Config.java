package com.wavebox.config;

import org.springframework.beans.factory.annotation.Value;
import org.springframework.context.annotation.Bean;
import org.springframework.context.annotation.Configuration;
import software.amazon.awssdk.auth.credentials.AwsBasicCredentials;
import software.amazon.awssdk.auth.credentials.StaticCredentialsProvider;
import software.amazon.awssdk.regions.Region;
import software.amazon.awssdk.services.s3.S3Client;
import software.amazon.awssdk.services.s3.S3Configuration;
import software.amazon.awssdk.services.s3.presigner.S3Presigner;

import java.net.URI;

@Configuration
public class BackblazeB2Config {

    @Value("${backblaze.b2.endpoint:https://s3.us-west-004.backblazeb2.com}")
    private String endpoint;

    @Value("${backblaze.b2.region:us-west-004}")
    private String region;

    @Value("${backblaze.b2.key-id:}")
    private String keyId;

    @Value("${backblaze.b2.application-key:}")
    private String applicationKey;

    @Bean
    public S3Client s3Client() {
        // Nếu chưa cấu hình Key ID và Application Key thực tế, tạo client rỗng để tránh crash khi khởi động
        if (keyId == null || keyId.isBlank() || applicationKey == null || applicationKey.isBlank()) {
            System.out.println("[Backblaze B2] Chua phat hien B2_KEY_ID va B2_APPLICATION_KEY. Se su dung che do Local Storage Mock cho den khi nhap Key.");
            return null;
        }

        AwsBasicCredentials credentials = AwsBasicCredentials.create(keyId, applicationKey);

        return S3Client.builder()
                .endpointOverride(URI.create(endpoint))
                .region(Region.of(region))
                .credentialsProvider(StaticCredentialsProvider.create(credentials))
                .serviceConfiguration(S3Configuration.builder()
                        .pathStyleAccessEnabled(true) // Backblaze B2 ho tro tot nhat voi Path-style
                        .build())
                .build();
    }

    @Bean
    public S3Presigner s3Presigner() {
        if (keyId == null || keyId.isBlank() || applicationKey == null || applicationKey.isBlank()) {
            return null;
        }

        AwsBasicCredentials credentials = AwsBasicCredentials.create(keyId, applicationKey);

        return S3Presigner.builder()
                .endpointOverride(URI.create(endpoint))
                .region(Region.of(region))
                .credentialsProvider(StaticCredentialsProvider.create(credentials))
                .serviceConfiguration(S3Configuration.builder()
                        .pathStyleAccessEnabled(true)
                        .build())
                .build();
    }
}
