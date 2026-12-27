package demo.board.admin;

import static org.assertj.core.api.Assertions.assertThat;
import static org.springframework.test.web.servlet.request.MockMvcRequestBuilders.get;
import static org.springframework.test.web.servlet.request.MockMvcRequestBuilders.post;
import static org.springframework.test.web.servlet.request.MockMvcRequestBuilders.put;
import static org.springframework.test.web.servlet.result.MockMvcResultMatchers.jsonPath;
import static org.springframework.test.web.servlet.result.MockMvcResultMatchers.status;

import demo.board.member.MemberRepository;
import demo.board.post.Board;
import demo.board.post.BoardRepository;
import demo.board.post.PostRepository;
import jakarta.servlet.http.Cookie;
import org.junit.jupiter.api.AfterEach;
import org.junit.jupiter.api.BeforeEach;
import org.junit.jupiter.api.Test;
import org.springframework.beans.factory.annotation.Autowired;
import org.springframework.boot.test.autoconfigure.web.servlet.AutoConfigureMockMvc;
import org.springframework.boot.test.context.SpringBootTest;
import org.springframework.http.MediaType;
import org.springframework.mock.web.MockHttpSession;
import org.springframework.test.web.servlet.MockMvc;
import org.springframework.test.web.servlet.MvcResult;

/**
 * 관리자 게시판 관리 + 첫 관리자 지정 (#1114). 로그인 · CSRF 는 실제 경로로 한다 —
 * 목록에는 앞뒤 공백 · 빈 칸 · 대문자 섞인 항목을 일부러 둔다.
 */
@SpringBootTest(properties = "board.admin-login-ids= boss0001 , ,Other0001,")
@AutoConfigureMockMvc
class AdminBoardControllerTest {

    static final String PW = "passw0rd1";

    @Autowired
    MockMvc mvc;
    @Autowired
    BoardRepository boards;
    @Autowired
    PostRepository posts;
    @Autowired
    MemberRepository members;
    @Autowired
    org.springframework.security.crypto.password.PasswordEncoder encoder;

    @BeforeEach
    @AfterEach
    void 비우기() {
        posts.deleteAll();
        members.deleteAll();
        boards.findAll().stream().filter(b -> b.getId() > 4).forEach(boards::delete);
        boards.findAll().stream().filter(Board::isHidden).forEach(b -> {
            b.setHidden(false);
            boards.save(b);
        });
    }

    private Cookie xsrf() throws Exception {
        return mvc.perform(get("/api/auth/me")).andReturn().getResponse().getCookie("XSRF-TOKEN");
    }

    private void 가입(String id) throws Exception {
        if (id.equals("boss0001")) {
            // 관리자 목록의 아이디는 가입으로 만들 수 없다(#1285) — 「먼저 가입한 회원이 목록에 든」 상태를 직접 만든다. 로그인은 실제 경로 그대로다
            members.saveAndFlush(new demo.board.member.Member(id, id.substring(0, 4) + "님", encoder.encode(PW)));
            return;
        }
        Cookie c = xsrf();
        mvc.perform(post("/api/auth/signup").cookie(c).header("X-XSRF-TOKEN", c.getValue())
                .contentType(MediaType.APPLICATION_JSON)
                .content("{\"loginId\":\"" + id + "\",\"nickname\":\"" + id.substring(0, 4) + "님\",\"password\":\"" + PW + "\"}"))
                .andExpect(status().isCreated());
    }

    /** 가입하고 로그인한 세션 — 응답의 새 CSRF 쿠키도 함께 준다. */
    private record Login(MockHttpSession session, Cookie xsrf, MvcResult result) {
    }

    private Login 로그인(String id) throws Exception {
        Cookie c = xsrf();
        MvcResult r = mvc.perform(post("/api/auth/login").cookie(c).header("X-XSRF-TOKEN", c.getValue())
                .contentType(MediaType.APPLICATION_JSON)
                .content("{\"loginId\":\"" + id + "\",\"password\":\"" + PW + "\"}"))
                .andExpect(status().isOk()).andReturn();
        return new Login((MockHttpSession) r.getRequest().getSession(false), r.getResponse().getCookie("XSRF-TOKEN"), r);
    }

    private Login 가입하고_로그인(String id) throws Exception {
        가입(id);
        return 로그인(id);
    }

    private org.springframework.test.web.servlet.request.MockHttpServletRequestBuilder 쓰기(
            org.springframework.test.web.servlet.request.MockHttpServletRequestBuilder b, Login l, String body) {
        return b.session(l.session()).cookie(l.xsrf()).header("X-XSRF-TOKEN", l.xsrf().getValue())
                .contentType(MediaType.APPLICATION_JSON).content(body);
    }

    private long 추가(Login admin, String name) throws Exception {
        MvcResult r = mvc.perform(쓰기(post("/api/admin/boards"), admin, "{\"name\":\"" + name + "\"}"))
                .andExpect(status().isCreated()).andReturn();
        return ((Number) com.jayway.jsonpath.JsonPath.read(r.getResponse().getContentAsString(), "$.id")).longValue();
    }

    private void 숨김(Login admin, long id, boolean hidden) throws Exception {
        mvc.perform(쓰기(put("/api/admin/boards/" + id + "/hidden"), admin, "{\"hidden\":" + hidden + "}"))
                .andExpect(status().isOk()).andExpect(jsonPath("$.hidden").value(hidden));
    }

    // ── 첫 관리자 지정 ──

    @Test
    void 먼저_가입한_회원이_설정_목록에_있으면_로그인할_때_관리자고_그_밖은_아니다() throws Exception {
        Login boss = 가입하고_로그인("boss0001");
        mvc.perform(get("/api/auth/me").session(boss.session())).andExpect(jsonPath("$.admin").value(true));
        boss.result().getResponse(); // 로그인 응답에도 같은 표시
        assertThat(boss.result().getResponse().getContentAsString()).contains("\"admin\":true");
        Login other = 가입하고_로그인("normal01");
        mvc.perform(get("/api/auth/me").session(other.session())).andExpect(jsonPath("$.admin").value(false));
    }

    @Test
    void 공백과_빈_칸은_무시하고_대소문자_다른_아이디는_관리자가_아니다() throws Exception {
        // 목록의 「Other0001」 은 아이디 규칙(소문자)에 맞지 않아 어떤 가입 아이디와도 맞지 않는다 — 소문자로 바꿔 맞추지도 않는다
        Login l = 가입하고_로그인("other0001");
        mvc.perform(get("/api/auth/me").session(l.session())).andExpect(jsonPath("$.admin").value(false));
        // 비슷한 아이디(앞에 글자를 덧붙임)도 아니다
        Login l2 = 가입하고_로그인("xboss0001");
        mvc.perform(get("/api/auth/me").session(l2.session())).andExpect(jsonPath("$.admin").value(false));
    }

    private org.springframework.test.web.servlet.ResultActions 가입_요청(String id, String nick) throws Exception {
        Cookie c = xsrf();
        return mvc.perform(post("/api/auth/signup").cookie(c).header("X-XSRF-TOKEN", c.getValue())
                .contentType(MediaType.APPLICATION_JSON)
                .content("{\"loginId\":\"" + id + "\",\"nickname\":\"" + nick + "\",\"password\":\"" + PW + "\"}"));
    }

    @Test
    void 관리자_목록에_있는데_아직_없는_아이디로는_가입할_수_없고_쓰는_아이디와_같은_답이다() throws Exception {
        가입("taken001");
        String taken = 가입_요청("taken001", "겹침이").andExpect(status().isConflict()).andReturn().getResponse()
                .getContentAsString(java.nio.charset.StandardCharsets.UTF_8);
        String listed = 가입_요청("boss0001", "노리는이").andExpect(status().isConflict()).andReturn().getResponse()
                .getContentAsString(java.nio.charset.StandardCharsets.UTF_8);
        assertThat(listed).as("목록이 드러나지 않게 쓰는 아이디와 같은 답").isEqualTo(taken).contains("이미 사용 중인 아이디입니다");
        // 모양만 바꾼 것(대문자 · 앞뒤 빈칸)은 가입의 아이디 형식 검증에서 400 — 가입은 아이디를 다듬지 않으므로 그대로 저장되는 길이 없다
        for (String shaped : new String[] {"BOSS0001", "Boss0001", " boss0001", "boss0001 ", "boss0001\\t", "Other0001"}) {
            가입_요청(shaped, "노리는이").andExpect(status().isBadRequest());
        }
        assertThat(members.findAll()).extracting(demo.board.member.Member::getLoginId).containsExactly("taken001");
        // 목록에 없는 아이디는 전처럼 가입된다(목록의 「Other0001」 과 대소문자만 다른 것 포함 — 관리자가 아니다)
        가입_요청("other0001", "다른이").andExpect(status().isCreated()).andExpect(jsonPath("$.admin").value(false));
    }

    @Test
    void 설정이_비면_관리자가_없을_뿐_오류가_아니다() {
        AdminProperties none = new AdminProperties("");
        assertThat(none.isAdmin("boss0001")).isFalse();
        assertThat(new AdminProperties(" , ,").isAdmin("")).isFalse();
        assertThat(none.authoritiesFor("boss0001")).extracting(Object::toString).containsExactly("ROLE_USER");
        assertThat(new AdminProperties("boss0001").authoritiesFor("boss0001")).extracting(Object::toString)
                .containsExactly("ROLE_USER", "ROLE_ADMIN");
    }

    // ── 게시판 추가 · 숨김 · 되살림 ──

    @Test
    void 관리자가_게시판을_추가하고_숨기고_되살린다_숨긴_동안_글은_보존된다() throws Exception {
        Login admin = 가입하고_로그인("boss0001");
        long id = 추가(admin, "중고 나눔");
        mvc.perform(get("/api/boards").session(admin.session()))
                .andExpect(jsonPath("$.length()").value(5)).andExpect(jsonPath("$[4].name").value("중고 나눔"))
                .andExpect(jsonPath("$[4].writable").value(true));

        // 그 게시판에 글을 쓴 뒤 숨긴다
        mvc.perform(쓰기(post("/api/posts"), admin, "{\"boardId\":" + id + ",\"title\":\"팝니다\",\"content\":\"내용\"}"))
                .andExpect(status().isCreated());
        long postId = posts.findAll().get(0).getId();
        숨김(admin, id, true);
        mvc.perform(get("/api/boards").session(admin.session())).andExpect(jsonPath("$.length()").value(4));
        mvc.perform(get("/api/posts/" + postId).session(admin.session())).andExpect(status().isNotFound());
        mvc.perform(get("/api/posts?board=" + id).session(admin.session())).andExpect(status().isNotFound());
        mvc.perform(쓰기(post("/api/posts"), admin, "{\"boardId\":" + id + ",\"title\":\"새 글\",\"content\":\"내용\"}"))
                .andExpect(status().isNotFound());
        assertThat(posts.count()).isEqualTo(1); // 글은 지워지지 않았다

        // 관리자 목록에는 숨긴 것도 글 수와 함께 나온다
        mvc.perform(get("/api/admin/boards").session(admin.session()))
                .andExpect(jsonPath("$.length()").value(5))
                .andExpect(jsonPath("$[4].hidden").value(true)).andExpect(jsonPath("$[4].postCount").value(1));

        숨김(admin, id, true); // 빠르게 두 번 눌러도 같은 결과
        숨김(admin, id, false);
        mvc.perform(get("/api/posts/" + postId).session(admin.session())).andExpect(status().isOk())
                .andExpect(jsonPath("$.title").value("팝니다"));
        mvc.perform(get("/api/boards").session(admin.session())).andExpect(jsonPath("$.length()").value(5));
    }

    @Test
    void 이름이_비었거나_길거나_겹치면_거부한다() throws Exception {
        Login admin = 가입하고_로그인("boss0001");
        mvc.perform(쓰기(post("/api/admin/boards"), admin, "{\"name\":\"   \"}")).andExpect(status().isBadRequest())
                .andExpect(jsonPath("$.message").value("이름을 적어 주세요"));
        mvc.perform(쓰기(post("/api/admin/boards"), admin, "{\"name\":\"" + "가".repeat(51) + "\"}"))
                .andExpect(status().isBadRequest());
        mvc.perform(쓰기(post("/api/admin/boards"), admin, "{\"name\":\"자유\"}")).andExpect(status().isConflict())
                .andExpect(jsonPath("$.message").value("이미 있는 게시판이에요"));
        long id = 추가(admin, "나눔");
        mvc.perform(쓰기(post("/api/admin/boards"), admin, "{\"name\":\" 나눔 \"}")).andExpect(status().isConflict());
        숨김(admin, id, true);
        // 숨긴 게시판과 같은 이름도 겹친다
        mvc.perform(쓰기(post("/api/admin/boards"), admin, "{\"name\":\"나눔\"}")).andExpect(status().isConflict());
        mvc.perform(쓰기(put("/api/admin/boards/999999/hidden"), admin, "{\"hidden\":true}")).andExpect(status().isNotFound());
        mvc.perform(쓰기(put("/api/admin/boards/" + id + "/hidden"), admin, "{}")).andExpect(status().isBadRequest());
    }

    // ── 접근 거부 (SEC-007 · 008) ──

    @Test
    void 일반_회원은_서버에서_거부되고_아무것도_바뀌지_않는다() throws Exception {
        Login admin = 가입하고_로그인("boss0001");
        long id = 추가(admin, "나눔");
        Login user = 가입하고_로그인("normal01");
        mvc.perform(get("/api/admin/boards").session(user.session())).andExpect(status().isForbidden());
        mvc.perform(쓰기(post("/api/admin/boards"), user, "{\"name\":\"몰래\"}")).andExpect(status().isForbidden())
                .andExpect(jsonPath("$.message").value(AdminBoardController.ADMIN_ONLY));
        mvc.perform(쓰기(put("/api/admin/boards/" + id + "/hidden"), user, "{\"hidden\":true}")).andExpect(status().isForbidden());
        assertThat(boards.existsByName("몰래")).isFalse();
        assertThat(boards.findById(id).orElseThrow().isHidden()).isFalse();
    }

    @Test
    void 로그인하지_않으면_401() throws Exception {
        mvc.perform(get("/api/admin/boards")).andExpect(status().isUnauthorized());
    }
}
