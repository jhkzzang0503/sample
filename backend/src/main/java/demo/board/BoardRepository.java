package demo.board;

import java.util.List;
import java.util.Optional;
import org.springframework.data.jpa.repository.JpaRepository;

public interface BoardRepository extends JpaRepository<Board, Long> {

    /** 숨기지 않은 게시판만, 만든 차례로. */
    List<Board> findByHiddenFalseOrderByIdAsc();

    /** 숨긴 게시판은 없는 것과 같다. */
    Optional<Board> findByIdAndHiddenFalse(Long id);

    boolean existsByName(String name);
}
