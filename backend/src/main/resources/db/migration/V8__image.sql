-- V8: 글 이미지 · 프로필 사진 (#1118)
-- image — 올린 사진 한 장. post_id 가 비어 있으면 아직 글에 붙지 않은 임시 사진(정리 대상) · 프로필 사진은 post_id 없이 member.photo_name 이 가리킨다.
-- 글이 지워지면 사진 행도 함께 지워진다(파일은 서버가 DB 커밋 뒤에 지운다).
CREATE TABLE image (
    id           BIGINT AUTO_INCREMENT PRIMARY KEY,
    owner_id     BIGINT      NOT NULL,
    stored_name  VARCHAR(60) NOT NULL UNIQUE,
    content_type VARCHAR(20) NOT NULL,
    byte_size    BIGINT      NOT NULL,
    kind         VARCHAR(8)  NOT NULL,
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
