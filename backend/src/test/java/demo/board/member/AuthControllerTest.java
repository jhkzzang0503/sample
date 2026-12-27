package demo.board.member;

import static org.assertj.core.api.Assertions.assertThat;
import static org.springframework.test.web.servlet.request.MockMvcRequestBuilders.delete;
import static org.springframework.test.web.servlet.request.MockMvcRequestBuilders.get;
import static org.springframework.test.web.servlet.request.MockMvcRequestBuilders.post;
import static org.springframework.test.web.servlet.result.MockMvcResultMatchers.jsonPath;
import static org.springframework.test.web.servlet.result.MockMvcResultMatchers.status;

import demo.board.post.PostRepository;
import jakarta.servlet.http.Cookie;
import java.util.ArrayList;
import java.util.List;
import java.util.concurrent.CountDownLatch;
import java.util.concurrent.ExecutorService;
import java.util.concurrent.Executors;
import java.util.concurrent.Future;
import org.junit.jupiter.api.BeforeEach;
import org.junit.jupiter.api.Test;
import org.junit.jupiter.api.extension.ExtendWith;
import org.springframework.beans.factory.annotation.Autowired;
import org.springframework.boot.test.autoconfigure.web.servlet.AutoConfigureMockMvc;
import org.springframework.boot.test.context.SpringBootTest;
import org.springframework.boot.test.system.CapturedOutput;
import org.springframework.boot.test.system.OutputCaptureExtension;
import org.springframework.http.MediaType;
import org.springframework.jdbc.core.JdbcTemplate;
import org.springframework.mock.web.MockHttpServletResponse;
import org.springframework.mock.web.MockHttpSession;
import org.springframework.test.web.servlet.MockMvc;
import org.springframework.test.web.servlet.MvcResult;
import org.springframework.test.web.servlet.request.RequestPostProcessor;

/** 가입 · 로그인 · 로그아웃 · 인증 · CSRF · 시도 제한 시험 (#1071). */
@SpringBootTest
@AutoConfigureMockMvc
@ExtendWith(OutputCaptureExtension.class)
class AuthControllerTest {

    static final String PW = "passw0rd1";

    @Autowired
    MockMvc mvc;

    @Autowired
    PostRepository posts;

    @Autowired
    MemberRepository members;

    @Autowired
    JdbcTemplate jdbc;

    @Autowired
    LoginAttemptLimiter limiter;

    @BeforeEach
    void 비우기() {
        posts.deleteAll();
        members.deleteAll();
    }

    /**
     * 실제 CSRF 쿠키 + 헤더를 붙인다. spring-security-test 의 csrf() 는 공유 필터를 바꿔 버려
     * 이 클래스의 실제 방어 시험을 흐리므로 쓰지 않는다.
     */
    private RequestPostProcessor token() {
        return req -> {
            try {
                Cookie c = mvc.perform(get("/api/auth/me")).andReturn().getResponse().getCookie("XSRF-TOKEN");
                req.setCookies(c);
                req.addHeader("X-XSRF-TOKEN", c.getValue());
                return req;
            } catch (Exception e) {
                throw new IllegalStateException(e);
            }
        };
    }

    private static String json(String loginId, String nickname, String password) {
        return "{\"loginId\":\"" + loginId + "\",\"nickname\":\"" + nickname + "\",\"password\":\"" + password + "\"}";
    }

    private static String login(String loginId, String password) {
        return "{\"loginId\":\"" + loginId + "\",\"password\":\"" + password + "\"}";
    }

    private MvcResult 가입(String loginId, String nickname, String password) throws Exception {
        return mvc.perform(post("/api/auth/signup").with(token()).contentType(MediaType.APPLICATION_JSON)
                .content(json(loginId, nickname, password))).andReturn();
    }

    private void 가입_성공(String loginId, String nickname) throws Exception {
        assertThat(가입(loginId, nickname, PW).getResponse().getStatus()).isEqualTo(201);
    }

    private MvcResult 로그인(String loginId, String password, MockHttpSession session) throws Exception {
        return mvc.perform(post("/api/auth/login").with(token()).session(session).contentType(MediaType.APPLICATION_JSON)
                .content(login(loginId, password))).andReturn();
    }

    /** 로그인에 성공한 세션을 돌려준다. */
    private MockHttpSession 로그인_성공(String loginId) throws Exception {
        MvcResult r = 로그인(loginId, PW, new MockHttpSession());
        assertThat(r.getResponse().getStatus()).isEqualTo(200);
        return (MockHttpSession) r.getRequest().getSession(false);
    }

    // ── 정상 ──

    @Test
    void 가입_로그인_글_목록_로그아웃_뒤_목록은_401_실제_쿠키와_헤더로() throws Exception {
        // 첫 응답(401 이어도)에서 CSRF 쿠키를 받는다
        Cookie xsrf = mvc.perform(get("/api/auth/me")).andExpect(status().isUnauthorized())
                .andReturn().getResponse().getCookie("XSRF-TOKEN");
        assertThat(xsrf).isNotNull();
        mvc.perform(post("/api/auth/signup").cookie(xsrf).header("X-XSRF-TOKEN", xsrf.getValue())
                        .contentType(MediaType.APPLICATION_JSON).content(json("tester01", "시험자", PW)))
                .andExpect(status().isCreated())
                .andExpect(jsonPath("$.nickname").value("시험자"));

        MvcResult login = mvc.perform(post("/api/auth/login").cookie(xsrf).header("X-XSRF-TOKEN", xsrf.getValue())
                        .contentType(MediaType.APPLICATION_JSON).content(login("tester01", PW)))
                .andExpect(status().isOk()).andReturn();
        MockHttpSession session = (MockHttpSession) login.getRequest().getSession(false);
        Cookie fresh = login.getResponse().getCookie("XSRF-TOKEN");
        assertThat(fresh).isNotNull();
        assertThat(fresh.getValue()).isNotEqualTo(xsrf.getValue()); // 로그인 뒤 토큰이 새로 발급된다

        // 새 토큰으로 쓰기가 된다
        mvc.perform(post("/api/posts").session(session).cookie(fresh).header("X-XSRF-TOKEN", fresh.getValue())
                        .contentType(MediaType.APPLICATION_JSON).content("{\"boardId\":1,\"title\":\"첫 글\",\"content\":\"내용\"}"))
                .andExpect(status().isCreated())
                .andExpect(jsonPath("$.author").value("시험자"));
        mvc.perform(get("/api/posts").session(session)).andExpect(status().isOk())
                .andExpect(jsonPath("$.content[0].author").value("시험자"));
        mvc.perform(get("/api/auth/me").session(session)).andExpect(status().isOk())
                .andExpect(jsonPath("$.loginId").value("tester01"));

        // 로그아웃 → 같은 세션으로 목록 접근은 401
        mvc.perform(post("/api/auth/logout").session(session).cookie(fresh).header("X-XSRF-TOKEN", fresh.getValue()))
                .andExpect(status().isNoContent());
        mvc.perform(get("/api/posts").session(session)).andExpect(status().isUnauthorized())
                .andExpect(jsonPath("$.message").value("로그인이 필요합니다"));
    }

    @Test
    void 글은_작성_회원과_이어진다() throws Exception {
        가입_성공("writer01", "작성자");
        MockHttpSession s = 로그인_성공("writer01");
        mvc.perform(post("/api/posts").with(token()).session(s).contentType(MediaType.APPLICATION_JSON)
                        .content("{\"boardId\":1,\"title\":\"글\",\"content\":\"내용\",\"author\":\"위조\"}"))
                .andExpect(status().isCreated()).andExpect(jsonPath("$.author").value("작성자"));
        Long memberId = members.findByLoginId("writer01").orElseThrow().getId();
        assertThat(jdbc.queryForObject("SELECT member_id FROM post", Long.class)).isEqualTo(memberId);
    }

    // ── 무인증 ──

    @Test
    void 로그인_없이는_읽기_쓰기_API_가_모두_401() throws Exception {
        mvc.perform(get("/api/posts")).andExpect(status().isUnauthorized());
        mvc.perform(get("/api/posts/1")).andExpect(status().isUnauthorized());
        mvc.perform(post("/api/posts").with(token()).contentType(MediaType.APPLICATION_JSON)
                .content("{\"boardId\":1,\"title\":\"글\",\"content\":\"내용\"}")).andExpect(status().isUnauthorized());
        mvc.perform(delete("/api/posts/1").with(token())).andExpect(status().isUnauthorized());
        mvc.perform(get("/api/auth/me")).andExpect(status().isUnauthorized());
        mvc.perform(post("/api/auth/logout").with(token())).andExpect(status().isUnauthorized());
        mvc.perform(get("/api/없는경로")).andExpect(status().isUnauthorized());
        // 가입 · 로그인 주소라도 GET 은 열려 있지 않다
        mvc.perform(get("/api/auth/login")).andExpect(status().isUnauthorized());
        mvc.perform(get("/api/auth/signup")).andExpect(status().isUnauthorized());
    }

    @Test
    void 로그아웃하면_세션이_무효가_되어_같은_세션은_401() throws Exception {
        가입_성공("logout01", "로그아웃");
        MockHttpSession s = 로그인_성공("logout01");
        mvc.perform(get("/api/posts").session(s)).andExpect(status().isOk());
        mvc.perform(post("/api/auth/logout").with(token()).session(s)).andExpect(status().isNoContent());
        assertThat(s.isInvalid()).isTrue();
        mvc.perform(get("/api/posts").session(s)).andExpect(status().isUnauthorized());
    }

    @Test
    void 만료된_세션은_401_만료_시간_30분은_FileDbMigrationTest_가_확인() throws Exception {
        가입_성공("expire01", "만료");
        MockHttpSession s = 로그인_성공("expire01");
        s.invalidate(); // 컨테이너가 만료시킨 세션과 같은 상태
        mvc.perform(get("/api/posts").session(s)).andExpect(status().isUnauthorized());
    }

    // ── CSRF ──

    @Test
    void CSRF_토큰_없이는_가입_로그인_쓰기가_403() throws Exception {
        mvc.perform(post("/api/auth/signup").contentType(MediaType.APPLICATION_JSON).content(json("nocsrf01", "토큰없음", PW)))
                .andExpect(status().isForbidden());
        mvc.perform(post("/api/auth/login").contentType(MediaType.APPLICATION_JSON).content(login("nocsrf01", PW)))
                .andExpect(status().isForbidden());
        가입_성공("csrf0001", "토큰");
        MockHttpSession s = 로그인_성공("csrf0001");
        mvc.perform(post("/api/posts").session(s).contentType(MediaType.APPLICATION_JSON)
                        .content("{\"boardId\":1,\"title\":\"글\",\"content\":\"내용\"}"))
                .andExpect(status().isForbidden());
        // 쿠키와 다른 헤더 값도 거부
        mvc.perform(post("/api/posts").session(s).cookie(new Cookie("XSRF-TOKEN", "aaa")).header("X-XSRF-TOKEN", "bbb")
                        .contentType(MediaType.APPLICATION_JSON).content("{\"boardId\":1,\"title\":\"글\",\"content\":\"내용\"}"))
                .andExpect(status().isForbidden());
        assertThat(posts.count()).isZero();
    }

    @Test
    void 로그인하면_세션_ID_가_바뀐다() throws Exception {
        가입_성공("fixate01", "고정");
        MockHttpSession pre = new MockHttpSession();
        String before = pre.getId();
        MvcResult r = 로그인("fixate01", PW, pre);
        assertThat(r.getResponse().getStatus()).isEqualTo(200);
        assertThat(r.getRequest().getSession(false).getId()).isNotEqualTo(before);
    }

    // ── 예외 ──

    @Test
    void 중복_아이디_중복_닉네임은_409() throws Exception {
        가입_성공("dup00001", "중복");
        MvcResult a = 가입("dup00001", "다른닉", PW);
        assertThat(a.getResponse().getStatus()).isEqualTo(409);
        MvcResult b = 가입("dup00002", "중복", PW);
        assertThat(b.getResponse().getStatus()).isEqualTo(409);
        assertThat(members.count()).isEqualTo(1);
    }

    @Test
    void 틀린_비밀번호와_없는_아이디는_같은_401_문구() throws Exception {
        가입_성공("login001", "로그인");
        MockHttpServletResponse wrong = 로그인("login001", "wrongpw1", new MockHttpSession()).getResponse();
        MockHttpServletResponse none = 로그인("nobody01", "wrongpw1", new MockHttpSession()).getResponse();
        assertThat(wrong.getStatus()).isEqualTo(401);
        assertThat(none.getStatus()).isEqualTo(401);
        assertThat(wrong.getContentAsString(java.nio.charset.StandardCharsets.UTF_8)).isEqualTo(none.getContentAsString(java.nio.charset.StandardCharsets.UTF_8))
                .contains("아이디 또는 비밀번호가 올바르지 않습니다");
    }

    @Test
    void 약한_비밀번호는_400() throws Exception {
        for (String weak : List.of("short1a", "onlyletters", "12345678", "abcdefg", "password")) {
            assertThat(가입("weak0001", "약함", weak).getResponse().getStatus()).as(weak).isEqualTo(400);
        }
        // 아이디와 같은 비밀번호
        assertThat(가입("abcd1234", "약함", "abcd1234").getResponse().getStatus()).isEqualTo(400);
        assertThat(members.count()).isZero();
    }

    // ── 경계 (SEC-001) ──

    @Test
    void 아이디_닉네임_형식과_길이_한도를_서버에서_다시_검증() throws Exception {
        for (String bad : List.of("abc", "a".repeat(21), "UPPER001", "with space", "한글아이디1", "a-b-c-d", "a;drop")) {
            assertThat(가입(bad, "정상닉", PW).getResponse().getStatus()).as("아이디 " + bad).isEqualTo(400);
        }
        for (String bad : List.of("가", "가".repeat(13), "닉 네임", "닉네임!", "<b>닉네임</b>")) {
            assertThat(가입("okid0001", bad, PW).getResponse().getStatus()).as("닉네임 " + bad).isEqualTo(400);
        }
        assertThat(가입("okid0002", "정상닉", "a1".repeat(33)).getResponse().getStatus()).as("비밀번호 66자").isEqualTo(400);
        // 경계값은 통과: 아이디 4 · 20자, 닉네임 2 · 12자, 비밀번호 8 · 64자
        assertThat(가입("abcd", "가나", "abcdefg1").getResponse().getStatus()).isEqualTo(201);
        assertThat(가입("a".repeat(20), "가".repeat(12), "a1".repeat(32)).getResponse().getStatus()).isEqualTo(201);
        // 빈 값 · 항목 없음
        mvc.perform(post("/api/auth/signup").with(token()).contentType(MediaType.APPLICATION_JSON).content("{}"))
                .andExpect(status().isBadRequest());
    }

    @Test
    void 비밀번호가_72바이트를_넘으면_500_이_아니라_400() throws Exception {
        // 한글 25자 = 75바이트 (64자 이하지만 BCrypt 72바이트 한도 초과)
        String longKorean = "가".repeat(24) + "a1";
        assertThat(longKorean.length()).isLessThanOrEqualTo(64);
        MvcResult r = 가입("bytes001", "바이트", longKorean);
        assertThat(r.getResponse().getStatus()).isEqualTo(400);
        assertThat(r.getResponse().getContentAsString(java.nio.charset.StandardCharsets.UTF_8)).contains("72바이트");
        // 72바이트 이내의 한글 비밀번호는 가입 · 로그인된다
        String ok = "가나다라마바사아자차" + "a1"; // 30 + 2 = 32 바이트
        assertThat(가입("bytes002", "바이트2", ok).getResponse().getStatus()).isEqualTo(201);
        assertThat(로그인("bytes002", ok, new MockHttpSession()).getResponse().getStatus()).isEqualTo(200);
        // 로그인 쪽도 터무니없이 긴 값은 400
        assertThat(로그인("bytes002", "x".repeat(300), new MockHttpSession()).getResponse().getStatus()).isEqualTo(400);
    }

    @Test
    void 비밀번호는_BCrypt_해시로만_저장되고_로그에_원문이_없다(CapturedOutput output) throws Exception {
        String secret = "Sup3rSecretPw9";
        assertThat(가입("hash0001", "해시", secret).getResponse().getStatus()).isEqualTo(201);
        로그인("hash0001", secret, new MockHttpSession());
        로그인("hash0001", "WrongPw12345", new MockHttpSession());
        // 검증에 실패하는 고유한 값(영문뿐이라 약함)이 로그에 남지 않는다 — 늘 통과하는 값으로 확인하지 않는다
        String weak = "UniqueWeakValueQzx";
        assertThat(가입("hash0002", "해시2", weak).getResponse().getStatus()).isEqualTo(400);
        // 깨진 JSON 안의 값도 로그에 남지 않는다
        String broken = "UniqueBrokenValueQzx";
        mvc.perform(post("/api/auth/login").with(token()).contentType(MediaType.APPLICATION_JSON)
                .content("{\"loginId\":\"hash0001\",\"password\":\"" + broken)).andExpect(status().isBadRequest());
        String stored = jdbc.queryForObject("SELECT password_hash FROM member WHERE login_id = 'hash0001'", String.class);
        assertThat(stored).startsWith("$2").isNotEqualTo(secret).doesNotContain(secret);
        assertThat(output.getAll()).doesNotContain(secret).doesNotContain("WrongPw12345")
                .doesNotContain(weak).doesNotContain(broken);
        assertThat(new SignupRequest("a", "b", secret).toString()).doesNotContain(secret);
        assertThat(new LoginRequest("a", secret).toString()).doesNotContain(secret);
    }

    // ── 로그인 시도 제한 ──

    @Test
    void 같은_아이디로_5번_틀리면_맞는_비밀번호도_429() throws Exception {
        가입_성공("limit001", "제한");
        for (int i = 0; i < LoginAttemptLimiter.MAX_FAILURES; i++) {
            assertThat(로그인("limit001", "wrongpw" + i, new MockHttpSession()).getResponse().getStatus()).isEqualTo(401);
        }
        MockHttpServletResponse locked = 로그인("limit001", PW, new MockHttpSession()).getResponse();
        assertThat(locked.getStatus()).isEqualTo(429);
        assertThat(locked.getContentAsString(java.nio.charset.StandardCharsets.UTF_8)).contains("너무 많습니다");
    }

    @Test
    void 없는_아이디도_같은_횟수에_같은_429() throws Exception {
        for (int i = 0; i < LoginAttemptLimiter.MAX_FAILURES; i++) {
            assertThat(로그인("ghost001", "wrongpw" + i, new MockHttpSession()).getResponse().getStatus()).isEqualTo(401);
        }
        assertThat(로그인("ghost001", "wrongpw9", new MockHttpSession()).getResponse().getStatus()).isEqualTo(429);
    }

    @Test
    void 성공하면_실패_횟수가_초기화된다() throws Exception {
        가입_성공("reset001", "초기화");
        for (int i = 0; i < LoginAttemptLimiter.MAX_FAILURES - 1; i++) {
            로그인("reset001", "wrongpw" + i, new MockHttpSession());
        }
        assertThat(로그인("reset001", PW, new MockHttpSession()).getResponse().getStatus()).isEqualTo(200);
        for (int i = 0; i < LoginAttemptLimiter.MAX_FAILURES - 1; i++) {
            로그인("reset001", "wrongpw" + i, new MockHttpSession());
        }
        assertThat(로그인("reset001", PW, new MockHttpSession()).getResponse().getStatus()).isEqualTo(200);
    }

    private static final class FakeClock extends java.time.Clock {
        java.time.Instant now = java.time.Instant.parse("2026-12-23T00:00:00Z");

        @Override public java.time.ZoneId getZone() { return java.time.ZoneOffset.UTC; }
        @Override public java.time.Clock withZone(java.time.ZoneId z) { return this; }
        @Override public java.time.Instant instant() { return now; }
    }

    private static void 시도(LoginAttemptLimiter l, String id, boolean member, int n) {
        for (int i = 0; i < n; i++) {
            l.begin(id, member);
        }
    }

    @Test
    void 제한기는_5번까지_허용하고_15분_뒤_풀린다() {
        FakeClock clock = new FakeClock();
        LoginAttemptLimiter l = new LoginAttemptLimiter(clock, 100);
        for (int i = 0; i < LoginAttemptLimiter.MAX_FAILURES; i++) {
            assertThat(l.begin("who", true)).isTrue();
        }
        assertThat(l.begin("who", true)).isFalse();
        clock.now = clock.now.plus(LoginAttemptLimiter.LOCK).minusSeconds(1);
        assertThat(l.begin("who", true)).isFalse();
        clock.now = clock.now.plusSeconds(2);
        assertThat(l.begin("who", true)).isTrue();
    }

    @Test
    void 상한이_차도_회원의_잠금은_가짜_아이디를_쏟아도_풀리지_않는다() {
        LoginAttemptLimiter l = new LoginAttemptLimiter(new FakeClock(), 100);
        시도(l, "real", true, 5);
        assertThat(l.begin("real", true)).isFalse();
        // 없는 아이디를 상한의 수십 배 쏟아붓는다 (각각 잠기도록 여러 번)
        for (int i = 0; i < 3000; i++) {
            시도(l, "fake" + i, false, 5);
        }
        assertThat(l.begin("real", true)).isFalse();
        // 풀리지 않은 다른 회원 기록을 상한 이상 만들어도(오래된 풀린 기록부터 밀려남) 잠금은 남는다
        for (int i = 0; i < 1000; i++) {
            l.begin("member" + i, true);
        }
        assertThat(l.begin("real", true)).isFalse();
        assertThat(l.size()).isLessThanOrEqualTo(200);
    }

    @Test
    void 상한이_가득_차도_새_회원_아이디는_5번_뒤_잠긴다() {
        LoginAttemptLimiter l = new LoginAttemptLimiter(new FakeClock(), 100);
        for (int i = 0; i < 100; i++) {
            l.begin("old" + i, true); // 한 번씩만 시도한 기록으로 가득 채운다
        }
        시도(l, "newbie", true, 5);
        assertThat(l.begin("newbie", true)).isFalse();
    }

    @Test
    void 회원_기록이_모두_잠긴_채_가득_차면_새_아이디는_기록하지_못하고_넘치지_않는다() {
        LoginAttemptLimiter l = new LoginAttemptLimiter(new FakeClock(), 50);
        for (int i = 0; i < 50; i++) {
            시도(l, "locked" + i, true, 5);
        }
        assertThat(l.begin("extra", true)).isTrue(); // 한계: 기록할 자리가 없어 세지 못한다
        assertThat(l.begin("locked0", true)).isFalse(); // 잠긴 기록은 그대로
        assertThat(l.size()).isLessThanOrEqualTo(50);
    }

    @Test
    void 만료된_기록은_치워진다() {
        FakeClock clock = new FakeClock();
        LoginAttemptLimiter l = new LoginAttemptLimiter(clock, 100);
        for (int i = 0; i < 100; i++) {
            l.begin("u" + i, true);
        }
        clock.now = clock.now.plus(LoginAttemptLimiter.LOCK).plusSeconds(1);
        l.begin("fresh", true);
        assertThat(l.size()).isEqualTo(1);
    }

    @Test
    void 같은_아이디로_동시에_틀려도_대조는_5번을_넘지_않는다() throws Exception {
        가입_성공("conc0001", "동시");
        Cookie xsrf = mvc.perform(get("/api/auth/me")).andReturn().getResponse().getCookie("XSRF-TOKEN");
        int n = 24;
        ExecutorService pool = Executors.newFixedThreadPool(n);
        CountDownLatch go = new CountDownLatch(1);
        List<Future<Integer>> results = new ArrayList<>();
        for (int i = 0; i < n; i++) {
            results.add(pool.submit(() -> {
                go.await();
                return mvc.perform(post("/api/auth/login").cookie(xsrf).header("X-XSRF-TOKEN", xsrf.getValue())
                                .contentType(MediaType.APPLICATION_JSON).content(login("conc0001", "wrongpw1")))
                        .andReturn().getResponse().getStatus();
            }));
        }
        go.countDown();
        int unauthorized = 0;
        int tooMany = 0;
        for (Future<Integer> f : results) {
            int code = f.get();
            if (code == 401) {
                unauthorized++;
            } else if (code == 429) {
                tooMany++;
            }
        }
        pool.shutdown();
        assertThat(unauthorized).isEqualTo(LoginAttemptLimiter.MAX_FAILURES); // 대조(401)는 정확히 5번
        assertThat(tooMany).isEqualTo(n - LoginAttemptLimiter.MAX_FAILURES);
    }

    @Test
    void 형식에_안_맞는_아이디는_세지_않고_문구는_같다() throws Exception {
        int before = limiter.size();
        for (int i = 0; i < 10; i++) {
            MockHttpServletResponse r = 로그인("ab", "wrongpw1", new MockHttpSession()).getResponse();
            assertThat(r.getStatus()).isEqualTo(401);
            assertThat(r.getContentAsString(java.nio.charset.StandardCharsets.UTF_8)).contains(AuthController.BAD_LOGIN);
        }
        assertThat(limiter.size()).isEqualTo(before);
    }

    // ── 빈 값 문구 · 로그 ──

    @Test
    void 빈_값은_항목_이름이_보이는_같은_문구() throws Exception {
        // 빈 아이디는 형식(@Pattern)도 어긋나지만 늘 「입력하세요」가 먼저 나온다
        for (int i = 0; i < 10; i++) {
            assertThat(가입("", "정상닉", PW).getResponse().getContentAsString(java.nio.charset.StandardCharsets.UTF_8))
                    .contains("아이디를 입력하세요");
        }
        assertThat(가입("okid0001", "", PW).getResponse().getContentAsString(java.nio.charset.StandardCharsets.UTF_8))
                .contains("닉네임을 입력하세요");
        assertThat(가입("okid0001", "정상닉", "").getResponse().getContentAsString(java.nio.charset.StandardCharsets.UTF_8))
                .contains("비밀번호를 입력하세요");
        assertThat(로그인("", PW, new MockHttpSession()).getResponse().getContentAsString(java.nio.charset.StandardCharsets.UTF_8))
                .contains("아이디를 입력하세요");
        assertThat(로그인("okid0001", "", new MockHttpSession()).getResponse().getContentAsString(java.nio.charset.StandardCharsets.UTF_8))
                .contains("비밀번호를 입력하세요");
        mvc.perform(post("/api/auth/signup").with(token()).contentType(MediaType.APPLICATION_JSON).content("{}"))
                .andExpect(status().isBadRequest())
                .andExpect(jsonPath("$.message").value(org.hamcrest.Matchers.containsString("입력하세요")));
    }

    @Test
    void 비밀번호에_제어_문자가_있으면_400() throws Exception {
        // NUL 뒤는 BCrypt 가 읽지 않아 약한 비밀번호가 통과하던 경로
        assertThat(가입("ctrl0001", "제어", "pass\\u0000word1").getResponse().getStatus()).isEqualTo(400);
        assertThat(members.count()).isZero();
    }

    // ── 동시 가입 ──

    @Test
    void 같은_아이디_닉네임이_동시에_들어와도_500_이_없고_한_명만_만들어진다() throws Exception {
        int n = 8;
        ExecutorService pool = Executors.newFixedThreadPool(n);
        CountDownLatch go = new CountDownLatch(1);
        List<Future<Integer>> results = new ArrayList<>();
        for (int i = 0; i < n; i++) {
            results.add(pool.submit(() -> {
                go.await();
                return 가입("race0001", "경쟁", PW).getResponse().getStatus();
            }));
        }
        go.countDown();
        int created = 0;
        for (Future<Integer> f : results) {
            int code = f.get();
            assertThat(code).isIn(201, 409);
            if (code == 201) {
                created++;
            }
        }
        pool.shutdown();
        assertThat(created).isEqualTo(1);
        assertThat(members.count()).isEqualTo(1);
    }

    // ── 로그아웃이 겹칠 때 (#1285) ──

    /** 다른 요청이 먼저 끝낸 세션 — 세션을 꺼낼 때는 살아 있었고 끝내려는 순간 이미 끝나 있다(실제 서버에서는 IllegalStateException). */
    static class EndedMeanwhile extends MockHttpSession {
        EndedMeanwhile(MockHttpSession from) {
            for (var names = from.getAttributeNames(); names.hasMoreElements(); ) {
                String n = names.nextElement();
                setAttribute(n, from.getAttribute(n));
            }
        }

        @Override
        public void invalidate() {
            super.invalidate();
            throw new IllegalStateException("Session already invalidated");
        }
    }

    @Test
    void 로그아웃이_겹쳐_세션이_이미_끝났어도_500이_아니라_204다() throws Exception {
        가입_성공("logout02", "겹침");
        MockHttpSession s = new EndedMeanwhile(로그인_성공("logout02"));
        MvcResult r = mvc.perform(post("/api/auth/logout").with(token()).session(s)).andReturn();
        assertThat(r.getResponse().getStatus()).isEqualTo(204);
        assertThat(r.getResponse().getCookie("XSRF-TOKEN")).as("새 CSRF 토큰").isNotNull();
        assertThat(s.isInvalid()).isTrue();
    }
}
