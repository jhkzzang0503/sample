package demo.board.member;

import java.time.Clock;
import java.time.Duration;
import java.time.Instant;
import java.util.Map;
import java.util.concurrent.ConcurrentHashMap;
import java.util.concurrent.atomic.AtomicBoolean;
import org.springframework.stereotype.Component;

/**
 * 로그인 시도 제한 (#1071). 같은 아이디로 연속 5번 시도하면(성공하면 초기화) 마지막 시도 15분 뒤까지 잠근다.
 * 횟수는 비밀번호를 대조하기 <b>전에</b> 한 동작으로 올린다 — 동시에 여러 번 보내도 대조는 5번을 넘지 않는다.
 * 없는 아이디도 같은 방식으로 센다(아이디가 있는지 드러내지 않음). 서버 메모리에만 두므로 재시작하면 초기화된다.
 * <ul>
 *   <li>회원 아이디의 기록(known)은 상한이 차도 잠긴 것을 밀어내지 않는다 — 오래된 풀린 기록부터 치운다.
 *       치울 풀린 기록도 없으면 새 아이디는 기록하지 못한다(한계 · PR 에 적음).</li>
 *   <li>없는 아이디의 기록(unknown)은 따로 둔다 — 가짜 아이디를 쏟아도 회원의 잠금은 밀려나지 않는다.
 *       가득 차면 가장 오래된 것부터 밀어낸다. 그래서 가짜 아이디를 1만 개쯤 쏟으면 가짜 아이디의 잠김 표시가
 *       사라진다 — 잠김 여부로 회원인지 추측할 단서가 될 수 있다(가입의 409 로 이미 알 수 있는 정보 · PR 에 적음).</li>
 * </ul>
 */
@Component
public class LoginAttemptLimiter {

    static final int MAX_FAILURES = 5;
    static final Duration LOCK = Duration.ofMinutes(15);
    static final int MAX_ENTRIES = 10_000;

    private record Entry(int attempts, Instant last) {
    }

    private static final class Store {
        private final Map<String, Entry> map = new ConcurrentHashMap<>();
        private final int cap;
        private final boolean evictLocked;

        Store(int cap, boolean evictLocked) {
            this.cap = cap;
            this.evictLocked = evictLocked;
        }
    }

    private final Store known;
    private final Store unknown;
    private final Clock clock;

    public LoginAttemptLimiter() {
        this(Clock.systemUTC(), MAX_ENTRIES);
    }

    LoginAttemptLimiter(Clock clock, int cap) {
        this.clock = clock;
        this.known = new Store(cap, false);
        this.unknown = new Store(cap, true);
    }

    private static boolean expired(Entry e, Instant now) {
        return !now.isBefore(e.last().plus(LOCK));
    }

    private static boolean locked(Entry e, Instant now) {
        return e.attempts() >= MAX_FAILURES && !expired(e, now);
    }

    /**
     * 시도 한 번을 세고 허용하면 true. 이미 잠겨 있으면 세지 않고 false.
     * @param isMember 그 아이디의 회원이 있는지
     */
    public boolean begin(String loginId, boolean isMember) {
        Store s = isMember ? known : unknown;
        Instant now = clock.instant();
        if (!s.map.containsKey(loginId) && s.map.size() >= s.cap) {
            makeRoom(s, now);
            if (s.map.size() >= s.cap) {
                return true; // 기록할 자리가 없다 — 세지 못하고 허용(한계)
            }
        }
        AtomicBoolean allowed = new AtomicBoolean();
        s.map.compute(loginId, (k, old) -> {
            if (old == null || expired(old, now)) {
                allowed.set(true);
                return new Entry(1, now);
            }
            if (old.attempts() >= MAX_FAILURES) {
                return old; // 잠김 — 세지 않는다
            }
            allowed.set(true);
            return new Entry(old.attempts() + 1, now);
        });
        return allowed.get();
    }

    /** 로그인에 성공하면 기록을 지운다. */
    public void reset(String loginId) {
        known.map.remove(loginId);
    }

    /** 지금 잠겨 있으면 true (시험 · 확인용). */
    public boolean isLocked(String loginId) {
        Instant now = clock.instant();
        Entry e = known.map.get(loginId);
        if (e == null) {
            e = unknown.map.get(loginId);
        }
        return e != null && locked(e, now);
    }

    private static void makeRoom(Store s, Instant now) {
        s.map.values().removeIf(e -> expired(e, now));
        if (s.map.size() < s.cap) {
            return;
        }
        s.map.entrySet().stream()
                .filter(en -> s.evictLocked || !locked(en.getValue(), now))
                .min((a, b) -> a.getValue().last().compareTo(b.getValue().last()))
                .ifPresent(en -> s.map.remove(en.getKey(), en.getValue()));
    }

    int size() {
        return known.map.size() + unknown.map.size();
    }
}
