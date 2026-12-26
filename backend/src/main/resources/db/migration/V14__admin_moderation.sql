-- V14: 관리자 화면 — 신고 처리 · 글 · 댓글 숨김 · 회원 이용 정지 · 처리 기록 (#1128)
-- 숨김은 글 · 댓글 행을 지우지 않고 표시만 한다(되살리면 그대로 다시 보임). 정지는 기간 없이 켜고 끈다.
ALTER TABLE member ADD COLUMN suspended BOOLEAN DEFAULT FALSE NOT NULL;
ALTER TABLE post ADD COLUMN hidden BOOLEAN DEFAULT FALSE NOT NULL;
-- 댓글의 숨김은 post_comment 에 칸을 더하지 않고 따로 표시한다(숨긴 댓글만 한 줄) — H2 가 칸을 더할 때 표를 다시 만들어 댓글 공감 · 글 삭제가 겹칠 때 교착이 나기 때문이다.
CREATE TABLE comment_hidden (
    comment_id BIGINT PRIMARY KEY,
    hidden_at  TIMESTAMP DEFAULT CURRENT_TIMESTAMP NOT NULL,
    CONSTRAINT fk_comment_hidden FOREIGN KEY (comment_id) REFERENCES post_comment (id) ON DELETE CASCADE
);

-- 신고 — 처리 상태(WAIT 기다림 · HIDE 숨김 · PASS 문제없음) · 처리자 · 신고할 때의 내용 사본.
-- 쓴 사람이 글 · 댓글을 지우거나 고쳐도 신고와 사본이 남도록, 글 · 댓글이 지워져도 신고를 지우지 않고 대상 칸만 비운다.
ALTER TABLE report ADD COLUMN target_kind VARCHAR(10);
ALTER TABLE report ADD COLUMN target_title VARCHAR(255);
ALTER TABLE report ADD COLUMN target_content VARCHAR(4000);
ALTER TABLE report ADD COLUMN target_author_id BIGINT;
ALTER TABLE report ADD COLUMN target_author VARCHAR(12);
ALTER TABLE report ADD COLUMN status VARCHAR(10) DEFAULT 'WAIT' NOT NULL;
ALTER TABLE report ADD COLUMN handled_by BIGINT;
ALTER TABLE report ADD COLUMN handled_at TIMESTAMP;

UPDATE report SET target_kind = CASE WHEN post_id IS NOT NULL THEN 'POST' ELSE 'COMMENT' END;
ALTER TABLE report ALTER COLUMN target_kind SET NOT NULL;

-- 이 변경 전에 들어온 신고는 지금 남아 있는 내용으로 사본을 채운다(이미 지워진 댓글은 내용이 비어 있다 — 비어도 목록은 깨지지 않는다).
UPDATE report r SET
    target_title = (SELECT p.title FROM post p WHERE p.id = r.post_id),
    target_content = (SELECT p.content FROM post p WHERE p.id = r.post_id),
    target_author_id = (SELECT p.member_id FROM post p WHERE p.id = r.post_id)
WHERE r.post_id IS NOT NULL;
UPDATE report r SET
    target_title = (SELECT p.title FROM post_comment c JOIN post p ON p.id = c.post_id WHERE c.id = r.comment_id),
    target_content = (SELECT c.content FROM post_comment c WHERE c.id = r.comment_id),
    target_author_id = (SELECT c.member_id FROM post_comment c WHERE c.id = r.comment_id)
WHERE r.comment_id IS NOT NULL;
UPDATE report r SET target_author = (SELECT m.nickname FROM member m WHERE m.id = r.target_author_id)
WHERE r.target_author_id IS NOT NULL;

-- 「글(댓글) 중 정확히 하나」 확인은 대상이 지워져 비면 깨지므로 종류 칸(target_kind)으로 바꾼다. 같은 사람의 중복 신고 막기(유일 키)는 그대로 둔다.
ALTER TABLE report DROP CONSTRAINT ck_report_one_target;
ALTER TABLE report DROP CONSTRAINT fk_report_post;
ALTER TABLE report DROP CONSTRAINT fk_report_comment;
ALTER TABLE report ADD CONSTRAINT fk_report_post FOREIGN KEY (post_id) REFERENCES post (id) ON DELETE SET NULL;
ALTER TABLE report ADD CONSTRAINT fk_report_comment FOREIGN KEY (comment_id) REFERENCES post_comment (id) ON DELETE SET NULL;
ALTER TABLE report ADD CONSTRAINT ck_report_kind CHECK (
    (target_kind = 'POST' AND comment_id IS NULL) OR (target_kind = 'COMMENT' AND post_id IS NULL));
ALTER TABLE report ADD CONSTRAINT ck_report_status CHECK (status IN ('WAIT', 'HIDE', 'PASS'));
CREATE INDEX idx_report_status ON report (status);
CREATE INDEX idx_report_target_author ON report (target_author_id);

-- 처리 기록 (SEC-007 · 008) — 누가 · 무엇을 · 전후. 글 내용 · 비밀값은 넣지 않는다(대상은 종류 · 번호 · 쓴 사람 닉네임뿐).
-- 기록은 회원 · 글이 지워져도 남아야 하므로 외래 키를 걸지 않고, 행위자 닉네임도 그때의 것을 적는다.
CREATE TABLE admin_action (
    id           BIGINT AUTO_INCREMENT PRIMARY KEY,
    actor_id     BIGINT       NOT NULL,
    actor_name   VARCHAR(12)  NOT NULL,
    action       VARCHAR(30)  NOT NULL,
    target_type  VARCHAR(10)  NOT NULL,
    target_id    BIGINT,
    target_label VARCHAR(100) NOT NULL,
    before_value VARCHAR(20),
    after_value  VARCHAR(20),
    created_at   TIMESTAMP DEFAULT CURRENT_TIMESTAMP NOT NULL
);
CREATE INDEX idx_admin_action_created ON admin_action (created_at);
