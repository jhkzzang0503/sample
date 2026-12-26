package demo.board.member;

import jakarta.persistence.Column;
import jakarta.persistence.Entity;
import jakarta.persistence.GeneratedValue;
import jakarta.persistence.GenerationType;
import jakarta.persistence.Id;
import java.time.LocalDateTime;

/** 회원 (#1071). 비밀번호는 BCrypt 해시만 저장한다 (SEC-011). */
@Entity
public class Member {

    @Id
    @GeneratedValue(strategy = GenerationType.IDENTITY)
    private Long id;

    @Column(nullable = false, unique = true, length = 20)
    private String loginId;

    @Column(nullable = false, unique = true, length = 12)
    private String nickname;

    /** 소개 한 줄 (#1112) — 일반 텍스트 · 60자(코드포인트)까지 — 칸은 UTF-16 단위라 120. */
    @Column(nullable = false, length = 120)
    private String bio = "";

    /** 프로필 사진의 저장 이름 (#1118) — 없으면 기본 아이콘. 바꾸는 것은 내 정보 저장뿐이다. */
    @Column(length = 60)
    private String photoName;

    @Column(nullable = false, length = 100)
    private String passwordHash;

    @Column(nullable = false)
    private LocalDateTime createdAt;

    /** 이용 정지 (#1128) — 기간 없이 켜고 끈다. 바꾸는 것은 MemberRepository.setSuspended 뿐이다. */
    @Column(nullable = false, insertable = false, updatable = false)
    private boolean suspended;

    protected Member() {
    }

    public Member(String loginId, String nickname, String passwordHash) {
        this.loginId = loginId;
        this.nickname = nickname;
        this.passwordHash = passwordHash;
        this.createdAt = LocalDateTime.now();
    }

    public Long getId() { return id; }
    public String getLoginId() { return loginId; }
    public String getNickname() { return nickname; }
    public String getBio() { return bio; }
    public String getPhotoName() { return photoName; }
    void setPhotoName(String photoName) { this.photoName = photoName; }

    /** 내 정보 고치기 (#1112). 아이디 · 비밀번호는 바꾸지 않는다. */
    public void updateProfile(String nickname, String bio) {
        this.nickname = nickname;
        this.bio = bio;
    }

    public boolean isSuspended() { return suspended; }
    public String getPasswordHash() { return passwordHash; }
    public LocalDateTime getCreatedAt() { return createdAt; }
}
