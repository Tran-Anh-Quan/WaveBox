package com.wavebox.service;

import com.wavebox.model.*;
import com.wavebox.repository.UserRepository;
import jakarta.persistence.EntityManager;
import jakarta.persistence.Query;
import org.junit.jupiter.api.Test;
import org.springframework.security.crypto.bcrypt.BCryptPasswordEncoder;
import org.springframework.test.util.ReflectionTestUtils;
import static org.assertj.core.api.Assertions.*;
import static org.mockito.Mockito.*;

class AdminBootstrapTest {
    private final UserRepository users = mock(UserRepository.class);
    private final BCryptPasswordEncoder encoder = new BCryptPasswordEncoder();
    private final String password = java.util.UUID.randomUUID().toString();
    private AdminBootstrap bootstrap(boolean enabled, String password) {
        AdminBootstrap bootstrap = new AdminBootstrap(users, encoder, enabled, "admin@example.test", password);
        EntityManager em = mock(EntityManager.class);
        Query query = mock(Query.class);
        when(em.createNativeQuery(anyString())).thenReturn(query);
        ReflectionTestUtils.setField(bootstrap, "entityManager", em);
        return bootstrap;
    }
    @Test void enabledCreatesHashedAdmin() {
        bootstrap(true, password).run(null);
        var captor = org.mockito.ArgumentCaptor.forClass(User.class);
        verify(users).saveAndFlush(captor.capture());
        assertThat(captor.getValue().getRole()).isEqualTo(Role.ROLE_ADMIN);
        assertThat(encoder.matches(password, captor.getValue().getPassword())).isTrue();
    }
    @Test void existingAdminIsUntouched() {
        when(users.existsByRole(Role.ROLE_ADMIN)).thenReturn(true);
        bootstrap(true, password).run(null);
        verify(users, never()).saveAndFlush(any());
    }
    @Test void disabledDoesNothing() {
        bootstrap(false, "").run(null);
        verifyNoInteractions(users);
    }
    @Test void missingPasswordFailsClearly() {
        assertThatThrownBy(() -> bootstrap(true, "").run(null)).isInstanceOf(IllegalStateException.class)
                .hasMessageContaining("ADMIN_BOOTSTRAP_PASSWORD");
        verifyNoInteractions(users);
    }
    @Test void emailCollisionNeverPromotesExistingUser() {
        when(users.existsByEmail("admin@example.test")).thenReturn(true);
        assertThatThrownBy(() -> bootstrap(true, password).run(null)).isInstanceOf(IllegalStateException.class);
        verify(users, never()).saveAndFlush(any());
    }
}
