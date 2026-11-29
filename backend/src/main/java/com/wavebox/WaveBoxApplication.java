package com.wavebox;

import org.springframework.boot.SpringApplication;
import org.springframework.boot.autoconfigure.SpringBootApplication;

@SpringBootApplication
public class WaveBoxApplication {
    public static void main(String[] args) {
        SpringApplication.run(WaveBoxApplication.class, args);
        System.out.println("==================================================================");
        System.out.println(" WaveBox Spring Boot Backend (Backblaze B2 Cloud) is running!");
        System.out.println(" Port: 8080");
        System.out.println(" Default Admin: admin@wavebox.com / admin123 (ROLE_ADMIN)");
        System.out.println(" Default User:  user@wavebox.com / user123 (ROLE_USER)");
        System.out.println("==================================================================");
    }
}
