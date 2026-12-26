package demo.board.comment;

import static org.assertj.core.api.Assertions.assertThat;
import static org.springframework.test.web.servlet.request.MockMvcRequestBuilders.delete;
import static org.springframework.test.web.servlet.request.MockMvcRequestBuilders.get;
import static org.springframework.test.web.servlet.request.MockMvcRequestBuilders.put;
import static org.springframework.test.web.servlet.result.MockMvcResultMatchers.jsonPath;
import static org.springframework.test.web.servlet.result.MockMvcResultMatchers.status;

import demo.board.TestAuth;
import demo.board.member.Member;
import demo.board.member.MemberPrincipal;
import demo.board.member.MemberRepository;
import demo.board.post.Board;
import demo.board.post.BoardRepository;
import demo.board.post.Post;
import demo.board.post.PostRepository;
import java.util.ArrayList;
import java.util.List;
import java.util.concurrent.CountDownLatch;
import java.util.concurrent.ExecutorService;
import java.util.concurrent.Executors;
import java.util.concurrent.Future;
import org.junit.jupiter.api.AfterEach;
import org.junit.jupiter.api.BeforeEach;
import org.junit.jupiter.api.Test;
import org.springframework.beans.factory.annotation.Autowired;
import org.springframework.boot.test.context.SpringBootTest;
import org.springframework.test.web.servlet.MockMvc;
import org.springframework.test.web.servlet.setup.MockMvcBuilders;
import org.springframework.web.context.WebApplicationContext;

/** 댓글 공감 (#1119) — 켜기 · 취소 · 로그인 · 한 사람 한 댓글 1회 · 동시에 눌러도 한 건 · 지우기와 겹침. */
@SpringBootTest
class CommentLikeControllerTest {

    @Autowired WebApplicationContext context;
    @Autowired PostRepository posts;
    @Autowired CommentRepository comments;
    @Autowired CommentLikeRepository likes;
    @Autowired CommentLikeService service;
    @Autowired MemberRepository members;
    @Autowired BoardRepository boards;

    Member 글쓴이;
    Member 다른회원;
    Post 글;
    Comment 댓글;
    MockMvc 글쓴이로;
    MockMvc 다른회원으로;

    private static MockMvc as(WebApplicationContext c, Member m) {
        return TestAuth.loggedIn(c, new MemberPrincipal(m.getId(), m.getLoginId(), m.getNickname()));
    }

    @BeforeEach
    void 준비() {
        posts.deleteAll();
        members.deleteAll();
        boards.findAll().stream().filter(Board::isHidden).forEach(b -> boards.delete(b));
        Board 자유 = boards.findAll().stream().filter(b -> b.getName().equals("자유")).findFirst().orElseThrow();
        글쓴이 = members.save(new Member("clike01", "글쓴이", "해시"));
        다른회원 = members.save(new Member("clike02", "다른회원", "해시"));
        글 = posts.save(new Post(자유, "댓글 공감 글", "내용", 글쓴이));
        댓글 = comments.save(new Comment(글.getId(), null, 글쓴이, "첫 댓글"));
        글쓴이로 = as(context, 글쓴이);
        다른회원으로 = as(context, 다른회원);
    }

    @AfterEach
    void 치우기() {
        posts.deleteAll();
    }

    private String url(Comment c) {
        return "/api/comments/" + c.getId() + "/like";
    }

    private String url() {
        return url(댓글);
    }

    @Test
    void 누르면_1_늘고_다시_누르면_취소된다() throws Exception {
        다른회원으로.perform(put(url())).andExpect(status().isOk())
                .andExpect(jsonPath("$.liked").value(true)).andExpect(jsonPath("$.likeCount").value(1));
        다른회원으로.perform(get("/api/posts/" + 글.getId() + "/comments")).andExpect(status().isOk())
                .andExpect(jsonPath("$[0].likeCount").value(1)).andExpect(jsonPath("$[0].liked").value(true));
        글쓴이로.perform(get("/api/posts/" + 글.getId() + "/comments"))
                .andExpect(jsonPath("$[0].likeCount").value(1)).andExpect(jsonPath("$[0].liked").value(false));

        다른회원으로.perform(delete(url())).andExpect(status().isOk())
                .andExpect(jsonPath("$.liked").value(false)).andExpect(jsonPath("$.likeCount").value(0));
        assertThat(likes.countById_CommentId(댓글.getId())).isZero();
    }

    @Test
    void 여러_번_보내도_결과가_같다() throws Exception {
        for (int i = 0; i < 3; i++) {
            다른회원으로.perform(put(url())).andExpect(status().isOk()).andExpect(jsonPath("$.likeCount").value(1));
        }
        for (int i = 0; i < 3; i++) {
            다른회원으로.perform(delete(url())).andExpect(status().isOk()).andExpect(jsonPath("$.likeCount").value(0));
        }
    }

    @Test
    void 사람마다_한_번씩_세고_자기_댓글과_대댓글도_누를_수_있다() throws Exception {
        Comment 답 = comments.save(new Comment(글.getId(), 댓글.getId(), 다른회원, "대댓글"));
        글쓴이로.perform(put(url())).andExpect(jsonPath("$.likeCount").value(1));
        다른회원으로.perform(put(url())).andExpect(jsonPath("$.likeCount").value(2));
        다른회원으로.perform(delete(url())).andExpect(jsonPath("$.likeCount").value(1)); // 남의 공감은 그대로
        다른회원으로.perform(put(url(답))).andExpect(status().isOk()).andExpect(jsonPath("$.likeCount").value(1));
        다른회원으로.perform(get("/api/posts/" + 글.getId() + "/comments"))
                .andExpect(jsonPath("$[0].likeCount").value(1)).andExpect(jsonPath("$[0].liked").value(false))
                .andExpect(jsonPath("$[1].likeCount").value(1)).andExpect(jsonPath("$[1].liked").value(true));
    }

    @Test
    void 로그인하지_않으면_거부한다() throws Exception {
        MockMvc 손님 = MockMvcBuilders.webAppContextSetup(context)
                .apply(org.springframework.security.test.web.servlet.setup.SecurityMockMvcConfigurers.springSecurity()).build();
        손님.perform(put(url()).with(org.springframework.security.test.web.servlet.request.SecurityMockMvcRequestPostProcessors.csrf()))
                .andExpect(status().isUnauthorized());
        손님.perform(delete(url()).with(org.springframework.security.test.web.servlet.request.SecurityMockMvcRequestPostProcessors.csrf()))
                .andExpect(status().isUnauthorized());
        assertThat(likes.count()).isZero();
    }

    @Test
    void 없는_댓글_지운_댓글_숨긴_게시판의_댓글은_404() throws Exception {
        다른회원으로.perform(put("/api/comments/999999/like")).andExpect(status().isNotFound());
        다른회원으로.perform(delete("/api/comments/999999/like")).andExpect(status().isNotFound());
        Board 숨김 = boards.save(new Board("숨김", true, false));
        Post 숨은글 = posts.save(new Post(숨김, "숨은 글", "내용", 글쓴이));
        Comment 숨은댓글 = comments.save(new Comment(숨은글.getId(), null, 글쓴이, "숨은 댓글"));
        다른회원으로.perform(put(url(숨은댓글))).andExpect(status().isNotFound());
        다른회원으로.perform(delete(url(숨은댓글))).andExpect(status().isNotFound());
        assertThat(likes.count()).isZero();
    }

    @Test
    void 댓글을_지우면_공감도_지워지고_다시_누를_수_없다() throws Exception {
        다른회원으로.perform(put(url())).andExpect(status().isOk());
        글쓴이로.perform(delete("/api/comments/" + 댓글.getId())).andExpect(status().isNoContent());
        assertThat(likes.count()).isZero();
        다른회원으로.perform(put(url())).andExpect(status().isNotFound());
    }

    @Test
    void 글을_지우면_공감도_같이_지워진다() throws Exception {
        다른회원으로.perform(put(url())).andExpect(status().isOk());
        글쓴이로.perform(delete("/api/posts/" + 글.getId())).andExpect(status().isNoContent());
        assertThat(likes.count()).isZero();
        다른회원으로.perform(put(url())).andExpect(status().isNotFound());
    }

    @Test
    void 댓글_공감은_글_공감과_조회_수에_영향이_없다() throws Exception {
        다른회원으로.perform(put(url())).andExpect(status().isOk());
        assertThat(posts.findById(글.getId()).orElseThrow().getViewCount()).isZero();
        다른회원으로.perform(get("/api/posts/" + 글.getId() + "?count=false")).andExpect(jsonPath("$.likeCount").value(0));
    }

    @Test
    void 같은_사람이_동시에_눌러도_한_건만_남고_모두_정상_응답() throws Exception {
        int n = 12;
        ExecutorService pool = Executors.newFixedThreadPool(n);
        CountDownLatch go = new CountDownLatch(1);
        List<Future<Integer>> rs = new ArrayList<>();
        for (int i = 0; i < n; i++) {
            rs.add(pool.submit(() -> {
                go.await();
                return 다른회원으로.perform(put(url())).andReturn().getResponse().getStatus();
            }));
        }
        go.countDown();
        for (Future<Integer> f : rs) {
            assertThat(f.get()).isEqualTo(200);
        }
        pool.shutdown();
        assertThat(likes.countById_CommentId(댓글.getId())).isEqualTo(1);
    }

    @Test
    void 서비스는_새로_생김_그대로_취소됨_없었음을_구분해_돌려준다() {
        assertThat(service.add(댓글.getId(), 다른회원.getId())).isEqualTo(CommentLikeService.Result.ADDED);
        assertThat(service.add(댓글.getId(), 다른회원.getId())).isEqualTo(CommentLikeService.Result.UNCHANGED);
        assertThat(service.remove(댓글.getId(), 다른회원.getId())).isEqualTo(CommentLikeService.Result.REMOVED);
        assertThat(service.remove(댓글.getId(), 다른회원.getId())).isEqualTo(CommentLikeService.Result.ABSENT);
    }

    /** 누르는 쪽 · 취소하는 쪽 · 지우는 쪽을 한꺼번에 출발시킨다. 누르는 쪽 · 취소하는 쪽 응답은 200 · 404, 지우는 쪽은 204 · 404 만 허용(500 이 나오면 안 된다). */
    private void 겹쳐_돌리고_확인(boolean 글을_지움, boolean 먼저_눌러_둠, int 회차) throws Exception {
        int n = 6;
        Post 이_글 = posts.save(new Post(boards.findAll().stream().filter(b -> b.getName().equals("자유")).findFirst().orElseThrow(), "겹침 글", "내용", 글쓴이));
        Comment 이_댓글 = comments.save(new Comment(이_글.getId(), null, 글쓴이, "겹침 댓글"));
        List<MockMvc> 사람들 = new ArrayList<>();
        for (int i = 0; i < n; i++) {
            Member m = members.save(new Member("r" + 회차 + (글을_지움 ? "p" : "c") + (먼저_눌러_둠 ? "u" : "l") + i, "경쟁" + 회차 + (글을_지움 ? "글" : "댓") + (먼저_눌러_둠 ? "취" : "켬") + i, "해시"));
            사람들.add(as(context, m));
            if (먼저_눌러_둠) {
                사람들.get(i).perform(put(url(이_댓글))).andExpect(status().isOk());
            }
        }
        ExecutorService pool = Executors.newFixedThreadPool(n + 1);
        CountDownLatch go = new CountDownLatch(1);
        List<Future<Integer>> rs = new ArrayList<>();
        for (MockMvc mvc : 사람들) {
            rs.add(pool.submit(() -> {
                go.await();
                var req = 먼저_눌러_둠 ? delete(url(이_댓글)) : put(url(이_댓글));
                return mvc.perform(req).andReturn().getResponse().getStatus();
            }));
        }
        Future<Integer> 지움 = pool.submit(() -> {
            go.await();
            return 글쓴이로.perform(delete(글을_지움 ? "/api/posts/" + 이_글.getId() : "/api/comments/" + 이_댓글.getId()))
                    .andReturn().getResponse().getStatus();
        });
        go.countDown();
        assertThat(지움.get()).as("지우는 쪽 응답").isIn(204, 404);
        for (Future<Integer> f : rs) {
            assertThat(f.get()).as("누르는·취소하는 쪽 응답").isIn(200, 404);
        }
        pool.shutdown();
        assertThat(likes.countById_CommentId(이_댓글.getId())).as("지운 뒤 공감 행(고아)").isZero();
    }

    @Test
    void 공감하는_사이_댓글이_지워져도_20번_모두_500_없이_공감이_남지_않는다() throws Exception {
        for (int i = 0; i < 20; i++) {
            겹쳐_돌리고_확인(false, false, i);
        }
    }

    @Test
    void 공감하는_사이_글이_지워져도_20번_모두_500_없이_공감이_남지_않는다() throws Exception {
        for (int i = 0; i < 20; i++) {
            겹쳐_돌리고_확인(true, false, i);
        }
    }

    @Test
    void 취소하는_사이_댓글이_지워져도_20번_모두_500_없이_공감이_남지_않는다() throws Exception {
        for (int i = 0; i < 20; i++) {
            겹쳐_돌리고_확인(false, true, i);
        }
    }

    @Test
    void 취소하는_사이_글이_지워져도_20번_모두_500_없이_공감이_남지_않는다() throws Exception {
        for (int i = 0; i < 20; i++) {
            겹쳐_돌리고_확인(true, true, i);
        }
    }
}
