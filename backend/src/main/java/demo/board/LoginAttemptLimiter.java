package demo.board;

import java.time.Clock;
import java.time.Duration;
import java.time.Instant;
import java.util.concurrent.ConcurrentHashMap;
import org.springframework.stereotype.Component;

/**
 * 로그인 시도 제한 (#1071). 같은 아이디로 연속 5번 틀리면 마지막 실패 15분 뒤까지 잠근다.
 * 없는 아이디도 같은 방식으로 센다(아이디가 있는지 드러내지 않음). 서버 메모리에만 두므로 재시작하면 초기화된다.
 * 기록은 만료된 것을 치우고 상한(MAX_ENTRIES)을 둔다 — 상한이 차면 새 아이디는 세지 않는다.
 */
@Component
public class LoginAttemptLimiter {

    static final int MAX_FAILURES = 5;
    static final Duration LOCK = Duration.ofMinutes(15);
    static final int MAX_ENTRIES = 10_000;
    private static final int PURGE_ABOVE = 1_000;

    private record Entry(int failures, Instant last) {
    }

    private final ConcurrentHashMap<String, Entry> entries = new ConcurrentHashMap<>();
    private final Clock clock;

    public LoginAttemptLimiter() {
        this(Clock.systemUTC());
    }

    LoginAttemptLimiter(Clock clock) {
        this.clock = clock;
    }

    private boolean expired(Entry e, Instant now) {
        return !now.isBefore(e.last().plus(LOCK));
    }

    /** 지금 잠겨 있으면 true. */
    public boolean isLocked(String loginId) {
        Entry e = entries.get(loginId);
        Instant now = clock.instant();
        return e != null && e.failures() >= MAX_FAILURES && !expired(e, now);
    }

    public void recordFailure(String loginId) {
        Instant now = clock.instant();
        if (entries.size() > PURGE_ABOVE) {
            entries.values().removeIf(e -> expired(e, now));
        }
        if (entries.size() >= MAX_ENTRIES && !entries.containsKey(loginId)) {
            return;
        }
        entries.merge(loginId, new Entry(1, now),
                (old, ignored) -> expired(old, now) ? new Entry(1, now) : new Entry(old.failures() + 1, now));
    }

    public void reset(String loginId) {
        entries.remove(loginId);
    }

    int size() {
        return entries.size();
    }
}
