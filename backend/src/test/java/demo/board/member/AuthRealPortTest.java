package demo.board.member;

import static org.assertj.core.api.Assertions.assertThat;

import demo.board.post.PostRepository;
import java.net.CookieManager;
import java.net.HttpCookie;
import java.net.URI;
import java.net.http.HttpClient;
import java.net.http.HttpRequest;
import java.net.http.HttpResponse;
import java.nio.charset.StandardCharsets;
import org.junit.jupiter.api.BeforeEach;
import org.junit.jupiter.api.Test;
import org.junit.jupiter.api.extension.ExtendWith;
import org.springframework.beans.factory.annotation.Autowired;
import org.springframework.boot.test.context.SpringBootTest;
import org.springframework.boot.test.system.CapturedOutput;
import org.springframework.boot.test.system.OutputCaptureExtension;
import org.springframework.boot.test.web.server.LocalServerPort;
import org.springframework.context.annotation.Import;

/**
 * 실제 포트로 띄워 보는 시험 (#1071). MockMvc 는 서버의 오류 전달(/error)과 쿠키 · 세션 헤더를 거치지 않아
 * 응답 코드 · 쿠키 시험이 실제와 다를 수 있다 — 그런 것은 여기서 본다.
 */
@SpringBootTest(webEnvironment = SpringBootTest.WebEnvironment.RANDOM_PORT)
@Import(demo.boomtest.BoomController.class)
@ExtendWith(OutputCaptureExtension.class)
class AuthRealPortTest {

    @LocalServerPort
    int port;

    @Autowired
    MemberRepository members;

    @Autowired
    PostRepository posts;

    CookieManager jar;
    HttpClient client;

    @BeforeEach
    void 준비() {
        posts.deleteAll();
        members.deleteAll();
        jar = new CookieManager();
        client = HttpClient.newBuilder().cookieHandler(jar).build();
    }

    private record Res(int status, String body) {
    }

    private String url(String path) {
        return "http://localhost:" + port + path;
    }

    private String xsrf() {
        return jar.getCookieStore().getCookies().stream().filter(c -> c.getName().equals("XSRF-TOKEN"))
                .map(HttpCookie::getValue).findFirst().orElse(null);
    }

    private Res send(String method, String path, String contentType, String body) throws Exception {
        HttpRequest.Builder b = HttpRequest.newBuilder(URI.create(url(path))).method(method,
                body == null ? HttpRequest.BodyPublishers.noBody() : HttpRequest.BodyPublishers.ofString(body));
        if (contentType != null) {
            b.header("Content-Type", contentType);
        }
        if (xsrf() != null) {
            b.header("X-XSRF-TOKEN", xsrf());
        }
        HttpResponse<String> r = client.send(b.build(), HttpResponse.BodyHandlers.ofString(StandardCharsets.UTF_8));
        return new Res(r.statusCode(), r.body());
    }

    private Res json(String method, String path, String body) throws Exception {
        return send(method, path, "application/json", body);
    }

    private void 가입_로그인(String id, String nick, String pw) throws Exception {
        json("GET", "/api/auth/me", null); // CSRF 쿠키를 받는다
        assertThat(json("POST", "/api/auth/signup",
                "{\"loginId\":\"" + id + "\",\"nickname\":\"" + nick + "\",\"password\":\"" + pw + "\"}").status()).isEqualTo(201);
        assertThat(json("POST", "/api/auth/login", "{\"loginId\":\"" + id + "\",\"password\":\"" + pw + "\"}").status())
                .isEqualTo(200);
    }

    @Test
    void 로그인과_가입에_JSON_이_아닌_본문을_보내면_401_이_아니라_415() throws Exception {
        json("GET", "/api/auth/me", null);
        for (String path : new String[]{"/api/auth/login", "/api/auth/signup"}) {
            for (String ct : new String[]{"text/plain", "application/xml", "application/x-www-form-urlencoded"}) {
                Res r = send("POST", path, ct, "loginId=abcd&password=x");
                assertThat(r.status()).as(path + " " + ct).isEqualTo(415);
                assertThat(r.body()).contains("JSON");
            }
        }
        assertThat(send("POST", "/api/auth/login", null, "{}").status()).isEqualTo(415);
    }

    @Test
    void 로그인한_뒤_없는_주소는_404_JSON_틀린_방식은_405_JSON() throws Exception {
        가입_로그인("real0001", "실제", "passw0rd1");
        Res none = json("GET", "/api/없는주소", null);
        assertThat(none.status()).isEqualTo(404);
        assertThat(none.body()).contains("\"message\"");
        Res method = json("DELETE", "/api/auth/me", null);
        assertThat(method.status()).isEqualTo(405);
        assertThat(method.body()).contains("\"message\"");
        // 로그인하지 않았다면 없는 주소도 401
        준비();
        assertThat(json("GET", "/api/없는주소", null).status()).isEqualTo(401);
    }

    @Test
    void 예상_밖_오류는_500_고정_문구와_추적_번호만_원인은_로그에(CapturedOutput output) throws Exception {
        가입_로그인("boom0001", "폭발", "passw0rd1");
        Res r = json("GET", "/api/boom", null);
        assertThat(r.status()).isEqualTo(500);
        assertThat(r.body()).contains("correlationId").contains("서버에 문제가 생겼습니다")
                .doesNotContain("SECRET-INTERNAL-DETAIL").doesNotContain("IllegalState").doesNotContain("jdbc");
        String id = r.body().replaceAll(".*\"correlationId\":\"([^\"]+)\".*", "$1");
        assertThat(output.getAll()).contains(id).contains("SECRET-INTERNAL-DETAIL"); // 원인은 로그에
        assertThat(output.getAll().lines()).anyMatch(l -> l.contains(" ERROR ") && l.contains(id)); // 오류 로그로 (#1478)
    }

    @Test
    void 틀이_정한_상태_코드는_500_으로_바뀌지_않는다_406_과_권한_거부_403() throws Exception {
        가입_로그인("keep0001", "상태유지", "passw0rd1");
        HttpRequest accept = HttpRequest.newBuilder(URI.create(url("/api/posts")))
                .header("Accept", "application/xml").GET().build();
        assertThat(client.send(accept, HttpResponse.BodyHandlers.ofString()).statusCode()).isEqualTo(406);
        Res denied = json("GET", "/api/boom/denied", null);
        assertThat(denied.status()).isEqualTo(403);
        assertThat(denied.body()).doesNotContain("SECRET-DENIED-DETAIL");
    }

    @Test
    void 로그아웃_뒤_새로_고침_없이_바로_다시_로그인된다() throws Exception {
        가입_로그인("again001", "재로그인", "passw0rd1");
        assertThat(json("POST", "/api/auth/logout", null).status()).isEqualTo(204);
        // 이 사이에 다른 요청(GET)으로 쿠키를 다시 받지 않는다 — 로그아웃 응답이 준 토큰으로 바로 로그인
        Res again = json("POST", "/api/auth/login", "{\"loginId\":\"again001\",\"password\":\"passw0rd1\"}");
        assertThat(again.status()).isEqualTo(200);
        assertThat(json("GET", "/api/posts", null).status()).isEqualTo(200);
    }

    @Test
    void 로그인에_실패하면_세션_쿠키를_주지_않고_성공하면_준다() throws Exception {
        json("GET", "/api/auth/me", null);
        json("POST", "/api/auth/signup", "{\"loginId\":\"cookie01\",\"nickname\":\"쿠키\",\"password\":\"passw0rd1\"}");
        boolean before = jar.getCookieStore().getCookies().stream().anyMatch(c -> c.getName().equals("JSESSIONID"));
        assertThat(before).isFalse();
        assertThat(json("POST", "/api/auth/login", "{\"loginId\":\"cookie01\",\"password\":\"wrongpw1\"}").status()).isEqualTo(401);
        assertThat(jar.getCookieStore().getCookies().stream().anyMatch(c -> c.getName().equals("JSESSIONID"))).isFalse();
        assertThat(json("POST", "/api/auth/login", "{\"loginId\":\"cookie01\",\"password\":\"passw0rd1\"}").status()).isEqualTo(200);
        HttpCookie session = jar.getCookieStore().getCookies().stream()
                .filter(c -> c.getName().equals("JSESSIONID")).findFirst().orElseThrow();
        assertThat(session.isHttpOnly()).isTrue();
    }
}
