package demo.board;

import jakarta.validation.constraints.AssertTrue;
import jakarta.validation.constraints.NotBlank;

/**
 * 글쓰기 요청.
 * 제목은 앞뒤 공백을 지운 뒤 100자까지 받는다 (#133 · 공백 처리는 #45).
 * 글자 수는 코드포인트로 센다 — 한글 · 이모지도 한 글자.
 */
public record PostRequest(
        @NotBlank String title,
        @NotBlank String content,
        @NotBlank String author) {

    public static final int TITLE_MAX = 100;

    @AssertTrue(message = "제목은 " + TITLE_MAX + "자 이하로 입력하세요")
    boolean isTitleWithinLimit() {
        if (title == null) {
            return true; // 빈 값은 @NotBlank 가 막는다
        }
        String t = title.strip();
        return t.codePointCount(0, t.length()) <= TITLE_MAX;
    }
}
