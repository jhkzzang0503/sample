package demo.board;

import org.springframework.boot.SpringApplication;
import org.springframework.boot.autoconfigure.SpringBootApplication;
import org.springframework.boot.autoconfigure.security.servlet.UserDetailsServiceAutoConfiguration;
import org.springframework.scheduling.annotation.EnableScheduling;

@EnableScheduling // 쓰지 않는 사진 정리 (#1118)
@SpringBootApplication(exclude = UserDetailsServiceAutoConfiguration.class) // 자동 생성 임시 비밀번호 계정을 만들지 않는다 (#1071)
public class BoardApplication {

    public static void main(String[] args) {
        SpringApplication.run(BoardApplication.class, args);
    }
}
