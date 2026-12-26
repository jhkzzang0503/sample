package demo.board.admin;

import static org.assertj.core.api.Assertions.assertThat;

import java.util.List;
import org.junit.jupiter.api.Test;
import org.springframework.boot.env.YamlPropertySourceLoader;
import org.springframework.core.env.PropertySource;
import org.springframework.core.io.ClassPathResource;
import org.springframework.mock.env.MockEnvironment;

/**
 * 관리자 아이디 목록의 기본값은 빈 값이다 (#1114 · SEC-010).
 * application.yml 만 읽고 시험하는 PC 의 환경변수 · 시스템 속성은 넣지 않는다 — 기본값에 아이디를 적으면 이 시험이 실패한다.
 */
class AdminDefaultTest {

    @Test
    void application_yml_의_기본값은_비어_있고_관리자가_없다() throws Exception {
        List<PropertySource<?>> yml = new YamlPropertySourceLoader().load("application", new ClassPathResource("application.yml"));
        MockEnvironment env = new MockEnvironment(); // 실제 환경변수가 없는 빈 환경
        yml.forEach(env.getPropertySources()::addLast);

        String raw = (String) yml.get(0).getProperty("board.admin-login-ids");
        assertThat(raw).as("설정 키가 application.yml 에 있어야 한다").isNotNull();
        // 환경변수 BOARD_ADMIN_LOGIN_IDS 가 없을 때의 값
        String resolved = env.resolvePlaceholders(raw);
        assertThat(resolved).isEmpty();
        assertThat(new AdminProperties(resolved).isAdmin("boss0001")).isFalse();
        // 환경변수로 넣으면 그 값이 쓰인다
        env.setProperty("BOARD_ADMIN_LOGIN_IDS", "boss0001");
        assertThat(new AdminProperties(env.resolvePlaceholders(raw)).isAdmin("boss0001")).isTrue();
    }
}
