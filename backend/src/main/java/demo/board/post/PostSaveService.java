package demo.board.post;

import org.springframework.http.HttpStatus;
import org.springframework.stereotype.Service;
import org.springframework.transaction.annotation.Transactional;
import org.springframework.web.server.ResponseStatusException;

/**
 * 글 저장 (#1126) — 짧은 트랜잭션에서 글 행을 쓰기 잠금으로 읽고 넣는다(PostLikeService 와 같은 방식).
 * 글 삭제도 같은 행을 잠그므로 둘이 겹쳐도 차례로 일어난다: 삭제가 먼저면 글이 없어 404, 저장이 먼저면 삭제가 저장도 함께 지운다.
 * 같은 사람의 겹친 요청은 잠금 덕에 차례로 오고, 뒤 요청은 이미 있음을 보고 넘어간다 — 처음 저장한 시각은 그대로 둔다.
 */
@Service
public class PostSaveService {

    private final PostRepository posts;
    private final PostSaveRepository saves;

    public PostSaveService(PostRepository posts, PostSaveRepository saves) {
        this.posts = posts;
        this.saves = saves;
    }

    /** 저장한다 — 이미 저장했으면 아무것도 바꾸지 않는다(시각도 그대로). 숨긴 게시판의 글 · 없는 글은 404. */
    @Transactional
    public void save(Long postId, Long memberId) {
        posts.findForUpdate(postId).filter(p -> !p.inHiddenBoard())
                .orElseThrow(() -> new ResponseStatusException(HttpStatus.NOT_FOUND, "글이 없습니다"));
        PostSave.Key key = new PostSave.Key(postId, memberId);
        if (!saves.existsById(key)) {
            saves.saveAndFlush(new PostSave(postId, memberId));
        }
    }
}
