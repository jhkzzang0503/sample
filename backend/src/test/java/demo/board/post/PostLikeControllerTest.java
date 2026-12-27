package demo.board.post;

import static org.assertj.core.api.Assertions.assertThat;
import static org.springframework.test.web.servlet.request.MockMvcRequestBuilders.delete;
import static org.springframework.test.web.servlet.request.MockMvcRequestBuilders.get;
import static org.springframework.test.web.servlet.request.MockMvcRequestBuilders.put;
import demo.board.TestAuth;
import demo.board.member.Member;
import demo.board.member.MemberPrincipal;
import demo.board.member.MemberRepository;
import org.springframework.http.MediaType;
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

/** 글 반응 (#1116 · #1121) — 세 가지 중 고르기 · 바꾸기 · 취소 · 로그인 · 한 사람 한 글 하나 · 동시에 눌러도 한 건. */
@SpringBootTest
class PostLikeControllerTest {

    @Autowired WebApplicationContext context;
    @Autowired PostRepository posts;
    @Autowired MemberRepository members;
    @Autowired BoardRepository boards;
    @Autowired PostLikeRepository likes;
    @Autowired org.springframework.jdbc.core.JdbcTemplate jdbc;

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
        return "/api/posts/" + 글.getId() + "/reaction";
    }

    private org.springframework.test.web.servlet.request.MockHttpServletRequestBuilder 고르기(String kind) {
        return put(url()).contentType(MediaType.APPLICATION_JSON).content("{\"kind\":\"" + kind + "\"}");
    }

    private org.springframework.test.web.servlet.request.MockHttpServletRequestBuilder 고르기(String u, String kind) {
        return put(u).contentType(MediaType.APPLICATION_JSON).content("{\"kind\":\"" + kind + "\"}");
    }

    @Test
    void 누르면_1_늘고_다시_누르면_취소된다() throws Exception {
        다른회원으로.perform(고르기("LIKE")).andExpect(status().isOk())
                .andExpect(jsonPath("$.myReaction").value("LIKE")).andExpect(jsonPath("$.likeCount").value(1));
        다른회원으로.perform(get("/api/posts/" + 글.getId() + "?count=false")).andExpect(status().isOk())
                .andExpect(jsonPath("$.likeCount").value(1)).andExpect(jsonPath("$.myReaction").value("LIKE"));
        글쓴이로.perform(get("/api/posts/" + 글.getId() + "?count=false"))
                .andExpect(jsonPath("$.likeCount").value(1)).andExpect(jsonPath("$.myReaction").doesNotExist());

        다른회원으로.perform(delete(url())).andExpect(status().isOk())
                .andExpect(jsonPath("$.myReaction").doesNotExist()).andExpect(jsonPath("$.likeCount").value(0));
        assertThat(likes.count()).isZero();
    }

    @Test
    void 여러_번_보내도_결과가_같다() throws Exception {
        for (int i = 0; i < 3; i++) {
            다른회원으로.perform(고르기("LIKE")).andExpect(status().isOk()).andExpect(jsonPath("$.likeCount").value(1));
        }
        for (int i = 0; i < 3; i++) {
            다른회원으로.perform(delete(url())).andExpect(status().isOk()).andExpect(jsonPath("$.likeCount").value(0));
        }
    }

    @Test
    void 사람마다_한_번씩_세고_자기_글도_누를_수_있다() throws Exception {
        글쓴이로.perform(고르기("LIKE")).andExpect(jsonPath("$.likeCount").value(1));
        다른회원으로.perform(고르기("LIKE")).andExpect(jsonPath("$.likeCount").value(2));
        다른회원으로.perform(delete(url())).andExpect(jsonPath("$.likeCount").value(1)); // 남의 공감은 그대로
    }

    @Test
    void 로그인하지_않으면_거부한다() throws Exception {
        MockMvc 손님 = MockMvcBuilders.webAppContextSetup(context)
                .apply(org.springframework.security.test.web.servlet.setup.SecurityMockMvcConfigurers.springSecurity()).build();
        손님.perform(고르기("LIKE").with(org.springframework.security.test.web.servlet.request.SecurityMockMvcRequestPostProcessors.csrf()))
                .andExpect(status().isUnauthorized());
        손님.perform(delete(url()).with(org.springframework.security.test.web.servlet.request.SecurityMockMvcRequestPostProcessors.csrf()))
                .andExpect(status().isUnauthorized());
        assertThat(likes.count()).isZero();
    }

    @Test
    void 없는_글이거나_숨긴_게시판의_글은_404() throws Exception {
        다른회원으로.perform(고르기("/api/posts/999999/reaction", "LIKE")).andExpect(status().isNotFound());
        다른회원으로.perform(delete("/api/posts/999999/reaction")).andExpect(status().isNotFound());
        Board 숨김 = boards.save(new Board("숨김", true, false));
        Post 숨은글 = posts.save(new Post(숨김, "숨은 글", "내용", 글쓴이));
        다른회원으로.perform(고르기("/api/posts/" + 숨은글.getId() + "/reaction", "LIKE")).andExpect(status().isNotFound());
        다른회원으로.perform(delete("/api/posts/" + 숨은글.getId() + "/reaction")).andExpect(status().isNotFound());
    }

    @Test
    void 본문이_없거나_비어_있는_고르기는_400() throws Exception {
        다른회원으로.perform(put(url())).andExpect(status().isBadRequest());
        다른회원으로.perform(put(url()).contentType(MediaType.APPLICATION_JSON)).andExpect(status().isBadRequest());
        다른회원으로.perform(put(url()).contentType(MediaType.APPLICATION_JSON).content("")).andExpect(status().isBadRequest());
        assertThat(likes.count()).isZero();
    }

    @Test
    void 공감해도_조회_수는_오르지_않는다() throws Exception {
        다른회원으로.perform(고르기("LIKE")).andExpect(status().isOk());
        다른회원으로.perform(delete(url())).andExpect(status().isOk());
        assertThat(posts.findById(글.getId()).orElseThrow().getViewCount()).isZero();
    }

    @Test
    void 글을_지우면_공감도_같이_지워진다() throws Exception {
        다른회원으로.perform(고르기("LIKE")).andExpect(status().isOk());
        글쓴이로.perform(delete("/api/posts/" + 글.getId())).andExpect(status().isNoContent());
        assertThat(likes.count()).isZero();
        다른회원으로.perform(고르기("LIKE")).andExpect(status().isNotFound());
    }

    @Test
    void 목록은_글마다_공감_수를_한_번에_싣고_받은_공감은_상세에_나온다() throws Exception {
        다른회원으로.perform(고르기("LIKE")).andExpect(status().isOk());
        글쓴이로.perform(고르기("LIKE")).andExpect(status().isOk());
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
                return 다른회원으로.perform(고르기("LIKE")).andReturn().getResponse().getStatus();
            }));
        }
        go.countDown();
        for (Future<Integer> f : rs) {
            assertThat(f.get()).isEqualTo(200);
        }
        pool.shutdown();
        assertThat(likes.count()).isEqualTo(1);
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
                return mvc.perform(고르기("LIKE")).andReturn().getResponse().getStatus();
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

    @Test
    void 세_가지_중_하나를_고르면_종류별_개수가_보인다() throws Exception {
        다른회원으로.perform(고르기("HELPFUL")).andExpect(status().isOk())
                .andExpect(jsonPath("$.myReaction").value("HELPFUL"))
                .andExpect(jsonPath("$.likeCount").value(0)).andExpect(jsonPath("$.helpfulCount").value(1))
                .andExpect(jsonPath("$.funnyCount").value(0));
        글쓴이로.perform(고르기("FUNNY")).andExpect(jsonPath("$.myReaction").value("FUNNY"))
                .andExpect(jsonPath("$.helpfulCount").value(1)).andExpect(jsonPath("$.funnyCount").value(1));
        글쓴이로.perform(get("/api/posts/" + 글.getId() + "?count=false"))
                .andExpect(jsonPath("$.likeCount").value(0)).andExpect(jsonPath("$.helpfulCount").value(1))
                .andExpect(jsonPath("$.funnyCount").value(1)).andExpect(jsonPath("$.myReaction").value("FUNNY"));
        다른회원으로.perform(get("/api/posts/" + 글.getId() + "?count=false")).andExpect(jsonPath("$.myReaction").value("HELPFUL"));
    }

    @Test
    void 정해진_세_가지_밖의_값은_거부한다() throws Exception {
        for (String body : new String[] {"{\"kind\":\"ANGRY\"}", "{\"kind\":\"like\"}", "{\"kind\":\"\"}", "{\"kind\":null}", "{}", "{\"kind\":1}"}) {
            다른회원으로.perform(put(url()).contentType(MediaType.APPLICATION_JSON).content(body)).andExpect(status().isBadRequest());
        }
        assertThat(likes.count()).isZero();
    }

    @Test
    void 한_사람_한_글_하나_다른_것을_누르면_바뀌고_개수는_옮겨_간다() throws Exception {
        다른회원으로.perform(고르기("LIKE")).andExpect(jsonPath("$.likeCount").value(1));
        다른회원으로.perform(고르기("FUNNY")).andExpect(status().isOk())
                .andExpect(jsonPath("$.myReaction").value("FUNNY"))
                .andExpect(jsonPath("$.likeCount").value(0)).andExpect(jsonPath("$.funnyCount").value(1));
        assertThat(likes.count()).isEqualTo(1); // 둘이 아니라 하나
        다른회원으로.perform(고르기("FUNNY")).andExpect(jsonPath("$.funnyCount").value(1)); // 같은 것은 그대로
        다른회원으로.perform(delete(url())).andExpect(jsonPath("$.funnyCount").value(0)).andExpect(jsonPath("$.myReaction").doesNotExist());
        assertThat(likes.count()).isZero();
    }

    @Test
    void 이미_있는_공감은_공감으로_남는다_받은_공감과_목록은_공감만_센다() throws Exception {
        // V10 이전처럼 종류 없이 넣은 행은 기본값 LIKE 가 된다 — 여기서는 같은 효과를 DB 에 직접 넣어 본다
        jdbc.update("INSERT INTO post_like (post_id, member_id) VALUES (?, ?)", 글.getId(), 다른회원.getId());
        다른회원으로.perform(get("/api/posts/" + 글.getId() + "?count=false"))
                .andExpect(jsonPath("$.myReaction").value("LIKE")).andExpect(jsonPath("$.likeCount").value(1));
        글쓴이로.perform(고르기("HELPFUL")).andExpect(status().isOk());
        글쓴이로.perform(get("/api/posts")).andExpect(jsonPath("$.content[0].likeCount").value(1)); // 도움돼요는 세지 않는다
        글쓴이로.perform(get("/api/posts/" + 글.getId() + "?count=false")).andExpect(jsonPath("$.authorLikeCount").value(1));
    }

    @Test
    void 같은_사람이_서로_다른_반응을_동시에_보내도_한_건만_남고_모두_정상() throws Exception {
        String[] kinds = {"LIKE", "HELPFUL", "FUNNY"};
        int n = 12;
        ExecutorService pool = Executors.newFixedThreadPool(n);
        CountDownLatch go = new CountDownLatch(1);
        List<Future<Integer>> rs = new ArrayList<>();
        for (int i = 0; i < n; i++) {
            String k = kinds[i % 3];
            rs.add(pool.submit(() -> {
                go.await();
                return 다른회원으로.perform(고르기(k)).andReturn().getResponse().getStatus();
            }));
        }
        go.countDown();
        for (Future<Integer> f : rs) {
            assertThat(f.get()).isEqualTo(200);
        }
        pool.shutdown();
        assertThat(likes.count()).isEqualTo(1);
    }

    @Test
    void 바꾸기와_취소가_겹쳐도_500_없이_한_건_이하로_남는다() throws Exception {
        다른회원으로.perform(고르기("HELPFUL")).andExpect(status().isOk());
        int n = 20;
        ExecutorService pool = Executors.newFixedThreadPool(n);
        CountDownLatch go = new CountDownLatch(1);
        List<Future<Integer>> rs = new ArrayList<>();
        for (int i = 0; i < n; i++) {
            boolean 취소 = i % 2 == 0;
            rs.add(pool.submit(() -> {
                go.await();
                return (취소 ? 다른회원으로.perform(delete(url())) : 다른회원으로.perform(고르기("LIKE"))).andReturn().getResponse().getStatus();
            }));
        }
        go.countDown();
        for (Future<Integer> f : rs) {
            assertThat(f.get()).isEqualTo(200);
        }
        pool.shutdown();
        assertThat(likes.count()).isLessThanOrEqualTo(1);
    }

    @Test
    void 글_삭제와_고르기_취소가_겹쳐도_200_또는_404_뿐이고_반응은_남지_않는다() throws Exception {
        int n = 8;
        ExecutorService pool = Executors.newFixedThreadPool(n + 1);
        CountDownLatch go = new CountDownLatch(1);
        List<Future<Integer>> rs = new ArrayList<>();
        for (int i = 0; i < n; i++) {
            Member m = members.save(new Member("mix" + i, "섞임" + i, "해시"));
            MockMvc mvc = as(context, m);
            boolean 취소 = i % 2 == 0;
            rs.add(pool.submit(() -> {
                go.await();
                return (취소 ? mvc.perform(delete(url())) : mvc.perform(고르기("FUNNY"))).andReturn().getResponse().getStatus();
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
            assertThat(f.get()).isIn(200, 404);
        }
        pool.shutdown();
        assertThat(likes.count()).isZero();
    }
}
