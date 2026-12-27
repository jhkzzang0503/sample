package demo.board.admin;

import demo.board.comment.Comment;
import demo.board.comment.CommentRepository;
import demo.board.post.Post;
import demo.board.post.PostRepository;
import org.springframework.dao.DataIntegrityViolationException;
import org.springframework.http.HttpStatus;
import org.springframework.stereotype.Service;
import org.springframework.transaction.annotation.Transactional;
import org.springframework.web.server.ResponseStatusException;

/**
 * 글 · 댓글 신고 (#1127). 짧은 트랜잭션에서 글(댓글) 행을 쓰기 잠금으로 읽고 넣는다 — 지우는 요청과 겹쳐도 차례로 일어난다.
 * 없는 글 · 숨긴 게시판의 글 · 지운 댓글은 404, 본인 것은 403, 이미 신고한 것은 409.
 * 같은 사람이 동시에 두 번 보내 유일 키가 겹치면 뒤 요청은 409 로 바꾼다(500 이 나지 않게) — 바꾸는 일은 트랜잭션 밖(conflictOrGone)에서 한다(PostSaveController.save 와 같은 방식).
 */
@Service
public class ReportService {

    static final String NO_POST = "글이 없습니다";
    static final String NO_COMMENT = "댓글이 없습니다";
    /** 화면(ReportDialog.tsx)이 이 문구의 「이미 신고」로 중복 409 를 잠금 충돌 409 와 가른다 — 바꾸면 화면도 함께 바꾼다 (#1295) */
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
        insert(new Report(me, postId, null, req.reason(), req.cleanDetail(),
                p.getTitle(), p.getContent(), p.memberId(), p.getAuthor()));
    }

    @Transactional
    public void reportComment(Long commentId, Long me, ReportRequest req) {
        Comment c = comments.lockById(commentId).filter(x -> !x.isGone())
                .orElseThrow(() -> new ResponseStatusException(HttpStatus.NOT_FOUND, NO_COMMENT));
        if (comments.hiddenNow(commentId)) { // 잠금을 기다리는 사이 관리자가 숨겼으면 숨긴 댓글과 같다 — 처리할 수 없는 「기다림」이 남지 않게
            throw new ResponseStatusException(HttpStatus.NOT_FOUND, NO_COMMENT);
        }
        // 숨긴 게시판의 글에 달린 댓글은 없는 것과 같다
        Post post = posts.findById(c.getPostId()).filter(p -> !p.inHiddenBoard())
                .orElseThrow(() -> new ResponseStatusException(HttpStatus.NOT_FOUND, NO_COMMENT));
        if (c.getMember().getId().equals(me)) {
            throw new ResponseStatusException(HttpStatus.FORBIDDEN, "본인이 쓴 댓글은 신고할 수 없습니다");
        }
        if (reports.existsByReporterIdAndCommentId(me, commentId)) {
            throw new ResponseStatusException(HttpStatus.CONFLICT, DUPLICATE);
        }
        insert(new Report(me, null, commentId, req.reason(), req.cleanDetail(),
                post.getTitle(), c.getContent(), c.getMember().getId(), c.getMember().getNickname()));
    }

    private void insert(Report r) {
        reports.saveAndFlush(r); // 유일 키 · 외래 키가 걸리면 DataIntegrityViolationException — 트랜잭션은 되돌려지고 부른 쪽(컨트롤러)이 conflictOrGone 으로 답을 정한다
    }

    /**
     * 신고를 넣다가 DB 제약에 걸린 뒤 어떤 답을 줄지 정한다 — 트랜잭션 **밖에서** 새로 물어본다(걸린 트랜잭션은 되돌려져 다시 쓸 수 없다).
     * 이미 신고한 것이면 409, 그사이 글(댓글)이 없어졌으면 404, 둘 다 아니면 예상 밖이라 원래 예외를 그대로 던진다.
     * 글 · 댓글 행을 잠그고 넣으므로 보통은 여기까지 오지 않는다 — 방어용이다.
     */
    public ResponseStatusException conflictOrGone(Long me, Long postId, Long commentId, DataIntegrityViolationException original) {
        boolean dup = postId != null ? reports.existsByReporterIdAndPostId(me, postId)
                : reports.existsByReporterIdAndCommentId(me, commentId);
        if (dup) {
            return new ResponseStatusException(HttpStatus.CONFLICT, DUPLICATE);
        }
        boolean gone = postId != null ? !posts.existsById(postId) : !comments.existsById(commentId);
        if (gone) {
            return new ResponseStatusException(HttpStatus.NOT_FOUND, postId != null ? NO_POST : NO_COMMENT);
        }
        throw original;
    }
}
