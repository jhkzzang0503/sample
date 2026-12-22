package demo.board;

import org.springframework.data.domain.Page;
import org.springframework.data.domain.Pageable;
import org.springframework.data.jpa.repository.EntityGraph;
import org.springframework.data.jpa.repository.JpaRepository;

public interface PostRepository extends JpaRepository<Post, Long> {

    /** 숨기지 않은 게시판의 최신 글(id 큰 것)부터 한 페이지 (#134 · #1113). */
    @EntityGraph(attributePaths = {"member", "board"}) // 작성자 · 게시판을 한 번에 읽는다 (글마다 따로 읽지 않게)
    Page<Post> findByBoardHiddenFalseOrderByIdDesc(Pageable pageable);

    /** 한 게시판의 최신 글부터 한 페이지 (#1113). */
    @EntityGraph(attributePaths = {"member", "board"})
    Page<Post> findByBoard_IdOrderByIdDesc(Long boardId, Pageable pageable);
}
