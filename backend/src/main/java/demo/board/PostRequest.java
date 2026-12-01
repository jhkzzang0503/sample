package demo.board;

import jakarta.validation.constraints.NotBlank;

/**
 * 글쓰기 요청.
 * 제목 길이 제한은 일부러 넣지 않았다 — 시연 이슈 「제목 길이 제한」에서 AI가 추가한다.
 */
public record PostRequest(
        @NotBlank String title,
        @NotBlank String content,
        @NotBlank String author) {
}
