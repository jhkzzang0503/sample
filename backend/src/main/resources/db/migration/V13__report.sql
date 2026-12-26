-- V13: 신고 — 글 · 댓글 (#1127). 한 사람이 같은 글(댓글)을 한 번만 신고한다 — 유일 키가 겹쳐 들어온 두 번째 요청을 막는다.
-- 대상은 글 또는 댓글 둘 중 하나(post_id · comment_id 중 정확히 하나). 사유는 코드로 저장한다(허용 목록은 서버가 정한다).
-- 처리 상태 · 처리자 칸은 신고 처리 화면(#1128)에서 더한다. 글이 지워지면 신고도 함께 지우고, 댓글은 행이 남으므로 신고도 남는다.
-- 새 표만 더하고 기존 표는 건드리지 않는다.
CREATE TABLE report (
    id          BIGINT AUTO_INCREMENT PRIMARY KEY,
    reporter_id BIGINT       NOT NULL,
    post_id     BIGINT,
    comment_id  BIGINT,
    reason      VARCHAR(20)  NOT NULL,
    detail      VARCHAR(400),
    created_at  TIMESTAMP DEFAULT CURRENT_TIMESTAMP NOT NULL,
    CONSTRAINT fk_report_reporter FOREIGN KEY (reporter_id) REFERENCES member (id) ON DELETE CASCADE,
    CONSTRAINT fk_report_post FOREIGN KEY (post_id) REFERENCES post (id) ON DELETE CASCADE,
    CONSTRAINT fk_report_comment FOREIGN KEY (comment_id) REFERENCES post_comment (id) ON DELETE CASCADE,
    CONSTRAINT ck_report_one_target CHECK ((post_id IS NULL) <> (comment_id IS NULL)),
    CONSTRAINT uq_report_post UNIQUE (reporter_id, post_id),
    CONSTRAINT uq_report_comment UNIQUE (reporter_id, comment_id)
);
CREATE INDEX idx_report_post ON report (post_id);
CREATE INDEX idx_report_comment ON report (comment_id);
