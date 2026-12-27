package demo.board.post;

import static org.assertj.core.api.Assertions.assertThat;
import static org.springframework.test.web.servlet.request.MockMvcRequestBuilders.get;
import static org.springframework.test.web.servlet.result.MockMvcResultMatchers.jsonPath;
import static org.springframework.test.web.servlet.result.MockMvcResultMatchers.status;

import demo.board.TestAuth;
import demo.board.member.Member;
import demo.board.member.MemberPrincipal;
import demo.board.member.MemberRepository;
import org.junit.jupiter.api.AfterEach;
import org.junit.jupiter.api.BeforeEach;
import org.junit.jupiter.api.Test;
import org.springframework.beans.factory.annotation.Autowired;
import org.springframework.boot.test.context.SpringBootTest;
import org.springframework.test.web.servlet.MockMvc;
import org.springframework.test.web.servlet.setup.MockMvcBuilders;
import org.springframework.web.context.WebApplicationContext;

/** 글 검색 (#1124). */
@SpringBootTest
class PostSearchControllerTest {

    @Autowired WebApplicationContext context;
    @Autowired PostRepository posts;
    @Autowired MemberRepository members;
    @Autowired BoardRepository boards;
    @Autowired jakarta.persistence.EntityManagerFactory emf;

    MockMvc mvc;
    Board 자유;
    Board 질문;
    Member 하린;
    Member 도윤;

    @BeforeEach
    void 준비() {
        posts.deleteAll();
        members.deleteAll();
        boards.findAll().stream().filter(Board::isHidden).forEach(boards::delete);
        자유 = boards.findAll().stream().filter(b -> b.getName().equals("자유")).findFirst().orElseThrow();
        질문 = boards.findAll().stream().filter(b -> b.getName().equals("질문")).findFirst().orElseThrow();
        하린 = members.save(new Member("harin", "김하린", "해시"));
        도윤 = members.save(new Member("doyun", "박도윤", "해시"));
        mvc = TestAuth.loggedIn(context, new MemberPrincipal(하린.getId(), 하린.getLoginId(), 하린.getNickname()));
    }

    @AfterEach
    void 숨긴_게시판_치우기() {
        posts.deleteAll();
        boards.findAll().stream().filter(Board::isHidden).forEach(boards::delete);
    }

    private Post 글(Board b, String title, String content, Member m) {
        return posts.save(new Post(b, title, content, m));
    }

    @Test
    void 검색어가_제목_내용_작성자_어디에든_있으면_찾고_최신순이다() throws Exception {
        글(자유, "점심 맛집", "지도", 하린);
        글(자유, "회의", "오늘 점심은 뭘까", 하린);
        글(자유, "점심", "x", 도윤);
        글(자유, "무관", "무관", 도윤);
        mvc.perform(get("/api/posts/search").param("q", "점심"))
                .andExpect(status().isOk())
                .andExpect(jsonPath("$.totalElements").value(3))
                .andExpect(jsonPath("$.content[0].title").value("점심"))
                .andExpect(jsonPath("$.content[2].title").value("점심 맛집"));
        mvc.perform(get("/api/posts/search").param("q", "박도윤"))
                .andExpect(jsonPath("$.totalElements").value(2));
    }

    @Test
    void 쪽을_넘길_수_있다() throws Exception {
        for (int i = 1; i <= 12; i++) {
            글(자유, "점심 " + i, "x", 하린);
        }
        mvc.perform(get("/api/posts/search").param("q", "점심"))
                .andExpect(jsonPath("$.totalElements").value(12))
                .andExpect(jsonPath("$.totalPages").value(2))
                .andExpect(jsonPath("$.content.length()").value(10))
                .andExpect(jsonPath("$.content[0].title").value("점심 12"));
        mvc.perform(get("/api/posts/search").param("q", "점심").param("page", "1"))
                .andExpect(jsonPath("$.content.length()").value(2))
                .andExpect(jsonPath("$.content[1].title").value("점심 1"));
        mvc.perform(get("/api/posts/search").param("q", "점심").param("page", "5"))
                .andExpect(jsonPath("$.content.length()").value(0))
                .andExpect(jsonPath("$.totalElements").value(12));
    }

    @Test
    void 찾을_곳을_고르면_그_칸에서만_찾는다() throws Exception {
        글(자유, "점심", "다른 말", 도윤);
        글(자유, "다른 글", "점심 이야기", 도윤);
        글(자유, "또 다른 글", "x", 하린);
        mvc.perform(get("/api/posts/search").param("q", "점심").param("field", "title"))
                .andExpect(jsonPath("$.totalElements").value(1)).andExpect(jsonPath("$.content[0].title").value("점심"));
        mvc.perform(get("/api/posts/search").param("q", "점심").param("field", "content"))
                .andExpect(jsonPath("$.totalElements").value(1)).andExpect(jsonPath("$.content[0].title").value("다른 글"));
        mvc.perform(get("/api/posts/search").param("q", "하린").param("field", "author"))
                .andExpect(jsonPath("$.totalElements").value(1)).andExpect(jsonPath("$.content[0].title").value("또 다른 글"));
        mvc.perform(get("/api/posts/search").param("q", "하린").param("field", "title"))
                .andExpect(jsonPath("$.totalElements").value(0));
    }

    @Test
    void 아이디가_아니라_닉네임만_찾고_대소문자는_가리지_않는다() throws Exception {
        글(자유, "Hello World", "Some BODY text", 하린);
        mvc.perform(get("/api/posts/search").param("q", "harin")).andExpect(jsonPath("$.totalElements").value(0));
        mvc.perform(get("/api/posts/search").param("q", "hello world").param("field", "title"))
                .andExpect(jsonPath("$.totalElements").value(1));
        mvc.perform(get("/api/posts/search").param("q", "SOME body").param("field", "content"))
                .andExpect(jsonPath("$.totalElements").value(1));
    }

    @Test
    void 게시판_안에서_찾으면_그_게시판_글만_나온다() throws Exception {
        글(자유, "점심 자유", "x", 하린);
        글(질문, "점심 질문", "x", 하린);
        mvc.perform(get("/api/posts/search").param("q", "점심").param("board", String.valueOf(질문.getId())))
                .andExpect(jsonPath("$.totalElements").value(1))
                .andExpect(jsonPath("$.content[0].boardName").value("질문"));
        mvc.perform(get("/api/posts/search").param("q", "점심")).andExpect(jsonPath("$.totalElements").value(2));
    }

    @Test
    void 결과가_없으면_빈_목록이다() throws Exception {
        글(자유, "점심", "x", 하린);
        mvc.perform(get("/api/posts/search").param("q", "없는말"))
                .andExpect(status().isOk())
                .andExpect(jsonPath("$.totalElements").value(0))
                .andExpect(jsonPath("$.totalPages").value(0))
                .andExpect(jsonPath("$.content.length()").value(0));
    }

    @Test
    void 빈_검색어와_공백뿐인_검색어와_없는_검색어는_400이다() throws Exception {
        mvc.perform(get("/api/posts/search")).andExpect(status().isBadRequest());
        mvc.perform(get("/api/posts/search").param("q", "")).andExpect(status().isBadRequest());
        mvc.perform(get("/api/posts/search").param("q", "   ")).andExpect(status().isBadRequest())
                .andExpect(jsonPath("$.message").value("검색어를 한 글자 이상 적어 주세요"));
    }

    @Test
    void 검색어는_50자까지이고_글자_수는_코드포인트로_센다() throws Exception {
        mvc.perform(get("/api/posts/search").param("q", "가".repeat(50))).andExpect(status().isOk());
        mvc.perform(get("/api/posts/search").param("q", "가".repeat(51))).andExpect(status().isBadRequest());
        // 이모지 50개 = 100 UTF-16 단위지만 50자 — 화면(Array.from)과 같게 통과한다
        mvc.perform(get("/api/posts/search").param("q", "😀".repeat(50))).andExpect(status().isOk());
        mvc.perform(get("/api/posts/search").param("q", "😀".repeat(51))).andExpect(status().isBadRequest());
        // 앞뒤 공백은 세지 않는다
        mvc.perform(get("/api/posts/search").param("q", "  " + "가".repeat(50) + "  ")).andExpect(status().isOk());
    }

    @Test
    void 특수문자는_글자_그대로_찾고_SQL이_되지_않는다() throws Exception {
        글(자유, "100% 확실", "x", 하린);
        글(자유, "100 확실", "x", 하린);
        글(자유, "a_b", "x", 하린);
        글(자유, "axb", "x", 하린);
        글(자유, "느낌표!", "x", 하린);
        글(자유, "역슬래시 \\ 와 따옴표 ' 와 주석 --", "x", 하린);
        mvc.perform(get("/api/posts/search").param("q", "%")).andExpect(jsonPath("$.totalElements").value(1));
        mvc.perform(get("/api/posts/search").param("q", "100%")).andExpect(jsonPath("$.totalElements").value(1));
        mvc.perform(get("/api/posts/search").param("q", "_")).andExpect(jsonPath("$.totalElements").value(1));
        mvc.perform(get("/api/posts/search").param("q", "a_b")).andExpect(jsonPath("$.totalElements").value(1));
        mvc.perform(get("/api/posts/search").param("q", "!")).andExpect(jsonPath("$.totalElements").value(1));
        mvc.perform(get("/api/posts/search").param("q", "\\")).andExpect(jsonPath("$.totalElements").value(1));
        mvc.perform(get("/api/posts/search").param("q", "'")).andExpect(jsonPath("$.totalElements").value(1));
        mvc.perform(get("/api/posts/search").param("q", "' OR '1'='1")).andExpect(status().isOk()).andExpect(jsonPath("$.totalElements").value(0));
        mvc.perform(get("/api/posts/search").param("q", "'; DROP TABLE post; --")).andExpect(status().isOk()).andExpect(jsonPath("$.totalElements").value(0));
        assertThat(posts.count()).isEqualTo(6); // 글이 그대로다
    }

    @Test
    void 숨긴_게시판의_글은_나오지_않고_그_게시판을_골라도_404이다() throws Exception {
        Board 숨김 = boards.save(new Board("숨김", true, false));
        글(숨김, "점심 비밀", "x", 하린);
        글(자유, "점심 공개", "x", 하린);
        mvc.perform(get("/api/posts/search").param("q", "점심"))
                .andExpect(jsonPath("$.totalElements").value(1))
                .andExpect(jsonPath("$.content[0].title").value("점심 공개"));
        mvc.perform(get("/api/posts/search").param("q", "비밀")).andExpect(jsonPath("$.totalElements").value(0));
        mvc.perform(get("/api/posts/search").param("q", "점심").param("board", String.valueOf(숨김.getId())))
                .andExpect(status().isNotFound());
        mvc.perform(get("/api/posts/search").param("q", "점심").param("board", "999999")).andExpect(status().isNotFound());
    }

    @Test
    void 숨긴_게시판_글은_전체_개수와_쪽_수에서도_빠진다() throws Exception {
        Board 숨김 = boards.save(new Board("숨김", true, false));
        글(자유, "점심 하나", "x", 하린);
        글(숨김, "점심 숨김 하나", "x", 하린);
        글(자유, "점심 둘", "x", 도윤);
        글(숨김, "점심 숨김 둘", "x", 도윤);
        글(질문, "점심 셋", "x", 하린);
        글(숨김, "점심 숨김 셋", "x", 하린);
        // size=1 이면 개수가 쪽 수와 같다 — 숨긴 글이 섞여 세어지면 3 이 아니라 6 이 된다
        mvc.perform(get("/api/posts/search").param("q", "점심").param("size", "1"))
                .andExpect(jsonPath("$.totalElements").value(3))
                .andExpect(jsonPath("$.totalPages").value(3))
                .andExpect(jsonPath("$.content.length()").value(1))
                .andExpect(jsonPath("$.content[0].title").value("점심 셋"));
        mvc.perform(get("/api/posts/search").param("q", "점심").param("size", "1").param("page", "2"))
                .andExpect(jsonPath("$.content[0].title").value("점심 하나"));
        mvc.perform(get("/api/posts/search").param("q", "점심").param("size", "1").param("page", "3"))
                .andExpect(jsonPath("$.content.length()").value(0));
        // 게시판 안 검색도 같다 — 보이는 자유 게시판에는 두 건, 숨긴 게시판 글은 개수에 안 든다
        mvc.perform(get("/api/posts/search").param("q", "점심").param("size", "1").param("board", String.valueOf(자유.getId())))
                .andExpect(jsonPath("$.totalElements").value(2))
                .andExpect(jsonPath("$.totalPages").value(2))
                .andExpect(jsonPath("$.content[0].title").value("점심 둘"));
    }

    @Test
    void 잘못된_인자는_400이다() throws Exception {
        mvc.perform(get("/api/posts/search").param("q", "a").param("field", "tag")).andExpect(status().isBadRequest());
        mvc.perform(get("/api/posts/search").param("q", "a").param("page", "-1")).andExpect(status().isBadRequest());
        mvc.perform(get("/api/posts/search").param("q", "a").param("size", "0")).andExpect(status().isBadRequest());
        mvc.perform(get("/api/posts/search").param("q", "a").param("size", "51")).andExpect(status().isBadRequest());
    }

    @Test
    void 한_쪽을_읽는_질의는_글_수에_상관없이_두_번이다() throws Exception {
        for (int i = 1; i <= 10; i++) {
            글(i % 2 == 0 ? 자유 : 질문, "점심 " + i, "x", i % 2 == 0 ? 하린 : 도윤);
        }
        org.hibernate.stat.Statistics stats = emf.unwrap(org.hibernate.SessionFactory.class).getStatistics();
        stats.setStatisticsEnabled(true);
        stats.clear();
        mvc.perform(get("/api/posts/search").param("q", "점심")).andExpect(jsonPath("$.content.length()").value(10));
        assertThat(stats.getPrepareStatementCount()).isLessThanOrEqualTo(3); // 글 + 작성자 + 게시판 한 번 · 전체 개수 한 번 + 요청마다 정지 확인 한 번(#1128)
        stats.setStatisticsEnabled(false);
    }

    @Test
    void 로그인하지_않으면_401() throws Exception {
        MockMvcBuilders.webAppContextSetup(context)
                .apply(org.springframework.security.test.web.servlet.setup.SecurityMockMvcConfigurers.springSecurity()).build()
                .perform(get("/api/posts/search").param("q", "a"))
                .andExpect(status().isUnauthorized());
    }

    /** 시작 위치(page × size)가 int 를 넘으면 DB 질의가 500 으로 깨지던 것 (#1244). */
    @Test
    void 아주_큰_쪽_번호는_검색에서_500이_아니라_400이다() throws Exception {
        mvc.perform(get("/api/posts/search?q=글&page=2147483647")).andExpect(status().isBadRequest());
        mvc.perform(get("/api/posts/search?q=글&page=2147483647&size=50")).andExpect(status().isBadRequest());
        mvc.perform(get("/api/posts/search?q=글&page=1000")).andExpect(status().isOk());
    }
}
