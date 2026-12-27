package demo.board.admin;

import demo.board.Times;
import demo.board.comment.CommentRepository;
import demo.board.member.Member;
import demo.board.member.MemberRepository;
import demo.board.post.PostRepository;
import java.time.Instant;
import org.springframework.http.HttpStatus;
import org.springframework.stereotype.Service;
import org.springframework.transaction.annotation.Transactional;
import org.springframework.web.server.ResponseStatusException;

/**
 * 관리자 처리 — 신고 처리(숨김 · 문제없음 · 되돌림)와 회원 이용 정지 · 해제 (#1128 · SEC-007 · 008).
 * 처리와 처리 기록은 한 트랜잭션이다(기록이 안 남으면 처리도 되돌아간다). 상태는 켜고 끄는 것이 아니라 정해서 받는다 —
 * 같은 요청을 다시 보내도 결과가 같고 기록이 겹쳐 남지 않는다. 두 관리자가 같은 신고를 동시에 처리하면 신고 행 잠금으로 차례가 정해지고,
 * 뒤 요청은 앞 요청이 바꾼 상태를 보고 같으면 그대로 · 다르면 409 로 답한다.
 */
@Service
public class AdminModerationService {

    static final String WAIT = "WAIT";
    static final String HIDE = "HIDE";
    static final String PASS = "PASS";

    static final String NO_REPORT = "신고가 없습니다";
    static final String REPORT_BUSY = "이미 처리된 신고예요. 되돌린 뒤 다시 처리해 주세요";
    static final String POST_GONE = "글이 이미 지워졌어요";
    static final String COMMENT_GONE = "댓글이 이미 지워졌어요";
    static final String NO_MEMBER = "회원이 없습니다";
    static final String ADMIN_FIXED = "관리자는 정지할 수 없어요";

    private final ReportRepository reports;
    private final PostRepository posts;
    private final CommentRepository comments;
    private final MemberRepository members;
    private final AdminProperties admins;
    private final AdminActions log;

    public AdminModerationService(ReportRepository reports, PostRepository posts, CommentRepository comments,
                                  MemberRepository members, AdminProperties admins, AdminActions log) {
        this.reports = reports;
        this.posts = posts;
        this.comments = comments;
        this.members = members;
        this.admins = admins;
        this.log = log;
    }

    /**
     * 신고 하나의 처리 상태를 정한다. 허용: 기다림 → 숨김 · 기다림 → 문제없음 · 숨김 → 기다림(숨김 풀기) · 문제없음 → 기다림.
     * 이미 그 상태면 아무것도 하지 않는다(기록도 없다). 숨기면 글(댓글)의 hidden 이 켜지고 같은 대상의 기다리는 신고가 함께 숨김이 된다.
     * 숨김을 풀면 글이 다시 보이고 같은 대상의 숨김 신고가 모두 기다림으로 돌아간다.
     */
    @Transactional
    public void setReportStatus(Long reportId, String to, Long adminId) {
        // 잠그는 차례는 언제나 글(댓글) → 신고다 — 글을 지우는 쪽(글 → 신고)과 같은 차례여야 교착이 없다.
        // 그래서 신고는 잠그지 않고 먼저 대상만 알아낸 뒤, 대상을 잠그고 나서 신고를 잠그고 상태를 다시 읽는다.
        Object[] peek = reports.targetOf(reportId).stream().findFirst()
                .orElseThrow(() -> new ResponseStatusException(HttpStatus.NOT_FOUND, NO_REPORT));
        boolean post = "POST".equals(peek[0]);
        Long targetId = (Long) (post ? peek[1] : peek[2]);
        Target t = lockTarget(post, targetId);
        Report r = reports.lockById(reportId)
                .orElseThrow(() -> new ResponseStatusException(HttpStatus.NOT_FOUND, NO_REPORT));
        String from = r.getStatus();
        if (from.equals(to)) {
            return;
        }
        boolean allowed = WAIT.equals(from) ? (HIDE.equals(to) || PASS.equals(to)) : WAIT.equals(to);
        if (!allowed) {
            throw new ResponseStatusException(HttpStatus.CONFLICT, REPORT_BUSY);
        }
        Instant now = Times.now();
        String label = (post ? "글 #" : "댓글 #") + (targetId != null ? targetId : "(지워짐)")
                + (r.getTargetAuthor() != null ? " (" + r.getTargetAuthor() + ")" : "");
        if (HIDE.equals(to)) {
            if (!t.exists() || t.deleted()) { // 지워졌으면 409
                throw new ResponseStatusException(HttpStatus.CONFLICT, post ? POST_GONE : COMMENT_GONE);
            }
            boolean changed = !t.hidden() && setHidden(post, targetId, true);
            reports.mark(reportId, HIDE, adminId, now); // PASS 에서 오면 이 줄도 숨김으로
            if (post) {
                reports.markPost(targetId, WAIT, HIDE, adminId, now);
            } else {
                reports.markComment(targetId, WAIT, HIDE, adminId, now);
            }
            if (changed) {
                log.record(adminId, post ? "HIDE_POST" : "HIDE_COMMENT", post ? "POST" : "COMMENT", targetId, label, "보임", "숨김");
            } else {
                log.record(adminId, "REPORT_HIDE", "REPORT", reportId, "신고 #" + reportId + " · " + label, "기다림", "숨김");
            }
        } else if (PASS.equals(to)) {
            reports.mark(reportId, PASS, adminId, now);
            log.record(adminId, "REPORT_PASS", "REPORT", reportId, "신고 #" + reportId + " · " + label, "기다림", "문제없음");
        } else if (HIDE.equals(from)) { // 숨김 풀기 — 글이 이미 지워졌으면 상태만 되돌린다
            boolean changed = t.exists() && setHidden(post, targetId, false);
            reports.mark(reportId, WAIT, null, null);
            if (post && targetId != null) {
                reports.markPost(targetId, HIDE, WAIT, null, null);
            } else if (!post && targetId != null) {
                reports.markComment(targetId, HIDE, WAIT, null, null);
            }
            if (changed) {
                log.record(adminId, post ? "SHOW_POST" : "SHOW_COMMENT", post ? "POST" : "COMMENT", targetId, label, "숨김", "보임");
            } else {
                log.record(adminId, "REPORT_REOPEN", "REPORT", reportId, "신고 #" + reportId + " · " + label, "숨김", "기다림");
            }
        } else { // 문제없음 → 기다림
            reports.mark(reportId, WAIT, null, null);
            log.record(adminId, "REPORT_REOPEN", "REPORT", reportId, "신고 #" + reportId + " · " + label, "문제없음", "기다림");
        }
    }

    /** 처리 대상의 지금 모습 — 지워졌거나 없으면 exists 가 거짓(댓글은 쓴 사람이 지운 것이 deleted). */
    private record Target(boolean exists, boolean hidden, boolean deleted) {
    }

    /** 대상 행을 쓰기 잠금으로 읽는다. 대상이 이미 없어졌으면(신고만 남음) 잠글 것이 없다. */
    private Target lockTarget(boolean post, Long targetId) {
        if (targetId == null) {
            return new Target(false, false, false);
        }
        if (post) {
            return posts.lockHiddenOf(targetId).map(h -> new Target(true, h, false)).orElse(new Target(false, false, false));
        }
        // 숨김 여부는 잠근 뒤 따로 묻는다 — 엔티티의 숨김 식은 잠금을 기다리기 전 값일 수 있다(그 사이 다른 관리자가 풀거나 숨겼을 때 · #1285)
        return comments.lockById(targetId).map(c -> new Target(true, comments.hiddenNow(targetId), c.isDeleted()))
                .orElse(new Target(false, false, false));
    }

    private boolean setHidden(boolean post, Long targetId, boolean hidden) {
        if (post) {
            return posts.setHidden(targetId, hidden) > 0;
        }
        return (hidden ? comments.hide(targetId) : comments.show(targetId)) > 0;
    }

    /**
     * 회원 이용 정지 · 해제. 자기 자신과 다른 관리자는 정지할 수 없다(서버가 막는다). 기간은 없다 — 풀 때까지 로그인할 수 없고,
     * 이미 로그인한 세션도 다음 요청에서 막힌다(정지 확인 필터). 이미 그 상태면 아무것도 하지 않는다.
     */
    @Transactional
    public void setSuspended(Long memberId, boolean suspended, Long adminId) {
        Member m = members.findByIdForUpdate(memberId)
                .orElseThrow(() -> new ResponseStatusException(HttpStatus.NOT_FOUND, NO_MEMBER));
        if (suspended && (m.getId().equals(adminId) || admins.isAdmin(m.getLoginId()))) {
            throw new ResponseStatusException(HttpStatus.FORBIDDEN, ADMIN_FIXED);
        }
        if (m.isSuspended() == suspended) {
            return;
        }
        members.setSuspended(memberId, suspended);
        log.record(adminId, suspended ? "SUSPEND_MEMBER" : "UNSUSPEND_MEMBER", "MEMBER", memberId,
                m.getNickname() + " 회원", suspended ? "이용 중" : "정지", suspended ? "정지" : "이용 중");
    }
}
