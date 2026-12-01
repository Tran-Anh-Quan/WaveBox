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

    @Value("${backblaze.b2.local-enabled:false}")
    private boolean localEnabled;

    @Value("${backblaze.b2.endpoint:}")
    private String endpoint;

    @Value("${backblaze.b2.region:us-west-004}")
    private String region;

    @Value("${backblaze.b2.key-id:}")
    private String keyId;

    @Value("${backblaze.b2.application-key:}")
    private String applicationKey;

    @Value("${backblaze.b2.bucket-name:}")
    private String bucket;

    private void requireB2Configuration() {
        if (keyId == null || keyId.isBlank() || applicationKey == null || applicationKey.isBlank()
                || endpoint == null || endpoint.isBlank() || region == null || region.isBlank()
                || bucket == null || bucket.isBlank()) {
            throw new IllegalStateException("B2 env bắt buộc khi local-enabled=false");
        }
        if (!"https".equalsIgnoreCase(URI.create(endpoint).getScheme())) {
            throw new IllegalStateException("B2 endpoint phải dùng HTTPS");
        }
    }

    @Bean
    public S3Client s3Client() {
        if (localEnabled) return null;
        requireB2Configuration();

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
        if (localEnabled) return null;
        requireB2Configuration();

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
