package demo.board.post;

import demo.board.notify.NotificationService;
import org.springframework.http.HttpStatus;
import org.springframework.stereotype.Service;
import org.springframework.transaction.annotation.Transactional;
import org.springframework.web.server.ResponseStatusException;

/**
 * 반응 고르기 (#1116 · #1121) — 짧은 트랜잭션에서 글 행을 쓰기 잠금으로 읽고 넣는다.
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

    /** 반응을 고른다 — 없으면 넣고, 다른 종류가 있으면 바꾸고(행은 두고 종류만 고침), 같으면 그대로 둔다(한 사람 한 글 하나). 무엇이 일어났는지 돌려준다. */
    @Transactional
    public ReactionChange set(Long postId, Long memberId, ReactionKind kind) {
        Post post = lockVisiblePost(postId);
        PostLike.Key key = new PostLike.Key(postId, memberId);
        PostLike have = likes.findById(key).orElse(null);
        if (have == null) {
            likes.saveAndFlush(new PostLike(postId, memberId, kind));
            return alert(post, memberId, new ReactionChange(null, kind));
        }
        ReactionKind before = have.getKind();
        if (before != kind) {
            have.setKind(kind);
            likes.flush();
        }
        return alert(post, memberId, new ReactionChange(before, kind));
    }

    /**
     * 반응을 지운다 — 고르기와 같은 글 행 잠금 아래에서 하므로 바꾸기 · 지우기가 겹쳐도 차례로 일어난다.
     * 반응이 없었어도 오류가 아니다(before 가 null 인 결과).
     */
    @Transactional
    public ReactionChange clear(Long postId, Long memberId) {
        Post post = lockVisiblePost(postId);
        PostLike.Key key = new PostLike.Key(postId, memberId);
        ReactionKind before = likes.findById(key).map(PostLike::getKind).orElse(null);
        if (before != null) {
            likes.remove(postId, memberId);
        }
        return alert(post, memberId, new ReactionChange(before, null));
    }

    /**
     * 알림은 「공감」만 (#1120) — 같은 트랜잭션 · 같은 글 잠금 안에서 반응이 바뀐 결과로 정한다.
     * 공감이 아니던 것이 공감이 되면 알리고(처음 · 도움돼요 → 공감), 공감이던 것이 공감이 아니게 되면(취소 · 도움돼요로 바꿈)
     * 아직 안 읽은 그 알림만 거둔다. 도움돼요 · 재밌어요는 알리지 않는다.
     */
    private ReactionChange alert(Post post, Long memberId, ReactionChange c) {
        boolean wasLike = c.before() == ReactionKind.LIKE;
        boolean isLike = c.after() == ReactionKind.LIKE;
        if (isLike && !wasLike) {
            alerts.liked(post.getId(), post.memberId(), memberId);
        } else if (wasLike && !isLike) {
            alerts.unliked(post.getId(), memberId);
        }
        return c;
    }

    private Post lockVisiblePost(Long postId) {
        return posts.findForUpdate(postId).filter(p -> !p.inHiddenBoard())
                .orElseThrow(() -> new ResponseStatusException(HttpStatus.NOT_FOUND, "글이 없습니다"));
    }

    /** 한 글의 종류별 반응 수와 이 회원의 반응 (#1121). */
    public LikeResponse reactions(Long postId, Long meId) {
        long[] n = new long[ReactionKind.values().length];
        for (Object[] row : likes.countsByKind(postId)) {
            n[((ReactionKind) row[0]).ordinal()] = (Long) row[1];
        }
        String mine = likes.findById(new PostLike.Key(postId, meId)).map(l -> l.getKind().name()).orElse(null);
        return new LikeResponse(mine, n[ReactionKind.LIKE.ordinal()], n[ReactionKind.HELPFUL.ordinal()], n[ReactionKind.FUNNY.ordinal()]);
    }
}
