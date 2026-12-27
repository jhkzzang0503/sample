package demo.board.member;

import demo.board.comment.CommentRepository;
import demo.board.comment.MyComment;
import demo.board.post.MySave;
import demo.board.post.PostController;
import demo.board.post.PostLikeRepository;
import demo.board.post.PostPage;
import demo.board.post.PostRepository;
import demo.board.post.PostSaveRepository;
import org.springframework.data.domain.PageRequest;
import org.springframework.http.HttpStatus;
import org.springframework.security.core.annotation.AuthenticationPrincipal;
import org.springframework.web.bind.annotation.GetMapping;
import org.springframework.web.bind.annotation.RequestMapping;
import org.springframework.web.bind.annotation.RequestParam;
import org.springframework.web.bind.annotation.RestController;
import org.springframework.web.server.ResponseStatusException;

/**
 * 내 활동 (#1125) — 내가 쓴 글 · 댓글 · 반응한 글 · 저장한 글. 모두 로그인한 본인 기준이고 요청에 회원 번호를 받지 않는다(남의 것은 볼 수 없다).
 * 숨긴 게시판의 글 · 지운 댓글 · 지운 글은 빠진다. 쪽 규칙은 글 목록과 같다(page 0부터 · size 1~50 · 기본 10).
 */
@RestController
@RequestMapping("/api/me")
public class MyActivityController {

    private final PostRepository posts;
    private final CommentRepository comments;
    private final PostLikeRepository likes;
    private final PostSaveRepository saves;

    public MyActivityController(PostRepository posts, CommentRepository comments, PostLikeRepository likes, PostSaveRepository saves) {
        this.posts = posts;
        this.comments = comments;
        this.likes = likes;
        this.saves = saves;
    }

    private static PageRequest paging(int page, int size) {
        if (page < 0) {
            throw new ResponseStatusException(HttpStatus.BAD_REQUEST, "page 는 0 이상이어야 합니다");
        }
        if (size < 1 || size > PostController.MAX_SIZE) {
            throw new ResponseStatusException(HttpStatus.BAD_REQUEST, "size 는 1~" + PostController.MAX_SIZE + " 이어야 합니다");
        }
        return PageRequest.of(page, size);
    }

    /** 내가 쓴 글 — 최신 글부터. */
    @GetMapping("/posts")
    public PostPage myPosts(@RequestParam(defaultValue = "0") int page, @RequestParam(defaultValue = "10") int size,
                            @AuthenticationPrincipal MemberPrincipal me) {
        return PostPage.of(posts.findByMember_IdAndBoardHiddenFalseOrderByIdDesc(me.id(), paging(page, size)));
    }

    /** 내가 쓴 댓글(대댓글 포함, 지운 것 제외) — 최신 댓글부터. */
    @GetMapping("/comments")
    public MyActivityPage<MyComment> myComments(@RequestParam(defaultValue = "0") int page, @RequestParam(defaultValue = "10") int size,
                                                @AuthenticationPrincipal MemberPrincipal me) {
        return MyActivityPage.of(comments.mine(me.id(), paging(page, size)));
    }

    /**
     * 내가 반응한 글 — 공감 · 도움돼요 · 재밌어요 모두. 반응한 시각을 저장하지 않으므로(post_like 에 시각 · 번호 칸이 없다)
     * 글 번호 큰 것(최신 글)부터 보인다.
     */
    @GetMapping("/likes")
    public PostPage myLikes(@RequestParam(defaultValue = "0") int page, @RequestParam(defaultValue = "10") int size,
                            @AuthenticationPrincipal MemberPrincipal me) {
        return PostPage.of(posts.reactedBy(me.id(), paging(page, size)));
    }

    /**
     * 내가 저장한 글 (#1126) — 최근 저장부터. 숨긴 게시판의 글은 빠지고(게시판이 다시 보이면 돌아온다) 지운 글은 저장도 함께 지워진다.
     * 요청에 회원 번호를 받지 않으므로 남의 저장 목록은 볼 수 없다.
     */
    @GetMapping("/saves")
    public MyActivityPage<MySave> mySaves(@RequestParam(defaultValue = "0") int page, @RequestParam(defaultValue = "10") int size,
                                          @AuthenticationPrincipal MemberPrincipal me) {
        return MyActivityPage.of(saves.mine(me.id(), paging(page, size)));
    }
}
