package demo.board.post;

import jakarta.persistence.LockModeType;
import java.time.Instant;
import java.util.List;
import java.util.Optional;
import org.springframework.data.domain.Page;
import org.springframework.data.domain.Pageable;
import org.springframework.data.jpa.repository.EntityGraph;
import java.util.List;
import org.springframework.data.jpa.repository.JpaRepository;
import org.springframework.data.jpa.repository.Lock;
import org.springframework.data.jpa.repository.Modifying;
import org.springframework.data.jpa.repository.JpaSpecificationExecutor;
import org.springframework.data.jpa.domain.Specification;
import org.springframework.data.jpa.repository.Query;
import org.springframework.data.repository.query.Param;
import org.springframework.transaction.annotation.Transactional;

public interface PostRepository extends JpaRepository<Post, Long>, JpaSpecificationExecutor<Post> {

    /** 검색 한 쪽 (#1124) — 작성자 · 게시판을 한 번에 읽는다(글마다 따로 읽지 않게). 조건은 PostSearch. */
    @Override
    @EntityGraph(attributePaths = {"member", "board"})
    Page<Post> findAll(Specification<Post> spec, Pageable pageable);

    /** 숨기지 않은 게시판의 최신 글(id 큰 것)부터 한 페이지 (#134 · #1113). */
    @EntityGraph(attributePaths = {"member", "board"}) // 작성자 · 게시판을 한 번에 읽는다 (글마다 따로 읽지 않게)
    Page<Post> findByBoardHiddenFalseOrderByIdDesc(Pageable pageable);

    /** 한 게시판의 최신 글부터 한 페이지 (#1113). */
    @EntityGraph(attributePaths = {"member", "board"})
    Page<Post> findByBoard_IdOrderByIdDesc(Long boardId, Pageable pageable);

    /** 조회 수를 DB 에서 1 더한다 (#1115) — 읽고 쓰는 사이에 겹쳐도 덜 세지 않고, 다른 칸은 건드리지 않는다. */
    @Transactional
    @Modifying(clearAutomatically = true)
    @Query("update Post p set p.viewCount = p.viewCount + 1 where p.id = :id")
    int addView(@Param("id") Long id);

    /**
     * 고치기 (#1115) — 글이 있을 때만 바꾼다. 다른 탭에서 먼저 지웠으면 0 을 돌려주고 아무것도 만들지 않는다
     * (읽어 둔 글을 save 하면 지워진 글이 새 번호로 되살아날 수 있다). 작성자 · 작성 시각 · 조회 수는 건드리지 않는다.
     */
    @Transactional
    @Modifying(clearAutomatically = true)
    @Query("update Post p set p.board = :board, p.title = :title, p.content = :content where p.id = :id")
    int edit(@Param("id") Long id, @Param("board") Board board, @Param("title") String title, @Param("content") String content);

    /** 한 회원이 쓴 글 수 (#1115 · 글 상세의 작성자 카드). 숨긴 게시판의 글은 세지 않는다. */
    long countByMember_IdAndBoardHiddenFalse(Long memberId);

    /** 한 게시판에서 해결 여부로 거른 최신 글 한 쪽 (#1117 · 질문 게시판의 「답 기다림」 = 해결 안 됨 · 「해결」). */
    @EntityGraph(attributePaths = {"member", "board"})
    Page<Post> findByBoard_IdAndSolvedOrderByIdDesc(Long boardId, boolean solved, Pageable pageable);

    long countByBoard_IdAndSolvedTrue(Long boardId);

    /** 해결 표시 (#1117) — 글이 있을 때만 바꾸고 행 수를 돌려준다(0 이면 그사이 지워진 글). 조회 수 · 다른 칸은 건드리지 않는다. */
    @Transactional
    @Modifying(clearAutomatically = true)
    @Query("update Post p set p.solved = :solved where p.id = :id")
    int markSolved(@Param("id") Long id, @Param("solved") boolean solved);

    /** 글 행을 쓰기 잠금으로 읽는다 (#1116) — 공감 넣기와 글 삭제가 같은 행을 잠가 차례로 하게 한다. 트랜잭션 안에서만 쓴다. */
    @Lock(LockModeType.PESSIMISTIC_WRITE)
    @Query("select p from Post p where p.id = :id")
    Optional<Post> findForUpdate(@Param("id") Long id);

    /**
     * 숨김 · 되살림 (#1128) — 숨긴 글은 엔티티 질의에서 빠지므로 원래 SQL 로 바꾼다. 바뀐 행 수를 돌려준다(0 이면 그사이 지워진 글).
     * 사진 파일은 그대로 두고, 사진을 내려주는 쪽이 글이 보이는지로 막는다 — 되살리면 바로 다시 열린다.
     */
    @Transactional
    @Modifying(clearAutomatically = true, flushAutomatically = true)
    @Query(value = "update post set hidden = :hidden where id = :id", nativeQuery = true)
    int setHidden(@Param("id") Long id, @Param("hidden") boolean hidden);

    /** 숨긴 글까지 포함해 글 행을 쓰기 잠금으로 읽고 지금 숨김 여부를 돌려준다 (#1128). 없으면 빈 값. 트랜잭션 안에서만 쓴다. */
    @Query(value = "select hidden from post where id = :id for update", nativeQuery = true)
    Optional<Boolean> lockHiddenOf(@Param("id") Long id);

    /** 이 중 지금 누구나 볼 수 있는 글의 번호 (#1128) — 숨긴 글(@SQLRestriction)과 숨긴 게시판의 글은 빠진다. 한 번에 묻는다. */
    @Query("select p.id from Post p where p.id in :ids and p.board.hidden = false")
    List<Long> visibleIds(@Param("ids") java.util.Collection<Long> ids);

    /** 게시판마다 글 수 — [게시판 번호, 개수]. 글이 없는 게시판은 나오지 않는다 (#1114). */
    @Query("select p.board.id, count(p) from Post p group by p.board.id")
    List<Object[]> countByBoard();

    /** 한 게시판의 글 수 (#1117 · 질문 게시판 해결률). */
    long countByBoard_Id(Long boardId);

    /**
     * 홈의 글 목록 (#1122) — 숨긴 게시판 · 관리자만 쓰는 게시판(공지)의 글은 빼고, 작성 시각이 since 이후인 것 중 공감(LIKE) + 댓글 수가 많은 순.
     * 동점은 최신 글 먼저. 수는 글을 읽는 같은 질의 안에서 센다(글마다 따로 묻지 않는다).
     */
    @EntityGraph(attributePaths = {"member", "board"})
    @Query("select p from Post p where p.board.hidden = false and p.board.adminOnly = false and p.createdAt >= :since "
            + "order by (p.likeCount + p.commentCount) desc, p.id desc")
    List<Post> homePopular(@Param("since") Instant since, Pageable pageable);

    /** 홈의 「댓글 많은」 (#1122) — since 이후 글 중 댓글이 많은 순, 동점은 최신 글 먼저. */
    @EntityGraph(attributePaths = {"member", "board"})
    @Query("select p from Post p where p.board.hidden = false and p.board.adminOnly = false and p.createdAt >= :since "
            + "order by p.commentCount desc, p.id desc")
    List<Post> homeMostCommented(@Param("since") Instant since, Pageable pageable);

    /** 홈의 「최신」 (#1122) — 숨긴 · 공지 게시판을 뺀 최신 글. */
    @EntityGraph(attributePaths = {"member", "board"})
    @Query("select p from Post p where p.board.hidden = false and p.board.adminOnly = false order by p.id desc")
    List<Post> homeLatest(Pageable pageable);

    /** 홈 목록에 나올 수 있는 글 번호를 큰 것부터 (#1123) — max() 는 글 전체를 읽어, 한 쪽(1건)만 기본 키 뒤에서부터 읽는다. */
    @Query("select p.id from Post p where p.board.hidden = false and p.board.adminOnly = false order by p.id desc")
    List<Long> homeLatestIds(Pageable pageable);

    /** 새 글 확인 (#1123) — [번호, 닉네임]. 기본 키 범위 조회라 읽는 양은 after 뒤의 글 수만큼이다. 내 글은 뺀다. */
    @Query("select p.id, p.member.nickname from Post p where p.id > :after and p.board.hidden = false and p.board.adminOnly = false "
            + "and p.member.id <> :me order by p.id desc")
    List<Object[]> homeNew(@Param("after") long after, @Param("me") Long me, Pageable pageable);

    /** 위와 같은 조건의 글 (#1123 · 알림을 눌렀을 때). */
    @EntityGraph(attributePaths = {"member", "board"})
    @Query("select p from Post p where p.id > :after and p.board.hidden = false and p.board.adminOnly = false "
            + "and p.member.id <> :me order by p.id desc")
    List<Post> homeAfter(@Param("after") long after, @Param("me") Long me, Pageable pageable);

    /** 홈의 공지 (#1122) — 관리자만 쓰는 게시판(숨기지 않은 것)의 최신 글. 이름이 아니라 표시로 알아본다. */
    @EntityGraph(attributePaths = {"member", "board"})
    @Query("select p from Post p where p.board.hidden = false and p.board.adminOnly = true order by p.id desc")
    List<Post> homeNotice(Pageable pageable);

    /** since 이후에 올라온 글 수 — 숨긴 게시판은 세지 않는다 (#1122 · 홈 인사 카드). */
    long countByBoardHiddenFalseAndCreatedAtGreaterThanEqual(Instant since);

    /** 한 회원이 since 이후에 쓴 글 수 — 숨긴 게시판은 세지 않는다 (#1122 · 이번 주 내 활동). */
    long countByMember_IdAndBoardHiddenFalseAndCreatedAtGreaterThanEqual(Long memberId, Instant since);

    /** 내가 쓴 글의 최신 글부터 한 쪽 (#1125) — 숨긴 게시판의 글은 뺀다. */
    @EntityGraph(attributePaths = {"member", "board"})
    Page<Post> findByMember_IdAndBoardHiddenFalseOrderByIdDesc(Long memberId, Pageable pageable);

    /** 내가 반응한(공감 · 도움돼요 · 재밌어요) 글의 최신 글부터 한 쪽 (#1125) — 숨긴 게시판의 글은 뺀다. 글이 지워지면 반응도 같이 지워진다. */
    @EntityGraph(attributePaths = {"member", "board"})
    @Query(value = "select p from Post p where p.board.hidden = false and exists "
            + "(select 1 from PostLike l where l.id.postId = p.id and l.id.memberId = :memberId) order by p.id desc",
            countQuery = "select count(p) from Post p where p.board.hidden = false and exists "
                    + "(select 1 from PostLike l where l.id.postId = p.id and l.id.memberId = :memberId)")
    Page<Post> reactedBy(@Param("memberId") Long memberId, Pageable pageable);
}
