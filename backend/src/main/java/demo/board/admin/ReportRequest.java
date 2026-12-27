package demo.board.admin;

import demo.board.TextRules;
import jakarta.validation.constraints.AssertTrue;
import jakarta.validation.constraints.NotBlank;
import jakarta.validation.constraints.Pattern;

/**
 * 신고 요청 (#1127) — 사유는 코드 넷 중 하나(허용 목록 밖은 400), 자세한 내용은 선택이며 200자(코드포인트)까지.
 * 화면의 글자 수 제한은 편의일 뿐이고 서버가 다시 본다 (SEC-001).
 */
public record ReportRequest(
        @NotBlank(message = "신고 사유를 고르세요")
        @Pattern(regexp = "AD|ABUSE|PRIVACY|ETC", message = "신고 사유를 고르세요") String reason,
        String detail) {

    public static final int MAX = 200;

    @AssertTrue(message = "자세한 내용은 " + MAX + "자 이하로 입력하세요")
    boolean isDetailWithinLimit() {
        if (detail == null) {
            return true;
        }
        String t = detail.strip();
        // DB 칸이 UTF-16 단위(400)라 length() 도 함께 본다
        return t.codePointCount(0, t.length()) <= MAX && t.length() <= MAX * 2;
    }

    /** NUL 이 든 내용은 DB 에 닿기 전에 막는다 (#1295). */
    @AssertTrue(message = TextRules.NUL_MESSAGE)
    boolean isDetailWithoutNul() {
        return !TextRules.hasNul(detail);
    }

    /** 저장할 자세한 내용 — 앞뒤 공백을 지우고, 비었으면 없는 것으로 둔다. */
    String cleanDetail() {
        if (detail == null || detail.isBlank()) {
            return null;
        }
        return detail.strip();
    }
}
