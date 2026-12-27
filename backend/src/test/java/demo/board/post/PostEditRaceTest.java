package demo.board.post;

import static org.assertj.core.api.Assertions.assertThat;
import static org.mockito.ArgumentMatchers.any;
import static org.mockito.Mockito.doReturn;
import static org.springframework.test.web.servlet.request.MockMvcRequestBuilders.put;
import static org.springframework.test.web.servlet.result.MockMvcResultMatchers.status;

import demo.board.TestAuth;
import demo.board.member.Member;
import demo.board.member.MemberPrincipal;
import demo.board.member.MemberRepository;
import org.junit.jupiter.api.BeforeEach;
import org.junit.jupiter.api.Test;
import org.springframework.beans.factory.annotation.Autowired;
import org.springframework.boot.test.context.SpringBootTest;
import org.springframework.test.context.bean.override.mockito.MockitoSpyBean;
import org.springframework.http.MediaType;
import org.springframework.test.web.servlet.MockMvc;
import org.springframework.web.context.WebApplicationContext;

/**
 * 글을 고치는 사이 다른 탭에서 지운 경우 (#1115).
 * 요청을 보내기 전에 지우면 읽는 단계의 404 로 끝나 고치기의 404 분기를 지나지 않아서, 저장소를 감싸(spy) edit 의 결과를 정해 쓴다.
 */
@SpringBootTest
class PostEditRaceTest {

    @Autowired
    WebApplicationContext context;

    @MockitoSpyBean
    PostRepository posts;

    @Autowired
    MemberRepository members;

    @Autowired
    BoardRepository boards;

    MockMvc mvc;
    Long 자유;

    @BeforeEach
    void 비우기() {
        posts.deleteAll();
        members.deleteAll();
        자유 = boards.findAll().stream().filter(b -> b.getName().equals("자유")).findFirst().orElseThrow().getId();
        Member m = members.save(new Member("writer1", "글쓴이", "해시"));
        mvc = TestAuth.loggedIn(context, new MemberPrincipal(m.getId(), m.getLoginId(), m.getNickname()));
    }

    @Test
    void 지워진_글에_edit_는_0행이고_되살리지_않는다() {
        Member 나 = members.findByLoginId("writer1").orElseThrow();
        Board 자유판 = boards.findById(자유).orElseThrow();
        Post p = posts.save(new Post(자유판, "글", "내용", 나));
        posts.deleteById(p.getId());

        assertThat(posts.edit(p.getId(), 자유판, "제목", "내용")).isZero();
        assertThat(posts.count()).isZero();
    }

    /**
     * 컨트롤러의 「edit 가 0행이면 404」 분기를 지난다. 글이 지워졌으면 고친 뒤 다시 읽는 곳도 404 라서
     * 지워진 글로는 분기가 있든 없든 결과가 같다 — 그래서 edit 가 0행을 돌려주는데 글은 남아 있는 상태로 만들어,
     * 분기가 없으면 200(고쳐진 것처럼 응답)이 되게 한다.
     */
    @Test
    void edit_가_0행이면_글이_남아_있어도_404() throws Exception {
        Member 나 = members.findByLoginId("writer1").orElseThrow();
        Post p = posts.save(new Post(boards.findById(자유).orElseThrow(), "글", "내용", 나));
        doReturn(0).when(posts).edit(any(), any(), any(), any());

        mvc.perform(put("/api/posts/" + p.getId()).contentType(MediaType.APPLICATION_JSON)
                        .content("{\"boardId\":" + 자유 + ",\"title\":\"제목\",\"content\":\"내용\"}"))
                .andExpect(status().isNotFound());

        Post 그대로 = posts.findById(p.getId()).orElseThrow();
        assertThat(그대로.getTitle()).isEqualTo("글"); // 고쳐졌다고 응답하지 않았고 글도 그대로
    }
}
