package demo.board;

import org.springframework.data.domain.Page;
import org.springframework.data.domain.Pageable;
import org.springframework.data.jpa.repository.EntityGraph;
import java.util.List;
import org.springframework.data.jpa.repository.JpaRepository;
import org.springframework.data.jpa.repository.Query;

public interface PostRepository extends JpaRepository<Post, Long> {

    /** 숨기지 않은 게시판의 최신 글(id 큰 것)부터 한 페이지 (#134 · #1113). */
    @EntityGraph(attributePaths = {"member", "board"}) // 작성자 · 게시판을 한 번에 읽는다 (글마다 따로 읽지 않게)
    Page<Post> findByBoardHiddenFalseOrderByIdDesc(Pageable pageable);

    /** 한 게시판의 최신 글부터 한 페이지 (#1113). */
    @EntityGraph(attributePaths = {"member", "board"})
    Page<Post> findByBoard_IdOrderByIdDesc(Long boardId, Pageable pageable);

    /** 게시판마다 글 수 — [게시판 번호, 개수]. 글이 없는 게시판은 나오지 않는다 (#1114). */
    @Query("select p.board.id, count(p) from Post p group by p.board.id")
    List<Object[]> countByBoard();

    long countByBoard_Id(Long boardId);
}
