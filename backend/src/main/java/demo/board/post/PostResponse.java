package demo.board.post;

import demo.board.image.ImageRef;
import java.time.LocalDateTime;
import java.util.List;

/**
 * 글 한 건 응답 (#1115) — 글 상세 · 쓰기 · 고치기. 목록은 Post 를 그대로 쓴다.
 * mine 은 지금 로그인한 회원이 쓴 글인가(화면이 수정 · 삭제 단추를 보일지) — 막는 것은 서버다.
 * authorPostCount 는 글쓴이가 쓴 글 수(숨긴 게시판 제외).
 * solved · commentCount · answerCount (#1117) — 해결 표시 · 지우지 않은 댓글 수 · 답변 수(글쓴이가 아닌 사람의 최상위 댓글). 질문 게시판 글에서만 화면이 solved · answerCount 를 쓴다.
 * likeCount · helpfulCount · funnyCount 는 반응 종류별 수, myReaction 은 지금 회원이 고른 반응(없으면 null) (#1121 — 공감 수만 세던 #1116 을 넓힘),
 * authorLikeCount 는 글쓴이가 받은 공감(LIKE) 수 (#1116).
 * saved 는 지금 회원이 이 글을 저장했는가 (#1126).
 */
public record PostResponse(Long id, String title, String content, Long boardId, String boardName, String author,
                           LocalDateTime createdAt, long viewCount, boolean mine, long authorPostCount,
                           long likeCount, long helpfulCount, long funnyCount, String myReaction, long authorLikeCount,
                           boolean solved, long commentCount, long answerCount,
                           List<ImageRef> images, String authorPhoto, boolean saved) {

    static PostResponse of(Post p, Long meId, long authorPostCount, long likeCount, long helpfulCount, long funnyCount, String myReaction, long authorLikeCount,
                           List<ImageRef> images, boolean saved) {
        return new PostResponse(p.getId(), p.getTitle(), p.getContent(), p.getBoardId(), p.getBoardName(),
                p.getAuthor(), p.getCreatedAt(), p.getViewCount(), p.writtenBy(meId), authorPostCount,
                likeCount, helpfulCount, funnyCount, myReaction, authorLikeCount,
                p.isSolved(), p.getCommentCount(), p.getAnswerCount(),
                images, p.getAuthorPhoto(), saved);
    }
}
