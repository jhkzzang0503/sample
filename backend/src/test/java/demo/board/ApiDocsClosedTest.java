package demo.board;

import static org.springframework.security.test.web.servlet.setup.SecurityMockMvcConfigurers.springSecurity;
import static org.springframework.test.web.servlet.request.MockMvcRequestBuilders.get;
import static org.springframework.test.web.servlet.result.MockMvcResultMatchers.status;

import demo.board.member.MemberPrincipal;
import org.junit.jupiter.api.BeforeEach;
import org.junit.jupiter.api.Test;
import org.springframework.beans.factory.annotation.Autowired;
import org.springframework.boot.test.context.SpringBootTest;
import org.springframework.test.web.servlet.MockMvc;
import org.springframework.test.web.servlet.setup.MockMvcBuilders;
import org.springframework.web.context.WebApplicationContext;

/** 기본 설정(운영)에서는 API 문서 주소가 열리지 않는다 (#1258). */
@SpringBootTest
class ApiDocsClosedTest {

    private static final String[] URLS = {"/v3/api-docs", "/v3/api-docs.yaml", "/swagger-ui.html", "/swagger-ui/index.html"};

    @Autowired
    WebApplicationContext context;

    MockMvc anonymous;

    @BeforeEach
    void 준비() {
        anonymous = MockMvcBuilders.webAppContextSetup(context).apply(springSecurity()).build();
    }

    @Test
    void 로그인하지_않으면_401() throws Exception {
        for (String url : URLS) {
            anonymous.perform(get(url)).andExpect(status().isUnauthorized());
        }
    }

    @Test
    void 로그인해도_주소가_없다() throws Exception {
        MockMvc member = TestAuth.loggedIn(context, new MemberPrincipal(1L, "user0001", "시험"));
        for (String url : URLS) {
            member.perform(get(url)).andExpect(status().isNotFound());
        }
    }
}
