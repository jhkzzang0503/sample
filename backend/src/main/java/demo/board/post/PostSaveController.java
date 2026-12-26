package demo.board.post;

import demo.board.member.MemberPrincipal;
import org.springframework.dao.DataIntegrityViolationException;
import org.springframework.security.core.annotation.AuthenticationPrincipal;
import org.springframework.web.bind.annotation.DeleteMapping;
import org.springframework.web.bind.annotation.PathVariable;
import org.springframework.web.bind.annotation.PutMapping;
import org.springframework.web.bind.annotation.RequestMapping;
import org.springframework.web.bind.annotation.RestController;

/** 글 저장 주소 — 글 컨트롤러에서 뗐다(#1249). 주소는 그대로. */
@RestController
@RequestMapping("/api/posts")
public class PostSaveController {

    private final PostSaveService saveService;
    private final PostSaveRepository saves;

    public PostSaveController(PostSaveService saveService, PostSaveRepository saves) {
        this.saveService = saveService;
        this.saves = saves;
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
