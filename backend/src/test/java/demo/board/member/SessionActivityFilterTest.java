package demo.board.member;

import static org.assertj.core.api.Assertions.assertThat;

import jakarta.servlet.FilterChain;
import java.time.Duration;
import org.junit.jupiter.api.Test;
import org.springframework.mock.web.MockFilterChain;
import org.springframework.mock.web.MockHttpServletRequest;
import org.springframework.mock.web.MockHttpServletResponse;
import org.springframework.mock.web.MockHttpSession;

/** 30초 알림 확인이 로그인 만료를 늘리지 않는다 (#1120). */
class SessionActivityFilterTest {

    final SessionActivityFilter filter = new SessionActivityFilter(Duration.ofMinutes(30));

    private MockHttpSession 세션(long 사람이_마지막으로_한_때) {
        MockHttpSession s = new MockHttpSession();
        s.setAttribute(SessionActivityFilter.LAST_HUMAN, 사람이_마지막으로_한_때);
        return s;
    }

    private void 요청(MockHttpSession s, String method, String uri, boolean poll) throws Exception {
        MockHttpServletRequest req = new MockHttpServletRequest(method, uri);
        req.setSession(s);
        if (poll) {
            req.addHeader(SessionActivityFilter.POLL_HEADER, "poll");
        }
        FilterChain chain = new MockFilterChain();
        filter.doFilter(req, new MockHttpServletResponse(), chain);
    }

    private static long 분_전(int m) {
        return System.currentTimeMillis() - Duration.ofMinutes(m).toMillis();
    }

    @Test
    void 확인_요청은_사람이_마지막으로_한_때를_고치지_않는다() throws Exception {
        long t = 분_전(10);
        MockHttpSession s = 세션(t);
        요청(s, "GET", "/api/alerts/count", true);
        요청(s, "GET", "/api/alerts", true);
        assertThat(s.getAttribute(SessionActivityFilter.LAST_HUMAN)).isEqualTo(t);
        assertThat(s.isInvalid()).isFalse();
    }

    @Test
    void 홈의_새_글_확인도_때를_고치지_않고_그_주소의_GET만이다() throws Exception {
        long t = 분_전(10);
        MockHttpSession s = 세션(t);
        요청(s, "GET", "/api/home/new", true);
        assertThat(s.getAttribute(SessionActivityFilter.LAST_HUMAN)).isEqualTo(t);
        for (String[] r : new String[][] {{"GET", "/api/home/posts"}, {"GET", "/api/home"}, {"GET", "/api/home/newer"}, {"POST", "/api/home/new"}}) {
            MockHttpSession human = 세션(t);
            요청(human, r[0], r[1], true);
            assertThat((Long) human.getAttribute(SessionActivityFilter.LAST_HUMAN)).as(r[0] + " " + r[1]).isGreaterThan(t);
        }
    }

    @Test
    void 사람이_누른_요청은_때를_새로_적는다() throws Exception {
        MockHttpSession s = 세션(분_전(10));
        요청(s, "GET", "/api/alerts/count", false); // 화면을 열 때의 확인은 사람 요청
        assertThat((Long) s.getAttribute(SessionActivityFilter.LAST_HUMAN)).isGreaterThan(분_전(1));
    }

    @Test
    void 만료_시간을_넘기면_확인_요청이_세션을_끝낸다() throws Exception {
        MockHttpSession s = 세션(분_전(31));
        요청(s, "GET", "/api/alerts/count", true);
        assertThat(s.isInvalid()).isTrue();
    }

    @Test
    void 만료를_넘기면_사람_요청이든_다른_주소든_먼저_세션을_끝낸다() throws Exception {
        for (String[] r : new String[][] {{"GET", "/api/posts"}, {"POST", "/api/alerts/1/read"}, {"GET", "/api/auth/me"}, {"POST", "/api/auth/login"}}) {
            MockHttpSession s = 세션(분_전(31));
            요청(s, r[0], r[1], true);
            assertThat(s.isInvalid()).as(r[0] + " " + r[1]).isTrue();
        }
    }

    @Test
    void 만료_안이면_확인_머리글이_있어도_다른_주소나_쓰기_요청은_사람_요청이다() throws Exception {
        MockHttpSession s = 세션(분_전(10));
        요청(s, "GET", "/api/posts", true);
        assertThat((Long) s.getAttribute(SessionActivityFilter.LAST_HUMAN)).isGreaterThan(분_전(1));
        MockHttpSession w = 세션(분_전(10));
        요청(w, "POST", "/api/alerts/1/read", true);
        assertThat((Long) w.getAttribute(SessionActivityFilter.LAST_HUMAN)).isGreaterThan(분_전(1));
    }

    @Test
    void 사진_요청은_사람_시각을_늘리지_않지만_만료를_넘기면_세션을_끝낸다() throws Exception {
        long t = 분_전(10);
        MockHttpSession s = 세션(t);
        요청(s, "GET", "/api/images/abc.png", false);
        assertThat(s.getAttribute(SessionActivityFilter.LAST_HUMAN)).isEqualTo(t);
        MockHttpSession old = 세션(분_전(31));
        요청(old, "GET", "/api/images/abc.png", false);
        assertThat(old.isInvalid()).isTrue();
    }

    @Test
    void 때가_없는_세션은_지금으로_적고_세션이_없는_요청은_세션을_만들지_않는다() throws Exception {
        MockHttpSession s = new MockHttpSession();
        요청(s, "GET", "/api/alerts/count", true);
        assertThat(s.isInvalid()).isFalse();
        assertThat(s.getAttribute(SessionActivityFilter.LAST_HUMAN)).isNotNull();
        MockHttpServletRequest req = new MockHttpServletRequest("GET", "/api/alerts/count");
        filter.doFilter(req, new MockHttpServletResponse(), new MockFilterChain());
        assertThat(req.getSession(false)).isNull();
    }
}
