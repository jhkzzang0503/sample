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
import org.springframework.beans.factory.annotation.Autowired;
import org.springframework.boot.test.context.SpringBootTest;
import org.springframework.boot.test.web.server.LocalServerPort;

/**
 * 실제 포트로 띄워 본 로그인 만료 (#1120) — 사람이 없는 동안 알림 확인이 계속 돌아도 만료 시간이 지나면 401 이고,
 * 확인이 멈춘 뒤의 사람 요청도 401 이며, 만료된 쿠키를 든 로그인 요청은 새 세션으로 성공한다. 만료 시간은 시험 쪽 설정(server.servlet.session.timeout=3s)으로 줄인다 — 서버 세션 자체는 1분 밑으로 줄지 않으므로 이 필터가 끝낸다.
 */
@SpringBootTest(webEnvironment = SpringBootTest.WebEnvironment.RANDOM_PORT, properties = "server.servlet.session.timeout=3s")
class SessionExpiryRealPortTest {

    @LocalServerPort
    int port;

    @Autowired MemberRepository members;
    @Autowired PostRepository posts;

    CookieManager jar;
    HttpClient client;

    @BeforeEach
    void 준비() throws Exception {
        posts.deleteAll();
        members.deleteAll();
        jar = new CookieManager();
        client = HttpClient.newBuilder().cookieHandler(jar).build();
        send("GET", "/api/auth/me", null, false); // CSRF 쿠키
        assertThat(send("POST", "/api/auth/signup", "{\"loginId\":\"expire01\",\"nickname\":\"만료\",\"password\":\"Passw0rd!x1\"}", false)).isEqualTo(201);
        assertThat(로그인()).isEqualTo(200);
    }

    private int 로그인() throws Exception {
        return send("POST", "/api/auth/login", "{\"loginId\":\"expire01\",\"password\":\"Passw0rd!x1\"}", false);
    }

    private int send(String method, String path, String body, boolean poll) throws Exception {
        HttpRequest.Builder b = HttpRequest.newBuilder(URI.create("http://localhost:" + port + path)).method(method,
                body == null ? HttpRequest.BodyPublishers.noBody() : HttpRequest.BodyPublishers.ofString(body));
        if (body != null) {
            b.header("Content-Type", "application/json");
        }
        jar.getCookieStore().getCookies().stream().filter(c -> c.getName().equals("XSRF-TOKEN")).map(HttpCookie::getValue)
                .findFirst().ifPresent(t -> b.header("X-XSRF-TOKEN", t));
        if (poll) {
            b.header("X-Background", "poll");
        }
        return client.send(b.build(), HttpResponse.BodyHandlers.ofString(StandardCharsets.UTF_8)).statusCode();
    }

    @Test
    void 확인이_계속_돌아도_사람이_없으면_만료_시간_뒤_401_이_나간다() throws Exception {
        assertThat(send("GET", "/api/alerts/count", null, true)).isEqualTo(200);
        long until = System.currentTimeMillis() + 6000;
        int last = 200;
        while (System.currentTimeMillis() < until && last == 200) {
            Thread.sleep(500);
            last = send("GET", "/api/alerts/count", null, true); // 서버 세션은 이 요청이 닿을 때마다 만료가 밀린다 — 그래도 끝나야 한다
        }
        assertThat(last).isEqualTo(401);
        assertThat(send("GET", "/api/auth/me", null, false)).isEqualTo(401); // 이어서 사람이 눌러도 되살아나지 않는다
    }

    @Test
    void 확인이_멈춘_뒤_만료_시간이_지나면_사람_요청도_401_이고_로그인은_새_세션으로_성공한다() throws Exception {
        assertThat(send("GET", "/api/alerts/count", null, true)).isEqualTo(200);
        Thread.sleep(4000);
        assertThat(send("GET", "/api/auth/me", null, false)).isEqualTo(401);
        assertThat(로그인()).isEqualTo(200);
        assertThat(send("GET", "/api/auth/me", null, false)).isEqualTo(200);
    }

    @Test
    void 만료_안에_사람이_누르면_만료가_다시_시작된다() throws Exception {
        for (int i = 0; i < 3; i++) {
            Thread.sleep(1500);
            assertThat(send("GET", "/api/auth/me", null, false)).isEqualTo(200); // 4.5초 동안 1.5초마다 — 3초 만료를 넘지 않는다
        }
    }
}
