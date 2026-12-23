package demo.board;

import org.springframework.http.HttpStatus;
import org.springframework.stereotype.Service;
import org.springframework.transaction.annotation.Transactional;
import org.springframework.web.server.ResponseStatusException;

/**
 * 댓글 공감 넣기 (#1119) — 짧은 트랜잭션에서 댓글 행을 쓰기 잠금으로 읽고 넣는다(글 공감 #1116 과 같은 방식).
 * 댓글 지우기도 같은 행을 바꾸므로 둘이 겹쳐도 차례로 일어난다: 지우기가 먼저면 지운 댓글이라 404, 공감이 먼저면 지우기가 공감도 함께 지운다.
 * 같은 사람의 겹친 요청은 잠금 덕에 차례로 오고, 뒤 요청은 이미 있음을 보고 넘어간다.
 */
@Service
public class CommentLikeService {

    private final CommentRepository comments;
    private final PostRepository posts;
    private final CommentLikeRepository likes;

    public CommentLikeService(CommentRepository comments, PostRepository posts, CommentLikeRepository likes) {
        this.comments = comments;
        this.posts = posts;
        this.likes = likes;
    }

    @Transactional
    public void add(Long commentId, Long memberId) {
        Comment c = comments.lockById(commentId).filter(x -> !x.isDeleted())
                .orElseThrow(() -> new ResponseStatusException(HttpStatus.NOT_FOUND, CommentController.NO_COMMENT));
        posts.findById(c.getPostId()).filter(p -> !p.inHiddenBoard())
                .orElseThrow(() -> new ResponseStatusException(HttpStatus.NOT_FOUND, CommentController.NO_COMMENT));
        CommentLike.Key key = new CommentLike.Key(commentId, memberId);
        if (!likes.existsById(key)) {
            likes.saveAndFlush(new CommentLike(commentId, memberId));
        }
    }
}
