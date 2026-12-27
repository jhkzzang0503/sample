package demo.board.member;

import java.io.Serializable;

/** 세션에 담기는 로그인 회원 정보. 비밀번호 · 해시는 담지 않는다. */
public record MemberPrincipal(Long id, String loginId, String nickname) implements Serializable {
}
