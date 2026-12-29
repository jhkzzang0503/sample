package demo.board;

import demo.board.admin.ReportRepository;
import demo.board.post.PostRepository;
import java.lang.annotation.ElementType;
import java.lang.annotation.Retention;
import java.lang.annotation.RetentionPolicy;
import java.lang.annotation.Target;
import org.springframework.boot.test.context.SpringBootTest;
import org.springframework.test.context.bean.override.mockito.MockitoSpyBean;

/**
 * 저장소를 감싸(spy) 결과를 정해 쓰는 시험의 공통 설정 (#1286). 설정이 같아야 스프링을 한 번만 띄워 함께 쓴다 —
 * 클래스마다 따로 감싸면 그때마다 새로 뜬다. 감싼 것은 시험 하나가 끝날 때마다 되돌려진다. DB 를 함께 쓰므로 시작할 때 자기 자료를 비운다.
 */
@Target(ElementType.TYPE)
@Retention(RetentionPolicy.RUNTIME)
@SpringBootTest
@MockitoSpyBean(types = {PostRepository.class, ReportRepository.class})
public @interface SpiedRepositoriesTest {
}
