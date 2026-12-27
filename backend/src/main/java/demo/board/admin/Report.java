package demo.board.admin;

import demo.board.Times;
import jakarta.persistence.Column;
import jakarta.persistence.Entity;
import jakarta.persistence.GeneratedValue;
import jakarta.persistence.GenerationType;
import jakarta.persistence.Id;
import java.time.Instant;

/**
 * 신고 한 건 (#1127) — 글(postId) 또는 댓글(commentId) 하나를 사유 코드와 함께. 신고자는 어떤 응답에도 내려가지 않는다.
 * 신고할 때의 제목 · 내용 · 쓴 사람은 신고에 사본으로 함께 저장한다(#1128) — 쓴 사람이 지우거나 고쳐도 관리자 화면에서 볼 수 있다.
 * 글 · 댓글이 지워지면 postId · commentId 만 비고 신고와 사본은 남는다. 사본은 관리자 화면 밖으로 내보내지 않는다.
 * 처리 상태(status) · 처리자 · 처리 시각은 ReportRepository 의 갱신 질의로만 바꾼다.
 */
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

    /** 접수 시각 — 서버 시계로 넣는다 (#1300 · DB 기본값은 남아 있다). */
    @Column(nullable = false, updatable = false)
    private Instant createdAt;

    /** POST · COMMENT — 대상이 지워져 postId · commentId 가 비어도 무엇을 신고한 것인지 남는다. */
    @Column(nullable = false, length = 10, updatable = false)
    private String targetKind;

    /** 신고할 때의 사본 — 글은 제목 · 내용, 댓글은 그 글의 제목 · 댓글 내용. 이 변경 전의 신고는 마이그레이션이 채웠고, 못 채운 것은 비어 있을 수 있다. */
    @Column(length = 255, updatable = false)
    private String targetTitle;

    @Column(length = 4000, updatable = false)
    private String targetContent;

    @Column(updatable = false)
    private Long targetAuthorId;

    @Column(length = 12, updatable = false)
    private String targetAuthor;

    /** WAIT 기다림 · HIDE 숨김 · PASS 문제없음 (#1128). */
    @Column(nullable = false, length = 10, insertable = false, updatable = false)
    private String status;

    @Column(insertable = false, updatable = false)
    private Long handledBy;

    @Column(insertable = false, updatable = false)
    private Instant handledAt;

    protected Report() {
    }

    public Report(Long reporterId, Long postId, Long commentId, String reason, String detail,
                  String targetTitle, String targetContent, Long targetAuthorId, String targetAuthor) {
        this.reporterId = reporterId;
        this.postId = postId;
        this.commentId = commentId;
        this.targetKind = postId != null ? "POST" : "COMMENT";
        this.reason = reason;
        this.detail = detail;
        this.targetTitle = targetTitle;
        this.targetContent = targetContent;
        this.targetAuthorId = targetAuthorId;
        this.targetAuthor = targetAuthor;
        this.createdAt = Times.now();
    }

    public Long getId() { return id; }
    public Long getReporterId() { return reporterId; }
    public Long getPostId() { return postId; }
    public Long getCommentId() { return commentId; }
    public String getReason() { return reason; }
    public String getDetail() { return detail; }
    public Instant getCreatedAt() { return createdAt; }
    public String getTargetKind() { return targetKind; }
    public String getTargetTitle() { return targetTitle; }
    public String getTargetContent() { return targetContent; }
    public Long getTargetAuthorId() { return targetAuthorId; }
    public String getTargetAuthor() { return targetAuthor; }
    public String getStatus() { return status; }
    public Long getHandledBy() { return handledBy; }
    public Instant getHandledAt() { return handledAt; }
}
