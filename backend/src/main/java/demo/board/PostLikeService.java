package demo.board;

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

    public PostLikeService(PostRepository posts, PostLikeRepository likes) {
        this.posts = posts;
        this.likes = likes;
    }

    /** 반응을 고른다 — 없으면 넣고, 다른 종류가 있으면 바꾸고(행은 두고 종류만 고침), 같으면 그대로 둔다(한 사람 한 글 하나). 무엇이 일어났는지 돌려준다. */
    @Transactional
    public ReactionChange set(Long postId, Long memberId, ReactionKind kind) {
        lockVisiblePost(postId);
        PostLike.Key key = new PostLike.Key(postId, memberId);
        PostLike have = likes.findById(key).orElse(null);
        if (have == null) {
            likes.saveAndFlush(new PostLike(postId, memberId, kind));
            return new ReactionChange(null, kind);
        }
        ReactionKind before = have.getKind();
        if (before != kind) {
            have.setKind(kind);
            likes.flush();
        }
        return new ReactionChange(before, kind);
    }

    /**
     * 반응을 지운다 — 고르기와 같은 글 행 잠금 아래에서 하므로 바꾸기 · 지우기가 겹쳐도 차례로 일어난다.
     * 반응이 없었어도 오류가 아니다(before 가 null 인 결과).
     */
    @Transactional
    public ReactionChange clear(Long postId, Long memberId) {
        lockVisiblePost(postId);
        PostLike.Key key = new PostLike.Key(postId, memberId);
        ReactionKind before = likes.findById(key).map(PostLike::getKind).orElse(null);
        if (before != null) {
            likes.remove(postId, memberId);
        }
        return new ReactionChange(before, null);
    }

    private void lockVisiblePost(Long postId) {
        posts.findForUpdate(postId).filter(p -> !p.inHiddenBoard())
                .orElseThrow(() -> new ResponseStatusException(HttpStatus.NOT_FOUND, "글이 없습니다"));
    }
}
