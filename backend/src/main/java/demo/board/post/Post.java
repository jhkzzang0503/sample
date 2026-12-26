package demo.board.post;

import demo.board.image.Image;
import demo.board.member.Member;
import jakarta.persistence.Column;
import jakarta.persistence.Entity;
import jakarta.persistence.GeneratedValue;
import jakarta.persistence.GenerationType;
import jakarta.persistence.Id;
import jakarta.persistence.JoinColumn;
import jakarta.persistence.ManyToOne;
import com.fasterxml.jackson.annotation.JsonIgnore;
import org.hibernate.annotations.Formula;
import org.hibernate.annotations.SQLRestriction;
import java.time.LocalDateTime;
import org.hibernate.annotations.Formula;

/**
 * 글. hidden(관리자가 숨김 · #1128)인 글은 이 엔티티를 읽는 모든 질의에서 빠진다 — 목록 · 검색 · 홈 · 저장 · 내 활동 · 알림 · 사진이
 * 한꺼번에 없는 글과 같아진다. 숨기고 되살리는 것은 PostRepository.setHidden(원래 SQL)뿐이다.
 */
@Entity
@SQLRestriction("hidden = false")
public class Post {

    @Id
    @GeneratedValue(strategy = GenerationType.IDENTITY)
    private Long id;

    @Column(nullable = false)
    private String title;

    @Column(nullable = false, length = 4000)
    private String content;

    /** 작성 회원 (#1071). 화면에는 닉네임이 author 로 나간다. */
    @JsonIgnore
    @ManyToOne(optional = false)
    @JoinColumn(name = "member_id", nullable = false)
    private Member member;

    /** 글이 속한 게시판 (#1113). */
    @JsonIgnore
    @ManyToOne(optional = false)
    @JoinColumn(name = "board_id", nullable = false)
    private Board board;

    @Column(nullable = false)
    private LocalDateTime createdAt;

    /** 조회 수 (#1115). 늘리는 것은 DB 에서 한 번에 더한다(PostRepository.addView) — 이 칸을 직접 바꾸지 않는다. */
    @Column(nullable = false, insertable = false, updatable = false)
    private long viewCount;

    /** 붙은 사진 수 (#1118) — 글을 읽는 같은 질의 안에서 센다(저장되는 칸이 아님 · 글마다 따로 묻지 않는다). */
    @Formula("(select count(*) from image img where img.post_id = id)")
    private long imageCount;
    /** 질문 게시판의 「해결」 표시 (#1117) — 바꾸는 것은 PostRepository.markSolved 하나뿐이다. */
    @Column(nullable = false, insertable = false, updatable = false)
    private boolean solved;

    /** 지우지 않은 댓글 수(대댓글 포함) (#1117) — 글을 읽는 같은 질의에서 센다(목록에서 글마다 따로 세지 않는다). */
    @Formula("(select count(*) from post_comment c where c.post_id = id and c.deleted = false and not exists (select 1 from comment_hidden ch where ch.comment_id = c.id))")
    private long commentCount;

    /** 답변 수 (#1117) — 글쓴이가 아닌 사람이 단, 지우지 않은 최상위 댓글. */
    @Formula("(select count(*) from post_comment c where c.post_id = id and c.parent_id is null and c.deleted = false and not exists (select 1 from comment_hidden ch where ch.comment_id = c.id) and c.member_id <> member_id)")
    private long answerCount;
    /** 공감(LIKE) 수 (#1116 · #1121 — 도움돼요 · 재밌어요는 세지 않음) — 글을 읽는 같은 질의에서 센다(목록에서 글마다 따로 묻지 않게). 읽기 전용. */
    @Formula("(select count(*) from post_like pl where pl.post_id = id and pl.kind = 'LIKE')")
    private long likeCount;

    protected Post() {
    }

    public Post(Board board, String title, String content, Member member) {
        this.board = board;
        this.title = title;
        this.content = content;
        this.member = member;
        this.createdAt = LocalDateTime.now();
    }

    public Long getId() { return id; }
    public String getTitle() { return title; }
    public String getContent() { return content; }
    public Long getBoardId() { return board.getId(); }
    public String getBoardName() { return board.getName(); }
    /** 숨긴 게시판의 글인가 — getter 이름이 아니라서 JSON · 질의 속성이 되지 않는다. */
    public boolean inHiddenBoard() { return board.isHidden(); }
    public String getAuthor() { return member.getNickname(); }
    public LocalDateTime getCreatedAt() { return createdAt; }
    public long getViewCount() { return viewCount; }
    public long getImageCount() { return imageCount; }
    /** 글쓴이의 프로필 사진 주소 (#1118) — 없으면 null(기본 아이콘). */
    public String getAuthorPhoto() { return Image.urlOf(member.getPhotoName()); }
    public boolean isSolved() { return solved; }
    public long getCommentCount() { return commentCount; }
    public long getAnswerCount() { return answerCount; }
    public long getLikeCount() { return likeCount; }

    /** 글쓴이인가 — getter 이름이 아니라서 JSON 이 되지 않는다. */
    boolean writtenBy(Long memberId) {
        return member != null && memberId != null && memberId.equals(member.getId());
    }

    public Long memberId() {
        return member == null ? null : member.getId();
    }
}
