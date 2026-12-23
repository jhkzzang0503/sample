package demo.board;

/** 공감 켜기 · 취소 응답 (#1116) — 지금 이 회원이 공감한 상태인가와 그 글의 공감 수. */
public record LikeResponse(boolean liked, long likeCount) {
}
