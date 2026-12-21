package demo.board;

import jakarta.validation.constraints.AssertTrue;
import jakarta.validation.constraints.NotBlank;

/**
 * 글쓰기 요청.
 * 제목은 앞뒤 공백을 지운 뒤 100자까지 받는다 (#133 · 공백 처리는 #45).
 * 글자 수는 코드포인트로 센다 — 한글 · 이모지도 한 글자.
 * 내용은 4000자까지, 작성자는 앞뒤 공백을 지운 뒤 20자까지 받는다 (#940).
 * 내용은 DB 칸(4000)이 UTF-16 단위로 세므로 코드포인트 · UTF-16 둘 다 4000 이하여야 한다.
 */
public record PostRequest(
        @NotBlank String title,
        @NotBlank String content,
        String author) {

    public static final int TITLE_MAX = 100;
    public static final int CONTENT_MAX = 4000;
    public static final int AUTHOR_MAX = 20;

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
        // DB 칸이 UTF-16 단위라 length() 가 CONTENT_MAX 이하면 코드포인트 수도 그 이하다
        return content.length() <= CONTENT_MAX && content.codePointCount(0, content.length()) <= CONTENT_MAX;
    }

    @AssertTrue(message = "작성자는 " + AUTHOR_MAX + "자 이하로 입력하세요")
    boolean isAuthorWithinLimit() {
        if (author == null) {
            return true; // 없으면 「익명」으로 저장된다 (#375)
        }
        String a = author.strip();
        return a.codePointCount(0, a.length()) <= AUTHOR_MAX;
    }
}
