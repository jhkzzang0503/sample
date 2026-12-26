package demo.board;

import org.springframework.dao.DataIntegrityViolationException;
import org.springframework.http.HttpStatus;
import org.springframework.stereotype.Service;
import org.springframework.transaction.annotation.Transactional;
import org.springframework.web.server.ResponseStatusException;

/**
 * 글 · 댓글 신고 (#1127). 짧은 트랜잭션에서 글(댓글) 행을 쓰기 잠금으로 읽고 넣는다 — 지우는 요청과 겹쳐도 차례로 일어난다.
 * 없는 글 · 숨긴 게시판의 글 · 지운 댓글은 404, 본인 것은 403, 이미 신고한 것은 409.
 * 같은 사람이 동시에 두 번 보내 유일 키가 겹치면 뒤 요청은 409 로 바꾼다(500 이 나지 않게).
 */
@Service
public class ReportService {

    static final String NO_POST = "글이 없습니다";
    static final String NO_COMMENT = "댓글이 없습니다";
    static final String DUPLICATE = "이미 신고했습니다";

    private final PostRepository posts;
    private final CommentRepository comments;
    private final ReportRepository reports;

    public ReportService(PostRepository posts, CommentRepository comments, ReportRepository reports) {
        this.posts = posts;
        this.comments = comments;
        this.reports = reports;
    }

    @Transactional
    public void reportPost(Long postId, Long me, ReportRequest req) {
        Post p = posts.findForUpdate(postId).filter(x -> !x.inHiddenBoard())
                .orElseThrow(() -> new ResponseStatusException(HttpStatus.NOT_FOUND, NO_POST));
        if (p.memberId().equals(me)) {
            throw new ResponseStatusException(HttpStatus.FORBIDDEN, "본인이 쓴 글은 신고할 수 없습니다");
        }
        if (reports.existsByReporterIdAndPostId(me, postId)) {
            throw new ResponseStatusException(HttpStatus.CONFLICT, DUPLICATE);
        }
        insert(new Report(me, postId, null, req.reason(), req.cleanDetail()), me, postId, null);
    }

    @Transactional
    public void reportComment(Long commentId, Long me, ReportRequest req) {
        Comment c = comments.lockById(commentId).filter(x -> !x.isDeleted())
                .orElseThrow(() -> new ResponseStatusException(HttpStatus.NOT_FOUND, NO_COMMENT));
        // 숨긴 게시판의 글에 달린 댓글은 없는 것과 같다
        posts.findById(c.getPostId()).filter(p -> !p.inHiddenBoard())
                .orElseThrow(() -> new ResponseStatusException(HttpStatus.NOT_FOUND, NO_COMMENT));
        if (c.getMember().getId().equals(me)) {
            throw new ResponseStatusException(HttpStatus.FORBIDDEN, "본인이 쓴 댓글은 신고할 수 없습니다");
        }
        if (reports.existsByReporterIdAndCommentId(me, commentId)) {
            throw new ResponseStatusException(HttpStatus.CONFLICT, DUPLICATE);
        }
        insert(new Report(me, null, commentId, req.reason(), req.cleanDetail()), me, null, commentId);
    }

    private void insert(Report r, Long me, Long postId, Long commentId) {
        try {
            reports.saveAndFlush(r);
        } catch (DataIntegrityViolationException e) {
            boolean dup = postId != null ? reports.existsByReporterIdAndPostId(me, postId)
                    : reports.existsByReporterIdAndCommentId(me, commentId);
            if (dup) {
                throw new ResponseStatusException(HttpStatus.CONFLICT, DUPLICATE);
            }
            // 넣는 사이 글이 지워졌다 (글을 지우면 댓글 · 신고가 같이 지워지는 외래 키)
            throw new ResponseStatusException(HttpStatus.NOT_FOUND, postId != null ? NO_POST : NO_COMMENT);
        }
    }
}
