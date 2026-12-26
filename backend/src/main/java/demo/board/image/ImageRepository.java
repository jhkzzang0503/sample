package demo.board.image;

import java.time.LocalDateTime;
import java.util.Collection;
import java.util.List;
import java.util.Optional;
import org.springframework.data.jpa.repository.JpaRepository;
import org.springframework.data.jpa.repository.Modifying;
import org.springframework.data.jpa.repository.Query;
import org.springframework.data.repository.query.Param;
import org.springframework.transaction.annotation.Transactional;

/**
 * 사진 행의 상태(임시 → 쓰는 중 · 삭제)는 모두 「조건이 붙은 한 문장」으로 바꾸고 바뀐 행 수를 확인한다 (#1118).
 * 읽고 나서 고치는 두 단계로 하지 않으므로, 버리기 · 정리 · 글에 붙이기 · 프로필 저장이 겹쳐도 한 쪽만 이기고 진 쪽은 0 행을 돌려받는다.
 */
public interface ImageRepository extends JpaRepository<Image, Long> {

    Optional<Image> findByStoredName(String storedName);

    List<Image> findByPostIdOrderBySortOrderAscIdAsc(Long postId);

    /** 내가 올렸지만 아직 쓰지 않는 임시 사진 수 (남용 한도용). */
    long countByOwnerIdAndUsedFalse(Long ownerId);

    /** 내 임시 사진 중 가장 오래된 것 — 한도에 닿으면 이것부터 비운다. */
    Optional<Image> findFirstByOwnerIdAndUsedFalseOrderByIdAsc(Long ownerId);

    boolean existsByStoredName(String storedName);

    /** 기한이 지난 임시 사진. */
    List<Image> findByUsedFalseAndCreatedAtBefore(LocalDateTime cutoff);

    /** 글에 붙인다 — 내 글 사진이고, 아직 안 쓰거나 이 글에 이미 붙은 것만. 0 이면 못 붙인 것(남의 것 · 이미 다른 글에 붙음 · 버려짐 · 밀려남). */
    @Transactional
    @Modifying(flushAutomatically = true)
    @Query("update Image i set i.used = true, i.postId = :postId, i.sortOrder = :sortOrder "
            + "where i.id = :id and i.ownerId = :owner and i.kind = 'POST' and (i.used = false or i.postId = :postId)")
    int claimForPost(@Param("id") Long id, @Param("owner") Long owner, @Param("postId") Long postId, @Param("sortOrder") int sortOrder);

    /** 프로필 사진으로 쓴다 — 내 프로필 사진이고 아직 안 쓰는 것만. 0 이면 못 쓴 것. */
    @Transactional
    @Modifying(flushAutomatically = true)
    @Query("update Image i set i.used = true where i.id = :id and i.ownerId = :owner and i.kind = 'PROFILE' and i.used = false")
    int claimForProfile(@Param("id") Long id, @Param("owner") Long owner);

    /** 쓰지 않는 임시 사진만 지운다(올린 사람 확인 없이 — 정리 · 한도 비우기용). 0 이면 그 사이 쓰이거나 이미 지워진 것. */
    @Transactional
    @Modifying(flushAutomatically = true)
    @Query("delete from Image i where i.id = :id and i.used = false")
    int deleteIfTemp(@Param("id") Long id);

    /** 내가 올린 쓰지 않는 임시 사진만 버린다. */
    @Transactional
    @Modifying(flushAutomatically = true)
    @Query("delete from Image i where i.id = :id and i.ownerId = :owner and i.used = false")
    int discardTemp(@Param("id") Long id, @Param("owner") Long owner);

    /** 글에서 빠진 사진을 지운다 — 그 글에 붙은 것만. */
    @Transactional
    @Modifying(flushAutomatically = true)
    @Query("delete from Image i where i.postId = :postId and i.id in :ids")
    int deleteFromPost(@Param("postId") Long postId, @Param("ids") Collection<Long> ids);
}
