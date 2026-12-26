package demo.board.post;

import org.springframework.data.domain.PageRequest;
import org.springframework.data.domain.Sort;
import org.springframework.http.HttpStatus;
import org.springframework.web.bind.annotation.GetMapping;
import org.springframework.web.bind.annotation.RequestMapping;
import org.springframework.web.bind.annotation.RequestParam;
import org.springframework.web.bind.annotation.RestController;
import org.springframework.web.server.ResponseStatusException;

/** 글 검색 주소 — 글 컨트롤러에서 뗐다(#1249). 주소는 그대로. */
@RestController
@RequestMapping("/api/posts")
public class PostSearchController {

    private final PostRepository posts;
    private final BoardRepository boards;

    public PostSearchController(PostRepository posts, BoardRepository boards) {
        this.posts = posts;
        this.boards = boards;
    }

    /**
     * 검색 (#1124) — q 를 제목 · 내용 · 작성자(닉네임)에서 찾는다. field 는 all(기본) · title · content · author.
     * q 는 앞뒤 공백을 뗀 뒤 1~50자(코드포인트) — 비었거나 길면 400. board 를 주면 그 게시판 안에서만, 숨긴 · 없는 게시판은 404.
     * 숨긴 게시판의 글은 나오지 않는다. 최신 글부터, page 는 0부터, size 는 1~50(기본 10).
     */
    @GetMapping("/search")
    public PostPage search(@RequestParam(required = false) String q,
                           @RequestParam(required = false) String field,
                           @RequestParam(required = false) Long board,
                           @RequestParam(defaultValue = "0") int page,
                           @RequestParam(defaultValue = "10") int size) {
        String word = q == null ? "" : q.strip();
        if (word.isEmpty()) {
            throw new ResponseStatusException(HttpStatus.BAD_REQUEST, "검색어를 한 글자 이상 적어 주세요");
        }
        if (word.codePointCount(0, word.length()) > PostSearch.Q_MAX) {
            throw new ResponseStatusException(HttpStatus.BAD_REQUEST, "검색어는 " + PostSearch.Q_MAX + "자 이하로 적어 주세요");
        }
        PostSearch.Field f = PostSearch.Field.of(field);
        if (f == null) {
            throw new ResponseStatusException(HttpStatus.BAD_REQUEST, "field 는 all · title · content · author 중 하나여야 합니다");
        }
        if (page < 0) {
            throw new ResponseStatusException(HttpStatus.BAD_REQUEST, "page 는 0 이상이어야 합니다");
        }
        if (size < 1 || size > PostController.MAX_SIZE) {
            throw new ResponseStatusException(HttpStatus.BAD_REQUEST, "size 는 1~" + PostController.MAX_SIZE + " 이어야 합니다");
        }
        Long boardId = board == null ? null : visibleBoard(board).getId();
        return PostPage.of(posts.findAll(PostSearch.of(PostSearch.pattern(word), f, boardId),
                PageRequest.of(page, size, Sort.by(Sort.Direction.DESC, "id"))));
    }

    /** 숨긴 게시판과 없는 게시판은 같은 404 — 숨긴 게시판이 있다는 것이 드러나지 않게 한다. */
    private Board visibleBoard(Long id) {
        return boards.findByIdAndHiddenFalse(id)
                .orElseThrow(() -> new ResponseStatusException(HttpStatus.NOT_FOUND, PostController.NO_BOARD));
    }
}
