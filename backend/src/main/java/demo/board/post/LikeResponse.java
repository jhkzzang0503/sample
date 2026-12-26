package demo.board.post;

/**
 * 반응 고르기 · 취소 응답 (#1116 · #1121) — 지금 이 회원의 반응(없으면 null)과 그 글의 종류별 개수.
 * likeCount 는 공감(LIKE)만 센 수다.
 */
public record LikeResponse(String myReaction, long likeCount, long helpfulCount, long funnyCount) {
}
