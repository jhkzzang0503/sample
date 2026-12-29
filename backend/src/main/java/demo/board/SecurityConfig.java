package demo.board;

import demo.board.admin.AdminBoardController;
import demo.board.member.MemberPrincipal;
import demo.board.member.MemberRepository;
import jakarta.servlet.DispatcherType;
import jakarta.servlet.FilterChain;
import jakarta.servlet.ServletException;
import jakarta.servlet.http.HttpServletRequest;
import jakarta.servlet.http.HttpServletResponse;
import java.io.IOException;
import org.springframework.boot.autoconfigure.condition.ConditionalOnWebApplication;
import org.springframework.context.annotation.Bean;
import org.springframework.context.annotation.Configuration;
import org.springframework.context.annotation.Profile;
import org.springframework.core.annotation.Order;
import org.springframework.http.HttpMethod;
import org.springframework.http.MediaType;
import org.springframework.security.config.Customizer;
import org.springframework.security.config.annotation.web.builders.HttpSecurity;
import org.springframework.security.config.annotation.web.configurers.AbstractHttpConfigurer;
import org.springframework.security.web.SecurityFilterChain;
import org.springframework.security.web.authentication.www.BasicAuthenticationFilter;
import org.springframework.security.core.Authentication;
import org.springframework.security.core.context.SecurityContextHolder;
import org.springframework.security.web.context.SecurityContextHolderFilter;
import org.springframework.security.web.csrf.CsrfException;
import org.springframework.security.web.csrf.CsrfToken;
import org.springframework.security.web.csrf.CsrfTokenRepository;
import org.springframework.security.web.csrf.CsrfTokenRequestAttributeHandler;
import org.springframework.web.filter.OncePerRequestFilter;

/**
 * 인증은 이 공통 필터 체인 한 곳에서 한다 (SEC-004 · 005 · 006 · 009 · 013 · 014 · #1071).
 * 로그인 없이 여는 경로는 가입(POST /api/auth/signup)과 로그인(POST /api/auth/login)뿐이다.
 * 예외는 개발 설정(dev)의 API 문서 주소 하나다(apiDocsChain · #1258) — 기본 설정에는 없다.
 * 요청 위조(CSRF)는 쿠키(XSRF-TOKEN) + 헤더(X-XSRF-TOKEN) 방식으로 막는다 — 화면 코드는 api/http.ts 한 곳에서 헤더를 붙인다.
 */
@Configuration
@ConditionalOnWebApplication(type = ConditionalOnWebApplication.Type.SERVLET)
public class SecurityConfig {

    @Bean
    SecurityFilterChain filterChain(HttpSecurity http, CsrfTokenRepository csrfRepo, MemberRepository members) throws Exception {
        http
                .csrf(csrf -> csrf
                        .csrfTokenRepository(csrfRepo)
                        .csrfTokenRequestHandler(new CsrfTokenRequestAttributeHandler()))
                .addFilterAfter(new CsrfCookieFilter(csrfRepo), BasicAuthenticationFilter.class)
                // 로그인 상태를 읽은 바로 뒤 · 권한 확인 앞 — 정지된 회원은 이미 로그인한 세션이어도 여기서 막힌다 (#1128)
                .addFilterAfter(new SuspendedFilter(members), SecurityContextHolderFilter.class)
                .formLogin(AbstractHttpConfigurer::disable)
                .httpBasic(AbstractHttpConfigurer::disable)
                .logout(AbstractHttpConfigurer::disable)
                .requestCache(rc -> rc.disable())
                .authorizeHttpRequests(a -> a
                        // 오류 전달(ERROR dispatch)은 이미 인증을 거친 요청의 오류를 그대로 보여 주기 위한 것 — /error 직접 요청은 여전히 로그인이 필요하다
                        .dispatcherTypeMatchers(DispatcherType.ERROR).permitAll()
                        .requestMatchers(HttpMethod.POST, "/api/auth/signup", "/api/auth/login").permitAll()
                        // 관리자 주소는 컨트롤러의 확인에 더해 여기서도 관리자만 — 메서드 확인이 빠진 주소가 생겨도 열리지 않는다 (SEC-007 · 008 · #1128)
                        .requestMatchers("/api/admin/**").hasRole("ADMIN")
                        .anyRequest().authenticated())
                .exceptionHandling(e -> e
                        .authenticationEntryPoint((req, res, ex) ->
                                json(res, HttpServletResponse.SC_UNAUTHORIZED, "로그인이 필요합니다"))
                        .accessDeniedHandler((req, res, ex) ->
                                json(res, HttpServletResponse.SC_FORBIDDEN, !(ex instanceof CsrfException) && req.getRequestURI().startsWith("/api/admin")
                                        ? AdminBoardController.ADMIN_ONLY
                                        : "요청을 확인할 수 없습니다. 새로 고친 뒤 다시 시도하세요")))
                .headers(Customizer.withDefaults());
        return http.build();
    }

    /** 개발 설정(dev)에서만 — API 문서 화면을 로그인 없이 연다. 그 밖의 주소는 위 체인 그대로다. */
    @Bean
    @Profile("dev")
    @Order(1)
    SecurityFilterChain apiDocsChain(HttpSecurity http) throws Exception {
        http
                .securityMatcher("/swagger-ui.html", "/swagger-ui/**", "/v3/api-docs", "/v3/api-docs/**", "/v3/api-docs.yaml")
                .authorizeHttpRequests(a -> a.anyRequest().permitAll());
        return http.build();
    }

    private static void json(HttpServletResponse res, int status, String message) throws IOException {
        res.setStatus(status);
        res.setContentType(MediaType.APPLICATION_JSON_VALUE + ";charset=UTF-8");
        res.getWriter().write("{\"message\":\"" + message + "\"}");
    }

    /**
     * 이용 정지된 회원의 요청을 막는다 (#1128) — 로그인한 요청마다 회원의 정지 여부를 한 번 확인한다(기본 키로 칸 하나).
     * 정지면 세션을 끝내고 401 로 답한다 — 화면은 로그인 화면으로 옮겨 가고, 로그인은 정지 안내로 막힌다.
     * 로그인 없는 요청 · 가입 · 로그인은 그대로 지나간다.
     */
    static class SuspendedFilter extends OncePerRequestFilter {
        static final String MESSAGE = "이용이 정지된 계정입니다";

        private final MemberRepository members;

        SuspendedFilter(MemberRepository members) {
            this.members = members;
        }

        @Override
        protected void doFilterInternal(HttpServletRequest request, HttpServletResponse response, FilterChain chain)
                throws ServletException, IOException {
            Authentication auth = SecurityContextHolder.getContext().getAuthentication();
            if (auth != null && auth.isAuthenticated() && auth.getPrincipal() instanceof MemberPrincipal me
                    && members.suspendedOf(me.id()).orElse(false)) {
                var session = request.getSession(false);
                if (session != null) {
                    try {
                        session.invalidate();
                    } catch (IllegalStateException e) {
                        // 그 사이 세션이 끝났다 — 같은 결과
                    }
                }
                SecurityContextHolder.clearContext();
                json(response, HttpServletResponse.SC_UNAUTHORIZED, MESSAGE);
                return;
            }
            chain.doFilter(request, response);
        }
    }

    /** 요청에 CSRF 쿠키가 없으면 내려보낸다 — 로그인 전 화면도 첫 응답(401 이어도)에서 토큰을 받는다. */
    static class CsrfCookieFilter extends OncePerRequestFilter {
        private final CsrfTokenRepository repo;

        CsrfCookieFilter(CsrfTokenRepository repo) {
            this.repo = repo;
        }

        @Override
        protected void doFilterInternal(HttpServletRequest request, HttpServletResponse response, FilterChain chain)
                throws ServletException, IOException {
            CsrfToken token = (CsrfToken) request.getAttribute(CsrfToken.class.getName());
            if (token != null && repo.loadToken(request) == null) {
                repo.saveToken(repo.generateToken(request), request, response);
            }
            chain.doFilter(request, response);
        }
    }
}
