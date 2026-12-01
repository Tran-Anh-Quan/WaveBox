package com.wavebox.service;

import com.fasterxml.jackson.databind.ObjectMapper;
import com.wavebox.dto.PersonalDataRequest;
import org.junit.jupiter.api.Test;
import org.springframework.jdbc.core.JdbcTemplate;
import java.util.List;
import static org.assertj.core.api.Assertions.*;
import static org.mockito.Mockito.*;

class PersonalDataServiceTest {
    private final ObjectMapper mapper=new ObjectMapper();
    @Test void favoriteAdapterIsStrictAndIgnoresSpoofedOwnerAndPath() throws Exception {
        for(String value:List.of("true","false","0","1")) {
            var r=mapper.readValue("{\"fav\":"+value+",\"ownerId\":99,\"filePath\":\"secret\"}",PersonalDataRequest.class);
            assertThat(r.favoriteValue()).isEqualTo(value.equals("true")||value.equals("1"));
        }
        for(String value:List.of("2","1.0","\"true\"","null","{}","999999999999999999999999")) {
            var r=mapper.readValue("{\"fav\":"+value+"}",PersonalDataRequest.class);
            assertThatThrownBy(r::favoriteValue).isInstanceOf(IllegalArgumentException.class);
        }
    }
    @Test void invalidPageDoesNotReadDatabase() {
        var db=mock(JdbcTemplate.class); var service=new PersonalDataService(db);
        assertThatThrownBy(()->service.history("owner@example.test",0,51)).isInstanceOf(IllegalArgumentException.class);
        assertThatThrownBy(()->service.downloads("owner@example.test",-1,20)).isInstanceOf(IllegalArgumentException.class);
        verifyNoInteractions(db);
    }
    @Test void clearScopesOnlyPrincipalAndNeverDecrementsPlayCount() {
        var db=mock(JdbcTemplate.class);
        when(db.queryForList("SELECT id FROM users WHERE email=? FOR UPDATE",Long.class,"owner@example.test")).thenReturn(List.of(7L));
        new PersonalDataService(db).clear("owner@example.test");
        verify(db).queryForList("SELECT id FROM users WHERE email=? FOR UPDATE",Long.class,"owner@example.test");
        verify(db).update("DELETE FROM history WHERE user_id=?",7L);
        verifyNoMoreInteractions(db);
    }
}
