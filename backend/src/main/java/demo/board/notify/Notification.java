package demo.board.notify;

import jakarta.persistence.Column;
import jakarta.persistence.Entity;
import jakarta.persistence.GeneratedValue;
import jakarta.persistence.GenerationType;
import jakarta.persistence.Id;
import java.time.LocalDateTime;

/**
 * 알림 한 건 (#1120) — 받는 사람(recipient) · 한 사람(actor) · 종류 · 글 · (댓글). 읽으면 readAt 이 찬다.
 * 이름 · 인용 글은 저장하지 않고 읽을 때 지금 값을 가져온다(닉네임을 바꾸면 따라 바뀐다).
 * 종류는 문자열이라 뒤 이슈(댓글 공감 등)가 표 변경 없이 더한다.
 */
@Entity
public class Notification {

    static final String COMMENT = "COMMENT"; // 내 글에 댓글
    static final String REPLY = "REPLY";     // 내 댓글에 답글
    public static final String LIKE = "LIKE";       // 내 글에 공감
    static final String COMMENT_LIKE = "COMMENT_LIKE"; // 내 댓글에 공감

    @Id
    @GeneratedValue(strategy = GenerationType.IDENTITY)
    private Long id;

    @Column(nullable = false)
    private Long recipientId;

    @Column(nullable = false)
    private Long actorId;

    @Column(nullable = false, length = 20)
    private String kind;

    @Column(nullable = false)
    private Long postId;

    private Long commentId;

    @Column(nullable = false, length = 80)
    private String dedupeKey;

    @Column(nullable = false)
    private LocalDateTime createdAt;

    private LocalDateTime readAt;

    protected Notification() {
    }

    public Notification(Long recipientId, Long actorId, String kind, Long postId, Long commentId, String dedupeKey) {
        this.recipientId = recipientId;
        this.actorId = actorId;
        this.kind = kind;
        this.postId = postId;
        this.commentId = commentId;
        this.dedupeKey = dedupeKey;
        this.createdAt = LocalDateTime.now();
    }

    public Long getId() { return id; }
    public Long getRecipientId() { return recipientId; }
    public Long getActorId() { return actorId; }
    public String getKind() { return kind; }
    public Long getPostId() { return postId; }
    public Long getCommentId() { return commentId; }
    public String getDedupeKey() { return dedupeKey; }
    public LocalDateTime getCreatedAt() { return createdAt; }
    public LocalDateTime getReadAt() { return readAt; }
}
