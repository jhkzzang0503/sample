package demo.board;

import java.util.List;
import org.springframework.data.domain.Pageable;
import org.springframework.data.jpa.repository.JpaRepository;
import org.springframework.data.jpa.repository.Query;

public interface AdminActionRepository extends JpaRepository<AdminAction, Long> {

    /** 최근 기록부터 (#1128). */
    @Query("select a from AdminAction a order by a.id desc")
    List<AdminAction> recent(Pageable page);
}
