package demo.board;

import java.util.HashMap;
import java.util.Map;
import org.springframework.context.ApplicationContextInitializer;
import org.springframework.context.ConfigurableApplicationContext;
import org.springframework.core.env.CommandLinePropertySource;
import org.springframework.core.env.MapPropertySource;
import org.springframework.core.env.PropertySource;

/**
 * 시험에서 뜨는 모든 스프링 문맥에 시험용 PostgreSQL 의 주소를 넣는다 (#1299 · META-INF/spring.factories 로 걸림).
 * 문맥 하나에 새 데이터베이스 하나 — 개발자 PC 의 환경 변수(BOARD_DB_URL 등)나 설정 기본값이 가리키는 개발 DB 에 시험이 닿지 않게 맨 앞에 둔다.
 * 시험이 명령줄 인자로 주소를 직접 줬으면(같은 DB 로 다시 띄워 보는 시험) 그 주소를 둔다.
 */
public class PgTestInitializer implements ApplicationContextInitializer<ConfigurableApplicationContext> {

    @Override
    public void initialize(ConfigurableApplicationContext context) {
        Map<String, Object> props = new HashMap<>();
        props.put("spring.datasource.username", PgTestServer.USER);
        if (!givenOnCommandLine(context, "spring.datasource.url")) {
            props.put("spring.datasource.url", PgTestServer.get().newDatabase());
        }
        context.getEnvironment().getPropertySources().addFirst(new MapPropertySource("pgTest", props));
    }

    private static boolean givenOnCommandLine(ConfigurableApplicationContext context, String key) {
        for (PropertySource<?> source : context.getEnvironment().getPropertySources()) {
            if (source instanceof CommandLinePropertySource<?> args && args.containsProperty(key)) return true;
        }
        return false;
    }
}
