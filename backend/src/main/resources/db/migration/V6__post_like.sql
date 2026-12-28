-- V6: 글 공감 (#1116) — 한 사람이 한 글에 한 번. 기본 키가 (글, 회원) 이라 겹쳐 들어와도 한 건만 남는다.
-- 글이 지워지면 공감도 같이 지운다(ON DELETE CASCADE) — 회원은 지우는 기능이 없지만 같은 규칙으로 둔다.
CREATE TABLE post_like (
    post_id   BIGINT NOT NULL,
    member_id BIGINT NOT NULL,
    PRIMARY KEY (post_id, member_id),
    CONSTRAINT fk_post_like_post FOREIGN KEY (post_id) REFERENCES post (id) ON DELETE CASCADE,
    CONSTRAINT fk_post_like_member FOREIGN KEY (member_id) REFERENCES member (id) ON DELETE CASCADE
);
-- 「받은 공감」 · 회원이 누른 글을 찾을 때
CREATE INDEX idx_post_like_member ON post_like (member_id);
