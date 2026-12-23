package demo.board;

import java.time.LocalDateTime;
import java.util.List;
import java.util.Optional;
import org.springframework.data.jpa.repository.JpaRepository;
import org.springframework.data.jpa.repository.Query;
import org.springframework.data.repository.query.Param;

public interface ImageRepository extends JpaRepository<Image, Long> {

    Optional<Image> findByStoredName(String storedName);

    List<Image> findByPostIdOrderBySortOrderAscIdAsc(Long postId);

    /** 내가 올렸지만 아직 글에 붙지 않았고 지금 프로필 사진도 아닌 임시 사진 수 (남용 한도용). */
    @Query("select count(i) from Image i where i.ownerId = :ownerId and i.postId is null "
            + "and not exists (select m.id from Member m where m.photoName = i.storedName)")
    long countTemp(@Param("ownerId") Long ownerId);

    boolean existsByStoredName(String storedName);

    /** 기한이 지난 임시 사진 — 글에 붙지 않았고 프로필 사진도 아닌 것. */
    @Query("select i from Image i where i.postId is null and i.createdAt < :cutoff "
            + "and not exists (select m.id from Member m where m.photoName = i.storedName)")
    List<Image> findExpiredTemp(@Param("cutoff") LocalDateTime cutoff);

    List<Image> findByOwnerIdAndKind(Long ownerId, String kind);
}
