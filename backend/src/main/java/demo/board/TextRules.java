package demo.board;

/**
 * 글자 칸 공통 규칙 (#1295) — 입력 모양 클래스와 검색 주소가 한 곳의 규칙을 같이 쓴다.
 * 저장하는 글은 한 글자도 바꾸거나 빼지 않는다 — 받을지 말지만 정한다.
 */
public final class TextRules {

    private TextRules() {
    }

    /** NUL(U+0000)이 든 입력에 주는 문구. */
    public static final String NUL_MESSAGE = "쓸 수 없는 글자가 들어 있습니다";

    /** NUL(U+0000)이 들어 있는가 — DB 가 글자 칸에 받지 못하는 글자라 질의 전에 400 으로 막는다. null 은 거짓. */
    public static boolean hasNul(String s) {
        return s != null && s.indexOf('\u0000') >= 0;
    }

    /**
     * 눈에 보이는 글자가 하나도 없는가 — 빈 글, 또는 **모든** 코드포인트가 보이지 않는 글자인 글.
     * 보이지 않는 글자가 「들어 있는」 글이 아니라 「그것뿐인」 글만 참이다 — 이모지(👨‍👩‍👧 의 U+200D · ❤️ 의 U+FE0F)나
     * 낱말 안에 폭 없는 글자를 쓰는 언어의 글은 보이는 글자가 있어 거짓이다. null 은 거짓(빈 값은 @NotBlank 가 막는다).
     */
    public static boolean looksEmpty(String s) {
        if (s == null) {
            return false;
        }
        return s.codePoints().allMatch(TextRules::invisible);
    }

    /** 혼자서는 화면에 아무것도 그리지 않는 글자. */
    private static boolean invisible(int cp) {
        if (Character.isWhitespace(cp) || Character.isSpaceChar(cp)) {
            return true; // 공백류 — 줄바꿈 없는 공백(U+00A0) · 전각 공백(U+3000) 포함
        }
        int type = Character.getType(cp);
        if (type == Character.CONTROL || type == Character.FORMAT) {
            return true; // 제어 · 서식 — 폭 없는 공백(U+200B) · 폭 없는 이음(U+200D) · U+FEFF 등
        }
        if ((cp >= 0xFE00 && cp <= 0xFE0F) || (cp >= 0xE0100 && cp <= 0xE01EF)) {
            return true; // 변형 선택자 — 앞 글자의 모양만 고른다
        }
        // 분류는 글자 · 기호지만 빈칸으로 보이는 것: 한글 채움 문자 넷 · 빈 점자
        return cp == 0x3164 || cp == 0x115F || cp == 0x1160 || cp == 0xFFA0 || cp == 0x2800;
    }
}
