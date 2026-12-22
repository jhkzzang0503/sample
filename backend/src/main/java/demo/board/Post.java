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
}
