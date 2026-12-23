package demo.board;

import static org.assertj.core.api.Assertions.assertThat;
import static org.springframework.test.web.servlet.request.MockMvcRequestBuilders.delete;
import static org.springframework.test.web.servlet.request.MockMvcRequestBuilders.get;
import static org.springframework.test.web.servlet.request.MockMvcRequestBuilders.put;
import static org.springframework.test.web.servlet.result.MockMvcResultMatchers.jsonPath;
import static org.springframework.test.web.servlet.result.MockMvcResultMatchers.status;

import java.util.ArrayList;
import java.util.List;
import java.util.concurrent.CountDownLatch;
import java.util.concurrent.ExecutorService;
import java.util.concurrent.Executors;
import java.util.concurrent.Future;
import org.junit.jupiter.api.BeforeEach;
import org.junit.jupiter.api.Test;
import org.springframework.beans.factory.annotation.Autowired;
import org.springframework.boot.test.context.SpringBootTest;
import org.springframework.test.web.servlet.MockMvc;
import org.springframework.test.web.servlet.setup.MockMvcBuilders;
import org.springframework.web.context.WebApplicationContext;

/** 글 공감 (#1116) — 켜기 · 취소 · 로그인 · 한 사람 한 글 1회 · 동시에 눌러도 한 건. */
@SpringBootTest
class PostLikeControllerTest {

    @Autowired WebApplicationContext context;
    @Autowired PostRepository posts;
    @Autowired MemberRepository members;
    @Autowired BoardRepository boards;
    @Autowired PostLikeRepository likes;

    Member 글쓴이;
    Member 다른회원;
    Post 글;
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
        글쓴이 = members.save(new Member("liker01", "글쓴이", "해시"));
        다른회원 = members.save(new Member("liker02", "다른회원", "해시"));
        글 = posts.save(new Post(자유, "공감 글", "내용", 글쓴이));
        글쓴이로 = as(context, 글쓴이);
        다른회원으로 = as(context, 다른회원);
    }

    private String url() {
        return "/api/posts/" + 글.getId() + "/like";
    }

    @Test
    void 누르면_1_늘고_다시_누르면_취소된다() throws Exception {
        다른회원으로.perform(put(url())).andExpect(status().isOk())
                .andExpect(jsonPath("$.liked").value(true)).andExpect(jsonPath("$.likeCount").value(1));
        다른회원으로.perform(get("/api/posts/" + 글.getId() + "?count=false")).andExpect(status().isOk())
                .andExpect(jsonPath("$.likeCount").value(1)).andExpect(jsonPath("$.liked").value(true));
        글쓴이로.perform(get("/api/posts/" + 글.getId() + "?count=false"))
                .andExpect(jsonPath("$.likeCount").value(1)).andExpect(jsonPath("$.liked").value(false));

        다른회원으로.perform(delete(url())).andExpect(status().isOk())
                .andExpect(jsonPath("$.liked").value(false)).andExpect(jsonPath("$.likeCount").value(0));
        assertThat(likes.countById_PostId(글.getId())).isZero();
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
    void 사람마다_한_번씩_세고_자기_글도_누를_수_있다() throws Exception {
        글쓴이로.perform(put(url())).andExpect(jsonPath("$.likeCount").value(1));
        다른회원으로.perform(put(url())).andExpect(jsonPath("$.likeCount").value(2));
        다른회원으로.perform(delete(url())).andExpect(jsonPath("$.likeCount").value(1)); // 남의 공감은 그대로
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
    void 없는_글이거나_숨긴_게시판의_글은_404() throws Exception {
        다른회원으로.perform(put("/api/posts/999999/like")).andExpect(status().isNotFound());
        다른회원으로.perform(delete("/api/posts/999999/like")).andExpect(status().isNotFound());
        Board 숨김 = boards.save(new Board("숨김", true, false));
        Post 숨은글 = posts.save(new Post(숨김, "숨은 글", "내용", 글쓴이));
        다른회원으로.perform(put("/api/posts/" + 숨은글.getId() + "/like")).andExpect(status().isNotFound());
    }

    @Test
    void 공감해도_조회_수는_오르지_않는다() throws Exception {
        다른회원으로.perform(put(url())).andExpect(status().isOk());
        다른회원으로.perform(delete(url())).andExpect(status().isOk());
        assertThat(posts.findById(글.getId()).orElseThrow().getViewCount()).isZero();
    }

    @Test
    void 글을_지우면_공감도_같이_지워진다() throws Exception {
        다른회원으로.perform(put(url())).andExpect(status().isOk());
        글쓴이로.perform(delete("/api/posts/" + 글.getId())).andExpect(status().isNoContent());
        assertThat(likes.count()).isZero();
        다른회원으로.perform(put(url())).andExpect(status().isNotFound());
    }

    @Test
    void 목록은_글마다_공감_수를_한_번에_싣고_받은_공감은_상세에_나온다() throws Exception {
        다른회원으로.perform(put(url())).andExpect(status().isOk());
        글쓴이로.perform(put(url())).andExpect(status().isOk());
        글쓴이로.perform(get("/api/posts")).andExpect(jsonPath("$.content[0].likeCount").value(2));
        글쓴이로.perform(get("/api/posts/" + 글.getId() + "?count=false")).andExpect(jsonPath("$.authorLikeCount").value(2));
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
        assertThat(likes.countById_PostId(글.getId())).isEqualTo(1);
    }

    @Test
    void 공감하는_사이_글이_지워지면_404_또는_정상_그리고_공감은_남지_않는다() throws Exception {
        int n = 8;
        ExecutorService pool = Executors.newFixedThreadPool(n + 1);
        CountDownLatch go = new CountDownLatch(1);
        List<Future<Integer>> rs = new ArrayList<>();
        for (int i = 0; i < n; i++) {
            Member m = members.save(new Member("race" + i, "경쟁" + i, "해시"));
            MockMvc mvc = as(context, m);
            rs.add(pool.submit(() -> {
                go.await();
                return mvc.perform(put(url())).andReturn().getResponse().getStatus();
            }));
        }
        Future<?> 지움 = pool.submit(() -> {
            go.await();
            글쓴이로.perform(delete("/api/posts/" + 글.getId()));
            return null;
        });
        go.countDown();
        지움.get();
        for (Future<Integer> f : rs) {
            assertThat(f.get()).isIn(200, 404); // 500 이 되면 안 된다
        }
        pool.shutdown();
        assertThat(likes.count()).isZero();
    }
}
