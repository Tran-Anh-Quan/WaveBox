package com.wavebox;

import org.springframework.boot.SpringApplication;
import org.springframework.boot.autoconfigure.SpringBootApplication;

@SpringBootApplication(exclude = org.springframework.boot.autoconfigure.security.servlet.UserDetailsServiceAutoConfiguration.class)
public class WaveBoxApplication {
    public static void main(String[] args) {
        SpringApplication.run(WaveBoxApplication.class, args);
        System.out.println("==================================================================");
        System.out.println(" WaveBox Spring Boot Backend (Backblaze B2 Cloud) is running!");
        System.out.println(" Port: 8080");
        System.out.println("==================================================================");
    }
}
