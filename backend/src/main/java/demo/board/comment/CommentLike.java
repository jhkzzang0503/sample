package demo.board.comment;

import jakarta.persistence.Column;
import jakarta.persistence.Embeddable;
import jakarta.persistence.EmbeddedId;
import jakarta.persistence.Entity;
import java.io.Serializable;

/** 댓글 공감 한 건 (#1119) — (댓글, 회원) 이 기본 키라 같은 사람이 같은 댓글에 두 번 들어갈 수 없다. */
@Entity
public class CommentLike {

    @Embeddable
    public record Key(@Column(name = "comment_id") Long commentId, @Column(name = "member_id") Long memberId) implements Serializable {
    }

    @EmbeddedId
    private Key id;

    protected CommentLike() {
    }

    public CommentLike(Long commentId, Long memberId) {
        this.id = new Key(commentId, memberId);
    }

    public Key getId() { return id; }
}
