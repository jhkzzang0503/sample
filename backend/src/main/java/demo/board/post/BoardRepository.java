package demo.board.post;

import java.util.List;
import java.util.Optional;
import org.springframework.data.jpa.repository.JpaRepository;

public interface BoardRepository extends JpaRepository<Board, Long> {

    /** 숨기지 않은 게시판만, 만든 차례로. */
    List<Board> findByHiddenFalseOrderByIdAsc();

    /** 숨긴 게시판은 없는 것과 같다. */
    Optional<Board> findByIdAndHiddenFalse(Long id);

    /** 숨기지 않은 게시판마다 글 수 (#1122 · 홈의 게시판 바로가기) — [번호, 이름, 글 수], 만든 차례로. 한 번의 질의로 센다. */
    @org.springframework.data.jpa.repository.Query("select b.id, b.name, count(p.id) from Board b left join Post p on p.board = b "
            + "where b.hidden = false group by b.id, b.name order by b.id")
    List<Object[]> countsOfVisible();

    boolean existsByName(String name);
}
