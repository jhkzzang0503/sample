package demo.board.post;

import demo.board.comment.CommentRepository;
import demo.board.image.PostImages;
import demo.board.member.Member;
import demo.board.member.MemberPrincipal;
import demo.board.member.MemberRepository;
import jakarta.servlet.http.HttpSession;
import jakarta.validation.Valid;
import jakarta.validation.constraints.NotNull;
import java.time.Duration;
import java.time.LocalDateTime;
import java.util.List;
import org.springframework.dao.DataIntegrityViolationException;
import org.springframework.data.domain.PageRequest;
import org.springframework.data.domain.Sort;
import org.springframework.http.HttpStatus;
import org.springframework.security.core.Authentication;
import org.springframework.security.core.annotation.AuthenticationPrincipal;
import org.springframework.transaction.annotation.Transactional;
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
    private final CommentRepository comments;
    private final PostLikeRepository likes;
    private final PostLikeService likeService;
    private final PostImages postImages;
    private final PostSaveService saveService;
    private final PostSaveRepository saves;

    public PostController(PostRepository posts, MemberRepository members, BoardRepository boards, PostLikeRepository likes,
                          PostLikeService likeService,
                          CommentRepository comments, PostImages postImages,
                          PostSaveService saveService, PostSaveRepository saves) {
        this.posts = posts;
        this.members = members;
        this.boards = boards;
        this.likes = likes;
        this.likeService = likeService;
        this.comments = comments;
        this.postImages = postImages;
        this.saveService = saveService;
        this.saves = saves;
    }

    /** 「해결」 · 「답 기다림」을 쓰는 게시판 이름 (#1117) — 게시판 표에 따로 표시 칸을 두지 않고 이름으로 알아본다(화면 시안도 이름으로 색을 정한다). */
    static final String QUESTION_BOARD = "질문";

    public static final String NO_BOARD = "게시판이 없습니다";

    /** 관리자(ROLE_ADMIN) 인가. 역할은 로그인 때 AdminProperties 가 준다 (#1114). */
    public static boolean isAdmin(Authentication auth) {
        return auth != null && auth.getAuthorities().stream().anyMatch(a -> "ROLE_ADMIN".equals(a.getAuthority()));
    }

    /** 숨긴 게시판과 없는 게시판은 같은 404 — 숨긴 게시판이 있다는 것이 드러나지 않게 한다. */
    private Board visibleBoard(Long id) {
        return boards.findByIdAndHiddenFalse(id)
                .orElseThrow(() -> new ResponseStatusException(HttpStatus.NOT_FOUND, NO_BOARD));
    }

    public static final int MAX_SIZE = 50;

    /**
     * 목록 한 페이지 (#134). 최신 글부터, page 는 0부터, size 는 1~50.
     * page · size 없이 부르면 첫 10개. 마지막 페이지를 넘는 page 는 빈 목록.
     * board 를 주면 그 게시판만, 없으면 숨기지 않은 모든 게시판 (#1113). 숨긴 · 없는 게시판은 404.
     */
    @GetMapping
    public PostPage list(@RequestParam(defaultValue = "0") int page,
                         @RequestParam(defaultValue = "10") int size,
                         @RequestParam(required = false) Long board,
                         @RequestParam(required = false) String status) {
        if (page < 0) {
            throw new ResponseStatusException(HttpStatus.BAD_REQUEST, "page 는 0 이상이어야 합니다");
        }
        if (size < 1 || size > MAX_SIZE) {
            throw new ResponseStatusException(HttpStatus.BAD_REQUEST, "size 는 1~" + MAX_SIZE + " 이어야 합니다");
        }
        PageRequest pr = PageRequest.of(page, size);
        if (status != null) {
            // 질문 게시판의 거르기 (#1117) — waiting 은 해결 안 된 글 전부, solved 는 해결한 글
            if (!"waiting".equals(status) && !"solved".equals(status)) {
                throw new ResponseStatusException(HttpStatus.BAD_REQUEST, "status 는 waiting 또는 solved 여야 합니다");
            }
            Board q = questionBoard(board);
            return PostPage.of(posts.findByBoard_IdAndSolvedOrderByIdDesc(q.getId(), "solved".equals(status), pr));
        }
        if (board == null) {
            return PostPage.of(posts.findByBoardHiddenFalseOrderByIdDesc(pr));
        }
        return PostPage.of(posts.findByBoard_IdOrderByIdDesc(visibleBoard(board).getId(), pr));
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
        if (size < 1 || size > MAX_SIZE) {
            throw new ResponseStatusException(HttpStatus.BAD_REQUEST, "size 는 1~" + MAX_SIZE + " 이어야 합니다");
        }
        Long boardId = board == null ? null : visibleBoard(board).getId();
        return PostPage.of(posts.findAll(PostSearch.of(PostSearch.pattern(word), f, boardId),
                PageRequest.of(page, size, Sort.by(Sort.Direction.DESC, "id"))));
    }

    /** 질문 게시판만 받는다 — board 가 없거나 다른 게시판이면 400, 없는 · 숨긴 게시판은 404. */
    private Board questionBoard(Long boardId) {
        if (boardId == null) {
            throw new ResponseStatusException(HttpStatus.BAD_REQUEST, "게시판을 골라야 합니다");
        }
        Board b = visibleBoard(boardId);
        if (!QUESTION_BOARD.equals(b.getName())) {
            throw new ResponseStatusException(HttpStatus.BAD_REQUEST, "질문 게시판에서만 쓸 수 있습니다");
        }
        return b;
    }

    /** 질문 게시판 위 안내 띠의 숫자 (#1117) — 해결률(%)과 첫 답까지 걸린 시간의 가운데 값(분 · 답 달린 글이 없으면 null). */
    public record AnswerStats(long total, long solved, int solvedPercent, Long firstAnswerMinutes) {
    }

    @GetMapping("/answer-stats")
    public AnswerStats answerStats(@RequestParam(required = false) Long board) {
        Long id = questionBoard(board).getId();
        long total = posts.countByBoard_Id(id);
        long solved = posts.countByBoard_IdAndSolvedTrue(id);
        List<Long> minutes = comments.firstAnswers(id).stream()
                .map(r -> Math.max(0, Duration.between((LocalDateTime) r[0], (LocalDateTime) r[1]).toMinutes()))
                .sorted().toList();
        Long median = minutes.isEmpty() ? null : (minutes.get((minutes.size() - 1) / 2) + minutes.get(minutes.size() / 2)) / 2;
        return new AnswerStats(total, solved, total == 0 ? 0 : (int) Math.round(solved * 100.0 / total), median);
    }

    /** 해결 표시 요청 (#1117) */
    public record SolvedRequest(@NotNull(message = "해결 여부를 보내세요") Boolean solved) {
    }

    /** 해결 표시 · 풀기 (#1117) — 글쓴이만, 질문 게시판의 글만. 조회 수를 올리지 않는다. */
    @PutMapping("/{id}/solved")
    public PostResponse solved(@PathVariable Long id, @Valid @RequestBody SolvedRequest req,
                               @AuthenticationPrincipal MemberPrincipal me) {
        Post p = visiblePost(id);
        if (!p.writtenBy(me.id())) {
            throw new ResponseStatusException(HttpStatus.FORBIDDEN, "글쓴이만 해결로 표시할 수 있습니다");
        }
        if (!QUESTION_BOARD.equals(p.getBoardName())) {
            throw new ResponseStatusException(HttpStatus.BAD_REQUEST, "질문 게시판의 글만 해결로 표시할 수 있습니다");
        }
        if (posts.markSolved(id, req.solved()) == 0) {
            throw new ResponseStatusException(HttpStatus.NOT_FOUND, "글이 없습니다");
        }
        return response(visiblePost(id), me);
    }

    static final String NOT_MINE = "본인이 쓴 글만 고치거나 지울 수 있습니다";

    private Post visiblePost(Long id) {
        return posts.findById(id).filter(p -> !p.inHiddenBoard())
                .orElseThrow(() -> new ResponseStatusException(HttpStatus.NOT_FOUND, "글이 없습니다"));
    }

    private PostResponse response(Post p, MemberPrincipal me) {
        LikeResponse r = reactions(p.getId(), me.id());
        return PostResponse.of(p, me.id(), posts.countByMember_IdAndBoardHiddenFalse(p.memberId()),
                r.likeCount(), r.helpfulCount(), r.funnyCount(), r.myReaction(),
                likes.countReceivedBy(p.memberId()), postImages.of(p.getId()),
                saves.existsById(new PostSave.Key(p.getId(), me.id())));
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
    @Transactional
    public PostResponse create(@Valid @RequestBody PostRequest req, @AuthenticationPrincipal MemberPrincipal me,
                               Authentication auth) {
        Board board = writableBoard(req.boardId(), auth);
        // 제목 앞뒤 공백은 지운다 (#45). 제목이 공백뿐이면 @NotBlank 가 400 으로 막는다
        // 작성자는 입력받지 않고 로그인 회원으로 저장한다 (#1071)
        Member member = members.findById(me.id())
                .orElseThrow(() -> new ResponseStatusException(HttpStatus.UNAUTHORIZED, "로그인이 필요합니다"));
        Post saved = posts.save(new Post(board, req.title().strip(), req.content(), member));
        postImages.sync(saved.getId(), me.id(), req.imageIds()); // 사진이 틀리면 글도 저장되지 않는다(되돌림)
        return response(saved, me);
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
    @Transactional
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
        postImages.sync(id, me.id(), req.imageIds()); // imageIds 를 안 보내면 사진은 그대로
        return response(visiblePost(id), me);
    }

    @DeleteMapping("/{id}")
    @ResponseStatus(HttpStatus.NO_CONTENT)
    @Transactional
    public void delete(@PathVariable Long id, @AuthenticationPrincipal MemberPrincipal me) {
        // 글 행을 먼저 잠근다 — 같은 글을 고치는 요청(사진 붙이기)이 끝난 뒤에 사진 목록을 읽어야 파일이 남지 않는다 (#1118)
        Post p = posts.findForUpdate(id).filter(x -> !x.inHiddenBoard())
                .orElseThrow(() -> new ResponseStatusException(HttpStatus.NOT_FOUND, "글이 없습니다"));
        // 본인 글만 지운다 — 작성자가 없는 글은 아무도 지우지 못한다 (관리자가 남의 글을 다루는 것은 #1128)
        if (!p.writtenBy(me.id())) {
            throw new ResponseStatusException(HttpStatus.FORBIDDEN, NOT_MINE);
        }
        postImages.forgetFilesOf(id); // 사진 행은 글과 함께 DB 가 지우고, 파일은 커밋 뒤에 지운다 (#1118)
        posts.delete(p);
    }

    /** 한 글의 종류별 반응 수와 이 회원의 반응 (#1121). */
    private LikeResponse reactions(Long postId, Long meId) {
        long[] n = new long[ReactionKind.values().length];
        for (Object[] row : likes.countsByKind(postId)) {
            n[((ReactionKind) row[0]).ordinal()] = (Long) row[1];
        }
        String mine = likes.findById(new PostLike.Key(postId, meId)).map(l -> l.getKind().name()).orElse(null);
        return new LikeResponse(mine, n[ReactionKind.LIKE.ordinal()], n[ReactionKind.HELPFUL.ordinal()], n[ReactionKind.FUNNY.ordinal()]);
    }

    /**
     * 반응 고르기 (#1116 · #1121) — 공감 · 도움돼요 · 재밌어요 중 하나. 한 사람이 한 글에 하나만 남고,
     * 다른 것을 고르면 바뀌며 같은 것을 또 보내도 결과가 같다(여러 번 보내도 같음).
     * 동시에 두 요청이 들어와 기본 키가 겹치면 이미 있는 것으로 보고 다시 고르며, 그 사이 글이 지워졌으면 404.
     * 조회 수는 오르지 않는다. 자기 글에도 고를 수 있다.
     */
    @PutMapping("/{id}/reaction")
    public LikeResponse react(@PathVariable Long id, @Valid @RequestBody ReactionRequest req,
                              @AuthenticationPrincipal MemberPrincipal me) {
        visiblePost(id);
        try {
            likeService.set(id, me.id(), req.kind()); // 글 행을 잠그고 넣거나 바꾼다 — 글이 없으면 404
        } catch (DataIntegrityViolationException e) {
            // 기본 키가 겹쳤다면 같은 사람이 동시에 보낸 것 — 트랜잭션 밖에서 다시 한 번 한다. 그래도 안 되면 예상 밖이라 그대로 던진다
            visiblePost(id);
            try {
                likeService.set(id, me.id(), req.kind());
            } catch (DataIntegrityViolationException again) {
                if (!likes.existsById(new PostLike.Key(id, me.id()))) {
                    throw again;
                }
            }
        }
        return reactions(id, me.id());
    }

    /** 반응 취소 (#1121) — 반응하지 않은 글이어도 같은 응답이다. */
    @DeleteMapping("/{id}/reaction")
    public LikeResponse unreact(@PathVariable Long id, @AuthenticationPrincipal MemberPrincipal me) {
        likeService.clear(id, me.id()); // 글 행을 잠그고 지운다 — 바꾸기와 겹쳐도 차례로 일어난다. 글이 없으면 404
        return reactions(id, me.id());
    }

    /**
     * 글 저장 (#1126) — 내 「저장한 글」에 담는다. 같은 글을 또 보내도 결과가 같고 처음 저장한 시각이 그대로다(한 사람 한 글 한 건).
     * 글 행을 잠그고 넣으므로 글 삭제와 겹쳐도 차례로 일어난다 — 없는 글 · 숨긴 게시판의 글은 404. 조회 수는 오르지 않는다.
     */
    @PutMapping("/{id}/save")
    public PostSaveResponse save(@PathVariable Long id, @AuthenticationPrincipal MemberPrincipal me) {
        try {
            saveService.save(id, me.id());
        } catch (DataIntegrityViolationException e) {
            // 기본 키가 겹쳤다면 같은 사람이 동시에 보낸 것 — 트랜잭션 밖에서 다시 한 번 한다. 그래도 안 되면 예상 밖이라 그대로 던진다
            try {
                saveService.save(id, me.id());
            } catch (DataIntegrityViolationException again) {
                if (!saves.existsById(new PostSave.Key(id, me.id()))) {
                    throw again;
                }
            }
        }
        return new PostSaveResponse(true);
    }

    /** 저장 취소 (#1126) — 저장하지 않은 글 · 이미 지운 글 · 숨긴 게시판의 글이어도 오류가 아니다. */
    @DeleteMapping("/{id}/save")
    public PostSaveResponse unsave(@PathVariable Long id, @AuthenticationPrincipal MemberPrincipal me) {
        saves.remove(id, me.id());
        return new PostSaveResponse(false);
    }
}
