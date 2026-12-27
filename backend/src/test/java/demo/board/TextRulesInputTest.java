package demo.board;

import static org.assertj.core.api.Assertions.assertThat;
import static org.springframework.security.test.web.servlet.request.SecurityMockMvcRequestPostProcessors.csrf;
import static org.springframework.security.test.web.servlet.setup.SecurityMockMvcConfigurers.springSecurity;
import static org.springframework.test.web.servlet.request.MockMvcRequestBuilders.get;
import static org.springframework.test.web.servlet.request.MockMvcRequestBuilders.post;
import static org.springframework.test.web.servlet.request.MockMvcRequestBuilders.put;

import demo.board.admin.ReportRepository;
import demo.board.comment.Comment;
import demo.board.comment.CommentRepository;
import demo.board.member.Member;
import demo.board.member.MemberPrincipal;
import demo.board.member.MemberRepository;
import demo.board.post.Board;
import demo.board.post.BoardRepository;
import demo.board.post.Post;
import demo.board.post.PostRepository;
import java.nio.charset.StandardCharsets;
import java.util.List;
import org.junit.jupiter.api.AfterEach;
import org.junit.jupiter.api.BeforeEach;
import org.junit.jupiter.api.Test;
import org.springframework.beans.factory.annotation.Autowired;
import org.springframework.boot.test.context.SpringBootTest;
import org.springframework.http.MediaType;
import org.springframework.mock.web.MockHttpServletResponse;
import org.springframework.test.web.servlet.MockMvc;
import org.springframework.test.web.servlet.request.MockHttpServletRequestBuilder;
import org.springframework.test.web.servlet.setup.MockMvcBuilders;
import org.springframework.web.context.WebApplicationContext;

/**
 * 글자 칸 공통 규칙 (#1295) — NUL(U+0000)이 든 입력은 400 이고 DB 에 닿지 않는다(로그인 아이디 · 제목 · 본문 · 댓글 · 신고 내용 · 검색어).
 * 제목 · 본문 · 댓글이 눈에 보이지 않는 글자뿐이면 400 이고, 그런 글자를 품은 정상 글(이모지 · 다른 언어)은 한 글자도 바뀌지 않고 저장된다.
 */
@SpringBootTest
class TextRulesInputTest {

    static final String NUL = "\u0000";
    /** 줄바꿈 없는 공백 · 폭 없는 공백 · 한글 채움 문자 · 그것들과 다른 보이지 않는 글자를 섞은 것. */
    static final List<String> 안_보이는_글 = List.of(" ", "​", "ㅤ",
            "​  ㅤ️⠀‍﻿　ᅟᅠﾠ\t");
    /** 보이지 않는 글자를 품은 정상 글 — 가족 이모지(U+200D) · 하트(U+FE0F) · 페르시아어 낱말(U+200C) · 앞에 폭 없는 공백이 붙은 글. */
    static final List<String> 정상_글 = List.of("👨‍👩‍👧", "❤️ 좋아요",
            "می‌خواهم", "​보이는 글", " a");

    @Autowired WebApplicationContext context;
    @Autowired PostRepository posts;
    @Autowired CommentRepository comments;
    @Autowired ReportRepository reports;
    @Autowired MemberRepository members;
    @Autowired BoardRepository boards;
    @Autowired jakarta.persistence.EntityManagerFactory emf;

    Board 자유;
    Member 나;
    Member 남;
    MockMvc 내가;
    MockMvc 관리자가;
    MockMvc 손님이;
    Post 남의글;
    Comment 남의댓글;

    @BeforeEach
    void 준비() {
        reports.deleteAll();
        posts.deleteAll();
        members.deleteAll();
        자유 = boards.findAll().stream().filter(b -> b.getName().equals("자유")).findFirst().orElseThrow();
        나 = members.save(new Member("text0001", "글자나", "해시"));
        남 = members.save(new Member("text0002", "글자남", "해시"));
        MemberPrincipal who = new MemberPrincipal(나.getId(), 나.getLoginId(), 나.getNickname());
        내가 = TestAuth.loggedIn(context, who);
        관리자가 = TestAuth.loggedIn(context, who, "ROLE_ADMIN");
        손님이 = MockMvcBuilders.webAppContextSetup(context).apply(springSecurity()).build();
        남의글 = posts.save(new Post(자유, "남의 글", "내용", 남));
        남의댓글 = comments.save(new Comment(남의글.getId(), null, 남, "남의 댓글"));
    }

    @AfterEach
    void 치우기() {
        reports.deleteAll();
        posts.deleteAll();
        members.deleteAll();
    }

    /** JSON 글자값 — 따옴표 · 역슬래시와 제어 문자(NUL 포함)를 이스케이프한다. */
    private static String j(String s) {
        StringBuilder sb = new StringBuilder("\"");
        for (char ch : s.toCharArray()) {
            if (ch == '"' || ch == '\\') {
                sb.append('\\').append(ch);
            } else if (ch < 0x20) {
                sb.append(String.format("\\u%04x", (int) ch));
            } else {
                sb.append(ch);
            }
        }
        return sb.append('"').toString();
    }

    private String 글본문(String title, String content) {
        return "{\"boardId\":" + 자유.getId() + ",\"title\":" + j(title) + ",\"content\":" + j(content) + "}";
    }

    private static MockHttpServletRequestBuilder json(MockHttpServletRequestBuilder b, String body) {
        return b.contentType(MediaType.APPLICATION_JSON).content(body);
    }

    private record Got(int status, String body, long statements) {
    }

    /** 요청을 보내고 상태 · 본문과 그 요청이 DB 에 보낸 문장 수를 돌려준다. */
    private Got 보낸다(MockMvc mvc, MockHttpServletRequestBuilder req) throws Exception {
        org.hibernate.stat.Statistics stats = emf.unwrap(org.hibernate.SessionFactory.class).getStatistics();
        stats.setStatisticsEnabled(true);
        stats.clear();
        try {
            MockHttpServletResponse r = mvc.perform(req).andReturn().getResponse();
            return new Got(r.getStatus(), r.getContentAsString(StandardCharsets.UTF_8), stats.getPrepareStatementCount());
        } finally {
            stats.setStatisticsEnabled(false);
        }
    }

    /**
     * NUL 이 든 요청은 400 과 문구이고, DB 에 보낸 문장 수가 「같은 주소에서 컨트롤러에 닿기 전에 거절되는 요청」(기준)과 같다 —
     * 곧 이 입력 때문에 나간 질의가 없다(로그인한 요청마다 도는 공통 확인이 있으면 기준에도 똑같이 들어 있다).
     */
    private void NUL_은_400이고_DB에_닿지_않는다(String what, MockMvc mvc, MockHttpServletRequestBuilder 기준,
                                         MockHttpServletRequestBuilder nul, String message) throws Exception {
        Got base = 보낸다(mvc, 기준);
        assertThat(base.status()).as("%s 기준 요청", what).isEqualTo(400);
        Got got = 보낸다(mvc, nul);
        assertThat(got.status()).as("%s 상태", what).isEqualTo(400);
        assertThat(got.body()).as("%s 문구", what).contains(message);
        assertThat(got.statements()).as("%s 가 DB 에 보낸 문장 수(기준 %d)", what, base.statements()).isEqualTo(base.statements());
    }

    @Test
    void 제목_본문_댓글_신고_내용에_NUL_이_있으면_400이고_DB에_닿지_않는다() throws Exception {
        long 글수 = posts.count();
        long 댓글수 = comments.count();
        String 댓글주소 = "/api/posts/" + 남의글.getId() + "/comments";
        NUL_은_400이고_DB에_닿지_않는다("제목", 내가, json(post("/api/posts"), 글본문("", "내용")),
                json(post("/api/posts"), 글본문("제" + NUL + "목", "내용")), TextRules.NUL_MESSAGE);
        NUL_은_400이고_DB에_닿지_않는다("본문", 내가, json(post("/api/posts"), 글본문("제목", "")),
                json(post("/api/posts"), 글본문("제목", "내용" + NUL)), TextRules.NUL_MESSAGE);
        NUL_은_400이고_DB에_닿지_않는다("글 고치기", 내가, json(put("/api/posts/" + 남의글.getId()), 글본문("", "내용")),
                json(put("/api/posts/" + 남의글.getId()), 글본문(NUL + "제목", "내용")), TextRules.NUL_MESSAGE);
        NUL_은_400이고_DB에_닿지_않는다("댓글", 내가, json(post(댓글주소), "{\"content\":\"\"}"),
                json(post(댓글주소), "{\"content\":" + j("댓" + NUL + "글") + "}"), TextRules.NUL_MESSAGE);
        for (String url : List.of("/api/posts/" + 남의글.getId() + "/report", "/api/comments/" + 남의댓글.getId() + "/report")) {
            NUL_은_400이고_DB에_닿지_않는다("신고 내용 " + url, 내가, json(post(url), "{\"reason\":\"없는사유\"}"),
                    json(post(url), "{\"reason\":\"AD\",\"detail\":" + j("광고" + NUL) + "}"), TextRules.NUL_MESSAGE);
        }
        assertThat(posts.count()).isEqualTo(글수);
        assertThat(comments.count()).isEqualTo(댓글수);
        assertThat(reports.count()).isZero();
    }

    @Test
    void 로그인_아이디에_NUL_이_있으면_400이고_DB에_닿지_않는다() throws Exception {
        NUL_은_400이고_DB에_닿지_않는다("로그인 아이디", 손님이,
                json(post("/api/auth/login").with(csrf()), "{\"loginId\":\"\",\"password\":\"passw0rd1\"}"),
                json(post("/api/auth/login").with(csrf()), "{\"loginId\":" + j("text" + NUL + "01") + ",\"password\":\"passw0rd1\"}"),
                "아이디 또는 비밀번호가 올바르지 않습니다");
    }

    @Test
    void 검색어에_NUL_이_있으면_400이고_DB에_닿지_않는다() throws Exception {
        NUL_은_400이고_DB에_닿지_않는다("글 검색어", 내가, get("/api/posts/search").param("q", " "),
                get("/api/posts/search").param("q", "남" + NUL + "의"), TextRules.NUL_MESSAGE);
        NUL_은_400이고_DB에_닿지_않는다("관리자 회원 검색어", 관리자가, get("/api/admin/members").param("page", "-1"),
                get("/api/admin/members").param("q", "글자" + NUL), TextRules.NUL_MESSAGE);
    }

    @Test
    void 제목_본문_댓글이_보이지_않는_글자뿐이면_400_안내이고_저장되지_않는다() throws Exception {
        long 글수 = posts.count();
        long 댓글수 = comments.count();
        for (String 빈 : 안_보이는_글) {
            Got t = 보낸다(내가, json(post("/api/posts"), 글본문(빈, "내용")));
            assertThat(t.status()).as("제목 %s", j(빈)).isEqualTo(400);
            assertThat(t.body()).contains("제목을 입력하세요");
            Got c = 보낸다(내가, json(post("/api/posts"), 글본문("제목", 빈)));
            assertThat(c.status()).as("본문 %s", j(빈)).isEqualTo(400);
            assertThat(c.body()).contains("내용을 입력하세요");
            Got m = 보낸다(내가, json(post("/api/posts/" + 남의글.getId() + "/comments"), "{\"content\":" + j(빈) + "}"));
            assertThat(m.status()).as("댓글 %s", j(빈)).isEqualTo(400);
            assertThat(m.body()).contains("댓글을 입력하세요");
        }
        assertThat(posts.count()).isEqualTo(글수);
        assertThat(comments.count()).isEqualTo(댓글수);
    }

    @Test
    void 보이지_않는_글자를_품은_정상_글은_바뀌지_않고_저장된다() throws Exception {
        for (String 글 : 정상_글) {
            Got p = 보낸다(내가, json(post("/api/posts"), 글본문(글, 글)));
            assertThat(p.status()).as("글 %s", 글).isEqualTo(201);
            Got c = 보낸다(내가, json(post("/api/posts/" + 남의글.getId() + "/comments"), "{\"content\":" + j(글) + "}"));
            assertThat(c.status()).as("댓글 %s", 글).isEqualTo(201);
        }
        List<Post> 내글 = posts.findAll().stream().filter(x -> 나.getId().equals(x.memberId())).toList();
        // 본문은 받은 그대로, 제목 · 댓글은 전처럼 앞뒤 공백만 뗀 것(strip — 폭 없는 공백은 공백이 아니라 남는다)
        assertThat(내글).extracting(Post::getContent).containsExactlyInAnyOrderElementsOf(정상_글);
        assertThat(내글).extracting(Post::getTitle).containsExactlyInAnyOrderElementsOf(정상_글.stream().map(String::strip).toList());
        assertThat(comments.findByPostIdOrderByIdAsc(남의글.getId()).stream().skip(1).map(Comment::getContent).toList())
                .containsExactlyElementsOf(정상_글.stream().map(String::strip).toList());
    }

    @Test
    void 판정은_보이지_않는_글자뿐일_때만_참이다() {
        for (String 빈 : 안_보이는_글) {
            assertThat(TextRules.looksEmpty(빈)).as(j(빈)).isTrue();
        }
        assertThat(TextRules.looksEmpty("")).isTrue();
        assertThat(TextRules.looksEmpty(null)).isFalse();
        for (String 글 : 정상_글) {
            assertThat(TextRules.looksEmpty(글)).as(글).isFalse();
        }
        assertThat(TextRules.looksEmpty("́")).as("결합 부호는 혼자서도 보인다").isFalse();
        assertThat(TextRules.hasNul("a" + NUL)).isTrue();
        assertThat(TextRules.hasNul("a​")).isFalse();
        assertThat(TextRules.hasNul(null)).isFalse();
    }
}
