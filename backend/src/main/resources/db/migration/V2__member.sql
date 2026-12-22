-- V2: 회원 표 + 글을 작성 회원과 잇기 (#1071)
-- 연습용 옛 글은 주인이 없으므로 비운다 (사람 결정 2026-12-22)
DELETE FROM post;

CREATE TABLE member (
    id            BIGINT AUTO_INCREMENT PRIMARY KEY,
    login_id      VARCHAR(20)  NOT NULL UNIQUE,
    nickname      VARCHAR(12)  NOT NULL UNIQUE,
    password_hash VARCHAR(100) NOT NULL,
    created_at    TIMESTAMP    NOT NULL
);

ALTER TABLE post DROP COLUMN author;
ALTER TABLE post ADD COLUMN member_id BIGINT NOT NULL;
ALTER TABLE post ADD CONSTRAINT fk_post_member FOREIGN KEY (member_id) REFERENCES member (id);
