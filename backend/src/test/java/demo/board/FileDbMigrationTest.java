package demo.board;

import static org.assertj.core.api.Assertions.assertThat;
import static org.assertj.core.api.Assertions.assertThatThrownBy;

import demo.board.member.Member;
import demo.board.member.MemberRepository;
import demo.board.post.BoardRepository;
import demo.board.post.Post;
import demo.board.post.PostRepository;
import java.sql.Connection;
import java.sql.DriverManager;
import java.sql.ResultSet;
import java.sql.Statement;
import java.time.Instant;
import java.util.List;
import java.util.TimeZone;
import org.flywaydb.core.Flyway;
import org.junit.jupiter.api.Test;
import org.springframework.boot.WebApplicationType;
import org.springframework.boot.builder.SpringApplicationBuilder;
import org.springframework.context.ConfigurableApplicationContext;
import org.springframework.core.env.Environment;
import org.springframework.jdbc.core.JdbcTemplate;
import org.springframework.jdbc.datasource.DriverManagerDataSource;

/**
 * DB 변경 파일(마이그레이션) · 설정 값 시험 (#1069 · PostgreSQL 로 다시 씀 #1299). 시험마다 시험용 PostgreSQL 의 새 데이터베이스를 쓴다.
 * 「지금 코드가 그 DB 로 뜬다」는 끝까지 올린 DB 에서 한 번만 스프링을 띄워 보고, 옛 판에서 올리는 시험은 스프링 없이 Flyway 와 SQL 로 본다.
 */
class FileDbMigrationTest {

    private final String url = PgTestServer.get().newDatabase();
    private final JdbcTemplate jdbc = new JdbcTemplate(new DriverManagerDataSource(url, PgTestServer.USER, ""));

    /** 서버(웹 없이)를 이 시험의 DB 로 띄운다. 호출한 쪽이 close 한다. */
    private ConfigurableApplicationContext 띄우기(String... args) {
        String[] all = new String[args.length + 1];
        all[0] = "--spring.datasource.url=" + url;
        System.arraycopy(args, 0, all, 1, args.length);
        return new SpringApplicationBuilder(BoardApplication.class)
                .web(WebApplicationType.NONE)
                .run(all);
    }

    /** 스프링 없이 DB 변경 파일을 target 판까지(null 이면 끝까지) 적용한다. */
    private void 올리기(String target) {
        var conf = Flyway.configure().dataSource(url, PgTestServer.USER, "").locations("classpath:db/migration");
        (target == null ? conf : conf.target(target)).load().migrate();
    }

    private List<String> 적용된_판() {
        return jdbc.queryForList("SELECT \"version\" FROM \"flyway_schema_history\" WHERE \"success\" = TRUE AND \"version\" IS NOT NULL ORDER BY \"installed_rank\"", String.class);
    }

    private void 회원(String loginId) {
        jdbc.update("INSERT INTO member (login_id, nickname, password_hash, created_at, bio) VALUES (?, ?, '해시', CURRENT_TIMESTAMP, '')", loginId, loginId);
    }

    private void 글(String title, String board) {
        jdbc.update("INSERT INTO post (title, content, member_id, board_id, created_at) "
                + "SELECT ?, '내용', m.id, b.id, CURRENT_TIMESTAMP FROM member m, board b WHERE b.name = ?", title, board);
    }

    @Test
    void 빈_DB_에_V1_부터_끝까지_적용되고_validate_로_뜨며_다시_띄워도_그대로다() {
        try (ConfigurableApplicationContext ctx = 띄우기()) {
            // 빈 DB 에 처음부터 끝까지 — 서버가 떴다는 것이 validate 통과다
            assertThat(적용된_판()).containsExactly("1", "2", "3", "4", "5", "6", "7", "8", "9", "10", "11", "12", "13", "14", "15", "16");
            // 게시판 기본 4개와 한 줄 소개 · 공지만 관리자만 쓰기 · 숨긴 게시판 없음
            assertThat(jdbc.queryForList("SELECT name FROM board ORDER BY id", String.class)).containsExactly("자유", "질문", "정보", "공지");
            assertThat(jdbc.queryForList("SELECT intro FROM board ORDER BY id", String.class))
                    .containsExactly("편하게 이야기해요", "모르는 건 물어보면 돼요", "알면 도움 되는 걸 나눠요", "꼭 알아야 할 소식이에요");
            assertThat(jdbc.queryForList("SELECT name FROM board WHERE admin_only = TRUE", String.class)).containsExactly("공지");
            assertThat(jdbc.queryForObject("SELECT COUNT(*) FROM board WHERE hidden = TRUE", Integer.class)).isZero();

            // 접속 기본값은 비밀번호가 비고 ddl-auto 로 만들지 않는다 · 잠금 대기는 5초에서 끊긴다
            Environment env = ctx.getEnvironment();
            assertThat(env.getProperty("spring.datasource.password")).isEmpty();
            assertThat(env.getProperty("spring.jpa.hibernate.ddl-auto")).isEqualTo("validate");
            assertThat(env.getProperty("server.servlet.session.timeout")).isEqualTo("30m");
            assertThat(ctx.getBean(JdbcTemplate.class).queryForObject("SHOW lock_timeout", String.class)).isEqualTo("5s");

            Member m = ctx.getBean(MemberRepository.class).save(new Member("restart1", "재기동", "해시"));
            // 이모지 60자(UTF-16 120 단위)도 들어가는 칸 — 서버가 60자(코드포인트)로 막는다
            m.updateProfile("재기동", "😀".repeat(60));
            ctx.getBean(MemberRepository.class).saveAndFlush(m);
            ctx.getBean(PostRepository.class).save(new Post(ctx.getBean(BoardRepository.class).findAll().get(0), "재기동 시험", "내용", m));
        }

        try (ConfigurableApplicationContext ctx = 띄우기()) {
            // 서버를 껐다 켜도 글이 남아 있다
            assertThat(ctx.getBean(PostRepository.class).findAll().stream().map(Post::getTitle).toList()).contains("재기동 시험");
            assertThat(ctx.getBean(MemberRepository.class).findByLoginId("restart1").orElseThrow().getBio()).isEqualTo("😀".repeat(60));
            // 다시 띄워도 시드가 두 번 들어가지 않고 DB 변경 파일도 다시 적용되지 않는다
            assertThat(jdbc.queryForObject("SELECT COUNT(*) FROM board", Integer.class)).isEqualTo(4);
            assertThat(적용된_판()).hasSize(16);
        }
    }

    @Test
    void 실행_라이브러리에_H2_가_없다() {
        assertThatThrownBy(() -> Class.forName("org.h2.Driver")).isInstanceOf(ClassNotFoundException.class);
    }

    @Test
    void 마이그레이션_적용이_실패하면_서버가_기동하지_않는다() {
        assertThatThrownBy(() -> 띄우기("--spring.flyway.locations=classpath:db/broken"))
                .hasStackTraceContaining("Flyway");
    }

    @Test
    void 마이그레이션_위치가_없으면_서버가_기동하지_않는다() {
        assertThatThrownBy(() -> 띄우기("--spring.flyway.locations=classpath:db/none"))
                .hasStackTraceContaining("db/none");
    }

    @Test
    void V8_이_사진_표와_프로필_사진_칸을_만들고_글이_지워지면_사진_행도_지워진다() {
        올리기(null);
        assertThat(jdbc.queryForObject("SELECT COUNT(*) FROM image", Integer.class)).isZero();
        assertThat(jdbc.queryForObject("SELECT COUNT(*) FROM information_schema.columns WHERE table_name = 'member' AND column_name = 'photo_name'", Integer.class)).isEqualTo(1);
        회원("mig01");
        글("t", "자유");
        Long m = jdbc.queryForObject("SELECT id FROM member", Long.class);
        Long p = jdbc.queryForObject("SELECT id FROM post", Long.class);
        jdbc.update("INSERT INTO image (owner_id, stored_name, content_type, byte_size, kind, post_id, created_at) VALUES (?, 'a.png', 'image/png', 1, 'POST', ?, CURRENT_TIMESTAMP)", m, p);
        jdbc.update("DELETE FROM post WHERE id = ?", p);
        assertThat(jdbc.queryForObject("SELECT COUNT(*) FROM image", Integer.class)).isZero();
    }

    @Test
    void 옛_글이_있는_V1_DB_에_V2_를_적용하면_글이_비워지고_회원_표가_생긴다() {
        // V1 까지만 적용해 옛 글을 넣고(연습용 · 작성자 이름 직접 입력), 끝까지 올린다
        올리기("1");
        jdbc.update("INSERT INTO post (title, content, author, created_at) VALUES ('옛 글', '내용', '옛 작성자', CURRENT_TIMESTAMP)");
        올리기(null);
        assertThat(jdbc.queryForObject("SELECT COUNT(*) FROM post", Integer.class)).isZero();
        assertThat(jdbc.queryForObject("SELECT COUNT(*) FROM member", Integer.class)).isZero();
        // 게시판 기본 4개는 그대로
        assertThat(jdbc.queryForObject("SELECT COUNT(*) FROM board", Integer.class)).isEqualTo(4);
        // 새 글은 회원과 이어지고 author 칸은 없다
        assertThat(jdbc.queryForList("SELECT column_name FROM information_schema.columns WHERE table_name = 'post'", String.class))
                .contains("member_id").doesNotContain("author");
    }

    @Test
    void 회원이_있는_V2_DB_에_V3_를_적용하면_기존_회원의_소개는_빈_글이다() {
        올리기("2");
        jdbc.update("INSERT INTO member (login_id, nickname, password_hash, created_at) VALUES ('old0001', '옛회원', '해시', CURRENT_TIMESTAMP)");
        올리기(null);
        // 기존 회원은 그대로 있고 소개는 빈 글
        assertThat(jdbc.queryForObject("SELECT nickname FROM member WHERE login_id = 'old0001'", String.class)).isEqualTo("옛회원");
        assertThat(jdbc.queryForObject("SELECT bio FROM member WHERE login_id = 'old0001'", String.class)).isEmpty();
    }

    @Test
    void V2_DB_의_글은_V4_를_적용하면_자유_게시판으로_옮겨진다() {
        올리기("2");
        jdbc.update("INSERT INTO member (login_id, nickname, password_hash, created_at) VALUES ('old01', '옛회원', '해시', CURRENT_TIMESTAMP)");
        jdbc.update("INSERT INTO post (title, content, member_id, created_at) SELECT 'V2 글', '내용', id, CURRENT_TIMESTAMP FROM member");
        올리기(null);
        assertThat(jdbc.queryForObject("SELECT b.name FROM post p JOIN board b ON b.id = p.board_id WHERE p.title = 'V2 글'", String.class))
                .isEqualTo("자유");
    }

    @Test
    void 글이_있는_V4_DB_에_V5_를_적용하면_글은_그대로_조회_수는_0() {
        // V4 까지 적용해 회원 · 글을 넣고, 끝까지 올린다 (#1115)
        올리기("4");
        회원("v4user");
        글("V4 글", "질문");
        올리기(null);
        assertThat(jdbc.queryForObject("SELECT view_count FROM post WHERE title = 'V4 글'", Long.class)).isZero();
        assertThat(jdbc.queryForObject("SELECT b.name FROM post p JOIN board b ON b.id = p.board_id WHERE p.title = 'V4 글'", String.class))
                .isEqualTo("질문");
    }

    @Test
    void 글이_있는_V5_DB_에_V6_를_적용하면_글은_그대로_공감은_0() {
        // V5 까지 적용해 회원 · 글을 넣고, 끝까지 올린다 (#1116)
        올리기("5");
        회원("v5user");
        글("V5 글", "질문");
        올리기(null);
        assertThat(jdbc.queryForObject("SELECT COUNT(*) FROM post WHERE title = 'V5 글'", Integer.class)).isEqualTo(1);
        assertThat(jdbc.queryForObject("SELECT COUNT(*) FROM post_like", Integer.class)).isZero();
    }

    @Test
    void 글이_있는_V6_DB_에_V7_을_적용하면_글은_그대로_해결_아님_댓글은_0() {
        // V6 까지 적용해 회원 · 글을 넣고, 끝까지 올린다 (#1117)
        올리기("6");
        회원("v6user");
        글("V6 글", "질문");
        올리기(null);
        assertThat(jdbc.queryForObject("SELECT solved FROM post WHERE title = 'V6 글'", Boolean.class)).isFalse();
        assertThat(jdbc.queryForObject("SELECT COUNT(*) FROM post_comment", Integer.class)).isZero();
    }

    @Test
    void 글이_있는_V5_DB_에_V6_V7_V8_이_차례로_적용되어도_글은_그대로다() {
        // V5 까지 적용해 회원 · 글을 넣고, 끝까지(V6 공감 · V7 댓글 · V8 사진) 올린다 (#1118)
        올리기("5");
        회원("v5user");
        글("V5 끝까지 글", "질문");
        올리기(null);
        assertThat(적용된_판()).containsSubsequence("5", "6", "7", "8");
        assertThat(jdbc.queryForObject("SELECT COUNT(*) FROM post WHERE title = 'V5 끝까지 글'", Integer.class)).isEqualTo(1);
        assertThat(jdbc.queryForObject("SELECT COUNT(*) FROM post_like", Integer.class)).isZero();
        assertThat(jdbc.queryForObject("SELECT COUNT(*) FROM post_comment", Integer.class)).isZero();
        assertThat(jdbc.queryForObject("SELECT COUNT(*) FROM image", Integer.class)).isZero();
        assertThat(jdbc.queryForObject("SELECT photo_name FROM member WHERE login_id = 'v5user'", String.class)).isNull();
    }

    @Test
    void V9_가_댓글_공감_표를_만들고_글이_있는_V8_DB_는_그대로이며_댓글이_지워지면_공감도_지워진다() {
        // V8 까지 적용해 회원 · 글 · 댓글을 넣고, 끝까지(V9 댓글 공감) 올린다 (#1119)
        올리기("8");
        회원("v8user");
        글("V8 글", "질문");
        jdbc.update("INSERT INTO post_comment (post_id, member_id, content, created_at) SELECT p.id, p.member_id, '댓글', CURRENT_TIMESTAMP FROM post p");
        올리기(null);
        assertThat(jdbc.queryForObject("SELECT COUNT(*) FROM comment_like", Integer.class)).isZero();
        assertThat(jdbc.queryForObject("SELECT COUNT(*) FROM post_comment", Integer.class)).isEqualTo(1);
        jdbc.update("INSERT INTO comment_like (comment_id, member_id) SELECT c.id, c.member_id FROM post_comment c");
        assertThat(jdbc.queryForObject("SELECT COUNT(*) FROM comment_like", Integer.class)).isEqualTo(1);
        jdbc.update("DELETE FROM post");
        assertThat(jdbc.queryForObject("SELECT COUNT(*) FROM comment_like", Integer.class)).isZero();
    }

    @Test
    void V8_공감이_있는_DB_에_V10_을_적용하면_공감은_그대로_공감_종류로_남고_세_가지_밖은_거부() {
        // V8 까지 적용해 회원 · 글 · 공감을 넣고, 끝까지 올린다 (#1121)
        올리기("8");
        회원("v8user");
        글("V8 글", "질문");
        jdbc.update("INSERT INTO post_like (post_id, member_id) SELECT p.id, p.member_id FROM post p");
        올리기(null);
        assertThat(jdbc.queryForList("SELECT kind FROM post_like", String.class)).containsExactly("LIKE");
        assertThatThrownBy(() -> jdbc.update("UPDATE post_like SET kind = 'ANGRY'"))
                .isInstanceOf(org.springframework.dao.DataIntegrityViolationException.class);
    }

    @Test
    void 글과_댓글이_있는_V8_DB_에_V11_알림_표를_적용해도_그대로이고_같은_알림은_한_번만_들어가며_글을_지우면_알림도_지워진다() {
        // V8 까지 적용해 회원 · 글 · 댓글을 넣고, 끝까지 올린다 (#1120)
        올리기("8");
        회원("v8user");
        글("V8 글", "자유");
        jdbc.update("INSERT INTO post_comment (post_id, member_id, content, created_at) SELECT p.id, p.member_id, '댓글', CURRENT_TIMESTAMP FROM post p");
        올리기(null);
        assertThat(적용된_판()).containsSubsequence("8", "11");
        assertThat(jdbc.queryForObject("SELECT COUNT(*) FROM notification", Integer.class)).isZero();
        assertThat(jdbc.queryForObject("SELECT COUNT(*) FROM post", Integer.class)).isEqualTo(1);
        jdbc.update("INSERT INTO notification (recipient_id, actor_id, kind, post_id, comment_id, dedupe_key, created_at) "
                + "SELECT p.member_id, p.member_id, 'COMMENT', p.id, c.id, 'K1', CURRENT_TIMESTAMP FROM post p, post_comment c");
        // 같은 일이 두 번 쌓이지 않는다 (유일 키)
        assertThatThrownBy(() -> jdbc.update("INSERT INTO notification (recipient_id, actor_id, kind, post_id, dedupe_key, created_at) "
                + "SELECT p.member_id, p.member_id, 'LIKE', p.id, 'K1', CURRENT_TIMESTAMP FROM post p"))
                .isInstanceOf(org.springframework.dao.DataIntegrityViolationException.class);
        jdbc.update("DELETE FROM post");
        assertThat(jdbc.queryForObject("SELECT COUNT(*) FROM notification", Integer.class)).isZero();
    }

    /** 그 칸에 든 순간(한 줄) — 접속 시간대와 무관하게 1970 년부터의 초로 읽는다. */
    private Instant 순간(String table, String column) {
        return Instant.ofEpochSecond(jdbc.queryForObject("SELECT round(extract(epoch from " + column + "))::bigint FROM " + table, Long.class));
    }

    @Test
    void V16_뒤에는_시각_칸_11개가_모두_시간대_있는_형이고_시간대_없는_시각_칸이_없다() {
        올리기(null);
        List<String> withZone = jdbc.queryForList("SELECT table_name || '.' || column_name FROM information_schema.columns "
                + "WHERE table_schema = 'public' AND data_type = 'timestamp with time zone' AND table_name <> 'flyway_schema_history' ORDER BY 1", String.class);
        assertThat(withZone).containsExactly("admin_action.created_at", "comment_hidden.hidden_at", "image.created_at", "member.created_at",
                "notification.created_at", "notification.read_at", "post.created_at", "post_comment.created_at", "post_save.created_at",
                "report.created_at", "report.handled_at");
        assertThat(jdbc.queryForObject("SELECT COUNT(*) FROM information_schema.columns WHERE table_schema = 'public' "
                + "AND data_type = 'timestamp without time zone' AND table_name <> 'flyway_schema_history'", Integer.class)).isZero();
    }

    @Test
    void V15_까지_서울_시계로_든_시각은_V16_뒤에_같은_순간으로_읽힌다() throws Exception {
        올리기("15");
        회원("tz0001");
        글("옛 글", "자유");
        // 직접 넣은 값 — 서울 시계(서버가 서울 시간대로 고정돼 있었다 · #1243). 서울 0~9시는 UTC 로 전날이다
        jdbc.update("UPDATE post SET created_at = TIMESTAMP '2026-12-27 00:30:00'");
        jdbc.update("UPDATE member SET created_at = TIMESTAMP '2027-01-01 08:59:00'");
        jdbc.update("INSERT INTO post_comment (post_id, member_id, content, created_at) SELECT p.id, p.member_id, '댓글', TIMESTAMP '2026-12-27 23:59:59' FROM post p");
        jdbc.update("INSERT INTO notification (recipient_id, actor_id, kind, post_id, dedupe_key, created_at, read_at) "
                + "SELECT p.member_id, p.member_id, 'LIKE', p.id, 'k1', TIMESTAMP '2026-12-28 00:00:00', TIMESTAMP '2026-12-28 09:00:00' FROM post p");

        // DB 기본값으로 들어가는 칸 — DB 서버의 기본 시간대는 UTC, 서버 PC(접속하는 JVM)는 서울인 경우. 접속 시간대(= JVM 시간대)를 따라 서울 시계로 들어가는지 본다
        jdbc.execute("ALTER DATABASE \"" + jdbc.queryForObject("SELECT current_database()", String.class) + "\" SET timezone TO 'UTC'");
        TimeZone before = TimeZone.getDefault();
        TimeZone.setDefault(TimeZone.getTimeZone("Asia/Seoul"));
        Instant t0 = Instant.now();
        try (Connection c = DriverManager.getConnection(url, PgTestServer.USER, ""); Statement st = c.createStatement()) {
            try (ResultSet rs = st.executeQuery("SHOW TimeZone")) {
                rs.next();
                assertThat(rs.getString(1)).as("접속 시간대는 DB 기본값이 아니라 접속하는 JVM 의 시간대").isEqualTo("Asia/Seoul");
            }
            st.executeUpdate("INSERT INTO post_save (post_id, member_id) SELECT p.id, p.member_id FROM post p");
            st.executeUpdate("INSERT INTO comment_hidden (comment_id) SELECT id FROM post_comment");
            st.executeUpdate("INSERT INTO report (reporter_id, post_id, reason, target_kind) SELECT p.member_id, p.id, 'SPAM', 'POST' FROM post p");
            st.executeUpdate("INSERT INTO admin_action (actor_id, actor_name, action, target_type, target_label) VALUES (1, '관리자', 'HIDE', 'POST', '글 #1')");
            // V16 을 올리는 접속의 시간대는 서울이 아닌 곳으로 둔다 — 서울이면 V16 이 시간대를 밝히지 않아도(USING 을 빼도) 값이 맞게 옮겨져 이 시험이 아무것도 증명하지 못한다
            TimeZone.setDefault(TimeZone.getTimeZone("America/New_York"));
            올리기(null);
        } finally {
            TimeZone.setDefault(before);
        }

        assertThat(순간("post", "created_at")).isEqualTo(Instant.parse("2026-12-26T15:30:00Z"));
        assertThat(순간("member", "created_at")).isEqualTo(Instant.parse("2026-12-31T23:59:00Z"));
        assertThat(순간("post_comment", "created_at")).isEqualTo(Instant.parse("2026-12-27T14:59:59Z"));
        assertThat(순간("notification", "created_at")).isEqualTo(Instant.parse("2026-12-27T15:00:00Z"));
        assertThat(순간("notification", "read_at")).isEqualTo(Instant.parse("2026-12-28T00:00:00Z"));
        // 기본값으로 들어간 줄도 넣은 그 순간이다(9시간 어긋나지 않는다)
        for (String[] t : new String[][] {{"post_save", "created_at"}, {"comment_hidden", "hidden_at"}, {"report", "created_at"}, {"admin_action", "created_at"}}) {
            assertThat(java.time.Duration.between(t0, 순간(t[0], t[1])).abs()).as(t[0]).isLessThan(java.time.Duration.ofMinutes(1));
        }
        // 칸의 형을 바꿔도 시각 칸에 걸린 색인은 남는다
        assertThat(jdbc.queryForList("SELECT indexname FROM pg_indexes WHERE schemaname = 'public' AND indexname IN "
                + "('ix_post_created', 'idx_post_save_member', 'ix_notification_unread', 'idx_admin_action_created') ORDER BY 1", String.class))
                .containsExactly("idx_admin_action_created", "idx_post_save_member", "ix_notification_unread", "ix_post_created");
    }
}
