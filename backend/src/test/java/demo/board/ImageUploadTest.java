package demo.board;

import static org.assertj.core.api.Assertions.assertThat;
import static org.mockito.ArgumentMatchers.anyLong;
import static org.mockito.Mockito.doThrow;
import static org.springframework.test.web.servlet.request.MockMvcRequestBuilders.delete;
import static org.springframework.test.web.servlet.request.MockMvcRequestBuilders.get;
import static org.springframework.test.web.servlet.request.MockMvcRequestBuilders.multipart;
import static org.springframework.test.web.servlet.request.MockMvcRequestBuilders.post;
import static org.springframework.test.web.servlet.request.MockMvcRequestBuilders.put;
import static org.springframework.test.web.servlet.result.MockMvcResultMatchers.content;
import static org.springframework.test.web.servlet.result.MockMvcResultMatchers.jsonPath;
import static org.springframework.test.web.servlet.result.MockMvcResultMatchers.status;

import com.fasterxml.jackson.databind.JsonNode;
import com.fasterxml.jackson.databind.ObjectMapper;
import jakarta.servlet.http.Cookie;
import java.nio.file.Files;
import java.nio.file.Path;
import java.time.Duration;
import java.util.List;
import org.junit.jupiter.api.BeforeEach;
import org.junit.jupiter.api.Test;
import org.springframework.beans.factory.annotation.Autowired;
import org.springframework.beans.factory.annotation.Value;
import org.springframework.boot.test.autoconfigure.web.servlet.AutoConfigureMockMvc;
import org.springframework.boot.test.context.SpringBootTest;
import org.springframework.boot.test.mock.mockito.SpyBean;
import org.springframework.http.MediaType;
import org.springframework.mock.web.MockHttpSession;
import org.springframework.mock.web.MockMultipartFile;
import org.springframework.test.web.servlet.MockMvc;
import org.springframework.test.web.servlet.MvcResult;
import org.springframework.test.web.servlet.ResultActions;
import org.springframework.test.web.servlet.request.RequestPostProcessor;

/** 글 이미지 · 프로필 사진 시험 (#1118). 실제 세션 · CSRF 쿠키로 요청하고, 파일이 실제로 저장 · 삭제되는지 폴더를 본다. */
@SpringBootTest
@AutoConfigureMockMvc
class ImageUploadTest {

    static final String PW = "passw0rd1";
    static final byte[] JPG = bytes(0xFF, 0xD8, 0xFF, 0xE0, 1, 2, 3, 4);
    static final byte[] PNG = bytes(0x89, 0x50, 0x4E, 0x47, 0x0D, 0x0A, 0x1A, 0x0A, 1, 2, 3);
    static final byte[] WEBP = "RIFF\u0001\u0002\u0003\u0004WEBPVP8 ".getBytes(java.nio.charset.StandardCharsets.ISO_8859_1);

    @Autowired MockMvc mvc;
    @Autowired PostRepository posts;
    @Autowired MemberRepository members;
    @Autowired ImageRepository images;
    @Autowired ImageSweeper sweeper;
    @Autowired ObjectMapper json;
    @SpyBean PostRepository spyPosts;
    @Autowired jakarta.persistence.EntityManagerFactory emf;
    @Value("${board.upload-dir}") String uploadDir;

    private static byte[] bytes(int... v) {
        byte[] b = new byte[v.length];
        for (int i = 0; i < v.length; i++) {
            b[i] = (byte) v[i];
        }
        return b;
    }

    @BeforeEach
    void 비우기() {
        posts.deleteAll();
        images.deleteAll();
        members.deleteAll();
        // 앞 시험이 남긴 파일을 치운다(시험 전용 폴더)
        try (var files = Files.list(Path.of(uploadDir).toAbsolutePath())) {
            for (Path f : files.toList()) {
                Files.deleteIfExists(f);
            }
        } catch (java.io.IOException e) {
            // 폴더가 아직 없으면 치울 것도 없다
        }
    }

    private RequestPostProcessor token() {
        return req -> {
            try {
                Cookie c = mvc.perform(get("/api/auth/me")).andReturn().getResponse().getCookie("XSRF-TOKEN");
                req.setCookies(c);
                req.addHeader("X-XSRF-TOKEN", c.getValue());
                return req;
            } catch (Exception e) {
                throw new IllegalStateException(e);
            }
        };
    }

    private MockHttpSession 가입_로그인(String loginId, String nickname) throws Exception {
        mvc.perform(post("/api/auth/signup").with(token()).contentType(MediaType.APPLICATION_JSON)
                .content("{\"loginId\":\"" + loginId + "\",\"nickname\":\"" + nickname + "\",\"password\":\"" + PW + "\"}"))
                .andExpect(status().isCreated());
        MvcResult r = mvc.perform(post("/api/auth/login").with(token()).contentType(MediaType.APPLICATION_JSON)
                .content("{\"loginId\":\"" + loginId + "\",\"password\":\"" + PW + "\"}")).andExpect(status().isOk()).andReturn();
        return (MockHttpSession) r.getRequest().getSession(false);
    }

    private ResultActions 올리기(MockHttpSession s, String kind, String fileName, String type, byte[] data) throws Exception {
        return mvc.perform(multipart("/api/uploads").file(new MockMultipartFile("file", fileName, type, data))
                .param("kind", kind).with(token()).session(s));
    }

    private JsonNode 올려서(MockHttpSession s, String kind, byte[] data, String name, String type) throws Exception {
        String body = 올리기(s, kind, name, type, data).andExpect(status().isCreated()).andReturn().getResponse().getContentAsString();
        return json.readTree(body);
    }

    private long 사진(MockHttpSession s) throws Exception {
        return 올려서(s, "post", JPG, "a.jpg", "image/jpeg").get("id").asLong();
    }

    private ResultActions 글쓰기(MockHttpSession s, String imageIds) throws Exception {
        return mvc.perform(post("/api/posts").with(token()).session(s).contentType(MediaType.APPLICATION_JSON)
                .content("{\"boardId\":1,\"title\":\"글\",\"content\":\"내용\",\"imageIds\":" + imageIds + "}"));
    }

    private ResultActions 고치기(MockHttpSession s, long postId, String title, String imageIds) throws Exception {
        return mvc.perform(put("/api/posts/" + postId).with(token()).session(s).contentType(MediaType.APPLICATION_JSON)
                .content("{\"boardId\":1,\"title\":\"" + title + "\",\"content\":\"내용\"" + (imageIds == null ? "" : ",\"imageIds\":" + imageIds) + "}"));
    }

    private Path 파일(String url) {
        return Path.of(uploadDir).toAbsolutePath().normalize().resolve(url.substring(url.lastIndexOf('/') + 1));
    }

    private long 글번호(ResultActions r) throws Exception {
        return json.readTree(r.andReturn().getResponse().getContentAsString()).get("id").asLong();
    }

    // ── 정상 ──

    @Test
    void 올린_사진이_글에_붙어_상세와_목록에_보이고_사진_파일을_내려_받는다() throws Exception {
        MockHttpSession s = 가입_로그인("writer01", "글쓴이");
        JsonNode a = 올려서(s, "post", JPG, "a.jpg", "image/jpeg");
        JsonNode b = 올려서(s, "post", PNG, "b.PNG", "image/png");
        JsonNode c = 올려서(s, "post", WEBP, "c.webp", "image/webp");
        long postId = 글번호(글쓰기(s, "[" + c.get("id") + "," + a.get("id") + "," + b.get("id") + "]").andExpect(status().isCreated())
                .andExpect(jsonPath("$.images.length()").value(3))
                .andExpect(jsonPath("$.images[0].id").value(c.get("id").asLong()))); // 보낸 순서 그대로

        mvc.perform(get("/api/posts/" + postId).session(s)).andExpect(jsonPath("$.images[1].url").value(a.get("url").asText()));
        mvc.perform(get("/api/posts").session(s)).andExpect(jsonPath("$.content[0].imageCount").value(3))
                .andExpect(jsonPath("$.content[0].images").doesNotExist()); // 목록에는 장수만
        mvc.perform(get(a.get("url").asText()).session(s)).andExpect(status().isOk())
                .andExpect(content().contentType("image/jpeg")).andExpect(content().bytes(JPG));
        assertThat(Files.exists(파일(c.get("url").asText()))).isTrue();
    }

    @Test
    void 사진을_안_붙인_글은_그대로_된다() throws Exception {
        MockHttpSession s = 가입_로그인("writer01", "글쓴이");
        mvc.perform(post("/api/posts").with(token()).session(s).contentType(MediaType.APPLICATION_JSON)
                .content("{\"boardId\":1,\"title\":\"글\",\"content\":\"내용\"}")).andExpect(status().isCreated())
                .andExpect(jsonPath("$.images.length()").value(0));
        글쓰기(s, "[]").andExpect(status().isCreated());
        mvc.perform(get("/api/posts").session(s)).andExpect(jsonPath("$.content[0].imageCount").value(0));
    }

    @Test
    void 프로필_사진은_저장을_눌러야_반영되고_글쓴이_사진에도_나온다() throws Exception {
        MockHttpSession s = 가입_로그인("writer01", "글쓴이");
        글쓰기(s, "[]").andExpect(status().isCreated());
        JsonNode p = 올려서(s, "profile", PNG, "me.png", "image/png");
        // 올리기만 해서는 계정에 반영되지 않는다 (저장 전 미리보기)
        mvc.perform(get("/api/auth/me").session(s)).andExpect(jsonPath("$.photo").doesNotExist());

        mvc.perform(put("/api/auth/me").with(token()).session(s).contentType(MediaType.APPLICATION_JSON)
                .content("{\"nickname\":\"글쓴이\",\"bio\":\"\",\"photoId\":" + p.get("id") + "}")).andExpect(status().isOk())
                .andExpect(jsonPath("$.photo").value(p.get("url").asText()));
        mvc.perform(get("/api/auth/me").session(s)).andExpect(jsonPath("$.photo").value(p.get("url").asText()));
        mvc.perform(get("/api/posts").session(s)).andExpect(jsonPath("$.content[0].authorPhoto").value(p.get("url").asText()));
        mvc.perform(get("/api/posts/" + 글번호(글쓰기(s, "[]"))).session(s)).andExpect(jsonPath("$.authorPhoto").value(p.get("url").asText()));
        // 다른 회원도 프로필 사진은 본다
        MockHttpSession other = 가입_로그인("other01", "다른이");
        mvc.perform(get(p.get("url").asText()).session(other)).andExpect(status().isOk()).andExpect(content().bytes(PNG));
    }

    @Test
    void 프로필_사진을_바꾸면_옛_사진이_지워지고_기본으로_되돌리면_파일도_지워진다() throws Exception {
        MockHttpSession s = 가입_로그인("writer01", "글쓴이");
        JsonNode first = 올려서(s, "profile", PNG, "me.png", "image/png");
        mvc.perform(put("/api/auth/me").with(token()).session(s).contentType(MediaType.APPLICATION_JSON)
                .content("{\"nickname\":\"글쓴이\",\"bio\":\"\",\"photoId\":" + first.get("id") + "}")).andExpect(status().isOk());
        JsonNode second = 올려서(s, "profile", JPG, "me2.jpg", "image/jpeg");
        mvc.perform(put("/api/auth/me").with(token()).session(s).contentType(MediaType.APPLICATION_JSON)
                .content("{\"nickname\":\"글쓴이\",\"bio\":\"\",\"photoId\":" + second.get("id") + "}")).andExpect(status().isOk());
        assertThat(Files.exists(파일(first.get("url").asText()))).isFalse();
        assertThat(images.findById(first.get("id").asLong())).isEmpty();
        assertThat(Files.exists(파일(second.get("url").asText()))).isTrue();

        // 사진 없이 고치면 그대로
        mvc.perform(put("/api/auth/me").with(token()).session(s).contentType(MediaType.APPLICATION_JSON)
                .content("{\"nickname\":\"글쓴이\",\"bio\":\"소개\"}")).andExpect(status().isOk())
                .andExpect(jsonPath("$.photo").value(second.get("url").asText()));
        mvc.perform(put("/api/auth/me").with(token()).session(s).contentType(MediaType.APPLICATION_JSON)
                .content("{\"nickname\":\"글쓴이\",\"bio\":\"\",\"removePhoto\":true}")).andExpect(status().isOk())
                .andExpect(jsonPath("$.photo").doesNotExist());
        assertThat(Files.exists(파일(second.get("url").asText()))).isFalse();
    }

    @Test
    void 목록은_사진이_붙은_글이_많아도_쿼리가_늘지_않는다() throws Exception {
        MockHttpSession s = 가입_로그인("writer01", "글쓴이");
        for (int i = 0; i < 6; i++) {
            글쓰기(s, "[" + 사진(s) + "," + 사진(s) + "]").andExpect(status().isCreated());
        }
        org.hibernate.stat.Statistics stats = emf.unwrap(org.hibernate.SessionFactory.class).getStatistics();
        stats.setStatisticsEnabled(true);
        stats.clear();
        mvc.perform(get("/api/posts").param("size", "10").session(s)).andExpect(status().isOk())
                .andExpect(jsonPath("$.content.length()").value(6)).andExpect(jsonPath("$.content[5].imageCount").value(2));
        assertThat(stats.getPrepareStatementCount()).isLessThanOrEqualTo(2); // 글 한 번 + 전체 개수 한 번
        stats.setStatisticsEnabled(false);
    }

    // ── 예외 ──

    @Test
    void 형식이_다르면_거부한다() throws Exception {
        MockHttpSession s = 가입_로그인("writer01", "글쓴이");
        올리기(s, "post", "a.gif", "image/gif", "GIF89a....".getBytes()).andExpect(status().isBadRequest())
                .andExpect(jsonPath("$.message").value(ImageRules.BAD_TYPE));
        올리기(s, "post", "a.txt", "text/plain", "hello".getBytes()).andExpect(status().isBadRequest());
        올리기(s, "post", "noext", "image/png", PNG).andExpect(status().isBadRequest());
        올리기(s, "post", "a.png", "image/png", new byte[0]).andExpect(status().isBadRequest());
        mvc.perform(multipart("/api/uploads").with(token()).session(s)).andExpect(status().isBadRequest()); // 파일 없음
        올리기(s, "avatar", "a.png", "image/png", PNG).andExpect(status().isBadRequest());
        assertThat(images.count()).isZero();
    }

    @Test
    void 확장자_종류_시그니처가_하나라도_어긋나면_거부한다() throws Exception {
        MockHttpSession s = 가입_로그인("writer01", "글쓴이");
        올리기(s, "post", "fake.png", "image/png", "<html>x</html>".getBytes()).andExpect(status().isBadRequest()); // 이름만 png
        올리기(s, "post", "a.png", "image/jpeg", PNG).andExpect(status().isBadRequest()); // 종류가 다름
        올리기(s, "post", "a.jpg", "image/jpeg", PNG).andExpect(status().isBadRequest()); // 확장자가 다름
        올리기(s, "post", "a.png", "image/png", JPG).andExpect(status().isBadRequest()); // 파일 앞부분이 다름
        올리기(s, "post", "a.webp", "image/webp", "RIFF1234WAVEdata".getBytes()).andExpect(status().isBadRequest()); // RIFF 지만 WebP 아님
        assertThat(images.count()).isZero();
    }

    @Test
    void 한_장_5MB를_넘으면_거부하고_5MB는_받는다() throws Exception {
        MockHttpSession s = 가입_로그인("writer01", "글쓴이");
        byte[] over = new byte[(int) ImageRules.MAX_BYTES + 1];
        System.arraycopy(PNG, 0, over, 0, PNG.length);
        올리기(s, "post", "big.png", "image/png", over).andExpect(status().isPayloadTooLarge())
                .andExpect(jsonPath("$.message").value(ImageRules.TOO_BIG));
        byte[] exact = new byte[(int) ImageRules.MAX_BYTES];
        System.arraycopy(PNG, 0, exact, 0, PNG.length);
        올리기(s, "post", "ok.png", "image/png", exact).andExpect(status().isCreated());
    }

    @Test
    void 글에는_3장까지만_붙인다() throws Exception {
        MockHttpSession s = 가입_로그인("writer01", "글쓴이");
        long a = 사진(s), b = 사진(s), c = 사진(s), d = 사진(s);
        글쓰기(s, "[" + a + "," + b + "," + c + "," + d + "]").andExpect(status().isBadRequest())
                .andExpect(jsonPath("$.message").value("사진은 3장까지 넣을 수 있어요"));
        글쓰기(s, "[" + a + "," + a + "]").andExpect(status().isBadRequest()); // 같은 사진 두 번
        assertThat(posts.count()).isZero(); // 거절되면 글도 만들어지지 않는다
    }

    @Test
    void 남의_사진_글에_붙은_사진_프로필_사진은_글에_붙이지_못하고_글도_저장되지_않는다() throws Exception {
        MockHttpSession mine = 가입_로그인("writer01", "글쓴이");
        MockHttpSession other = 가입_로그인("other01", "다른이");
        long theirs = 사진(other);
        글쓰기(mine, "[" + theirs + "]").andExpect(status().isBadRequest()).andExpect(jsonPath("$.message").value(PostImages.BAD_IMAGES));

        long linked = 사진(mine);
        long postId = 글번호(글쓰기(mine, "[" + linked + "]").andExpect(status().isCreated()));
        글쓰기(mine, "[" + linked + "]").andExpect(status().isBadRequest()); // 이미 다른 글에 붙은 사진
        글쓰기(mine, "[99999]").andExpect(status().isBadRequest()); // 없는 사진
        long profile = 올려서(mine, "profile", PNG, "p.png", "image/png").get("id").asLong();
        글쓰기(mine, "[" + profile + "]").andExpect(status().isBadRequest()); // 프로필 사진은 글에 못 붙인다
        assertThat(posts.count()).isEqualTo(1);
        // 프로필 사진으로는 글 사진을, 글 사진으로는 프로필을 못 바꾼다
        mvc.perform(put("/api/auth/me").with(token()).session(mine).contentType(MediaType.APPLICATION_JSON)
                .content("{\"nickname\":\"글쓴이\",\"bio\":\"\",\"photoId\":" + linked + "}")).andExpect(status().isBadRequest());
        mvc.perform(put("/api/auth/me").with(token()).session(other).contentType(MediaType.APPLICATION_JSON)
                .content("{\"nickname\":\"다른이\",\"bio\":\"\",\"photoId\":" + profile + "}")).andExpect(status().isBadRequest());
        // 다른 회원이 내 글에 사진을 붙이는 것도 안 된다
        고치기(other, postId, "남이 고침", "[" + theirs + "]").andExpect(status().isForbidden());
    }

    @Test
    void 남의_임시_사진은_볼_수도_지울_수도_없다() throws Exception {
        MockHttpSession mine = 가입_로그인("writer01", "글쓴이");
        MockHttpSession other = 가입_로그인("other01", "다른이");
        JsonNode a = 올려서(mine, "post", JPG, "a.jpg", "image/jpeg");
        mvc.perform(get(a.get("url").asText()).session(other)).andExpect(status().isNotFound());
        mvc.perform(get(a.get("url").asText()).session(mine)).andExpect(status().isOk());
        mvc.perform(delete("/api/uploads/" + a.get("id")).with(token()).session(other)).andExpect(status().isNoContent());
        assertThat(images.findById(a.get("id").asLong())).isPresent(); // 남의 것은 그대로
        mvc.perform(delete("/api/uploads/" + a.get("id")).with(token()).session(mine)).andExpect(status().isNoContent());
        assertThat(images.findById(a.get("id").asLong())).isEmpty();
        assertThat(Files.exists(파일(a.get("url").asText()))).isFalse();
    }

    @Test
    void 글에_붙은_사진은_버리기로_지울_수_없다() throws Exception {
        MockHttpSession s = 가입_로그인("writer01", "글쓴이");
        long a = 사진(s);
        글쓰기(s, "[" + a + "]").andExpect(status().isCreated());
        mvc.perform(delete("/api/uploads/" + a).with(token()).session(s)).andExpect(status().isConflict());
        assertThat(images.findById(a)).isPresent();
    }

    @Test
    void 비로그인은_올리기도_보기도_못한다() throws Exception {
        mvc.perform(multipart("/api/uploads").file(new MockMultipartFile("file", "a.png", "image/png", PNG)).with(token()))
                .andExpect(status().isUnauthorized());
        mvc.perform(get("/api/images/" + "a".repeat(32) + ".png")).andExpect(status().isUnauthorized());
    }

    @Test
    void CSRF_토큰_없이는_올릴_수_없다() throws Exception {
        MockHttpSession s = 가입_로그인("writer01", "글쓴이");
        mvc.perform(multipart("/api/uploads").file(new MockMultipartFile("file", "a.png", "image/png", PNG)).session(s))
                .andExpect(status().isForbidden());
    }

    @Test
    void 쓰지_않은_사진을_쌓을_수_있는_수에_한도가_있다() throws Exception {
        MockHttpSession s = 가입_로그인("writer01", "글쓴이");
        MockHttpSession other = 가입_로그인("other01", "다른이");
        for (int i = 0; i < UploadController.MAX_TEMP; i++) {
            사진(s);
        }
        올리기(s, "post", "a.jpg", "image/jpeg", JPG).andExpect(status().isTooManyRequests());
        사진(other); // 다른 사람은 따로 센다
        // 글에 붙이면 자리가 난다
        List<Long> ids = images.findAll().stream().filter(i -> i.getOwnerId().equals(members.findByLoginId("writer01").orElseThrow().getId()))
                .map(Image::getId).limit(2).toList();
        글쓰기(s, "[" + ids.get(0) + "," + ids.get(1) + "]").andExpect(status().isCreated());
        사진(s);
    }

    // ── 경계 ──

    @Test
    void 원래_파일_이름은_저장에_쓰지_않고_저장_폴더_밖으로_나가지_못한다() throws Exception {
        MockHttpSession s = 가입_로그인("writer01", "글쓴이");
        JsonNode a = 올려서(s, "post", PNG, "../../evil.png", "image/png");
        String url = a.get("url").asText();
        assertThat(url).matches("/api/images/[0-9a-f]{32}\\.png");
        assertThat(url).doesNotContain("evil").doesNotContain("..");
        Path saved = 파일(url);
        assertThat(Files.exists(saved)).isTrue();
        assertThat(saved.getParent()).isEqualTo(Path.of(uploadDir).toAbsolutePath().normalize());
        assertThat(images.findById(a.get("id").asLong()).orElseThrow().getStoredName()).doesNotContain("evil");
        // 모양이 다른 이름 · 경로 조각은 파일을 찾지도 않는다
        mvc.perform(get("/api/images/..%2f..%2fapplication.yml").session(s)).andExpect(status().is4xxClientError());
        mvc.perform(get("/api/images/evil.png").session(s)).andExpect(status().isNotFound());
        // 내려줄 때는 스크립트로 해석되지 않는 헤더
        mvc.perform(get(url).session(s)).andExpect(status().isOk())
                .andExpect(org.springframework.test.web.servlet.result.MockMvcResultMatchers.header().string("Content-Security-Policy", "default-src 'none'; sandbox"));
    }

    @Test
    void 글을_지우면_사진_행과_파일이_함께_정리된다() throws Exception {
        MockHttpSession s = 가입_로그인("writer01", "글쓴이");
        JsonNode a = 올려서(s, "post", JPG, "a.jpg", "image/jpeg");
        JsonNode b = 올려서(s, "post", PNG, "b.png", "image/png");
        long postId = 글번호(글쓰기(s, "[" + a.get("id") + "," + b.get("id") + "]").andExpect(status().isCreated()));
        assertThat(Files.exists(파일(a.get("url").asText()))).isTrue();
        mvc.perform(delete("/api/posts/" + postId).with(token()).session(s)).andExpect(status().isNoContent());
        assertThat(images.count()).isZero();
        assertThat(Files.exists(파일(a.get("url").asText()))).isFalse();
        assertThat(Files.exists(파일(b.get("url").asText()))).isFalse();
    }

    @Test
    void 남의_글은_지울_수_없고_사진도_그대로_남는다() throws Exception {
        MockHttpSession s = 가입_로그인("writer01", "글쓴이");
        MockHttpSession other = 가입_로그인("other01", "다른이");
        JsonNode a = 올려서(s, "post", JPG, "a.jpg", "image/jpeg");
        long postId = 글번호(글쓰기(s, "[" + a.get("id") + "]"));
        mvc.perform(delete("/api/posts/" + postId).with(token()).session(other)).andExpect(status().isForbidden());
        assertThat(Files.exists(파일(a.get("url").asText()))).isTrue();
        assertThat(images.count()).isEqualTo(1);
    }

    @Test
    void 글을_고치며_사진을_빼면_그_파일이_지워지고_안_보내면_사진은_그대로다() throws Exception {
        MockHttpSession s = 가입_로그인("writer01", "글쓴이");
        JsonNode a = 올려서(s, "post", JPG, "a.jpg", "image/jpeg");
        JsonNode b = 올려서(s, "post", PNG, "b.png", "image/png");
        long postId = 글번호(글쓰기(s, "[" + a.get("id") + "," + b.get("id") + "]"));
        고치기(s, postId, "제목만", null).andExpect(status().isOk()).andExpect(jsonPath("$.images.length()").value(2));
        JsonNode c = 올려서(s, "post", WEBP, "c.webp", "image/webp");
        고치기(s, postId, "바꿈", "[" + b.get("id") + "," + c.get("id") + "]").andExpect(status().isOk())
                .andExpect(jsonPath("$.images[0].id").value(b.get("id").asLong()))
                .andExpect(jsonPath("$.images[1].id").value(c.get("id").asLong()));
        assertThat(Files.exists(파일(a.get("url").asText()))).isFalse();
        assertThat(images.findById(a.get("id").asLong())).isEmpty();
        assertThat(Files.exists(파일(b.get("url").asText()))).isTrue();
        고치기(s, postId, "비움", "[]").andExpect(status().isOk()).andExpect(jsonPath("$.images.length()").value(0));
        assertThat(Files.exists(파일(b.get("url").asText()))).isFalse();
        assertThat(Files.exists(파일(c.get("url").asText()))).isFalse();
    }

    @Test
    void 글_고치기가_실패해_되돌아가면_사진_행도_파일도_그대로_남는다() throws Exception {
        MockHttpSession s = 가입_로그인("writer01", "글쓴이");
        JsonNode a = 올려서(s, "post", JPG, "a.jpg", "image/jpeg");
        JsonNode b = 올려서(s, "post", PNG, "b.png", "image/png");
        long postId = 글번호(글쓰기(s, "[" + a.get("id") + "]"));
        // 사진을 a → b 로 바꾸는 저장이 끝에서 실패한다
        doThrow(new IllegalStateException("시험용 실패")).when(spyPosts).countByMember_IdAndBoardHiddenFalse(anyLong());
        고치기(s, postId, "실패할 고침", "[" + b.get("id") + "]").andExpect(status().isInternalServerError());
        org.mockito.Mockito.reset(spyPosts);

        assertThat(Files.exists(파일(a.get("url").asText()))).as("글이 가리키는 파일은 남아 있어야 한다").isTrue();
        assertThat(images.findById(a.get("id").asLong()).orElseThrow().getPostId()).isEqualTo(postId);
        assertThat(images.findById(b.get("id").asLong()).orElseThrow().getPostId()).isNull(); // 새 사진은 붙지 않은 채
        assertThat(posts.findById(postId).orElseThrow().getTitle()).isEqualTo("글"); // 글도 되돌아갔다
        mvc.perform(get("/api/posts/" + postId + "?count=false").session(s)).andExpect(jsonPath("$.images[0].id").value(a.get("id").asLong()));
    }

    @Test
    void 글_쓰기가_실패해_되돌아가도_사진은_글에_붙지_않은_채_남는다() throws Exception {
        MockHttpSession s = 가입_로그인("writer01", "글쓴이");
        long a = 사진(s);
        doThrow(new IllegalStateException("시험용 실패")).when(spyPosts).countByMember_IdAndBoardHiddenFalse(anyLong());
        글쓰기(s, "[" + a + "]").andExpect(status().isInternalServerError());
        org.mockito.Mockito.reset(spyPosts);
        assertThat(posts.count()).isZero();
        assertThat(images.findById(a).orElseThrow().getPostId()).isNull(); // 다시 시도하면 같은 사진으로 올릴 수 있다
        글쓰기(s, "[" + a + "]").andExpect(status().isCreated());
    }

    @Test
    void 정리는_글에_붙지_않은_오래된_사진과_떠도는_파일만_지운다() throws Exception {
        MockHttpSession s = 가입_로그인("writer01", "글쓴이");
        JsonNode temp = 올려서(s, "post", JPG, "t.jpg", "image/jpeg");
        JsonNode linked = 올려서(s, "post", PNG, "l.png", "image/png");
        글쓰기(s, "[" + linked.get("id") + "]").andExpect(status().isCreated());
        JsonNode prof = 올려서(s, "profile", PNG, "p.png", "image/png");
        mvc.perform(put("/api/auth/me").with(token()).session(s).contentType(MediaType.APPLICATION_JSON)
                .content("{\"nickname\":\"글쓴이\",\"bio\":\"\",\"photoId\":" + prof.get("id") + "}")).andExpect(status().isOk());
        Path stray = Path.of(uploadDir).toAbsolutePath().resolve("0".repeat(32) + ".png"); // DB 에 없는 파일
        Files.write(stray, PNG);

        assertThat(sweeper.sweep(Duration.ofHours(24))).isZero(); // 아직 새것이라 아무것도 안 지운다
        assertThat(sweeper.sweep(Duration.ZERO)).isEqualTo(2); // 임시 사진 1 + 떠도는 파일 1

        assertThat(images.findById(temp.get("id").asLong())).isEmpty();
        assertThat(Files.exists(파일(temp.get("url").asText()))).isFalse();
        assertThat(Files.exists(stray)).isFalse();
        assertThat(Files.exists(파일(linked.get("url").asText()))).isTrue(); // 글에 붙은 것
        assertThat(Files.exists(파일(prof.get("url").asText()))).isTrue(); // 지금 쓰는 프로필 사진
    }
}
