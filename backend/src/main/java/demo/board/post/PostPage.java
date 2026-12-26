package demo.board.post;

import java.util.List;
import org.springframework.data.domain.Page;

/** 글 목록 한 페이지 응답 (#134). page 는 0부터. */
public record PostPage(List<Post> content, long totalElements, int totalPages, int page, int size) {

    public static PostPage of(Page<Post> p) {
        return new PostPage(p.getContent(), p.getTotalElements(), p.getTotalPages(), p.getNumber(), p.getSize());
    }
}
