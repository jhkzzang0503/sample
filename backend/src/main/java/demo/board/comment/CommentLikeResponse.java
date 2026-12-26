package demo.board.comment;

/** 댓글 공감 켜기 · 취소 응답 (#1119) — 지금 이 회원이 공감한 상태인가와 그 댓글의 공감 수. 글 공감(LikeResponse)과 따로 둔다. */
public record CommentLikeResponse(boolean liked, long likeCount) {
}
