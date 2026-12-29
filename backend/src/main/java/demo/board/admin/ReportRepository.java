package demo.board.admin;

import jakarta.persistence.LockModeType;
import java.time.Instant;
import java.util.Collection;
import java.util.List;
import java.util.Optional;
import org.springframework.data.domain.Page;
import org.springframework.data.domain.Pageable;
import org.springframework.data.jpa.repository.JpaRepository;
import org.springframework.data.jpa.repository.Lock;
import org.springframework.data.jpa.repository.Modifying;
import org.springframework.data.jpa.repository.Query;
import org.springframework.data.repository.query.Param;
import org.springframework.transaction.annotation.Transactional;

public interface ReportRepository extends JpaRepository<Report, Long> {

    boolean existsByReporterIdAndPostId(Long reporterId, Long postId);

    boolean existsByReporterIdAndCommentId(Long reporterId, Long commentId);

    /** 신고 한 줄을 쓰기 잠금으로 읽는다 (#1128) — 두 관리자가 같은 신고를 동시에 처리해도 차례로 일어난다. 트랜잭션 안에서만 쓴다. */
    @Lock(LockModeType.PESSIMISTIC_WRITE)
    @Query("select r from Report r where r.id = :id")
    Optional<Report> lockById(@Param("id") Long id);

    /** 신고가 가리키는 대상 [종류, 글 번호, 댓글 번호] — 잠그지 않고 읽는다(대상을 먼저 잠그기 위해). 없으면 빈 목록. */
    @Query("select r.targetKind, r.postId, r.commentId from Report r where r.id = :id")
    List<Object[]> targetOf(@Param("id") Long id);

    /**
     * 관리자 화면의 신고 순서 (#1128) — 기다리는 것을 먼저(그 안에서는 오래된 것부터), 처리한 것은 최신순으로 뒤에.
     * 오래 묵은 「기다림」이 뒤로 밀려 안 보이는 일이 없다.
     */
    @Query(value = "select r from Report r order by case when r.status = 'WAIT' then 0 else 1 end, "
            + "case when r.status = 'WAIT' then r.id end asc, r.id desc",
            countQuery = "select count(r) from Report r")
    Page<Report> queue(Pageable page);

    /** 처리 기다리는 신고 수. */
    long countByStatus(String status);

    /** 메뉴에 붙일 처리 기다리는 신고 수 (#1363) — 30초마다 도는 확인이라 max 건까지만 센다. */
    @Query(value = "select count(*) from (select 1 from report where status = 'WAIT' limit :max) t", nativeQuery = true)
    long countWaiting(@Param("max") int max);

    /** 처리 상태 바꾸기 (#1128) — 바뀐 행 수를 돌려준다. 처리자 · 시각은 기다림으로 되돌릴 때 비운다. */
    @Transactional
    @Modifying(clearAutomatically = true, flushAutomatically = true)
    @Query("update Report r set r.status = :to, r.handledBy = :by, r.handledAt = :at where r.id = :id")
    int mark(@Param("id") Long id, @Param("to") String to, @Param("by") Long by, @Param("at") Instant at);

    /** 같은 글에 대한 신고 중 from 상태인 것을 모두 to 로 — 글을 숨기면 같은 글의 기다리는 신고도 함께 처리된다. */
    @Transactional
    @Modifying(clearAutomatically = true, flushAutomatically = true)
    @Query("update Report r set r.status = :to, r.handledBy = :by, r.handledAt = :at where r.postId = :postId and r.status = :from")
    int markPost(@Param("postId") Long postId, @Param("from") String from, @Param("to") String to,
                 @Param("by") Long by, @Param("at") Instant at);

    @Transactional
    @Modifying(clearAutomatically = true, flushAutomatically = true)
    @Query("update Report r set r.status = :to, r.handledBy = :by, r.handledAt = :at where r.commentId = :commentId and r.status = :from")
    int markComment(@Param("commentId") Long commentId, @Param("from") String from, @Param("to") String to,
                    @Param("by") Long by, @Param("at") Instant at);

    /** 회원마다 받은 신고 수 — [회원 번호, 개수]. 신고받은 적 없는 회원은 나오지 않는다. */
    @Query("select r.targetAuthorId, count(r) from Report r where r.targetAuthorId in :ids group by r.targetAuthorId")
    List<Object[]> countsByAuthor(@Param("ids") Collection<Long> ids);
}
