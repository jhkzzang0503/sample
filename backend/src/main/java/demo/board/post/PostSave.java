package demo.board.post;

import jakarta.persistence.Column;
import jakarta.persistence.Embeddable;
import jakarta.persistence.EmbeddedId;
import jakarta.persistence.Entity;
import java.io.Serializable;
import java.time.LocalDateTime;

/** 글 저장 한 건 (#1126) — (글, 회원) 이 기본 키라 같은 사람이 같은 글을 둘 이상 저장할 수 없다. 저장한 시각은 처음 저장한 때로 남는다. */
@Entity
public class PostSave {

    @Embeddable
    public record Key(@Column(name = "post_id") Long postId, @Column(name = "member_id") Long memberId) implements Serializable {
    }

    @EmbeddedId
    private Key id;

    @Column(name = "created_at", nullable = false, updatable = false)
    private LocalDateTime createdAt;

    protected PostSave() {
    }

    public PostSave(Long postId, Long memberId) {
        this.id = new Key(postId, memberId);
        this.createdAt = LocalDateTime.now();
    }

    public Key getId() { return id; }
    public LocalDateTime getCreatedAt() { return createdAt; }
}
