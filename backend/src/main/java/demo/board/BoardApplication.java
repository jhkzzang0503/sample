package demo.board;

import org.springframework.boot.SpringApplication;
import org.springframework.boot.autoconfigure.SpringBootApplication;
import org.springframework.boot.security.autoconfigure.UserDetailsServiceAutoConfiguration;
import org.springframework.context.ConfigurableApplicationContext;
import org.springframework.scheduling.annotation.EnableScheduling;

@EnableScheduling // 쓰지 않는 사진 정리 (#1118)
@SpringBootApplication(exclude = UserDetailsServiceAutoConfiguration.class) // 자동 생성 임시 비밀번호 계정을 만들지 않는다 (#1071)
public class BoardApplication {

    public static void main(String[] args) {
        start(args);
    }

    /** 실제 시작 길 — 시간대를 고정하지 않는다 (#1300). 시각은 UTC 순간으로 저장 · 내보내므로 서버 PC 의 시간대와 무관하다(Times). */
    static ConfigurableApplicationContext start(String... args) {
        return SpringApplication.run(BoardApplication.class, args);
    }
}
