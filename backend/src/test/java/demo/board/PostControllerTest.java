package demo.board;

import static org.springframework.test.web.servlet.request.MockMvcRequestBuilders.delete;
import static org.springframework.test.web.servlet.request.MockMvcRequestBuilders.get;
import static org.springframework.test.web.servlet.request.MockMvcRequestBuilders.post;
import static org.springframework.test.web.servlet.result.MockMvcResultMatchers.jsonPath;
import static org.springframework.test.web.servlet.result.MockMvcResultMatchers.status;

import org.junit.jupiter.api.BeforeEach;
import org.junit.jupiter.api.Test;
import org.springframework.beans.factory.annotation.Autowired;
import org.springframework.boot.test.autoconfigure.web.servlet.AutoConfigureMockMvc;
import org.springframework.boot.test.context.SpringBootTest;
import org.springframework.http.MediaType;
import org.springframework.test.web.servlet.MockMvc;

@SpringBootTest
@AutoConfigureMockMvc
class PostControllerTest {

    @Autowired
    MockMvc mvc;

    @Autowired
    PostRepository posts;

    @BeforeEach
    void 비우기() {
        posts.deleteAll();
    }

    /** 글 n개를 「글 1」 ~ 「글 n」 순서로 쓴다. */
    private void 글_쓰기(int n) throws Exception {
        for (int i = 1; i <= n; i++) {
            mvc.perform(post("/api/posts").contentType(MediaType.APPLICATION_JSON)
                            .content("{\"title\":\"글 " + i + "\",\"content\":\"내용\",\"author\":\"개발자\"}"))
                    .andExpect(status().isCreated());
        }
    }

    @Test
    void 글을_쓰고_목록에서_본다() throws Exception {
        mvc.perform(post("/api/posts").contentType(MediaType.APPLICATION_JSON)
                        .content("{\"title\":\"첫 글\",\"content\":\"내용\",\"author\":\"개발자\"}"))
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
    void 제목_작성자_앞뒤_공백은_지운다() throws Exception {
        mvc.perform(post("/api/posts").contentType(MediaType.APPLICATION_JSON)
                        .content("{\"title\":\"  첫  글  \",\"content\":\"내용\",\"author\":\" 개발자 \"}"))
                .andExpect(status().isCreated())
                .andExpect(jsonPath("$.title").value("첫  글"))
                .andExpect(jsonPath("$.author").value("개발자"));
    }

    @Test
    void 공백만_있는_제목은_400() throws Exception {
        mvc.perform(post("/api/posts").contentType(MediaType.APPLICATION_JSON)
                        .content("{\"title\":\"   \",\"content\":\"내용\",\"author\":\"개발자\"}"))
                .andExpect(status().isBadRequest());
    }

    @Test
    void 빈_제목은_400() throws Exception {
        mvc.perform(post("/api/posts").contentType(MediaType.APPLICATION_JSON)
                        .content("{\"title\":\"\",\"content\":\"내용\",\"author\":\"개발자\"}"))
                .andExpect(status().isBadRequest());
    }

    private static String body(String title) {
        return "{\"title\":\"" + title + "\",\"content\":\"내용\",\"author\":\"개발자\"}";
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
                .andExpect(jsonPath("$.title").value("a".repeat(100)));        mvc.perform(post("/api/posts").contentType(MediaType.APPLICATION_JSON).content(body("  " + "a".repeat(101) + "  ")))
                .andExpect(status().isBadRequest());
    }

    @Test
    void 이모지도_한_글자로_센다() throws Exception {
        mvc.perform(post("/api/posts").contentType(MediaType.APPLICATION_JSON).content(body("😀".repeat(100))))
                .andExpect(status().isCreated());
        mvc.perform(post("/api/posts").contentType(MediaType.APPLICATION_JSON).content(body("😀".repeat(101))))
                .andExpect(status().isBadRequest());
    }

    private static String bodyContent(String content) {
        return "{\"title\":\"제목\",\"content\":\"" + content + "\",\"author\":\"개발자\"}";
    }

    @Test
    void 내용_4000자는_저장된다() throws Exception {
        mvc.perform(post("/api/posts").contentType(MediaType.APPLICATION_JSON).content(bodyContent("가".repeat(4000))))
                .andExpect(status().isCreated());
    }

    @Test
    void 내용_4001자는_400과_안내() throws Exception {
        mvc.perform(post("/api/posts").contentType(MediaType.APPLICATION_JSON).content(bodyContent("가".repeat(4001))))
                .andExpect(status().isBadRequest())
                .andExpect(jsonPath("$.message").value("내용은 4000자 이하로 입력하세요"));
    }

    @Test
    void 내용_이모지는_2로_세어_2000개는_저장되고_2001개는_400() throws Exception {
        mvc.perform(post("/api/posts").contentType(MediaType.APPLICATION_JSON).content(bodyContent("😀".repeat(2000))))
                .andExpect(status().isCreated());
        mvc.perform(post("/api/posts").contentType(MediaType.APPLICATION_JSON).content(bodyContent("😀".repeat(2001))))
                .andExpect(status().isBadRequest());
    }

    @Test
    void 없는_글_조회는_404와_안내_문구() throws Exception {
        mvc.perform(get("/api/posts/999999"))
                .andExpect(status().isNotFound())
                .andExpect(jsonPath("$.message").value("글이 없습니다"));
    }

    @Test
    void 없는_글_삭제는_404와_안내_문구() throws Exception {
        mvc.perform(delete("/api/posts/999999"))
                .andExpect(status().isNotFound())
                .andExpect(jsonPath("$.message").value("글이 없습니다"));
    }

    @Test
    void page가_음수면_400과_안내_문구() throws Exception {
        mvc.perform(get("/api/posts").param("page", "-1"))
                .andExpect(status().isBadRequest())
                .andExpect(jsonPath("$.message").value("page 는 0 이상이어야 합니다"));
    }
}
