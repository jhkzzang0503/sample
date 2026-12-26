package demo.board.post;

/** 저장 · 저장 취소의 응답 (#1126) — 지금 저장한 상태인가. */
public record PostSaveResponse(boolean saved) {
}
