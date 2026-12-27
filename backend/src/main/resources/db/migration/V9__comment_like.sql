-- V9: 댓글 공감 (#1119) — 한 사람이 한 댓글에 한 번. 기본 키가 (댓글, 회원) 이라 겹쳐 들어와도 한 건만 남는다.
-- 글(댓글)이 지워지면 공감도 같이 지운다(ON DELETE CASCADE). 댓글을 「지운 표시」로 바꿀 때는 서버가 공감 행을 지운다.
CREATE TABLE comment_like (
    comment_id BIGINT NOT NULL,
    member_id  BIGINT NOT NULL,
    PRIMARY KEY (comment_id, member_id),
    CONSTRAINT fk_comment_like_comment FOREIGN KEY (comment_id) REFERENCES post_comment (id) ON DELETE CASCADE,
    CONSTRAINT fk_comment_like_member FOREIGN KEY (member_id) REFERENCES member (id) ON DELETE CASCADE
);
CREATE INDEX idx_comment_like_member ON comment_like (member_id);
