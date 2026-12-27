package demo.board.admin;

import jakarta.persistence.Column;
import jakarta.persistence.Entity;
import jakarta.persistence.GeneratedValue;
import jakarta.persistence.GenerationType;
import jakarta.persistence.Id;
import java.time.LocalDateTime;

/**
 * 관리자 처리 기록 한 줄 (#1128 · SEC-007 · 008) — 누가 · 무엇을 · 전후. 넣기만 하고 고치거나 지우지 않는다.
 * 글 내용 · 비밀값은 넣지 않는다 — 대상은 종류 · 번호 · (글 · 댓글이면) 쓴 사람 닉네임으로만 적는다.
 */
@Entity
public class AdminAction {

    @Id
    @GeneratedValue(strategy = GenerationType.IDENTITY)
    private Long id;

    @Column(nullable = false, updatable = false)
    private Long actorId;

    @Column(nullable = false, length = 12, updatable = false)
    private String actorName;

    @Column(nullable = false, length = 30, updatable = false)
    private String action;

    @Column(nullable = false, length = 10, updatable = false)
    private String targetType;

    @Column(updatable = false)
    private Long targetId;

    @Column(nullable = false, length = 100, updatable = false)
    private String targetLabel;

    @Column(length = 20, updatable = false)
    private String beforeValue;

    @Column(length = 20, updatable = false)
    private String afterValue;

    @Column(nullable = false, insertable = false, updatable = false)
    private LocalDateTime createdAt;

    protected AdminAction() {
    }

    AdminAction(Long actorId, String actorName, String action, String targetType, Long targetId, String targetLabel,
                String beforeValue, String afterValue) {
        this.actorId = actorId;
        this.actorName = actorName;
        this.action = action;
        this.targetType = targetType;
        this.targetId = targetId;
        this.targetLabel = targetLabel;
        this.beforeValue = beforeValue;
        this.afterValue = afterValue;
    }

    public Long getId() { return id; }
    public Long getActorId() { return actorId; }
    public String getActorName() { return actorName; }
    public String getAction() { return action; }
    public String getTargetType() { return targetType; }
    public Long getTargetId() { return targetId; }
    public String getTargetLabel() { return targetLabel; }
    public String getBeforeValue() { return beforeValue; }
    public String getAfterValue() { return afterValue; }
    public LocalDateTime getCreatedAt() { return createdAt; }
}
