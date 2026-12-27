package demo.board.member;

import static org.assertj.core.api.Assertions.assertThat;
import static org.springframework.test.web.servlet.request.MockMvcRequestBuilders.get;
import static org.springframework.test.web.servlet.request.MockMvcRequestBuilders.post;
import static org.springframework.test.web.servlet.request.MockMvcRequestBuilders.put;
import static org.springframework.test.web.servlet.result.MockMvcResultMatchers.jsonPath;
import static org.springframework.test.web.servlet.result.MockMvcResultMatchers.status;

import demo.board.post.PostRepository;
import jakarta.servlet.http.Cookie;
import org.junit.jupiter.api.BeforeEach;
import org.junit.jupiter.api.Test;
import org.springframework.beans.factory.annotation.Autowired;
import org.springframework.boot.test.autoconfigure.web.servlet.AutoConfigureMockMvc;
import org.springframework.boot.test.context.SpringBootTest;
import org.springframework.http.MediaType;
import org.springframework.mock.web.MockHttpSession;
import org.springframework.test.web.servlet.MockMvc;
import org.springframework.test.web.servlet.MvcResult;
import org.springframework.test.web.servlet.request.RequestPostProcessor;

/** 내 정보(닉네임 · 소개 한 줄) 고치기 시험 (#1112). 실제 세션 · CSRF 쿠키로 요청한다. */
@SpringBootTest
@AutoConfigureMockMvc
class ProfileControllerTest {

    static final String PW = "passw0rd1";

    @Autowired
    MockMvc mvc;

    @Autowired
    PostRepository posts;

    @Autowired
    MemberRepository members;

    @BeforeEach
    void 비우기() {
        posts.deleteAll();
        members.deleteAll();
    }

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

    private MockHttpSession 가입_로그인(String loginId, String nickname) throws Exception {
        mvc.perform(post("/api/auth/signup").with(token()).contentType(MediaType.APPLICATION_JSON)
                .content("{\"loginId\":\"" + loginId + "\",\"nickname\":\"" + nickname + "\",\"password\":\"" + PW + "\"}"))
                .andExpect(status().isCreated());
        MvcResult r = mvc.perform(post("/api/auth/login").with(token()).contentType(MediaType.APPLICATION_JSON)
                .content("{\"loginId\":\"" + loginId + "\",\"password\":\"" + PW + "\"}")).andExpect(status().isOk()).andReturn();
        return (MockHttpSession) r.getRequest().getSession(false);
    }

    private org.springframework.test.web.servlet.ResultActions 고치기(MockHttpSession s, String body) throws Exception {
        return mvc.perform(put("/api/auth/me").with(token()).session(s).contentType(MediaType.APPLICATION_JSON).content(body));
    }

    private static String body(String nickname, String bio) {
        return "{\"nickname\":\"" + nickname + "\",\"bio\":\"" + bio + "\"}";
    }

    // ── 정상 ──

    @Test
    void 닉네임과_소개를_고치면_글_작성자_이름과_내_정보에_반영된다() throws Exception {
        MockHttpSession s = 가입_로그인("writer01", "옛이름");
        mvc.perform(get("/api/auth/me").session(s)).andExpect(jsonPath("$.bio").value(""));
        mvc.perform(post("/api/posts").with(token()).session(s).contentType(MediaType.APPLICATION_JSON)
                .content("{\"boardId\":1,\"title\":\"글\",\"content\":\"내용\"}")).andExpect(status().isCreated());

        고치기(s, body("새이름", "  점심 고르는 걸 좋아해요  ")).andExpect(status().isOk())
                .andExpect(jsonPath("$.nickname").value("새이름"))
                .andExpect(jsonPath("$.bio").value("점심 고르는 걸 좋아해요")); // 앞뒤 공백은 뗀다

        // 옛 글도 새 닉네임으로 보인다
        mvc.perform(get("/api/posts").session(s)).andExpect(jsonPath("$.content[0].author").value("새이름"));
        // 같은 세션의 내 정보 · 새로 로그인해도 새 값
        mvc.perform(get("/api/auth/me").session(s)).andExpect(jsonPath("$.nickname").value("새이름"))
                .andExpect(jsonPath("$.bio").value("점심 고르는 걸 좋아해요"));
        MvcResult again = mvc.perform(post("/api/auth/login").with(token()).contentType(MediaType.APPLICATION_JSON)
                .content("{\"loginId\":\"writer01\",\"password\":\"" + PW + "\"}")).andExpect(status().isOk())
                .andExpect(jsonPath("$.nickname").value("새이름")).andExpect(jsonPath("$.bio").value("점심 고르는 걸 좋아해요")).andReturn();
        assertThat(again.getResponse().getStatus()).isEqualTo(200);
    }

    @Test
    void 내_닉네임_그대로_소개만_고쳐도_되고_소개를_비울_수_있다() throws Exception {
        MockHttpSession s = 가입_로그인("writer01", "그대로");
        고치기(s, body("그대로", "소개")).andExpect(status().isOk()).andExpect(jsonPath("$.bio").value("소개"));
        고치기(s, body("그대로", "")).andExpect(status().isOk()).andExpect(jsonPath("$.bio").value(""));
    }

    // ── 예외 ──

    @Test
    void 빈_닉네임은_400_옛_값이_남는다() throws Exception {
        MockHttpSession s = 가입_로그인("writer01", "그대로");
        고치기(s, body("", "소개")).andExpect(status().isBadRequest());
        고치기(s, body("   ", "소개")).andExpect(status().isBadRequest());
        assertThat(members.findByLoginId("writer01").orElseThrow().getNickname()).isEqualTo("그대로");
    }

    @Test
    void 다른_회원이_쓰는_닉네임은_409() throws Exception {
        가입_로그인("other01", "남의이름");
        MockHttpSession s = 가입_로그인("writer01", "내이름");
        고치기(s, body("남의이름", "")).andExpect(status().isConflict())
                .andExpect(jsonPath("$.message").value("이미 사용 중인 닉네임입니다"));
        assertThat(members.findByLoginId("writer01").orElseThrow().getNickname()).isEqualTo("내이름");
    }

    @Test
    void 비로그인은_401() throws Exception {
        mvc.perform(put("/api/auth/me").with(token()).contentType(MediaType.APPLICATION_JSON).content(body("새이름", "")))
                .andExpect(status().isUnauthorized());
    }

    @Test
    void CSRF_토큰_없이는_거부된다() throws Exception {
        MockHttpSession s = 가입_로그인("writer01", "그대로");
        mvc.perform(put("/api/auth/me").session(s).contentType(MediaType.APPLICATION_JSON).content(body("새이름", "")))
                .andExpect(status().isForbidden());
    }

    // ── 경계 ──

    @Test
    void 닉네임_형식과_길이를_서버에서_다시_검증한다() throws Exception {
        MockHttpSession s = 가입_로그인("writer01", "그대로");
        for (String bad : new String[] {"가", "열세글자열세글자열세글자열", "닉 네임", "<b>x</b>", "닉네임!"}) {
            고치기(s, body(bad, "")).andExpect(status().isBadRequest());
        }
        고치기(s, body("열두글자열두글자열두글자", "")).andExpect(status().isOk()); // 12자는 된다
    }

    @Test
    void 소개는_60자까지_코드포인트로_센다_넘으면_말없이_자르지_않고_400() throws Exception {
        MockHttpSession s = 가입_로그인("writer01", "그대로");
        String sixty = "가".repeat(60);
        고치기(s, body("그대로", sixty)).andExpect(status().isOk());
        고치기(s, body("그대로", sixty + "나")).andExpect(status().isBadRequest())
                .andExpect(jsonPath("$.message").value(org.hamcrest.Matchers.containsString("60자")));
        assertThat(members.findByLoginId("writer01").orElseThrow().getBio()).isEqualTo(sixty); // 옛 값 그대로
        // 이모지는 한 글자(코드포인트) — 글자 수 60 이면 UTF-16 으로는 120 이어도 통과
        String emoji60 = "😀".repeat(60);
        고치기(s, body("그대로", emoji60)).andExpect(status().isOk());
        고치기(s, body("그대로", emoji60 + "😀")).andExpect(status().isBadRequest());
        // 앞뒤 공백은 글자 수에 넣지 않는다
        고치기(s, body("그대로", " " + sixty + " ")).andExpect(status().isOk());
    }

    @Test
    void 소개에_줄바꿈이나_제어_문자는_400_태그는_글자로만_저장된다() throws Exception {
        MockHttpSession s = 가입_로그인("writer01", "그대로");
        고치기(s, "{\"nickname\":\"그대로\",\"bio\":\"한 줄\\n두 줄\"}").andExpect(status().isBadRequest());
        고치기(s, "{\"nickname\":\"그대로\",\"bio\":\"a\\u0000b\"}").andExpect(status().isBadRequest());
        // NEL(U+0085) · 제어 문자 끝(U+009F) · 줄 구분(U+2028) · 문단 구분(U+2029)도 한 줄이 아니므로 거부
        for (String c : new String[] {"\\u0085", "\\u009f", "\\u2028", "\\u2029"}) {
            고치기(s, "{\"nickname\":\"그대로\",\"bio\":\"a" + c + "b\"}").andExpect(status().isBadRequest());
        }
        고치기(s, body("그대로", "<script>alert(1)</script>")).andExpect(status().isOk())
                .andExpect(jsonPath("$.bio").value("<script>alert(1)</script>")); // 일반 텍스트 — 화면이 글자로 보인다
        고치기(s, "{\"nickname\":\"그대로\"}").andExpect(status().isBadRequest()); // 소개 항목이 없으면 거부
    }

    @Test
    void 아이디나_회원_번호를_함께_보내도_남의_정보는_바뀌지_않는다() throws Exception {
        가입_로그인("victim01", "피해자");
        Long victimId = members.findByLoginId("victim01").orElseThrow().getId();
        MockHttpSession s = 가입_로그인("writer01", "내이름");
        고치기(s, "{\"loginId\":\"victim01\",\"id\":" + victimId + ",\"memberId\":" + victimId
                + ",\"nickname\":\"바뀜\",\"bio\":\"내 소개\"}").andExpect(status().isOk())
                .andExpect(jsonPath("$.loginId").value("writer01"));
        Member victim = members.findById(victimId).orElseThrow();
        assertThat(victim.getNickname()).isEqualTo("피해자");
        assertThat(victim.getBio()).isEmpty();
        Member me = members.findByLoginId("writer01").orElseThrow();
        assertThat(me.getNickname()).isEqualTo("바뀜");
        assertThat(me.getBio()).isEqualTo("내 소개");
    }

    @Test
    void 저장은_세션을_새로_만들거나_다시_담지_않는다() throws Exception {
        MockHttpSession s = 가입_로그인("writer01", "그대로");
        Object before = s.getAttribute("SPRING_SECURITY_CONTEXT");
        assertThat(before).isNotNull();
        MvcResult r = 고치기(s, body("바뀐이름", "소개")).andExpect(status().isOk()).andReturn();
        // 같은 세션 · 같은 인증 그대로 — 로그아웃과 겹쳐도 저장이 로그인을 되살리지 않는다
        assertThat(r.getRequest().getSession(false)).isSameAs(s);
        assertThat(s.getAttribute("SPRING_SECURITY_CONTEXT")).isSameAs(before);
        // 닉네임은 DB 에서 읽는다 — 세션에 옛 값이 남아 있어도 /me 는 새 이름
        mvc.perform(get("/api/auth/me").session(s)).andExpect(status().isOk())
                .andExpect(jsonPath("$.nickname").value("바뀐이름"));
        // 로그인 없는 저장은 401 이고 세션도 만들지 않는다
        MvcResult anon = mvc.perform(put("/api/auth/me").with(token()).contentType(MediaType.APPLICATION_JSON)
                .content(body("몰래", "")))
                .andExpect(status().isUnauthorized()).andReturn();
        assertThat(anon.getRequest().getSession(false)).isNull();
    }
}
