package demo.board;

import static org.springframework.test.web.servlet.request.MockMvcRequestBuilders.delete;
import static org.springframework.test.web.servlet.request.MockMvcRequestBuilders.get;
import static org.springframework.test.web.servlet.request.MockMvcRequestBuilders.post;
import static org.springframework.test.web.servlet.result.MockMvcResultMatchers.jsonPath;
import static org.springframework.test.web.servlet.result.MockMvcResultMatchers.status;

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

    @Test
    void 글을_쓰고_목록에서_본다() throws Exception {
        mvc.perform(post("/api/posts").contentType(MediaType.APPLICATION_JSON)
                        .content("{\"title\":\"첫 글\",\"content\":\"내용\",\"author\":\"개발자\"}"))
                .andExpect(status().isCreated())
                .andExpect(jsonPath("$.id").exists());

        mvc.perform(get("/api/posts"))
                .andExpect(status().isOk())
                .andExpect(jsonPath("$[0].title").value("첫 글"));
    }

    @Autowired
    PostRepository posts;

    @Test
    void 글_개수는_쓰면_늘고_지우면_준다() throws Exception {
        long before = posts.count();
        mvc.perform(get("/api/posts/count")).andExpect(status().isOk()).andExpect(jsonPath("$.count").value(before));

        Post saved = posts.save(new Post("개수 확인", "내용", "개발자"));
        mvc.perform(get("/api/posts/count")).andExpect(jsonPath("$.count").value(before + 1));

        mvc.perform(delete("/api/posts/" + saved.getId())).andExpect(status().isNoContent());
        mvc.perform(get("/api/posts/count")).andExpect(jsonPath("$.count").value(before));
    }

    @Test
    void 없는_글은_404() throws Exception {
        mvc.perform(get("/api/posts/999999")).andExpect(status().isNotFound());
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
}
