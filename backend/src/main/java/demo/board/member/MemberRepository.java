package demo.board.member;

import jakarta.persistence.LockModeType;
import java.util.Optional;
import org.springframework.data.domain.Page;
import org.springframework.data.domain.Pageable;
import org.springframework.data.jpa.repository.JpaRepository;
import org.springframework.data.jpa.repository.Lock;
import org.springframework.data.jpa.repository.Modifying;
import org.springframework.data.jpa.repository.Query;
import org.springframework.data.repository.query.Param;
import org.springframework.transaction.annotation.Transactional;

public interface MemberRepository extends JpaRepository<Member, Long> {

    Optional<Member> findByLoginId(String loginId);

    /** 내 정보 저장 — 같은 회원의 저장이 겹치면 줄을 세운다(옛 사진을 둘이 함께 지우거나 새 사진을 놓치지 않게) (#1118). */
    @Lock(LockModeType.PESSIMISTIC_WRITE)
    @Query("select m from Member m where m.id = :id")
    Optional<Member> findByIdForUpdate(@Param("id") Long id);

    /** 이용 정지 여부만 읽는다 (#1128) — 요청마다 확인하는 자리라 행 전체를 읽지 않는다. 없는 회원이면 빈 값. */
    @Query("select m.suspended from Member m where m.id = :id")
    Optional<Boolean> suspendedOf(@Param("id") Long id);

    /** 정지 · 해제 (#1128) — 바뀐 행 수를 돌려준다. */
    @Transactional
    @Modifying(clearAutomatically = true)
    @Query("update Member m set m.suspended = :suspended where m.id = :id")
    int setSuspended(@Param("id") Long id, @Param("suspended") boolean suspended);

    boolean existsByLoginId(String loginId);

    /**
     * 관리자 화면의 회원 목록 (#1128) — 닉네임에 pattern(소문자 · % 로 감싼 것 · 이스케이프는 !)이 들어간 회원을
     * 신고를 많이 받은 순으로, 같으면 먼저 가입한 순으로. 받은 신고 수는 정렬에만 쓰고 줄마다 따로 묻지 않는다.
     */
    @Query(value = "select m from Member m where lower(m.nickname) like :pattern escape '!' "
            + "order by (select count(r) from Report r where r.targetAuthorId = m.id) desc, m.id asc",
            countQuery = "select count(m) from Member m where lower(m.nickname) like :pattern escape '!'")
    Page<Member> adminList(@Param("pattern") String pattern, Pageable page);

    boolean existsByNickname(String nickname);

    boolean existsByNicknameAndIdNot(String nickname, Long id);
}
