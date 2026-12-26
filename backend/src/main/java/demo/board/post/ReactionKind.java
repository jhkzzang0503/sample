package demo.board.post;

import com.fasterxml.jackson.annotation.JsonCreator;

/** 글 반응의 종류 (#1121) — 공감 · 도움돼요 · 재밌어요. 이 밖의 값은 받지 않는다(숫자 · 소문자도 거부). */
public enum ReactionKind {
    LIKE, HELPFUL, FUNNY;

    /** 이름이 정확히 같은 문자열만 받는다 — 숫자(순서)로 들어오는 값은 읽을 수 없어 400. */
    @JsonCreator
    static ReactionKind of(String name) {
        for (ReactionKind k : values()) {
            if (k.name().equals(name)) {
                return k;
            }
        }
        throw new IllegalArgumentException("알 수 없는 반응");
    }
}
