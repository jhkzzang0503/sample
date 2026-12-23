-- V7: 댓글 표 + 글의 「해결」 표시 (#1117)
-- 댓글은 지워도 행을 남기고 deleted 로 표시한다(대댓글이 매달려 있을 수 있어서) — 글을 지우면 같이 지워진다.
ALTER TABLE post ADD COLUMN solved BOOLEAN DEFAULT FALSE NOT NULL;

CREATE TABLE post_comment (
    id         BIGINT AUTO_INCREMENT PRIMARY KEY,
    post_id    BIGINT        NOT NULL,
    parent_id  BIGINT,
    member_id  BIGINT        NOT NULL,
    content    VARCHAR(600)  NOT NULL,
    deleted    BOOLEAN       DEFAULT FALSE NOT NULL,
    created_at TIMESTAMP     NOT NULL,
    CONSTRAINT fk_comment_post FOREIGN KEY (post_id) REFERENCES post (id) ON DELETE CASCADE,
    CONSTRAINT fk_comment_parent FOREIGN KEY (parent_id) REFERENCES post_comment (id) ON DELETE CASCADE,
    CONSTRAINT fk_comment_member FOREIGN KEY (member_id) REFERENCES member (id)
);
CREATE INDEX ix_comment_post ON post_comment (post_id);
CREATE INDEX ix_comment_parent ON post_comment (parent_id);
