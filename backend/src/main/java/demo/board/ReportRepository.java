package demo.board;

import jakarta.persistence.LockModeType;
import java.time.LocalDateTime;
import java.util.Collection;
import java.util.List;
import java.util.Optional;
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

    /** 최근 신고부터 (#1128 · 관리자 화면). */
    @Query("select r from Report r order by r.id desc")
    List<Report> recent(Pageable page);

    /** 처리 기다리는 신고 수. */
    long countByStatus(String status);

    /** 처리 상태 바꾸기 (#1128) — 바뀐 행 수를 돌려준다. 처리자 · 시각은 기다림으로 되돌릴 때 비운다. */
    @Transactional
    @Modifying(clearAutomatically = true, flushAutomatically = true)
    @Query("update Report r set r.status = :to, r.handledBy = :by, r.handledAt = :at where r.id = :id")
    int mark(@Param("id") Long id, @Param("to") String to, @Param("by") Long by, @Param("at") LocalDateTime at);

    /** 같은 글에 대한 신고 중 from 상태인 것을 모두 to 로 — 글을 숨기면 같은 글의 기다리는 신고도 함께 처리된다. */
    @Transactional
    @Modifying(clearAutomatically = true, flushAutomatically = true)
    @Query("update Report r set r.status = :to, r.handledBy = :by, r.handledAt = :at where r.postId = :postId and r.status = :from")
    int markPost(@Param("postId") Long postId, @Param("from") String from, @Param("to") String to,
                 @Param("by") Long by, @Param("at") LocalDateTime at);

    @Transactional
    @Modifying(clearAutomatically = true, flushAutomatically = true)
    @Query("update Report r set r.status = :to, r.handledBy = :by, r.handledAt = :at where r.commentId = :commentId and r.status = :from")
    int markComment(@Param("commentId") Long commentId, @Param("from") String from, @Param("to") String to,
                    @Param("by") Long by, @Param("at") LocalDateTime at);

    /** 회원마다 받은 신고 수 — [회원 번호, 개수]. 신고받은 적 없는 회원은 나오지 않는다. */
    @Query("select r.targetAuthorId, count(r) from Report r where r.targetAuthorId in :ids group by r.targetAuthorId")
    List<Object[]> countsByAuthor(@Param("ids") Collection<Long> ids);
}
