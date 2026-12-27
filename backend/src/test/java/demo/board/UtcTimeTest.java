package demo.board;

import static org.assertj.core.api.Assertions.assertThat;
import static org.springframework.test.web.servlet.request.MockMvcRequestBuilders.get;
import static org.springframework.test.web.servlet.result.MockMvcResultMatchers.status;

import com.jayway.jsonpath.JsonPath;
import demo.board.member.Member;
import demo.board.member.MemberPrincipal;
import demo.board.member.MemberRepository;
import demo.board.post.BoardRepository;
import demo.board.post.Post;
import demo.board.post.PostRepository;
import java.time.Duration;
import java.time.Instant;
import java.time.temporal.ChronoUnit;
import java.util.List;
import java.util.TimeZone;
import org.junit.jupiter.api.Test;
import org.springframework.context.ConfigurableApplicationContext;
import org.springframework.jdbc.core.JdbcTemplate;
import org.springframework.jdbc.datasource.DriverManagerDataSource;
import org.springframework.test.web.servlet.MockMvc;
import org.springframework.web.context.WebApplicationContext;

/**
 * 시각은 UTC 순간으로 저장하고 내보낸다 (#1300) — 서버 PC 의 시간대가 서울이든 UTC 든 다른 곳이든 같은 순간이 저장되고 응답 시각은 Z 로 끝난다.
 * 보통의 Spring 시험은 main 을 지나지 않으므로, 실제 시작 길(BoardApplication.start — main 이 부르는 것)로 띄워 본다.
 * 시험이 바꾼 JVM 시간대는 끝나면 되돌려 다른 시험에 번지지 않게 한다.
 */
class UtcTimeTest {

    @Test
    void 서버_PC_시간대와_상관없이_같은_순간이_저장되고_응답_시각은_Z_로_끝난다() throws Exception {
        TimeZone before = TimeZone.getDefault();
        try {
            for (String zone : List.of("Asia/Seoul", "UTC", "America/New_York")) {
                TimeZone.setDefault(TimeZone.getTimeZone(zone)); // 서버 PC 가 이 시간대인 것처럼
                String url = PgTestServer.get().newDatabase();
                try (ConfigurableApplicationContext ctx = BoardApplication.start("--server.port=0", "--spring.datasource.url=" + url,
                        "--board.upload-dir=build/test-uploads-tz", "--spring.main.banner-mode=off")) {
                    // 시작 길이 시간대를 바꾸지 않는다 (#1243 의 서울 고정을 뺐다)
                    assertThat(TimeZone.getDefault().getID()).as(zone).isEqualTo(zone);

                    Instant t0 = Instant.now();
                    Member m = ctx.getBean(MemberRepository.class).saveAndFlush(new Member("tzuser", "tz닉", "hash"));
                    Post p = ctx.getBean(PostRepository.class)
                            .saveAndFlush(new Post(ctx.getBean(BoardRepository.class).findAll().get(0), "시간대 시험", "내용", m));
                    assertThat(Duration.between(t0, p.getCreatedAt()).abs()).as(zone).isLessThan(Duration.ofMinutes(1));

                    // DB 에 든 순간 — 접속 시간대와 무관하게 1970 년부터의 마이크로초로 읽는다. 서버가 쥔 값과 같아야 한다(9시간 어긋나지 않는다)
                    JdbcTemplate jdbc = new JdbcTemplate(new DriverManagerDataSource(url, PgTestServer.USER, ""));
                    for (String table : List.of("post", "member")) {
                        Long micros = jdbc.queryForObject("select round(extract(epoch from created_at) * 1000000)::bigint from " + table, Long.class);
                        Instant saved = "post".equals(table) ? p.getCreatedAt() : m.getCreatedAt();
                        assertThat(micros).as(zone + " " + table).isEqualTo(ChronoUnit.MICROS.between(Instant.EPOCH, saved));
                    }

                    // 응답 — Z 로 끝나는 글자이고, 저장 직후 쥔 값 · 다시 읽은 값과 같은 순간이다
                    MockMvc mvc = TestAuth.loggedIn((WebApplicationContext) ctx, new MemberPrincipal(m.getId(), m.getLoginId(), m.getNickname()));
                    String json = mvc.perform(get("/api/posts/" + p.getId())).andExpect(status().isOk()).andReturn().getResponse().getContentAsString();
                    String createdAt = JsonPath.read(json, "$.createdAt");
                    assertThat(createdAt).as(zone).matches("\\d{4}-\\d{2}-\\d{2}T\\d{2}:\\d{2}:\\d{2}(\\.\\d{1,6})?Z");
                    assertThat(Instant.parse(createdAt)).as(zone).isEqualTo(p.getCreatedAt());
                }
            }
        } finally {
            TimeZone.setDefault(before);
        }
    }
}
