package demo.board.member;

import jakarta.validation.constraints.AssertTrue;
import jakarta.validation.constraints.NotBlank;
import jakarta.validation.constraints.NotNull;
import jakarta.validation.constraints.Pattern;

/**
 * 내 정보 고치기 요청 (#1112). 회원 번호 · 아이디는 받지 않는다 — 고칠 대상은 로그인한 본인이다.
 * 형식 · 길이는 서버에서 다시 검증한다 (SEC-001). 소개는 일반 텍스트이며 앞뒤 공백을 뗀 글자 수(코드포인트)가 60 이하여야 한다.
 */
public record ProfileRequest(
        @NotBlank(message = "닉네임을 입력하세요") @Pattern(regexp = ProfileRules.NICKNAME_REGEX, message = ProfileRules.NICKNAME_MESSAGE) String nickname,
        @NotNull(message = "소개를 보내 주세요(없으면 빈 글)") @Pattern(regexp = ProfileRules.BIO_REGEX, message = ProfileRules.BIO_CHAR_MESSAGE) String bio,
        Long photoId, Boolean removePhoto) {

    /** 프로필 사진 (#1118) — photoId: 먼저 올려 둔 프로필 사진으로 바꿈 · removePhoto: 기본 아이콘으로 되돌림 · 둘 다 없으면 그대로. */
    @AssertTrue(message = "사진을 바꾸면서 지울 수는 없어요")
    boolean isPhotoChoiceClear() {
        return photoId == null || !Boolean.TRUE.equals(removePhoto);
    }

    @AssertTrue(message = ProfileRules.BIO_LENGTH_MESSAGE)
    boolean isBioWithinLength() {
        return bio == null || ProfileRules.length(bio.strip()) <= ProfileRules.BIO_MAX;
    }
}
