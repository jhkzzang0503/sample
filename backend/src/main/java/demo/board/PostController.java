package demo.board;

import jakarta.validation.Valid;
import org.springframework.data.domain.PageRequest;
import org.springframework.http.HttpStatus;
import org.springframework.security.core.Authentication;
import org.springframework.security.core.annotation.AuthenticationPrincipal;
import org.springframework.web.bind.annotation.DeleteMapping;
import org.springframework.web.bind.annotation.GetMapping;
import org.springframework.web.bind.annotation.PathVariable;
import org.springframework.web.bind.annotation.PostMapping;
import org.springframework.web.bind.annotation.RequestBody;
import org.springframework.web.bind.annotation.RequestMapping;
import org.springframework.web.bind.annotation.RequestParam;
import org.springframework.web.bind.annotation.ResponseStatus;
import org.springframework.web.bind.annotation.RestController;
import org.springframework.web.server.ResponseStatusException;

@RestController
@RequestMapping("/api/posts")
public class PostController {

    private final PostRepository posts;
    private final MemberRepository members;
    private final BoardRepository boards;

    public PostController(PostRepository posts, MemberRepository members, BoardRepository boards) {
        this.posts = posts;
        this.members = members;
        this.boards = boards;
    }

    static final String NO_BOARD = "게시판이 없습니다";

    /** 관리자(ROLE_ADMIN) 인가. 역할은 로그인 때 AdminProperties 가 준다 (#1114). */
    static boolean isAdmin(Authentication auth) {
        return auth != null && auth.getAuthorities().stream().anyMatch(a -> "ROLE_ADMIN".equals(a.getAuthority()));
    }

    /** 숨긴 게시판과 없는 게시판은 같은 404 — 숨긴 게시판이 있다는 것이 드러나지 않게 한다. */
    private Board visibleBoard(Long id) {
        return boards.findByIdAndHiddenFalse(id)
                .orElseThrow(() -> new ResponseStatusException(HttpStatus.NOT_FOUND, NO_BOARD));
    }

    static final int MAX_SIZE = 50;

    /**
     * 목록 한 페이지 (#134). 최신 글부터, page 는 0부터, size 는 1~50.
     * page · size 없이 부르면 첫 10개. 마지막 페이지를 넘는 page 는 빈 목록.
     * board 를 주면 그 게시판만, 없으면 숨기지 않은 모든 게시판 (#1113). 숨긴 · 없는 게시판은 404.
     */
    @GetMapping
    public PostPage list(@RequestParam(defaultValue = "0") int page,
                         @RequestParam(defaultValue = "10") int size,
                         @RequestParam(required = false) Long board) {
        if (page < 0) {
            throw new ResponseStatusException(HttpStatus.BAD_REQUEST, "page 는 0 이상이어야 합니다");
        }
        if (size < 1 || size > MAX_SIZE) {
            throw new ResponseStatusException(HttpStatus.BAD_REQUEST, "size 는 1~" + MAX_SIZE + " 이어야 합니다");
        }
        PageRequest pr = PageRequest.of(page, size);
        if (board == null) {
            return PostPage.of(posts.findByBoardHiddenFalseOrderByIdDesc(pr));
        }
        return PostPage.of(posts.findByBoard_IdOrderByIdDesc(visibleBoard(board).getId(), pr));
    }

    @GetMapping("/{id}")
    public Post get(@PathVariable Long id) {
        return posts.findById(id).filter(p -> !p.inHiddenBoard())
                .orElseThrow(() -> new ResponseStatusException(HttpStatus.NOT_FOUND, "글이 없습니다"));
    }

    @PostMapping
    @ResponseStatus(HttpStatus.CREATED)
    public Post create(@Valid @RequestBody PostRequest req, @AuthenticationPrincipal MemberPrincipal me,
                       Authentication auth) {
        Board board = visibleBoard(req.boardId());
        // 관리자만 쓰는 게시판(공지)은 서버가 막는다 — 화면에서 숨기는 것과 별개 (SEC-007 · 008)
        if (board.isAdminOnly() && !isAdmin(auth)) {
            throw new ResponseStatusException(HttpStatus.FORBIDDEN, "관리자만 글을 쓸 수 있는 게시판입니다");
        }
        // 제목 앞뒤 공백은 지운다 (#45). 제목이 공백뿐이면 @NotBlank 가 400 으로 막는다
        // 작성자는 입력받지 않고 로그인 회원으로 저장한다 (#1071)
        Member member = members.findById(me.id())
                .orElseThrow(() -> new ResponseStatusException(HttpStatus.UNAUTHORIZED, "로그인이 필요합니다"));
        return posts.save(new Post(board, req.title().strip(), req.content(), member));
    }

    @DeleteMapping("/{id}")
    @ResponseStatus(HttpStatus.NO_CONTENT)
    public void delete(@PathVariable Long id) {
        Post p = posts.findById(id).filter(x -> !x.inHiddenBoard())
                .orElseThrow(() -> new ResponseStatusException(HttpStatus.NOT_FOUND, "글이 없습니다"));
        posts.delete(p);
    }
}
