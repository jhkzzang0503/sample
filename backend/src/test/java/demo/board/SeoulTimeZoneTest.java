package demo.board;

import static org.assertj.core.api.Assertions.assertThat;

import demo.board.member.Member;
import demo.board.member.MemberRepository;
import java.time.Duration;
import java.time.LocalDateTime;
import java.time.ZoneId;
import java.util.TimeZone;
import org.junit.jupiter.api.Test;
import org.springframework.context.ConfigurableApplicationContext;

/**
 * 서버 시간대가 서울이 아니어도 글 · 댓글 시각이 서울 시계로 저장된다 (#1243).
 * 보통의 Spring 시험은 main 을 지나지 않으므로, 실제 시작 길(BoardApplication.start — main 이 부르는 것)로 띄워 본다.
 * 시험이 바꾼 JVM 시간대는 끝나면 되돌려 다른 시험에 번지지 않게 한다.
 */
class SeoulTimeZoneTest {

    @Test
    void startPathMakesSavedTimesSeoulEvenWhenJvmIsUtc() {
        TimeZone before = TimeZone.getDefault();
        TimeZone.setDefault(TimeZone.getTimeZone("UTC")); // 서버 PC 가 UTC 인 것처럼
        ConfigurableApplicationContext ctx = null;
        try {
            LocalDateTime utcNow = LocalDateTime.now();
            ctx = BoardApplication.start("--server.port=0", "--spring.datasource.url=jdbc:h2:mem:seoultz;DB_CLOSE_DELAY=-1",
                    "--board.upload-dir=build/test-uploads-tz", "--spring.main.banner-mode=off");
            assertThat(TimeZone.getDefault().getID()).isEqualTo("Asia/Seoul");

            Member saved = ctx.getBean(MemberRepository.class).saveAndFlush(new Member("tzuser", "tz닉", "hash"));
            LocalDateTime seoulNow = LocalDateTime.now(ZoneId.of("Asia/Seoul"));
            // 저장된 시각은 서울 시계 — UTC 시계와는 9시간 어긋난다
            assertThat(Duration.between(saved.getCreatedAt(), seoulNow).abs()).isLessThan(Duration.ofMinutes(1));
            assertThat(Duration.between(saved.getCreatedAt(), utcNow).abs()).isGreaterThan(Duration.ofHours(8));
        } finally {
            if (ctx != null) ctx.close();
            TimeZone.setDefault(before);
        }
    }
}
