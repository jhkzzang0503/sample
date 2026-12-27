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

    /** 게시판 행을 쓰기 잠금으로 읽는다 (#1285) — 두 관리자가 숨김을 동시에 바꿔도 차례로 일어난다. 트랜잭션 안에서만 쓴다. */
    @org.springframework.data.jpa.repository.Lock(jakarta.persistence.LockModeType.PESSIMISTIC_WRITE)
    @org.springframework.data.jpa.repository.Query("select b from Board b where b.id = :id")
    Optional<Board> lockById(@org.springframework.data.repository.query.Param("id") Long id);
}
