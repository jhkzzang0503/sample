package demo.board.member;

/** 닉네임 · 소개 규칙 — 가입(SignupRequest)과 내 정보 고치기(ProfileRequest)가 한 곳의 규칙을 같이 쓴다 (#1112). */
public final class ProfileRules {

    private ProfileRules() {
    }

    public static final String NICKNAME_REGEX = "^[가-힣A-Za-z0-9_]{2,12}$";
    public static final String NICKNAME_MESSAGE = "닉네임은 한글 · 영문 · 숫자 · _ 로 2~12자여야 합니다";

    /** 소개 한 줄의 최대 글자 수 — 코드포인트로 센다(서버 · 화면 같은 방법). */
    public static final int BIO_MAX = 60;
    public static final String BIO_LENGTH_MESSAGE = "소개는 60자 이하로 적어 주세요";
    /** 줄바꿈 · 탭 등 제어 문자(U+0000~001F · 007F~009F)와 줄 · 문단 구분(U+2028 · 2029)은 받지 않는다 (한 줄). */
    public static final String BIO_REGEX = "^[^\\p{Cc}\\p{Zl}\\p{Zp}]*$";
    public static final String BIO_CHAR_MESSAGE = "소개에는 줄바꿈이나 제어 문자를 쓸 수 없습니다";

    public static int length(String s) {
        return s.codePointCount(0, s.length());
    }
}
