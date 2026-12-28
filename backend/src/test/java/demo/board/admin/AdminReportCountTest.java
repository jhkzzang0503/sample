package demo.board.admin;

import static org.springframework.test.web.servlet.request.MockMvcRequestBuilders.get;
import static org.springframework.test.web.servlet.request.MockMvcRequestBuilders.put;
import static org.springframework.test.web.servlet.result.MockMvcResultMatchers.jsonPath;
import static org.springframework.test.web.servlet.result.MockMvcResultMatchers.status;

import demo.board.TestAuth;
import demo.board.member.Member;
import demo.board.member.MemberPrincipal;
import demo.board.member.MemberRepository;
import demo.board.post.Board;
import demo.board.post.BoardRepository;
import demo.board.post.Post;
import demo.board.post.PostRepository;
import org.junit.jupiter.api.AfterEach;
import org.junit.jupiter.api.BeforeEach;
import org.junit.jupiter.api.Test;
import org.springframework.beans.factory.annotation.Autowired;
import org.springframework.boot.test.context.SpringBootTest;
import org.springframework.http.MediaType;
import org.springframework.test.web.servlet.MockMvc;
import org.springframework.web.context.WebApplicationContext;

/** 알림 개수 응답의 처리할 신고 수 (#1363) — 관리자에게만 · 처리하면 줄고 · 100 에서 멈춘다. */
@SpringBootTest
class AdminReportCountTest {

    @Autowired WebApplicationContext context;
    @Autowired PostRepository posts;
    @Autowired MemberRepository members;
    @Autowired BoardRepository boards;
    @Autowired ReportRepository reports;
    @Autowired AdminActionRepository actions;

    Member 관리;
    Member 회원;
    Board 자유;
    MockMvc 관리자로;
    MockMvc 회원으로;

    @BeforeEach
    void 준비() {
        치움();
        members.deleteAll();
        자유 = boards.findAll().stream().filter(b -> b.getName().equals("자유")).findFirst().orElseThrow();
        관리 = members.save(new Member("cnt00001", "관리", "해시"));
        회원 = members.save(new Member("cnt00002", "회원", "해시"));
        관리자로 = as(관리, "ROLE_ADMIN");
        회원으로 = as(회원, "ROLE_USER");
    }

    @AfterEach
    void 치움() {
        reports.deleteAll();
        actions.deleteAll();
        posts.deleteAll();
    }

    private MockMvc as(Member m, String role) {
        return TestAuth.loggedIn(context, new MemberPrincipal(m.getId(), m.getLoginId(), m.getNickname()), role);
    }

    private Report 신고() {
        Post p = posts.save(new Post(자유, "글", "내용", 관리));
        return reports.save(new Report(회원.getId(), p.getId(), null, "ABUSE", null, "글", "내용", 관리.getId(), "관리"));
    }

    @Test
    void 관리자에게만_처리할_신고_수를_싣고_처리하면_준다() throws Exception {
        관리자로.perform(get("/api/alerts/count")).andExpect(status().isOk()).andExpect(jsonPath("$.reports").value(0));
        Report 첫째 = 신고();
        신고();
        관리자로.perform(get("/api/alerts/count")).andExpect(jsonPath("$.reports").value(2));
        // 아니면 0 도 아니고 칸 자체가 없다
        회원으로.perform(get("/api/alerts/count")).andExpect(status().isOk())
                .andExpect(jsonPath("$.unread").exists()).andExpect(jsonPath("$.reports").doesNotExist());
        // 목록 응답에는 누구에게도 싣지 않는다
        관리자로.perform(get("/api/alerts")).andExpect(status().isOk()).andExpect(jsonPath("$.reports").doesNotExist());

        관리자로.perform(put("/api/admin/reports/" + 첫째.getId() + "/status").contentType(MediaType.APPLICATION_JSON)
                .content("{\"status\":\"PASS\"}")).andExpect(status().isOk());
        관리자로.perform(get("/api/alerts/count")).andExpect(jsonPath("$.reports").value(1));
    }

    @Test
    void 처리할_신고_수는_100_에서_멈춘다() throws Exception {
        for (int i = 0; i < 101; i++) {
            신고();
        }
        관리자로.perform(get("/api/alerts/count")).andExpect(jsonPath("$.reports").value(100));
    }
}
