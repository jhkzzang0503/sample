package demo.board;

import static org.assertj.core.api.Assertions.assertThat;
import static org.springframework.test.web.servlet.request.MockMvcRequestBuilders.delete;
import static org.springframework.test.web.servlet.request.MockMvcRequestBuilders.get;
import static org.springframework.test.web.servlet.request.MockMvcRequestBuilders.post;
import static org.springframework.test.web.servlet.request.MockMvcRequestBuilders.put;
import static org.springframework.test.web.servlet.result.MockMvcResultMatchers.jsonPath;
import static org.springframework.test.web.servlet.result.MockMvcResultMatchers.status;

import com.jayway.jsonpath.JsonPath;
import jakarta.servlet.http.Cookie;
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
import org.springframework.boot.test.autoconfigure.web.servlet.AutoConfigureMockMvc;
import org.springframework.boot.test.context.SpringBootTest;
import org.springframework.boot.test.context.TestConfiguration;
import org.springframework.context.annotation.Import;
import org.springframework.http.MediaType;
import org.springframework.jdbc.core.JdbcTemplate;
import org.springframework.mock.web.MockHttpSession;
import org.springframework.test.web.servlet.MockMvc;
import org.springframework.test.web.servlet.MvcResult;
import org.springframework.test.web.servlet.request.MockHttpServletRequestBuilder;
import org.springframework.web.bind.annotation.GetMapping;
import org.springframework.web.bind.annotation.RestController;

/**
 * 관리자 화면 — 신고 처리 · 글 · 댓글 숨김 · 회원 이용 정지 · 처리 기록 (#1128).
 * 로그인 · CSRF 는 실제 경로로 한다(정지 시험은 실제 세션이 필요하다). 관리자는 설정 목록의 boss0001 하나.
 */
@SpringBootTest(properties = "board.admin-login-ids=boss0001,boss0002")
@AutoConfigureMockMvc
@Import(AdminModerationTest.Probe.class)
class AdminModerationTest {

    static final String PW = "passw0rd1";

    /** 메서드 확인이 빠진 관리자 주소 — 공통 설정이 막는지 보려고 시험에서만 둔다. */
    @TestConfiguration
    static class Probe {
        @RestController
        static class ProbeController {
            @GetMapping("/api/admin/probe")
            String open() {
                return "열림";
            }
        }
    }

    @Autowired MockMvc mvc;
    @Autowired PostRepository posts;
    @Autowired MemberRepository members;
    @Autowired BoardRepository boards;
    @Autowired CommentRepository comments;
    @Autowired ReportRepository reports;
    @Autowired AdminActionRepository actions;
    @Autowired JdbcTemplate jdbc;

    Board 자유;

    @BeforeEach
    @AfterEach
    void 비우기() {
        jdbc.update("update post set hidden = false"); // 숨긴 글은 엔티티로 지워지지 않으니 먼저 푼다
        reports.deleteAll();
        actions.deleteAll();
        posts.deleteAll();
        members.deleteAll();
        자유 = boards.findAll().stream().filter(b -> b.getName().equals("자유")).findFirst().orElseThrow();
    }

    // ── 도우미 ──

    private Cookie xsrf() throws Exception {
        return mvc.perform(get("/api/auth/me")).andReturn().getResponse().getCookie("XSRF-TOKEN");
    }

    private void 가입(String id, String nick) throws Exception {
        Cookie c = xsrf();
        mvc.perform(post("/api/auth/signup").cookie(c).header("X-XSRF-TOKEN", c.getValue())
                .contentType(MediaType.APPLICATION_JSON)
                .content("{\"loginId\":\"" + id + "\",\"nickname\":\"" + nick + "\",\"password\":\"" + PW + "\"}"))
                .andExpect(status().isCreated());
    }

    private record Login(MockHttpSession session, Cookie xsrf) {
    }

    private Login 로그인(String id) throws Exception {
        Cookie c = xsrf();
        MvcResult r = mvc.perform(post("/api/auth/login").cookie(c).header("X-XSRF-TOKEN", c.getValue())
                .contentType(MediaType.APPLICATION_JSON)
                .content("{\"loginId\":\"" + id + "\",\"password\":\"" + PW + "\"}"))
                .andExpect(status().isOk()).andReturn();
        return new Login((MockHttpSession) r.getRequest().getSession(false), r.getResponse().getCookie("XSRF-TOKEN"));
    }

    private Login 가입하고_로그인(String id, String nick) throws Exception {
        가입(id, nick);
        return 로그인(id);
    }

    private static MockHttpServletRequestBuilder 쓰기(MockHttpServletRequestBuilder b, Login l, String body) {
        return b.session(l.session()).cookie(l.xsrf()).header("X-XSRF-TOKEN", l.xsrf().getValue())
                .contentType(MediaType.APPLICATION_JSON).content(body);
    }

    private static MockHttpServletRequestBuilder 읽기(MockHttpServletRequestBuilder b, Login l) {
        return b.session(l.session());
    }

    private Member 회원(String id) {
        return members.findByLoginId(id).orElseThrow();
    }

    /** 작성자가 쓴 글에 신고 하나를 DB 에 직접 만든다(접수 경로는 #1127 이 시험한다) — 사본은 접수 때와 같게 채운다. */
    private Report 신고(Post p, Member reporter) {
        return reports.saveAndFlush(new Report(reporter.getId(), p.getId(), null, "AD", "광고예요",
                p.getTitle(), p.getContent(), p.memberId(), p.getAuthor()));
    }

    private Report 댓글신고(Comment c, Post p, Member reporter) {
        return reports.saveAndFlush(new Report(reporter.getId(), null, c.getId(), "ABUSE", null,
                p.getTitle(), c.getContent(), c.getMember().getId(), c.getMember().getNickname()));
    }

    private void 상태(Login admin, long reportId, String to, int expect) throws Exception {
        mvc.perform(쓰기(put("/api/admin/reports/" + reportId + "/status"), admin, "{\"status\":\"" + to + "\"}"))
                .andExpect(status().is(expect));
    }

    private int 글목록수(Login who) throws Exception {
        MvcResult r = mvc.perform(읽기(get("/api/posts?size=50"), who)).andExpect(status().isOk()).andReturn();
        return JsonPath.<Integer>read(r.getResponse().getContentAsString(java.nio.charset.StandardCharsets.UTF_8), "$.totalElements");
    }

    // ── 일반 회원의 접근 ──

    @Test
    void 일반_회원은_관리자_주소를_모두_서버에서_거부당한다() throws Exception {
        Login user = 가입하고_로그인("normal01", "일반인");
        mvc.perform(읽기(get("/api/admin/reports"), user)).andExpect(status().isForbidden()).andExpect(jsonPath("$.message").value("관리자만 쓸 수 있습니다"));
        mvc.perform(쓰기(put("/api/admin/reports/1/status"), user, "{\"status\":\"HIDE\"}")).andExpect(status().isForbidden());
        mvc.perform(읽기(get("/api/admin/members"), user)).andExpect(status().isForbidden());
        mvc.perform(쓰기(put("/api/admin/members/1/suspended"), user, "{\"suspended\":true}")).andExpect(status().isForbidden());
        mvc.perform(읽기(get("/api/admin/log"), user)).andExpect(status().isForbidden());
        // 로그인하지 않은 요청은 401
        mvc.perform(get("/api/admin/reports")).andExpect(status().isUnauthorized());
    }

    @Test
    void 메서드_확인이_빠진_관리자_주소도_공통_설정이_일반_회원을_막는다() throws Exception {
        Login user = 가입하고_로그인("normal01", "일반인");
        mvc.perform(읽기(get("/api/admin/probe"), user)).andExpect(status().isForbidden());
        Login admin = 가입하고_로그인("boss0001", "관리인");
        mvc.perform(읽기(get("/api/admin/probe"), admin)).andExpect(status().isOk());
    }

    @Test
    void 관리자_판정은_요청마다_세션의_권한으로_실린다() throws Exception {
        Login admin = 가입하고_로그인("boss0001", "관리인");
        for (int i = 0; i < 3; i++) { // 같은 세션으로 여러 번 — 매번 권한이 실려 열린다
            mvc.perform(읽기(get("/api/admin/reports"), admin)).andExpect(status().isOk());
        }
        // 세션 없이는 열리지 않는다
        mvc.perform(get("/api/admin/reports")).andExpect(status().isUnauthorized());
    }

    // ── 숨김 · 해제 · 처리 기록 ──

    @Test
    void 신고된_글을_숨기면_어디서도_안_보이고_풀면_그대로_돌아온다_기록이_남는다() throws Exception {
        Login admin = 가입하고_로그인("boss0001", "관리인");
        Login 신고자 = 가입하고_로그인("report01", "신고자");
        가입("writer01", "글쓴이");
        Member 글쓴이 = 회원("writer01");
        Post 글 = posts.save(new Post(자유, "숨길 글", "본문", 글쓴이));
        Post 다른글 = posts.save(new Post(자유, "다른 글", "본문", 글쓴이));
        Comment 댓 = comments.saveAndFlush(new Comment(글.getId(), null, 글쓴이, "댓글"));
        Report r = 신고(글, 회원("report01"));
        mvc.perform(쓰기(put("/api/posts/" + 글.getId() + "/save"), 신고자, "")).andExpect(status().isOk());

        assertThat(글목록수(신고자)).isEqualTo(2);
        상태(admin, r.getId(), "HIDE", 200);

        // 모두에게 없는 글과 같다 — 쓴 사람 포함(관리자 화면에서만 보인다)
        mvc.perform(읽기(get("/api/posts/" + 글.getId()), 신고자)).andExpect(status().isNotFound());
        mvc.perform(읽기(get("/api/posts/" + 글.getId()), admin)).andExpect(status().isNotFound());
        mvc.perform(읽기(get("/api/posts/" + 글.getId() + "/comments"), 신고자)).andExpect(status().isNotFound());
        mvc.perform(쓰기(put("/api/posts/" + 글.getId()), 신고자, "{\"title\":\"t\",\"content\":\"c\",\"boardId\":" + 자유.getId() + "}")).andExpect(status().isNotFound());
        mvc.perform(쓰기(delete("/api/posts/" + 글.getId()), 신고자, "")).andExpect(status().isNotFound());
        mvc.perform(쓰기(put("/api/posts/" + 글.getId() + "/reaction"), 신고자, "{\"kind\":\"LIKE\"}")).andExpect(status().isNotFound());
        mvc.perform(쓰기(put("/api/posts/" + 글.getId() + "/save"), 신고자, "")).andExpect(status().isNotFound());
        mvc.perform(쓰기(post("/api/posts/" + 글.getId() + "/report"), 신고자, "{\"reason\":\"AD\"}")).andExpect(status().isNotFound());
        mvc.perform(쓰기(post("/api/posts/" + 글.getId() + "/comments"), 신고자, "{\"content\":\"새 댓글\"}")).andExpect(status().isNotFound());
        assertThat(글목록수(신고자)).isEqualTo(1);
        mvc.perform(읽기(get("/api/posts/search?q=숨길"), 신고자)).andExpect(jsonPath("$.totalElements").value(0));
        mvc.perform(읽기(get("/api/me/saves"), 신고자)).andExpect(jsonPath("$.totalElements").value(0));
        mvc.perform(읽기(get("/api/home/posts?sort=latest"), 신고자)).andExpect(jsonPath("$.posts.length()").value(1));
        assertThat(posts.findById(글.getId())).isEmpty();
        assertThat(jdbc.queryForObject("select hidden from post where id = ?", Boolean.class, 글.getId())).isTrue(); // 지우지 않는다

        // 풀면 그대로 돌아온다 — 저장 · 댓글도
        상태(admin, r.getId(), "WAIT", 200);
        mvc.perform(읽기(get("/api/posts/" + 글.getId()), 신고자)).andExpect(status().isOk()).andExpect(jsonPath("$.title").value("숨길 글"));
        mvc.perform(읽기(get("/api/posts/" + 글.getId() + "/comments"), 신고자)).andExpect(jsonPath("$.length()").value(1));
        mvc.perform(읽기(get("/api/me/saves"), 신고자)).andExpect(jsonPath("$.totalElements").value(1));
        assertThat(글목록수(신고자)).isEqualTo(2);
        assertThat(다른글.getId()).isNotNull();
        assertThat(댓.getId()).isNotNull();

        // 처리 기록 — 누가 · 무엇을 · 전후, 글 내용은 없다
        MvcResult log = mvc.perform(읽기(get("/api/admin/log"), admin)).andExpect(status().isOk())
                .andExpect(jsonPath("$.length()").value(2)).andReturn();
        String body = log.getResponse().getContentAsString(java.nio.charset.StandardCharsets.UTF_8);
        assertThat(body).doesNotContain("본문").doesNotContain("숨길 글");
        assertThat(JsonPath.<String>read(body, "$[1].by")).isEqualTo("관리인");
        assertThat(JsonPath.<String>read(body, "$[1].what")).isEqualTo("글 #" + 글.getId() + " (글쓴이)");
        assertThat(JsonPath.<String>read(body, "$[1].before")).isEqualTo("보임");
        assertThat(JsonPath.<String>read(body, "$[1].after")).isEqualTo("숨김");
        assertThat(JsonPath.<String>read(body, "$[0].before")).isEqualTo("숨김");
        assertThat(JsonPath.<String>read(body, "$[0].after")).isEqualTo("보임");
    }

    @Test
    void 숨긴_글의_사진은_바로_막히고_되살리면_바로_열린다() throws Exception {
        Login admin = 가입하고_로그인("boss0001", "관리인");
        Login 구경꾼 = 가입하고_로그인("viewer01", "구경꾼");
        가입("writer01", "글쓴이");
        Member 글쓴이 = 회원("writer01");
        Post 글 = posts.save(new Post(자유, "사진 글", "본문", 글쓴이));
        String name = "a".repeat(32) + ".png";
        jdbc.update("insert into image (owner_id, post_id, stored_name, content_type, byte_size, used, sort_order, kind, created_at) "
                + "values (?, ?, ?, 'image/png', 3, true, 0, 'POST', current_timestamp)", 글쓴이.getId(), 글.getId(), name);
        // 파일이 없으면 404 라 열림 여부는 「글이 보이는가」 가 아니라 파일 읽기까지 본다 — 파일을 둔다
        java.nio.file.Path dir = java.nio.file.Path.of("build/test-uploads").toAbsolutePath();
        java.nio.file.Files.createDirectories(dir);
        java.nio.file.Files.write(dir.resolve(name), new byte[] {1, 2, 3});
        try {
            Report r = 신고(글, 회원("viewer01"));
            mvc.perform(읽기(get("/api/images/" + name), 구경꾼)).andExpect(status().isOk());
            상태(admin, r.getId(), "HIDE", 200);
            mvc.perform(읽기(get("/api/images/" + name), 구경꾼)).andExpect(status().isNotFound());
            assertThat(java.nio.file.Files.exists(dir.resolve(name))).isTrue(); // 파일은 지우지 않는다
            상태(admin, r.getId(), "WAIT", 200);
            mvc.perform(읽기(get("/api/images/" + name), 구경꾼)).andExpect(status().isOk());
        } finally {
            java.nio.file.Files.deleteIfExists(dir.resolve(name));
            jdbc.update("delete from image where stored_name = ?", name);
        }
    }

    @Test
    void 댓글을_숨기면_지운_댓글처럼_자리만_남고_답글이_없으면_빠진다_풀면_돌아온다() throws Exception {
        Login admin = 가입하고_로그인("boss0001", "관리인");
        Login 보는이 = 가입하고_로그인("viewer01", "보는이");
        가입("writer01", "글쓴이");
        Member 글쓴이 = 회원("writer01");
        Post 글 = posts.save(new Post(자유, "글", "본문", 글쓴이));
        Comment 부모 = comments.saveAndFlush(new Comment(글.getId(), null, 글쓴이, "숨길 댓글"));
        Comment 답 = comments.saveAndFlush(new Comment(글.getId(), 부모.getId(), 글쓴이, "답글"));
        Comment 혼자 = comments.saveAndFlush(new Comment(글.getId(), null, 글쓴이, "혼자 있는 댓글"));
        Report r1 = 댓글신고(부모, 글, 회원("viewer01"));
        Report r2 = 댓글신고(혼자, 글, 회원("viewer01"));

        상태(admin, r1.getId(), "HIDE", 200);
        상태(admin, r2.getId(), "HIDE", 200);
        MvcResult res = mvc.perform(읽기(get("/api/posts/" + 글.getId() + "/comments"), 보는이)).andExpect(status().isOk())
                .andExpect(jsonPath("$.length()").value(2)).andReturn();
        String body = res.getResponse().getContentAsString(java.nio.charset.StandardCharsets.UTF_8);
        assertThat(body).doesNotContain("숨길 댓글").doesNotContain("혼자 있는 댓글");
        assertThat(JsonPath.<Boolean>read(body, "$[0].deleted")).isTrue(); // 자리만 남은 부모
        assertThat(JsonPath.<String>read(body, "$[1].content")).isEqualTo("답글");
        mvc.perform(읽기(get("/api/posts/" + 글.getId()), 보는이)).andExpect(jsonPath("$.commentCount").value(1));
        mvc.perform(쓰기(put("/api/comments/" + 부모.getId() + "/like"), 보는이, "")).andExpect(status().isNotFound());
        mvc.perform(쓰기(delete("/api/comments/" + 부모.getId()), 보는이, "")).andExpect(status().isNotFound());
        assertThat(답.getId()).isNotNull();

        상태(admin, r1.getId(), "WAIT", 200);
        mvc.perform(읽기(get("/api/posts/" + 글.getId() + "/comments"), 보는이)).andExpect(jsonPath("$.length()").value(2)); // 혼자 있던 댓글은 아직 숨김
        mvc.perform(읽기(get("/api/posts/" + 글.getId()), 보는이)).andExpect(jsonPath("$.commentCount").value(2));
    }

    @Test
    void 글을_숨기면_같은_글의_기다리는_신고도_함께_숨김이_되고_풀면_모두_기다림으로_돌아온다() throws Exception {
        Login admin = 가입하고_로그인("boss0001", "관리인");
        가입("a0000001", "가가");
        가입("b0000001", "나나");
        가입("writer01", "글쓴이");
        Post 글 = posts.save(new Post(자유, "글", "본문", 회원("writer01")));
        Report r1 = 신고(글, 회원("a0000001"));
        Report r2 = 신고(글, 회원("b0000001"));
        상태(admin, r1.getId(), "HIDE", 200);
        assertThat(reports.findById(r1.getId()).orElseThrow().getStatus()).isEqualTo("HIDE");
        assertThat(reports.findById(r2.getId()).orElseThrow().getStatus()).isEqualTo("HIDE");
        assertThat(reports.findById(r1.getId()).orElseThrow().getHandledBy()).isEqualTo(회원("boss0001").getId());
        // 같은 요청을 다시 보내도 결과가 같고 기록이 겹쳐 남지 않는다
        상태(admin, r1.getId(), "HIDE", 200);
        assertThat(actions.count()).isEqualTo(1);
        상태(admin, r2.getId(), "WAIT", 200); // 다른 신고 줄에서 풀어도 글이 돌아온다
        assertThat(reports.findById(r1.getId()).orElseThrow().getStatus()).isEqualTo("WAIT");
        assertThat(posts.findById(글.getId())).isPresent();
        mvc.perform(읽기(get("/api/admin/reports"), admin)).andExpect(jsonPath("$.open").value(2));
    }

    @Test
    void 문제없음_처리는_글을_건드리지_않고_다시_처리할_수_있다_처리된_것을_바로_바꾸려면_409() throws Exception {
        Login admin = 가입하고_로그인("boss0001", "관리인");
        가입("a0000001", "가가");
        가입("writer01", "글쓴이");
        Post 글 = posts.save(new Post(자유, "글", "본문", 회원("writer01")));
        Report r = 신고(글, 회원("a0000001"));
        상태(admin, r.getId(), "PASS", 200);
        assertThat(posts.findById(글.getId())).isPresent();
        상태(admin, r.getId(), "HIDE", 409); // 문제없음에서 곧바로 숨김은 안 된다 — 먼저 되돌린다
        상태(admin, r.getId(), "WAIT", 200);
        상태(admin, r.getId(), "HIDE", 200);
        상태(admin, r.getId(), "PASS", 409); // 숨김에서 곧바로 문제없음도
        상태(admin, 999999, "HIDE", 404);
        mvc.perform(쓰기(put("/api/admin/reports/" + r.getId() + "/status"), admin, "{\"status\":\"DELETE\"}")).andExpect(status().isBadRequest());
        mvc.perform(쓰기(put("/api/admin/reports/" + r.getId() + "/status"), admin, "{}")).andExpect(status().isBadRequest());
    }

    // ── 두 관리자가 동시에 ──

    @Test
    void 두_관리자가_같은_신고를_동시에_처리하면_한쪽만_이기고_기록이_하나다() throws Exception {
        Login a = 가입하고_로그인("boss0001", "관리인");
        Login b = 가입하고_로그인("boss0002", "부관리");
        가입("rep00001", "신고자");
        가입("writer01", "글쓴이");
        Post 글 = posts.save(new Post(자유, "글", "본문", 회원("writer01")));
        Report r = 신고(글, 회원("rep00001"));
        // 같은 처리(숨김)를 동시에 — 둘 다 성공하고 기록은 하나
        int[] same = 동시에(a, "HIDE", b, "HIDE", r.getId());
        assertThat(same).containsExactly(200, 200);
        assertThat(actions.count()).isEqualTo(1);
        상태(a, r.getId(), "WAIT", 200);
        actions.deleteAll();
        // 다른 처리(숨김 대 문제없음)를 동시에 — 한쪽만 이기고 진 쪽은 409, 기록은 이긴 것 하나
        int[] diff = 동시에(a, "HIDE", b, "PASS", r.getId());
        assertThat(diff).containsExactlyInAnyOrder(200, 409);
        assertThat(actions.count()).isEqualTo(1);
        String now = reports.findById(r.getId()).orElseThrow().getStatus();
        assertThat(now).isIn("HIDE", "PASS");
        assertThat(posts.findById(글.getId()).isPresent()).isEqualTo("PASS".equals(now));
    }

    private int[] 동시에(Login a, String ta, Login b, String tb, long id) throws Exception {
        ExecutorService pool = Executors.newFixedThreadPool(2);
        try {
            CountDownLatch go = new CountDownLatch(1);
            List<Future<Integer>> fs = new ArrayList<>();
            for (Object[] who : new Object[][] {{a, ta}, {b, tb}}) {
                fs.add(pool.submit(() -> {
                    go.await();
                    return mvc.perform(쓰기(put("/api/admin/reports/" + id + "/status"), (Login) who[0], "{\"status\":\"" + who[1] + "\"}"))
                            .andReturn().getResponse().getStatus();
                }));
            }
            go.countDown();
            return new int[] {fs.get(0).get(20, TimeUnit.SECONDS), fs.get(1).get(20, TimeUnit.SECONDS)};
        } finally {
            pool.shutdownNow();
        }
    }

    // ── 쓴 사람이 지우거나 고친 뒤에도 남는 신고 ──

    @Test
    void 쓴_사람이_글을_지우거나_고쳐도_신고할_때의_제목_내용_쓴_사람이_남는다() throws Exception {
        Login admin = 가입하고_로그인("boss0001", "관리인");
        Login 쓴이 = 가입하고_로그인("writer01", "글쓴이");
        가입("rep00001", "신고자");
        Post 지울글 = posts.save(new Post(자유, "지울 글 제목", "지울 글 내용", 회원("writer01")));
        Post 고칠글 = posts.save(new Post(자유, "고칠 글 제목", "고칠 글 내용", 회원("writer01")));
        Post 글 = posts.save(new Post(자유, "댓글이 달린 글", "본문", 회원("writer01")));
        Comment 지울댓 = comments.saveAndFlush(new Comment(글.getId(), null, 회원("writer01"), "지울 댓글 내용"));
        Report r1 = 신고(지울글, 회원("rep00001"));
        Report r2 = 신고(고칠글, 회원("rep00001"));
        Report r3 = 댓글신고(지울댓, 글, 회원("rep00001"));

        mvc.perform(쓰기(delete("/api/posts/" + 지울글.getId()), 쓴이, "")).andExpect(status().isNoContent());
        mvc.perform(쓰기(put("/api/posts/" + 고칠글.getId()), 쓴이, "{\"title\":\"바꾼 제목\",\"content\":\"바꾼 내용\",\"boardId\":" + 자유.getId() + "}")).andExpect(status().isOk());
        mvc.perform(쓰기(delete("/api/comments/" + 지울댓.getId()), 쓴이, "")).andExpect(status().isNoContent());

        assertThat(reports.count()).isEqualTo(3); // 글을 지워도 신고는 지워지지 않는다
        MvcResult res = mvc.perform(읽기(get("/api/admin/reports"), admin)).andExpect(status().isOk()).andReturn();
        String body = res.getResponse().getContentAsString(java.nio.charset.StandardCharsets.UTF_8);
        // 최근 신고부터: [댓글(r3), 고친 글(r2), 지운 글(r1)]
        assertThat(JsonPath.<String>read(body, "$.items[2].title")).isEqualTo("지울 글 제목");
        assertThat(JsonPath.<String>read(body, "$.items[2].content")).isEqualTo("지울 글 내용");
        assertThat(JsonPath.<String>read(body, "$.items[2].author")).isEqualTo("글쓴이");
        assertThat(JsonPath.<Boolean>read(body, "$.items[2].available")).isFalse();
        assertThat(JsonPath.<String>read(body, "$.items[1].title")).isEqualTo("고칠 글 제목"); // 고치기 전 것
        assertThat(JsonPath.<String>read(body, "$.items[1].content")).isEqualTo("고칠 글 내용");
        assertThat(JsonPath.<Boolean>read(body, "$.items[1].available")).isTrue();
        assertThat(JsonPath.<String>read(body, "$.items[0].content")).isEqualTo("지울 댓글 내용"); // 지운 댓글의 내용도
        assertThat(JsonPath.<String>read(body, "$.items[0].context")).isEqualTo("댓글이 달린 글");
        assertThat(JsonPath.<Boolean>read(body, "$.items[0].available")).isFalse();
        assertThat(body).doesNotContain("rep00001").doesNotContain("신고자"); // 신고자는 싣지 않는다
        // 이미 지워진 것은 숨길 수 없다 — 하지만 문제없음으로 닫을 수는 있다
        상태(admin, r1.getId(), "HIDE", 409);
        상태(admin, r3.getId(), "HIDE", 409);
        상태(admin, r1.getId(), "PASS", 200);
        assertThat(r2.getId()).isNotNull();
    }

    @Test
    void 사본이_없는_옛_신고도_목록이_깨지지_않는다() throws Exception {
        Login admin = 가입하고_로그인("boss0001", "관리인");
        가입("rep00001", "신고자");
        가입("writer01", "글쓴이");
        Post 글 = posts.save(new Post(자유, "글", "본문", 회원("writer01")));
        // 사본 칸이 모두 빈 신고 — 이 변경 전에 들어온 신고를 마이그레이션이 못 채운 경우
        jdbc.update("insert into report (reporter_id, post_id, reason, target_kind) values (?, ?, 'ETC', 'POST')", 회원("rep00001").getId(), 글.getId());
        jdbc.update("insert into report (reporter_id, comment_id, reason, target_kind) values (?, null, 'ETC', 'COMMENT')", 회원("rep00001").getId());
        mvc.perform(읽기(get("/api/admin/reports"), admin)).andExpect(status().isOk())
                .andExpect(jsonPath("$.items.length()").value(2))
                .andExpect(jsonPath("$.items[0].title").value("(내용을 남기지 않은 신고)"))
                .andExpect(jsonPath("$.items[0].available").value(false))
                .andExpect(jsonPath("$.items[1].title").value("(내용을 남기지 않은 신고)"))
                .andExpect(jsonPath("$.items[1].author").value(""));
        mvc.perform(읽기(get("/api/admin/members"), admin)).andExpect(status().isOk());
    }

    // ── 정지 ──

    @Test
    void 정지된_회원은_로그인하지_못하고_이미_로그인한_세션도_막히며_풀면_다시_된다() throws Exception {
        Login admin = 가입하고_로그인("boss0001", "관리인");
        Login 회원 = 가입하고_로그인("target01", "정지감");
        long id = 회원("target01").getId();
        mvc.perform(읽기(get("/api/posts"), 회원)).andExpect(status().isOk());

        mvc.perform(쓰기(put("/api/admin/members/" + id + "/suspended"), admin, "{\"suspended\":true}")).andExpect(status().isOk());
        // 이미 로그인한 세션 — 다음 요청부터 막힌다(401 · 세션도 끝난다)
        mvc.perform(읽기(get("/api/posts"), 회원)).andExpect(status().isUnauthorized())
                .andExpect(jsonPath("$.message").value("이용이 정지된 계정입니다"));
        mvc.perform(읽기(get("/api/auth/me"), 회원)).andExpect(status().isUnauthorized());
        // 새로 로그인 — 비밀번호가 맞아도 403
        Cookie c = xsrf();
        mvc.perform(post("/api/auth/login").cookie(c).header("X-XSRF-TOKEN", c.getValue()).contentType(MediaType.APPLICATION_JSON)
                .content("{\"loginId\":\"target01\",\"password\":\"" + PW + "\"}"))
                .andExpect(status().isForbidden()).andExpect(jsonPath("$.message").value("이용이 정지된 계정입니다"));
        // 틀린 비밀번호로는 정지된 계정인지 알 수 없다
        mvc.perform(post("/api/auth/login").cookie(c).header("X-XSRF-TOKEN", c.getValue()).contentType(MediaType.APPLICATION_JSON)
                .content("{\"loginId\":\"target01\",\"password\":\"wrongpass1\"}"))
                .andExpect(status().isUnauthorized());
        // 정지는 글을 지우지 않는다
        posts.save(new Post(자유, "정지 전 글", "본문", 회원("target01")));
        assertThat(글목록수(admin)).isEqualTo(1);

        mvc.perform(쓰기(put("/api/admin/members/" + id + "/suspended"), admin, "{\"suspended\":false}")).andExpect(status().isOk());
        Login 다시 = 로그인("target01");
        mvc.perform(읽기(get("/api/posts"), 다시)).andExpect(status().isOk());

        MvcResult log = mvc.perform(읽기(get("/api/admin/log"), admin)).andExpect(jsonPath("$.length()").value(2)).andReturn();
        String body = log.getResponse().getContentAsString(java.nio.charset.StandardCharsets.UTF_8);
        assertThat(JsonPath.<String>read(body, "$[1].by")).isEqualTo("관리인");
        assertThat(JsonPath.<String>read(body, "$[1].what")).isEqualTo("정지감 회원");
        assertThat(JsonPath.<String>read(body, "$[1].before")).isEqualTo("이용 중");
        assertThat(JsonPath.<String>read(body, "$[1].after")).isEqualTo("정지");
        assertThat(JsonPath.<String>read(body, "$[0].after")).isEqualTo("이용 중");
        // 같은 요청을 다시 보내도 기록은 겹치지 않는다
        mvc.perform(쓰기(put("/api/admin/members/" + id + "/suspended"), admin, "{\"suspended\":false}")).andExpect(status().isOk());
        assertThat(actions.count()).isEqualTo(2);
    }

    @Test
    void 관리자는_자기_자신도_다른_관리자도_정지할_수_없다() throws Exception {
        Login admin = 가입하고_로그인("boss0001", "관리인");
        가입("boss0002", "부관리");
        mvc.perform(쓰기(put("/api/admin/members/" + 회원("boss0001").getId() + "/suspended"), admin, "{\"suspended\":true}"))
                .andExpect(status().isForbidden()).andExpect(jsonPath("$.message").value("관리자는 정지할 수 없어요"));
        mvc.perform(쓰기(put("/api/admin/members/" + 회원("boss0002").getId() + "/suspended"), admin, "{\"suspended\":true}"))
                .andExpect(status().isForbidden());
        mvc.perform(쓰기(put("/api/admin/members/99999999/suspended"), admin, "{\"suspended\":true}")).andExpect(status().isNotFound());
        mvc.perform(쓰기(put("/api/admin/members/" + 회원("boss0002").getId() + "/suspended"), admin, "{}")).andExpect(status().isBadRequest());
        assertThat(members.findById(회원("boss0001").getId()).orElseThrow().isSuspended()).isFalse();
        assertThat(actions.count()).isZero();
        // 목록은 내 줄 · 관리자 줄을 알려 준다
        MvcResult res = mvc.perform(읽기(get("/api/admin/members"), admin)).andExpect(status().isOk()).andReturn();
        String body = res.getResponse().getContentAsString(java.nio.charset.StandardCharsets.UTF_8);
        assertThat(JsonPath.<List<Boolean>>read(body, "$[?(@.nickname=='관리인')].me")).containsExactly(true);
        assertThat(JsonPath.<List<Boolean>>read(body, "$[?(@.nickname=='부관리')].admin")).containsExactly(true);
        assertThat(body).doesNotContain("boss0001").doesNotContain("boss0002"); // 아이디는 싣지 않는다
    }

    @Test
    void 받은_신고_수는_회원마다_센다() throws Exception {
        Login admin = 가입하고_로그인("boss0001", "관리인");
        가입("rep00001", "신고자");
        가입("writer01", "글쓴이");
        가입("other001", "다른이");
        Post 글 = posts.save(new Post(자유, "글", "본문", 회원("writer01")));
        Post 글2 = posts.save(new Post(자유, "글2", "본문", 회원("writer01")));
        신고(글, 회원("rep00001"));
        신고(글2, 회원("rep00001"));
        MvcResult res = mvc.perform(읽기(get("/api/admin/members"), admin)).andExpect(status().isOk()).andReturn();
        String body = res.getResponse().getContentAsString(java.nio.charset.StandardCharsets.UTF_8);
        assertThat(JsonPath.<List<Integer>>read(body, "$[?(@.nickname=='글쓴이')].reportCount")).containsExactly(2);
        assertThat(JsonPath.<List<Integer>>read(body, "$[?(@.nickname=='다른이')].reportCount")).containsExactly(0);
        assertThat(JsonPath.<String>read(body, "$[0].nickname")).isEqualTo("글쓴이"); // 많이 받은 사람 먼저
    }

    // ── 게시판 처리도 기록에 남는다 ──

    @Test
    void 게시판_추가와_숨김도_처리_기록에_남고_같은_상태를_다시_보내면_겹치지_않는다() throws Exception {
        Login admin = 가입하고_로그인("boss0001", "관리인");
        MvcResult r = mvc.perform(쓰기(post("/api/admin/boards"), admin, "{\"name\":\"기록판\"}")).andExpect(status().isCreated()).andReturn();
        long id = ((Number) JsonPath.read(r.getResponse().getContentAsString(java.nio.charset.StandardCharsets.UTF_8), "$.id")).longValue();
        try {
            mvc.perform(쓰기(put("/api/admin/boards/" + id + "/hidden"), admin, "{\"hidden\":true}")).andExpect(status().isOk());
            mvc.perform(쓰기(put("/api/admin/boards/" + id + "/hidden"), admin, "{\"hidden\":true}")).andExpect(status().isOk());
            mvc.perform(읽기(get("/api/admin/log"), admin)).andExpect(jsonPath("$.length()").value(2))
                    .andExpect(jsonPath("$[0].what").value("기록판 게시판")).andExpect(jsonPath("$[0].before").value("보임"))
                    .andExpect(jsonPath("$[0].after").value("숨김")).andExpect(jsonPath("$[1].after").value("새로 만듦"));
        } finally {
            boards.deleteById(id);
        }
    }
}
