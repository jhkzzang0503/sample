package demo.board;

import static org.assertj.core.api.Assertions.assertThat;
import static org.assertj.core.api.Assertions.assertThatThrownBy;

import demo.board.comment.CommentRepository;
import demo.board.member.Member;
import demo.board.member.MemberRepository;
import demo.board.post.BoardRepository;
import demo.board.post.Post;
import demo.board.post.PostLikeRepository;
import demo.board.post.PostRepository;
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
    void 기본_게시판_넷에_한_줄_소개가_채워진다() {
        try (ConfigurableApplicationContext ctx = 띄우기(파일_DB_주소())) {
            List<String> intros = ctx.getBean(JdbcTemplate.class)
                    .queryForList("SELECT intro FROM board ORDER BY id", String.class);
            assertThat(intros).containsExactly("편하게 이야기해요", "모르는 건 물어보면 돼요", "알면 도움 되는 걸 나눠요", "꼭 알아야 할 소식이에요");
        }
    }

    @Test
    void V8_이_사진_표와_프로필_사진_칸을_만들고_글이_지워지면_사진_행도_지워진다() {
        try (ConfigurableApplicationContext ctx = 띄우기(파일_DB_주소())) {
            JdbcTemplate jdbc = ctx.getBean(JdbcTemplate.class);
            assertThat(jdbc.queryForObject("SELECT COUNT(*) FROM image", Integer.class)).isZero();
            assertThat(jdbc.queryForObject("SELECT COUNT(*) FROM information_schema.columns WHERE table_name = 'MEMBER' AND column_name = 'PHOTO_NAME'", Integer.class)).isEqualTo(1);
            jdbc.update("INSERT INTO member (login_id, nickname, password_hash, created_at) VALUES ('mig01', '마이그', 'x', CURRENT_TIMESTAMP)");
            Long m = jdbc.queryForObject("SELECT id FROM member WHERE login_id = 'mig01'", Long.class);
            jdbc.update("INSERT INTO post (title, content, member_id, board_id, created_at) VALUES ('t', 'c', ?, (SELECT MIN(id) FROM board), CURRENT_TIMESTAMP)", m);
            Long p = jdbc.queryForObject("SELECT id FROM post", Long.class);
            jdbc.update("INSERT INTO image (owner_id, stored_name, content_type, byte_size, kind, post_id, created_at) VALUES (?, 'a.png', 'image/png', 1, 'POST', ?, CURRENT_TIMESTAMP)", m, p);
            jdbc.update("DELETE FROM post WHERE id = ?", p);
            assertThat(jdbc.queryForObject("SELECT COUNT(*) FROM image", Integer.class)).isZero();
        }
    }

    @Test
    void V8_공감이_있는_DB_에_V10_을_적용하면_공감은_그대로_공감_종류로_남고_세_가지_밖은_거부() {
        // V8 까지 적용해 회원 · 글 · 공감을 넣고, 이어서 끝까지 올린다 (#1121)
        try (ConfigurableApplicationContext ctx = 띄우기(파일_DB_주소(), "--spring.flyway.target=8",
                "--spring.jpa.hibernate.ddl-auto=none")) {
            JdbcTemplate jdbc = ctx.getBean(JdbcTemplate.class);
            jdbc.update("INSERT INTO member (login_id, nickname, password_hash, created_at, bio) VALUES ('v8user', '브이에잇', '해시', CURRENT_TIMESTAMP, '')");
            jdbc.update("INSERT INTO post (title, content, member_id, board_id, created_at) "
                    + "SELECT 'V8 글', '내용', m.id, b.id, CURRENT_TIMESTAMP FROM member m, board b WHERE b.name = '질문'");
            jdbc.update("INSERT INTO post_like (post_id, member_id) SELECT p.id, p.member_id FROM post p");
        }
        try (ConfigurableApplicationContext ctx = 띄우기(파일_DB_주소())) {
            JdbcTemplate jdbc = ctx.getBean(JdbcTemplate.class);
            assertThat(jdbc.queryForList("SELECT kind FROM post_like", String.class)).containsExactly("LIKE");
            assertThatThrownBy(() -> jdbc.update("UPDATE post_like SET kind = 'ANGRY'")).isInstanceOf(Exception.class);
        }
    }

    @Test
    void 공지만_관리자만_쓰기로_표시되고_숨긴_게시판은_없다() {
        try (ConfigurableApplicationContext ctx = 띄우기(파일_DB_주소())) {
            List<String> adminOnly = ctx.getBean(JdbcTemplate.class)
                    .queryForList("SELECT name FROM board WHERE admin_only = TRUE", String.class);
            assertThat(adminOnly).containsExactly("공지");
            assertThat(ctx.getBean(JdbcTemplate.class)
                    .queryForObject("SELECT COUNT(*) FROM board WHERE hidden = TRUE", Integer.class)).isZero();
        }
    }

    @Test
    void V2_DB_의_글은_V4_를_적용하면_자유_게시판으로_옮겨진다() {
        try (ConfigurableApplicationContext ctx = 띄우기(파일_DB_주소(), "--spring.flyway.target=2",
                "--spring.jpa.hibernate.ddl-auto=none")) {
            JdbcTemplate jdbc = ctx.getBean(JdbcTemplate.class);
            jdbc.update("INSERT INTO member (login_id, nickname, password_hash, created_at) VALUES ('old01', '옛회원', '해시', CURRENT_TIMESTAMP)");
            jdbc.update("INSERT INTO post (title, content, member_id, created_at) SELECT 'V2 글', '내용', id, CURRENT_TIMESTAMP FROM member");
        }
        try (ConfigurableApplicationContext ctx = 띄우기(파일_DB_주소())) {
            assertThat(ctx.getBean(JdbcTemplate.class).queryForObject(
                    "SELECT b.name FROM post p JOIN board b ON b.id = p.board_id WHERE p.title = 'V2 글'", String.class))
                    .isEqualTo("자유");
        }
    }

    @Test
    void 서버를_껐다_켜도_글이_남아_있다() {
        try (ConfigurableApplicationContext ctx = 띄우기(파일_DB_주소())) {
            Member m = ctx.getBean(MemberRepository.class).save(new Member("restart1", "재기동", "해시"));
            ctx.getBean(PostRepository.class).save(new Post(ctx.getBean(BoardRepository.class).findAll().get(0), "재기동 시험", "내용", m));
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
    void 회원이_있는_V2_DB_에_V3_를_적용하면_기존_회원의_소개는_빈_글이다() {
        // V2 까지만 적용해 회원을 넣고, 이어서 V3 까지 올린다
        try (ConfigurableApplicationContext ctx = 띄우기(파일_DB_주소(), "--spring.flyway.target=2",
                "--spring.jpa.hibernate.ddl-auto=none")) {
            ctx.getBean(JdbcTemplate.class).update("INSERT INTO member (login_id, nickname, password_hash, created_at) "
                    + "VALUES ('old0001', '옛회원', '해시', CURRENT_TIMESTAMP)");
        }
        try (ConfigurableApplicationContext ctx = 띄우기(파일_DB_주소())) {
            MemberRepository members = ctx.getBean(MemberRepository.class);
            // 기존 회원은 그대로 있고 소개는 빈 글
            Member old = members.findByLoginId("old0001").orElseThrow();
            assertThat(old.getNickname()).isEqualTo("옛회원");
            assertThat(old.getBio()).isEmpty();
            // 이모지 60자(UTF-16 120 단위)도 들어가는 칸 — 서버가 60자(코드포인트)로 막는다
            old.updateProfile("옛회원", "😀".repeat(60));
            members.saveAndFlush(old);
            assertThat(members.findById(old.getId()).orElseThrow().getBio()).isEqualTo("😀".repeat(60));
        }
    }

    @Test
    void 옛_글이_있는_V1_DB_에_V2_를_적용하면_글이_비워지고_회원_표가_생긴다() {
        // V1 까지만 적용해 옛 글을 넣고(연습용 · 작성자 이름 직접 입력), V2 까지 올린다
        try (ConfigurableApplicationContext ctx = 띄우기(파일_DB_주소(), "--spring.flyway.target=1",
                "--spring.jpa.hibernate.ddl-auto=none")) {
            ctx.getBean(JdbcTemplate.class).update(
                    "INSERT INTO post (title, content, author, created_at) VALUES ('옛 글', '내용', '옛 작성자', CURRENT_TIMESTAMP)");
        }
        try (ConfigurableApplicationContext ctx = 띄우기(파일_DB_주소())) {
            JdbcTemplate jdbc = ctx.getBean(JdbcTemplate.class);
            assertThat(jdbc.queryForObject("SELECT COUNT(*) FROM post", Integer.class)).isZero();
            assertThat(jdbc.queryForObject("SELECT COUNT(*) FROM member", Integer.class)).isZero();
            // 게시판 기본 4개는 그대로
            assertThat(jdbc.queryForObject("SELECT COUNT(*) FROM board", Integer.class)).isEqualTo(4);
            // 새 글은 회원과 이어지고 author 칸은 없다
            assertThat(jdbc.queryForList(
                    "SELECT column_name FROM information_schema.columns WHERE table_name = 'POST'", String.class))
                    .contains("MEMBER_ID").doesNotContain("AUTHOR");
        }
    }

    @Test
    void 접속_기본값은_비밀번호가_비고_H2_콘솔은_꺼져_있고_ddl_auto_로_만들지_않는다() {
        try (ConfigurableApplicationContext ctx = 띄우기(파일_DB_주소())) {
            Environment env = ctx.getEnvironment();
            assertThat(env.getProperty("spring.datasource.password")).isEmpty();
            assertThat(env.getProperty("spring.h2.console.enabled", Boolean.class)).isFalse();
            assertThat(env.getProperty("spring.jpa.hibernate.ddl-auto")).isEqualTo("validate");
            assertThat(env.getProperty("server.servlet.session.timeout")).isEqualTo("30m");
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

    @Test
    void 글이_있는_V4_DB_에_V5_를_적용하면_글은_그대로_조회_수는_0() {
        // V4 까지 적용해 회원 · 글을 넣고, 이어서 V5 까지 올린다 (#1115)
        try (ConfigurableApplicationContext ctx = 띄우기(파일_DB_주소(), "--spring.flyway.target=4",
                "--spring.jpa.hibernate.ddl-auto=none")) {
            JdbcTemplate jdbc = ctx.getBean(JdbcTemplate.class);
            jdbc.update("INSERT INTO member (login_id, nickname, password_hash, created_at, bio) VALUES ('v4user', '브이넷', '해시', CURRENT_TIMESTAMP, '')");
            jdbc.update("INSERT INTO post (title, content, member_id, board_id, created_at) "
                    + "SELECT 'V4 글', '내용', m.id, b.id, CURRENT_TIMESTAMP FROM member m, board b WHERE b.name = '질문'");
        }
        try (ConfigurableApplicationContext ctx = 띄우기(파일_DB_주소())) {
            Post p = ctx.getBean(PostRepository.class).findAll().stream()
                    .filter(x -> x.getTitle().equals("V4 글")).findFirst().orElseThrow();
            assertThat(p.getViewCount()).isZero();
            assertThat(p.getBoardName()).isEqualTo("질문");
        }
    }

    @Test
    void 글이_있는_V5_DB_에_V6_를_적용하면_글은_그대로_공감은_0() {
        // V5 까지 적용해 회원 · 글을 넣고, 이어서 V6 까지 올린다 (#1116)
        try (ConfigurableApplicationContext ctx = 띄우기(파일_DB_주소(), "--spring.flyway.target=5",
                "--spring.jpa.hibernate.ddl-auto=none")) {
            JdbcTemplate jdbc = ctx.getBean(JdbcTemplate.class);
            jdbc.update("INSERT INTO member (login_id, nickname, password_hash, created_at, bio) VALUES ('v5user', '브이파이브', '해시', CURRENT_TIMESTAMP, '')");
            jdbc.update("INSERT INTO post (title, content, member_id, board_id, created_at) "
                    + "SELECT 'V5 글', '내용', m.id, b.id, CURRENT_TIMESTAMP FROM member m, board b WHERE b.name = '질문'");
        }
        try (ConfigurableApplicationContext ctx = 띄우기(파일_DB_주소())) {
            Post p = ctx.getBean(PostRepository.class).findAll().stream()
                    .filter(x -> x.getTitle().equals("V5 글")).findFirst().orElseThrow();
            assertThat(p.getLikeCount()).isZero();
            assertThat(ctx.getBean(PostLikeRepository.class).count()).isZero();
        }
    }

    @Test
    void 글이_있는_V6_DB_에_V7_을_적용하면_글은_그대로_해결_아님_댓글은_0() {
        // V6 까지 적용해 회원 · 글을 넣고, 이어서 V7 까지 올린다 (#1117)
        try (ConfigurableApplicationContext ctx = 띄우기(파일_DB_주소(), "--spring.flyway.target=6",
                "--spring.jpa.hibernate.ddl-auto=none")) {
            JdbcTemplate jdbc = ctx.getBean(JdbcTemplate.class);
            jdbc.update("INSERT INTO member (login_id, nickname, password_hash, created_at, bio) VALUES ('v6user', '브이식스', '해시', CURRENT_TIMESTAMP, '')");
            jdbc.update("INSERT INTO post (title, content, member_id, board_id, created_at) "
                    + "SELECT 'V6 글', '내용', m.id, b.id, CURRENT_TIMESTAMP FROM member m, board b WHERE b.name = '질문'");
        }
        try (ConfigurableApplicationContext ctx = 띄우기(파일_DB_주소())) {
            Post p = ctx.getBean(PostRepository.class).findAll().stream()
                    .filter(x -> x.getTitle().equals("V6 글")).findFirst().orElseThrow();
            assertThat(p.isSolved()).isFalse();
            assertThat(p.getCommentCount()).isZero();
            assertThat(p.getAnswerCount()).isZero();
            assertThat(ctx.getBean(CommentRepository.class).count()).isZero();
        }
    }
    @Test
    void 글이_있는_V5_DB_에_V6_V7_V8_이_차례로_적용되어도_글은_그대로다() {
        // V5 까지 적용해 회원 · 글을 넣고, 이어서 끝까지(V6 공감 · V7 댓글 · V8 사진) 올린다 (#1118)
        try (ConfigurableApplicationContext ctx = 띄우기(파일_DB_주소(), "--spring.flyway.target=5",
                "--spring.jpa.hibernate.ddl-auto=none")) {
            JdbcTemplate jdbc = ctx.getBean(JdbcTemplate.class);
            jdbc.update("INSERT INTO member (login_id, nickname, password_hash, created_at, bio) VALUES ('v5user', '브이파이브', '해시', CURRENT_TIMESTAMP, '')");
            jdbc.update("INSERT INTO post (title, content, member_id, board_id, created_at) "
                    + "SELECT 'V5 끝까지 글', '내용', m.id, b.id, CURRENT_TIMESTAMP FROM member m, board b WHERE b.name = '질문'");
        }
        try (ConfigurableApplicationContext ctx = 띄우기(파일_DB_주소())) {
            JdbcTemplate jdbc = ctx.getBean(JdbcTemplate.class);
            assertThat(jdbc.queryForList("SELECT \"version\" FROM \"flyway_schema_history\" WHERE \"success\" = TRUE AND \"version\" IS NOT NULL ORDER BY \"installed_rank\"", String.class))
                    .containsSubsequence("5", "6", "7", "8");
            Post p = ctx.getBean(PostRepository.class).findAll().stream()
                    .filter(x -> x.getTitle().equals("V5 끝까지 글")).findFirst().orElseThrow();
            assertThat(p.getLikeCount()).isZero();
            assertThat(p.getCommentCount()).isZero();
            assertThat(p.getImageCount()).isZero();
            assertThat(p.getAuthorPhoto()).isNull();
        }
    }
    @Test
    void V9_가_댓글_공감_표를_만들고_글이_있는_V8_DB_는_그대로이며_댓글이_지워지면_공감도_지워진다() {
        // V8 까지 적용해 회원 · 글 · 댓글을 넣고, 이어서 끝까지(V9 댓글 공감) 올린다 (#1119)
        try (ConfigurableApplicationContext ctx = 띄우기(파일_DB_주소(), "--spring.flyway.target=8",
                "--spring.jpa.hibernate.ddl-auto=none")) {
            JdbcTemplate jdbc = ctx.getBean(JdbcTemplate.class);
            jdbc.update("INSERT INTO member (login_id, nickname, password_hash, created_at, bio) VALUES ('v8user', '브이에잇', '해시', CURRENT_TIMESTAMP, '')");
            jdbc.update("INSERT INTO post (title, content, member_id, board_id, created_at) "
                    + "SELECT 'V8 글', '내용', m.id, b.id, CURRENT_TIMESTAMP FROM member m, board b WHERE b.name = '질문'");
            jdbc.update("INSERT INTO post_comment (post_id, member_id, content, created_at) SELECT p.id, p.member_id, '댓글', CURRENT_TIMESTAMP FROM post p");
        }
        try (ConfigurableApplicationContext ctx = 띄우기(파일_DB_주소())) {
            JdbcTemplate jdbc = ctx.getBean(JdbcTemplate.class);
            assertThat(jdbc.queryForObject("SELECT COUNT(*) FROM comment_like", Integer.class)).isZero();
            assertThat(jdbc.queryForObject("SELECT COUNT(*) FROM post_comment", Integer.class)).isEqualTo(1);
            jdbc.update("INSERT INTO comment_like (comment_id, member_id) SELECT c.id, c.member_id FROM post_comment c");
            assertThat(jdbc.queryForObject("SELECT COUNT(*) FROM comment_like", Integer.class)).isEqualTo(1);
            jdbc.update("DELETE FROM post");
            assertThat(jdbc.queryForObject("SELECT COUNT(*) FROM comment_like", Integer.class)).isZero();
        }
    }

    @Test
    void 글과_댓글이_있는_V8_DB_에_V11_알림_표를_적용해도_그대로이고_같은_알림은_한_번만_들어가며_글을_지우면_알림도_지워진다() {
        // V8 까지 적용해 회원 · 글 · 댓글을 넣고, 이어서 끝까지 올린다 — V9 · V10 은 같은 시기 다른 이슈의 번호라 없어도 된다 (#1120)
        try (ConfigurableApplicationContext ctx = 띄우기(파일_DB_주소(), "--spring.flyway.target=8",
                "--spring.jpa.hibernate.ddl-auto=none")) {
            JdbcTemplate jdbc = ctx.getBean(JdbcTemplate.class);
            jdbc.update("INSERT INTO member (login_id, nickname, password_hash, created_at, bio) VALUES ('v8user', '브이에잇', '해시', CURRENT_TIMESTAMP, '')");
            jdbc.update("INSERT INTO post (title, content, member_id, board_id, created_at) "
                    + "SELECT 'V8 글', '내용', m.id, b.id, CURRENT_TIMESTAMP FROM member m, board b WHERE b.name = '자유'");
            jdbc.update("INSERT INTO post_comment (post_id, member_id, content, created_at) SELECT p.id, p.member_id, '댓글', CURRENT_TIMESTAMP FROM post p");
        }
        try (ConfigurableApplicationContext ctx = 띄우기(파일_DB_주소())) {
            JdbcTemplate jdbc = ctx.getBean(JdbcTemplate.class);
            assertThat(jdbc.queryForList("SELECT \"version\" FROM \"flyway_schema_history\" WHERE \"success\" = TRUE AND \"version\" IS NOT NULL ORDER BY \"installed_rank\"", String.class))
                    .containsSubsequence("8", "11");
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
    }
}
