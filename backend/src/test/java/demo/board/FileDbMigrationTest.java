package demo.board;

import static org.assertj.core.api.Assertions.assertThat;
import static org.assertj.core.api.Assertions.assertThatThrownBy;

import java.io.IOException;
import java.nio.file.Files;
import java.nio.file.Path;
import java.util.List;
import org.junit.jupiter.api.Test;
import org.springframework.beans.factory.annotation.Autowired;
import org.springframework.beans.factory.annotation.Value;
import org.springframework.boot.WebApplicationType;
import org.springframework.boot.builder.SpringApplicationBuilder;
import org.springframework.boot.test.context.SpringBootTest;
import org.springframework.jdbc.core.JdbcTemplate;
import org.springframework.test.context.DynamicPropertyRegistry;
import org.springframework.test.context.DynamicPropertySource;

/** 파일 DB · 마이그레이션 · 설정 값 시험 (#1069). 파일 DB 는 임시 폴더에 만든다. */
@SpringBootTest
class FileDbMigrationTest {

    private static final Path DIR = tempDir();

    private static Path tempDir() {
        try {
            return Files.createTempDirectory("board-filedb-");
        } catch (IOException e) {
            throw new IllegalStateException(e);
        }
    }

    @DynamicPropertySource
    static void 파일_DB(DynamicPropertyRegistry r) {
        r.add("spring.datasource.url", () -> "jdbc:h2:file:" + DIR.resolve("board"));
    }

    @Autowired
    JdbcTemplate jdbc;

    @Value("${spring.datasource.password}")
    String password;

    @Value("${spring.h2.console.enabled}")
    boolean consoleEnabled;

    @Value("${spring.jpa.hibernate.ddl-auto}")
    String ddlAuto;

    @Test
    void 빈_DB_에서_게시판_기본_4개만_시드되어_기동한다() {
        List<String> names = jdbc.queryForList("SELECT name FROM board ORDER BY id", String.class);
        assertThat(names).containsExactly("자유", "질문", "정보", "공지");
    }

    @Test
    void 데이터는_파일에_남는다() {
        assertThat(DIR.resolve("board.mv.db")).exists();
    }

    @Test
    void 접속_기본값은_비밀번호가_비고_H2_콘솔은_꺼져_있고_ddl_auto_로_만들지_않는다() {
        assertThat(password).isEmpty();
        assertThat(consoleEnabled).isFalse();
        assertThat(ddlAuto).isEqualTo("validate");
    }

    @Test
    void 마이그레이션_적용이_실패하면_서버가_기동하지_않는다() {
        assertThatThrownBy(() -> new SpringApplicationBuilder(BoardApplication.class)
                .web(WebApplicationType.NONE)
                .run("--spring.datasource.url=jdbc:h2:mem:broken",
                        "--spring.flyway.locations=classpath:db/broken"))
                .hasStackTraceContaining("Flyway");
    }
}
