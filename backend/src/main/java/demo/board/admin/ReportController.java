package demo.board.admin;

import demo.board.member.MemberPrincipal;
import jakarta.validation.Valid;
import org.springframework.dao.DataIntegrityViolationException;
import org.springframework.http.HttpStatus;
import org.springframework.security.core.annotation.AuthenticationPrincipal;
import org.springframework.web.bind.annotation.PathVariable;
import org.springframework.web.bind.annotation.PostMapping;
import org.springframework.web.bind.annotation.RequestBody;
import org.springframework.web.bind.annotation.ResponseStatus;
import org.springframework.web.bind.annotation.RestController;

/**
 * 글 · 댓글 신고 접수 (#1127) — 로그인한 회원만. 응답에는 신고자 정보를 싣지 않는다.
 * 신고를 모아 보고 처리하는 화면은 #1128.
 */
@RestController
public class ReportController {

    /** 접수 응답 — 접수됐다는 사실만 알린다(사유 · 신고자는 싣지 않는다). */
    public record ReportResponse(boolean reported) {
    }

    private final ReportService service;

    public ReportController(ReportService service) {
        this.service = service;
    }

    @PostMapping("/api/posts/{id}/report")
    @ResponseStatus(HttpStatus.CREATED)
    public ReportResponse reportPost(@PathVariable Long id, @Valid @RequestBody ReportRequest req,
                                     @AuthenticationPrincipal MemberPrincipal me) {
        try {
            service.reportPost(id, me.id(), req);
        } catch (DataIntegrityViolationException e) {
            throw service.conflictOrGone(me.id(), id, null, e);
        }
        return new ReportResponse(true);
    }

    @PostMapping("/api/comments/{id}/report")
    @ResponseStatus(HttpStatus.CREATED)
    public ReportResponse reportComment(@PathVariable Long id, @Valid @RequestBody ReportRequest req,
                                        @AuthenticationPrincipal MemberPrincipal me) {
        try {
            service.reportComment(id, me.id(), req);
        } catch (DataIntegrityViolationException e) {
            throw service.conflictOrGone(me.id(), null, id, e);
        }
        return new ReportResponse(true);
    }
}
