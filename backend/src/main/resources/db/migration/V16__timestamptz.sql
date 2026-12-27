-- V16: 시각 칸을 시간대 있는 형으로 (#1300) — 시각은 UTC 순간으로 저장하고 화면에서만 서울 시각으로 보인다.
-- 지금까지의 값은 서울 시계로 들어 있다(서버를 서울 시간대로 고정해 저장했다 · #1243). 그 값을 서울 시각으로 읽어 같은 순간으로 옮긴다.
-- 시간대를 밝히지 않고 형만 바꾸면 접속 시간대로 읽혀 9시간 어긋날 수 있다. DEFAULT CURRENT_TIMESTAMP 는 그대로 둔다.
ALTER TABLE post ALTER COLUMN created_at TYPE TIMESTAMP WITH TIME ZONE USING created_at AT TIME ZONE 'Asia/Seoul';
ALTER TABLE member ALTER COLUMN created_at TYPE TIMESTAMP WITH TIME ZONE USING created_at AT TIME ZONE 'Asia/Seoul';
ALTER TABLE post_comment ALTER COLUMN created_at TYPE TIMESTAMP WITH TIME ZONE USING created_at AT TIME ZONE 'Asia/Seoul';
ALTER TABLE image ALTER COLUMN created_at TYPE TIMESTAMP WITH TIME ZONE USING created_at AT TIME ZONE 'Asia/Seoul';
ALTER TABLE notification ALTER COLUMN created_at TYPE TIMESTAMP WITH TIME ZONE USING created_at AT TIME ZONE 'Asia/Seoul';
ALTER TABLE notification ALTER COLUMN read_at TYPE TIMESTAMP WITH TIME ZONE USING read_at AT TIME ZONE 'Asia/Seoul';
ALTER TABLE post_save ALTER COLUMN created_at TYPE TIMESTAMP WITH TIME ZONE USING created_at AT TIME ZONE 'Asia/Seoul';
ALTER TABLE report ALTER COLUMN created_at TYPE TIMESTAMP WITH TIME ZONE USING created_at AT TIME ZONE 'Asia/Seoul';
ALTER TABLE report ALTER COLUMN handled_at TYPE TIMESTAMP WITH TIME ZONE USING handled_at AT TIME ZONE 'Asia/Seoul';
ALTER TABLE comment_hidden ALTER COLUMN hidden_at TYPE TIMESTAMP WITH TIME ZONE USING hidden_at AT TIME ZONE 'Asia/Seoul';
ALTER TABLE admin_action ALTER COLUMN created_at TYPE TIMESTAMP WITH TIME ZONE USING created_at AT TIME ZONE 'Asia/Seoul';
