package demo.board;

import jakarta.servlet.http.HttpSession;
import jakarta.validation.Valid;
import org.springframework.dao.DataIntegrityViolationException;
import org.springframework.data.domain.PageRequest;
import org.springframework.http.HttpStatus;
import org.springframework.security.core.Authentication;
import org.springframework.security.core.annotation.AuthenticationPrincipal;
import org.springframework.web.bind.annotation.DeleteMapping;
import org.springframework.web.bind.annotation.GetMapping;
import org.springframework.web.bind.annotation.PathVariable;
import org.springframework.web.bind.annotation.PostMapping;
import org.springframework.web.bind.annotation.PutMapping;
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
    private final PostLikeRepository likes;
    private final PostLikeService likeService;

    public PostController(PostRepository posts, MemberRepository members, BoardRepository boards, PostLikeRepository likes,
                          PostLikeService likeService) {
        this.posts = posts;
        this.members = members;
        this.boards = boards;
        this.likes = likes;
        this.likeService = likeService;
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

    static final String NOT_MINE = "본인이 쓴 글만 고치거나 지울 수 있습니다";

    private Post visiblePost(Long id) {
        return posts.findById(id).filter(p -> !p.inHiddenBoard())
                .orElseThrow(() -> new ResponseStatusException(HttpStatus.NOT_FOUND, "글이 없습니다"));
    }

    private PostResponse response(Post p, MemberPrincipal me) {
        return PostResponse.of(p, me.id(), posts.countByMember_IdAndBoardHiddenFalse(p.memberId()),
                likes.countById_PostId(p.getId()), likes.existsById(new PostLike.Key(p.getId(), me.id())),
                likes.countReceivedBy(p.memberId()));
    }

    /**
     * 글 한 건. 같은 세션이 30분 안에 다시 열면 조회 수를 더하지 않는다 (#1115).
     * count=false 면 세지 않는다 — 글 고치기 화면이 글을 불러올 때.
     */
    @GetMapping("/{id}")
    public PostResponse get(@PathVariable Long id, @RequestParam(defaultValue = "true") boolean count,
                            @AuthenticationPrincipal MemberPrincipal me, HttpSession session) {
        Post p = visiblePost(id);
        if (count && ViewDedupe.shouldCount(session, id, System.currentTimeMillis())) {
            posts.addView(id);
            p = visiblePost(id); // 더한 값을 다시 읽는다
        }
        return response(p, me);
    }

    @PostMapping
    @ResponseStatus(HttpStatus.CREATED)
    public PostResponse create(@Valid @RequestBody PostRequest req, @AuthenticationPrincipal MemberPrincipal me,
                               Authentication auth) {
        Board board = writableBoard(req.boardId(), auth);
        // 제목 앞뒤 공백은 지운다 (#45). 제목이 공백뿐이면 @NotBlank 가 400 으로 막는다
        // 작성자는 입력받지 않고 로그인 회원으로 저장한다 (#1071)
        Member member = members.findById(me.id())
                .orElseThrow(() -> new ResponseStatusException(HttpStatus.UNAUTHORIZED, "로그인이 필요합니다"));
        return response(posts.save(new Post(board, req.title().strip(), req.content(), member)), me);
    }

    /** 글을 올릴 수 있는 게시판 — 숨긴 · 없는 게시판은 404, 관리자만 쓰는 게시판(공지)은 일반 회원에게 403 (SEC-007 · 008). */
    private Board writableBoard(Long boardId, Authentication auth) {
        Board board = visibleBoard(boardId);
        if (board.isAdminOnly() && !isAdmin(auth)) {
            throw new ResponseStatusException(HttpStatus.FORBIDDEN, "관리자만 글을 쓸 수 있는 게시판입니다");
        }
        return board;
    }

    /** 고치기 (#1115) — 본인 글만. 게시판도 바꿀 수 있고, 옮겨 갈 게시판은 새로 쓸 때와 같은 규칙이다. */
    @PutMapping("/{id}")
    public PostResponse update(@PathVariable Long id, @Valid @RequestBody PostRequest req,
                               @AuthenticationPrincipal MemberPrincipal me, Authentication auth) {
        Post p = visiblePost(id);
        if (!p.writtenBy(me.id())) {
            throw new ResponseStatusException(HttpStatus.FORBIDDEN, NOT_MINE);
        }
        // 읽은 뒤 다른 탭에서 지웠으면 새로 만들지 않고 404 (save 는 지워진 글을 되살릴 수 있다)
        if (posts.edit(id, writableBoard(req.boardId(), auth), req.title().strip(), req.content()) == 0) {
            throw new ResponseStatusException(HttpStatus.NOT_FOUND, "글이 없습니다");
        }
        return response(visiblePost(id), me);
    }

    @DeleteMapping("/{id}")
    @ResponseStatus(HttpStatus.NO_CONTENT)
    public void delete(@PathVariable Long id, @AuthenticationPrincipal MemberPrincipal me) {
        Post p = visiblePost(id);
        // 본인 글만 지운다 — 작성자가 없는 글은 아무도 지우지 못한다 (관리자가 남의 글을 다루는 것은 #1128)
        if (!p.writtenBy(me.id())) {
            throw new ResponseStatusException(HttpStatus.FORBIDDEN, NOT_MINE);
        }
        posts.delete(p);
    }

    /**
     * 공감 켜기 (#1116) — 이미 공감했으면 그대로 두고 같은 응답을 준다(여러 번 보내도 결과가 같다).
     * 동시에 두 요청이 들어와 기본 키가 겹치면 「이미 공감함」으로 답하고, 그 사이 글이 지워졌으면 404.
     * 조회 수는 오르지 않는다. 자기 글 공감은 막지 않는다.
     */
    @PutMapping("/{id}/like")
    public LikeResponse like(@PathVariable Long id, @AuthenticationPrincipal MemberPrincipal me) {
        visiblePost(id);
        try {
            likeService.add(id, me.id()); // 글 행을 잠그고 넣는다 — 글이 없으면 404
        } catch (DataIntegrityViolationException e) {
            // 그래도 기본 키가 겹쳤다면 이미 공감한 것 — 트랜잭션 밖에서 다시 확인한다. 공감이 없으면 예상 밖이라 그대로 던진다
            if (!likes.existsById(new PostLike.Key(id, me.id()))) {
                visiblePost(id);
                throw e;
            }
        }
        return new LikeResponse(true, likes.countById_PostId(id));
    }

    /** 공감 취소 (#1116) — 공감하지 않은 글이어도 같은 응답이다. */
    @DeleteMapping("/{id}/like")
    public LikeResponse unlike(@PathVariable Long id, @AuthenticationPrincipal MemberPrincipal me) {
        visiblePost(id);
        likes.remove(id, me.id());
        return new LikeResponse(false, likes.countById_PostId(id));
    }
}
