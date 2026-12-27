package demo.board.admin;

import static org.assertj.core.api.Assertions.assertThat;
import static org.mockito.Mockito.doAnswer;
import static org.springframework.test.web.servlet.request.MockMvcRequestBuilders.post;
import static org.springframework.test.web.servlet.result.MockMvcResultMatchers.jsonPath;
import static org.springframework.test.web.servlet.result.MockMvcResultMatchers.status;

import demo.board.TestAuth;
import demo.board.comment.Comment;
import demo.board.comment.CommentRepository;
import demo.board.member.Member;
import demo.board.member.MemberPrincipal;
import demo.board.member.MemberRepository;
import demo.board.post.Board;
import demo.board.post.BoardRepository;
import demo.board.post.Post;
import demo.board.post.PostRepository;
import java.util.concurrent.atomic.AtomicInteger;
import org.junit.jupiter.api.AfterEach;
import org.junit.jupiter.api.BeforeEach;
import org.junit.jupiter.api.Test;
import org.springframework.beans.factory.annotation.Autowired;
import org.springframework.boot.test.context.SpringBootTest;
import org.springframework.test.context.bean.override.mockito.MockitoSpyBean;
import org.springframework.http.MediaType;
import org.springframework.test.web.servlet.MockMvc;
import org.springframework.web.context.WebApplicationContext;

/**
 * 신고 (#1127) — 「이미 신고했는지」 미리 보는 확인을 지나쳐(겹친 요청을 흉내) 유일 키에 걸리는 갈래.
 * 이때 걸린 트랜잭션을 다시 쓰지 않고 트랜잭션 밖에서 새로 물어 409 로 답해야 한다(500 이 아니다).
 * 글 · 댓글 행을 잠그고 넣기 때문에 실제로는 겹쳐도 이 갈래까지 오기 어려워서, 미리 보는 확인이 한 번 「없음」으로 답하게 해 만든다.
 */
@SpringBootTest
class ReportConflictBranchTest {

    @Autowired WebApplicationContext context;
    @Autowired PostRepository posts;
    @Autowired MemberRepository members;
    @Autowired BoardRepository boards;
    @Autowired CommentRepository comments;
    @MockitoSpyBean ReportRepository reports;

    Member 나;
    Member 남;
    MockMvc 내가;
    Board 자유;

    @BeforeEach
    void 준비() {
        reports.deleteAll();
        posts.deleteAll();
        members.deleteAll();
        자유 = boards.findAll().stream().filter(b -> b.getName().equals("자유")).findFirst().orElseThrow();
        나 = members.save(new Member("rcbt0001", "나나", "해시"));
        남 = members.save(new Member("rcbt0002", "남남", "해시"));
        내가 = TestAuth.loggedIn(context, new MemberPrincipal(나.getId(), 나.getLoginId(), 나.getNickname()));
    }

    @AfterEach
    void 치움() {
        org.mockito.Mockito.reset(reports);
        reports.deleteAll();
        posts.deleteAll();
    }

    @Test
    void 글_신고가_미리_보는_확인을_지나쳐_유일_키에_걸리면_409다() throws Exception {
        Post 글 = posts.save(new Post(자유, "글", "내용", 남));
        내가.perform(post("/api/posts/" + 글.getId() + "/report").contentType(MediaType.APPLICATION_JSON).content("{\"reason\":\"AD\"}"))
                .andExpect(status().isCreated());
        // 두 번째: 미리 보는 확인(첫 질의)만 「없음」으로 답해 넣는 단계에서 유일 키에 걸리게 한다.
        // 걸린 뒤 다시 묻는 확인(둘째부터)은 가짜 답이 아니라 실제 질의가 나간다 — 저장된 신고를 DB 에서 읽어 판정한다
        AtomicInteger 질의 = new AtomicInteger();
        doAnswer(inv -> 질의.getAndIncrement() == 0 ? false
                : reports.findAll().stream().anyMatch(r -> 글.getId().equals(r.getPostId()) && 나.getId().equals(r.getReporterId())))
                .when(reports).existsByReporterIdAndPostId(나.getId(), 글.getId());
        내가.perform(post("/api/posts/" + 글.getId() + "/report").contentType(MediaType.APPLICATION_JSON).content("{\"reason\":\"ETC\"}"))
                .andExpect(status().isConflict()).andExpect(jsonPath("$.message").value("이미 신고했습니다"));
        assertThat(질의.get()).as("미리 보는 확인 1 + 걸린 뒤 다시 묻는 확인 1").isEqualTo(2);
        assertThat(reports.count()).isEqualTo(1);
        assertThat(reports.findAll().get(0).getReason()).isEqualTo("AD");
    }

    @Test
    void 댓글_신고가_미리_보는_확인을_지나쳐_유일_키에_걸리면_409다() throws Exception {
        Post 글 = posts.save(new Post(자유, "글", "내용", 남));
        Comment 댓 = comments.saveAndFlush(new Comment(글.getId(), null, 남, "댓글"));
        내가.perform(post("/api/comments/" + 댓.getId() + "/report").contentType(MediaType.APPLICATION_JSON).content("{\"reason\":\"AD\"}"))
                .andExpect(status().isCreated());
        AtomicInteger 질의 = new AtomicInteger();
        doAnswer(inv -> 질의.getAndIncrement() == 0 ? false
                : reports.findAll().stream().anyMatch(r -> 댓.getId().equals(r.getCommentId()) && 나.getId().equals(r.getReporterId())))
                .when(reports).existsByReporterIdAndCommentId(나.getId(), 댓.getId());
        내가.perform(post("/api/comments/" + 댓.getId() + "/report").contentType(MediaType.APPLICATION_JSON).content("{\"reason\":\"ETC\"}"))
                .andExpect(status().isConflict()).andExpect(jsonPath("$.message").value("이미 신고했습니다"));
        assertThat(질의.get()).isEqualTo(2);
        assertThat(reports.count()).isEqualTo(1);
    }
}
