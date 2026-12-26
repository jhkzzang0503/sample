package demo.board;

import java.util.TimeZone;
import org.springframework.boot.SpringApplication;
import org.springframework.boot.autoconfigure.SpringBootApplication;
import org.springframework.boot.autoconfigure.security.servlet.UserDetailsServiceAutoConfiguration;
import org.springframework.context.ConfigurableApplicationContext;
import org.springframework.scheduling.annotation.EnableScheduling;

@EnableScheduling // 쓰지 않는 사진 정리 (#1118)
@SpringBootApplication(exclude = UserDetailsServiceAutoConfiguration.class) // 자동 생성 임시 비밀번호 계정을 만들지 않는다 (#1071)
public class BoardApplication {

    /** 글 · 댓글 시각의 기준 시간대 (#1243) — 서버 PC 의 시간대와 상관없이 저장 · 내보내는 시각이 서울 시계다. */
    static final String ZONE = "Asia/Seoul";

    public static void main(String[] args) {
        start(args);
    }

    /** 실제 시작 길 — 시간대를 서울로 고정한 뒤 띄운다. 시각이 처음 만들어지기 전(DB 연결 · 마이그레이션 전)에 정해야 하므로 띄우기 앞에서 한다. */
    static ConfigurableApplicationContext start(String... args) {
        TimeZone.setDefault(TimeZone.getTimeZone(ZONE));
        return SpringApplication.run(BoardApplication.class, args);
    }
}
