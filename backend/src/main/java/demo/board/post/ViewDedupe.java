package demo.board.post;

import jakarta.servlet.http.HttpSession;
import java.util.Iterator;
import java.util.LinkedHashMap;
import java.util.Map;

/**
 * 조회 수를 지나치게 늘리지 않는 장치 (#1115) — 같은 로그인 세션이 같은 글을 30분 안에 다시 열면 1회만 센다.
 * 글 번호와 연 시각을 세션에 두고, 지난 것은 지우며 개수는 {@link #MAX} 로 막는다(가득 차면 가장 오래된 것부터 버린다).
 * 다시 로그인하면 다시 셀 수 있다 — 회원별 읽은 기록은 남기지 않는다(계획 결정).
 */
final class ViewDedupe {

    static final String ATTR = "viewedPosts";
    static final long WINDOW_MILLIS = 30L * 60 * 1000;
    static final int MAX = 200;

    /** 세션에 기록 칸을 처음 만드는 순간만 지키는 잠금 — 첫 요청들이 겹쳐도 칸이 하나만 만들어지게 한다. */
    private static final Object CREATE_LOCK = new Object();

    private ViewDedupe() {
    }

    /** 이 세션이 이 글을 지금 세어야 하면 true 로 답하며 열었다고 적는다. */
    static boolean shouldCount(HttpSession session, Long postId, long nowMillis) {
        try {
            return count(session, postId, nowMillis);
        } catch (IllegalStateException e) {
            // 글을 여는 사이 로그아웃이 겹쳐 세션이 끝났다 — 적어 둘 곳이 없으니 세지 않는다. 글은 그대로 보여 준다 (#1285)
            return false;
        }
    }

    @SuppressWarnings("unchecked")
    private static boolean count(HttpSession session, Long postId, long nowMillis) {
        Map<Long, Long> seen;
        synchronized (CREATE_LOCK) { // 읽고 만드는 사이에 다른 요청이 끼어들면 두 번 세게 된다
            Object o = session.getAttribute(ATTR);
            if (o instanceof Map<?, ?> m) {
                seen = (Map<Long, Long>) m;
            } else {
                seen = new LinkedHashMap<>();
                session.setAttribute(ATTR, seen);
            }
        }
        synchronized (seen) {
            for (Iterator<Long> it = seen.values().iterator(); it.hasNext(); ) {
                if (nowMillis - it.next() >= WINDOW_MILLIS) {
                    it.remove();
                }
            }
            Long last = seen.get(postId);
            if (last != null && nowMillis - last < WINDOW_MILLIS) {
                return false;
            }
            seen.remove(postId);
            while (seen.size() >= MAX) {
                seen.remove(seen.keySet().iterator().next());
            }
            seen.put(postId, nowMillis);
            return true;
        }
    }
}
