package demo.board;

import org.springframework.data.jpa.repository.JpaRepository;
import org.springframework.data.jpa.repository.Modifying;
import org.springframework.data.jpa.repository.Query;
import org.springframework.data.repository.query.Param;
import org.springframework.transaction.annotation.Transactional;

public interface PostLikeRepository extends JpaRepository<PostLike, PostLike.Key> {

    /** 한 글의 종류별 반응 수 (#1121) — 한 번의 질의로 센다. [종류, 개수]. */
    @Query("select l.kind, count(l) from PostLike l where l.id.postId = :postId group by l.kind")
    java.util.List<Object[]> countsByKind(@Param("postId") Long postId);

    /** 글쓴이가 받은 공감(LIKE) 수 (#1116 · 작성자 카드) — 도움돼요 · 재밌어요는 세지 않는다. 숨긴 게시판의 글은 세지 않는다. 한 번의 질의로 센다. */
    @Query("select count(l) from PostLike l, Post p where l.id.postId = p.id and p.member.id = :memberId and p.board.hidden = false and l.kind = demo.board.ReactionKind.LIKE")
    long countReceivedBy(@Param("memberId") Long memberId);

    /** 반응 취소 — 없어도 오류가 아니다(여러 번 보내도 결과가 같다). 지운 건수를 돌려준다. */
    @Transactional
    @Modifying(clearAutomatically = true)
    @Query("delete from PostLike l where l.id.postId = :postId and l.id.memberId = :memberId")
    int remove(@Param("postId") Long postId, @Param("memberId") Long memberId);
}
