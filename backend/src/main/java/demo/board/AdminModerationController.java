package demo.board;

import jakarta.validation.Valid;
import jakarta.validation.constraints.NotBlank;
import jakarta.validation.constraints.NotNull;
import jakarta.validation.constraints.Pattern;
import java.time.LocalDateTime;
import java.util.ArrayList;
import java.util.Comparator;
import java.util.HashMap;
import java.util.HashSet;
import java.util.List;
import java.util.Map;
import java.util.Set;
import org.springframework.data.domain.PageRequest;
import org.springframework.data.domain.Sort;
import org.springframework.http.HttpStatus;
import org.springframework.security.core.Authentication;
import org.springframework.security.core.annotation.AuthenticationPrincipal;
import org.springframework.web.bind.annotation.GetMapping;
import org.springframework.web.bind.annotation.PathVariable;
import org.springframework.web.bind.annotation.PutMapping;
import org.springframework.web.bind.annotation.RequestBody;
import org.springframework.web.bind.annotation.RequestMapping;
import org.springframework.web.bind.annotation.RestController;
import org.springframework.web.server.ResponseStatusException;

/**
 * 관리자 화면의 신고 · 회원 · 처리 기록 (#1128). 관리자(ROLE_ADMIN)만 쓴다 — 공통 설정(SecurityConfig)이 /api/admin/** 를 막고,
 * 이 컨트롤러도 메서드마다 한 번 더 확인한다(SEC-007 · 008). 신고자는 어떤 응답에도 싣지 않는다.
 * 신고 · 회원 · 기록은 가장 최근 것부터 정해진 개수까지 준다(쪽 나누기는 2차).
 */
@RestController
@RequestMapping("/api/admin")
public class AdminModerationController {

    static final int REPORTS_MAX = 200;
    static final int MEMBERS_MAX = 300;

    /** 신고 한 줄. 사본은 신고할 때의 것이고, available 은 글(댓글)이 아직 있는가 · postId 는 지금 볼 수 있는 글로 가는 주소(없으면 null). */
    public record ReportItem(Long id, String kind, String title, String content, String context, String author, String reason,
                             String detail, LocalDateTime createdAt, String status, boolean available, Long postId) {
    }

    public record ReportList(long open, List<ReportItem> items) {
    }

    public record StatusRequest(
            @NotBlank(message = "처리 상태를 정해 주세요")
            @Pattern(regexp = "WAIT|HIDE|PASS", message = "처리 상태를 정해 주세요") String status) {
    }

    public record MemberItem(Long id, String nickname, long reportCount, boolean suspended, boolean admin, boolean me) {
    }

    public record SuspendRequest(@NotNull(message = "정지 여부를 정해 주세요") Boolean suspended) {
    }

    public record LogItem(Long id, LocalDateTime at, String by, String what, String before, String after) {
    }

    private static final Map<String, String> REASONS = Map.of(
            "AD", "광고 · 도배", "ABUSE", "욕설 · 비방", "PRIVACY", "개인정보", "ETC", "기타");
    private static final String NO_COPY = "(내용을 남기지 않은 신고)";

    private final ReportRepository reports;
    private final CommentRepository comments;
    private final MemberRepository members;
    private final AdminProperties admins;
    private final AdminModerationService service;
    private final AdminActions log;

    public AdminModerationController(ReportRepository reports, CommentRepository comments, MemberRepository members,
                                     AdminProperties admins, AdminModerationService service, AdminActions log) {
        this.reports = reports;
        this.comments = comments;
        this.members = members;
        this.admins = admins;
        this.service = service;
        this.log = log;
    }

    private static void requireAdmin(Authentication auth) {
        if (!PostController.isAdmin(auth)) {
            throw new ResponseStatusException(HttpStatus.FORBIDDEN, AdminBoardController.ADMIN_ONLY);
        }
    }

    @GetMapping("/reports")
    public ReportList reports(Authentication auth) {
        requireAdmin(auth);
        return reportList();
    }

    @PutMapping("/reports/{id}/status")
    public ReportList setStatus(@PathVariable Long id, @Valid @RequestBody StatusRequest req,
                                @AuthenticationPrincipal MemberPrincipal me, Authentication auth) {
        requireAdmin(auth);
        service.setReportStatus(id, req.status(), me.id());
        return reportList();
    }

    @GetMapping("/members")
    public List<MemberItem> members(@AuthenticationPrincipal MemberPrincipal me, Authentication auth) {
        requireAdmin(auth);
        return memberList(me.id());
    }

    @PutMapping("/members/{id}/suspended")
    public List<MemberItem> setSuspended(@PathVariable Long id, @Valid @RequestBody SuspendRequest req,
                                         @AuthenticationPrincipal MemberPrincipal me, Authentication auth) {
        requireAdmin(auth);
        service.setSuspended(id, req.suspended(), me.id());
        return memberList(me.id());
    }

    @GetMapping("/log")
    public List<LogItem> log(Authentication auth) {
        requireAdmin(auth);
        return log.recent().stream()
                .map(a -> new LogItem(a.getId(), a.getCreatedAt(), a.getActorName(), a.getTargetLabel(), a.getBeforeValue(), a.getAfterValue()))
                .toList();
    }

    private ReportList reportList() {
        List<Report> rows = reports.recent(PageRequest.of(0, REPORTS_MAX));
        Set<Long> commentIds = new HashSet<>();
        for (Report r : rows) {
            if (r.getCommentId() != null) {
                commentIds.add(r.getCommentId());
            }
        }
        Map<Long, Comment> alive = new HashMap<>();
        if (!commentIds.isEmpty()) {
            for (Comment c : comments.findAllById(commentIds)) {
                alive.put(c.getId(), c);
            }
        }
        List<ReportItem> items = new ArrayList<>();
        for (Report r : rows) {
            items.add(item(r, alive.get(r.getCommentId())));
        }
        return new ReportList(reports.countByStatus(AdminModerationService.WAIT), items);
    }

    private static ReportItem item(Report r, Comment c) {
        boolean post = "POST".equals(r.getTargetKind());
        String content = r.getTargetContent() != null ? r.getTargetContent() : "";
        String title;
        String context = null;
        if (post) {
            title = r.getTargetTitle() != null ? r.getTargetTitle() : NO_COPY;
        } else {
            title = content.isBlank() ? NO_COPY : snippet(content);
            context = r.getTargetTitle();
        }
        boolean available = post ? r.getPostId() != null : c != null && !c.isDeleted();
        // 지금 볼 수 있는 글로만 가는 주소를 준다 — 숨긴 글 · 지워진 글은 없다
        Long link = null;
        if (available && !AdminModerationService.HIDE.equals(r.getStatus())) {
            link = post ? r.getPostId() : c.getPostId();
        }
        return new ReportItem(r.getId(), r.getTargetKind(), title, content, context, r.getTargetAuthor() != null ? r.getTargetAuthor() : "",
                REASONS.getOrDefault(r.getReason(), r.getReason()), r.getDetail(), r.getCreatedAt(), r.getStatus(), available, link);
    }

    private static String snippet(String s) {
        int n = s.codePointCount(0, s.length());
        return n <= 40 ? s : s.substring(0, s.offsetByCodePoints(0, 40)) + "…";
    }

    private List<MemberItem> memberList(Long meId) {
        List<Member> rows = members.findAll(PageRequest.of(0, MEMBERS_MAX, Sort.by(Sort.Direction.ASC, "id"))).getContent();
        Map<Long, Long> counts = new HashMap<>();
        if (!rows.isEmpty()) {
            for (Object[] row : reports.countsByAuthor(rows.stream().map(Member::getId).toList())) {
                counts.put((Long) row[0], (Long) row[1]);
            }
        }
        return rows.stream()
                .map(m -> new MemberItem(m.getId(), m.getNickname(), counts.getOrDefault(m.getId(), 0L), m.isSuspended(),
                        admins.isAdmin(m.getLoginId()), m.getId().equals(meId)))
                .sorted(Comparator.<MemberItem>comparingLong(MemberItem::reportCount).reversed().thenComparing(MemberItem::id))
                .toList();
    }
}
