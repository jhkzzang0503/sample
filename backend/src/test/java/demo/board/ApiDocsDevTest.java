package demo.board;

import static org.springframework.security.test.web.servlet.setup.SecurityMockMvcConfigurers.springSecurity;
import static org.springframework.test.web.servlet.request.MockMvcRequestBuilders.get;
import static org.springframework.test.web.servlet.result.MockMvcResultMatchers.status;

import org.junit.jupiter.api.BeforeEach;
import org.junit.jupiter.api.Test;
import org.springframework.beans.factory.annotation.Autowired;
import org.springframework.boot.test.context.SpringBootTest;
import org.springframework.test.context.ActiveProfiles;
import org.springframework.test.web.servlet.MockMvc;
import org.springframework.test.web.servlet.setup.MockMvcBuilders;
import org.springframework.web.context.WebApplicationContext;

/** 개발 설정(dev)에서는 로그인 없이 API 문서가 열리고, 앱 주소는 그대로 막힌다 (#1258). */
@SpringBootTest
@ActiveProfiles("dev")
class ApiDocsDevTest {

    @Autowired
    WebApplicationContext context;

    MockMvc anonymous;

    @BeforeEach
    void 준비() {
        anonymous = MockMvcBuilders.webAppContextSetup(context).apply(springSecurity()).build();
    }

    @Test
    void 문서와_화면이_열린다() throws Exception {
        anonymous.perform(get("/v3/api-docs")).andExpect(status().isOk());
        anonymous.perform(get("/swagger-ui/index.html")).andExpect(status().isOk());
    }

    @Test
    void 앱_주소는_그대로_로그인이_필요하다() throws Exception {
        anonymous.perform(get("/api/posts")).andExpect(status().isUnauthorized());
    }
}
