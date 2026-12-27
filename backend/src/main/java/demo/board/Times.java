package demo.board;

import java.time.Clock;
import java.time.Instant;
import java.time.ZoneId;
import java.time.temporal.ChronoUnit;
import org.springframework.context.annotation.Bean;
import org.springframework.context.annotation.Configuration;

/**
 * 시각의 공용 자리 (#1300) — 시각은 UTC 순간(Instant)으로 저장하고 주고받는다. 서울 시간대는 「오늘」 · 「이번 주」의 경계를 정할 때만 쓴다.
 * 저장할 지금 시각은 여기서만 만든다.
 */
@Configuration
public class Times {

    /** 하루 · 한 주의 경계를 정하는 시간대. 서버 PC 의 시간대와 무관하다. */
    public static final ZoneId SEOUL = ZoneId.of("Asia/Seoul");

    /** 지금 — DB 칸의 정밀도(마이크로초)로 자른다. 저장 직후의 응답과 다시 읽은 값이 같게. */
    public static Instant now() {
        return Instant.now().truncatedTo(ChronoUnit.MICROS);
    }

    /** 경계 계산에 쓰는 시계 — 시험이 자정 근처로 고정해 넣을 수 있게 빈으로 둔다. */
    @Bean
    Clock clock() {
        return Clock.systemUTC();
    }
}
