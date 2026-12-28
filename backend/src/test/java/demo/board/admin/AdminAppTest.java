package demo.board.admin;

import java.lang.annotation.ElementType;
import java.lang.annotation.Retention;
import java.lang.annotation.RetentionPolicy;
import java.lang.annotation.Target;
import org.springframework.boot.test.context.SpringBootTest;
import org.springframework.boot.webmvc.test.autoconfigure.AutoConfigureMockMvc;
import org.springframework.context.annotation.Import;

/**
 * 관리자 시험의 공통 설정 (#1286) — 설정이 같아야 스프링을 한 번만 띄워 함께 쓴다. 로그인 · CSRF 는 실제 경로로 한다.
 * 관리자 아이디 목록에는 앞뒤 공백 · 빈 칸 · 대문자 섞인 항목을 일부러 둔다(AdminBoardControllerTest 가 다듬기를 본다).
 * DB 를 함께 쓰므로 시작할 때 자기 자료를 비운다.
 */
@Target(ElementType.TYPE)
@Retention(RetentionPolicy.RUNTIME)
@SpringBootTest(properties = "board.admin-login-ids= boss0001 , ,Other0001,boss0002")
@AutoConfigureMockMvc
@Import(demo.boomtest.AdminProbeController.class)
@interface AdminAppTest {
}
