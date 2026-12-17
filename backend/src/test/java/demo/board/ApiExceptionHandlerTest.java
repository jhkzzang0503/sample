package demo.board;

import static org.springframework.test.web.servlet.request.MockMvcRequestBuilders.get;
import static org.springframework.test.web.servlet.result.MockMvcResultMatchers.jsonPath;
import static org.springframework.test.web.servlet.result.MockMvcResultMatchers.status;

import org.junit.jupiter.api.Test;
import org.springframework.beans.factory.annotation.Autowired;
import org.springframework.boot.test.autoconfigure.web.servlet.AutoConfigureMockMvc;
import org.springframework.boot.test.context.SpringBootTest;
import org.springframework.test.web.servlet.MockMvc;

/** 숫자 자리에 다른 값이 오면 400 과 안내 문구 (#572). */
@SpringBootTest
@AutoConfigureMockMvc
class ApiExceptionHandlerTest {

    private static final String MESSAGE = "요청 값이 올바르지 않습니다";

    @Autowired
    MockMvc mvc;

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
    void 없는_글_번호는_404() throws Exception {
        mvc.perform(get("/api/posts/999999")).andExpect(status().isNotFound());
    }

    @Test
    void 음수_page_는_지금처럼_400이고_이_문구가_아니다() throws Exception {
        mvc.perform(get("/api/posts?page=-1"))
                .andExpect(status().isBadRequest())
                .andExpect(jsonPath("$.message").doesNotExist());
    }
}
