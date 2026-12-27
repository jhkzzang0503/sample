package demo.board.post;

import demo.board.Times;
import demo.board.comment.CommentRepository;
import demo.board.member.MemberPrincipal;
import java.time.Clock;
import java.time.DayOfWeek;
import java.time.Duration;
import java.time.Instant;
import java.time.LocalDate;
import java.time.temporal.TemporalAdjusters;
import java.util.HashMap;
import java.util.List;
import java.util.Map;
import org.springframework.data.domain.PageRequest;
import org.springframework.http.HttpStatus;
import org.springframework.security.core.annotation.AuthenticationPrincipal;
import org.springframework.web.bind.annotation.GetMapping;
import org.springframework.web.bind.annotation.RequestMapping;
import org.springframework.web.bind.annotation.RequestParam;
import org.springframework.web.bind.annotation.RestController;
import org.springframework.web.server.ResponseStatusException;

/**
 * 홈 화면 (#1122) — 인기 · 최신 · 댓글 많은 글, 게시판 바로가기(글 수), 공지, 오늘 · 이번 주 숫자. 읽기 전용.
 * 숨긴 게시판의 글은 어디에도 나오지 않고, 관리자만 쓰는 게시판(공지)의 글은 글 목록에서 빠진다(공지 칸에 따로 나온다).
 * 질의 수는 글 수와 상관없이 정해져 있다(글마다 따로 묻지 않는다).
 */
@RestController
@RequestMapping("/api/home")
public class HomeController {

    /** 한 번에 보이는 글 수 (시안의 홈 목록 · 「게시판에서 더 보기」로 나머지를 본다). */
    static final int SIZE = 5;
    /** 「인기」 · 「댓글 많은」이 보는 기간 — 글을 쓴 시각이 이 일수 안인 것 (질문 4). */
    static final int RECENT_DAYS = 7;
    /** 카드의 미리 보기 길이(코드포인트) — 화면이 두 줄로 자른다. */
    static final int PREVIEW = 120;

    private final PostRepository posts;
    private final BoardRepository boards;
    private final PostLikeRepository likes;
    private final CommentRepository comments;
    private final Clock clock;

    public HomeController(PostRepository posts, BoardRepository boards, PostLikeRepository likes, CommentRepository comments, Clock clock) {
        this.posts = posts;
        this.boards = boards;
        this.likes = likes;
        this.comments = comments;
        this.clock = clock;
    }

    /** 홈 글 카드 — myReaction 은 지금 회원이 고른 반응(없으면 null). 본문은 앞부분(preview)만 보낸다. */
    public record Card(Long id, String title, String preview, Long boardId, String boardName, String author, String authorPhoto,
                       Instant createdAt, long viewCount, long likeCount, long commentCount, String myReaction) {
    }

    public record PostsView(String sort, List<Card> posts) {
    }

    public record BoardCount(Long id, String name, long count) {
    }

    public record Notice(Long id, String title, String author, Instant createdAt) {
    }

    /** 이번 주 내가 쓴 글 · 댓글, 그 글들이 받은 공감(LIKE) 수. */
    public record Week(long posts, long comments, long likes) {
    }

    /** 오늘 올라온 글 · 댓글 (모든 회원 · 숨긴 게시판 제외). */
    public record Today(long posts, long comments) {
    }

    public record Summary(List<BoardCount> boards, Notice notice, Week week, Today today) {
    }

    /** 「오늘」의 시작 — 그 순간이 든 서울 날짜의 0시. 저장된 시각(UTC 순간)과 바로 견준다 (#1300). */
    static Instant dayStart(Instant now) {
        return now.atZone(Times.SEOUL).toLocalDate().atStartOfDay(Times.SEOUL).toInstant();
    }

    /** 「이번 주」의 시작 — 그 순간이 든 서울 날짜의 주 월요일 0시. */
    static Instant weekStart(Instant now) {
        LocalDate monday = now.atZone(Times.SEOUL).toLocalDate().with(TemporalAdjusters.previousOrSame(DayOfWeek.MONDAY));
        return monday.atStartOfDay(Times.SEOUL).toInstant();
    }

    /** 홈 위쪽 — 게시판 바로가기 · 공지 · 오늘 · 이번 주 숫자. */
    @GetMapping
    public Summary summary(@AuthenticationPrincipal MemberPrincipal me) {
        Instant now = clock.instant(); // 한 요청에서 한 번만 — 자정에 「오늘」과 「이번 주」가 갈리지 않게
        List<BoardCount> counts = boards.countsOfVisible().stream()
                .map(r -> new BoardCount((Long) r[0], (String) r[1], (Long) r[2])).toList();
        Notice notice = posts.homeNotice(PageRequest.of(0, 1)).stream()
                .map(p -> new Notice(p.getId(), p.getTitle(), p.getAuthor(), p.getCreatedAt())).findFirst().orElse(null);
        Instant week = weekStart(now);
        Instant day = dayStart(now);
        return new Summary(counts, notice,
                new Week(posts.countByMember_IdAndBoardHiddenFalseAndCreatedAtGreaterThanEqual(me.id(), week),
                        comments.countByMemberSince(me.id(), week),
                        likes.countReceivedOnPostsSince(me.id(), week)),
                new Today(posts.countByBoardHiddenFalseAndCreatedAtGreaterThanEqual(day), comments.countVisibleSince(day)));
    }

    /**
     * 홈의 글 — sort 는 popular(인기 · 처음) · latest(최신) · comments(댓글 많은). 인기 · 댓글 많은은 최근 7일에 쓴 글만 본다.
     * 모르는 sort 는 400.
     */
    @GetMapping("/posts")
    public PostsView posts(@RequestParam(defaultValue = "popular") String sort, @AuthenticationPrincipal MemberPrincipal me) {
        Instant since = clock.instant().minus(Duration.ofDays(RECENT_DAYS));
        PageRequest top = PageRequest.of(0, SIZE);
        List<Post> found = switch (sort) {
            case "popular" -> posts.homePopular(since, top);
            case "comments" -> posts.homeMostCommented(since, top);
            case "latest" -> posts.homeLatest(top);
            default -> throw new ResponseStatusException(HttpStatus.BAD_REQUEST, "sort 는 popular · latest · comments 중 하나여야 합니다");
        };
        // 내 반응은 이 글들만 한 번에 읽는다 (글마다 따로 읽지 않는다)
        Map<Long, String> mine = new HashMap<>();
        if (!found.isEmpty()) {
            for (Object[] r : likes.mineOf(me.id(), found.stream().map(Post::getId).toList())) {
                mine.put((Long) r[0], ((ReactionKind) r[1]).name());
            }
        }
        return new PostsView(sort, found.stream().map(p -> new Card(p.getId(), p.getTitle(), preview(p.getContent()), p.getBoardId(),
                p.getBoardName(), p.getAuthor(), p.getAuthorPhoto(), p.getCreatedAt(), p.getViewCount(), p.getLikeCount(),
                p.getCommentCount(), mine.get(p.getId()))).toList());
    }

    /** 줄바꿈 · 겹친 공백을 한 칸으로 줄이고 앞 PREVIEW 글자(코드포인트)까지. */
    static String preview(String content) {
        String flat = content.replaceAll("\\s+", " ").strip();
        if (flat.codePointCount(0, flat.length()) <= PREVIEW) {
            return flat;
        }
        return flat.substring(0, flat.offsetByCodePoints(0, PREVIEW));
    }
}
