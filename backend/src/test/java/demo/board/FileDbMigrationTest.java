package demo.board;

import static org.assertj.core.api.Assertions.assertThat;
import static org.assertj.core.api.Assertions.assertThatThrownBy;

import java.nio.file.Path;
import java.util.List;
import org.junit.jupiter.api.Test;
import org.junit.jupiter.api.io.TempDir;
import org.springframework.boot.WebApplicationType;
import org.springframework.boot.builder.SpringApplicationBuilder;
import org.springframework.context.ConfigurableApplicationContext;
import org.springframework.core.env.Environment;
import org.springframework.jdbc.core.JdbcTemplate;

/** 파일 DB · 마이그레이션 · 설정 값 시험 (#1069). 파일 DB 는 임시 폴더(@TempDir)에 만들고 시험이 끝나면 지워진다. */
class FileDbMigrationTest {

    @TempDir
    Path dir;

    /** 서버(웹 없이)를 띄운다. 호출한 쪽이 close 한다. */
    private ConfigurableApplicationContext 띄우기(String... args) {
        return new SpringApplicationBuilder(BoardApplication.class)
                .web(WebApplicationType.NONE)
                .run(args);
    }

    private String 파일_DB_주소() {
        return "--spring.datasource.url=jdbc:h2:file:" + dir.resolve("board");
    }

    @Test
    void 빈_DB_에서_게시판_기본_4개만_시드되어_기동한다() {
        try (ConfigurableApplicationContext ctx = 띄우기(파일_DB_주소())) {
            List<String> names = ctx.getBean(JdbcTemplate.class)
                    .queryForList("SELECT name FROM board ORDER BY id", String.class);
            assertThat(names).containsExactly("자유", "질문", "정보", "공지");
        }
    }

    @Test
    void 서버를_껐다_켜도_글이_남아_있다() {
        try (ConfigurableApplicationContext ctx = 띄우기(파일_DB_주소())) {
            ctx.getBean(PostRepository.class).save(new Post("재기동 시험", "내용", "개발자"));
        }
        assertThat(dir.resolve("board.mv.db")).exists();

        try (ConfigurableApplicationContext ctx = 띄우기(파일_DB_주소())) {
            List<String> titles = ctx.getBean(PostRepository.class).findAll().stream()
                    .map(Post::getTitle).toList();
            assertThat(titles).contains("재기동 시험");
            // 다시 띄워도 시드가 두 번 들어가지 않는다
            assertThat(ctx.getBean(JdbcTemplate.class)
                    .queryForObject("SELECT COUNT(*) FROM board", Integer.class)).isEqualTo(4);
        }
    }

    @Test
    void 접속_기본값은_비밀번호가_비고_H2_콘솔은_꺼져_있고_ddl_auto_로_만들지_않는다() {
        try (ConfigurableApplicationContext ctx = 띄우기(파일_DB_주소())) {
            Environment env = ctx.getEnvironment();
            assertThat(env.getProperty("spring.datasource.password")).isEmpty();
            assertThat(env.getProperty("spring.h2.console.enabled", Boolean.class)).isFalse();
            assertThat(env.getProperty("spring.jpa.hibernate.ddl-auto")).isEqualTo("validate");
        }
    }

    @Test
    void 마이그레이션_적용이_실패하면_서버가_기동하지_않는다() {
        assertThatThrownBy(() -> 띄우기(파일_DB_주소(), "--spring.flyway.locations=classpath:db/broken"))
                .hasStackTraceContaining("Flyway");
    }

    @Test
    void 마이그레이션_위치가_없으면_서버가_기동하지_않는다() {
        assertThatThrownBy(() -> 띄우기(파일_DB_주소(), "--spring.flyway.locations=classpath:db/none"))
                .hasStackTraceContaining("db/none");
    }
}
