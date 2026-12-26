package demo.board;

import jakarta.persistence.Column;
import jakarta.persistence.Entity;
import jakarta.persistence.GeneratedValue;
import jakarta.persistence.GenerationType;
import jakarta.persistence.Id;
import java.time.LocalDateTime;

/** 신고 한 건 (#1127) — 글(postId) 또는 댓글(commentId) 하나를 사유 코드와 함께. 신고자는 어떤 응답에도 내려가지 않는다. */
@Entity
public class Report {

    @Id
    @GeneratedValue(strategy = GenerationType.IDENTITY)
    private Long id;

    @Column(nullable = false, updatable = false)
    private Long reporterId;

    @Column(updatable = false)
    private Long postId;

    @Column(updatable = false)
    private Long commentId;

    @Column(nullable = false, length = 20, updatable = false)
    private String reason;

    /** 200자(코드포인트) — 칸은 UTF-16 단위라 400. */
    @Column(length = 400, updatable = false)
    private String detail;

    @Column(nullable = false, insertable = false, updatable = false)
    private LocalDateTime createdAt;

    protected Report() {
    }

    public Report(Long reporterId, Long postId, Long commentId, String reason, String detail) {
        this.reporterId = reporterId;
        this.postId = postId;
        this.commentId = commentId;
        this.reason = reason;
        this.detail = detail;
    }

    public Long getId() { return id; }
    public Long getReporterId() { return reporterId; }
    public Long getPostId() { return postId; }
    public Long getCommentId() { return commentId; }
    public String getReason() { return reason; }
    public String getDetail() { return detail; }
    public LocalDateTime getCreatedAt() { return createdAt; }
}
