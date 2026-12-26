package demo.board.notify;

import demo.board.image.Image;
import java.time.LocalDateTime;

/**
 * 알림 한 건 응답 (#1120). quote 는 인용할 글 — 댓글 · 답글이면 그 댓글 내용, 공감이면 글 제목.
 * actor 는 지금 닉네임. 받는 사람이 아니면 서버가 아예 내려 주지 않는다.
 */
public record AlertView(Long id, String kind, String actor, String actorPhoto, Long postId, Long commentId,
                        String quote, LocalDateTime createdAt, boolean read) {

    static AlertView of(AlertRow r) {
        boolean byComment = !Notification.LIKE.equals(r.kind()); // 글 공감만 글 제목을 인용하고, 나머지는 댓글 내용
        String quote = byComment && r.commentContent() != null ? r.commentContent() : r.postTitle();
        return new AlertView(r.id(), r.kind(), r.actor(), Image.urlOf(r.actorPhotoName()), r.postId(), r.commentId(),
                quote, r.createdAt(), r.readAt() != null);
    }
}
