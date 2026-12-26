package demo.board.member;

import jakarta.validation.constraints.AssertTrue;
import jakarta.validation.constraints.NotBlank;
import jakarta.validation.constraints.Pattern;
import java.nio.charset.StandardCharsets;

/**
 * 가입 요청 (#1071). 형식 · 길이는 서버에서 다시 검증한다 (SEC-001).
 * 비밀번호는 8~64자 · 영문과 숫자를 모두 포함 · 제어 문자(NUL 등) 없음 · 아이디와 같지 않음 · UTF-8 72바이트 이하
 * (BCrypt 는 72바이트까지만 보므로 한글 64자처럼 넘는 값은 400 으로 막는다).
 */
public record SignupRequest(
        @NotBlank(message = "아이디를 입력하세요") @Pattern(regexp = "^[a-z0-9_]{4,20}$", message = "아이디는 영문 소문자 · 숫자 · _ 로 4~20자여야 합니다") String loginId,
        @NotBlank(message = "닉네임을 입력하세요") @Pattern(regexp = ProfileRules.NICKNAME_REGEX, message = ProfileRules.NICKNAME_MESSAGE) String nickname,
        @NotBlank(message = "비밀번호를 입력하세요") @Pattern(regexp = "^(?=.*[A-Za-z])(?=.*[0-9])(?!.*\\p{Cntrl}).{8,64}$", message = "비밀번호는 영문과 숫자를 모두 포함하고 제어 문자 없이 8~64자여야 합니다") String password) {

    public static final int PASSWORD_MAX_BYTES = 72;

    @AssertTrue(message = "비밀번호가 너무 깁니다 (한글은 한 글자가 3바이트 · 합계 72바이트 이하)")
    boolean isPasswordWithinBytes() {
        return password == null || password.getBytes(StandardCharsets.UTF_8).length <= PASSWORD_MAX_BYTES;
    }

    @AssertTrue(message = "비밀번호는 아이디와 달라야 합니다")
    boolean isPasswordDifferentFromLoginId() {
        return password == null || !password.equals(loginId);
    }

    /** 로그에 비밀번호 원문이 남지 않게 한다 (SEC-016). */
    @Override
    public String toString() {
        return "SignupRequest[loginId=" + loginId + ", nickname=" + nickname + ", password=***]";
    }
}
