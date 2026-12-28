package demo.board.notify;

import demo.board.Times;
import demo.board.admin.ReportRepository;
import demo.board.member.MemberPrincipal;
import demo.board.post.PostController;
import java.time.Instant;
import java.util.LinkedHashMap;
import java.util.List;
import java.util.Map;
import org.springframework.data.domain.PageRequest;
import org.springframework.http.HttpStatus;
import org.springframework.security.core.Authentication;
import org.springframework.security.core.annotation.AuthenticationPrincipal;
import org.springframework.web.bind.annotation.GetMapping;
import org.springframework.web.bind.annotation.PathVariable;
import org.springframework.web.bind.annotation.PostMapping;
import org.springframework.web.bind.annotation.RequestMapping;
import org.springframework.web.bind.annotation.ResponseStatus;
import org.springframework.web.bind.annotation.RestController;
import org.springframework.web.server.ResponseStatusException;

/**
 * 알림 (#1120) — 내 알림 목록(최근 100건) · 안 읽은 개수 · 읽음. 모두 로그인한 본인 기준이고 요청에 회원 번호를 받지 않는다.
 * 남의 알림 번호로 읽음을 눌러도 「없음」(404)과 같다.
 * 개수 응답에는 관리자일 때만 처리할 신고 수(reports)를 함께 싣는다 (#1363) — 아니면 칸 자체가 없다.
 */
@RestController
@RequestMapping("/api/alerts")
public class AlertController {

    /** 목록에 싣는 최근 알림 수. */
    static final int LIST_MAX = 100;
    /** 개수 응답의 상한 — 화면이 「99+」로 줄여 보이므로 100 까지만 알면 된다. */
    static final int COUNT_MAX = 100;

    private final NotificationRepository alerts;

    private final ReportRepository reports;

    public AlertController(NotificationRepository alerts, ReportRepository reports) {
        this.alerts = alerts;
        this.reports = reports;
    }

    @GetMapping
    public Map<String, Object> list(@AuthenticationPrincipal MemberPrincipal me) {
        List<AlertView> items = alerts.recent(me.id(), PageRequest.of(0, LIST_MAX)).stream().map(AlertView::of).toList();
        return Map.of("items", items, "unread", unread(me.id()));
    }

    @GetMapping("/count")
    public Map<String, Long> count(@AuthenticationPrincipal MemberPrincipal me, Authentication auth) {
        Map<String, Long> body = new LinkedHashMap<>();
        body.put("unread", unread(me.id()));
        if (PostController.isAdmin(auth)) {
            body.put("reports", reports.countWaiting(COUNT_MAX));
        }
        return body;
    }

    @PostMapping("/{id}/read")
    @ResponseStatus(HttpStatus.NO_CONTENT)
    public void read(@PathVariable Long id, @AuthenticationPrincipal MemberPrincipal me) {
        if (alerts.markRead(id, me.id(), Times.now()) == 0 && !alerts.existsByIdAndRecipientId(id, me.id())) {
            throw new ResponseStatusException(HttpStatus.NOT_FOUND, "알림이 없습니다"); // 이미 읽은 내 알림은 그대로 성공
        }
    }

    @PostMapping("/read-all")
    @ResponseStatus(HttpStatus.NO_CONTENT)
    public void readAll(@AuthenticationPrincipal MemberPrincipal me) {
        alerts.markAllRead(me.id(), Times.now());
    }

    private long unread(Long me) {
        return Math.min(alerts.unread(me), COUNT_MAX);
    }
}
