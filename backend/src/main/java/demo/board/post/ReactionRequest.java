package demo.board.post;

import jakarta.validation.constraints.NotNull;

/** 반응 고르기 요청 (#1121) — kind 는 LIKE · HELPFUL · FUNNY 만. 다른 값은 읽을 수 없어 400. */
public record ReactionRequest(@NotNull(message = "반응 종류를 고르세요") ReactionKind kind) {
}
