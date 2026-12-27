-- V12: 글 저장 (#1126) — 한 사람이 한 글을 한 번. 기본 키가 (글, 회원) 이라 겹쳐 들어와도 한 건만 남는다.
-- 저장한 시각을 둔다(「저장한 글」을 최근 저장 순으로 보이고 「12월 17일에 저장」을 보인다). 새 표만 더하고 기존 표는 건드리지 않는다.
-- 글이 지워지면 저장도 같이 지운다(ON DELETE CASCADE).
CREATE TABLE post_save (
    post_id    BIGINT    NOT NULL,
    member_id  BIGINT    NOT NULL,
    created_at TIMESTAMP DEFAULT CURRENT_TIMESTAMP NOT NULL,
    PRIMARY KEY (post_id, member_id),
    CONSTRAINT fk_post_save_post FOREIGN KEY (post_id) REFERENCES post (id) ON DELETE CASCADE,
    CONSTRAINT fk_post_save_member FOREIGN KEY (member_id) REFERENCES member (id) ON DELETE CASCADE
);
-- 한 회원의 저장 목록을 최근 저장 순으로 찾을 때
CREATE INDEX idx_post_save_member ON post_save (member_id, created_at);
