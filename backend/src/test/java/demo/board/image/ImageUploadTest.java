package demo.board.image;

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

import tools.jackson.databind.JsonNode;
import tools.jackson.databind.ObjectMapper;
import demo.board.member.Member;
import demo.board.member.MemberRepository;
import demo.board.post.PostRepository;
import jakarta.servlet.http.Cookie;
import java.nio.file.Files;
import java.nio.file.Path;
import java.time.Duration;
import java.util.List;
import org.junit.jupiter.api.BeforeEach;
import org.junit.jupiter.api.Test;
import org.springframework.beans.factory.annotation.Autowired;
import org.springframework.beans.factory.annotation.Value;
import org.springframework.boot.webmvc.test.autoconfigure.AutoConfigureMockMvc;
import org.springframework.boot.test.context.SpringBootTest;
import org.springframework.test.context.bean.override.mockito.MockitoSpyBean;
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
    // 올릴 때 위치 정보를 지우며 사진 구조를 읽으므로(#1220) 시험 사진도 아주 작은 올바른 구조로 만든다 — 지울 것이 없어 올린 그대로 내려온다
    static final byte[] JPG = TestImages.jpeg();
    static final byte[] PNG = TestImages.png();
    static final byte[] WEBP = TestImages.webp();

    @Autowired MockMvc mvc;
    @Autowired PostRepository posts;
    @Autowired MemberRepository members;
    @Autowired ImageRepository images;
    @Autowired ImageSweeper sweeper;
    @Autowired org.springframework.jdbc.core.JdbcTemplate jdbc;
    @Autowired ObjectMapper json;
    @MockitoSpyBean PostRepository spyPosts;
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
        // 댓글 줄 아바타에도 프로필 사진이 온다 (댓글 목록 질의 하나로 — 댓글마다 따로 묻지 않는다)
        long pid = 글번호(글쓰기(s, "[]"));
        mvc.perform(post("/api/posts/" + pid + "/comments").with(token()).session(s).contentType(MediaType.APPLICATION_JSON)
                .content("{\"content\":\"댓글\"}")).andExpect(status().isCreated());
        mvc.perform(get("/api/posts/" + pid + "/comments").session(s)).andExpect(jsonPath("$[0].authorPhoto").value(p.get("url").asText()));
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
        byte[] over = TestImages.pngOfSize((int) ImageRules.MAX_BYTES + 1);
        올리기(s, "post", "big.png", "image/png", over).andExpect(status().isPayloadTooLarge())
                .andExpect(jsonPath("$.message").value(ImageRules.TOO_BIG));
        byte[] exact = TestImages.pngOfSize((int) ImageRules.MAX_BYTES);
        올리기(s, "post", "ok.png", "image/png", exact).andExpect(status().isCreated());
    }

    // ── 가로 · 세로 한도 (#1285) ──

    private static byte[] be32(long v) {
        return bytes((int) (v >> 24), (int) (v >> 16), (int) (v >> 8), (int) v);
    }

    private static byte[] png(long w, long h) {
        return TestImages.cat(TestImages.PNG_SIG, TestImages.chunk("IHDR", TestImages.cat(be32(w), be32(h), bytes(8, 0, 0, 0, 0))),
                TestImages.IDAT, TestImages.IEND);
    }

    private static byte[] jpg(int w, int h) {
        return TestImages.cat(TestImages.SOI, TestImages.JFIF, TestImages.seg(0xC0, bytes(8, h >> 8, h, w >> 8, w, 1, 1, 0x11, 0)),
                TestImages.SOS, TestImages.SCAN, TestImages.EOI);
    }

    private static byte[] le24(int v) {
        return bytes(v, v >> 8, v >> 16);
    }

    /** 손실 그림 조각(VP8) — 첫 프레임 머리에 가로 · 세로. */
    private static byte[] vp8(int w, int h) {
        return TestImages.wchunk("VP8 ", bytes(0x10, 0, 0, 0x9D, 0x01, 0x2A, w, w >> 8, h, h >> 8));
    }

    private static byte[] vp8x(int flags, int w, int h) {
        return TestImages.wchunk("VP8X", TestImages.cat(bytes(flags, 0, 0, 0), le24(w - 1), le24(h - 1)));
    }

    /** 확장 머리(VP8X)에 캔버스 크기를 적은 webp — 안쪽 그림은 iw × ih. */
    private static byte[] webpCanvas(int w, int h, int iw, int ih) {
        return TestImages.riff(TestImages.cat(vp8x(0, w, h), vp8(iw, ih)));
    }

    private static byte[] webpCanvas(int w, int h) {
        return webpCanvas(w, h, w, h);
    }

    /** 움직이는 webp 의 프레임 하나 — 자리 (x, y) · 프레임 크기 fw × fh · 안쪽 그림 iw × ih. */
    private static byte[] frame(int x, int y, int fw, int fh, int iw, int ih) {
        return TestImages.wchunk("ANMF", TestImages.cat(le24(x / 2), le24(y / 2), le24(fw - 1), le24(fh - 1), bytes(100, 0, 0, 0), vp8(iw, ih)));
    }

    private static byte[] animated(int w, int h, byte[]... frames) {
        return TestImages.riff(TestImages.cat(vp8x(0x02, w, h), TestImages.wchunk("ANIM", bytes(0, 0, 0, 0, 0, 0)), TestImages.cat(frames)));
    }

    /** 무손실(VP8L) webp — 머리 5바이트에 가로 · 세로(각 14비트, 1 을 뺀 값). */
    private static byte[] webpLossless(int w, int h) {
        long bits = (w - 1) | ((long) (h - 1) << 14);
        return TestImages.riff(TestImages.wchunk("VP8L", bytes(0x2F, (int) bits, (int) (bits >> 8), (int) (bits >> 16), (int) (bits >> 24), 0, 0, 0, 0, 0)));
    }

    @Test
    void 가로_세로가_한도를_넘는_사진은_400과_안내로_거절하고_요즘_휴대폰_사진은_된다() throws Exception {
        MockHttpSession s = 가입_로그인("writer01", "글쓴이");
        // 되는 것 — 5천만 화소 휴대폰(8160×6120 · 8192×6144) · 넓은 파노라마(16384×3000) · 흔한 1200만 화소
        올리기(s, "post", "phone.png", "image/png", png(8160, 6120)).andExpect(status().isCreated());
        올리기(s, "post", "phone2.png", "image/png", png(8192, 6144)).andExpect(status().isCreated());
        올리기(s, "post", "phone2.jpg", "image/jpeg", jpg(8192, 6144)).andExpect(status().isCreated());
        올리기(s, "post", "phone2.webp", "image/webp", webpCanvas(8192, 6144)).andExpect(status().isCreated());
        올리기(s, "post", "pano.jpg", "image/jpeg", jpg(16384, 3000)).andExpect(status().isCreated());
        올리기(s, "post", "p.webp", "image/webp", webpCanvas(4032, 3024)).andExpect(status().isCreated());
        올리기(s, "post", "l.webp", "image/webp", webpLossless(4032, 3024)).andExpect(status().isCreated());
        long before = images.count();
        // 안 되는 것 — 한 변이 16384 를 넘거나 화소 수가 5천2백만을 넘는다
        byte[][] tooWide = {png(16385, 1), png(1, 16385), png(8000, 8000), png(8000, 6501), png(4_000_000_000L, 4_000_000_000L),
                jpg(9000, 9000), jpg(65535, 65535)};
        for (byte[] big : tooWide) {
            boolean p = big[0] == (byte) 0x89;
            올리기(s, "post", p ? "big.png" : "big.jpg", p ? "image/png" : "image/jpeg", big).andExpect(status().isBadRequest())
                    .andExpect(jsonPath("$.message").value(ImageRules.TOO_WIDE));
        }
        올리기(s, "post", "big.webp", "image/webp", webpCanvas(16384, 16384, 1, 1)).andExpect(status().isBadRequest())
                .andExpect(jsonPath("$.message").value(ImageRules.TOO_WIDE));
        올리기(s, "post", "big.webp", "image/webp", webpLossless(16384, 16384)).andExpect(status().isBadRequest())
                .andExpect(jsonPath("$.message").value(ImageRules.TOO_WIDE));
        assertThat(images.count()).isEqualTo(before);
    }

    @Test
    void webp_확장_머리의_캔버스만_믿지_않고_안쪽_그림과_프레임의_크기도_본다() throws Exception {
        MockHttpSession s = 가입_로그인("writer01", "글쓴이");
        // 되는 것 — 캔버스와 같은 그림 · 투명(알파 조각이 앞에 옴) · 움직이는 것(프레임 둘 · 둘째는 캔버스 안쪽 한 구석)
        올리기(s, "post", "a.webp", "image/webp", webpCanvas(4032, 3024)).andExpect(status().isCreated());
        byte[] alpha = TestImages.riff(TestImages.cat(vp8x(0x10, 800, 600), TestImages.wchunk("ALPH", bytes(0, 9, 9)), vp8(800, 600)));
        올리기(s, "post", "alpha.webp", "image/webp", alpha).andExpect(status().isCreated());
        byte[] moving = animated(640, 480, frame(0, 0, 640, 480, 640, 480), frame(320, 240, 320, 240, 320, 240));
        올리기(s, "post", "moving.webp", "image/webp", moving).andExpect(status().isCreated());
        long before = images.count();
        // 안 되는 것 — 캔버스는 작게 적고 안쪽은 크다 · 프레임이 캔버스를 벗어난다 · 프레임 안 그림이 프레임보다 크다 · 안쪽 그림의 머리를 못 읽는다
        byte[][] lies = {
                webpCanvas(1, 1, 16383, 16383),
                webpCanvas(100, 100, 101, 100),
                animated(640, 480, frame(0, 0, 16384, 16384, 1, 1)),
                animated(640, 480, frame(322, 0, 320, 240, 320, 240)),
                animated(640, 480, frame(0, 0, 640, 480, 16383, 16383)),
                TestImages.riff(TestImages.cat(vp8x(0, 100, 100), TestImages.wchunk("VP8 ", bytes(1, 2, 3, 4)))),
                animated(640, 480, TestImages.wchunk("ANMF", bytes(1, 2, 3)))};
        for (int i = 0; i < lies.length; i++) {
            올리기(s, "post", "lie.webp", "image/webp", lies[i]).andExpect(status().is(400));
            assertThat(images.count()).as("거짓 크기 %d", i).isEqualTo(before);
        }
    }

    @Test
    void 머리에서_크기를_읽지_못하는_사진은_깨진_사진과_같이_거절한다() throws Exception {
        MockHttpSession s = 가입_로그인("writer01", "글쓴이");
        byte[] noFrameHead = TestImages.riff(TestImages.wchunk("VP8 ", bytes(1, 2, 3, 4, 5, 6, 7, 8, 9, 10))); // 시작 표시가 없는 손실 webp
        byte[] noSof = TestImages.cat(TestImages.SOI, TestImages.JFIF, TestImages.SOS, TestImages.SCAN, TestImages.EOI); // 크기 조각이 없는 jpg
        byte[] zero = png(0, 10);
        byte[] shortPng = TestImages.cat(TestImages.PNG_SIG, bytes(0, 0, 0, 0)); // 머리가 잘린 png
        올리기(s, "post", "a.webp", "image/webp", noFrameHead).andExpect(status().isBadRequest())
                .andExpect(jsonPath("$.message").value(ImageScrubber.UNREADABLE));
        올리기(s, "post", "a.jpg", "image/jpeg", noSof).andExpect(status().isBadRequest())
                .andExpect(jsonPath("$.message").value(ImageScrubber.UNREADABLE));
        올리기(s, "post", "a.png", "image/png", zero).andExpect(status().isBadRequest())
                .andExpect(jsonPath("$.message").value(ImageScrubber.UNREADABLE));
        올리기(s, "post", "a.png", "image/png", shortPng).andExpect(status().isBadRequest())
                .andExpect(jsonPath("$.message").value(ImageScrubber.UNREADABLE));
        assertThat(images.count()).isZero();
        // 아주 작은 정상 무손실 webp(26바이트 · 11330×446 · 브라우저에서 열림) — 크기 머리는 5바이트면 된다
        byte[] tiny = java.util.Base64.getDecoder().decode("UklGRhIAAABXRUJQVlA4TAYAAAAvQWxvAGs=");
        assertThat(ImageRules.sizeOf(ImageRules.Type.WEBP, tiny)).containsExactly(11330L, 446L);
        올리기(s, "post", "tiny.webp", "image/webp", tiny).andExpect(status().isCreated());
        // 그보다 짧게 잘린 것은 범위 밖을 읽지 않고 400
        for (int cut = 12; cut < tiny.length - 1; cut++) {
            올리기(s, "post", "cut.webp", "image/webp", java.util.Arrays.copyOf(tiny, cut)).andExpect(status().isBadRequest());
        }
        // 손실 webp 의 첫 프레임 머리에서 읽는 크기(14비트)
        assertThat(ImageRules.sizeOf(ImageRules.Type.WEBP,
                TestImages.riff(TestImages.wchunk("VP8 ", bytes(0x10, 0, 0, 0x9D, 0x01, 0x2A, 0xC0, 0x0F, 0xD0, 0x0B))))).containsExactly(4032L, 3024L);
    }

    // ── 위치 정보 지우기 (#1220) ──

    private byte[] 저장된_파일(JsonNode up) throws Exception {
        return Files.readAllBytes(파일(up.get("url").asText()));
    }

    private static String 글자(byte[] b) {
        return new String(b, java.nio.charset.StandardCharsets.ISO_8859_1);
    }

    @Test
    void 위치가_든_jpg_png_webp를_올리면_저장된_파일과_내려받은_파일에_위치가_없다_글_사진도_프로필_사진도() throws Exception {
        MockHttpSession s = 가입_로그인("writer01", "글쓴이");
        Object[][] cases = {
                {TestImages.jpegWithGps(0), "a.jpg", "image/jpeg"}, {TestImages.pngWithGps(0, true), "a.png", "image/png"},
                {TestImages.webpWithGps(0), "a.webp", "image/webp"}};
        for (String kind : new String[] {"post", "profile"}) {
            for (Object[] c : cases) {
                JsonNode up = 올려서(s, kind, (byte[]) c[0], (String) c[1], (String) c[2]);
                assertThat(글자(저장된_파일(up))).doesNotContain("GPS").doesNotContain("PhoneModelX");
                byte[] down = mvc.perform(get(up.get("url").asText()).session(s)).andExpect(status().isOk()).andReturn().getResponse().getContentAsByteArray();
                assertThat(글자(down)).doesNotContain("GPS").doesNotContain("PhoneModelX");
                assertThat(down).isEqualTo(저장된_파일(up));
                assertThat(jdbc.queryForObject("select byte_size from image where id = ?", Long.class, up.get("id").asLong())).isEqualTo(down.length); // 크기는 저장한 파일 기준
            }
        }
    }

    @Test
    void 세로_사진의_회전_값은_저장된_파일에_남는다() throws Exception {
        MockHttpSession s = 가입_로그인("writer01", "글쓴이");
        byte[] jpg = 저장된_파일(올려서(s, "post", TestImages.jpegWithGps(6), "a.jpg", "image/jpeg"));
        assertThat(ImageScrubber.orientation(jpg, 글자(jpg).indexOf("Exif\0\0") + 6, jpg.length)).isEqualTo(6);
        byte[] png = 저장된_파일(올려서(s, "post", TestImages.pngWithGps(8, false), "a.png", "image/png"));
        assertThat(ImageScrubber.orientation(png, 글자(png).indexOf("eXIf") + 4, png.length)).isEqualTo(8);
        byte[] webp = 저장된_파일(올려서(s, "post", TestImages.webpWithGps(3), "a.webp", "image/webp"));
        assertThat(ImageScrubber.orientation(webp, 글자(webp).indexOf("EXIF") + 8, webp.length)).isEqualTo(3);
    }

    @Test
    void 위치가_없는_사진은_올린_그대로_올라가고_보인다() throws Exception {
        MockHttpSession s = 가입_로그인("writer01", "글쓴이");
        for (byte[] b : new byte[][] {JPG, PNG, WEBP}) {
            String ext = b == JPG ? "jpg" : b == PNG ? "png" : "webp";
            JsonNode up = 올려서(s, "post", b, "a." + ext, "image/" + (ext.equals("jpg") ? "jpeg" : ext));
            assertThat(저장된_파일(up)).isEqualTo(b);
        }
    }

    @Test
    void 사진_안의_구조가_깨져_있으면_500이_아니라_400이고_아무것도_저장되지_않는다() throws Exception {
        MockHttpSession s = 가입_로그인("writer01", "글쓴이");
        byte[] cutJpg = java.util.Arrays.copyOf(TestImages.jpegWithGps(6), 40); // Exif 중간에서 잘림
        byte[] cutPng = java.util.Arrays.copyOf(TestImages.pngWithGps(6, true), 60);
        byte[] cutWebp = java.util.Arrays.copyOf(TestImages.webpWithGps(6), 30);
        올리기(s, "post", "a.jpg", "image/jpeg", cutJpg).andExpect(status().isBadRequest()).andExpect(jsonPath("$.message").value(ImageScrubber.UNREADABLE));
        올리기(s, "profile", "a.png", "image/png", cutPng).andExpect(status().isBadRequest());
        올리기(s, "post", "a.webp", "image/webp", cutWebp).andExpect(status().isBadRequest());
        올리기(s, "post", "a.jpg", "image/jpeg", TestImages.hex(0xFF, 0xD8, 0xFF, 0xE1, 0, 0, 0xFF, 0xD9)).andExpect(status().isBadRequest()); // 길이 0
        assertThat(images.count()).isZero();
        try (var files = Files.list(Path.of(uploadDir).toAbsolutePath())) {
            assertThat(files.toList()).isEmpty();
        }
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
    void 임시_사진이_한도에_닿으면_거부하지_않고_가장_오래된_것부터_비운다() throws Exception {
        MockHttpSession s = 가입_로그인("writer01", "글쓴이");
        MockHttpSession other = 가입_로그인("other01", "다른이");
        JsonNode first = 올려서(s, "post", JPG, "a.jpg", "image/jpeg");
        for (int i = 1; i < UploadController.MAX_TEMP; i++) {
            사진(s);
        }
        long otherPhoto = 사진(other); // 다른 사람은 따로 센다
        assertThat(images.countByOwnerIdAndUsedFalse(members.findByLoginId("writer01").orElseThrow().getId())).isEqualTo(10);
        JsonNode newest = 올려서(s, "post", PNG, "n.png", "image/png"); // 11번째 — 거부되지 않는다
        Long me = members.findByLoginId("writer01").orElseThrow().getId();
        assertThat(images.countByOwnerIdAndUsedFalse(me)).isEqualTo(10); // 한도는 그대로
        assertThat(images.findById(first.get("id").asLong())).isEmpty(); // 가장 오래된 것이 밀려났다
        assertThat(Files.exists(파일(first.get("url").asText()))).isFalse();
        assertThat(images.findById(newest.get("id").asLong())).isPresent();
        assertThat(images.findById(otherPhoto)).isPresent();
        // 밀려난 사진으로 저장하면 「다시 올려 주세요」
        글쓰기(s, "[" + first.get("id") + "]").andExpect(status().isBadRequest()).andExpect(jsonPath("$.message").value(PostImages.BAD_IMAGES));
        // 글에 붙은 사진은 한도에 세지 않고 밀려나지도 않는다
        long keep = newest.get("id").asLong();
        글쓰기(s, "[" + keep + "]").andExpect(status().isCreated());
        for (int i = 0; i < 15; i++) {
            사진(s);
        }
        assertThat(images.findById(keep).orElseThrow().isUsed()).isTrue();
        assertThat(images.countByOwnerIdAndUsedFalse(me)).isEqualTo(10);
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
    void 정리는_안_쓰는_오래된_사진_행만_지우고_DB_에_없는_파일은_지우지_않는다() throws Exception {
        MockHttpSession s = 가입_로그인("writer01", "글쓴이");
        JsonNode temp = 올려서(s, "post", JPG, "t.jpg", "image/jpeg");
        JsonNode linked = 올려서(s, "post", PNG, "l.png", "image/png");
        글쓰기(s, "[" + linked.get("id") + "]").andExpect(status().isCreated());
        JsonNode prof = 올려서(s, "profile", PNG, "p.png", "image/png");
        mvc.perform(put("/api/auth/me").with(token()).session(s).contentType(MediaType.APPLICATION_JSON)
                .content("{\"nickname\":\"글쓴이\",\"bio\":\"\",\"photoId\":" + prof.get("id") + "}")).andExpect(status().isOk());
        Path stray = Path.of(uploadDir).toAbsolutePath().resolve("0".repeat(32) + ".png"); // DB 에 없는 파일(예: 옛 백업 DB 로 켬)
        Files.write(stray, PNG);

        assertThat(sweeper.sweep(Duration.ofHours(24))).isZero(); // 아직 새것이라 아무것도 안 지운다
        assertThat(sweeper.sweep(Duration.ZERO)).isEqualTo(1); // 안 쓰는 임시 사진 1 — 떠도는 파일은 세지도 지우지도 않는다

        assertThat(images.findById(temp.get("id").asLong())).isEmpty();
        assertThat(Files.exists(파일(temp.get("url").asText()))).isFalse();
        assertThat(Files.exists(stray)).as("DB 에 없는 파일은 지우지 않는다").isTrue();
        assertThat(Files.exists(파일(linked.get("url").asText()))).isTrue(); // 글에 붙은 것
        assertThat(Files.exists(파일(prof.get("url").asText()))).isTrue(); // 지금 쓰는 프로필 사진
    }

    // ── 겹침 (#1118 재작업) — 같은 일을 여러 번 되풀이해 한 번이라도 어긋나면 실패한다 ──

    static final int ROUNDS = 40;

    private <T> List<T> 동시에(List<java.util.concurrent.Callable<T>> jobs) throws Exception {
        java.util.concurrent.ExecutorService pool = java.util.concurrent.Executors.newFixedThreadPool(jobs.size());
        try {
            java.util.concurrent.CountDownLatch go = new java.util.concurrent.CountDownLatch(1);
            List<java.util.concurrent.Future<T>> fs = new java.util.ArrayList<>();
            for (java.util.concurrent.Callable<T> j : jobs) {
                fs.add(pool.submit(() -> {
                    go.await();
                    return j.call();
                }));
            }
            go.countDown();
            List<T> out = new java.util.ArrayList<>();
            for (java.util.concurrent.Future<T> f : fs) {
                out.add(f.get(60, java.util.concurrent.TimeUnit.SECONDS));
            }
            return out;
        } finally {
            pool.shutdownNow();
        }
    }

    private int 코드(ResultActions r) throws Exception {
        return r.andReturn().getResponse().getStatus();
    }

    @Test
    void 글에_붙이는_것과_버리기가_겹쳐도_저장된_사진은_남고_진_쪽은_500이_아니다() throws Exception {
        MockHttpSession s = 가입_로그인("writer01", "글쓴이");
        int posted = 0;
        for (int i = 0; i < ROUNDS; i++) {
            JsonNode a = 올려서(s, "post", JPG, "a.jpg", "image/jpeg");
            long id = a.get("id").asLong();
            List<Integer> r = 동시에(List.of(() -> 코드(글쓰기(s, "[" + id + "]")), () -> 코드(mvc.perform(delete("/api/uploads/" + id).with(token()).session(s)))));
            assertThat(r.get(0)).isIn(201, 400);
            assertThat(r.get(1)).isIn(204, 409);
            if (r.get(0) == 201) {
                posted++;
                assertThat(images.findById(id).orElseThrow().getPostId()).as("저장에 성공한 글의 사진 행").isNotNull();
                assertThat(Files.exists(파일(a.get("url").asText()))).as("저장에 성공한 글의 사진 파일").isTrue();
                assertThat(r.get(1)).as("붙은 사진은 버려지지 않는다").isEqualTo(409);
            } else {
                assertThat(images.findById(id)).as("글이 안 만들어졌으면 사진은 버려진 것").isEmpty();
                assertThat(r.get(1)).isEqualTo(204);
            }
        }
        assertThat(posts.count()).isEqualTo(posted);
    }

    @Test
    void 두_글이_같은_사진을_동시에_붙이면_한_글만_성공한다() throws Exception {
        MockHttpSession s = 가입_로그인("writer01", "글쓴이");
        for (int i = 0; i < ROUNDS; i++) {
            long id = 사진(s);
            long before = posts.count();
            List<Integer> r = 동시에(List.of(() -> 코드(글쓰기(s, "[" + id + "]")), () -> 코드(글쓰기(s, "[" + id + "]"))));
            assertThat(r).containsExactlyInAnyOrder(201, 400);
            assertThat(posts.count()).isEqualTo(before + 1);
            assertThat(images.findByPostIdOrderBySortOrderAscIdAsc(images.findById(id).orElseThrow().getPostId())).hasSize(1);
        }
    }

    @Test
    void 프로필_저장과_버리기가_겹쳐도_저장된_사진은_보인다() throws Exception {
        MockHttpSession s = 가입_로그인("writer01", "글쓴이");
        for (int i = 0; i < ROUNDS; i++) {
            JsonNode p = 올려서(s, "profile", PNG, "p.png", "image/png");
            long id = p.get("id").asLong();
            List<Integer> r = 동시에(List.of(
                    () -> 코드(mvc.perform(put("/api/auth/me").with(token()).session(s).contentType(MediaType.APPLICATION_JSON)
                            .content("{\"nickname\":\"글쓴이\",\"bio\":\"\",\"photoId\":" + id + "}"))),
                    () -> 코드(mvc.perform(delete("/api/uploads/" + id).with(token()).session(s)))));
            assertThat(r.get(0)).isIn(200, 400);
            assertThat(r.get(1)).isIn(204, 409);
            Member m = members.findByLoginId("writer01").orElseThrow();
            if (r.get(0) == 200) {
                assertThat(m.getPhotoName()).isEqualTo(images.findById(id).orElseThrow().getStoredName());
                mvc.perform(get(p.get("url").asText()).session(s)).andExpect(status().isOk()); // 깨진 주소가 아니다
            } else {
                assertThat(m.getPhotoName()).as("저장 실패면 계정은 그대로").isNotEqualTo(p.get("url").asText().substring(12));
                assertThat(images.findById(id)).isEmpty();
            }
            // 다음 판을 위해 기본으로 되돌린다
            mvc.perform(put("/api/auth/me").with(token()).session(s).contentType(MediaType.APPLICATION_JSON)
                    .content("{\"nickname\":\"글쓴이\",\"bio\":\"\",\"removePhoto\":true}")).andExpect(status().isOk());
        }
    }

    @Test
    void 글에_붙이는_것과_정리가_겹쳐도_저장된_사진은_남는다() throws Exception {
        MockHttpSession s = 가입_로그인("writer01", "글쓴이");
        for (int i = 0; i < ROUNDS; i++) {
            JsonNode a = 올려서(s, "post", JPG, "a.jpg", "image/jpeg");
            long id = a.get("id").asLong();
            // 기한이 지난 것으로 만들어 정리 대상이 되게 한다
            jdbc.update("update image set created_at = ? where id = ?", java.sql.Timestamp.from(java.time.Instant.now().minus(Duration.ofDays(3))), id);
            List<Integer> r = 동시에(List.of(() -> 코드(글쓰기(s, "[" + id + "]")), () -> sweeper.sweep(Duration.ofHours(24))));
            assertThat(r.get(0)).isIn(201, 400);
            if (r.get(0) == 201) {
                assertThat(images.findById(id).orElseThrow().getPostId()).isNotNull();
                assertThat(Files.exists(파일(a.get("url").asText()))).as("저장에 성공한 글의 사진 파일").isTrue();
            } else {
                assertThat(images.findById(id)).isEmpty();
            }
        }
    }

    @Test
    void 같은_회원의_프로필_저장이_겹쳐도_쓰는_사진은_하나만_남고_깨지지_않는다() throws Exception {
        MockHttpSession s = 가입_로그인("writer01", "글쓴이");
        for (int i = 0; i < ROUNDS; i++) {
            long x = 올려서(s, "profile", PNG, "x.png", "image/png").get("id").asLong();
            long y = 올려서(s, "profile", JPG, "y.jpg", "image/jpeg").get("id").asLong();
            List<Integer> r = 동시에(List.of(
                    () -> 코드(mvc.perform(put("/api/auth/me").with(token()).session(s).contentType(MediaType.APPLICATION_JSON)
                            .content("{\"nickname\":\"글쓴이\",\"bio\":\"\",\"photoId\":" + x + "}"))),
                    () -> 코드(mvc.perform(put("/api/auth/me").with(token()).session(s).contentType(MediaType.APPLICATION_JSON)
                            .content("{\"nickname\":\"글쓴이\",\"bio\":\"\",\"photoId\":" + y + "}")))));
            assertThat(r).containsOnly(200);
            Member m = members.findByLoginId("writer01").orElseThrow();
            List<Image> used = images.findAll().stream().filter(im -> Image.PROFILE.equals(im.getKind()) && im.isUsed()).toList();
            assertThat(used).as("쓰는 프로필 사진은 하나").hasSize(1);
            assertThat(used.get(0).getStoredName()).isEqualTo(m.getPhotoName());
            assertThat(Files.exists(파일("/" + m.getPhotoName()))).isTrue();
            images.deleteAll();
            jdbc.update("update member set photo_name = null");
        }
    }

    @Test
    void 두_글이_같은_사진_둘을_반대_순서로_동시에_붙여도_막히지_않고_한_글만_성공한다() throws Exception {
        MockHttpSession s = 가입_로그인("writer01", "글쓴이");
        for (int i = 0; i < ROUNDS; i++) {
            long a = 사진(s), b = 사진(s);
            long before = posts.count();
            List<Integer> r = 동시에(List.of(() -> 코드(글쓰기(s, "[" + a + "," + b + "]")), () -> 코드(글쓰기(s, "[" + b + "," + a + "]"))));
            assertThat(r).as("500 · 교착 없이 한 쌍").containsExactlyInAnyOrder(201, 400);
            assertThat(posts.count()).isEqualTo(before + 1);
            // 보낸 순서가 화면 순서다
            Long postId = images.findById(a).orElseThrow().getPostId();
            List<Long> order = images.findByPostIdOrderBySortOrderAscIdAsc(postId).stream().map(Image::getId).toList();
            assertThat(order).containsExactlyInAnyOrder(a, b);
        }
    }
    @Test
    void 글을_지우는_것과_고치며_사진을_붙이는_것이_겹쳐도_파일이_남지_않는다() throws Exception {
        MockHttpSession s = 가입_로그인("writer01", "글쓴이");
        for (int i = 0; i < ROUNDS; i++) {
            JsonNode a = 올려서(s, "post", JPG, "a.jpg", "image/jpeg");
            JsonNode b = 올려서(s, "post", PNG, "b.png", "image/png");
            long postId = 글번호(글쓰기(s, "[" + a.get("id") + "]").andExpect(status().isCreated()));
            List<Integer> r = 동시에(List.of(
                    () -> 코드(고치기(s, postId, "고침", "[" + a.get("id") + "," + b.get("id") + "]")),
                    () -> 코드(mvc.perform(delete("/api/posts/" + postId).with(token()).session(s)))));
            assertThat(r.get(1)).as("삭제는 항상 성공").isEqualTo(204);
            assertThat(r.get(0)).as("고치기는 먼저면 200 · 늦으면 404 (500 아님)").isIn(200, 404);
            assertThat(posts.existsById(postId)).isFalse();
            for (JsonNode im : List.of(a, b)) {
                boolean row = images.findById(im.get("id").asLong()).isPresent();
                boolean file = Files.exists(파일(im.get("url").asText()));
                assertThat(file).as("행이 없으면 파일도 없고 · 행이 있으면(임시) 파일도 있다 round " + i).isEqualTo(row);
                if (row) {
                    assertThat(images.findById(im.get("id").asLong()).orElseThrow().getPostId()).isNull();
                }
            }
        }
    }
}
