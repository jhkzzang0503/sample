package demo.board.comment;

import jakarta.validation.constraints.AssertTrue;
import jakarta.validation.constraints.NotBlank;

/**
 * 댓글 쓰기 요청 (#1117). 앞뒤 공백을 지운 뒤 300자(코드포인트)까지.
 * parentId 가 있으면 그 댓글에 다는 대댓글이다. 작성자는 입력받지 않고 로그인 회원이 된다.
 */
public record CommentRequest(@NotBlank(message = "댓글을 입력하세요") String content, Long parentId) {

    public static final int MAX = 300;

    // @NotBlank 는 전각 공백(U+3000) 같은 공백을 빈 글로 보지 않는다 — strip() 과 같은 기준으로 한 번 더 막는다 (#1244)
    @AssertTrue(message = "댓글을 입력하세요")
    boolean isContentNotOnlySpaces() {
        return content == null || !content.strip().isEmpty(); // null 은 @NotBlank 가 막는다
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
