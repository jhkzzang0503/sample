package demo.board.post;

import jakarta.persistence.Column;
import jakarta.persistence.Entity;
import jakarta.persistence.GeneratedValue;
import jakarta.persistence.GenerationType;
import jakarta.persistence.Id;

/**
 * 게시판 (#1113). 기본 넷(자유 · 질문 · 정보 · 공지)은 V1 이 심는다.
 * hidden 이면 목록 · 글 · 쓰기에서 없는 게시판처럼 다룬다(켜고 끄는 화면은 관리자 화면 · #1114).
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

    /** 한 줄 소개 — 목록 위 카드에 보인다. 비어 있으면 화면이 그 줄을 감춘다. */
    @Column(nullable = false, length = 100)
    private String intro = "";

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
    public String getIntro() { return intro; }

    /** 숨김 · 되살림 (#1114) — 글은 그대로 두고 이 표시만 바꾼다. */
    public void setHidden(boolean hidden) { this.hidden = hidden; }
}
