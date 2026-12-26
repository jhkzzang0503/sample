package demo.board.post;

import demo.board.member.MemberPrincipal;
import jakarta.validation.Valid;
import org.springframework.dao.DataIntegrityViolationException;
import org.springframework.http.HttpStatus;
import org.springframework.security.core.annotation.AuthenticationPrincipal;
import org.springframework.web.bind.annotation.DeleteMapping;
import org.springframework.web.bind.annotation.PathVariable;
import org.springframework.web.bind.annotation.PutMapping;
import org.springframework.web.bind.annotation.RequestBody;
import org.springframework.web.bind.annotation.RequestMapping;
import org.springframework.web.bind.annotation.RestController;
import org.springframework.web.server.ResponseStatusException;

/** 글 반응(공감 · 도움돼요 · 재밌어요) 주소 — 글 컨트롤러에서 뗐다(#1249). 주소는 그대로. */
@RestController
@RequestMapping("/api/posts")
public class PostReactionController {

    private final PostRepository posts;
    private final PostLikeRepository likes;
    private final PostLikeService likeService;

    public PostReactionController(PostRepository posts, PostLikeRepository likes, PostLikeService likeService) {
        this.posts = posts;
        this.likes = likes;
        this.likeService = likeService;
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
        return likeService.reactions(id, me.id());
    }

    /** 반응 취소 (#1121) — 반응하지 않은 글이어도 같은 응답이다. */
    @DeleteMapping("/{id}/reaction")
    public LikeResponse unreact(@PathVariable Long id, @AuthenticationPrincipal MemberPrincipal me) {
        likeService.clear(id, me.id()); // 글 행을 잠그고 지운다 — 바꾸기와 겹쳐도 차례로 일어난다. 글이 없으면 404
        return likeService.reactions(id, me.id());
    }

    private Post visiblePost(Long id) {
        return posts.findById(id).filter(p -> !p.inHiddenBoard())
                .orElseThrow(() -> new ResponseStatusException(HttpStatus.NOT_FOUND, "글이 없습니다"));
    }
}
