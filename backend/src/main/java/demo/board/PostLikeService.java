package demo.board;

import org.springframework.http.HttpStatus;
import org.springframework.stereotype.Service;
import org.springframework.transaction.annotation.Transactional;
import org.springframework.web.server.ResponseStatusException;

/**
 * 공감 넣기 (#1116) — 짧은 트랜잭션에서 글 행을 쓰기 잠금으로 읽고 넣는다.
 * 글 삭제도 같은 행을 잠그므로 둘이 겹쳐도 차례로 일어난다: 삭제가 먼저면 글이 없어 404, 공감이 먼저면 삭제가 공감도 함께 지운다
 * (없는 글에 공감 행이 남지 않는다). 같은 사람의 겹친 요청은 잠금 덕에 차례로 오고, 뒤 요청은 이미 있음을 보고 넘어간다.
 * 기본 키 위반이 나더라도 이 트랜잭션은 그대로 닫히고, 다시 확인하는 일은 부른 쪽(컨트롤러)이 트랜잭션 밖에서 한다.
 */
@Service
public class PostLikeService {

    private final PostRepository posts;
    private final PostLikeRepository likes;
    private final NotificationService alerts;

    public PostLikeService(PostRepository posts, PostLikeRepository likes, NotificationService alerts) {
        this.posts = posts;
        this.likes = likes;
        this.alerts = alerts;
    }

    @Transactional
    public void add(Long postId, Long memberId) {
        Post post = posts.findForUpdate(postId).filter(p -> !p.inHiddenBoard())
                .orElseThrow(() -> new ResponseStatusException(HttpStatus.NOT_FOUND, "글이 없습니다"));
        PostLike.Key key = new PostLike.Key(postId, memberId);
        if (!likes.existsById(key)) {
            likes.saveAndFlush(new PostLike(postId, memberId));
            alerts.liked(postId, post.memberId(), memberId); // 같은 트랜잭션 · 같은 잠금 안에서 (#1120)
        }
    }

    /**
     * 공감 취소 (#1120) — 켜기와 같은 글 행 잠금 안에서 공감 행과 아직 안 읽은 알림을 함께 지운다.
     * 「공감이 있으면 알림도 있고 · 없으면 안 읽은 알림도 없다」가 취소와 재공감이 겹쳐도 깨지지 않는다.
     * 글이 없으면 404 (취소는 공감하지 않은 글이어도 같은 응답).
     */
    @Transactional
    public void remove(Long postId, Long memberId) {
        posts.findForUpdate(postId).filter(p -> !p.inHiddenBoard())
                .orElseThrow(() -> new ResponseStatusException(HttpStatus.NOT_FOUND, "글이 없습니다"));
        likes.remove(postId, memberId);
        alerts.unliked(postId, memberId);
    }
}
