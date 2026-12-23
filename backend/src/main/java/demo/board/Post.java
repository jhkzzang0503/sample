package demo.board;

import jakarta.persistence.Column;
import jakarta.persistence.Entity;
import jakarta.persistence.GeneratedValue;
import jakarta.persistence.GenerationType;
import jakarta.persistence.Id;
import jakarta.persistence.JoinColumn;
import jakarta.persistence.ManyToOne;
import com.fasterxml.jackson.annotation.JsonIgnore;
import java.time.LocalDateTime;

@Entity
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
    boolean inHiddenBoard() { return board.isHidden(); }
    public String getAuthor() { return member.getNickname(); }
    public LocalDateTime getCreatedAt() { return createdAt; }
    public long getViewCount() { return viewCount; }

    /** 글쓴이인가 — getter 이름이 아니라서 JSON 이 되지 않는다. */
    boolean writtenBy(Long memberId) {
        return member != null && memberId != null && memberId.equals(member.getId());
    }

    Long memberId() {
        return member == null ? null : member.getId();
    }

    /** 고치기 (#1115) — 작성자 · 작성 시각 · 조회 수는 그대로. */
    void edit(Board board, String title, String content) {
        this.board = board;
        this.title = title;
        this.content = content;
    }
}
