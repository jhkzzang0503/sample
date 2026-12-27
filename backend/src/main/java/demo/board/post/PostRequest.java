package demo.board.post;

import demo.board.image.ImageRules;
import jakarta.validation.constraints.AssertTrue;
import jakarta.validation.constraints.NotBlank;
import jakarta.validation.constraints.NotNull;
import jakarta.validation.constraints.Size;
import java.util.List;

/**
 * 글쓰기 요청.
 * 제목은 앞뒤 공백을 지운 뒤 100자까지 받는다 (#133 · 공백 처리는 #45).
 * 글자 수는 코드포인트로 센다 — 한글 · 이모지도 한 글자.
 * 게시판(boardId)을 골라야 한다 (#1113).
 * 내용은 4000자까지 받는다. 작성자는 입력받지 않고 로그인 회원이 된다 (#1071).
 * imageIds — 붙일 사진 번호(먼저 올려 둔 것 · 최대 3장 · 순서대로 · #1118). 안 보내면 새 글은 사진 없음, 고치기는 사진 그대로.
 * 내용은 DB 칸(4000)이 UTF-16 단위로 세므로 코드포인트 · UTF-16 둘 다 4000 이하여야 한다.
 */
public record PostRequest(
        @NotNull(message = "게시판을 고르세요") Long boardId,
        @NotBlank(message = "제목을 입력하세요") String title,
        @NotBlank(message = "내용을 입력하세요") String content,
        @Size(max = ImageRules.MAX_PER_POST, message = "사진은 3장까지 넣을 수 있어요") List<Long> imageIds) {

    public static final int TITLE_MAX = 100;
    public static final int CONTENT_MAX = 4000;

    // @NotBlank 는 전각 공백(U+3000) 같은 공백을 빈 글로 보지 않는다 — 글자 수를 세는 strip() 과 같은 기준으로 한 번 더 막는다 (#1244)
    @AssertTrue(message = "제목을 입력하세요")
    boolean isTitleNotOnlySpaces() {
        return title == null || !title.strip().isEmpty(); // null 은 @NotBlank 가 막는다
    }

    @AssertTrue(message = "내용을 입력하세요")
    boolean isContentNotOnlySpaces() {
        return content == null || !content.strip().isEmpty(); // null 은 @NotBlank 가 막는다
    }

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
}
