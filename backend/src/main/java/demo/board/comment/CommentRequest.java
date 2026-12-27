package demo.board.comment;

import demo.board.TextRules;
import jakarta.validation.constraints.AssertTrue;
import jakarta.validation.constraints.NotBlank;

/**
 * 댓글 쓰기 요청 (#1117). 앞뒤 공백을 지운 뒤 300자(코드포인트)까지.
 * parentId 가 있으면 그 댓글에 다는 대댓글이다. 작성자는 입력받지 않고 로그인 회원이 된다.
 */
public record CommentRequest(@NotBlank(message = "댓글을 입력하세요") String content, Long parentId) {

    public static final int MAX = 300;

    // @NotBlank 는 전각 공백(U+3000) 같은 공백을 빈 글로 보지 않는다 (#1244). 눈에 보이지 않는 다른 글자(U+00A0 · U+200B · U+3164 등)뿐인
    // 글도 빈 글이다 — 그런 글자를 품은 정상 글(이모지 등)은 막지 않는다 (#1295)
    @AssertTrue(message = "댓글을 입력하세요")
    boolean isContentNotOnlySpaces() {
        return content == null || !TextRules.looksEmpty(content); // null 은 @NotBlank 가 막는다
    }

    @AssertTrue(message = TextRules.NUL_MESSAGE)
    boolean isContentWithoutNul() {
        return !TextRules.hasNul(content);
    }

    @AssertTrue(message = "댓글은 " + MAX + "자 이하로 입력하세요")
    boolean isContentWithinLimit() {
        if (content == null) {
            return true; // 빈 값은 @NotBlank 가 막는다
        }
        String t = content.strip();
        // DB 칸이 UTF-16 단위(600)라 length() 도 함께 본다
        return t.codePointCount(0, t.length()) <= MAX && t.length() <= MAX * 2;
    }
}
