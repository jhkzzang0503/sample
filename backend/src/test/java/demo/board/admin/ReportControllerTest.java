package demo.board.admin;

import static org.assertj.core.api.Assertions.assertThat;
import static org.springframework.security.test.web.servlet.request.SecurityMockMvcRequestPostProcessors.csrf;
import static org.springframework.security.test.web.servlet.setup.SecurityMockMvcConfigurers.springSecurity;
import static org.springframework.test.web.servlet.request.MockMvcRequestBuilders.delete;
import static org.springframework.test.web.servlet.request.MockMvcRequestBuilders.post;
import static org.springframework.test.web.servlet.result.MockMvcResultMatchers.content;
import static org.springframework.test.web.servlet.result.MockMvcResultMatchers.jsonPath;
import static org.springframework.test.web.servlet.result.MockMvcResultMatchers.status;

import demo.board.TestAuth;
import demo.board.comment.Comment;
import demo.board.comment.CommentRepository;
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
import java.util.concurrent.TimeUnit;
import org.junit.jupiter.api.AfterEach;
import org.junit.jupiter.api.BeforeEach;
import org.junit.jupiter.api.Test;
import org.springframework.beans.factory.annotation.Autowired;
import org.springframework.boot.test.context.SpringBootTest;
import org.springframework.http.MediaType;
import org.springframework.transaction.PlatformTransactionManager;
import org.springframework.transaction.support.TransactionTemplate;
import org.springframework.test.web.servlet.MockMvc;
import org.springframework.test.web.servlet.ResultActions;
import org.springframework.test.web.servlet.setup.MockMvcBuilders;
import org.springframework.web.context.WebApplicationContext;

/** 글 · 댓글 신고 (#1127) — 접수 · 중복 · 본인 것 · 사유 허용 목록 · 자세한 내용 길이(SEC-001) · 없는 것 · 로그인 · 겹친 요청 · 지운 글. */
@SpringBootTest
class ReportControllerTest {

    @Autowired WebApplicationContext context;
    @Autowired PostRepository posts;
    @Autowired MemberRepository members;
    @Autowired BoardRepository boards;
    @Autowired CommentRepository comments;
    @Autowired ReportRepository reports;
    @Autowired PlatformTransactionManager tm;

    Member 나;
    Member 남;
    Board 자유;
    Board 숨김;
    MockMvc 내가;
    MockMvc 남이;
    final List<Board> 만든판 = new ArrayList<>();

    private static MockMvc as(WebApplicationContext c, Member m) {
        return TestAuth.loggedIn(c, new MemberPrincipal(m.getId(), m.getLoginId(), m.getNickname()));
    }

    @BeforeEach
    void 준비() {
        reports.deleteAll();
        posts.deleteAll(); // 댓글 · 신고는 글과 함께 DB 가 지운다
        members.deleteAll();
        boards.findAll().stream().filter(Board::isHidden).forEach(b -> boards.delete(b));
        자유 = boards.findAll().stream().filter(b -> b.getName().equals("자유")).findFirst().orElseThrow();
        숨김 = boards.save(new Board("신고숨김판", true, false));
        만든판.add(숨김);
        나 = members.save(new Member("rept0001", "나나", "해시"));
        남 = members.save(new Member("rept0002", "남남", "해시"));
        내가 = as(context, 나);
        남이 = as(context, 남);
    }

    @AfterEach
    void 치움() {
        reports.deleteAll();
        posts.deleteAll();
        만든판.forEach(b -> boards.deleteById(b.getId()));
        만든판.clear();
    }

    private Post 글(Board b, Member m) {
        return posts.save(new Post(b, "글", "내용", m));
    }

    private Comment 댓글(Post p, Member m) {
        return comments.saveAndFlush(new Comment(p.getId(), null, m, "댓글"));
    }

    private static String 글주소(Post p) {
        return "/api/posts/" + p.getId() + "/report";
    }

    private static String 댓글주소(Comment c) {
        return "/api/comments/" + c.getId() + "/report";
    }

    private static ResultActions 보냄(MockMvc who, String url, String json) throws Exception {
        return who.perform(post(url).contentType(MediaType.APPLICATION_JSON).content(json));
    }

    private static String 본문(String reason) {
        return "{\"reason\":\"" + reason + "\"}";
    }

    @Test
    void 사유를_골라_글을_신고하면_접수된다() throws Exception {
        Post 글 = 글(자유, 남);
        보냄(내가, 글주소(글), "{\"reason\":\"ABUSE\",\"detail\":\"  욕설이 있어요  \"}")
                .andExpect(status().isCreated()).andExpect(jsonPath("$.reported").value(true))
                // 신고자 · 사유는 응답에 싣지 않는다
                .andExpect(content().string(org.hamcrest.Matchers.not(org.hamcrest.Matchers.containsString("rept0001"))));
        assertThat(reports.count()).isEqualTo(1);
        Report r = reports.findAll().get(0);
        assertThat(r.getReporterId()).isEqualTo(나.getId());
        assertThat(r.getPostId()).isEqualTo(글.getId());
        assertThat(r.getCommentId()).isNull();
        assertThat(r.getReason()).isEqualTo("ABUSE");
        assertThat(r.getDetail()).isEqualTo("욕설이 있어요"); // 앞뒤 공백은 지운다
        assertThat(r.getCreatedAt()).isNotNull();
    }

    @Test
    void 사유를_골라_댓글을_신고하면_접수되고_답글도_된다() throws Exception {
        Post 글 = 글(자유, 남);
        Comment 댓 = 댓글(글, 남);
        Comment 답 = comments.saveAndFlush(new Comment(글.getId(), 댓.getId(), 남, "답글"));
        보냄(내가, 댓글주소(댓), 본문("AD")).andExpect(status().isCreated());
        보냄(내가, 댓글주소(답), 본문("PRIVACY")).andExpect(status().isCreated());
        assertThat(reports.count()).isEqualTo(2);
        assertThat(reports.findAll()).allSatisfy(r -> {
            assertThat(r.getPostId()).isNull();
            assertThat(r.getDetail()).isNull(); // 자세한 내용은 선택
        });
    }

    @Test
    void 같은_대상을_두_번_신고하면_거부하고_한_건만_남는다_다른_사람은_따로_된다() throws Exception {
        Post 글 = 글(자유, 남);
        Comment 댓 = 댓글(글, 남);
        보냄(내가, 글주소(글), 본문("AD")).andExpect(status().isCreated());
        보냄(내가, 글주소(글), 본문("ETC")).andExpect(status().isConflict()).andExpect(jsonPath("$.message").value("이미 신고했습니다"));
        보냄(내가, 댓글주소(댓), 본문("AD")).andExpect(status().isCreated());
        보냄(내가, 댓글주소(댓), 본문("AD")).andExpect(status().isConflict());
        assertThat(reports.count()).isEqualTo(2);
        Member 셋째 = members.save(new Member("rept0003", "셋째", "해시"));
        보냄(as(context, 셋째), 글주소(글), 본문("AD")).andExpect(status().isCreated());
        assertThat(reports.count()).isEqualTo(3);
        // 글을 신고했다고 그 글의 댓글까지 신고한 것은 아니다 — 위에서 댓글은 따로 접수됐다
    }

    @Test
    void 본인_글_댓글은_신고할_수_없다() throws Exception {
        Post 내글 = 글(자유, 나);
        Comment 내댓 = 댓글(내글, 나);
        보냄(내가, 글주소(내글), 본문("AD")).andExpect(status().isForbidden());
        보냄(내가, 댓글주소(내댓), 본문("AD")).andExpect(status().isForbidden());
        assertThat(reports.count()).isZero();
        // 남은 내 글을 신고할 수 있다
        보냄(남이, 글주소(내글), 본문("AD")).andExpect(status().isCreated());
    }

    @Test
    void 사유는_허용_목록만_받는다() throws Exception {
        Post 글 = 글(자유, 남);
        for (String 값 : new String[] {"ad", "OTHER", "", " ", "AD OR 1=1"}) {
            보냄(내가, 글주소(글), "{\"reason\":\"" + 값 + "\"}").andExpect(status().isBadRequest());
        }
        보냄(내가, 글주소(글), "{}").andExpect(status().isBadRequest());
        보냄(내가, 글주소(글), "{\"reason\":null}").andExpect(status().isBadRequest());
        assertThat(reports.count()).isZero();
        for (String 값 : new String[] {"AD", "ABUSE", "PRIVACY", "ETC"}) {
            Post 다른글 = 글(자유, 남);
            보냄(내가, 글주소(다른글), 본문(값)).andExpect(status().isCreated());
        }
        assertThat(reports.count()).isEqualTo(4);
    }

    @Test
    void 자세한_내용_길이_한도를_서버에서_다시_본다() throws Exception {
        Post 글 = 글(자유, 남);
        // 200자는 되고 201자는 안 된다 — 앞뒤 공백은 세지 않는다
        String 이백 = "가".repeat(200);
        보냄(내가, 글주소(글), "{\"reason\":\"AD\",\"detail\":\"" + 이백 + "201\"}").andExpect(status().isBadRequest())
                .andExpect(jsonPath("$.message").value("자세한 내용은 200자 이하로 입력하세요"));
        보냄(내가, 글주소(글), "{\"reason\":\"AD\",\"detail\":\"" + "가".repeat(201) + "\"}").andExpect(status().isBadRequest());
        assertThat(reports.count()).isZero();
        보냄(내가, 글주소(글), "{\"reason\":\"AD\",\"detail\":\"  " + 이백 + "  \"}").andExpect(status().isCreated());
        assertThat(reports.findAll().get(0).getDetail()).isEqualTo(이백);
        // 이모지처럼 두 칸을 쓰는 글자는 한 글자로 센다 — 200자는 되고 201자는 안 된다
        Post 둘째 = 글(자유, 남);
        String 이모지 = "😀".repeat(200);
        보냄(내가, 글주소(둘째), "{\"reason\":\"AD\",\"detail\":\"" + 이모지 + "\"}").andExpect(status().isCreated());
        Post 셋째 = 글(자유, 남);
        보냄(내가, 글주소(셋째), "{\"reason\":\"AD\",\"detail\":\"" + 이모지 + "😀\"}").andExpect(status().isBadRequest());
        // 공백뿐인 자세한 내용은 없는 것으로 둔다
        Post 넷째 = 글(자유, 남);
        보냄(내가, 글주소(넷째), "{\"reason\":\"AD\",\"detail\":\"   \"}").andExpect(status().isCreated());
        assertThat(reports.findAll()).anyMatch(r -> 넷째.getId().equals(r.getPostId()) && r.getDetail() == null);
    }

    @Test
    void 없는_글_댓글_지운_댓글_숨긴_게시판은_404() throws Exception {
        보냄(내가, "/api/posts/999999/report", 본문("AD")).andExpect(status().isNotFound());
        보냄(내가, "/api/comments/999999/report", 본문("AD")).andExpect(status().isNotFound());
        Post 숨은글 = 글(숨김, 남);
        보냄(내가, 글주소(숨은글), 본문("AD")).andExpect(status().isNotFound());
        Comment 숨은댓 = 댓글(숨은글, 남);
        보냄(내가, 댓글주소(숨은댓), 본문("AD")).andExpect(status().isNotFound());
        Post 글 = 글(자유, 남);
        Comment 댓 = 댓글(글, 남);
        남이.perform(delete("/api/comments/" + 댓.getId())).andExpect(status().isNoContent());
        보냄(내가, 댓글주소(댓), 본문("AD")).andExpect(status().isNotFound());
        assertThat(reports.count()).isZero();
    }

    @Test
    void 로그인하지_않으면_거부한다() throws Exception {
        Post 글 = 글(자유, 남);
        Comment 댓 = 댓글(글, 남);
        MockMvc 익명 = MockMvcBuilders.webAppContextSetup(context).apply(springSecurity()).build();
        익명.perform(post(글주소(글)).with(csrf()).contentType(MediaType.APPLICATION_JSON).content(본문("AD"))).andExpect(status().isUnauthorized());
        익명.perform(post(댓글주소(댓)).with(csrf()).contentType(MediaType.APPLICATION_JSON).content(본문("AD"))).andExpect(status().isUnauthorized());
        assertThat(reports.count()).isZero();
    }

    @Test
    void 같은_사람이_동시에_두_번_보내도_한_건만_접수되고_나머지는_409다_500이_없다() throws Exception {
        Post 글 = 글(자유, 남);
        Comment 댓 = 댓글(글, 남);
        for (String url : new String[] {글주소(글), 댓글주소(댓)}) {
            int n = 6;
            ExecutorService pool = Executors.newFixedThreadPool(n);
            try {
                CountDownLatch 출발 = new CountDownLatch(1);
                List<Future<Integer>> 결과 = new ArrayList<>();
                for (int i = 0; i < n; i++) {
                    결과.add(pool.submit(() -> {
                        출발.await();
                        return 보냄(내가, url, 본문("AD")).andReturn().getResponse().getStatus();
                    }));
                }
                출발.countDown();
                List<Integer> 코드 = new ArrayList<>();
                for (Future<Integer> f : 결과) {
                    코드.add(f.get());
                }
                assertThat(코드).containsOnly(201, 409);
                assertThat(코드.stream().filter(c -> c == 201).count()).isEqualTo(1);
            } finally {
                pool.shutdownNow();
            }
        }
        assertThat(reports.count()).isEqualTo(2);
    }

    @Test
    void 지운_글은_404이고_지운_글의_신고와_내용_사본은_남는다_댓글도_마찬가지다() throws Exception {
        Post 글 = 글(자유, 남);
        Post 지울글 = 글(자유, 남);
        Comment 댓 = 댓글(글, 남);
        보냄(내가, 글주소(지울글), 본문("AD")).andExpect(status().isCreated());
        보냄(내가, 댓글주소(댓), 본문("AD")).andExpect(status().isCreated());
        남이.perform(delete("/api/posts/" + 지울글.getId())).andExpect(status().isNoContent());
        // 글을 지워도 신고는 지워지지 않는다 (#1128) — 대상 칸만 비고 신고할 때의 제목 · 내용 · 쓴 사람이 남는다
        assertThat(reports.count()).isEqualTo(2);
        Report 글신고 = reports.findAll().stream().filter(r -> "POST".equals(r.getTargetKind())).findFirst().orElseThrow();
        assertThat(글신고.getPostId()).isNull();
        assertThat(글신고.getTargetTitle()).isEqualTo("글");
        assertThat(글신고.getTargetContent()).isEqualTo("내용");
        assertThat(글신고.getTargetAuthor()).isEqualTo("남남");
        assertThat(글신고.getTargetAuthorId()).isEqualTo(남.getId());
        assertThat(글신고.getStatus()).isEqualTo("WAIT");
        보냄(내가, 글주소(지울글), 본문("AD")).andExpect(status().isNotFound());
        // 댓글을 지워도 행이 남으므로 신고도 남고, 내용 사본은 지우기 전의 것이다
        남이.perform(delete("/api/comments/" + 댓.getId())).andExpect(status().isNoContent());
        assertThat(reports.count()).isEqualTo(2);
        Report 댓신고 = reports.findAll().stream().filter(r -> "COMMENT".equals(r.getTargetKind())).findFirst().orElseThrow();
        assertThat(댓신고.getCommentId()).isEqualTo(댓.getId());
        assertThat(댓신고.getTargetContent()).isEqualTo("댓글");
        assertThat(댓신고.getTargetTitle()).isEqualTo("글");
    }

    /** 다른 트랜잭션이 글을 지우고 커밋을 미루는 동안 신고를 보낸다 — 신고는 글 행 잠금에서 기다렸다가 커밋 뒤 404 를 받고 신고는 남지 않는다. */
    private void 지우는_사이_신고(Runnable 지움, java.util.function.Supplier<Integer> 신고) throws Exception {
        TransactionTemplate tt = new TransactionTemplate(tm);
        CountDownLatch 지웠다 = new CountDownLatch(1);
        CountDownLatch 커밋해도_된다 = new CountDownLatch(1);
        ExecutorService pool = Executors.newFixedThreadPool(2);
        try {
            Future<?> 삭제 = pool.submit(() -> tt.executeWithoutResult(st -> {
                지움.run();
                지웠다.countDown();
                try {
                    커밋해도_된다.await(10, TimeUnit.SECONDS);
                } catch (InterruptedException e) {
                    Thread.currentThread().interrupt();
                }
            }));
            assertThat(지웠다.await(10, TimeUnit.SECONDS)).isTrue();
            Future<Integer> 결과 = pool.submit(() -> 신고.get());
            Thread.sleep(500);
            assertThat(결과.isDone()).as("지우는 트랜잭션이 끝나기 전에는 신고가 끝나지 않고 기다린다").isFalse();
            커밋해도_된다.countDown();
            삭제.get(10, TimeUnit.SECONDS);
            assertThat(결과.get(10, TimeUnit.SECONDS)).isEqualTo(404);
        } finally {
            커밋해도_된다.countDown();
            pool.shutdownNow();
        }
        assertThat(reports.count()).isZero();
    }

    @Test
    void 글을_지우는_중에_온_글_신고는_기다렸다가_커밋_뒤_404이고_신고는_남지_않는다() throws Exception {
        Post 글 = 글(자유, 남);
        지우는_사이_신고(
                () -> {
                    posts.deleteById(글.getId());
                    posts.flush();
                },
                () -> {
                    try {
                        return 보냄(내가, 글주소(글), 본문("AD")).andReturn().getResponse().getStatus();
                    } catch (Exception e) {
                        throw new IllegalStateException(e);
                    }
                });
    }

    @Test
    void 글을_지우는_중에_온_댓글_신고도_기다렸다가_커밋_뒤_404이고_신고는_남지_않는다() throws Exception {
        Post 글 = 글(자유, 남);
        Comment 댓 = 댓글(글, 남);
        지우는_사이_신고(
                () -> {
                    posts.deleteById(글.getId());
                    posts.flush();
                },
                () -> {
                    try {
                        return 보냄(내가, 댓글주소(댓), 본문("AD")).andReturn().getResponse().getStatus();
                    } catch (Exception e) {
                        throw new IllegalStateException(e);
                    }
                });
    }
}
