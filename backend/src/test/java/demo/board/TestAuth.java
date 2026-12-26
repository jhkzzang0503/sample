package demo.board;

import static org.springframework.security.test.web.servlet.request.SecurityMockMvcRequestPostProcessors.authentication;
import static org.springframework.security.test.web.servlet.request.SecurityMockMvcRequestPostProcessors.csrf;
import static org.springframework.security.test.web.servlet.setup.SecurityMockMvcConfigurers.springSecurity;
import static org.springframework.test.web.servlet.request.MockMvcRequestBuilders.get;

import demo.board.member.MemberPrincipal;
import java.util.List;
import org.springframework.security.authentication.UsernamePasswordAuthenticationToken;
import org.springframework.security.core.authority.SimpleGrantedAuthority;
import org.springframework.test.web.servlet.MockMvc;
import org.springframework.test.web.servlet.setup.MockMvcBuilders;
import org.springframework.web.context.WebApplicationContext;

/** 시험에서 로그인한 회원으로 요청하는 MockMvc (#1071). 인증 · CSRF 자체는 AuthControllerTest 가 시험한다. */
public final class TestAuth {

    private TestAuth() {
    }

    public static MockMvc loggedIn(WebApplicationContext context, MemberPrincipal who) {
        return loggedIn(context, who, "ROLE_USER");
    }

    /** 역할을 정해서 로그인한 것으로 요청한다 (예: ROLE_ADMIN — 역할을 주는 방법은 이 시험의 관심 밖). */
    public static MockMvc loggedIn(WebApplicationContext context, MemberPrincipal who, String role) {
        return MockMvcBuilders.webAppContextSetup(context).apply(springSecurity())
                .defaultRequest(get("/")
                        .with(authentication(UsernamePasswordAuthenticationToken.authenticated(
                                who, null, List.of(new SimpleGrantedAuthority(role)))))
                        .with(csrf()))
                .build();
    }
}
