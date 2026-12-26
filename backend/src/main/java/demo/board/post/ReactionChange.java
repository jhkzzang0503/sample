package demo.board.post;

/**
 * 반응이 바뀐 결과 (#1121) — before 는 하기 전의 반응(없었으면 null), after 는 한 뒤의 반응(취소면 null).
 * 알림(#1120)이 「새로 생긴 반응」만 골라 쓸 수 있게 새로 넣음 · 바꿈 · 그대로 · 지움을 구분해 둔다.
 */
public record ReactionChange(ReactionKind before, ReactionKind after) {

    /** 없던 반응이 새로 생김 */
    public boolean added() { return before == null && after != null; }

    /** 다른 종류로 바뀜 */
    public boolean switched() { return before != null && after != null && before != after; }

    /** 같은 반응을 또 보냄 · 없는데 취소함 — 아무것도 바뀌지 않음 */
    public boolean unchanged() { return before == after; }

    /** 있던 반응이 지워짐 */
    public boolean removed() { return before != null && after == null; }
}
