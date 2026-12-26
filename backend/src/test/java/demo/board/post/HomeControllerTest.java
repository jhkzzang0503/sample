package demo.board.post;

import static org.assertj.core.api.Assertions.assertThat;
import static org.springframework.test.web.servlet.request.MockMvcRequestBuilders.get;
import static org.springframework.test.web.servlet.result.MockMvcResultMatchers.jsonPath;
import static org.springframework.test.web.servlet.result.MockMvcResultMatchers.status;

import demo.board.TestAuth;
import demo.board.comment.Comment;
import demo.board.comment.CommentRepository;
import demo.board.member.Member;
import demo.board.member.MemberPrincipal;
import demo.board.member.MemberRepository;
import java.sql.Timestamp;
import java.time.LocalDateTime;
import org.junit.jupiter.api.BeforeEach;
import org.junit.jupiter.api.Test;
import org.springframework.beans.factory.annotation.Autowired;
import org.springframework.boot.test.context.SpringBootTest;
import org.springframework.jdbc.core.JdbcTemplate;
import org.springframework.test.web.servlet.MockMvc;
import org.springframework.web.context.WebApplicationContext;

/** 홈 화면 (#1122) — 인기 · 최신 · 댓글 많은 글 / 게시판 바로가기 / 공지 / 오늘 · 이번 주 숫자. */
@SpringBootTest
class HomeControllerTest {

    @Autowired WebApplicationContext context;
    @Autowired PostRepository posts;
    @Autowired MemberRepository members;
    @Autowired BoardRepository boards;
    @Autowired CommentRepository comments;
    @Autowired PostLikeRepository likes;
    @Autowired JdbcTemplate jdbc;
    @Autowired jakarta.persistence.EntityManagerFactory emf;

    MockMvc mvc;
    Member me;
    Board 자유;
    Board 질문;
    Board 공지;
    int seq;

    @BeforeEach
    void 비우기() {
        posts.deleteAll();
        members.deleteAll();
        boards.findAll().stream().filter(Board::isHidden).forEach(b -> boards.delete(b));
        자유 = boards.findAll().stream().filter(b -> b.getName().equals("자유")).findFirst().orElseThrow();
        질문 = boards.findAll().stream().filter(b -> b.getName().equals("질문")).findFirst().orElseThrow();
        공지 = boards.findAll().stream().filter(b -> b.isAdminOnly()).findFirst().orElseThrow();
        me = members.save(new Member("viewer1", "보는이", "해시"));
        mvc = TestAuth.loggedIn(context, new MemberPrincipal(me.getId(), me.getLoginId(), me.getNickname()));
    }

    private Member 회원() {
        seq++;
        return members.save(new Member("hm" + seq, "회원" + seq, "해시"));
    }

    private Post 글(Board b, Member by, String title) {
        return posts.save(new Post(b, title, "내용 " + title, by));
    }

    private Post 글(Board b, Member by, String title, LocalDateTime at) {
        Post p = 글(b, by, title);
        jdbc.update("update post set created_at = ? where id = ?", Timestamp.valueOf(at), p.getId());
        return p;
    }

    private void 공감(Post p, int n) {
        for (int i = 0; i < n; i++) likes.save(new PostLike(p.getId(), 회원().getId(), ReactionKind.LIKE));
    }

    private void 댓글(Post p, int n) {
        Member w = 회원();
        for (int i = 0; i < n; i++) comments.save(new Comment(p.getId(), null, w, "댓글"));
    }

    @Test
    void 인기는_최근_7일_공감과_댓글_합이_큰_순이고_5개까지다() throws Exception {
        Member w = 회원();
        Post a = 글(자유, w, "공감 3");
        공감(a, 3);
        Post b = 글(자유, w, "댓글 5");
        댓글(b, 5);
        Post c = 글(질문, w, "공감 1 댓글 1");
        공감(c, 1);
        댓글(c, 1);
        Post d = 글(자유, w, "합 2 나중"); // 합이 같으면 최신이 먼저
        공감(d, 2);
        글(자유, w, "0 점 1");
        글(자유, w, "0 점 2");
        글(자유, w, "0 점 3");
        mvc.perform(get("/api/home/posts")).andExpect(status().isOk())
                .andExpect(jsonPath("$.sort").value("popular"))
                .andExpect(jsonPath("$.posts.length()").value(5))
                .andExpect(jsonPath("$.posts[0].title").value("댓글 5"))
                .andExpect(jsonPath("$.posts[0].commentCount").value(5))
                .andExpect(jsonPath("$.posts[1].title").value("공감 3"))
                .andExpect(jsonPath("$.posts[1].likeCount").value(3))
                .andExpect(jsonPath("$.posts[2].title").value("합 2 나중")) // 합 2: d(id 큼) 가 c(id 작음) 보다 먼저
                .andExpect(jsonPath("$.posts[3].title").value("공감 1 댓글 1"))
                .andExpect(jsonPath("$.posts[4].title").value("0 점 3"));
    }

    @Test
    void 글이_없으면_빈_목록과_0_이고_공지도_없다() throws Exception {
        for (String sort : new String[] {"popular", "latest", "comments"}) {
            mvc.perform(get("/api/home/posts").param("sort", sort)).andExpect(status().isOk())
                    .andExpect(jsonPath("$.posts.length()").value(0));
        }
        mvc.perform(get("/api/home")).andExpect(status().isOk())
                .andExpect(jsonPath("$.notice").doesNotExist())
                .andExpect(jsonPath("$.today.posts").value(0))
                .andExpect(jsonPath("$.week.posts").value(0))
                .andExpect(jsonPath("$.week.comments").value(0))
                .andExpect(jsonPath("$.week.likes").value(0))
                .andExpect(jsonPath("$.boards.length()").value(boards.findByHiddenFalseOrderByIdAsc().size()))
                .andExpect(jsonPath("$.boards[0].count").value(0));
    }

    @Test
    void 숨긴_게시판의_글은_세_정렬_게시판_글_수_공지_오늘_이번_주_숫자에서_모두_빠진다() throws Exception {
        Board 숨김 = boards.save(new Board("숨김판", true, false));
        Post hidden = 글(숨김, me, "숨긴 글");
        공감(hidden, 4);
        댓글(hidden, 4);
        Comment mine = comments.save(new Comment(hidden.getId(), null, me, "숨긴 글에 내 댓글"));
        assertThat(mine.getId()).isNotNull();
        글(자유, 회원(), "보이는 글");
        for (String sort : new String[] {"popular", "latest", "comments"}) {
            mvc.perform(get("/api/home/posts").param("sort", sort)).andExpect(status().isOk())
                    .andExpect(jsonPath("$.posts.length()").value(1))
                    .andExpect(jsonPath("$.posts[0].title").value("보이는 글"));
        }
        mvc.perform(get("/api/home")).andExpect(status().isOk())
                .andExpect(jsonPath("$.boards[?(@.name == '숨김판')]").isEmpty())
                .andExpect(jsonPath("$.today.posts").value(1))
                .andExpect(jsonPath("$.today.comments").value(0))
                .andExpect(jsonPath("$.week.posts").value(0)) // 내가 숨긴 게시판에 쓴 글
                .andExpect(jsonPath("$.week.comments").value(0))
                .andExpect(jsonPath("$.week.likes").value(0));
    }

    @Test
    void 인기는_7일_경계를_지키고_최신은_기간을_보지_않는다() throws Exception {
        Member w = 회원();
        LocalDateTime now = HomeController.serverNow();
        Post inside = 글(자유, w, "6일 23시간 전", now.minusDays(7).plusHours(1));
        Post outside = 글(자유, w, "7일 1시간 전", now.minusDays(7).minusHours(1));
        공감(outside, 9);
        댓글(outside, 9); // 많아도 기간 밖이면 인기 · 댓글 많은에 없다
        mvc.perform(get("/api/home/posts").param("sort", "popular")).andExpect(status().isOk())
                .andExpect(jsonPath("$.posts.length()").value(1))
                .andExpect(jsonPath("$.posts[0].id").value(inside.getId()));
        mvc.perform(get("/api/home/posts").param("sort", "comments")).andExpect(status().isOk())
                .andExpect(jsonPath("$.posts.length()").value(1))
                .andExpect(jsonPath("$.posts[0].id").value(inside.getId()));
        mvc.perform(get("/api/home/posts").param("sort", "latest")).andExpect(status().isOk())
                .andExpect(jsonPath("$.posts.length()").value(2))
                .andExpect(jsonPath("$.posts[0].id").value(outside.getId())); // 최신 = 번호 큰 순
    }

    @Test
    void 최신은_5개까지이고_댓글_많은은_댓글_순이다() throws Exception {
        Member w = 회원();
        Post first = null;
        for (int i = 1; i <= 7; i++) {
            Post p = 글(자유, w, "글 " + i);
            if (i == 2) { first = p; 댓글(p, 3); }
            if (i == 4) 댓글(p, 1);
        }
        assertThat(first).isNotNull();
        mvc.perform(get("/api/home/posts").param("sort", "latest")).andExpect(status().isOk())
                .andExpect(jsonPath("$.posts.length()").value(5))
                .andExpect(jsonPath("$.posts[0].title").value("글 7"))
                .andExpect(jsonPath("$.posts[4].title").value("글 3"));
        mvc.perform(get("/api/home/posts").param("sort", "comments")).andExpect(status().isOk())
                .andExpect(jsonPath("$.posts[0].title").value("글 2"))
                .andExpect(jsonPath("$.posts[1].title").value("글 4"))
                .andExpect(jsonPath("$.posts[2].title").value("글 7"));
    }

    @Test
    void 공지_게시판_글은_목록에서_빠지고_공지_칸에는_가장_최신_글이_나온다() throws Exception {
        Member w = 회원();
        글(공지, w, "예전 공지");
        글(공지, w, "새 공지");
        글(자유, w, "일반 글");
        for (String sort : new String[] {"popular", "latest", "comments"}) {
            mvc.perform(get("/api/home/posts").param("sort", sort)).andExpect(status().isOk())
                    .andExpect(jsonPath("$.posts.length()").value(1))
                    .andExpect(jsonPath("$.posts[0].title").value("일반 글"));
        }
        mvc.perform(get("/api/home")).andExpect(status().isOk())
                .andExpect(jsonPath("$.notice.title").value("새 공지"))
                .andExpect(jsonPath("$.boards[?(@.name == '공지')].count").value(2));
    }

    @Test
    void 게시판_바로가기는_글_수를_세고_이번_주_숫자는_내_것만_센다() throws Exception {
        Member other = 회원();
        글(자유, other, "남의 글");
        Post mine = 글(자유, me, "내 글");
        글(질문, me, "내 질문");
        글(자유, me, "지난주 글", HomeController.toServerTime(HomeController.weekStart(LocalDateTime.now(HomeController.SEOUL))).minusSeconds(1));
        likes.save(new PostLike(mine.getId(), other.getId(), ReactionKind.LIKE));
        likes.save(new PostLike(mine.getId(), 회원().getId(), ReactionKind.HELPFUL)); // 공감(LIKE)만 센다
        comments.save(new Comment(mine.getId(), null, me, "내 댓글"));
        Comment gone = comments.save(new Comment(mine.getId(), null, me, "지울 댓글"));
        comments.markDeleted(gone.getId());
        comments.save(new Comment(mine.getId(), null, other, "남의 댓글"));
        mvc.perform(get("/api/home")).andExpect(status().isOk())
                .andExpect(jsonPath("$.boards[?(@.name == '자유')].count").value(3))
                .andExpect(jsonPath("$.boards[?(@.name == '질문')].count").value(1))
                .andExpect(jsonPath("$.week.posts").value(2))
                .andExpect(jsonPath("$.week.comments").value(1))
                .andExpect(jsonPath("$.week.likes").value(1));
    }

    @Test
    void 이번_주는_월요일_0시부터다() {
        // 2026-12-24 는 목요일
        assertThat(HomeController.weekStart(LocalDateTime.of(2026, 12, 24, 15, 0))).isEqualTo(LocalDateTime.of(2026, 12, 21, 0, 0));
        assertThat(HomeController.weekStart(LocalDateTime.of(2026, 12, 21, 0, 0))).isEqualTo(LocalDateTime.of(2026, 12, 21, 0, 0));
        assertThat(HomeController.weekStart(LocalDateTime.of(2026, 12, 27, 23, 59))).isEqualTo(LocalDateTime.of(2026, 12, 21, 0, 0));
        assertThat(HomeController.weekStart(LocalDateTime.of(2026, 12, 28, 0, 0))).isEqualTo(LocalDateTime.of(2026, 12, 28, 0, 0));
    }

    @Test
    void 카드에는_내_반응과_짧은_미리_보기가_담긴다() throws Exception {
        Post p = posts.save(new Post(자유, "긴 글", "첫 줄\n\n둘째   줄 " + "가".repeat(300), 회원()));
        likes.save(new PostLike(p.getId(), me.getId(), ReactionKind.FUNNY));
        mvc.perform(get("/api/home/posts")).andExpect(status().isOk())
                .andExpect(jsonPath("$.posts[0].myReaction").value("FUNNY"))
                .andExpect(jsonPath("$.posts[0].preview").value(org.hamcrest.Matchers.startsWith("첫 줄 둘째 줄 가")))
                .andExpect(jsonPath("$.posts[0].content").doesNotExist());
        assertThat(HomeController.preview("😀".repeat(200)).codePointCount(0, HomeController.preview("😀".repeat(200)).length()))
                .isEqualTo(HomeController.PREVIEW);
    }

    @Test
    void 모르는_정렬은_400이다() throws Exception {
        mvc.perform(get("/api/home/posts").param("sort", "views")).andExpect(status().isBadRequest());
    }

    @Test
    void 지운_댓글은_오늘_댓글과_인기_댓글_많은_순서에서_빠진다() throws Exception {
        Member w = 회원();
        Post many = 글(자유, w, "지운 것 포함 3");
        Post live = 글(자유, w, "살아 있는 2");
        for (int i = 0; i < 3; i++) {
            Comment c = comments.save(new Comment(many.getId(), null, w, "댓글"));
            if (i > 0) comments.markDeleted(c.getId()); // 3 개 중 2 개를 지운다 → 1
        }
        댓글(live, 2);
        for (String sort : new String[] {"popular", "comments"}) {
            mvc.perform(get("/api/home/posts").param("sort", sort)).andExpect(status().isOk())
                    .andExpect(jsonPath("$.posts[0].title").value("살아 있는 2"))
                    .andExpect(jsonPath("$.posts[0].commentCount").value(2))
                    .andExpect(jsonPath("$.posts[1].commentCount").value(1));
        }
        mvc.perform(get("/api/home")).andExpect(status().isOk())
                .andExpect(jsonPath("$.today.comments").value(3)); // 지운 2 개는 빠진다
    }

    @Test
    void 오늘은_서울_기준_0시부터이고_저장_시각의_시간대와_상관없다() throws Exception {
        Member w = 회원();
        LocalDateTime start = HomeController.toServerTime(HomeController.dayStart(LocalDateTime.now(HomeController.SEOUL)));
        글(자유, w, "어제 23시 59분", start.minusMinutes(1));
        글(자유, w, "오늘 0시 1분", start.plusMinutes(1));
        mvc.perform(get("/api/home")).andExpect(status().isOk())
                .andExpect(jsonPath("$.today.posts").value(1));
    }

    @Test
    void 질의_수는_글_수에_따라_늘지_않는다() throws Exception {
        Member w = 회원();
        글(자유, w, "하나");
        org.hibernate.stat.Statistics stats = emf.unwrap(org.hibernate.SessionFactory.class).getStatistics();
        stats.setStatisticsEnabled(true);
        long few = 질의_수(stats);
        for (int i = 0; i < 12; i++) {
            Post p = 글(자유, 회원(), "글 " + i);
            댓글(p, 1);
            likes.save(new PostLike(p.getId(), me.getId(), ReactionKind.LIKE)); // 내 반응도 글마다 따로 읽지 않는다 (같은 글에 한 번)
            if (i > 0) likes.deleteById(new PostLike.Key(p.getId(), me.getId()));
        }
        long many = 질의_수(stats);
        stats.setStatisticsEnabled(false);
        assertThat(many).isEqualTo(few);
    }

    private long 질의_수(org.hibernate.stat.Statistics stats) throws Exception {
        long total = 0;
        for (String sort : new String[] {"popular", "latest", "comments"}) {
            stats.clear();
            mvc.perform(get("/api/home/posts").param("sort", sort)).andExpect(status().isOk());
            total += stats.getPrepareStatementCount();
        }
        stats.clear();
        mvc.perform(get("/api/home")).andExpect(status().isOk());
        return total * 1000 + stats.getPrepareStatementCount();
    }
}
