package com.wavebox.common;

import com.wavebox.config.SecurityConfig;
import org.junit.jupiter.api.Test;
import org.springframework.core.env.StandardEnvironment;

import static org.assertj.core.api.Assertions.*;

class FoundationConfigurationTest {
    @Test
    void existingPasswordEncoderBeanUsesBcrypt() {
        var encoder = new SecurityConfig().passwordEncoder();
        String password = java.util.UUID.randomUUID().toString();
        assertThat(encoder.matches(password, encoder.encode(password))).isTrue();
        assertThat(encoder.matches(password + "x", encoder.encode(password))).isFalse();
    }

    @Test
    void corsPolicyRemainsUnchangedWhileDecisionIsOpen() {
        var source = new SecurityConfig().corsConfigurationSource();
        var request = new org.springframework.mock.web.MockHttpServletRequest("GET", "/api/health");
        var cors = source.getCorsConfiguration(request);
        assertThat(cors).isNotNull();
        assertThat(cors.getAllowedOriginPatterns()).containsExactly("*");
        assertThat(cors.getAllowCredentials()).isTrue();
    }

    @Test
    void loggingOffIsAStringInYaml() {
        var loader = new org.springframework.beans.factory.config.YamlPropertiesFactoryBean();
        loader.setResources(new org.springframework.core.io.ClassPathResource("application.yml"));
        assertThat(loader.getObject().getProperty("logging.level.org.hibernate.orm.jdbc.bind"))
                .isEqualTo("OFF");
    }

    @Test
    void requiredPlaceholderDoesNotSilentlySupplyADefault() {
        var environment = new StandardEnvironment();
        environment.getPropertySources().remove(StandardEnvironment.SYSTEM_ENVIRONMENT_PROPERTY_SOURCE_NAME);
        environment.getPropertySources().remove(StandardEnvironment.SYSTEM_PROPERTIES_PROPERTY_SOURCE_NAME);
        assertThatThrownBy(() -> environment.resolveRequiredPlaceholders("${DB_PASSWORD}"))
                .isInstanceOf(IllegalArgumentException.class);
        assertThatThrownBy(() -> environment.resolveRequiredPlaceholders("${JWT_SECRET}"))
                .isInstanceOf(IllegalArgumentException.class);
    }
}
