package demo.board.admin;

import demo.board.comment.CommentRepository;
import demo.board.member.Member;
import demo.board.member.MemberPrincipal;
import demo.board.member.MemberRepository;
import demo.board.post.PostController;
import demo.board.post.PostRepository;
import jakarta.validation.Valid;
import jakarta.validation.constraints.NotBlank;
import jakarta.validation.constraints.NotNull;
import jakarta.validation.constraints.Pattern;
import java.time.LocalDateTime;
import java.util.ArrayList;
import java.util.HashMap;
import java.util.HashSet;
import java.util.List;
import java.util.Map;
import java.util.Set;
import org.springframework.dao.PessimisticLockingFailureException;
import org.springframework.data.domain.Page;
import org.springframework.data.domain.PageRequest;
import org.springframework.http.HttpStatus;
import org.springframework.http.ResponseEntity;
import org.springframework.security.core.Authentication;
import org.springframework.security.core.annotation.AuthenticationPrincipal;
import org.springframework.web.bind.annotation.ExceptionHandler;
import org.springframework.web.bind.annotation.GetMapping;
import org.springframework.web.bind.annotation.PathVariable;
import org.springframework.web.bind.annotation.PutMapping;
import org.springframework.web.bind.annotation.RequestBody;
import org.springframework.web.bind.annotation.RequestMapping;
import org.springframework.web.bind.annotation.RequestParam;
import org.springframework.web.bind.annotation.RestController;
import org.springframework.web.server.ResponseStatusException;

/**
 * 관리자 화면의 신고 · 회원 · 처리 기록 (#1128). 관리자(ROLE_ADMIN)만 쓴다 — 공통 설정(SecurityConfig)이 /api/admin/** 를 막고,
 * 이 컨트롤러도 메서드마다 한 번 더 확인한다(SEC-007 · 008). 신고자는 어떤 응답에도 싣지 않는다.
 * 신고 · 회원 · 기록은 쪽으로 나눠 끝까지 볼 수 있다(page 0부터 · size 1~50 · 기본 20). 신고는 기다리는 것이 먼저(오래된 것부터)이고
 * 처리한 것은 최신순, 회원은 닉네임으로 찾을 수 있다. 목록에 쓰는 정보는 한 쪽에 한 번씩 묶어서 묻는다(줄마다 묻지 않는다).
 * 두 관리자의 처리가 잠금에서 겹쳐 지면 500 이 아니라 409 로 다시 해 보라고 답한다.
 */
@RestController
@RequestMapping("/api/admin")
public class AdminModerationController {

    static final int DEFAULT_SIZE = 20;
    static final String COLLIDED = "다른 처리와 겹쳤어요. 다시 시도해 주세요";

    /** 신고 한 줄. 사본은 신고할 때의 것이고, available 은 글(댓글)이 아직 있는가 · postId 는 지금 볼 수 있는 글로 가는 주소(없으면 null). */
    public record ReportItem(Long id, String kind, String title, String content, String context, String author, String reason,
                             String detail, LocalDateTime createdAt, String status, boolean available, Long postId) {
    }

    /** 신고 한 쪽 — open 은 처리를 기다리는 신고 전체 수. page 는 0부터(글 목록과 같은 모양). */
    public record ReportPage(long open, List<ReportItem> content, long totalElements, int totalPages, int page, int size) {
    }

    /** 처리 요청의 응답 — 목록은 화면이 다시 받는다. */
    public record Done(boolean done) {
    }

    public record StatusRequest(
            @NotBlank(message = "처리 상태를 정해 주세요")
            @Pattern(regexp = "WAIT|HIDE|PASS", message = "처리 상태를 정해 주세요") String status) {
    }

    public record MemberPage(List<MemberItem> content, long totalElements, int totalPages, int page, int size) {
    }

    public record LogPage(List<LogItem> content, long totalElements, int totalPages, int page, int size) {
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
    private final PostRepository posts;
    private final CommentRepository comments;
    private final MemberRepository members;
    private final AdminProperties admins;
    private final AdminModerationService service;
    private final AdminActions log;

    public AdminModerationController(ReportRepository reports, PostRepository posts, CommentRepository comments, MemberRepository members,
                                     AdminProperties admins, AdminModerationService service, AdminActions log) {
        this.reports = reports;
        this.posts = posts;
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

    private static PageRequest paging(int page, int size) {
        if (page < 0) {
            throw new ResponseStatusException(HttpStatus.BAD_REQUEST, "page 는 0 이상이어야 합니다");
        }
        if (size < 1 || size > PostController.MAX_SIZE) {
            throw new ResponseStatusException(HttpStatus.BAD_REQUEST, "size 는 1~" + PostController.MAX_SIZE + " 이어야 합니다");
        }
        if ((long) page * size > Integer.MAX_VALUE) { // 시작 위치가 int 를 넘으면 DB 질의가 500 으로 깨진다
            throw new ResponseStatusException(HttpStatus.BAD_REQUEST, "page 가 너무 큽니다");
        }
        return PageRequest.of(page, size);
    }

    /** 잠금을 못 얻거나 교착으로 밀린 처리 — 서버 오류가 아니라 「다시 해 보세요」다. 처리는 통째로 되돌아가 있다. */
    @ExceptionHandler(PessimisticLockingFailureException.class)
    public ResponseEntity<Map<String, String>> collided() {
        return ResponseEntity.status(HttpStatus.CONFLICT).body(Map.of("message", COLLIDED));
    }

    @GetMapping("/reports")
    public ReportPage reports(@RequestParam(defaultValue = "0") int page, @RequestParam(defaultValue = "" + DEFAULT_SIZE) int size,
                              Authentication auth) {
        requireAdmin(auth);
        return reportPage(paging(page, size));
    }

    @PutMapping("/reports/{id}/status")
    public Done setStatus(@PathVariable Long id, @Valid @RequestBody StatusRequest req,
                          @AuthenticationPrincipal MemberPrincipal me, Authentication auth) {
        requireAdmin(auth);
        service.setReportStatus(id, req.status(), me.id());
        return new Done(true);
    }

    @GetMapping("/members")
    public MemberPage members(@RequestParam(defaultValue = "0") int page, @RequestParam(defaultValue = "" + DEFAULT_SIZE) int size,
                              @RequestParam(defaultValue = "") String q,
                              @AuthenticationPrincipal MemberPrincipal me, Authentication auth) {
        requireAdmin(auth);
        return memberPage(paging(page, size), q, me.id());
    }

    @PutMapping("/members/{id}/suspended")
    public Done setSuspended(@PathVariable Long id, @Valid @RequestBody SuspendRequest req,
                             @AuthenticationPrincipal MemberPrincipal me, Authentication auth) {
        requireAdmin(auth);
        service.setSuspended(id, req.suspended(), me.id());
        return new Done(true);
    }

    @GetMapping("/log")
    public LogPage log(@RequestParam(defaultValue = "0") int page, @RequestParam(defaultValue = "" + DEFAULT_SIZE) int size,
                       Authentication auth) {
        requireAdmin(auth);
        Page<AdminAction> p = log.page(paging(page, size));
        return new LogPage(p.getContent().stream()
                .map(a -> new LogItem(a.getId(), a.getCreatedAt(), a.getActorName(), a.getTargetLabel(), a.getBeforeValue(), a.getAfterValue()))
                .toList(), p.getTotalElements(), p.getTotalPages(), p.getNumber(), p.getSize());
    }

    private ReportPage reportPage(PageRequest pr) {
        Page<Report> p = reports.queue(pr);
        List<Report> rows = p.getContent();
        // 이 쪽의 댓글과 글을 한 번씩만 묻는다
        Set<Long> commentIds = new HashSet<>();
        for (Report r : rows) {
            if (r.getCommentId() != null) {
                commentIds.add(r.getCommentId());
            }
        }
        // 쓴 사람은 읽지 않는다 — 엔티티로 읽으면 쓴 사람 수만큼 질의가 더 나간다 (#1285)
        Map<Long, CommentState> alive = new HashMap<>();
        if (!commentIds.isEmpty()) {
            for (Object[] row : comments.statesOf(commentIds)) {
                alive.put((Long) row[0], new CommentState((Long) row[1], (Boolean) row[2], (Boolean) row[3]));
            }
        }
        Set<Long> postIds = new HashSet<>();
        for (Report r : rows) {
            if (r.getPostId() != null) {
                postIds.add(r.getPostId());
            }
            CommentState c = alive.get(r.getCommentId());
            if (c != null) {
                postIds.add(c.postId());
            }
        }
        Set<Long> visible = postIds.isEmpty() ? Set.of() : new HashSet<>(posts.visibleIds(postIds));
        List<ReportItem> items = new ArrayList<>();
        for (Report r : rows) {
            items.add(item(r, alive.get(r.getCommentId()), visible));
        }
        return new ReportPage(reports.countByStatus(AdminModerationService.WAIT), items, p.getTotalElements(), p.getTotalPages(),
                p.getNumber(), p.getSize());
    }

    /** 신고 목록이 댓글에서 쓰는 값 — 글 번호 · 쓴 사람이 지움 · 관리자가 숨김. */
    private record CommentState(Long postId, boolean deleted, boolean hidden) {
    }

    /** visible — 지금 누구나 볼 수 있는 글 번호. 글 · 댓글이 실제로 보이는지로 링크를 정한다(신고 상태가 아니라). */
    private static ReportItem item(Report r, CommentState c, Set<Long> visible) {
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
        boolean available = post ? r.getPostId() != null : c != null && !c.deleted();
        Long link = null;
        if (post && r.getPostId() != null && visible.contains(r.getPostId())) {
            link = r.getPostId();
        } else if (!post && c != null && !c.deleted() && !c.hidden() && visible.contains(c.postId())) {
            link = c.postId();
        }
        return new ReportItem(r.getId(), r.getTargetKind(), title, content, context, r.getTargetAuthor() != null ? r.getTargetAuthor() : "",
                REASONS.getOrDefault(r.getReason(), r.getReason()), r.getDetail(), r.getCreatedAt(), r.getStatus(), available, link);
    }

    private static String snippet(String s) {
        int n = s.codePointCount(0, s.length());
        return n <= 40 ? s : s.substring(0, s.offsetByCodePoints(0, 40)) + "…";
    }

    /** 닉네임 검색어 → like 패턴. 검색어 안의 % _ ! 는 글자 그대로 찾는다. */
    private static String pattern(String q) {
        String w = q.strip().toLowerCase();
        return "%" + w.replace("!", "!!").replace("%", "!%").replace("_", "!_") + "%";
    }

    private MemberPage memberPage(PageRequest pr, String q, Long meId) {
        Page<Member> p = members.adminList(pattern(q), pr);
        List<Member> rows = p.getContent();
        Map<Long, Long> counts = new HashMap<>();
        if (!rows.isEmpty()) {
            for (Object[] row : reports.countsByAuthor(rows.stream().map(Member::getId).toList())) {
                counts.put((Long) row[0], (Long) row[1]);
            }
        }
        List<MemberItem> items = rows.stream()
                .map(m -> new MemberItem(m.getId(), m.getNickname(), counts.getOrDefault(m.getId(), 0L), m.isSuspended(),
                        admins.isAdmin(m.getLoginId()), m.getId().equals(meId)))
                .toList();
        return new MemberPage(items, p.getTotalElements(), p.getTotalPages(), p.getNumber(), p.getSize());
    }
}
