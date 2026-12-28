package demo.board.post;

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
import org.springframework.web.context.WebApplicationContext;

/** 게시판 목록 (#1113). */
@SpringBootTest
class BoardControllerTest {

    @Autowired
    WebApplicationContext context;
    @Autowired
    BoardRepository boards;
    @Autowired
    MemberRepository members;
    @Autowired
    PostRepository posts;

    MemberPrincipal who;

    @BeforeEach
    void 준비() {
        posts.deleteAll();
        members.deleteAll();
        Member m = members.save(new Member("board01", "게시판님", "해시"));
        who = new MemberPrincipal(m.getId(), m.getLoginId(), m.getNickname());
    }

    @AfterEach
    void 숨긴_게시판_치우기() {
        boards.findAll().stream().filter(Board::isHidden).forEach(boards::delete);
    }

    @Test
    void 기본_게시판_넷을_차례로_주고_일반_회원은_공지만_쓸_수_없다() throws Exception {
        MockMvc mvc = TestAuth.loggedIn(context, who);
        mvc.perform(get("/api/boards"))
                .andExpect(status().isOk())
                .andExpect(jsonPath("$.length()").value(4))
                .andExpect(jsonPath("$[0].name").value("자유"))
                .andExpect(jsonPath("$[0].writable").value(true))
                .andExpect(jsonPath("$[0].adminOnly").value(false))
                .andExpect(jsonPath("$[0].intro").value("편하게 이야기해요"))
                .andExpect(jsonPath("$[1].name").value("질문"))
                .andExpect(jsonPath("$[1].intro").value("모르는 건 물어보면 돼요"))
                .andExpect(jsonPath("$[2].name").value("정보"))
                .andExpect(jsonPath("$[2].writable").value(true))
                .andExpect(jsonPath("$[3].name").value("공지"))
                .andExpect(jsonPath("$[3].writable").value(false))
                .andExpect(jsonPath("$[3].adminOnly").value(true));
    }

    @Test
    void 관리자는_공지도_쓸_수_있다() throws Exception {
        MockMvc mvc = TestAuth.loggedIn(context, who, "ROLE_ADMIN");
        mvc.perform(get("/api/boards"))
                .andExpect(jsonPath("$[3].writable").value(true))
                .andExpect(jsonPath("$[3].adminOnly").value(true)) // 관리자에게도 공지는 관리자만 쓰는 게시판으로 표시된다
                .andExpect(jsonPath("$[0].adminOnly").value(false));
    }

    @Test
    void 숨긴_게시판은_목록에서_빠진다() throws Exception {
        boards.save(new Board("숨김", true, false));
        MockMvc mvc = TestAuth.loggedIn(context, who);
        mvc.perform(get("/api/boards")).andExpect(jsonPath("$.length()").value(4));
    }

    @Test
    void 로그인하지_않으면_401() throws Exception {
        org.springframework.test.web.servlet.setup.MockMvcBuilders.webAppContextSetup(context)
                .apply(org.springframework.security.test.web.servlet.setup.SecurityMockMvcConfigurers.springSecurity())
                .build().perform(get("/api/boards")).andExpect(status().isUnauthorized());
    }
}
