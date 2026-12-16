package demo.board;

import jakarta.validation.constraints.AssertTrue;
import jakarta.validation.constraints.NotBlank;

/**
 * 글쓰기 요청.
 * 제목은 앞뒤 공백을 지운 뒤 100자까지 받는다 (#133 · 공백 처리는 #45). 내용은 DB 컬럼 단위(UTF-16)로 4000까지 받는다 — 이모지는 2로 센다 (#350).
 * 글자 수는 코드포인트로 센다 — 한글 · 이모지도 한 글자.
 */
public record PostRequest(
        @NotBlank String title,
        @NotBlank String content,
        @NotBlank String author) {

    public static final int TITLE_MAX = 100;
    public static final int CONTENT_MAX = 4000; // Post.content 컬럼 길이와 같다

    @AssertTrue(message = "제목은 " + TITLE_MAX + "자 이하로 입력하세요")
    boolean isTitleWithinLimit() {
        if (title == null) {
            return true; // 빈 값은 @NotBlank 가 막는다
        }
        String t = title.strip();
        return t.codePointCount(0, t.length()) <= TITLE_MAX;
    }

    @AssertTrue(message = "내용은 " + CONTENT_MAX + "자 이하로 입력하세요")
    boolean isContentWithinLimit() {
        if (content == null) {
            return true; // 빈 값은 @NotBlank 가 막는다
        }
        return content.length() <= CONTENT_MAX; // DB 컬럼 단위(UTF-16) — 이모지는 2로 센다
    }
}
