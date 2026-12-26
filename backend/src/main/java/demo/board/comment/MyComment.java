package demo.board.comment;

import java.time.LocalDateTime;

/** 내 활동의 댓글 한 건 (#1125) — 내가 쓴 댓글과 그 글의 제목 · 게시판. 글마다 따로 읽지 않으려고 한 질의로 함께 읽는다. */
public record MyComment(Long id, Long postId, String postTitle, String boardName, String content, LocalDateTime createdAt) {
}
