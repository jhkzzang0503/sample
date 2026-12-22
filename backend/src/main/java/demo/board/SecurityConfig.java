package demo.board;

import jakarta.servlet.DispatcherType;
import jakarta.servlet.FilterChain;
import jakarta.servlet.ServletException;
import jakarta.servlet.http.HttpServletRequest;
import jakarta.servlet.http.HttpServletResponse;
import java.io.IOException;
import org.springframework.boot.autoconfigure.condition.ConditionalOnWebApplication;
import org.springframework.context.annotation.Bean;
import org.springframework.context.annotation.Configuration;
import org.springframework.http.HttpMethod;
import org.springframework.http.MediaType;
import org.springframework.security.config.Customizer;
import org.springframework.security.config.annotation.web.builders.HttpSecurity;
import org.springframework.security.config.annotation.web.configurers.AbstractHttpConfigurer;
import org.springframework.security.web.SecurityFilterChain;
import org.springframework.security.web.authentication.www.BasicAuthenticationFilter;
import org.springframework.security.web.csrf.CsrfToken;
import org.springframework.security.web.csrf.CsrfTokenRepository;
import org.springframework.security.web.csrf.CsrfTokenRequestAttributeHandler;
import org.springframework.web.filter.OncePerRequestFilter;

/**
 * 인증은 이 공통 필터 체인 한 곳에서 한다 (SEC-004 · 005 · 006 · 009 · 013 · 014 · #1071).
 * 로그인 없이 여는 경로는 가입(POST /api/auth/signup)과 로그인(POST /api/auth/login)뿐이다.
 * 요청 위조(CSRF)는 쿠키(XSRF-TOKEN) + 헤더(X-XSRF-TOKEN) 방식으로 막는다 — 화면 코드는 api.ts 한 곳에서 헤더를 붙인다.
 */
@Configuration
@ConditionalOnWebApplication(type = ConditionalOnWebApplication.Type.SERVLET)
public class SecurityConfig {

    @Bean
    SecurityFilterChain filterChain(HttpSecurity http, CsrfTokenRepository csrfRepo) throws Exception {
        http
                .csrf(csrf -> csrf
                        .csrfTokenRepository(csrfRepo)
                        .csrfTokenRequestHandler(new CsrfTokenRequestAttributeHandler()))
                .addFilterAfter(new CsrfCookieFilter(csrfRepo), BasicAuthenticationFilter.class)
                .formLogin(AbstractHttpConfigurer::disable)
                .httpBasic(AbstractHttpConfigurer::disable)
                .logout(AbstractHttpConfigurer::disable)
                .requestCache(rc -> rc.disable())
                .authorizeHttpRequests(a -> a
                        // 오류 전달(ERROR dispatch)은 이미 인증을 거친 요청의 오류를 그대로 보여 주기 위한 것 — /error 직접 요청은 여전히 로그인이 필요하다
                        .dispatcherTypeMatchers(DispatcherType.ERROR).permitAll()
                        .requestMatchers(HttpMethod.POST, "/api/auth/signup", "/api/auth/login").permitAll()
                        .anyRequest().authenticated())
                .exceptionHandling(e -> e
                        .authenticationEntryPoint((req, res, ex) ->
                                json(res, HttpServletResponse.SC_UNAUTHORIZED, "로그인이 필요합니다"))
                        .accessDeniedHandler((req, res, ex) ->
                                json(res, HttpServletResponse.SC_FORBIDDEN, "요청을 확인할 수 없습니다. 새로 고친 뒤 다시 시도하세요")))
                .headers(Customizer.withDefaults());
        return http.build();
    }

    private static void json(HttpServletResponse res, int status, String message) throws IOException {
        res.setStatus(status);
        res.setContentType(MediaType.APPLICATION_JSON_VALUE + ";charset=UTF-8");
        res.getWriter().write("{\"message\":\"" + message + "\"}");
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
