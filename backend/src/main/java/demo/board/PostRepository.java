package demo.board;

import org.springframework.data.domain.Page;
import org.springframework.data.domain.Pageable;
import org.springframework.data.jpa.repository.EntityGraph;
import org.springframework.data.jpa.repository.JpaRepository;
import org.springframework.data.jpa.repository.Modifying;
import org.springframework.data.jpa.repository.Query;
import org.springframework.data.repository.query.Param;
import org.springframework.transaction.annotation.Transactional;

public interface PostRepository extends JpaRepository<Post, Long> {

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

    /** 한 회원이 쓴 글 수 (#1115 · 글 상세의 작성자 카드). 숨긴 게시판의 글은 세지 않는다. */
    long countByMember_IdAndBoardHiddenFalse(Long memberId);
}
