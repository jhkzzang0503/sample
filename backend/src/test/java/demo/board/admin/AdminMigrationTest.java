package demo.board.admin;

import static org.assertj.core.api.Assertions.assertThat;

import java.nio.file.Path;
import java.util.List;
import java.util.Map;
import org.flywaydb.core.Flyway;
import org.junit.jupiter.api.Test;
import org.junit.jupiter.api.io.TempDir;
import org.springframework.jdbc.core.JdbcTemplate;
import org.springframework.jdbc.datasource.DriverManagerDataSource;

/** V14 (#1128) — 신고가 든 V13 DB 가 올라가고, 옛 신고에 내용 사본이 채워지며, 글 · 댓글이 지워져도 신고가 남는다. 임시 폴더의 파일 DB 로 한다. */
class AdminMigrationTest {

    @TempDir
    Path dir;

    private Flyway flyway(String url, String target) {
        var b = Flyway.configure().dataSource(url, "sa", "").locations("classpath:db/migration");
        return (target == null ? b : b.target(target)).load();
    }

    @Test
    void 신고가_든_V13_DB_가_V14_로_올라가고_옛_신고에_사본이_채워진다() {
        String url = "jdbc:h2:file:" + dir.resolve("mig");
        flyway(url, "13").migrate();
        JdbcTemplate jdbc = new JdbcTemplate(new DriverManagerDataSource(url, "sa", ""));
        jdbc.update("insert into member (login_id, nickname, password_hash, created_at) values ('mw000001', '쓴이', 'x', current_timestamp)");
        jdbc.update("insert into member (login_id, nickname, password_hash, created_at) values ('mr000001', '신고', 'x', current_timestamp)");
        long w = jdbc.queryForObject("select id from member where login_id = 'mw000001'", Long.class);
        long r = jdbc.queryForObject("select id from member where login_id = 'mr000001'", Long.class);
        long board = jdbc.queryForObject("select min(id) from board", Long.class);
        jdbc.update("insert into post (title, content, member_id, board_id, created_at) values ('옛 제목', '옛 내용', ?, ?, current_timestamp)", w, board);
        long p = jdbc.queryForObject("select id from post", Long.class);
        jdbc.update("insert into post_comment (post_id, member_id, content, created_at) values (?, ?, '옛 댓글', current_timestamp)", p, w);
        long c = jdbc.queryForObject("select id from post_comment", Long.class);
        jdbc.update("insert into report (reporter_id, post_id, reason) values (?, ?, 'AD')", r, p);
        jdbc.update("insert into report (reporter_id, comment_id, reason) values (?, ?, 'ETC')", r, c);

        flyway(url, null).migrate();

        List<Map<String, Object>> rows = jdbc.queryForList("select * from report order by id");
        assertThat(rows).hasSize(2);
        assertThat(rows.get(0)).containsEntry("TARGET_KIND", "POST").containsEntry("TARGET_TITLE", "옛 제목")
                .containsEntry("TARGET_CONTENT", "옛 내용").containsEntry("TARGET_AUTHOR", "쓴이").containsEntry("STATUS", "WAIT");
        assertThat(rows.get(1)).containsEntry("TARGET_KIND", "COMMENT").containsEntry("TARGET_TITLE", "옛 제목")
                .containsEntry("TARGET_CONTENT", "옛 댓글").containsEntry("TARGET_AUTHOR", "쓴이");
        assertThat(jdbc.queryForObject("select count(*) from admin_action", Integer.class)).isZero();
        assertThat(jdbc.queryForObject("select hidden from post", Boolean.class)).isFalse();
        assertThat(jdbc.queryForObject("select suspended from member where id = ?", Boolean.class, w)).isFalse();

        // 글을 지워도(댓글은 함께 지워진다) 신고와 사본은 남고 대상 칸만 빈다
        jdbc.update("delete from post where id = ?", p);
        rows = jdbc.queryForList("select * from report order by id");
        assertThat(rows).hasSize(2);
        assertThat(rows.get(0).get("POST_ID")).isNull();
        assertThat(rows.get(0)).containsEntry("TARGET_TITLE", "옛 제목");
        assertThat(rows.get(1).get("COMMENT_ID")).isNull();
        assertThat(rows.get(1)).containsEntry("TARGET_CONTENT", "옛 댓글");
    }
}
