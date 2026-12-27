package demo.board.member;

import jakarta.servlet.FilterChain;
import jakarta.servlet.ServletException;
import jakarta.servlet.http.HttpServletRequest;
import jakarta.servlet.http.HttpServletResponse;
import jakarta.servlet.http.HttpSession;
import java.io.IOException;
import java.time.Duration;
import java.util.Set;
import org.springframework.beans.factory.annotation.Value;
import org.springframework.boot.autoconfigure.condition.ConditionalOnWebApplication;
import org.springframework.core.Ordered;
import org.springframework.stereotype.Component;
import org.springframework.web.filter.OncePerRequestFilter;

/**
 * 로그인 만료(30분)를 「사람이 한 마지막 요청」 기준으로 지킨다 (#1120).
 * 서버 세션은 어떤 요청이든 닿으면 만료가 밀린다 — 30초마다 도는 알림 확인 · 저절로 뜨는 사진이 로그인을 영원히 잇지 않게,
 * 「사람이 한 마지막 요청의 시각」을 세션에 따로 적어 둔다.
 * - 스스로 가는 요청(X-Background: poll 을 단 알림 두 주소 · 홈 새 글 확인(#1123)의 GET · 사진 GET)은 그 시각을 고치지 않는다.
 * - 그 시각에서 만료 시간이 지났으면 요청이 어떤 종류든(사람 요청이어도) 먼저 세션을 끝낸다 — 그 뒤는 평소처럼 401 이고,
 *   로그인 요청은 새 세션으로 그대로 성공한다. 서버 세션은 확인 요청이 계속 닿아 살아 있을 수 있어서 이 필터가 끝낸다.
 * 보안 필터보다 먼저 돈다 — 끝낸 세션으로는 로그인 상태가 읽히지 않는다.
 * 만료 시간은 서버 세션 만료 설정(server.servlet.session.timeout)을 그대로 쓴다.
 */
@Component
@ConditionalOnWebApplication(type = ConditionalOnWebApplication.Type.SERVLET)
public class SessionActivityFilter extends OncePerRequestFilter implements Ordered {

    static final String LAST_HUMAN = "lastHumanRequestAt";
    static final String POLL_HEADER = "X-Background";
    private static final Set<String> POLL_PATHS = Set.of("/api/alerts", "/api/alerts/count", "/api/home/new");

    private final long timeoutMillis;

    public SessionActivityFilter(@Value("${server.servlet.session.timeout:30m}") Duration timeout) {
        this.timeoutMillis = timeout.toMillis();
    }

    /** 화면이 스스로 보내는 요청인가 — 알림 · 새 글 확인(머리글 + 정해 둔 주소의 GET) · 사진 GET(스스로 뜬 사진일 수 있다). */
    private static boolean selfSent(HttpServletRequest request) {
        if (!"GET".equals(request.getMethod())) {
            return false;
        }
        String uri = request.getRequestURI();
        return uri.startsWith("/api/images/")
                || ("poll".equals(request.getHeader(POLL_HEADER)) && POLL_PATHS.contains(uri));
    }

    @Override
    public int getOrder() {
        return -150; // 보안 필터 체인(-100) 앞
    }

    @Override
    protected void doFilterInternal(HttpServletRequest request, HttpServletResponse response, FilterChain chain)
            throws ServletException, IOException {
        HttpSession session = request.getSession(false);
        if (session != null) {
            try {
                long now = System.currentTimeMillis();
                Object last = session.getAttribute(LAST_HUMAN);
                if (last instanceof Long l && now - l > timeoutMillis) {
                    session.invalidate(); // 사람이 만료 시간 넘게 없었다 — 어떤 요청이든 이 세션으로는 로그인 상태가 아니다
                } else if (!selfSent(request) || !(last instanceof Long)) {
                    session.setAttribute(LAST_HUMAN, now);
                }
            } catch (IllegalStateException e) {
                // 그 사이 세션이 끝났다 — 평소처럼 로그인 없는 요청으로 이어진다
            }
        }
        chain.doFilter(request, response);
    }
}
