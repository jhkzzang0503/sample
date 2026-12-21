package demo.board;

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

    /** authorField 는 「"author":…」 조각. 빈 문자열이면 author 항목 없이 보낸다. */
    private void 작성자_저장_확인(String authorField, String expected) throws Exception {
        String json = "{\"title\":\"첫 글\",\"content\":\"내용\""
                + (authorField.isEmpty() ? "" : "," + authorField) + "}";
        mvc.perform(post("/api/posts").contentType(MediaType.APPLICATION_JSON).content(json))
                .andExpect(status().isCreated())
                .andExpect(jsonPath("$.author").value(expected));
    }

    @Test
    void 작성자가_빈칸이면_익명() throws Exception {
        작성자_저장_확인("\"author\":\"\"", "익명");
    }

    @Test
    void 작성자가_공백만이면_익명() throws Exception {
        작성자_저장_확인("\"author\":\"   \"", "익명");
    }

    @Test
    void 작성자_항목이_없거나_null이면_익명() throws Exception {
        작성자_저장_확인("", "익명");
        작성자_저장_확인("\"author\":null", "익명");
    }

    @Test
    void 작성자를_쓰면_그대로_저장() throws Exception {
        작성자_저장_확인("\"author\":\"홍길동\"", "홍길동");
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

    @Test
    void 깨진_JSON은_400과_안내() throws Exception {
        mvc.perform(post("/api/posts").contentType(MediaType.APPLICATION_JSON).content("{\"title\":\"첫 글\","))
                .andExpect(status().isBadRequest())
                .andExpect(jsonPath("$.message").value("요청 형식이 올바르지 않습니다"));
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

    private static String body(String content, String author) {
        return "{\"title\":\"제목\",\"content\":\"" + content + "\",\"author\":\"" + author + "\"}";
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
    void 작성자_20자는_저장되고_21자는_400과_안내() throws Exception {
        mvc.perform(post("/api/posts").contentType(MediaType.APPLICATION_JSON).content(body("내용", "가".repeat(20))))
                .andExpect(status().isCreated());
        mvc.perform(post("/api/posts").contentType(MediaType.APPLICATION_JSON).content(body("내용", "가".repeat(21))))
                .andExpect(status().isBadRequest())
                .andExpect(jsonPath("$.message").value("작성자는 20자 이하로 입력하세요"));
    }

    @Test
    void 작성자는_앞뒤_공백을_지운_뒤_세고_이모지도_한_글자() throws Exception {
        mvc.perform(post("/api/posts").contentType(MediaType.APPLICATION_JSON).content(body("내용", "  " + "a".repeat(20) + "  ")))
                .andExpect(status().isCreated())
                .andExpect(jsonPath("$.author").value("a".repeat(20)));
        mvc.perform(post("/api/posts").contentType(MediaType.APPLICATION_JSON).content(body("내용", "😀".repeat(20))))
                .andExpect(status().isCreated());
        mvc.perform(post("/api/posts").contentType(MediaType.APPLICATION_JSON).content(body("내용", "😀".repeat(21))))
                .andExpect(status().isBadRequest());
    }
}
