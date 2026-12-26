package demo.board.admin;

import org.springframework.data.domain.Page;
import org.springframework.data.domain.Pageable;
import org.springframework.data.jpa.repository.JpaRepository;
import org.springframework.data.jpa.repository.Query;

public interface AdminActionRepository extends JpaRepository<AdminAction, Long> {

    /** 최근 기록부터 (#1128). */
    @Query(value = "select a from AdminAction a order by a.id desc", countQuery = "select count(a) from AdminAction a")
    Page<AdminAction> page(Pageable page);
}
