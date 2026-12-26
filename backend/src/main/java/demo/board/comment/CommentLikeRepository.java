package demo.board.comment;

import java.util.Collection;
import java.util.List;
import org.springframework.data.jpa.repository.JpaRepository;
import org.springframework.data.jpa.repository.Modifying;
import org.springframework.data.jpa.repository.Query;
import org.springframework.data.repository.query.Param;
import org.springframework.transaction.annotation.Transactional;

public interface CommentLikeRepository extends JpaRepository<CommentLike, CommentLike.Key> {

    /** 한 댓글의 공감 수. */
    long countById_CommentId(Long commentId);

    /** 여러 댓글의 공감 수를 한 번에 — [댓글 id, 수]. 공감 없는 댓글은 나오지 않는다. */
    @Query("select l.id.commentId, count(l) from CommentLike l where l.id.commentId in :ids group by l.id.commentId")
    List<Object[]> countsOf(@Param("ids") Collection<Long> ids);

    /** 이 회원이 공감한 댓글 id 들(주어진 것 중). */
    @Query("select l.id.commentId from CommentLike l where l.id.memberId = :memberId and l.id.commentId in :ids")
    List<Long> likedBy(@Param("memberId") Long memberId, @Param("ids") Collection<Long> ids);

    /** 취소 — 없어도 오류가 아니다(여러 번 보내도 결과가 같다). */
    @Transactional
    @Modifying(clearAutomatically = true)
    @Query("delete from CommentLike l where l.id.commentId = :commentId and l.id.memberId = :memberId")
    int remove(@Param("commentId") Long commentId, @Param("memberId") Long memberId);

    /** 댓글을 지운 표시로 바꿀 때 그 댓글의 공감을 모두 지운다. */
    @Transactional
    @Modifying(clearAutomatically = true)
    @Query("delete from CommentLike l where l.id.commentId = :commentId")
    int removeAll(@Param("commentId") Long commentId);
}
