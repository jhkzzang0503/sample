package demo.board.admin;

import static org.assertj.core.api.Assertions.assertThat;
import static org.springframework.test.web.servlet.request.MockMvcRequestBuilders.delete;
import static org.springframework.test.web.servlet.request.MockMvcRequestBuilders.get;
import static org.springframework.test.web.servlet.request.MockMvcRequestBuilders.post;
import static org.springframework.test.web.servlet.request.MockMvcRequestBuilders.put;
import static org.springframework.test.web.servlet.result.MockMvcResultMatchers.jsonPath;
import static org.springframework.test.web.servlet.result.MockMvcResultMatchers.status;

import com.jayway.jsonpath.JsonPath;
import demo.board.ApiExceptionHandler;
import demo.board.comment.Comment;
import demo.board.comment.CommentRepository;
import demo.board.member.Member;
import demo.board.member.MemberRepository;
import demo.board.notify.Notification;
import demo.board.notify.NotificationRepository;
import demo.board.post.Board;
import demo.board.post.BoardRepository;
import demo.board.post.Post;
import demo.board.post.PostRepository;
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
import org.springframework.http.MediaType;
import org.springframework.jdbc.core.JdbcTemplate;
import org.springframework.mock.web.MockHttpSession;
import org.springframework.test.web.servlet.MockMvc;
import org.springframework.test.web.servlet.MvcResult;
import org.springframework.test.web.servlet.request.MockHttpServletRequestBuilder;

/**
 * 관리자 화면 — 신고 처리 · 글 · 댓글 숨김 · 회원 이용 정지 · 처리 기록 (#1128).
 * 로그인 · CSRF 는 실제 경로로 한다(정지 시험은 실제 세션이 필요하다). 관리자는 설정 목록의 boss0001 · boss0002(설정은 {@link AdminAppTest}).
 */
@AdminAppTest
class AdminModerationTest {

    static final String PW = "passw0rd1";

    @Autowired MockMvc mvc;
    @Autowired PostRepository posts;
    @Autowired MemberRepository members;
    @Autowired BoardRepository boards;
    @Autowired CommentRepository comments;
    @Autowired ReportRepository reports;
    @Autowired AdminActionRepository actions;
    @Autowired NotificationRepository alerts;
    @Autowired JdbcTemplate jdbc;
    @Autowired javax.sql.DataSource dataSource;
    @Autowired org.springframework.security.crypto.password.PasswordEncoder encoder;
    @Autowired jakarta.persistence.EntityManagerFactory emf;

    Board 자유;

    @BeforeEach
    @AfterEach
    void 비우기() {
        jdbc.update("update post set hidden = false"); // 숨긴 글은 엔티티로 지워지지 않으니 먼저 푼다
        reports.deleteAll();
        actions.deleteAll();
        alerts.deleteAll();
        posts.deleteAll();
        members.deleteAll();
        자유 = boards.findAll().stream().filter(b -> b.getName().equals("자유")).findFirst().orElseThrow();
    }

    // ── 도우미 ──

    private Cookie xsrf() throws Exception {
        return mvc.perform(get("/api/auth/me")).andReturn().getResponse().getCookie("XSRF-TOKEN");
    }

    private void 가입(String id, String nick) throws Exception {
        if (id.startsWith("boss")) {
            // 관리자 목록의 아이디는 가입으로 만들 수 없다(#1285) — 「먼저 가입한 회원이 목록에 든」 상태를 직접 만든다. 로그인은 실제 경로 그대로다
            members.saveAndFlush(new Member(id, nick, encoder.encode(PW)));
            return;
        }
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
                .andExpect(jsonPath("$.content.length()").value(2)).andReturn();
        String body = log.getResponse().getContentAsString(java.nio.charset.StandardCharsets.UTF_8);
        assertThat(body).doesNotContain("본문").doesNotContain("숨길 글");
        assertThat(JsonPath.<String>read(body, "$.content[1].by")).isEqualTo("관리인");
        assertThat(JsonPath.<String>read(body, "$.content[1].what")).isEqualTo("글 #" + 글.getId() + " (글쓴이)");
        assertThat(JsonPath.<String>read(body, "$.content[1].before")).isEqualTo("보임");
        assertThat(JsonPath.<String>read(body, "$.content[1].after")).isEqualTo("숨김");
        assertThat(JsonPath.<String>read(body, "$.content[0].before")).isEqualTo("숨김");
        assertThat(JsonPath.<String>read(body, "$.content[0].after")).isEqualTo("보임");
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

    /** 마지막 「겹쳐」의 응답 본문 — 교착으로 밀린 처리도 409 라 코드만으로는 정상 409(이미 지워짐)와 갈리지 않는다. */
    private final List<String> 겹친_답 = new java.util.concurrent.CopyOnWriteArrayList<>();

    /** 요청 여러 개를 한꺼번에 출발시켜 응답 코드를 차례대로 돌려준다. */
    private int[] 겹쳐(List<java.util.function.Supplier<MockHttpServletRequestBuilder>> reqs) throws Exception {
        ExecutorService pool = Executors.newFixedThreadPool(reqs.size());
        겹친_답.clear();
        try {
            CountDownLatch go = new CountDownLatch(1);
            List<Future<Integer>> fs = new ArrayList<>();
            for (var r : reqs) {
                fs.add(pool.submit(() -> {
                    go.await();
                    var res = mvc.perform(r.get()).andReturn().getResponse();
                    겹친_답.add(res.getContentAsString(java.nio.charset.StandardCharsets.UTF_8));
                    return res.getStatus();
                }));
            }
            go.countDown();
            int[] out = new int[reqs.size()];
            for (int i = 0; i < out.length; i++) {
                out[i] = fs.get(i).get(30, TimeUnit.SECONDS);
            }
            return out;
        } finally {
            pool.shutdownNow();
        }
    }

    private java.util.function.Supplier<MockHttpServletRequestBuilder> 처리(Login who, long reportId, String to) {
        return () -> 쓰기(put("/api/admin/reports/" + reportId + "/status"), who, "{\"status\":\"" + to + "\"}");
    }

    @Test
    void 같은_글의_다른_신고_둘을_두_관리자가_동시에_숨기고_풀어도_교착없이_끝난다() throws Exception {
        Login a = 가입하고_로그인("boss0001", "관리인");
        Login b = 가입하고_로그인("boss0002", "부관리");
        가입("rep00001", "신고자");
        가입("rep00002", "신고자둘");
        가입("writer01", "글쓴이");
        for (int i = 0; i < 25; i++) {
            Post 글 = posts.save(new Post(자유, "글" + i, "본문", 회원("writer01")));
            Report r1 = 신고(글, 회원("rep00001"));
            Report r2 = 신고(글, 회원("rep00002"));
            assertThat(겹쳐(List.of(처리(a, r1.getId(), "HIDE"), 처리(b, r2.getId(), "HIDE")))).as("숨김 %d", i).containsOnly(200);
            assertThat(posts.findById(글.getId())).isEmpty();
            assertThat(겹쳐(List.of(처리(a, r1.getId(), "WAIT"), 처리(b, r2.getId(), "WAIT")))).as("풀기 %d", i).containsOnly(200);
            assertThat(posts.findById(글.getId())).isPresent();
        }
    }

    @Test
    void 숨기는_순간_글쓴이가_글을_지워도_교착없이_한쪽이_이기고_500이_없다() throws Exception {
        Login a = 가입하고_로그인("boss0001", "관리인");
        Login 쓴이 = 가입하고_로그인("writer01", "글쓴이");
        가입("rep00001", "신고자");
        for (int i = 0; i < 25; i++) {
            Post 글 = posts.save(new Post(자유, "글" + i, "본문", 회원("writer01")));
            Report r = 신고(글, 회원("rep00001"));
            int[] got = 겹쳐(List.of(처리(a, r.getId(), "HIDE"),
                    () -> 쓰기(delete("/api/posts/" + 글.getId()), 쓴이, "")));
            assertThat(got[0]).as("숨김 %d", i).isIn(200, 409);
            assertThat(got[1]).as("삭제 %d", i).isIn(204, 404, 409);
            assertThat(겹친_답).as("교착 · 잠금 충돌 없음 %d", i).noneMatch(b -> b.contains(ApiExceptionHandler.COLLIDED));
        }
    }

    @Test
    void 댓글을_숨기는_순간_글이_지워져도_교착없이_끝난다() throws Exception {
        Login a = 가입하고_로그인("boss0001", "관리인");
        Login 쓴이 = 가입하고_로그인("writer01", "글쓴이");
        가입("rep00001", "신고자");
        for (int i = 0; i < 25; i++) {
            Post 글 = posts.save(new Post(자유, "글" + i, "본문", 회원("writer01")));
            Comment c = comments.saveAndFlush(new Comment(글.getId(), null, 회원("writer01"), "댓글" + i));
            Report r = 댓글신고(c, 글, 회원("rep00001"));
            int[] got = 겹쳐(List.of(처리(a, r.getId(), "HIDE"),
                    () -> 쓰기(delete("/api/posts/" + 글.getId()), 쓴이, "")));
            assertThat(got[0]).as("댓글 숨김 %d", i).isIn(200, 409);
            assertThat(got[1]).as("글 삭제 %d", i).isIn(204, 404, 409);
            assertThat(겹친_답).as("교착 · 잠금 충돌 없음 %d", i).noneMatch(b -> b.contains(ApiExceptionHandler.COLLIDED));
        }
    }

    private String 본문(Login who, String url) throws Exception {
        return mvc.perform(읽기(get(url), who)).andExpect(status().isOk()).andReturn().getResponse()
                .getContentAsString(java.nio.charset.StandardCharsets.UTF_8);
    }

    // ── 쪽 넘기기 · 찾기 · 링크 ──

    @Test
    void 신고는_기다림이_먼저_오래된_순이고_처리한_것은_최신순으로_뒤에_쪽을_넘겨_끝까지_볼_수_있다() throws Exception {
        Login admin = 가입하고_로그인("boss0001", "관리인");
        가입("rep00001", "신고자");
        가입("writer01", "글쓴이");
        List<Report> rs = new ArrayList<>();
        for (int i = 1; i <= 5; i++) {
            rs.add(신고(posts.save(new Post(자유, "글" + i, "본문", 회원("writer01"))), 회원("rep00001")));
        }
        상태(admin, rs.get(1).getId(), "HIDE", 200); // r2 숨김
        상태(admin, rs.get(3).getId(), "PASS", 200); // r4 문제없음 — 나중에 처리한 쪽이 r2 보다 앞(최신순)
        List<Long> seen = new ArrayList<>();
        for (int p = 0; p < 3; p++) {
            String body = 본문(admin, "/api/admin/reports?size=2&page=" + p);
            assertThat(JsonPath.<Integer>read(body, "$.totalElements")).isEqualTo(5);
            assertThat(JsonPath.<Integer>read(body, "$.totalPages")).isEqualTo(3);
            assertThat(JsonPath.<Integer>read(body, "$.open")).isEqualTo(3);
            for (Object id : JsonPath.<List<Object>>read(body, "$.content[*].id")) {
                seen.add(((Number) id).longValue());
            }
        }
        // 기다림(오래된 것부터) r1 r3 r5 → 처리한 것(최신순) r4 r2
        assertThat(seen).containsExactly(rs.get(0).getId(), rs.get(2).getId(), rs.get(4).getId(), rs.get(3).getId(), rs.get(1).getId());
        mvc.perform(읽기(get("/api/admin/reports?size=0"), admin)).andExpect(status().isBadRequest());
        mvc.perform(읽기(get("/api/admin/reports?page=-1"), admin)).andExpect(status().isBadRequest());
    }

    @Test
    void 회원은_쪽으로_넘기고_닉네임으로_찾고_신고를_많이_받은_순이다_특수문자도_글자로_찾는다() throws Exception {
        Login admin = 가입하고_로그인("boss0001", "관리인");
        가입("rep00001", "신고자");
        가입("writer01", "글쓴이");
        for (int i = 0; i < 25; i++) {
            가입(String.format("user%04d", i), "회원" + String.format("%02d", i));
        }
        posts.save(new Post(자유, "글", "본문", 회원("user0024")));
        신고(posts.findAll().get(0), 회원("rep00001"));
        // 관리인 · 신고자 · 글쓴이 · 25명 = 28명. 한 쪽 10명
        String p0 = 본문(admin, "/api/admin/members?size=10&page=0");
        assertThat(JsonPath.<Integer>read(p0, "$.totalElements")).isEqualTo(28);
        assertThat(JsonPath.<Integer>read(p0, "$.totalPages")).isEqualTo(3);
        assertThat(JsonPath.<String>read(p0, "$.content[0].nickname")).isEqualTo("회원24"); // 신고를 받은 사람이 먼저
        assertThat(JsonPath.<Integer>read(p0, "$.content[0].reportCount")).isEqualTo(1);
        String p2 = 본문(admin, "/api/admin/members?size=10&page=2");
        assertThat(JsonPath.<List<Object>>read(p2, "$.content")).hasSize(8);
        // 나중에 가입한 사람도 찾아서 정지할 수 있다
        String found = 본문(admin, "/api/admin/members?q=" + "회원24");
        assertThat(JsonPath.<Integer>read(found, "$.totalElements")).isEqualTo(1);
        long id = ((Number) JsonPath.read(found, "$.content[0].id")).longValue();
        mvc.perform(쓰기(put("/api/admin/members/" + id + "/suspended"), admin, "{\"suspended\":true}")).andExpect(status().isOk());
        assertThat(회원("user0024").isSuspended()).isTrue();
        // 검색어는 글자 그대로 — % 가 모든 것에 맞지 않는다
        for (String wild : List.of("%", "_", "!")) {
            String none = 본문(admin, "/api/admin/members?q=" + wild);
            assertThat(JsonPath.<Integer>read(none, "$.totalElements")).as("검색어 %s", wild).isZero();
        }
        String lower = 본문(admin, "/api/admin/members?q=" + "글쓴");
        assertThat(JsonPath.<Integer>read(lower, "$.totalElements")).isEqualTo(1);
    }

    @Test
    void 처리_기록도_쪽으로_넘겨_끝까지_볼_수_있다() throws Exception {
        Login admin = 가입하고_로그인("boss0001", "관리인");
        가입("writer01", "글쓴이");
        long id = 회원("writer01").getId();
        for (int i = 0; i < 5; i++) {
            mvc.perform(쓰기(put("/api/admin/members/" + id + "/suspended"), admin, "{\"suspended\":" + (i % 2 == 0) + "}")).andExpect(status().isOk());
        }
        String p1 = 본문(admin, "/api/admin/log?size=2&page=2");
        assertThat(JsonPath.<Integer>read(p1, "$.totalElements")).isEqualTo(5);
        assertThat(JsonPath.<List<Object>>read(p1, "$.content")).hasSize(1); // 가장 오래된 하나
        assertThat(JsonPath.<String>read(p1, "$.content[0].after")).isEqualTo("정지");
    }

    @Test
    void 글로_가는_링크는_신고_상태가_아니라_글이_실제로_보이는지로_정한다() throws Exception {
        Login admin = 가입하고_로그인("boss0001", "관리인");
        가입("rep00001", "신고자");
        가입("writer01", "글쓴이");
        Post 보이는글 = posts.save(new Post(자유, "보이는 글", "본문", 회원("writer01")));
        Post 숨긴글 = posts.save(new Post(자유, "숨긴 글", "본문", 회원("writer01")));
        Post 숨긴판글;
        Board 숨김판 = boards.save(new Board("링크판", true, false));
        try {
            숨긴판글 = posts.save(new Post(숨김판, "숨긴 게시판의 글", "본문", 회원("writer01")));
            Comment 보이는댓 = comments.saveAndFlush(new Comment(보이는글.getId(), null, 회원("writer01"), "보이는 댓글"));
            Comment 숨긴댓 = comments.saveAndFlush(new Comment(보이는글.getId(), null, 회원("writer01"), "숨긴 댓글"));
            Comment 숨긴글의댓 = comments.saveAndFlush(new Comment(숨긴글.getId(), null, 회원("writer01"), "숨긴 글의 댓글"));
            Report r1 = 신고(보이는글, 회원("rep00001"));
            Report r2 = 신고(숨긴글, 회원("rep00001"));
            Report r3 = 신고(숨긴판글, 회원("rep00001"));
            Report r4 = 댓글신고(보이는댓, 보이는글, 회원("rep00001"));
            Report r5 = 댓글신고(숨긴댓, 보이는글, 회원("rep00001"));
            Report r6 = 댓글신고(숨긴글의댓, 숨긴글, 회원("rep00001"));
            // 「문제없음」으로 닫은 신고라도 글이 숨겨져 있으면 링크가 없다 — 글을 숨기는 길은 신고 처리만이 아니다
            상태(admin, r2.getId(), "PASS", 200);
            jdbc.update("update post set hidden = true where id = ?", 숨긴글.getId());
            상태(admin, r5.getId(), "HIDE", 200); // 댓글 숨김
            String body = 본문(admin, "/api/admin/reports?size=50");
            assertThat(JsonPath.<List<Integer>>read(body, "$.content[?(@.id==" + r1.getId() + ")].postId")).containsExactly(보이는글.getId().intValue());
            assertThat(JsonPath.<List<Integer>>read(body, "$.content[?(@.id==" + r4.getId() + ")].postId")).containsExactly(보이는글.getId().intValue());
            for (Report r : List.of(r2, r3, r5, r6)) {
                assertThat(JsonPath.<List<Object>>read(body, "$.content[?(@.id==" + r.getId() + ")].postId")).containsExactly((Object) null);
            }
            assertThat(JsonPath.<Integer>read(body, "$.totalElements")).isEqualTo(6);
        } finally {
            jdbc.update("update post set hidden = false");
            reports.deleteAll();
            posts.deleteAll();
            boards.deleteById(숨김판.getId());
        }
    }

    @Test
    void 댓글을_숨기면_그_댓글의_알림만_목록과_개수에서_빠지고_풀면_돌아온다() throws Exception {
        Login admin = 가입하고_로그인("boss0001", "관리인");
        Login 쓴이 = 가입하고_로그인("writer01", "글쓴이");
        가입("rep00001", "신고자");
        가입("neighbor", "이웃");
        Post 글 = posts.save(new Post(자유, "알림 글", "본문", 회원("writer01")));
        Comment c = comments.saveAndFlush(new Comment(글.getId(), null, 회원("neighbor"), "숨길 댓글"));
        alerts.save(new Notification(회원("writer01").getId(), 회원("neighbor").getId(), "COMMENT", 글.getId(), c.getId(), "C:" + c.getId()));
        alerts.save(new Notification(회원("writer01").getId(), 회원("neighbor").getId(), Notification.LIKE, 글.getId(), null, "LIKE:" + 글.getId() + ":x"));
        Report r = 댓글신고(c, 글, 회원("rep00001"));
        assertThat(JsonPath.<Integer>read(본문(쓴이, "/api/alerts/count"), "$.unread")).isEqualTo(2);
        상태(admin, r.getId(), "HIDE", 200);
        assertThat(JsonPath.<Integer>read(본문(쓴이, "/api/alerts/count"), "$.unread")).isEqualTo(1);
        assertThat(JsonPath.<List<String>>read(본문(쓴이, "/api/alerts"), "$.items[*].kind")).containsExactly("LIKE");
        상태(admin, r.getId(), "WAIT", 200);
        assertThat(JsonPath.<Integer>read(본문(쓴이, "/api/alerts/count"), "$.unread")).isEqualTo(2);
        assertThat(JsonPath.<List<String>>read(본문(쓴이, "/api/alerts"), "$.items[*].kind"))
                .containsExactly("LIKE", "COMMENT");
    }

    @Test
    void 글을_숨기면_그_글의_알림도_목록과_개수에서_빠지고_풀면_돌아온다() throws Exception {
        Login admin = 가입하고_로그인("boss0001", "관리인");
        Login 쓴이 = 가입하고_로그인("writer01", "글쓴이");
        가입("rep00001", "신고자");
        가입("neighbor", "이웃");
        Post 글 = posts.save(new Post(자유, "알림 글", "본문", 회원("writer01")));
        alerts.save(new Notification(회원("writer01").getId(), 회원("neighbor").getId(), Notification.LIKE, 글.getId(), null, "LIKE:" + 글.getId() + ":x"));
        Report r = 신고(글, 회원("rep00001"));
        assertThat(JsonPath.<Integer>read(본문(쓴이, "/api/alerts/count"), "$.unread")).isEqualTo(1);
        상태(admin, r.getId(), "HIDE", 200);
        assertThat(JsonPath.<Integer>read(본문(쓴이, "/api/alerts/count"), "$.unread")).isZero();
        assertThat(JsonPath.<List<Object>>read(본문(쓴이, "/api/alerts"), "$.items")).isEmpty();
        상태(admin, r.getId(), "WAIT", 200);
        assertThat(JsonPath.<Integer>read(본문(쓴이, "/api/alerts/count"), "$.unread")).isEqualTo(1);
        alerts.deleteAll();
    }

    @Test
    void 댓글을_숨기는_순간_들어온_신고는_기다림으로_남지_않는다() throws Exception {
        Login admin = 가입하고_로그인("boss0001", "관리인");
        Login 신고자 = 가입하고_로그인("rep00001", "신고자");
        가입("rep00002", "신고자둘");
        가입("writer01", "글쓴이");
        for (int i = 0; i < 40; i++) {
            Post 글 = posts.save(new Post(자유, "글" + i, "본문", 회원("writer01")));
            Comment c = comments.saveAndFlush(new Comment(글.getId(), null, 회원("writer01"), "댓글" + i));
            Report 먼저 = 댓글신고(c, 글, 회원("rep00002"));
            int[] got = 겹쳐(List.of(처리(admin, 먼저.getId(), "HIDE"),
                    () -> 쓰기(post("/api/comments/" + c.getId() + "/report"), 신고자, "{\"reason\":\"AD\"}")));
            assertThat(got[0]).as("숨김 %d", i).isEqualTo(200);
            assertThat(got[1]).as("신고 %d", i).isIn(200, 201, 204, 404);
            assertThat(jdbc.queryForObject("select count(*) from comment_hidden where comment_id = ?", Long.class, c.getId())).isEqualTo(1L);
            // 댓글이 숨겨졌으면 그 댓글의 신고가 「기다림」으로 남으면 안 된다 — 처리할 수 없는 신고가 영영 남는다
            assertThat(jdbc.queryForObject("select count(*) from report where comment_id = ? and status = 'WAIT'", Long.class, c.getId()))
                    .as("기다림으로 남은 신고 %d", i).isZero();
        }
    }

    @Test
    void 아주_큰_쪽_번호는_관리자_목록에서_500이_아니라_400이다() throws Exception {
        Login admin = 가입하고_로그인("boss0001", "관리인");
        for (String url : List.of("/api/admin/reports", "/api/admin/members", "/api/admin/log")) {
            mvc.perform(읽기(get(url + "?page=2147483647"), admin)).andExpect(status().isBadRequest());
            mvc.perform(읽기(get(url + "?page=2147483647&size=50"), admin)).andExpect(status().isBadRequest());
            mvc.perform(읽기(get(url + "?page=1000&size=10"), admin)).andExpect(status().isOk()); // 끝을 넘은 쪽은 빈 목록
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
        // 기다리는 것은 오래된 것부터: [지운 글(r1), 고친 글(r2), 댓글(r3)]
        assertThat(JsonPath.<String>read(body, "$.content[0].title")).isEqualTo("지울 글 제목");
        assertThat(JsonPath.<String>read(body, "$.content[0].content")).isEqualTo("지울 글 내용");
        assertThat(JsonPath.<String>read(body, "$.content[0].author")).isEqualTo("글쓴이");
        assertThat(JsonPath.<Boolean>read(body, "$.content[0].available")).isFalse();
        assertThat(JsonPath.<String>read(body, "$.content[1].title")).isEqualTo("고칠 글 제목"); // 고치기 전 것
        assertThat(JsonPath.<String>read(body, "$.content[1].content")).isEqualTo("고칠 글 내용");
        assertThat(JsonPath.<Boolean>read(body, "$.content[1].available")).isTrue();
        assertThat(JsonPath.<String>read(body, "$.content[2].content")).isEqualTo("지울 댓글 내용"); // 지운 댓글의 내용도
        assertThat(JsonPath.<String>read(body, "$.content[2].context")).isEqualTo("댓글이 달린 글");
        assertThat(JsonPath.<Boolean>read(body, "$.content[2].available")).isFalse();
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
                .andExpect(jsonPath("$.content.length()").value(2))
                .andExpect(jsonPath("$.content[0].title").value("(내용을 남기지 않은 신고)"))
                .andExpect(jsonPath("$.content[1].available").value(false)) // 기다림은 오래된 것부터 — [글 신고, 댓글 신고]
                .andExpect(jsonPath("$.content[1].title").value("(내용을 남기지 않은 신고)"))
                .andExpect(jsonPath("$.content[1].author").value(""));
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

        MvcResult log = mvc.perform(읽기(get("/api/admin/log"), admin)).andExpect(jsonPath("$.content.length()").value(2)).andReturn();
        String body = log.getResponse().getContentAsString(java.nio.charset.StandardCharsets.UTF_8);
        assertThat(JsonPath.<String>read(body, "$.content[1].by")).isEqualTo("관리인");
        assertThat(JsonPath.<String>read(body, "$.content[1].what")).isEqualTo("정지감 회원");
        assertThat(JsonPath.<String>read(body, "$.content[1].before")).isEqualTo("이용 중");
        assertThat(JsonPath.<String>read(body, "$.content[1].after")).isEqualTo("정지");
        assertThat(JsonPath.<String>read(body, "$.content[0].after")).isEqualTo("이용 중");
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
        assertThat(JsonPath.<List<Boolean>>read(body, "$.content[?(@.nickname=='관리인')].me")).containsExactly(true);
        assertThat(JsonPath.<List<Boolean>>read(body, "$.content[?(@.nickname=='부관리')].admin")).containsExactly(true);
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
        assertThat(JsonPath.<List<Integer>>read(body, "$.content[?(@.nickname=='글쓴이')].reportCount")).containsExactly(2);
        assertThat(JsonPath.<List<Integer>>read(body, "$.content[?(@.nickname=='다른이')].reportCount")).containsExactly(0);
        assertThat(JsonPath.<String>read(body, "$.content[0].nickname")).isEqualTo("글쓴이"); // 많이 받은 사람 먼저
    }

    // ── 잠금을 기다린 뒤의 숨김 판단 (#1285) ──

    /** 다른 처리가 댓글을 잠근 채 일하는 것을 흉내 낸다 — 요청이 그 잠금에 걸려 기다리게 한 뒤 커밋한다. */
    private int 잠금_뒤에_요청(Long commentId, java.util.function.Consumer<JdbcTemplate> other,
                          java.util.function.Supplier<MockHttpServletRequestBuilder> req) throws Exception {
        ExecutorService pool = Executors.newSingleThreadExecutor();
        try (java.sql.Connection c = dataSource.getConnection()) {
            c.setAutoCommit(false);
            JdbcTemplate tx = new JdbcTemplate(new org.springframework.jdbc.datasource.SingleConnectionDataSource(c, true));
            tx.queryForObject("select id from post_comment where id = ? for update", Long.class, commentId);
            other.accept(tx);
            Future<Integer> f = pool.submit(() -> mvc.perform(req.get()).andReturn().getResponse().getStatus());
            Thread.sleep(700); // 요청이 댓글 잠금에 닿아 기다릴 시간
            assertThat(f.isDone()).as("요청이 댓글 잠금을 기다린다").isFalse();
            c.commit();
            return f.get(20, TimeUnit.SECONDS);
        } finally {
            pool.shutdownNow();
        }
    }

    @Test
    void 숨김_풀기와_다른_신고의_숨김이_겹쳐도_신고_기록_댓글의_보임이_서로_맞다() throws Exception {
        Login b = 가입하고_로그인("boss0002", "부관리");
        가입("rep00001", "신고자");
        가입("rep00002", "신고자둘");
        가입("writer01", "글쓴이");
        Post 글 = posts.save(new Post(자유, "글", "본문", 회원("writer01")));
        Comment c = comments.saveAndFlush(new Comment(글.getId(), null, 회원("writer01"), "댓글"));
        Report r1 = 댓글신고(c, 글, 회원("rep00001"));
        Report r2 = 댓글신고(c, 글, 회원("rep00002"));
        // 처음: 댓글은 숨김 · r1 숨김 · r2 기다림
        jdbc.update("insert into comment_hidden (comment_id) values (?)", c.getId());
        jdbc.update("update report set status = 'HIDE' where id = ?", r1.getId());
        // 한 관리자가 r1 로 숨김을 푸는 중(잠금을 쥠)에 다른 관리자가 r2 로 숨긴다
        int got = 잠금_뒤에_요청(c.getId(), tx -> {
            tx.update("delete from comment_hidden where comment_id = ?", c.getId());
            tx.update("update report set status = 'WAIT' where id = ?", r1.getId());
        }, 처리(b, r2.getId(), "HIDE"));
        assertThat(got).isEqualTo(200);
        assertThat(reports.findById(r2.getId()).orElseThrow().getStatus()).isEqualTo("HIDE");
        assertThat(jdbc.queryForObject("select count(*) from comment_hidden where comment_id = ?", Long.class, c.getId()))
                .as("신고가 숨김이면 댓글도 숨김이어야 한다").isEqualTo(1L);
        assertThat(jdbc.queryForObject("select count(*) from report where comment_id = ? and status = 'WAIT'", Long.class, c.getId())).isZero();
        assertThat(actions.findAll()).singleElement().satisfies(a -> {
            assertThat(a.getBeforeValue()).isEqualTo("보임");
            assertThat(a.getAfterValue()).isEqualTo("숨김");
        });
    }

    @Test
    void 숨기는_순간_보낸_답글은_저장되지_않고_409다() throws Exception {
        Login 쓴이 = 가입하고_로그인("writer01", "글쓴이");
        Post 글 = posts.save(new Post(자유, "글", "본문", 회원("writer01")));
        Comment c = comments.saveAndFlush(new Comment(글.getId(), null, 회원("writer01"), "댓글"));
        int got = 잠금_뒤에_요청(c.getId(),
                tx -> tx.update("insert into comment_hidden (comment_id) values (?)", c.getId()),
                () -> 쓰기(post("/api/posts/" + 글.getId() + "/comments"), 쓴이, "{\"content\":\"답글\",\"parentId\":" + c.getId() + "}"));
        assertThat(got).isEqualTo(409);
        assertThat(jdbc.queryForObject("select count(*) from post_comment where parent_id = ?", Long.class, c.getId())).isZero();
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
            mvc.perform(읽기(get("/api/admin/log"), admin)).andExpect(jsonPath("$.content.length()").value(2))
                    .andExpect(jsonPath("$.content[0].what").value("기록판 게시판")).andExpect(jsonPath("$.content[0].before").value("보임"))
                    .andExpect(jsonPath("$.content[0].after").value("숨김")).andExpect(jsonPath("$.content[1].after").value("새로 만듦"));
        } finally {
            boards.deleteById(id);
        }
    }

    /** 다른 관리자가 게시판 숨김을 바꾸는 중(행 잠금 · 아직 커밋 전)에 숨김 요청을 보내고, 요청이 닿을 시간을 준 뒤 커밋한다. 응답 본문을 돌려준다. */
    private String 게시판_겹침(Login admin, long boardId, boolean other, boolean mine) throws Exception {
        ExecutorService pool = Executors.newSingleThreadExecutor();
        try (java.sql.Connection c = dataSource.getConnection()) {
            c.setAutoCommit(false);
            try (var st = c.prepareStatement("update board set hidden = ? where id = ?")) {
                st.setBoolean(1, other);
                st.setLong(2, boardId);
                st.executeUpdate();
            }
            Future<String> f = pool.submit(() -> mvc.perform(쓰기(put("/api/admin/boards/" + boardId + "/hidden"), admin, "{\"hidden\":" + mine + "}"))
                    .andExpect(status().isOk()).andReturn().getResponse().getContentAsString(java.nio.charset.StandardCharsets.UTF_8));
            Thread.sleep(700);
            c.commit();
            return f.get(20, TimeUnit.SECONDS);
        } finally {
            pool.shutdownNow();
        }
    }

    @Test
    void 게시판_숨김이_겹치면_응답과_실제가_같고_기록이_겹치지_않는다() throws Exception {
        Login admin = 가입하고_로그인("boss0001", "관리인");
        MvcResult r = mvc.perform(쓰기(post("/api/admin/boards"), admin, "{\"name\":\"겹침판\"}")).andExpect(status().isCreated()).andReturn();
        long id = ((Number) JsonPath.read(r.getResponse().getContentAsString(java.nio.charset.StandardCharsets.UTF_8), "$.id")).longValue();
        try {
            actions.deleteAll();
            // 다른 관리자가 숨기는 중에 「보임」으로 정한다 — 뒤에 끝난 이 요청의 답과 실제가 같아야 한다
            String body = 게시판_겹침(admin, id, true, false);
            assertThat(JsonPath.<Boolean>read(body, "$.hidden")).isFalse();
            assertThat(jdbc.queryForObject("select hidden from board where id = ?", Boolean.class, id)).as("응답과 실제").isFalse();
            assertThat(actions.findAll()).singleElement().satisfies(a -> assertThat(a.getAction()).isEqualTo("SHOW_BOARD"));
            actions.deleteAll();
            // 다른 관리자가 숨기는 중에 같은 「숨김」을 보낸다 — 이미 숨겨졌으니 이 요청의 기록은 남지 않는다
            body = 게시판_겹침(admin, id, true, true);
            assertThat(JsonPath.<Boolean>read(body, "$.hidden")).isTrue();
            assertThat(jdbc.queryForObject("select hidden from board where id = ?", Boolean.class, id)).isTrue();
            assertThat(actions.count()).as("겹친 기록").isZero();
        } finally {
            actions.deleteAll();
            boards.deleteById(id);
        }
    }

    // ── 신고 목록의 질의 수 (#1285) ──

    private long 신고_목록_질의_수(Login admin, int rows) throws Exception {
        org.hibernate.stat.Statistics stats = emf.unwrap(org.hibernate.SessionFactory.class).getStatistics();
        stats.setStatisticsEnabled(true);
        try {
            stats.clear();
            mvc.perform(읽기(get("/api/admin/reports?size=50"), admin)).andExpect(status().isOk())
                    .andExpect(jsonPath("$.content.length()").value(rows));
            return stats.getPrepareStatementCount();
        } finally {
            stats.setStatisticsEnabled(false);
        }
    }

    @Test
    void 신고_목록의_질의_수는_줄_수와_댓글_쓴_사람_수에_따라_늘지_않는다() throws Exception {
        Login admin = 가입하고_로그인("boss0001", "관리인");
        가입("rep00001", "신고자");
        가입("writer01", "글쓴이");
        Post 글 = posts.save(new Post(자유, "글", "본문", 회원("writer01")));
        long two = 0;
        for (int i = 0; i < 10; i++) { // 댓글마다 쓴 사람이 다르다
            Member w = members.saveAndFlush(new Member("cmt0000" + i, "댓글이" + i, "해시"));
            Comment c = comments.saveAndFlush(new Comment(글.getId(), null, w, "댓글" + i));
            댓글신고(c, 글, 회원("rep00001"));
            if (i == 1) {
                two = 신고_목록_질의_수(admin, 2);
            }
        }
        long ten = 신고_목록_질의_수(admin, 10);
        assertThat(ten).as("신고 10줄의 질의 수 = 2줄의 질의 수").isEqualTo(two);
    }
}
