package demo.board.comment;

import demo.board.member.Member;
import jakarta.persistence.Column;
import jakarta.persistence.Entity;
import jakarta.persistence.GeneratedValue;
import jakarta.persistence.GenerationType;
import jakarta.persistence.Id;
import jakarta.persistence.JoinColumn;
import jakarta.persistence.ManyToOne;
import jakarta.persistence.Table;
import java.time.LocalDateTime;

/**
 * 댓글 (#1117). parentId 가 없으면 댓글, 있으면 그 댓글의 대댓글(한 단계만).
 * 지우면 행은 남기고 deleted 로 표시하고 내용을 비운다(지우기는 CommentRepository.markDeleted).
 */
@Entity
@Table(name = "post_comment")
public class Comment {

    @Id
    @GeneratedValue(strategy = GenerationType.IDENTITY)
    private Long id;

    @Column(nullable = false)
    private Long postId;

    private Long parentId;

    @ManyToOne(optional = false)
    @JoinColumn(name = "member_id", nullable = false)
    private Member member;

    /** 300자(코드포인트) — 칸은 UTF-16 단위라 600. */
    @Column(nullable = false, length = 600)
    private String content;

    @Column(nullable = false, insertable = false, updatable = false)
    private boolean deleted;

    /** 관리자가 숨김 (#1128) — 지운 댓글처럼 보이되 내용은 남는다(되살리면 그대로). 숨김 표시는 comment_hidden 표에 있고 바꾸는 것은 CommentRepository.hide · show 뿐이다. */
    @org.hibernate.annotations.Formula("(exists (select 1 from comment_hidden h where h.comment_id = id))")
    private boolean hidden;

    @Column(nullable = false)
    private LocalDateTime createdAt;

    protected Comment() {
    }

    public Comment(Long postId, Long parentId, Member member, String content) {
        this.postId = postId;
        this.parentId = parentId;
        this.member = member;
        this.content = content;
        this.createdAt = LocalDateTime.now();
    }

    public Long getId() { return id; }
    public Long getPostId() { return postId; }
    public Long getParentId() { return parentId; }
    public Member getMember() { return member; }
    public String getContent() { return content; }
    public boolean isDeleted() { return deleted; }
    public boolean isHidden() { return hidden; }
    /** 보여 줄 수 없는 댓글 — 쓴 사람이 지웠거나 관리자가 숨겼다. 화면 · 반응 · 신고에서는 둘이 같다. */
    public boolean isGone() { return deleted || hidden; }
    public LocalDateTime getCreatedAt() { return createdAt; }
}
