package demo.board;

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
 * 30초마다 도는 알림 확인이 로그인 만료(30분)를 늘리지 않게 한다 (#1120).
 * 서버 세션은 어떤 요청이든 닿으면 만료가 밀린다 — 그래서 「사람이 한 마지막 요청의 시각」을 세션에 따로 적어 두고,
 * 화면이 스스로 보내는 확인 요청(X-Background: poll · 알림 두 주소의 GET 만)은 그 시각을 고치지 않는다.
 * 사람의 마지막 요청 뒤 만료 시간이 지났으면 그 확인 요청에서 세션을 끝내고 평소처럼 401 이 나간다.
 * 보안 필터보다 먼저 돈다 — 끝낸 세션으로는 로그인 상태가 읽히지 않는다.
 */
@Component
@ConditionalOnWebApplication(type = ConditionalOnWebApplication.Type.SERVLET)
public class SessionActivityFilter extends OncePerRequestFilter implements Ordered {

    static final String LAST_HUMAN = "lastHumanRequestAt";
    static final String POLL_HEADER = "X-Background";
    private static final Set<String> POLL_PATHS = Set.of("/api/alerts", "/api/alerts/count");

    private final long timeoutMillis;

    public SessionActivityFilter(@Value("${server.servlet.session.timeout:30m}") Duration timeout) {
        this.timeoutMillis = timeout.toMillis();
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
                boolean poll = "poll".equals(request.getHeader(POLL_HEADER)) && "GET".equals(request.getMethod())
                        && POLL_PATHS.contains(request.getRequestURI());
                if (!poll || !(last instanceof Long)) {
                    session.setAttribute(LAST_HUMAN, now);
                } else if (now - (Long) last > timeoutMillis) {
                    session.invalidate();
                }
            } catch (IllegalStateException e) {
                // 그 사이 세션이 끝났다 — 평소처럼 로그인 없는 요청으로 이어진다
            }
        }
        chain.doFilter(request, response);
    }
}
