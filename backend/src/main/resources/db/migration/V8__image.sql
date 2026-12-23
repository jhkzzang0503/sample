-- V8: 글 이미지 · 프로필 사진 (#1118)
-- image — 올린 사진 한 장. used 가 거짓이면 아직 안 쓰는 임시 사진(버리기 · 정리 대상) · 글에 붙이거나 프로필 사진으로 저장할 때 참이 된다.
-- 쓰는 중으로 바꾸기 · 버리기 · 정리가 모두 이 칸 한 곳을 조건으로 한 문장으로 처리돼 겹쳐도 한 쪽만 이긴다.
-- 프로필 사진은 post_id 없이 member.photo_name 이 가리킨다.
-- 글이 지워지면 사진 행도 함께 지워진다(파일은 서버가 DB 커밋 뒤에 지운다).
CREATE TABLE image (
    id           BIGINT AUTO_INCREMENT PRIMARY KEY,
    owner_id     BIGINT      NOT NULL,
    stored_name  VARCHAR(60) NOT NULL UNIQUE,
    content_type VARCHAR(20) NOT NULL,
    byte_size    BIGINT      NOT NULL,
    kind         VARCHAR(8)  NOT NULL,
    used         BOOLEAN     NOT NULL DEFAULT FALSE,
    post_id      BIGINT,
    sort_order   INT         NOT NULL DEFAULT 0,
    created_at   TIMESTAMP   NOT NULL,
    CONSTRAINT fk_image_owner FOREIGN KEY (owner_id) REFERENCES member (id),
    CONSTRAINT fk_image_post FOREIGN KEY (post_id) REFERENCES post (id) ON DELETE CASCADE
);
CREATE INDEX idx_image_post ON image (post_id);
CREATE INDEX idx_image_owner ON image (owner_id);

-- 프로필 사진 — 저장된 이름(없으면 기본 아이콘)
ALTER TABLE member ADD COLUMN photo_name VARCHAR(60);
