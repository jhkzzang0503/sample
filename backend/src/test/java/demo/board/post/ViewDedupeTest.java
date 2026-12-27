package demo.board.post;

import static org.assertj.core.api.Assertions.assertThat;

import org.junit.jupiter.api.Test;
import org.springframework.mock.web.MockHttpSession;

/** 조회 수 장치 — 글을 여는 순간 로그아웃이 겹쳐 세션이 끝나 있어도 오류가 나지 않는다 (#1285). */
class ViewDedupeTest {

    @Test
    void 같은_세션이_30분_안에_다시_열면_세지_않는다() {
        MockHttpSession s = new MockHttpSession();
        assertThat(ViewDedupe.shouldCount(s, 1L, 1_000L)).isTrue();
        assertThat(ViewDedupe.shouldCount(s, 1L, 2_000L)).isFalse();
        assertThat(ViewDedupe.shouldCount(s, 1L, 1_000L + ViewDedupe.WINDOW_MILLIS)).isTrue();
    }

    @Test
    void 세션이_이미_끝났으면_오류_없이_세지_않는다() {
        MockHttpSession ended = new MockHttpSession();
        ended.invalidate(); // 로그아웃이 먼저 끝났다 — 이 뒤로 세션에서 읽고 쓰면 IllegalStateException
        assertThat(ViewDedupe.shouldCount(ended, 1L, 1_000L)).isFalse();
    }

    @Test
    void 기록_칸을_만드는_순간_세션이_끝나도_오류가_없다() {
        MockHttpSession endsOnWrite = new MockHttpSession() {
            @Override
            public void setAttribute(String name, Object value) {
                invalidate();
                super.setAttribute(name, value);
            }
        };
        assertThat(ViewDedupe.shouldCount(endsOnWrite, 1L, 1_000L)).isFalse();
    }
}
