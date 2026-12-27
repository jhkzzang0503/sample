package demo.board.comment;

import demo.board.member.Member;
import demo.board.member.MemberPrincipal;
import demo.board.member.MemberRepository;
import demo.board.notify.NotificationService;
import demo.board.post.Post;
import demo.board.post.PostRepository;
import jakarta.validation.Valid;
import java.util.ArrayList;
import java.util.HashMap;
import java.util.HashSet;
import java.util.List;
import java.util.Map;
import java.util.Set;
import org.springframework.dao.DataIntegrityViolationException;
import org.springframework.http.HttpStatus;
import org.springframework.security.core.annotation.AuthenticationPrincipal;
import org.springframework.transaction.annotation.Transactional;
import org.springframework.web.bind.annotation.DeleteMapping;
import org.springframework.web.bind.annotation.GetMapping;
import org.springframework.web.bind.annotation.PathVariable;
import org.springframework.web.bind.annotation.PostMapping;
import org.springframework.web.bind.annotation.PutMapping;
import org.springframework.web.bind.annotation.RequestBody;
import org.springframework.web.bind.annotation.ResponseStatus;
import org.springframework.web.bind.annotation.RestController;
import org.springframework.web.server.ResponseStatusException;

/**
 * 댓글 · 대댓글 한 단계 · 본인 삭제 (#1117). 조회 수는 건드리지 않는다.
 * 지운 댓글은 행을 남기고 표시만 한다 — 대댓글이 달려 있으면 「삭제된 댓글」로 보이고, 없으면 목록에서 빠진다.
 */
@RestController
public class CommentController {

    static final String NOT_MINE = "본인이 쓴 댓글만 지울 수 있습니다";
    static final String NO_POST = "글이 없습니다";
    static final String NO_COMMENT = "댓글이 없습니다";

    private final CommentRepository comments;
    private final PostRepository posts;
    private final MemberRepository members;
    private final NotificationService alerts;
    private final CommentLikeRepository likes;
    private final CommentLikeService likeService;

    public CommentController(CommentRepository comments, PostRepository posts, MemberRepository members,
                             NotificationService alerts, CommentLikeRepository likes, CommentLikeService likeService) {
        this.likes = likes;
        this.likeService = likeService;
        this.comments = comments;
        this.posts = posts;
        this.members = members;
        this.alerts = alerts;
    }

    private Post visiblePost(Long id) {
        return posts.findById(id).filter(p -> !p.inHiddenBoard())
                .orElseThrow(() -> new ResponseStatusException(HttpStatus.NOT_FOUND, NO_POST));
    }

    /** 한 글의 댓글 — 댓글은 최신순, 각 댓글 바로 아래에 대댓글이 오래된 순으로. 지운 댓글은 대댓글이 남아 있을 때만 나온다. */
    @GetMapping("/api/posts/{postId}/comments")
    public List<CommentView> list(@PathVariable Long postId, @AuthenticationPrincipal MemberPrincipal me) {
        Post post = visiblePost(postId);
        List<Comment> all = comments.findByPostIdOrderByIdAsc(postId);
        Long postMember = post.memberId();
        // 공감 수 · 내가 공감한 것은 댓글마다 묻지 않고 한 번씩만 묻는다 (#1119)
        List<Long> ids = all.stream().filter(c -> !c.isGone()).map(Comment::getId).toList();
        Map<Long, Long> counts = new HashMap<>();
        Set<Long> mine = new HashSet<>();
        if (!ids.isEmpty()) {
            for (Object[] row : likes.countsOf(ids)) {
                counts.put((Long) row[0], (Long) row[1]);
            }
            mine.addAll(likes.likedBy(me.id(), ids));
        }
        return arrange(all).stream().map(c -> view(c, postMember, me, counts, mine)).toList();
    }

    /**
     * 보여 줄 댓글을 보여 줄 차례로 — 댓글은 최신순, 각 댓글 바로 아래에 그 대댓글이 오래된 순. all 은 쓴 차례(번호 오름차순)다.
     * 지운(숨긴) 대댓글은 빠지고, 지운 댓글은 남은 대댓글이 있을 때만 나온다.
     * 대댓글을 부모 번호로 한 번 묶어 두고 조립한다 — 댓글마다 전체를 다시 훑지 않으므로 드는 일이 댓글 수에 비례한다 (#1285).
     */
    static List<Comment> arrange(List<Comment> all) {
        Map<Long, List<Comment>> replies = new HashMap<>();
        List<Comment> tops = new ArrayList<>();
        for (Comment c : all) {
            if (c.getParentId() == null) {
                tops.add(c);
            } else if (!c.isGone()) {
                replies.computeIfAbsent(c.getParentId(), k -> new ArrayList<>()).add(c);
            }
        }
        List<Comment> out = new ArrayList<>();
        for (int i = tops.size() - 1; i >= 0; i--) { // 최신 댓글부터
            Comment top = tops.get(i);
            List<Comment> under = replies.get(top.getId());
            if (top.isGone() && under == null) {
                continue;
            }
            out.add(top);
            if (under != null) {
                out.addAll(under);
            }
        }
        return out;
    }

    private static CommentView view(Comment c, Long postMember, MemberPrincipal me, Map<Long, Long> counts, Set<Long> mine) {
        return CommentView.of(c, postMember, me.id(), counts.getOrDefault(c.getId(), 0L), mine.contains(c.getId()));
    }

    /** 댓글 · 대댓글 쓰기 — 대댓글의 대댓글 · 지운 댓글에 단 대댓글 · 다른 글의 댓글에 단 대댓글은 거부한다. */
    @PostMapping("/api/posts/{postId}/comments")
    @ResponseStatus(HttpStatus.CREATED)
    @Transactional
    public CommentView create(@PathVariable Long postId, @Valid @RequestBody CommentRequest req,
                              @AuthenticationPrincipal MemberPrincipal me) {
        // 글을 쓰기 잠금으로 읽는다 — 같은 순간 글을 지우는 요청과 겹쳐도 지워진 글에 댓글 행이 남지 않는다(글이 없으면 404)
        Post post = posts.findForUpdate(postId).filter(p -> !p.inHiddenBoard())
                .orElseThrow(() -> new ResponseStatusException(HttpStatus.NOT_FOUND, NO_POST));
        Member member = members.findById(me.id())
                .orElseThrow(() -> new ResponseStatusException(HttpStatus.UNAUTHORIZED, "로그인이 필요합니다"));
        Long parentMemberId = null;
        if (req.parentId() != null) {
            // 부모를 잠근다 — 같은 순간 부모를 지우는 요청은 이것이 끝나기를 기다리므로, 답글이 달린 뒤에 지우거나 지운 뒤라서 거부되거나 둘 중 하나다
            Comment parent = comments.lockById(req.parentId())
                    .filter(c -> c.getPostId().equals(postId))
                    .orElseThrow(() -> new ResponseStatusException(HttpStatus.NOT_FOUND, "댓글이 없습니다"));
            if (parent.getParentId() != null) {
                throw new ResponseStatusException(HttpStatus.BAD_REQUEST, "대댓글에는 답글을 달 수 없습니다");
            }
            // 숨김은 잠근 뒤 따로 묻는다 — 잠금을 기다리는 사이 숨겨졌으면 엔티티의 값은 옛것이다 (#1285)
            if (parent.isGone() || comments.hiddenNow(parent.getId())) {
                throw new ResponseStatusException(HttpStatus.CONFLICT, "삭제된 댓글에는 답글을 달 수 없습니다");
            }
            parentMemberId = parent.getMember().getId();
        }
        try {
            Comment saved = comments.saveAndFlush(new Comment(postId, req.parentId(), member, req.content().strip()));
            alerts.commentAdded(saved, post.memberId(), parentMemberId); // 글 잠금 안에서 같은 트랜잭션으로 (#1120)
            return CommentView.of(saved, post.memberId(), me.id());
        } catch (DataIntegrityViolationException e) {
            // 쓰는 사이 글이 지워졌다 (글을 지우면 댓글이 같이 지워지는 외래 키)
            throw new ResponseStatusException(HttpStatus.NOT_FOUND, NO_POST);
        }
    }

    /** 본인 댓글 지우기 — 이미 지웠거나 없으면 404, 남의 것이면 403. */
    @DeleteMapping("/api/comments/{id}")
    @ResponseStatus(HttpStatus.NO_CONTENT)
    @Transactional // 지운 표시 · 공감 지우기 · 알림 거두기가 한 번에 (#1119 · #1120)
    public void delete(@PathVariable Long id, @AuthenticationPrincipal MemberPrincipal me) {
        Comment c = comments.findById(id).filter(x -> !x.isGone())
                .orElseThrow(() -> new ResponseStatusException(HttpStatus.NOT_FOUND, "댓글이 없습니다"));
        // 숨긴 게시판의 글에 달린 댓글은 없는 것과 같다
        visiblePost(c.getPostId());
        if (!c.getMember().getId().equals(me.id())) {
            throw new ResponseStatusException(HttpStatus.FORBIDDEN, NOT_MINE);
        }
        if (comments.markDeleted(id) == 0) {
            throw new ResponseStatusException(HttpStatus.NOT_FOUND, "댓글이 없습니다");
        }
        likes.removeAll(id); // 지운 댓글에는 공감이 남지 않는다 (#1119)
        alerts.commentRemoved(id); // 지운 댓글의 알림도 거둔다 — 댓글 공감 알림까지 (#1120)
    }

    /**
     * 댓글 공감 켜기 (#1119) — 이미 공감했으면 그대로 두고 같은 응답을 준다(여러 번 보내도 결과가 같다).
     * 동시에 두 요청이 들어와 기본 키가 겹치면 「이미 공감함」으로 답하고, 그 사이 댓글 · 글이 지워졌으면 404.
     * 자기 댓글 공감은 막지 않는다.
     */
    @PutMapping("/api/comments/{id}/like")
    public CommentLikeResponse like(@PathVariable Long id, @AuthenticationPrincipal MemberPrincipal me) {
        try {
            likeService.add(id, me.id()); // 댓글 행을 잠그고 넣는다 — 없거나 지웠으면 404
        } catch (DataIntegrityViolationException e) {
            // 그 사이 글이 지워져 댓글이 같이 사라졌거나(404), 기본 키가 겹친 것(이미 공감) — 트랜잭션 밖에서 다시 확인한다
            if (!likes.existsById(new CommentLike.Key(id, me.id()))) {
                if (comments.findById(id).filter(x -> !x.isGone()).isEmpty()) {
                    throw new ResponseStatusException(HttpStatus.NOT_FOUND, NO_COMMENT);
                }
                throw e;
            }
        }
        return new CommentLikeResponse(true, likes.countById_CommentId(id));
    }

    /** 댓글 공감 취소 (#1119) — 공감하지 않은 댓글이어도 같은 응답이다. 저장소를 직접 부르지 않고 서비스가 같은 잠금 안에서 한다. */
    @DeleteMapping("/api/comments/{id}/like")
    public CommentLikeResponse unlike(@PathVariable Long id, @AuthenticationPrincipal MemberPrincipal me) {
        likeService.remove(id, me.id());
        return new CommentLikeResponse(false, likes.countById_CommentId(id));
    }
}
