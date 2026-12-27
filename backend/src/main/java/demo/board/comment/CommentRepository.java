package demo.board.comment;

import jakarta.persistence.LockModeType;
import java.util.List;
import java.util.Optional;
import org.springframework.data.domain.Page;
import org.springframework.data.domain.Pageable;
import org.springframework.data.jpa.repository.EntityGraph;
import org.springframework.data.jpa.repository.JpaRepository;
import org.springframework.data.jpa.repository.Lock;
import org.springframework.data.jpa.repository.Modifying;
import org.springframework.data.jpa.repository.Query;
import org.springframework.data.repository.query.Param;
import org.springframework.transaction.annotation.Transactional;

public interface CommentRepository extends JpaRepository<Comment, Long> {

    /** 한 글의 댓글 전부(지운 것 포함), 쓴 차례로. 보여 줄 것을 고르는 것은 CommentController. */
    @EntityGraph(attributePaths = {"member"})
    List<Comment> findByPostIdOrderByIdAsc(Long postId);

    /** 부모 댓글을 잠그고 읽는다 — 답글을 달려는 사이 부모를 지우는 요청과 겹치지 않게 한다(지우기는 같은 행을 바꾸므로 기다린다). */
    @Lock(LockModeType.PESSIMISTIC_WRITE)
    @Query("select c from Comment c where c.id = :id")
    Optional<Comment> lockById(@Param("id") Long id);

    /** 댓글이 달린 글의 번호만 읽는다 (#1295) — 글을 댓글보다 먼저 잠그려고 잠그기 전에 묻는다. 엔티티로 읽지 않는다. 없는 댓글이면 빈 값. */
    @Query("select c.postId from Comment c where c.id = :id")
    Optional<Long> postIdOf(@Param("id") Long id);

    /**
     * 지금 숨겨져 있는가 (#1128) — 댓글을 잠근 뒤 **별도 질의**로 묻는다. 잠금을 기다리는 사이 숨김이 커밋됐어도 엔티티의 숨김 식(@Formula)은
     * 기다리기 전 시점으로 읽혀 옛 값일 수 있어서, 신고 · 공감처럼 숨긴 댓글에 붙으면 안 되는 쓰기는 이 값으로 다시 확인한다.
     */
    @Query(value = "select count(*) from comment_hidden where comment_id = :id", nativeQuery = true)
    long hiddenCount(@Param("id") Long id);

    /**
     * 관리자 신고 목록용 (#1285) — [번호, 글 번호, 지움, 숨김]. 엔티티로 읽으면 쓴 사람(member)을 댓글마다 따로 읽으므로 쓰는 값만 한 번에 읽는다.
     * 없는 댓글은 나오지 않는다.
     */
    @Query("select c.id, c.postId, c.deleted, c.hidden from Comment c where c.id in :ids")
    List<Object[]> statesOf(@Param("ids") java.util.Collection<Long> ids);

    default boolean hiddenNow(Long id) {
        return hiddenCount(id) > 0;
    }

    /**
     * 지운 표시 — 지워지지 않은 것만 바꾸고 바꾼 행 수를 돌려준다(0 이면 이미 지웠거나 없다).
     * 행을 없애지 않으므로 매달린 대댓글이 사라지지 않는다. 내용은 비운다.
     */
    @Transactional
    @Modifying(clearAutomatically = true)
    @Query("update Comment c set c.deleted = true, c.content = '' where c.id = :id and c.deleted = false")
    int markDeleted(@Param("id") Long id);

    /** 숨김 (#1128) — 지우지 않았고 아직 안 숨긴 댓글만 숨기고 바뀐 행 수를 돌려준다. 숨김 표시는 따로 둔 표(comment_hidden)에 한 줄이다. */
    @Transactional
    @Modifying(clearAutomatically = true, flushAutomatically = true)
    @Query(value = "insert into comment_hidden (comment_id) select c.id from post_comment c where c.id = :id and c.deleted = false "
            + "and not exists (select 1 from comment_hidden h where h.comment_id = c.id)", nativeQuery = true)
    int hide(@Param("id") Long id);

    /** 숨김 풀기 (#1128) — 바뀐 행 수를 돌려준다. */
    @Transactional
    @Modifying(clearAutomatically = true, flushAutomatically = true)
    @Query(value = "delete from comment_hidden where comment_id = :id", nativeQuery = true)
    int show(@Param("id") Long id);

    /** since 이후에 달린, 지우지 않은 댓글 수(대댓글 포함) — 숨긴 게시판의 글에 단 것은 세지 않는다 (#1122 · 홈 인사 카드). */
    @Query("select count(c) from Comment c, Post p where c.postId = p.id and p.board.hidden = false and c.deleted = false and c.hidden = false and c.createdAt >= :since")
    long countVisibleSince(@Param("since") java.time.LocalDateTime since);

    /** 한 회원이 since 이후에 쓴, 지우지 않은 댓글 수 — 숨긴 게시판은 세지 않는다 (#1122 · 이번 주 내 활동). */
    @Query("select count(c) from Comment c, Post p where c.postId = p.id and p.board.hidden = false and c.deleted = false and c.hidden = false "
            + "and c.member.id = :memberId and c.createdAt >= :since")
    long countByMemberSince(@Param("memberId") Long memberId, @Param("since") java.time.LocalDateTime since);

    /** 글의 해결률 · 첫 답 시각 계산용 — 지우지 않은 최상위 댓글 중 글쓴이가 아닌 사람의 것, 글마다 가장 이른 시각. */
    @Query("select p.createdAt, min(c.createdAt) from Comment c, Post p where c.postId = p.id and p.board.id = :boardId "
            + "and c.parentId is null and c.deleted = false and c.hidden = false and c.member.id <> p.member.id group by p.id, p.createdAt")
    List<Object[]> firstAnswers(@Param("boardId") Long boardId);

    /** 내가 쓴 댓글(지운 것 · 숨긴 게시판의 글에 단 것 제외) 최신부터 한 쪽 (#1125) — 글 제목 · 게시판 이름을 한 질의에서 함께 읽는다. */
    @Query(value = "select new demo.board.comment.MyComment(c.id, p.id, p.title, p.board.name, c.content, c.createdAt) "
            + "from Comment c, Post p where c.postId = p.id and c.member.id = :memberId and c.deleted = false and c.hidden = false and p.board.hidden = false "
            + "order by c.id desc",
            countQuery = "select count(c) from Comment c, Post p where c.postId = p.id and c.member.id = :memberId "
                    + "and c.deleted = false and c.hidden = false and p.board.hidden = false")
    Page<MyComment> mine(@Param("memberId") Long memberId, Pageable pageable);
}
