-- V4: 게시판에 숨김 · 관리자만 쓰기 표시를 두고, 글을 게시판과 잇기 (#1113)
ALTER TABLE board ADD COLUMN hidden BOOLEAN DEFAULT FALSE NOT NULL;
ALTER TABLE board ADD COLUMN admin_only BOOLEAN DEFAULT FALSE NOT NULL;
UPDATE board SET admin_only = TRUE WHERE name = '공지';

-- 있는 글은 「자유」 게시판으로 옮긴 뒤 NOT NULL + 외래 키를 건다
ALTER TABLE post ADD COLUMN board_id BIGINT;
UPDATE post SET board_id = (SELECT id FROM board WHERE name = '자유');
ALTER TABLE post ALTER COLUMN board_id SET NOT NULL;
ALTER TABLE post ADD CONSTRAINT fk_post_board FOREIGN KEY (board_id) REFERENCES board (id);
