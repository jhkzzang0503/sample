package demo.board.image;

import static org.assertj.core.api.Assertions.assertThat;

import demo.board.BodyLimitFilter;
import demo.board.member.MemberRepository;
import demo.board.post.PostRepository;
import java.io.ByteArrayInputStream;
import java.io.ByteArrayOutputStream;
import java.io.InputStream;
import java.io.OutputStream;
import java.net.CookieManager;
import java.net.HttpCookie;
import java.net.Socket;
import java.net.URI;
import java.net.http.HttpClient;
import java.net.http.HttpRequest;
import java.net.http.HttpResponse;
import java.nio.charset.StandardCharsets;
import org.junit.jupiter.api.AfterEach;
import org.junit.jupiter.api.BeforeEach;
import org.junit.jupiter.api.Test;
import org.springframework.beans.factory.annotation.Autowired;
import org.springframework.boot.test.context.SpringBootTest;
import org.springframework.boot.test.web.server.LocalServerPort;

/**
 * 요청 본문의 크기 한도 (#1285) — 실제 포트로 본다(본문을 어디까지 읽는지는 실제 서버에서만 보인다).
 * 한도를 넘으면 다 읽지 않고 413, 길이를 알리지 않은 요청도 같다. 가장 긴 글과 5MB 사진은 전처럼 된다.
 */
@SpringBootTest(webEnvironment = SpringBootTest.WebEnvironment.RANDOM_PORT)
class BodyLimitRealPortTest {

    static final String PW = "passw0rd1";

    @LocalServerPort int port;
    @Autowired MemberRepository members;
    @Autowired PostRepository posts;
    @Autowired ImageRepository images;

    CookieManager jar;
    HttpClient client;

    @BeforeEach
    @AfterEach
    void 준비() {
        posts.deleteAll();
        images.deleteAll();
        members.deleteAll();
        jar = new CookieManager();
        client = HttpClient.newBuilder().version(HttpClient.Version.HTTP_1_1).cookieHandler(jar).build();
    }

    private record Res(int status, String body) {
    }

    private String xsrf() {
        return jar.getCookieStore().getCookies().stream().filter(c -> c.getName().equals("XSRF-TOKEN"))
                .map(HttpCookie::getValue).findFirst().orElse(null);
    }

    /** chunked 가 참이면 길이를 알리지 않고 나눠 보낸다(Transfer-Encoding: chunked). */
    private Res send(String method, String path, String contentType, byte[] body, boolean chunked) throws Exception {
        HttpRequest.BodyPublisher pub = body == null ? HttpRequest.BodyPublishers.noBody()
                : chunked ? HttpRequest.BodyPublishers.ofInputStream(() -> new ByteArrayInputStream(body))
                : HttpRequest.BodyPublishers.ofByteArray(body);
        HttpRequest.Builder b = HttpRequest.newBuilder(URI.create("http://localhost:" + port + path)).method(method, pub);
        if (contentType != null) {
            b.header("Content-Type", contentType);
        }
        if (xsrf() != null) {
            b.header("X-XSRF-TOKEN", xsrf());
        }
        HttpResponse<String> r = client.send(b.build(), HttpResponse.BodyHandlers.ofString(StandardCharsets.UTF_8));
        return new Res(r.statusCode(), r.body());
    }

    private Res json(String method, String path, String body, boolean chunked) throws Exception {
        return send(method, path, "application/json", body == null ? null : body.getBytes(StandardCharsets.UTF_8), chunked);
    }

    private void 가입_로그인(String id, String nick, boolean chunked) throws Exception {
        json("GET", "/api/auth/me", null, false); // CSRF 쿠키를 받는다
        assertThat(json("POST", "/api/auth/signup",
                "{\"loginId\":\"" + id + "\",\"nickname\":\"" + nick + "\",\"password\":\"" + PW + "\"}", chunked).status()).isEqualTo(201);
        assertThat(json("POST", "/api/auth/login", "{\"loginId\":\"" + id + "\",\"password\":\"" + PW + "\"}", chunked).status())
                .isEqualTo(200);
    }

    /** 머리글만 보내고(본문은 extra 만큼만) 응답의 첫 줄과 나머지를 읽는다 — 서버가 본문을 기다리지 않고 답하는지 본다. */
    private String raw(String head, byte[] extra) throws Exception {
        try (Socket s = new Socket("localhost", port)) {
            s.setSoTimeout(10_000); // 서버가 본문을 더 기다리면 여기서 시간 초과로 실패한다
            OutputStream out = s.getOutputStream();
            out.write(head.getBytes(StandardCharsets.ISO_8859_1));
            out.write(extra);
            out.flush();
            InputStream in = s.getInputStream();
            ByteArrayOutputStream got = new ByteArrayOutputStream();
            byte[] buf = new byte[4096];
            int n;
            while (!got.toString(StandardCharsets.UTF_8).contains("}") && (n = in.read(buf)) > 0) {
                got.write(buf, 0, n);
            }
            return got.toString(StandardCharsets.UTF_8);
        }
    }

    // ── 예외 ──

    @Test
    void 길이를_알린_큰_본문은_한_바이트도_읽지_않고_413이다_로그인_전에도() throws Exception {
        // 본문 10MB 라고 알리고 한 바이트도 보내지 않는다 — 본문을 읽으려 들면 답이 오지 않는다
        for (String path : new String[] {"/api/auth/login", "/api/auth/signup", "/api/posts"}) {
            String got = raw("POST " + path + " HTTP/1.1\r\nHost: localhost\r\nContent-Type: application/json\r\n"
                    + "Content-Length: 10000000\r\n\r\n", new byte[0]);
            assertThat(got).as(path).startsWith("HTTP/1.1 413").contains(BodyLimitFilter.TOO_LARGE);
        }
    }

    @Test
    void 길이를_알리지_않은_큰_본문은_한도까지만_읽고_413이다() throws Exception {
        // 나눠 보내기로 한도 + 1 바이트만 보내고 끝 표시를 보내지 않는다 — 그보다 더 읽으려 들면 답이 오지 않는다
        int size = BodyLimitFilter.MAX_BYTES + 1;
        ByteArrayOutputStream chunk = new ByteArrayOutputStream();
        chunk.write((Integer.toHexString(size) + "\r\n").getBytes(StandardCharsets.ISO_8859_1));
        byte[] data = new byte[size];
        java.util.Arrays.fill(data, (byte) ' ');
        chunk.write(data);
        chunk.write("\r\n".getBytes(StandardCharsets.ISO_8859_1));
        String got = raw("POST /api/auth/login HTTP/1.1\r\nHost: localhost\r\nContent-Type: application/json\r\n"
                + "Transfer-Encoding: chunked\r\n\r\n", chunk.toByteArray());
        assertThat(got).startsWith("HTTP/1.1 413").contains(BodyLimitFilter.TOO_LARGE);
    }

    @Test
    void 한도를_1바이트_넘으면_413이고_한도까지는_본문이_컨트롤러에_닿는다() throws Exception {
        json("GET", "/api/auth/me", null, false);
        for (boolean chunked : new boolean[] {false, true}) {
            String pad = " ".repeat(BodyLimitFilter.MAX_BYTES - 2);
            // 정확히 한도 — 필터를 지나 컨트롤러의 입력 검증이 답한다(아이디 없음 400)
            Res at = json("POST", "/api/auth/login", "{" + pad + "}", chunked);
            assertThat(at.status()).as("한도 · 나눠 보내기 %s", chunked).isEqualTo(400);
            assertThat(at.body()).contains("입력하세요");
            Res over = json("POST", "/api/auth/login", "{ " + pad + "}", chunked);
            assertThat(over.status()).as("한도 + 1 · 나눠 보내기 %s", chunked).isEqualTo(413);
            assertThat(over.body()).contains(BodyLimitFilter.TOO_LARGE);
        }
        // 사진 올리기와 주소가 정확히 같지 않으면(끝에 / · 다른 방식) 사진 한도가 아니라 이 한도다
        byte[] big = new byte[BodyLimitFilter.MAX_BYTES + 1];
        assertThat(send("POST", "/api/uploads/", "multipart/form-data; boundary=x", big, false).status()).isEqualTo(413);
        assertThat(send("PUT", "/api/uploads", "multipart/form-data; boundary=x", big, false).status()).isEqualTo(413);
        assertThat(send("POST", "/api/uploads/1", "application/octet-stream", big, true).status()).isEqualTo(413);
    }

    // ── 정상 ──

    private static String escaped(String s) {
        StringBuilder b = new StringBuilder();
        for (char c : s.toCharArray()) {
            b.append(String.format("\\u%04X", (int) c));
        }
        return b.toString();
    }

    @Test
    void 가장_긴_글은_전처럼_저장된다_글자마다_풀어_보내도_나눠_보내도() throws Exception {
        가입_로그인("long0001", "긴글이", true); // 가입 · 로그인도 나눠 보내기로 — 본문이 온전히 닿아야 성공한다
        String title = "제".repeat(100);
        String[] contents = {"가".repeat(4000), "😀".repeat(2000)}; // 둘 다 DB 칸(4000) 한도
        for (String content : contents) {
            for (boolean chunked : new boolean[] {false, true}) {
                String body = "{\"boardId\":1,\"title\":\"" + escaped(title) + "\",\"content\":\"" + escaped(content) + "\"}";
                assertThat(body.length()).isLessThan(BodyLimitFilter.MAX_BYTES / 2);
                Res r = json("POST", "/api/posts", body, chunked);
                assertThat(r.status()).as("나눠 보내기 %s", chunked).isEqualTo(201);
                long id = Long.parseLong(r.body().replaceAll(".*?\"id\":(\\d+).*", "$1"));
                assertThat(posts.findById(id).orElseThrow().getContent()).isEqualTo(content);
            }
        }
    }

    @Test
    void 사진_5MB는_전처럼_올라간다() throws Exception {
        가입_로그인("photo001", "사진이", false);
        byte[] png = TestImages.pngOfSize((int) ImageRules.MAX_BYTES);
        String boundary = "----board1285";
        ByteArrayOutputStream body = new ByteArrayOutputStream();
        body.write(("--" + boundary + "\r\nContent-Disposition: form-data; name=\"file\"; filename=\"big.png\"\r\n"
                + "Content-Type: image/png\r\n\r\n").getBytes(StandardCharsets.UTF_8));
        body.write(png);
        body.write(("\r\n--" + boundary + "--\r\n").getBytes(StandardCharsets.UTF_8));
        for (boolean chunked : new boolean[] {false, true}) {
            Res r = send("POST", "/api/uploads", "multipart/form-data; boundary=" + boundary, body.toByteArray(), chunked);
            assertThat(r.status()).as("나눠 보내기 %s · %s", chunked, r.body()).isEqualTo(201);
        }
        assertThat(images.count()).isEqualTo(2);
    }
}
