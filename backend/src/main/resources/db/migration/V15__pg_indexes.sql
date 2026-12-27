-- V15: PostgreSQL 색인 (#1299) — PostgreSQL 은 외래 키에 색인을 저절로 만들지 않는다(H2 는 만들었다).
-- 앞의 다섯은 그래서 없어지는 것을 채우고, 마지막은 홈의 기간 조건용이다.
CREATE INDEX ix_post_member ON post (member_id, id);
CREATE INDEX ix_post_board ON post (board_id, id);
CREATE INDEX ix_comment_member ON post_comment (member_id, id);
CREATE INDEX ix_notification_post ON notification (post_id);
CREATE INDEX ix_notification_actor ON notification (actor_id);
CREATE INDEX ix_post_created ON post (created_at);
