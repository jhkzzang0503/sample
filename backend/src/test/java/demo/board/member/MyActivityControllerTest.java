package demo.board.member;

import static org.assertj.core.api.Assertions.assertThat;
import static org.springframework.security.test.web.servlet.setup.SecurityMockMvcConfigurers.springSecurity;
import static org.springframework.test.web.servlet.request.MockMvcRequestBuilders.get;
import static org.springframework.test.web.servlet.result.MockMvcResultMatchers.jsonPath;
import static org.springframework.test.web.servlet.result.MockMvcResultMatchers.status;

import demo.board.TestAuth;
import demo.board.comment.Comment;
import demo.board.comment.CommentRepository;
import demo.board.post.Board;
import demo.board.post.BoardRepository;
import demo.board.post.Post;
import demo.board.post.PostLike;
import demo.board.post.PostLikeRepository;
import demo.board.post.PostRepository;
import demo.board.post.ReactionKind;
import org.junit.jupiter.api.BeforeEach;
import org.junit.jupiter.api.Test;
import org.springframework.beans.factory.annotation.Autowired;
import org.springframework.boot.test.context.SpringBootTest;
import org.springframework.test.web.servlet.MockMvc;
import org.springframework.test.web.servlet.setup.MockMvcBuilders;
import org.springframework.web.context.WebApplicationContext;

/** 내 활동 (#1125) — 쓴 글 · 댓글 · 반응한 글 세 목록: 쪽 넘김 · 로그인 · 본인 것만 · 지운 글 · 숨긴 게시판 · 지운 댓글은 빠짐 · 질의가 글 수에 비례하지 않음. */
@SpringBootTest
class MyActivityControllerTest {

    @Autowired WebApplicationContext context;
    @Autowired PostRepository posts;
    @Autowired MemberRepository members;
    @Autowired BoardRepository boards;
    @Autowired CommentRepository comments;
    @Autowired PostLikeRepository likes;
    @Autowired jakarta.persistence.EntityManagerFactory emf;

    Member 나;
    Member 남;
    Board 자유;
    Board 숨김;
    MockMvc 내가;
    MockMvc 남이;

    private static MockMvc as(WebApplicationContext c, Member m) {
        return TestAuth.loggedIn(c, new MemberPrincipal(m.getId(), m.getLoginId(), m.getNickname()));
    }

    @BeforeEach
    void 준비() {
        posts.deleteAll(); // 댓글 · 반응은 글과 함께 DB 가 지운다
        members.deleteAll();
        boards.findAll().stream().filter(Board::isHidden).forEach(b -> boards.delete(b));
        자유 = boards.findAll().stream().filter(b -> b.getName().equals("자유")).findFirst().orElseThrow();
        숨김 = boards.save(new Board("숨김판", true, false));
        나 = members.save(new Member("act0001", "나나", "해시"));
        남 = members.save(new Member("act0002", "남남", "해시"));
        내가 = as(context, 나);
        남이 = as(context, 남);
    }

    private Post 글(Board b, Member m, String title) {
        return posts.save(new Post(b, title, "내용", m));
    }

    @Test
    void 로그인하지_않으면_세_목록_모두_거부한다() throws Exception {
        MockMvc 익명 = MockMvcBuilders.webAppContextSetup(context).apply(springSecurity()).build();
        for (String p : new String[] {"/api/me/posts", "/api/me/comments", "/api/me/likes"}) {
            익명.perform(get(p)).andExpect(status().isUnauthorized());
        }
    }

    @Test
    void 쓴_글은_내_것만_최신부터_쪽으로_나뉜다() throws Exception {
        for (int i = 1; i <= 12; i++) 글(자유, 나, "내 글 " + i);
        글(자유, 남, "남의 글");
        내가.perform(get("/api/me/posts")).andExpect(status().isOk())
                .andExpect(jsonPath("$.totalElements").value(12)).andExpect(jsonPath("$.totalPages").value(2))
                .andExpect(jsonPath("$.content.length()").value(10)).andExpect(jsonPath("$.content[0].title").value("내 글 12"))
                .andExpect(jsonPath("$.content[0].boardName").value("자유")).andExpect(jsonPath("$.content[0].author").value("나나"));
        내가.perform(get("/api/me/posts").param("page", "1")).andExpect(jsonPath("$.content.length()").value(2))
                .andExpect(jsonPath("$.content[1].title").value("내 글 1"));
        내가.perform(get("/api/me/posts").param("page", "9")).andExpect(status().isOk()).andExpect(jsonPath("$.content.length()").value(0));
        남이.perform(get("/api/me/posts")).andExpect(jsonPath("$.totalElements").value(1)).andExpect(jsonPath("$.content[0].title").value("남의 글"));
    }

    @Test
    void 숨긴_게시판의_글과_지운_글은_빠진다() throws Exception {
        글(자유, 나, "보임");
        글(숨김, 나, "숨은 글");
        Post 지울 = 글(자유, 나, "지울 글");
        posts.deleteById(지울.getId());
        내가.perform(get("/api/me/posts")).andExpect(jsonPath("$.totalElements").value(1)).andExpect(jsonPath("$.content[0].title").value("보임"));
    }

    @Test
    void 댓글은_내_것만_글_제목과_게시판과_함께_오고_지운_것_숨긴_게시판은_빠진다() throws Exception {
        Post a = 글(자유, 남, "남의 글 A");
        Post h = 글(숨김, 남, "숨은 글");
        Comment c1 = comments.save(new Comment(a.getId(), null, 나, "첫 댓글"));
        Comment c2 = comments.save(new Comment(a.getId(), c1.getId(), 나, "대댓글"));
        comments.save(new Comment(a.getId(), null, 남, "남의 댓글"));
        comments.save(new Comment(h.getId(), null, 나, "숨긴 게시판 댓글"));
        Comment 지움 = comments.save(new Comment(a.getId(), null, 나, "지울 댓글"));
        comments.markDeleted(지움.getId());

        내가.perform(get("/api/me/comments")).andExpect(status().isOk())
                .andExpect(jsonPath("$.totalElements").value(2)).andExpect(jsonPath("$.content.length()").value(2))
                .andExpect(jsonPath("$.content[0].id").value(c2.getId())).andExpect(jsonPath("$.content[0].content").value("대댓글"))
                .andExpect(jsonPath("$.content[0].postId").value(a.getId())).andExpect(jsonPath("$.content[0].postTitle").value("남의 글 A"))
                .andExpect(jsonPath("$.content[0].boardName").value("자유")).andExpect(jsonPath("$.content[0].createdAt").exists())
                .andExpect(jsonPath("$.content[1].content").value("첫 댓글"));
        남이.perform(get("/api/me/comments")).andExpect(jsonPath("$.totalElements").value(1)).andExpect(jsonPath("$.content[0].content").value("남의 댓글"));
    }

    @Test
    void 댓글_쪽_넘김() throws Exception {
        Post a = 글(자유, 남, "글");
        for (int i = 1; i <= 11; i++) comments.save(new Comment(a.getId(), null, 나, "댓글 " + i));
        내가.perform(get("/api/me/comments")).andExpect(jsonPath("$.totalPages").value(2)).andExpect(jsonPath("$.content.length()").value(10))
                .andExpect(jsonPath("$.content[0].content").value("댓글 11"));
        내가.perform(get("/api/me/comments").param("page", "1").param("size", "10")).andExpect(jsonPath("$.content.length()").value(1));
    }

    @Test
    void 반응한_글은_세_종류_모두_들고_내_반응만_최신_글부터_온다() throws Exception {
        Post p1 = 글(자유, 남, "글1");
        Post p2 = 글(자유, 남, "글2");
        Post p3 = 글(자유, 남, "글3");
        Post p4 = 글(자유, 남, "글4 — 반응 안 함");
        Post h = 글(숨김, 남, "숨은 글");
        likes.save(new PostLike(p1.getId(), 나.getId(), ReactionKind.LIKE));
        likes.save(new PostLike(p2.getId(), 나.getId(), ReactionKind.HELPFUL));
        likes.save(new PostLike(p3.getId(), 나.getId(), ReactionKind.FUNNY));
        likes.save(new PostLike(h.getId(), 나.getId(), ReactionKind.LIKE));
        likes.save(new PostLike(p4.getId(), 남.getId(), ReactionKind.LIKE)); // 남의 반응

        내가.perform(get("/api/me/likes")).andExpect(status().isOk())
                .andExpect(jsonPath("$.totalElements").value(3)).andExpect(jsonPath("$.content[0].title").value("글3"))
                .andExpect(jsonPath("$.content[1].title").value("글2")).andExpect(jsonPath("$.content[2].title").value("글1"))
                .andExpect(jsonPath("$.content[0].likeCount").value(0)) // 목록의 「공감 n」은 LIKE 만 센다
                .andExpect(jsonPath("$.content[2].likeCount").value(1)).andExpect(jsonPath("$.content[0].author").value("남남"));
        // 반응을 취소하거나 글이 지워지면 빠진다
        likes.remove(p3.getId(), 나.getId());
        posts.deleteById(p1.getId());
        내가.perform(get("/api/me/likes")).andExpect(jsonPath("$.totalElements").value(1)).andExpect(jsonPath("$.content[0].title").value("글2"));
    }

    @Test
    void 개수와_쪽_수도_숨김_지움_남의_것을_뺀다() throws Exception {
        // 결과가 쪽 크기보다 적으면 개수 질의가 나가지 않으니, size=1 로 개수 질의를 반드시 거친다
        Post 남1 = 글(자유, 남, "남1");
        Post 남2 = 글(자유, 남, "남2");
        Post 숨은남 = 글(숨김, 남, "숨은 남의 글");
        글(자유, 나, "내 글 1");
        글(자유, 나, "내 글 2");
        글(숨김, 나, "숨은 내 글");
        comments.save(new Comment(남1.getId(), null, 나, "보임 1"));
        comments.save(new Comment(남2.getId(), null, 나, "보임 2"));
        comments.save(new Comment(숨은남.getId(), null, 나, "숨긴 게시판 댓글"));
        comments.markDeleted(comments.save(new Comment(남1.getId(), null, 나, "지움")).getId());
        comments.save(new Comment(남1.getId(), null, 남, "남의 댓글"));
        likes.save(new PostLike(남1.getId(), 나.getId(), ReactionKind.LIKE));
        likes.save(new PostLike(남2.getId(), 나.getId(), ReactionKind.FUNNY));
        likes.save(new PostLike(숨은남.getId(), 나.getId(), ReactionKind.LIKE));   // 숨긴 게시판
        likes.save(new PostLike(남1.getId(), 남.getId(), ReactionKind.LIKE));      // 남의 반응
        likes.save(new PostLike(남2.getId(), 남.getId(), ReactionKind.HELPFUL));
        likes.save(new PostLike(글(자유, 남, "남3 — 나는 반응 안 함").getId(), 남.getId(), ReactionKind.LIKE)); // 남만 반응한 글

        for (String p : new String[] {"/api/me/posts", "/api/me/comments", "/api/me/likes"}) {
            내가.perform(get(p).param("size", "1")).andExpect(status().isOk())
                    .andExpect(jsonPath("$.totalElements").value(2)).andExpect(jsonPath("$.totalPages").value(2))
                    .andExpect(jsonPath("$.content.length()").value(1));
            내가.perform(get(p).param("size", "1").param("page", "1")).andExpect(jsonPath("$.content.length()").value(1));
            내가.perform(get(p).param("size", "1").param("page", "2")).andExpect(jsonPath("$.content.length()").value(0));
        }
        // 공감한 글 둘째 쪽 — 첫 쪽과 겹치지 않고 최신 글부터 이어진다
        내가.perform(get("/api/me/likes").param("size", "1")).andExpect(jsonPath("$.content[0].title").value("남2"));
        내가.perform(get("/api/me/likes").param("size", "1").param("page", "1")).andExpect(jsonPath("$.content[0].title").value("남1"));
    }

    @Test
    void 잘못된_page_size는_400() throws Exception {
        for (String p : new String[] {"/api/me/posts", "/api/me/comments", "/api/me/likes"}) {
            내가.perform(get(p).param("page", "-1")).andExpect(status().isBadRequest());
            내가.perform(get(p).param("size", "0")).andExpect(status().isBadRequest());
            내가.perform(get(p).param("size", "51")).andExpect(status().isBadRequest());
            내가.perform(get(p).param("page", "abc")).andExpect(status().isBadRequest());
        }
    }

    @Test
    void 세_목록_모두_질의가_글_댓글_수에_비례하지_않는다() throws Exception {
        Post 대상 = 글(자유, 남, "대상");
        for (int i = 0; i < 10; i++) {
            Member m = members.save(new Member("nplus" + String.format("%02d", i), "작성" + i, "해시"));
            Post p = 글(자유, m, "글 " + i);
            글(자유, 나, "내 글 " + i);
            comments.save(new Comment(p.getId(), null, 나, "댓글 " + i));
            likes.save(new PostLike(p.getId(), 나.getId(), ReactionKind.LIKE));
        }
        assertThat(대상.getId()).isPositive();
        org.hibernate.stat.Statistics stats = emf.unwrap(org.hibernate.SessionFactory.class).getStatistics();
        stats.setStatisticsEnabled(true);
        for (String p : new String[] {"/api/me/posts", "/api/me/likes", "/api/me/comments"}) {
            stats.clear();
            내가.perform(get(p).param("size", "10")).andExpect(status().isOk()).andExpect(jsonPath("$.content.length()").value(10));
            // 한 쪽 한 번 + 전체 개수 한 번 — 작성자 · 게시판 · 글 제목을 줄마다 따로 읽으면 10 이상이 된다
            assertThat(stats.getPrepareStatementCount()).as(p).isLessThanOrEqualTo(3); // 목록 질의 · 개수 질의 + 요청마다 정지 확인 한 번(#1128)
        }
        stats.setStatisticsEnabled(false);
    }

    /** 시작 위치(page × size)가 int 를 넘으면 DB 질의가 500 으로 깨지던 것 (#1244) — 내 활동 넷 모두. */
    @Test
    void 아주_큰_쪽_번호는_내_활동에서_500이_아니라_400이다() throws Exception {
        for (String url : new String[] {"/api/me/posts", "/api/me/comments", "/api/me/likes", "/api/me/saves"}) {
            내가.perform(get(url + "?page=2147483647")).andExpect(status().isBadRequest());
            내가.perform(get(url + "?page=2147483647&size=50")).andExpect(status().isBadRequest());
            내가.perform(get(url + "?page=1000")).andExpect(status().isOk());
        }
    }
}
