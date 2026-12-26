package demo.board.notify;

import java.time.LocalDateTime;

/** 알림 목록 질의의 한 줄 (#1120) — 알림 · 한 사람 · 글 · 댓글을 한 번에 읽은 것. 화면에는 AlertView 로 내보낸다. */
public record AlertRow(Long id, String kind, String actor, String actorPhotoName, Long postId, Long commentId,
                       String postTitle, String commentContent, LocalDateTime createdAt, LocalDateTime readAt) {
}
