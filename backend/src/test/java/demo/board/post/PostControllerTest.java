package demo.board.post;

import static org.springframework.test.web.servlet.request.MockMvcRequestBuilders.delete;
import static org.springframework.test.web.servlet.request.MockMvcRequestBuilders.get;
import static org.springframework.test.web.servlet.request.MockMvcRequestBuilders.post;
import static org.springframework.test.web.servlet.request.MockMvcRequestBuilders.put;
import static org.springframework.test.web.servlet.result.MockMvcResultMatchers.jsonPath;
import static org.springframework.test.web.servlet.result.MockMvcResultMatchers.status;

import static org.assertj.core.api.Assertions.assertThat;

import demo.board.TestAuth;
import demo.board.member.Member;
import demo.board.member.MemberPrincipal;
import demo.board.member.MemberRepository;
import org.junit.jupiter.api.BeforeEach;
import org.junit.jupiter.api.Test;
import org.springframework.beans.factory.annotation.Autowired;
import org.springframework.boot.test.context.SpringBootTest;
import org.springframework.http.MediaType;
import org.springframework.mock.web.MockHttpSession;
import org.springframework.test.web.servlet.MockMvc;
import org.springframework.web.context.WebApplicationContext;

@SpringBootTest
class PostControllerTest {

    @Autowired
    WebApplicationContext context;

    /** 로그인한 회원 「글쓴이」 로 요청하는 MockMvc (인증 · CSRF 시험은 AuthControllerTest). */
    MockMvc mvc;

    @Autowired
    PostRepository posts;

    @Autowired
    MemberRepository members;

    @Autowired
    BoardRepository boards;

    /** 시드된 게시판 — 자유 · 공지 (V1 · V4). */
    Long 자유;
    Long 공지;

    @Autowired
    jakarta.persistence.EntityManagerFactory emf;

    @BeforeEach
    void 비우기() {
        posts.deleteAll();
        members.deleteAll();
        boards.findAll().stream().filter(Board::isHidden).forEach(b -> boards.delete(b)); // 시험이 만든 숨긴 게시판
        자유 = boards.findAll().stream().filter(b -> b.getName().equals("자유")).findFirst().orElseThrow().getId();
        공지 = boards.findAll().stream().filter(b -> b.getName().equals("공지")).findFirst().orElseThrow().getId();
        Member m = members.save(new Member("writer1", "글쓴이", "해시"));
        mvc = TestAuth.loggedIn(context, new MemberPrincipal(m.getId(), m.getLoginId(), m.getNickname()));
    }

    /** 글 n개를 「글 1」 ~ 「글 n」 순서로 쓴다. */
    private void 글_쓰기(int n) throws Exception {
        for (int i = 1; i <= n; i++) {
            mvc.perform(post("/api/posts").contentType(MediaType.APPLICATION_JSON)
                            .content("{\"boardId\":" + 자유 + ",\"title\":\"글 " + i + "\",\"content\":\"내용\",\"author\":\"개발자\"}"))
                    .andExpect(status().isCreated());
        }
    }

    @Test
    void 글을_쓰고_목록에서_본다() throws Exception {
        mvc.perform(post("/api/posts").contentType(MediaType.APPLICATION_JSON)
                        .content("{\"boardId\":" + 자유 + ",\"title\":\"첫 글\",\"content\":\"내용\",\"author\":\"개발자\"}"))
                .andExpect(status().isCreated())
                .andExpect(jsonPath("$.id").exists());

        mvc.perform(get("/api/posts"))
                .andExpect(status().isOk())
                .andExpect(jsonPath("$.content[0].title").value("첫 글"));
    }

    @Test
    void 글이_0개면_빈_목록과_0페이지() throws Exception {
        mvc.perform(get("/api/posts").param("page", "0").param("size", "10"))
                .andExpect(status().isOk())
                .andExpect(jsonPath("$.content.length()").value(0))
                .andExpect(jsonPath("$.totalElements").value(0))
                .andExpect(jsonPath("$.totalPages").value(0));
    }

    @Test
    void 글이_10개면_1페이지에_최신부터_10개() throws Exception {
        글_쓰기(10);
        mvc.perform(get("/api/posts").param("page", "0").param("size", "10"))
                .andExpect(status().isOk())
                .andExpect(jsonPath("$.content.length()").value(10))
                .andExpect(jsonPath("$.content[0].title").value("글 10"))
                .andExpect(jsonPath("$.content[9].title").value("글 1"))
                .andExpect(jsonPath("$.totalElements").value(10))
                .andExpect(jsonPath("$.totalPages").value(1))
                .andExpect(jsonPath("$.page").value(0))
                .andExpect(jsonPath("$.size").value(10));
    }

    @Test
    void 글이_11개면_2페이지에_가장_오래된_1개() throws Exception {
        글_쓰기(11);
        mvc.perform(get("/api/posts").param("page", "0").param("size", "10"))
                .andExpect(jsonPath("$.content.length()").value(10))
                .andExpect(jsonPath("$.content[0].title").value("글 11"))
                .andExpect(jsonPath("$.totalElements").value(11))
                .andExpect(jsonPath("$.totalPages").value(2));
        mvc.perform(get("/api/posts").param("page", "1").param("size", "10"))
                .andExpect(status().isOk())
                .andExpect(jsonPath("$.content.length()").value(1))
                .andExpect(jsonPath("$.content[0].title").value("글 1"))
                .andExpect(jsonPath("$.page").value(1));
    }

    @Test
    void page_size_없이_부르면_최신부터_첫_10개() throws Exception {
        글_쓰기(11);
        mvc.perform(get("/api/posts"))
                .andExpect(status().isOk())
                .andExpect(jsonPath("$.content.length()").value(10))
                .andExpect(jsonPath("$.content[0].title").value("글 11"))
                .andExpect(jsonPath("$.page").value(0))
                .andExpect(jsonPath("$.size").value(10));
    }

    @Test
    void 마지막_페이지를_넘는_page는_빈_목록() throws Exception {
        글_쓰기(3);
        mvc.perform(get("/api/posts").param("page", "5").param("size", "10"))
                .andExpect(status().isOk())
                .andExpect(jsonPath("$.content.length()").value(0))
                .andExpect(jsonPath("$.totalElements").value(3))
                .andExpect(jsonPath("$.totalPages").value(1));
    }

    @Test
    void 잘못된_page_size는_400() throws Exception {
        mvc.perform(get("/api/posts").param("page", "-1")).andExpect(status().isBadRequest());
        mvc.perform(get("/api/posts").param("size", "0")).andExpect(status().isBadRequest());
        mvc.perform(get("/api/posts").param("size", "51")).andExpect(status().isBadRequest());
        mvc.perform(get("/api/posts").param("page", "abc")).andExpect(status().isBadRequest());
    }

    @Test
    void size_경계값_1과_50은_정상() throws Exception {
        mvc.perform(get("/api/posts").param("size", "1")).andExpect(status().isOk());
        mvc.perform(get("/api/posts").param("size", "50")).andExpect(status().isOk());
    }

    @Test
    void 제목_앞뒤_공백은_지운다_작성자는_로그인_회원_닉네임() throws Exception {
        mvc.perform(post("/api/posts").contentType(MediaType.APPLICATION_JSON)
                        .content("{\"boardId\":" + 자유 + ",\"title\":\"  첫  글  \",\"content\":\"내용\"}"))
                .andExpect(status().isCreated())
                .andExpect(jsonPath("$.title").value("첫  글"))
                .andExpect(jsonPath("$.author").value("글쓴이"));
    }

    @Test
    void 요청에_author_를_보내도_무시하고_회원_닉네임으로_저장() throws Exception {
        mvc.perform(post("/api/posts").contentType(MediaType.APPLICATION_JSON)
                        .content("{\"boardId\":" + 자유 + ",\"title\":\"첫 글\",\"content\":\"내용\",\"author\":\"남의이름\"}"))
                .andExpect(status().isCreated())
                .andExpect(jsonPath("$.author").value("글쓴이"));
        mvc.perform(get("/api/posts"))
                .andExpect(jsonPath("$.content[0].author").value("글쓴이"));
    }

    @Test
    void 공백만_있는_제목은_400() throws Exception {
        mvc.perform(post("/api/posts").contentType(MediaType.APPLICATION_JSON)
                        .content("{\"boardId\":" + 자유 + ",\"title\":\"   \",\"content\":\"내용\",\"author\":\"개발자\"}"))
                .andExpect(status().isBadRequest());
    }

    @Test
    void 빈_제목은_400() throws Exception {
        mvc.perform(post("/api/posts").contentType(MediaType.APPLICATION_JSON)
                        .content("{\"boardId\":" + 자유 + ",\"title\":\"\",\"content\":\"내용\",\"author\":\"개발자\"}"))
                .andExpect(status().isBadRequest());
    }

    @Test
    void 깨진_JSON은_400과_안내() throws Exception {
        mvc.perform(post("/api/posts").contentType(MediaType.APPLICATION_JSON).content("{\"boardId\":" + 자유 + ",\"title\":\"첫 글\","))
                .andExpect(status().isBadRequest())
                .andExpect(jsonPath("$.message").value("요청 형식이 올바르지 않습니다"));
    }

    private String body(String title) {
        return "{\"boardId\":" + 자유 + ",\"title\":\"" + title + "\",\"content\":\"내용\",\"author\":\"개발자\"}";
    }

    @Test
    void 제목_100자는_저장된다() throws Exception {
        mvc.perform(post("/api/posts").contentType(MediaType.APPLICATION_JSON).content(body("가".repeat(100))))
                .andExpect(status().isCreated());
    }

    @Test
    void 제목_101자는_400과_안내() throws Exception {
        mvc.perform(post("/api/posts").contentType(MediaType.APPLICATION_JSON).content(body("가".repeat(101))))
                .andExpect(status().isBadRequest())
                .andExpect(jsonPath("$.message").value("제목은 100자 이하로 입력하세요"));
    }

    @Test
    void 앞뒤_공백은_지운_뒤_센다() throws Exception {
        mvc.perform(post("/api/posts").contentType(MediaType.APPLICATION_JSON).content(body("  " + "a".repeat(100) + "  ")))
                .andExpect(status().isCreated())
                .andExpect(jsonPath("$.title").value("a".repeat(100)));
        mvc.perform(post("/api/posts").contentType(MediaType.APPLICATION_JSON).content(body("  " + "a".repeat(101) + "  ")))
                .andExpect(status().isBadRequest());
    }

    @Test
    void 이모지도_한_글자로_센다() throws Exception {
        mvc.perform(post("/api/posts").contentType(MediaType.APPLICATION_JSON).content(body("😀".repeat(100))))
                .andExpect(status().isCreated());
        mvc.perform(post("/api/posts").contentType(MediaType.APPLICATION_JSON).content(body("😀".repeat(101))))
                .andExpect(status().isBadRequest());
    }

    private String body(String content, String author) {
        return "{\"boardId\":" + 자유 + ",\"title\":\"제목\",\"content\":\"" + content + "\",\"author\":\"" + author + "\"}";
    }

    @Test
    void 내용_4000자는_저장되고_4001자는_400과_안내() throws Exception {
        mvc.perform(post("/api/posts").contentType(MediaType.APPLICATION_JSON).content(body("가".repeat(4000), "개발자")))
                .andExpect(status().isCreated());
        mvc.perform(post("/api/posts").contentType(MediaType.APPLICATION_JSON).content(body("가".repeat(4001), "개발자")))
                .andExpect(status().isBadRequest())
                .andExpect(jsonPath("$.message").value("내용은 4000자 이하로 입력하세요"));
    }

    @Test
    void 내용_이모지는_코드포인트_4000이하여도_UTF16이_4000을_넘으면_400() throws Exception {
        mvc.perform(post("/api/posts").contentType(MediaType.APPLICATION_JSON).content(body("😀".repeat(2000), "개발자")))
                .andExpect(status().isCreated());
        mvc.perform(post("/api/posts").contentType(MediaType.APPLICATION_JSON).content(body("😀".repeat(2001), "개발자")))
                .andExpect(status().isBadRequest())
                .andExpect(jsonPath("$.message").value("내용은 4000자 이하로 입력하세요"));
        mvc.perform(post("/api/posts").contentType(MediaType.APPLICATION_JSON).content(body("😀".repeat(4000), "개발자")))
                .andExpect(status().isBadRequest());
    }

    @Test
    void 목록은_작성자가_달라도_쿼리가_글_수에_따라_늘지_않는다() throws Exception {
        for (int i = 0; i < 10; i++) {
            Member m = members.save(new Member("nplus" + String.format("%02d", i), "작성" + i, "해시"));
            posts.save(new Post(boards.findById(자유).orElseThrow(), "글 " + i, "내용", m));
        }
        org.hibernate.stat.Statistics stats = emf.unwrap(org.hibernate.SessionFactory.class).getStatistics();
        stats.setStatisticsEnabled(true);
        stats.clear();
        mvc.perform(get("/api/posts").param("size", "10")).andExpect(status().isOk())
                .andExpect(jsonPath("$.content.length()").value(10))
                .andExpect(jsonPath("$.content[0].author").value("작성9"));
        // 글 쪽지 한 번 + 전체 개수 한 번 — 작성자를 글마다 따로 읽으면 10 이상이 된다
        assertThat(stats.getPrepareStatementCount()).isLessThanOrEqualTo(3); // 글 목록 질의 · 개수 질의 + 요청마다 정지 확인 한 번(#1128)
        stats.setStatisticsEnabled(false);
    }

    // ---- 게시판 (#1113) ----

    private String 글(Long boardId, String title) {
        return "{\"boardId\":" + boardId + ",\"title\":\"" + title + "\",\"content\":\"내용\"}";
    }

    private Long 게시판_id(String name) {
        return boards.findAll().stream().filter(b -> b.getName().equals(name)).findFirst().orElseThrow().getId();
    }

    @Test
    void 게시판을_골라_쓰면_그_게시판_목록에만_나온다() throws Exception {
        Long 질문 = 게시판_id("질문");
        mvc.perform(post("/api/posts").contentType(MediaType.APPLICATION_JSON).content(글(자유, "자유 글")))
                .andExpect(status().isCreated())
                .andExpect(jsonPath("$.boardId").value(자유.intValue()))
                .andExpect(jsonPath("$.boardName").value("자유"));
        mvc.perform(post("/api/posts").contentType(MediaType.APPLICATION_JSON).content(글(질문, "질문 글")))
                .andExpect(status().isCreated());

        mvc.perform(get("/api/posts").param("board", 자유.toString()))
                .andExpect(jsonPath("$.content.length()").value(1))
                .andExpect(jsonPath("$.content[0].title").value("자유 글"))
                .andExpect(jsonPath("$.totalElements").value(1));
        mvc.perform(get("/api/posts").param("board", 질문.toString()))
                .andExpect(jsonPath("$.content.length()").value(1))
                .andExpect(jsonPath("$.content[0].title").value("질문 글"));
        // board 없이 부르면 모든 게시판
        mvc.perform(get("/api/posts")).andExpect(jsonPath("$.totalElements").value(2));
    }

    @Test
    void 게시판을_안_고르면_400() throws Exception {
        mvc.perform(post("/api/posts").contentType(MediaType.APPLICATION_JSON)
                        .content("{\"title\":\"제목\",\"content\":\"내용\"}"))
                .andExpect(status().isBadRequest())
                .andExpect(jsonPath("$.message").value("게시판을 고르세요"));
    }

    @Test
    void 일반_회원이_공지에_쓰면_403_이고_글이_남지_않는다() throws Exception {
        mvc.perform(post("/api/posts").contentType(MediaType.APPLICATION_JSON).content(글(공지, "공지 글")))
                .andExpect(status().isForbidden())
                .andExpect(jsonPath("$.message").value("관리자만 글을 쓸 수 있는 게시판입니다"));
        assertThat(posts.count()).isZero();
    }

    @Test
    void 관리자_역할이면_공지에_쓸_수_있다() throws Exception {
        Member m = members.findAll().get(0);
        MockMvc admin = TestAuth.loggedIn(context, new MemberPrincipal(m.getId(), m.getLoginId(), m.getNickname()), "ROLE_ADMIN");
        admin.perform(post("/api/posts").contentType(MediaType.APPLICATION_JSON).content(글(공지, "공지 글")))
                .andExpect(status().isCreated())
                .andExpect(jsonPath("$.boardName").value("공지"));
        mvc.perform(get("/api/posts").param("board", 공지.toString()))
                .andExpect(jsonPath("$.content[0].title").value("공지 글"));
    }

    @Test
    void 숨긴_게시판과_없는_게시판은_목록_쓰기_모두_같은_404() throws Exception {
        Board 숨김 = boards.save(new Board("숨김", true, false));
        String 없는_글 = 글(9_999_999L, "제목");
        String 숨긴_글 = 글(숨김.getId(), "제목");

        var 없음 = mvc.perform(get("/api/posts").param("board", "9999999")).andExpect(status().isNotFound())
                .andReturn().getResponse().getContentAsString();
        var 숨김_목록 = mvc.perform(get("/api/posts").param("board", 숨김.getId().toString())).andExpect(status().isNotFound())
                .andReturn().getResponse().getContentAsString();
        assertThat(숨김_목록).isEqualTo(없음);
        var 쓰기_없음 = mvc.perform(post("/api/posts").contentType(MediaType.APPLICATION_JSON).content(없는_글))
                .andExpect(status().isNotFound()).andReturn().getResponse().getContentAsString();
        var 쓰기_숨김 = mvc.perform(post("/api/posts").contentType(MediaType.APPLICATION_JSON).content(숨긴_글))
                .andExpect(status().isNotFound()).andReturn().getResponse().getContentAsString();
        assertThat(쓰기_숨김).isEqualTo(쓰기_없음);
    }

    @Test
    void 숨긴_게시판_글은_전체_목록에서_빠지고_직접_주소와_삭제도_404() throws Exception {
        Member m = members.findAll().get(0);
        Board 숨김 = boards.save(new Board("숨김", true, false));
        Post 숨긴_글 = posts.save(new Post(숨김, "숨긴 글", "내용", m));
        Post 보이는_글 = posts.save(new Post(boards.findById(자유).orElseThrow(), "보이는 글", "내용", m));

        mvc.perform(get("/api/posts"))
                .andExpect(jsonPath("$.totalElements").value(1))
                .andExpect(jsonPath("$.content[0].title").value("보이는 글"));
        mvc.perform(get("/api/posts/" + 숨긴_글.getId())).andExpect(status().isNotFound());
        mvc.perform(delete("/api/posts/" + 숨긴_글.getId())).andExpect(status().isNotFound());
        assertThat(posts.existsById(숨긴_글.getId())).isTrue(); // 지워지지 않았다
        mvc.perform(get("/api/posts/" + 보이는_글.getId())).andExpect(status().isOk());
    }

    // ───── 고치기 · 지우기 · 조회 수 (#1115) ─────

    private Member 다른_회원() {
        return members.save(new Member("other001", "남의글", "해시"));
    }

    private MockMvc 로그인(Member m) {
        return TestAuth.loggedIn(context, new MemberPrincipal(m.getId(), m.getLoginId(), m.getNickname()));
    }

    private Post 내_글(String title) {
        return posts.save(new Post(boards.findById(자유).orElseThrow(), title, "내용", members.findByLoginId("writer1").orElseThrow()));
    }

    private String 고침(Long boardId, String title, String content) {
        return "{\"boardId\":" + boardId + ",\"title\":\"" + title + "\",\"content\":\"" + content + "\"}";
    }

    @Test
    void 본인_글을_고치면_제목_내용_게시판이_바뀌고_작성자_시각_조회_수는_그대로() throws Exception {
        Post p = 내_글("처음");
        Long 질문 = boards.findAll().stream().filter(b -> b.getName().equals("질문")).findFirst().orElseThrow().getId();
        posts.addView(p.getId());
        var 전 = posts.findById(p.getId()).orElseThrow();
        mvc.perform(put("/api/posts/" + p.getId()).contentType(MediaType.APPLICATION_JSON).content(고침(질문, "  고친 제목  ", "고친 내용")))
                .andExpect(status().isOk())
                .andExpect(jsonPath("$.title").value("고친 제목"))
                .andExpect(jsonPath("$.content").value("고친 내용"))
                .andExpect(jsonPath("$.boardName").value("질문"))
                .andExpect(jsonPath("$.author").value("글쓴이"))
                .andExpect(jsonPath("$.viewCount").value(1))
                .andExpect(jsonPath("$.mine").value(true));
        Post 후 = posts.findById(p.getId()).orElseThrow();
        assertThat(후.getCreatedAt()).isEqualTo(전.getCreatedAt());
        assertThat(후.getViewCount()).isEqualTo(1);
        assertThat(후.getAuthor()).isEqualTo("글쓴이");
    }

    @Test
    void 남의_글_고치기는_403_이고_글은_그대로() throws Exception {
        Post p = 내_글("내 글");
        MockMvc 남 = 로그인(다른_회원());
        남.perform(put("/api/posts/" + p.getId()).contentType(MediaType.APPLICATION_JSON).content(고침(자유, "빼앗음", "바꿈")))
                .andExpect(status().isForbidden())
                .andExpect(jsonPath("$.message").value("본인이 쓴 글만 고치거나 지울 수 있습니다"));
        assertThat(posts.findById(p.getId()).orElseThrow().getTitle()).isEqualTo("내 글");
    }

    @Test
    void 남의_글_지우기는_403_이고_글이_남는다() throws Exception {
        Post p = 내_글("내 글");
        로그인(다른_회원()).perform(delete("/api/posts/" + p.getId())).andExpect(status().isForbidden());
        assertThat(posts.existsById(p.getId())).isTrue();
    }

    @Test
    void 본인_글을_지운다() throws Exception {
        Post p = 내_글("지울 글");
        mvc.perform(delete("/api/posts/" + p.getId())).andExpect(status().isNoContent());
        assertThat(posts.existsById(p.getId())).isFalse();
        mvc.perform(get("/api/posts/" + p.getId())).andExpect(status().isNotFound());
    }

    @Test
    void 고치기에서도_빈_제목_공백_제목_빈_내용은_400_이고_글은_그대로() throws Exception {
        Post p = 내_글("원래");
        for (String body : new String[] {고침(자유, "", "내용"), 고침(자유, "   ", "내용"), 고침(자유, "제목", ""), "{\"title\":\"제목\",\"content\":\"내용\"}"}) {
            mvc.perform(put("/api/posts/" + p.getId()).contentType(MediaType.APPLICATION_JSON).content(body))
                    .andExpect(status().isBadRequest());
        }
        assertThat(posts.findById(p.getId()).orElseThrow().getTitle()).isEqualTo("원래");
    }

    @Test
    void 고치기에서도_제목_100자_내용_4000자_한도를_서버가_다시_검증한다() throws Exception {
        Post p = 내_글("원래");
        mvc.perform(put("/api/posts/" + p.getId()).contentType(MediaType.APPLICATION_JSON).content(고침(자유, "가".repeat(101), "내용")))
                .andExpect(status().isBadRequest()).andExpect(jsonPath("$.message").value("제목은 100자 이하로 입력하세요"));
        mvc.perform(put("/api/posts/" + p.getId()).contentType(MediaType.APPLICATION_JSON).content(고침(자유, "제목", "나".repeat(4001))))
                .andExpect(status().isBadRequest()).andExpect(jsonPath("$.message").value("내용은 4000자 이하로 입력하세요"));
        mvc.perform(put("/api/posts/" + p.getId()).contentType(MediaType.APPLICATION_JSON).content(고침(자유, "가".repeat(100), "나".repeat(4000))))
                .andExpect(status().isOk());
        assertThat(posts.findById(p.getId()).orElseThrow().getContent()).hasSize(4000);
    }

    @Test
    void 고칠_때_숨긴_게시판_없는_게시판은_404_공지는_일반_회원_403_이고_글은_그대로() throws Exception {
        Post p = 내_글("원래");
        Board 숨김 = boards.save(new Board("숨김", true, false));
        mvc.perform(put("/api/posts/" + p.getId()).contentType(MediaType.APPLICATION_JSON).content(고침(숨김.getId(), "제목", "내용")))
                .andExpect(status().isNotFound());
        mvc.perform(put("/api/posts/" + p.getId()).contentType(MediaType.APPLICATION_JSON).content(고침(9_999_999L, "제목", "내용")))
                .andExpect(status().isNotFound());
        mvc.perform(put("/api/posts/" + p.getId()).contentType(MediaType.APPLICATION_JSON).content(고침(공지, "제목", "내용")))
                .andExpect(status().isForbidden());
        Post 후 = posts.findById(p.getId()).orElseThrow();
        assertThat(후.getTitle()).isEqualTo("원래");
        assertThat(후.getBoardId()).isEqualTo(자유);
    }

    @Test
    void 없는_글_숨긴_게시판_글_고치기는_404() throws Exception {
        mvc.perform(put("/api/posts/9999999").contentType(MediaType.APPLICATION_JSON).content(고침(자유, "제목", "내용")))
                .andExpect(status().isNotFound());
        Board 숨김 = boards.save(new Board("숨김", true, false));
        Post 숨긴 = posts.save(new Post(숨김, "숨긴 글", "내용", members.findByLoginId("writer1").orElseThrow()));
        mvc.perform(put("/api/posts/" + 숨긴.getId()).contentType(MediaType.APPLICATION_JSON).content(고침(자유, "제목", "내용")))
                .andExpect(status().isNotFound());
    }

    @Test
    void 글_상세는_내_글이면_mine_true_남의_글이면_false_글쓴이의_글_수도_준다() throws Exception {
        Post p = 내_글("글 1");
        내_글("글 2");
        mvc.perform(get("/api/posts/" + p.getId()))
                .andExpect(jsonPath("$.mine").value(true)).andExpect(jsonPath("$.authorPostCount").value(2));
        로그인(다른_회원()).perform(get("/api/posts/" + p.getId()))
                .andExpect(jsonPath("$.mine").value(false)).andExpect(jsonPath("$.authorPostCount").value(2));
    }

    @Test
    void 글을_열면_조회_수가_늘고_새_글은_0에서_시작한다() throws Exception {
        Post p = 내_글("글");
        assertThat(posts.findById(p.getId()).orElseThrow().getViewCount()).isZero();
        mvc.perform(get("/api/posts/" + p.getId()).session(new MockHttpSession()))
                .andExpect(jsonPath("$.viewCount").value(1));
        mvc.perform(get("/api/posts/" + p.getId()).session(new MockHttpSession()))
                .andExpect(jsonPath("$.viewCount").value(2)); // 다른 세션은 따로 센다
        assertThat(posts.findById(p.getId()).orElseThrow().getViewCount()).isEqualTo(2);
    }

    @Test
    void 같은_세션이_연달아_새로고침해도_한_번만_센다_글_고치기_불러오기와_목록은_세지_않는다() throws Exception {
        Post p = 내_글("글");
        MockHttpSession s = new MockHttpSession();
        for (int i = 0; i < 5; i++) {
            mvc.perform(get("/api/posts/" + p.getId()).session(s)).andExpect(jsonPath("$.viewCount").value(1));
        }
        mvc.perform(get("/api/posts/" + p.getId()).param("count", "false").session(new MockHttpSession()))
                .andExpect(jsonPath("$.viewCount").value(1));
        mvc.perform(get("/api/posts")).andExpect(jsonPath("$.content[0].viewCount").value(1));
        assertThat(posts.findById(p.getId()).orElseThrow().getViewCount()).isEqualTo(1);
    }

    @Test
    void 다른_글은_따로_세고_30분이_지나면_다시_센다() {
        MockHttpSession s = new MockHttpSession();
        long t = 1_000_000L;
        assertThat(ViewDedupe.shouldCount(s, 1L, t)).isTrue();
        assertThat(ViewDedupe.shouldCount(s, 2L, t + 1)).isTrue();
        assertThat(ViewDedupe.shouldCount(s, 1L, t + 29 * 60_000L)).isFalse();
        assertThat(ViewDedupe.shouldCount(s, 1L, t + 30 * 60_000L)).isTrue();
    }

    @Test
    void 세션에_둔_기록은_개수_한도를_넘지_않는다() {
        MockHttpSession s = new MockHttpSession();
        for (long id = 1; id <= ViewDedupe.MAX + 50; id++) {
            assertThat(ViewDedupe.shouldCount(s, id, 1_000L + id)).isTrue();
        }
        assertThat(((java.util.Map<?, ?>) s.getAttribute(ViewDedupe.ATTR))).hasSize(ViewDedupe.MAX);
        // 가장 오래된 것은 밀려나 다시 센다 · 가장 최근 것은 아직 기억한다
        assertThat(ViewDedupe.shouldCount(s, ViewDedupe.MAX + 50L, 5_000L)).isFalse();
        assertThat(ViewDedupe.shouldCount(s, 1L, 5_001L)).isTrue();
    }

    @Test
    void 조회_수를_더해도_다른_칸은_바뀌지_않는다() {
        Post p = 내_글("글");
        Post 전 = posts.findById(p.getId()).orElseThrow();
        posts.addView(p.getId());
        posts.addView(p.getId());
        Post 후 = posts.findById(p.getId()).orElseThrow();
        assertThat(후.getViewCount()).isEqualTo(2);
        assertThat(후.getTitle()).isEqualTo(전.getTitle());
        assertThat(후.getContent()).isEqualTo(전.getContent());
        assertThat(후.getCreatedAt()).isEqualTo(전.getCreatedAt());
        assertThat(후.getBoardId()).isEqualTo(전.getBoardId());
    }

    @Test
    void 조회_수가_동시에_더해져도_덜_세지_않는다() throws Exception {
        Post p = 내_글("글");
        var pool = java.util.concurrent.Executors.newFixedThreadPool(8);
        try {
            var tasks = new java.util.ArrayList<java.util.concurrent.Future<?>>();
            for (int i = 0; i < 40; i++) {
                tasks.add(pool.submit(() -> posts.addView(p.getId())));
            }
            for (var f : tasks) {
                f.get();
            }
        } finally {
            pool.shutdown();
        }
        assertThat(posts.findById(p.getId()).orElseThrow().getViewCount()).isEqualTo(40);
    }

    @Test
    void 기록이_없는_세션의_첫_요청들이_겹쳐도_한_번만_센다() throws Exception {
        // 세션마다 16개 요청이 동시에 처음 들어온다 — 기록 칸을 읽고 만드는 사이에 끼어들면 둘 이상이 센다
        var pool = java.util.concurrent.Executors.newFixedThreadPool(16);
        try {
            for (int round = 0; round < 200; round++) {
                MockHttpSession s = new MockHttpSession();
                var gate = new java.util.concurrent.CyclicBarrier(16);
                var tasks = new java.util.ArrayList<java.util.concurrent.Future<Boolean>>();
                for (int i = 0; i < 16; i++) {
                    tasks.add(pool.submit(() -> {
                        gate.await();
                        return ViewDedupe.shouldCount(s, 7L, 1_000L);
                    }));
                }
                int counted = 0;
                for (var f : tasks) {
                    if (f.get()) {
                        counted++;
                    }
                }
                assertThat(counted).as("라운드 " + round).isEqualTo(1);
            }
        } finally {
            pool.shutdown();
        }
    }

    /** 전각 공백(U+3000)만 있는 제목 · 내용은 @NotBlank 가 못 걸러 빈 글이 저장되던 것 (#1244). 글쓰기 · 고치기 모두. */
    @Test
    void 전각_공백만_있는_제목_내용은_400_안내이고_저장되지_않는다() throws Exception {
        String 전각 = "\u3000\u3000";
        mvc.perform(post("/api/posts").contentType(MediaType.APPLICATION_JSON).content(고침(자유, 전각, "내용")))
                .andExpect(status().isBadRequest()).andExpect(jsonPath("$.message").value("제목을 입력하세요"));
        mvc.perform(post("/api/posts").contentType(MediaType.APPLICATION_JSON).content(고침(자유, "제목", 전각)))
                .andExpect(status().isBadRequest()).andExpect(jsonPath("$.message").value("내용을 입력하세요"));
        assertThat(posts.count()).isZero();
        Post p = 내_글("원래");
        mvc.perform(put("/api/posts/" + p.getId()).contentType(MediaType.APPLICATION_JSON).content(고침(자유, 전각, "내용")))
                .andExpect(status().isBadRequest()).andExpect(jsonPath("$.message").value("제목을 입력하세요"));
        mvc.perform(put("/api/posts/" + p.getId()).contentType(MediaType.APPLICATION_JSON).content(고침(자유, "제목", 전각)))
                .andExpect(status().isBadRequest()).andExpect(jsonPath("$.message").value("내용을 입력하세요"));
        assertThat(posts.findById(p.getId()).orElseThrow().getTitle()).isEqualTo("원래");
    }

    /** 빈 값과 새 검사가 함께 걸려도 안내는 한 줄만 나간다(이어 붙지 않는다) — 제목 · 내용이 모두 비면 내용 쪽 문구(항목 이름 순) (#1244). */
    @Test
    void 빈_제목_내용은_안내_문구_하나만_나간다() throws Exception {
        for (String 빈 : new String[] {"", "\u3000"}) {
            mvc.perform(post("/api/posts").contentType(MediaType.APPLICATION_JSON).content(고침(자유, 빈, "내용")))
                    .andExpect(status().isBadRequest()).andExpect(jsonPath("$.message").value("제목을 입력하세요"));
            mvc.perform(post("/api/posts").contentType(MediaType.APPLICATION_JSON).content(고침(자유, 빈, 빈)))
                    .andExpect(status().isBadRequest()).andExpect(jsonPath("$.message").value("내용을 입력하세요"));
        }
    }

    /** 시작 위치(page × size)가 int 를 넘으면 DB 질의가 500 으로 깨지던 것 (#1244). 끝을 넘은 쪽은 그대로 빈 목록. */
    @Test
    void 아주_큰_쪽_번호는_목록에서_500이_아니라_400이다() throws Exception {
        mvc.perform(get("/api/posts?page=2147483647")).andExpect(status().isBadRequest());
        mvc.perform(get("/api/posts?page=2147483647&size=50")).andExpect(status().isBadRequest());
        mvc.perform(get("/api/posts?page=1000&size=10")).andExpect(status().isOk()).andExpect(jsonPath("$.content").isEmpty());
    }
}
