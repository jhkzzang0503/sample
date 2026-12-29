package demo.board;

import java.lang.annotation.ElementType;
import java.lang.annotation.Retention;
import java.lang.annotation.RetentionPolicy;
import java.lang.annotation.Target;
import org.springframework.boot.test.context.SpringBootTest;
import org.springframework.context.annotation.Import;

/**
 * 실제 포트로 띄워 보는 시험의 공통 설정 (#1286) — 설정이 같아야 스프링을 한 번만 띄워 함께 쓴다.
 * 일부러 오류를 내는 시험용 주소(BoomController)가 함께 등록된다. DB 를 함께 쓰므로 시작할 때 자기 자료를 비운다.
 */
@Target(ElementType.TYPE)
@Retention(RetentionPolicy.RUNTIME)
@SpringBootTest(webEnvironment = SpringBootTest.WebEnvironment.RANDOM_PORT)
@Import(demo.boomtest.BoomController.class)
public @interface RealPortTest {
}
