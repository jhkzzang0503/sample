package demo.board.notify;

import demo.board.comment.Comment;
import org.springframework.stereotype.Service;
import org.springframework.transaction.annotation.Transactional;

/**
 * 알림 넣기 · 거두기 (#1120). 부르는 쪽(댓글 쓰기 · 공감 넣기)의 트랜잭션 · 글 잠금 안에서 부른다 —
 * 같은 글의 일은 잠금 덕에 차례로 오므로 유일 키가 겹쳐 댓글 · 공감을 실패시키지 않는다. 그래도 겹치면 이미 있는 것으로 보고 넘어간다.
 * 자기 자신에게는 만들지 않는다(내가 내 글에 단 댓글 · 공감).
 */
@Service
public class NotificationService {

    private final NotificationRepository alerts;

    public NotificationService(NotificationRepository alerts) {
        this.alerts = alerts;
    }

    /**
     * 댓글이 달렸다 — 답글이면 부모 댓글 쓴 사람에게 「답글」, 글쓴이에게는 「댓글」.
     * 글쓴이와 부모 댓글 쓴 사람이 같으면 한 건(답글 쪽)만 만든다.
     */
    @Transactional
    public void commentAdded(Comment c, Long postMemberId, Long parentMemberId) {
        Long actor = c.getMember().getId();
        if (parentMemberId != null) {
            put(parentMemberId, actor, Notification.REPLY, c.getPostId(), c.getId(), Notification.REPLY + ":" + c.getId() + ":" + parentMemberId);
        }
        if (postMemberId != null && !postMemberId.equals(parentMemberId)) {
            put(postMemberId, actor, Notification.COMMENT, c.getPostId(), c.getId(), Notification.COMMENT + ":" + c.getId() + ":" + postMemberId);
        }
    }

    /** 공감이 눌렸다 — 글쓴이에게. 같은 사람이 같은 글에 다시 눌러도(껐다 켜도) 한 줄만 있다. */
    @Transactional
    public void liked(Long postId, Long postMemberId, Long actorId) {
        put(postMemberId, actorId, Notification.LIKE, postId, null, likeKey(postId, actorId));
    }

    /** 댓글에 공감이 눌렸다 — 댓글 쓴 사람에게. 껐다 켜도 한 줄만 있다. 호출 쪽의 댓글 행 잠금 안에서 부른다. */
    @Transactional
    public void commentLiked(Comment c, Long actorId) {
        put(c.getMember().getId(), actorId, Notification.COMMENT_LIKE, c.getPostId(), c.getId(), commentLikeKey(c.getId(), actorId));
    }

    /** 댓글 공감이 취소됐다 — 아직 안 읽은 알림만 거둔다. */
    @Transactional
    public void commentUnliked(Long commentId, Long actorId) {
        alerts.deleteUnreadByKey(commentLikeKey(commentId, actorId));
    }

    private static String commentLikeKey(Long commentId, Long actorId) {
        return Notification.COMMENT_LIKE + ":" + commentId + ":" + actorId;
    }

    /** 공감이 취소됐다 — 아직 안 읽은 알림만 거둔다. */
    @Transactional
    public void unliked(Long postId, Long actorId) {
        alerts.deleteUnreadByKey(likeKey(postId, actorId));
    }

    /** 댓글이 지워졌다 — 그 댓글에 대한 알림을 거둔다. */
    @Transactional
    public void commentRemoved(Long commentId) {
        alerts.deleteByComment(commentId);
    }

    private static String likeKey(Long postId, Long actorId) {
        return Notification.LIKE + ":" + postId + ":" + actorId;
    }

    private void put(Long recipient, Long actor, String kind, Long postId, Long commentId, String key) {
        if (recipient == null || recipient.equals(actor) || alerts.existsByDedupeKey(key)) {
            return;
        }
        alerts.save(new Notification(recipient, actor, kind, postId, commentId, key));
    }
}
