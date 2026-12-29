package demo.board;

import static org.assertj.core.api.Assertions.assertThat;
import static org.springframework.security.test.web.servlet.request.SecurityMockMvcRequestPostProcessors.csrf;
import static org.springframework.security.test.web.servlet.setup.SecurityMockMvcConfigurers.springSecurity;
import static org.springframework.test.web.servlet.request.MockMvcRequestBuilders.request;

import demo.board.admin.AdminBoardController;
import demo.board.member.MemberPrincipal;
import java.nio.charset.StandardCharsets;
import java.util.ArrayList;
import java.util.List;
import java.util.Set;
import org.junit.jupiter.api.Test;
import org.springframework.beans.factory.annotation.Autowired;
import org.springframework.beans.factory.annotation.Qualifier;
import org.springframework.boot.test.context.SpringBootTest;
import org.springframework.http.HttpMethod;
import org.springframework.mock.web.MockHttpServletRequest;
import org.springframework.mock.web.MockHttpServletResponse;
import org.springframework.test.web.servlet.MockMvc;
import org.springframework.test.web.servlet.setup.MockMvcBuilders;
import org.springframework.web.context.WebApplicationContext;
import org.springframework.web.servlet.mvc.method.annotation.RequestMappingHandlerMapping;
import org.springframework.web.util.ServletRequestPathUtils;

/**
 * 등록된 모든 주소의 접근 거부 (#1286 · SEC-004 · 007 · 008). 주소를 손으로 적지 않고 틀에 등록된 것을 꺼내 본다 —
 * 새 주소가 로그인 없이 열리면 실패한다. 열어야 하는 주소라면 아래 「열린_주소」에 이름을 적는다.
 * CSRF 토큰을 붙여 보내므로 401 · 403 이 요청 위조 거절 때문이 아니다.
 */
@SpringBootTest
class RouteAuthTest {

    /** 로그인 없이 여는 주소 — 여기 적힌 것만 열려 있다. */
    private static final Set<String> 열린_주소 = Set.of("POST /api/auth/signup", "POST /api/auth/login");

    @Autowired WebApplicationContext context;
    @Autowired @Qualifier("requestMappingHandlerMapping") RequestMappingHandlerMapping mapping;

    private record Route(String method, String pattern, String url, Class<?> controller) {
        String name() {
            return method + " " + pattern;
        }
    }

    /** 경로의 {값} 자리에 넣어 보는 값 — 자리에 형식(정규식)이 붙어 있으면 맞는 것을 고른다. */
    private static final List<String> 넣을_값 = List.of("1", "0".repeat(32) + ".png");

    /** {이름} · {이름:정규식} 자리를 채운다 — 정규식 안의 중괄호는 짝을 세어 넘어간다. */
    private static String 채운(String pattern) {
        StringBuilder out = new StringBuilder();
        for (int i = 0; i < pattern.length(); i++) {
            if (pattern.charAt(i) != '{') {
                out.append(pattern.charAt(i));
                continue;
            }
            int end = i;
            for (int depth = 0; end < pattern.length(); end++) {
                depth += pattern.charAt(end) == '{' ? 1 : pattern.charAt(end) == '}' ? -1 : 0;
                if (depth == 0) {
                    break;
                }
            }
            String inner = pattern.substring(i + 1, end);
            int colon = inner.indexOf(':');
            out.append(colon < 0 ? "1" : 넣을_값.stream().filter(v -> v.matches(inner.substring(colon + 1))).findFirst()
                    .orElseThrow(() -> new AssertionError("이 주소 자리에 맞는 값을 「넣을_값」에 더하세요: " + pattern)));
            i = end;
        }
        return out.toString();
    }

    /** 등록된 주소 전부 — 방식을 정하지 않은 것은 GET 으로 본다. */
    private List<Route> 주소들() throws Exception {
        List<Route> out = new ArrayList<>();
        for (var e : mapping.getHandlerMethods().entrySet()) {
            var methods = e.getKey().getMethodsCondition().getMethods().stream().map(Enum::name).toList();
            for (String method : methods.isEmpty() ? List.of("GET") : methods) {
                for (String pattern : e.getKey().getPatternValues()) {
                    out.add(new Route(method, pattern, 채운(pattern), e.getValue().getBeanType()));
                }
            }
        }
        // 아무것도 안 보고 통과하지 않게 — 지금 있는 수보다 크게 줄면 실패한다
        assertThat(out).as("꺼낸 주소").hasSizeGreaterThanOrEqualTo(40);
        assertThat(out.stream().filter(r -> r.pattern().startsWith("/api/admin/")).count()).as("꺼낸 관리자 주소").isGreaterThanOrEqualTo(8);
        return out;
    }

    @Test
    void 로그인_없이는_정한_주소를_빼고_모두_401이다() throws Exception {
        MockMvc mvc = MockMvcBuilders.webAppContextSetup(context).apply(springSecurity()).build();
        List<Route> routes = 주소들();
        assertThat(routes).extracting(Route::name).as("열린 주소 목록의 이름이 실제로 있다").containsAll(열린_주소);
        List<String> wrong = new ArrayList<>();
        for (Route r : routes) {
            MockHttpServletRequest probe = new MockHttpServletRequest(r.method(), r.url());
            ServletRequestPathUtils.parseAndCache(probe);
            assertThat(mapping.getHandler(probe)).as("채운 주소가 실제로 있는 주소다 — " + r.url()).isNotNull();
            MockHttpServletResponse res = mvc.perform(request(HttpMethod.valueOf(r.method()), r.url()).with(csrf())).andReturn().getResponse();
            boolean refused = res.getStatus() == 401 && res.getContentAsString(StandardCharsets.UTF_8).contains("로그인이 필요합니다");
            if (refused == 열린_주소.contains(r.name())) {
                wrong.add(r.name() + " → " + res.getStatus());
            }
        }
        assertThat(wrong).as("로그인 없이 열렸거나(401 이 아님) 열어야 하는데 막힌 주소").isEmpty();
    }

    @Test
    void 일반_회원은_모든_관리자_주소에서_403이다() throws Exception {
        MockMvc 회원 = TestAuth.loggedIn(context, new MemberPrincipal(999_999L, "normal99", "일반"));
        List<String> wrong = new ArrayList<>();
        for (Route r : 주소들()) {
            // 관리자 컨트롤러의 주소는 모두 /api/admin/ 아래 — 공통 설정의 보호를 받는 자리다
            if (r.controller().getSimpleName().startsWith("Admin")) {
                assertThat(r.pattern()).as(r.name()).startsWith("/api/admin/");
            }
            if (!r.pattern().startsWith("/api/admin/")) {
                continue;
            }
            MockHttpServletResponse res = 회원.perform(request(HttpMethod.valueOf(r.method()), r.url())).andReturn().getResponse();
            if (res.getStatus() != 403 || !res.getContentAsString(StandardCharsets.UTF_8).contains(AdminBoardController.ADMIN_ONLY)) {
                wrong.add(r.name() + " → " + res.getStatus());
            }
        }
        assertThat(wrong).isEmpty();
    }
}
