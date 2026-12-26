package demo.board.post;

import jakarta.persistence.Column;
import jakarta.persistence.Embeddable;
import jakarta.persistence.EmbeddedId;
import jakarta.persistence.Entity;
import jakarta.persistence.EnumType;
import jakarta.persistence.Enumerated;
import java.io.Serializable;

/** 글 반응 한 건 (#1116 · #1121) — (글, 회원) 이 기본 키라 같은 사람이 같은 글에 둘 이상 들어갈 수 없다. 종류는 바꿀 수 있다. */
@Entity
public class PostLike {

    @Embeddable
    public record Key(@Column(name = "post_id") Long postId, @Column(name = "member_id") Long memberId) implements Serializable {
    }

    @EmbeddedId
    private Key id;

    @Enumerated(EnumType.STRING)
    @Column(nullable = false, length = 10)
    private ReactionKind kind;

    protected PostLike() {
    }

    public PostLike(Long postId, Long memberId, ReactionKind kind) {
        this.id = new Key(postId, memberId);
        this.kind = kind;
    }

    public Key getId() { return id; }
    public ReactionKind getKind() { return kind; }
    public void setKind(ReactionKind kind) { this.kind = kind; }
}
