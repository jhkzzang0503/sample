package demo.board;

import static org.springframework.security.test.web.servlet.request.SecurityMockMvcRequestPostProcessors.authentication;
import static org.springframework.security.test.web.servlet.request.SecurityMockMvcRequestPostProcessors.csrf;
import static org.springframework.security.test.web.servlet.setup.SecurityMockMvcConfigurers.springSecurity;
import static org.springframework.test.web.servlet.request.MockMvcRequestBuilders.get;

import java.util.List;
import org.springframework.security.authentication.UsernamePasswordAuthenticationToken;
import org.springframework.security.core.authority.SimpleGrantedAuthority;
import org.springframework.test.web.servlet.MockMvc;
import org.springframework.test.web.servlet.setup.MockMvcBuilders;
import org.springframework.web.context.WebApplicationContext;

/** 시험에서 로그인한 회원으로 요청하는 MockMvc (#1071). 인증 · CSRF 자체는 AuthControllerTest 가 시험한다. */
final class TestAuth {

    private TestAuth() {
    }

    static MockMvc loggedIn(WebApplicationContext context, MemberPrincipal who) {
        return MockMvcBuilders.webAppContextSetup(context).apply(springSecurity())
                .defaultRequest(get("/")
                        .with(authentication(UsernamePasswordAuthenticationToken.authenticated(
                                who, null, List.of(new SimpleGrantedAuthority("ROLE_USER")))))
                        .with(csrf()))
                .build();
    }
}
