package demo.board.comment;

import static org.assertj.core.api.Assertions.assertThat;
import static org.springframework.test.web.servlet.request.MockMvcRequestBuilders.delete;
import static org.springframework.test.web.servlet.request.MockMvcRequestBuilders.post;
import static org.springframework.test.web.servlet.request.MockMvcRequestBuilders.put;
import static org.springframework.test.web.servlet.result.MockMvcResultMatchers.status;

import com.jayway.jsonpath.JsonPath;
import demo.board.ApiExceptionHandler;
import demo.board.TestAuth;
import demo.board.member.Member;
import demo.board.member.MemberPrincipal;
import demo.board.member.MemberRepository;
import demo.board.post.Board;
import demo.board.post.BoardRepository;
import demo.board.post.Post;
import demo.board.post.PostRepository;
import java.nio.charset.StandardCharsets;
import java.sql.Connection;
import java.sql.PreparedStatement;
import java.time.Duration;
import java.util.ArrayList;
import java.util.List;
import java.util.concurrent.CountDownLatch;
import java.util.concurrent.ExecutorService;
import java.util.concurrent.Executors;
import java.util.concurrent.Future;
import java.util.concurrent.TimeUnit;
import javax.sql.DataSource;
import org.junit.jupiter.api.AfterEach;
import org.junit.jupiter.api.BeforeEach;
import org.junit.jupiter.api.Test;
import org.springframework.beans.factory.annotation.Autowired;
import org.springframework.boot.test.context.SpringBootTest;
import org.springframework.http.MediaType;
import org.springframework.mock.web.MockHttpServletResponse;
import org.springframework.test.web.servlet.MockMvc;
import org.springframework.test.web.servlet.request.MockHttpServletRequestBuilder;
import org.springframework.web.context.WebApplicationContext;

/**
 * 잠금 차례와 잠금 충돌의 답 (#1295) — 댓글 공감 · 취소는 글 → 댓글 차례로 잠그고(글 삭제 · 답글 쓰기와 같은 차례),
 * 잠금을 못 얻은 요청은 관리자 주소가 아니어도 500 이 아니라 409 다.
 */
@SpringBootTest
class LockOrderTest {

    @Autowired WebApplicationContext context;
    @Autowired PostRepository posts;
    @Autowired CommentRepository comments;
    @Autowired CommentLikeRepository likes;
    @Autowired MemberRepository members;
    @Autowired BoardRepository boards;
    @Autowired DataSource dataSource;

    Board 자유;
    Member 글쓴이;
    Member 다른회원;
    Post 글;
    Comment 댓글;
    MockMvc 다른회원으로;

    private static MockMvc as(WebApplicationContext c, Member m) {
        return TestAuth.loggedIn(c, new MemberPrincipal(m.getId(), m.getLoginId(), m.getNickname()));
    }

    @BeforeEach
    void 준비() {
        posts.deleteAll();
        members.deleteAll();
        자유 = boards.findAll().stream().filter(b -> b.getName().equals("자유")).findFirst().orElseThrow();
        글쓴이 = members.save(new Member("lock0001", "잠금글쓴이", "해시"));
        다른회원 = members.save(new Member("lock0002", "잠금다른회원", "해시"));
        글 = posts.save(new Post(자유, "잠금 글", "내용", 글쓴이));
        댓글 = comments.save(new Comment(글.getId(), null, 글쓴이, "잠금 댓글"));
        다른회원으로 = as(context, 다른회원);
    }

    @AfterEach
    void 치우기() {
        posts.deleteAll();
        members.deleteAll();
    }

    private String likeUrl(Comment c) {
        return "/api/comments/" + c.getId() + "/like";
    }

    /** 다른 접속에서 한 줄을 쓰기 잠금으로 쥔다 — 커밋 · 되돌림은 부른 쪽이 한다. */
    private static void 잠근다(Connection c, String table, long id) throws Exception {
        c.setAutoCommit(false);
        try (PreparedStatement ps = c.prepareStatement("select id from " + table + " where id = ? for update")) {
            ps.setLong(1, id);
            assertThat(ps.executeQuery().next()).isTrue();
        }
    }

    /**
     * 다른 처리가 글 행을 쥐고 있는 동안 요청을 보낸다 — 요청은 글 잠금을 기다려야 하고(글을 먼저 잠근다는 뜻),
     * 그 기다리는 동안 댓글 행은 아직 잠겨 있지 않아야 한다(댓글을 먼저 쥐고 글을 기다리면 글 삭제 · 답글과 서로 기다리게 된다).
     */
    private int 글이_잠긴_동안_요청(MockHttpServletRequestBuilder req) throws Exception {
        ExecutorService pool = Executors.newSingleThreadExecutor();
        try (Connection 글잠금 = dataSource.getConnection()) {
            잠근다(글잠금, "post", 글.getId());
            Future<Integer> f = pool.submit(() -> 다른회원으로.perform(req).andReturn().getResponse().getStatus());
            Thread.sleep(500); // 요청이 잠금에 닿을 시간
            assertThat(f.isDone()).as("요청이 글 잠금을 기다린다").isFalse();
            try (Connection 댓글잠금 = dataSource.getConnection()) {
                잠근다(댓글잠금, "post_comment", 댓글.getId()); // 요청이 댓글을 먼저 쥐었다면 여기서 못 얻고 실패한다
                댓글잠금.rollback();
            }
            글잠금.commit();
            return f.get(20, TimeUnit.SECONDS);
        } finally {
            pool.shutdownNow();
        }
    }

    @Test
    void 댓글_공감은_글을_먼저_잠그고_그동안_댓글은_잠그지_않는다() throws Exception {
        assertThat(글이_잠긴_동안_요청(put(likeUrl(댓글)))).isEqualTo(200);
        assertThat(likes.countById_CommentId(댓글.getId())).isEqualTo(1);
    }

    @Test
    void 댓글_공감_취소도_글을_먼저_잠그고_그동안_댓글은_잠그지_않는다() throws Exception {
        다른회원으로.perform(put(likeUrl(댓글))).andExpect(status().isOk());
        assertThat(글이_잠긴_동안_요청(delete(likeUrl(댓글)))).isEqualTo(200);
        assertThat(likes.countById_CommentId(댓글.getId())).isZero();
    }

    /** 답글(글 → 부모 댓글)과 그 댓글의 공감이 한꺼번에 와도 서로 기다리다 실패하지 않는다 — 500 이 없다. */
    @Test
    void 답글과_댓글_공감을_20번_겹쳐도_정상_응답과_404_409_만_나온다() throws Exception {
        for (int i = 0; i < 20; i++) {
            Post p = posts.save(new Post(자유, "겹침 글 " + i, "내용", 글쓴이));
            Comment c = comments.save(new Comment(p.getId(), null, 글쓴이, "겹침 댓글"));
            int n = 4;
            List<MockMvc> 사람들 = new ArrayList<>();
            for (int k = 0; k < n * 2; k++) {
                사람들.add(as(context, members.save(new Member("lo" + i + "x" + k, "겹침" + i + "번" + k, "해시"))));
            }
            ExecutorService pool = Executors.newFixedThreadPool(n * 2);
            CountDownLatch go = new CountDownLatch(1);
            List<Future<Integer>> 공감 = new ArrayList<>();
            List<Future<Integer>> 답글 = new ArrayList<>();
            for (int k = 0; k < n; k++) {
                MockMvc 누르는 = 사람들.get(k);
                MockMvc 쓰는 = 사람들.get(n + k);
                공감.add(pool.submit(() -> {
                    go.await();
                    return 누르는.perform(put(likeUrl(c))).andReturn().getResponse().getStatus();
                }));
                답글.add(pool.submit(() -> {
                    go.await();
                    return 쓰는.perform(post("/api/posts/" + p.getId() + "/comments").contentType(MediaType.APPLICATION_JSON)
                            .content("{\"content\":\"답글\",\"parentId\":" + c.getId() + "}")).andReturn().getResponse().getStatus();
                }));
            }
            go.countDown();
            for (Future<Integer> f : 공감) {
                assertThat(f.get(30, TimeUnit.SECONDS)).as("공감 응답 %d회차", i).isIn(200, 404, 409);
            }
            for (Future<Integer> f : 답글) {
                assertThat(f.get(30, TimeUnit.SECONDS)).as("답글 응답 %d회차", i).isIn(201, 404, 409);
            }
            pool.shutdown();
        }
    }

    /** 다른 처리가 글을 쥔 채 끝나지 않으면 잠금 대기가 끊긴다 — 관리자 주소가 아니어도 500 이 아니라 409 와 안내 문구다. */
    @Test
    void 관리자_주소_밖에서도_잠금을_못_얻으면_500이_아니라_409다() throws Exception {
        ExecutorService pool = Executors.newFixedThreadPool(2);
        try (Connection 글잠금 = dataSource.getConnection()) {
            잠근다(글잠금, "post", 글.getId());
            long 시작 = System.nanoTime();
            Future<MockHttpServletResponse> 공감 = pool.submit(() -> 다른회원으로.perform(put(likeUrl(댓글))).andReturn().getResponse());
            Future<MockHttpServletResponse> 댓글쓰기 = pool.submit(() -> 다른회원으로.perform(
                    post("/api/posts/" + 글.getId() + "/comments").contentType(MediaType.APPLICATION_JSON)
                            .content("{\"content\":\"기다리는 댓글\"}")).andReturn().getResponse());
            for (Future<MockHttpServletResponse> f : List.of(공감, 댓글쓰기)) {
                MockHttpServletResponse r = f.get(30, TimeUnit.SECONDS); // 잠금은 계속 쥐고 있다 — 요청이 스스로 끊겨야 한다
                assertThat(r.getStatus()).isEqualTo(409);
                // 잠금 대기는 5초에서 끊긴다 (#1299 · lock_timeout) — 바로 실패하지도, 끝없이 기다리지도 않는다
                assertThat(Duration.ofNanos(System.nanoTime() - 시작)).isBetween(Duration.ofMillis(4500), Duration.ofSeconds(20));
                assertThat(JsonPath.<String>read(r.getContentAsString(StandardCharsets.UTF_8), "$.message"))
                        .isEqualTo(ApiExceptionHandler.COLLIDED);
            }
            글잠금.rollback();
        } finally {
            pool.shutdownNow();
        }
        assertThat(likes.countById_CommentId(댓글.getId())).as("끊긴 요청은 남긴 것이 없다").isZero();
        assertThat(comments.findByPostIdOrderByIdAsc(글.getId())).hasSize(1);
    }
}
