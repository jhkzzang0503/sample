package demo.board.member;

import jakarta.validation.constraints.NotBlank;
import jakarta.validation.constraints.Size;

/** 로그인 요청 (#1071). 길이만 막고 형식 안내는 하지 않는다(어떤 아이디가 맞는지 드러내지 않음). */
public record LoginRequest(
        @NotBlank(message = "아이디를 입력하세요") @Size(max = 20, message = "아이디 또는 비밀번호가 올바르지 않습니다") String loginId,
        @NotBlank(message = "비밀번호를 입력하세요") @Size(max = 200, message = "아이디 또는 비밀번호가 올바르지 않습니다") String password) {

    @Override
    public String toString() {
        return "LoginRequest[loginId=" + loginId + ", password=***]";
    }
}
