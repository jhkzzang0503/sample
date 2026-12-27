package demo.board.member;

import java.util.List;
import org.springframework.data.domain.Page;

/** 내 활동 목록 한 쪽 (#1125) — page 는 0부터. 글 목록(PostPage)과 같은 모양이다. */
public record MyActivityPage<T>(List<T> content, long totalElements, int totalPages, int page, int size) {

    static <T> MyActivityPage<T> of(Page<T> p) {
        return new MyActivityPage<>(p.getContent(), p.getTotalElements(), p.getTotalPages(), p.getNumber(), p.getSize());
    }
}
