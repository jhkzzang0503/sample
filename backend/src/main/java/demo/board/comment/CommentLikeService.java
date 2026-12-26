package demo.board.comment;

import demo.board.notify.NotificationService;
import demo.board.post.PostRepository;
import org.springframework.http.HttpStatus;
import org.springframework.stereotype.Service;
import org.springframework.transaction.annotation.Transactional;
import org.springframework.web.server.ResponseStatusException;

/**
 * 댓글 공감 켜기 · 취소 (#1119) — 짧은 트랜잭션에서 댓글 행을 쓰기 잠금으로 읽고 바꾼다(글 공감 #1116 과 같은 방식 · 글 행은 잠그지 않는다).
 * 켜기와 취소가 같은 잠금 안에서 일어나므로, 댓글 지우기(같은 행을 바꾼다)와 겹쳐도 차례로 일어난다:
 * 지우기가 먼저면 지운 댓글이라 404, 공감이 먼저면 지우기가 공감도 함께 지운다. 같은 사람의 겹친 요청도 차례로 와서 뒤 요청은 이미 있음 · 없음을 보고 넘어간다.
 * 무슨 일이 일어났는지(새로 생김 · 그대로 · 취소됨 · 없었음)를 돌려준다 — 알림(#1120)이 「새로 생김」일 때 이어 붙인다.
 */
@Service
public class CommentLikeService {

    /** 켜기: ADDED(새로 생김) · UNCHANGED(이미 있었음) · 취소: REMOVED(취소됨) · ABSENT(없었음). */
    public enum Result { ADDED, UNCHANGED, REMOVED, ABSENT }

    private final CommentRepository comments;
    private final PostRepository posts;
    private final CommentLikeRepository likes;
    private final NotificationService alerts;

    public CommentLikeService(CommentRepository comments, PostRepository posts, CommentLikeRepository likes,
                              NotificationService alerts) {
        this.comments = comments;
        this.posts = posts;
        this.likes = likes;
        this.alerts = alerts;
    }

    /** 댓글 행을 잠그고 읽는다 — 없거나 지웠거나 숨긴 게시판의 글에 달렸으면 404. 트랜잭션 안에서만 쓴다. */
    private Comment lockVisible(Long commentId) {
        Comment c = comments.lockById(commentId).filter(x -> !x.isGone())
                .orElseThrow(() -> new ResponseStatusException(HttpStatus.NOT_FOUND, CommentController.NO_COMMENT));
        if (comments.hiddenNow(commentId)) { // 잠금을 기다리는 사이 숨겼으면 숨긴 댓글에는 공감할 수 없다
            throw new ResponseStatusException(HttpStatus.NOT_FOUND, CommentController.NO_COMMENT);
        }
        posts.findById(c.getPostId()).filter(p -> !p.inHiddenBoard())
                .orElseThrow(() -> new ResponseStatusException(HttpStatus.NOT_FOUND, CommentController.NO_COMMENT));
        return c;
    }

    @Transactional
    public Result add(Long commentId, Long memberId) {
        Comment c = lockVisible(commentId);
        CommentLike.Key key = new CommentLike.Key(commentId, memberId);
        if (likes.existsById(key)) {
            return Result.UNCHANGED;
        }
        likes.saveAndFlush(new CommentLike(commentId, memberId));
        alerts.commentLiked(c, memberId); // 같은 트랜잭션 · 같은 댓글 잠금 안에서 (#1120)
        return Result.ADDED;
    }

    @Transactional
    public Result remove(Long commentId, Long memberId) {
        lockVisible(commentId);
        boolean removed = likes.remove(commentId, memberId) > 0;
        alerts.commentUnliked(commentId, memberId); // 안 읽은 알림만 거둔다 (#1120)
        return removed ? Result.REMOVED : Result.ABSENT;
    }
}
