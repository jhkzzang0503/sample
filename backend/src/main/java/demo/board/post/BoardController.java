package demo.board.post;

import java.util.List;
import org.springframework.security.core.Authentication;
import org.springframework.web.bind.annotation.GetMapping;
import org.springframework.web.bind.annotation.RequestMapping;
import org.springframework.web.bind.annotation.RestController;

/** 게시판 목록 (#1113). 숨긴 게시판은 나오지 않는다. */
@RestController
@RequestMapping("/api/boards")
public class BoardController {

    /**
     * writable — 지금 로그인한 회원이 글을 쓸 수 있는지. 화면은 이것으로 선택지만 정하고, 막는 것은 서버다.
     * adminOnly — 관리자만 쓰는 게시판인지(읽기용 표시). 화면이 공지 줄을 찾는 데만 쓰고, 쓰기를 막는 것은 서버다.
     * intro — 게시판 한 줄 소개(없으면 빈 글). 화면이 목록 위 카드에 보인다. */
    public record BoardView(Long id, String name, boolean writable, boolean adminOnly, String intro) {
    }

    private final BoardRepository boards;

    public BoardController(BoardRepository boards) {
        this.boards = boards;
    }

    @GetMapping
    public List<BoardView> list(Authentication auth) {
        boolean admin = PostController.isAdmin(auth);
        return boards.findByHiddenFalseOrderByIdAsc().stream()
                .map(b -> new BoardView(b.getId(), b.getName(), admin || !b.isAdminOnly(), b.isAdminOnly(), b.getIntro()))
                .toList();
    }
}
