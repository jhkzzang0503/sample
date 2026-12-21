-- V1: 글 표 + 게시판 기본 시드 (#1069)
CREATE TABLE post (
    id         BIGINT AUTO_INCREMENT PRIMARY KEY,
    title      VARCHAR(255)  NOT NULL,
    content    VARCHAR(4000) NOT NULL,
    author     VARCHAR(255)  NOT NULL,
    created_at TIMESTAMP     NOT NULL
);

CREATE TABLE board (
    id   BIGINT AUTO_INCREMENT PRIMARY KEY,
    name VARCHAR(50) NOT NULL UNIQUE
);

INSERT INTO board (name) VALUES ('자유'), ('질문'), ('정보'), ('공지');
