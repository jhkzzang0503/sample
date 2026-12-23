package demo.board;

import static org.springframework.test.web.servlet.request.MockMvcRequestBuilders.delete;
import static org.springframework.test.web.servlet.request.MockMvcRequestBuilders.get;
import static org.springframework.test.web.servlet.request.MockMvcRequestBuilders.post;
import static org.springframework.test.web.servlet.result.MockMvcResultMatchers.jsonPath;
import static org.springframework.test.web.servlet.result.MockMvcResultMatchers.status;

import static org.assertj.core.api.Assertions.assertThat;

import org.junit.jupiter.api.BeforeEach;
import org.junit.jupiter.api.Test;
import org.springframework.beans.factory.annotation.Autowired;
import org.springframework.boot.test.context.SpringBootTest;
import org.springframework.http.MediaType;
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
        assertThat(stats.getPrepareStatementCount()).isLessThanOrEqualTo(2);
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
}
