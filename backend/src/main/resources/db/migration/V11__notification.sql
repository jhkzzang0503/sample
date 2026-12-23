-- V11: 알림 (#1120) — 내 글 · 내 댓글에 댓글 · 답글 · 공감이 달리면 한 줄씩. 받는 사람 것만 보인다.
-- dedupe_key 는 같은 일이 두 번 쌓이지 않게 하는 유일 키(예: 「LIKE:글:누른사람」 · 「COMMENT:댓글:받는사람」) —
--   공감을 껐다 켜도 한 줄만 남는다. 글 · 댓글이 지워지면 알림도 같이 지운다(ON DELETE CASCADE).
-- 번호는 V9 · V10(같은 시기에 만드는 다른 이슈)을 건너뛴다 — 머지 순서대로 채워진다.
CREATE TABLE notification (
    id           BIGINT AUTO_INCREMENT PRIMARY KEY,
    recipient_id BIGINT       NOT NULL,
    actor_id     BIGINT       NOT NULL,
    kind         VARCHAR(20)  NOT NULL,
    post_id      BIGINT       NOT NULL,
    comment_id   BIGINT,
    dedupe_key   VARCHAR(80)  NOT NULL,
    created_at   TIMESTAMP    NOT NULL,
    read_at      TIMESTAMP,
    CONSTRAINT uq_notification_key UNIQUE (dedupe_key),
    CONSTRAINT fk_notification_recipient FOREIGN KEY (recipient_id) REFERENCES member (id) ON DELETE CASCADE,
    CONSTRAINT fk_notification_actor FOREIGN KEY (actor_id) REFERENCES member (id) ON DELETE CASCADE,
    CONSTRAINT fk_notification_post FOREIGN KEY (post_id) REFERENCES post (id) ON DELETE CASCADE,
    CONSTRAINT fk_notification_comment FOREIGN KEY (comment_id) REFERENCES post_comment (id) ON DELETE CASCADE
);
-- 목록(받는 사람 · 최근 순) · 30초마다 도는 안 읽은 개수(받는 사람 · 안 읽음)
CREATE INDEX ix_notification_recipient ON notification (recipient_id, id);
CREATE INDEX ix_notification_unread ON notification (recipient_id, read_at);
CREATE INDEX ix_notification_comment ON notification (comment_id);
