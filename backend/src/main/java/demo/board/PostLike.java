package demo.board;

import jakarta.persistence.Column;
import jakarta.persistence.Embeddable;
import jakarta.persistence.EmbeddedId;
import jakarta.persistence.Entity;
import java.io.Serializable;

/** 글 공감 한 건 (#1116) — (글, 회원) 이 기본 키라 같은 사람이 같은 글에 두 번 들어갈 수 없다. */
@Entity
public class PostLike {

    @Embeddable
    public record Key(@Column(name = "post_id") Long postId, @Column(name = "member_id") Long memberId) implements Serializable {
    }

    @EmbeddedId
    private Key id;

    protected PostLike() {
    }

    public PostLike(Long postId, Long memberId) {
        this.id = new Key(postId, memberId);
    }

    public Key getId() { return id; }
}
