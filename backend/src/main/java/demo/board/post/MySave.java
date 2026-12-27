package demo.board.post;

import java.time.LocalDateTime;

/** 내 활동의 저장한 글 한 건 (#1126) — 글의 게시판 · 제목 · 작성자와 저장한 시각. 글마다 따로 읽지 않으려고 한 질의로 함께 읽는다. */
public record MySave(Long postId, String boardName, String title, String author, LocalDateTime savedAt) {
}
