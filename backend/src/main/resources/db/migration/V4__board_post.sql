-- V4: 게시판에 숨김 · 관리자만 쓰기 표시를 두고, 글을 게시판과 잇기 (#1113)
ALTER TABLE board ADD COLUMN hidden BOOLEAN DEFAULT FALSE NOT NULL;
ALTER TABLE board ADD COLUMN admin_only BOOLEAN DEFAULT FALSE NOT NULL;
UPDATE board SET admin_only = TRUE WHERE name = '공지';
ALTER TABLE board ADD COLUMN intro VARCHAR(100) DEFAULT '' NOT NULL;
UPDATE board SET intro = '편하게 이야기해요' WHERE name = '자유';
UPDATE board SET intro = '모르는 건 물어보면 돼요' WHERE name = '질문';
UPDATE board SET intro = '알면 도움 되는 걸 나눠요' WHERE name = '정보';
UPDATE board SET intro = '꼭 알아야 할 소식이에요' WHERE name = '공지';

-- 있는 글은 「자유」 게시판으로 옮긴 뒤 NOT NULL + 외래 키를 건다
ALTER TABLE post ADD COLUMN board_id BIGINT;
UPDATE post SET board_id = (SELECT id FROM board WHERE name = '자유');
ALTER TABLE post ALTER COLUMN board_id SET NOT NULL;
ALTER TABLE post ADD CONSTRAINT fk_post_board FOREIGN KEY (board_id) REFERENCES board (id);
