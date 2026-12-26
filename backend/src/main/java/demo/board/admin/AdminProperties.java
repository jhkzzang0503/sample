package demo.board.admin;

import java.util.Arrays;
import java.util.List;
import java.util.Set;
import java.util.stream.Collectors;
import org.springframework.beans.factory.annotation.Value;
import org.springframework.security.core.GrantedAuthority;
import org.springframework.security.core.authority.SimpleGrantedAuthority;
import org.springframework.stereotype.Component;

/**
 * 관리자 아이디 목록 (#1114). 설정 키 board.admin-login-ids(환경변수 BOARD_ADMIN_LOGIN_IDS) — 쉼표로 가른다.
 * 기본값은 빈 값이고, 비면 관리자가 없을 뿐 오류가 아니다 (SEC-010).
 * 관리자 여부는 DB 에 저장하지 않는다 — 로그인할 때 이 목록과 맞춰 역할(ROLE_ADMIN)을 준다. 모든 로그인이 {@link #authoritiesFor} 한 곳을 지난다.
 * 앞뒤 공백 · 빈 칸은 무시하고, 아이디는 가입 때와 같이 그대로(대소문자 구분) 맞춘다 — 비슷한 다른 아이디는 관리자가 되지 않는다.
 */
@Component
public class AdminProperties {

    private final Set<String> loginIds;

    public AdminProperties(@Value("${board.admin-login-ids:}") String raw) {
        this.loginIds = Arrays.stream(raw.split(",")).map(String::strip).filter(s -> !s.isEmpty())
                .collect(Collectors.toUnmodifiableSet());
    }

    public boolean isAdmin(String loginId) {
        return loginId != null && loginIds.contains(loginId);
    }

    /** 이 회원이 로그인 때 받는 역할 — 모두 ROLE_USER, 목록에 있으면 ROLE_ADMIN 도. */
    public List<GrantedAuthority> authoritiesFor(String loginId) {
        return isAdmin(loginId)
                ? List.of(new SimpleGrantedAuthority("ROLE_USER"), new SimpleGrantedAuthority("ROLE_ADMIN"))
                : List.of(new SimpleGrantedAuthority("ROLE_USER"));
    }
}
