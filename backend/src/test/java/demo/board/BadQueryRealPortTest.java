package demo.board;

import static org.assertj.core.api.Assertions.assertThat;

import demo.board.member.MemberRepository;
import demo.board.post.PostRepository;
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
import java.util.stream.Collectors;
import org.junit.jupiter.api.BeforeEach;
import org.junit.jupiter.api.Test;
import org.junit.jupiter.api.extension.ExtendWith;
import org.springframework.beans.factory.annotation.Autowired;
import org.springframework.boot.test.context.SpringBootTest;
import org.springframework.boot.test.system.CapturedOutput;
import org.springframework.boot.test.system.OutputCaptureExtension;
import org.springframework.boot.test.web.server.LocalServerPort;

/**
 * 깨진 주소 값 (#1252) — 질의 값이 깨졌을 때(`%zz` · 끝에 홀로 남은 `%` · 글자가 되지 않는 바이트) 서버 오류(500)가 아니라
 * 400 으로 답하고 오류 로그를 남기지 않는다. 주소를 풀어 읽는 것은 실제 서버에서만 일어나므로 실제 포트로 본다.
 */
@SpringBootTest(webEnvironment = SpringBootTest.WebEnvironment.RANDOM_PORT)
@ExtendWith(OutputCaptureExtension.class)
class BadQueryRealPortTest {

    static final String PW = "passw0rd1";

    @LocalServerPort int port;
    @Autowired MemberRepository members;
    @Autowired PostRepository posts;

    CookieManager jar;
    HttpClient client;

    @BeforeEach
    void 준비() throws Exception {
        posts.deleteAll();
        members.deleteAll();
        jar = new CookieManager();
        client = HttpClient.newBuilder().version(HttpClient.Version.HTTP_1_1).cookieHandler(jar).build();
        json("GET", "/api/auth/me", null); // CSRF 쿠키를 받는다
        assertThat(json("POST", "/api/auth/signup", "{\"loginId\":\"badq0001\",\"nickname\":\"깨진값\",\"password\":\"" + PW + "\"}")).isEqualTo(201);
        assertThat(json("POST", "/api/auth/login", "{\"loginId\":\"badq0001\",\"password\":\"" + PW + "\"}")).isEqualTo(200);
    }

    private String cookie(String name) {
        return jar.getCookieStore().getCookies().stream().filter(c -> c.getName().equals(name)).map(HttpCookie::getValue).findFirst().orElse(null);
    }

    private int json(String method, String path, String body) throws Exception {
        HttpRequest.Builder b = HttpRequest.newBuilder(URI.create("http://localhost:" + port + path)).method(method,
                body == null ? HttpRequest.BodyPublishers.noBody() : HttpRequest.BodyPublishers.ofString(body));
        if (body != null) {
            b.header("Content-Type", "application/json");
        }
        if (cookie("XSRF-TOKEN") != null) {
            b.header("X-XSRF-TOKEN", cookie("XSRF-TOKEN"));
        }
        return client.send(b.build(), HttpResponse.BodyHandlers.ofString(StandardCharsets.UTF_8)).statusCode();
    }

    /** 깨진 주소는 보통의 클라이언트가 보내 주지 않아 소켓으로 그대로 보낸다 — 로그인 쿠키를 붙이고 응답 전체를 돌려준다. */
    private String raw(String method, String target, boolean csrfHeader, String contentType, String body) throws Exception {
        String cookies = jar.getCookieStore().getCookies().stream().map(c -> c.getName() + "=" + c.getValue()).collect(Collectors.joining("; "));
        byte[] bytes = body == null ? new byte[0] : body.getBytes(StandardCharsets.UTF_8);
        StringBuilder head = new StringBuilder(method + " " + target + " HTTP/1.1\r\nHost: localhost\r\nConnection: close\r\nCookie: " + cookies + "\r\n");
        if (csrfHeader) {
            head.append("X-XSRF-TOKEN: ").append(cookie("XSRF-TOKEN")).append("\r\n");
        }
        if (contentType != null) {
            head.append("Content-Type: ").append(contentType).append("\r\n");
        }
        if (body != null) {
            head.append("Content-Length: ").append(bytes.length).append("\r\n");
        }
        head.append("\r\n");
        try (Socket s = new Socket("localhost", port)) {
            s.setSoTimeout(10_000);
            OutputStream out = s.getOutputStream();
            out.write(head.toString().getBytes(StandardCharsets.ISO_8859_1));
            out.write(bytes);
            out.flush();
            InputStream in = s.getInputStream();
            ByteArrayOutputStream got = new ByteArrayOutputStream();
            in.transferTo(got);
            return got.toString(StandardCharsets.UTF_8);
        }
    }

    @Test
    void 깨진_질의_값은_500이_아니라_400이고_오류_로그가_없다(CapturedOutput output) throws Exception {
        String[] targets = {
            "/api/posts?page=%zz", // 16진수가 아닌 글자
            "/api/posts/search?q=100%", // 끝에 홀로 남은 %
            "/api/posts/search?q=%ff", // 글자가 되지 않는 바이트
            "/api/posts?page=0&%zz=1", // 이름이 깨짐
            "/api/admin/members?q=%zz", // 권한 확인이 먼저인 주소도 500 은 아니다(회원이라 403 또는 400)
        };
        for (String t : targets) {
            String got = raw("GET", t, false, null, null);
            if (t.startsWith("/api/admin")) {
                assertThat(got).as(t).doesNotStartWith("HTTP/1.1 500");
                continue;
            }
            assertThat(got).as(t).startsWith("HTTP/1.1 400").contains("요청 값이 올바르지 않습니다").doesNotContain("correlationId");
        }
        // 쓰는 요청 — 주소의 질의 값이 깨졌을 때
        String put = raw("PUT", "/api/posts/1/save?x=%zz", true, null, null);
        assertThat(put).startsWith("HTTP/1.1 4").doesNotStartWith("HTTP/1.1 500").doesNotContain("correlationId");
        // CSRF 머리글 없이 보낸 쓰는 요청은 깨진 값이 있어도 500 이 아니다 — 보안 필터에서 먼저 걸려 틀의 기본 400 모양으로 나간다
        String noCsrf = raw("POST", "/api/posts?x=%zz", false, "application/json", "{\"boardId\":1,\"title\":\"t\",\"content\":\"c\"}");
        assertThat(noCsrf).doesNotStartWith("HTTP/1.1 500").doesNotContain("correlationId");
        assertThat(noCsrf).startsWith("HTTP/1.1 4");
        assertThat(posts.count()).isZero();
        // 멀쩡한 값은 전과 같다 — % 로 풀어 쓴 한글 검색어
        assertThat(raw("GET", "/api/posts/search?q=%EC%82%AC%EA%B3%BC", false, null, null)).startsWith("HTTP/1.1 200");
        assertThat(output.getOut()).doesNotContain("처리하지 못한 오류").doesNotContain(" ERROR ");
    }

    @Test
    void 깨진_폼_본문의_PUT_PATCH_DELETE_는_500이_아니고_오류_로그가_없다(CapturedOutput output) throws Exception {
        String form = "application/x-www-form-urlencoded";
        assertThat(json("POST", "/api/posts", "{\"boardId\":1,\"title\":\"t\",\"content\":\"c\"}")).isEqualTo(201);
        long id = posts.findAll().get(0).getId();
        for (String body : new String[] {"a=%zz", "a=100%", "%zz=1"}) {
            // 본문을 쓰지 않는 주소는 폼 본문을 무시하고 전처럼 처리한다
            assertThat(raw("PUT", "/api/posts/" + id + "/save", true, form, body)).as("PUT %s", body).startsWith("HTTP/1.1 200");
            assertThat(raw("DELETE", "/api/posts/" + id + "/save", true, form, body)).as("DELETE %s", body).startsWith("HTTP/1.1 200");
            assertThat(raw("PATCH", "/api/posts/" + id + "/save", true, form, body)).as("PATCH %s", body).startsWith("HTTP/1.1 405");
            // 본문을 받는 주소는 415
            assertThat(raw("PUT", "/api/posts/" + id, true, form, body)).as("PUT 글 %s", body).startsWith("HTTP/1.1 415");
            // CSRF 머리글이 없으면 보안 필터가 본문을 풀지 않고 403
            for (String method : new String[] {"PUT", "PATCH", "DELETE"}) {
                assertThat(raw(method, "/api/posts/" + id + "/save", false, form, body)).as("%s csrf 없음 %s", method, body)
                        .startsWith("HTTP/1.1 403");
            }
        }
        assertThat(posts.count()).isEqualTo(1);
        assertThat(output.getOut()).doesNotContain("처리하지 못한 오류").doesNotContain(" ERROR ");
    }
}
