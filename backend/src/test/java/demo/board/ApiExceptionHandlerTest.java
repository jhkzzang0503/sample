package demo.board;

import static org.springframework.test.web.servlet.request.MockMvcRequestBuilders.delete;
import static org.springframework.test.web.servlet.request.MockMvcRequestBuilders.get;
import static org.springframework.test.web.servlet.result.MockMvcResultMatchers.jsonPath;
import static org.springframework.test.web.servlet.result.MockMvcResultMatchers.status;

import demo.board.member.MemberPrincipal;
import org.junit.jupiter.api.BeforeEach;
import org.junit.jupiter.api.Test;
import org.springframework.beans.factory.annotation.Autowired;
import org.springframework.boot.test.context.SpringBootTest;
import org.springframework.test.web.servlet.MockMvc;
import org.springframework.web.context.WebApplicationContext;

/** 숫자 자리에 다른 값이 오면 400 과 안내 문구 (#572). */
@SpringBootTest
class ApiExceptionHandlerTest {

    private static final String MESSAGE = "요청 값이 올바르지 않습니다";

    @Autowired
    WebApplicationContext context;

    /** 로그인한 회원으로 요청한다 (#1071). */
    MockMvc mvc;

    @BeforeEach
    void 로그인() {
        mvc = TestAuth.loggedIn(context, new MemberPrincipal(1L, "user0001", "시험"));
    }

    private void 안내와_400(String url) throws Exception {
        mvc.perform(get(url))
                .andExpect(status().isBadRequest())
                .andExpect(jsonPath("$.message").value(MESSAGE));
    }

    @Test
    void 글_번호_자리에_글자() throws Exception {
        안내와_400("/api/posts/abc");
    }

    @Test
    void page_자리에_글자() throws Exception {
        안내와_400("/api/posts?page=x");
    }

    @Test
    void size_자리에_글자() throws Exception {
        안내와_400("/api/posts?size=x");
    }

    @Test
    void 범위를_넘는_글_번호() throws Exception {
        안내와_400("/api/posts/99999999999999999999");
    }

    @Test
    void 없는_글_조회는_404와_문구() throws Exception {
        mvc.perform(get("/api/posts/999999"))
                .andExpect(status().isNotFound())
                .andExpect(jsonPath("$.message").value("글이 없습니다"));
    }

    @Test
    void 없는_글_삭제는_404와_문구() throws Exception {
        mvc.perform(delete("/api/posts/999999"))
                .andExpect(status().isNotFound())
                .andExpect(jsonPath("$.message").value("글이 없습니다"));
    }

    @Test
    void 음수_page_는_400과_코드에_적힌_문구() throws Exception {
        mvc.perform(get("/api/posts?page=-1"))
                .andExpect(status().isBadRequest())
                .andExpect(jsonPath("$.message").value("page 는 0 이상이어야 합니다"));
    }

    @Test
    void size_범위_밖은_400과_코드에_적힌_문구() throws Exception {
        mvc.perform(get("/api/posts?size=0"))
                .andExpect(status().isBadRequest())
                .andExpect(jsonPath("$.message").value("size 는 1~50 이어야 합니다"));
    }
}
