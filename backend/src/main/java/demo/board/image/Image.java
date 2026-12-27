package demo.board.image;

import demo.board.Times;
import jakarta.persistence.Column;
import jakarta.persistence.Entity;
import jakarta.persistence.GeneratedValue;
import jakarta.persistence.GenerationType;
import jakarta.persistence.Id;
import java.time.Instant;

/** 올린 사진 한 장 (#1118). 원래 파일 이름은 저장하지 않는다 — 저장 이름은 서버가 만든 UUID + 확장자. */
@Entity
public class Image {

    static final String POST = "POST";
    public static final String PROFILE = "PROFILE";

    @Id
    @GeneratedValue(strategy = GenerationType.IDENTITY)
    private Long id;

    @Column(nullable = false)
    private Long ownerId;

    @Column(nullable = false, unique = true, length = 60)
    private String storedName;

    @Column(nullable = false, length = 20)
    private String contentType;

    @Column(nullable = false)
    private long byteSize;

    /** POST(글에 붙일 사진) · PROFILE(프로필 사진) — 올릴 때 정해지고 바뀌지 않는다. */
    @Column(nullable = false, length = 8)
    private String kind;

    /** 쓰는 중인가 — 글에 붙었거나 프로필 사진으로 저장됐다. 거짓이면 임시 사진(버리기 · 정리 대상). 바꾸는 것은 ImageRepository 의 조건부 문장뿐이다. */
    @Column(nullable = false, insertable = false, updatable = false)
    private boolean used;

    /** 붙은 글. 비어 있으면 임시 사진이거나 프로필 사진. */
    @Column
    private Long postId;

    @Column(nullable = false)
    private int sortOrder;

    @Column(nullable = false)
    private Instant createdAt;

    protected Image() {
    }

    Image(Long ownerId, String storedName, String contentType, long byteSize, String kind) {
        this.ownerId = ownerId;
        this.storedName = storedName;
        this.contentType = contentType;
        this.byteSize = byteSize;
        this.kind = kind;
        this.createdAt = Times.now();
    }

    public Long getId() { return id; }
    public Long getOwnerId() { return ownerId; }
    public String getStoredName() { return storedName; }
    String getContentType() { return contentType; }
    public String getKind() { return kind; }
    Long getPostId() { return postId; }
    int getSortOrder() { return sortOrder; }

    boolean isUsed() { return used; }

    public static String urlOf(String storedName) {
        return storedName == null ? null : "/api/images/" + storedName;
    }
}
