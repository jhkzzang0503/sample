package demo.board;

import org.springframework.data.domain.Page;
import org.springframework.data.domain.Pageable;
import org.springframework.data.jpa.repository.JpaRepository;

public interface PostRepository extends JpaRepository<Post, Long> {

    /** 최신 글(id 큰 것)부터 한 페이지 (#134). */
    Page<Post> findAllByOrderByIdDesc(Pageable pageable);
}
