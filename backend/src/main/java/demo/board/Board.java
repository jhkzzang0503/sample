package demo.board;

import jakarta.persistence.Column;
import jakarta.persistence.Entity;
import jakarta.persistence.GeneratedValue;
import jakarta.persistence.GenerationType;
import jakarta.persistence.Id;

/**
 * 게시판 (#1113). 기본 넷(자유 · 질문 · 정보 · 공지)은 V1 이 심는다.
 * hidden 이면 목록 · 글 · 쓰기에서 없는 게시판처럼 다룬다(켜고 끄는 화면은 F5b).
 * adminOnly 이면 관리자(ROLE_ADMIN)만 쓸 수 있다 — 이름이 아니라 이 표시로 알아본다.
 */
@Entity
public class Board {

    @Id
    @GeneratedValue(strategy = GenerationType.IDENTITY)
    private Long id;

    @Column(nullable = false, unique = true, length = 50)
    private String name;

    @Column(nullable = false)
    private boolean hidden;

    @Column(nullable = false)
    private boolean adminOnly;

    protected Board() {
    }

    public Board(String name, boolean hidden, boolean adminOnly) {
        this.name = name;
        this.hidden = hidden;
        this.adminOnly = adminOnly;
    }

    public Long getId() { return id; }
    public String getName() { return name; }
    public boolean isHidden() { return hidden; }
    public boolean isAdminOnly() { return adminOnly; }
}
