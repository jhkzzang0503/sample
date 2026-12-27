-- V5: 글에 조회 수 칸을 둔다 (#1115) — 있는 글은 0 에서 시작
ALTER TABLE post ADD COLUMN view_count BIGINT DEFAULT 0 NOT NULL;
