-- V10: 글 반응 3종 (#1121) — 공감 · 도움돼요 · 재밌어요. 기본 키가 (글, 회원) 그대로라 한 사람이 한 글에 하나만 남는다.
-- 이미 있는 공감은 「LIKE」(공감)로 남는다. 정해진 세 가지 밖의 값은 DB 도 거부한다.
ALTER TABLE post_like ADD COLUMN kind VARCHAR(10) DEFAULT 'LIKE' NOT NULL;
ALTER TABLE post_like ADD CONSTRAINT ck_post_like_kind CHECK (kind IN ('LIKE', 'HELPFUL', 'FUNNY'));
