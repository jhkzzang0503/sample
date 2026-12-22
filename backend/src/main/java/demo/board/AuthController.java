package demo.board;

import jakarta.servlet.http.HttpServletRequest;
import jakarta.servlet.http.HttpServletResponse;
import jakarta.servlet.http.HttpSession;
import jakarta.validation.Valid;
import java.util.List;
import java.util.Map;
import org.springframework.dao.DataIntegrityViolationException;
import org.springframework.http.HttpStatus;
import org.springframework.security.authentication.UsernamePasswordAuthenticationToken;
import org.springframework.security.core.annotation.AuthenticationPrincipal;
import org.springframework.security.core.authority.SimpleGrantedAuthority;
import org.springframework.security.core.context.SecurityContext;
import org.springframework.security.core.context.SecurityContextHolder;
import org.springframework.security.crypto.password.PasswordEncoder;
import org.springframework.security.web.context.HttpSessionSecurityContextRepository;
import org.springframework.security.web.csrf.CsrfTokenRepository;
import org.springframework.web.bind.annotation.GetMapping;
import org.springframework.web.bind.annotation.PostMapping;
import org.springframework.web.bind.annotation.RequestBody;
import org.springframework.web.bind.annotation.RequestMapping;
import org.springframework.web.bind.annotation.ResponseStatus;
import org.springframework.web.bind.annotation.RestController;
import org.springframework.web.server.ResponseStatusException;

/** 가입 · 로그인 · 로그아웃 · 내 정보 (#1071). 비밀번호는 로그에 남기지 않는다. */
@RestController
@RequestMapping("/api/auth")
public class AuthController {

    static final String BAD_LOGIN = "아이디 또는 비밀번호가 올바르지 않습니다";

    private final MemberRepository members;
    private final PasswordEncoder encoder;
    private final LoginAttemptLimiter limiter;
    private final CsrfTokenRepository csrfRepo;
    /** 없는 아이디도 같은 해시 비교를 하게 해 응답 시간 차이로 아이디를 알아내지 못하게 한다. */
    private final String dummyHash;

    public AuthController(MemberRepository members, PasswordEncoder encoder, LoginAttemptLimiter limiter,
                          CsrfTokenRepository csrfRepo) {
        this.members = members;
        this.encoder = encoder;
        this.limiter = limiter;
        this.csrfRepo = csrfRepo;
        this.dummyHash = encoder.encode("dummy-not-a-real-password-1");
    }

    @PostMapping("/signup")
    @ResponseStatus(HttpStatus.CREATED)
    public Map<String, String> signup(@Valid @RequestBody SignupRequest req) {
        if (members.existsByLoginId(req.loginId())) {
            throw new ResponseStatusException(HttpStatus.CONFLICT, "이미 사용 중인 아이디입니다");
        }
        if (members.existsByNickname(req.nickname())) {
            throw new ResponseStatusException(HttpStatus.CONFLICT, "이미 사용 중인 닉네임입니다");
        }
        try {
            Member m = members.saveAndFlush(new Member(req.loginId(), req.nickname(), encoder.encode(req.password())));
            return Map.of("loginId", m.getLoginId(), "nickname", m.getNickname());
        } catch (DataIntegrityViolationException e) {
            // 동시에 같은 아이디 · 닉네임이 들어와 UNIQUE 에 걸린 경우 — 500 이 아니라 409
            throw new ResponseStatusException(HttpStatus.CONFLICT, "이미 사용 중인 아이디 또는 닉네임입니다");
        }
    }

    @PostMapping("/login")
    public Map<String, String> login(@Valid @RequestBody LoginRequest req, HttpServletRequest request,
                                     HttpServletResponse response) {
        String loginId = req.loginId();
        if (limiter.isLocked(loginId)) {
            throw new ResponseStatusException(HttpStatus.TOO_MANY_REQUESTS,
                    "로그인 시도가 너무 많습니다. 15분 뒤에 다시 시도하세요");
        }
        Member m = members.findByLoginId(loginId).orElse(null);
        boolean ok = encoder.matches(req.password(), m != null ? m.getPasswordHash() : dummyHash) && m != null;
        if (!ok) {
            limiter.recordFailure(loginId);
            throw new ResponseStatusException(HttpStatus.UNAUTHORIZED, BAD_LOGIN);
        }
        limiter.reset(loginId);

        // 세션 고정 방어: 로그인 성공 때 세션 ID 를 바꾼다
        if (request.getSession(false) != null) {
            request.changeSessionId();
        } else {
            request.getSession(true);
        }
        MemberPrincipal principal = new MemberPrincipal(m.getId(), m.getLoginId(), m.getNickname());
        UsernamePasswordAuthenticationToken auth = UsernamePasswordAuthenticationToken.authenticated(
                principal, null, List.of(new SimpleGrantedAuthority("ROLE_USER")));
        SecurityContext context = SecurityContextHolder.createEmptyContext();
        context.setAuthentication(auth);
        SecurityContextHolder.setContext(context);
        new HttpSessionSecurityContextRepository().saveContext(context, request, response);
        // 로그인 뒤 CSRF 토큰을 새로 발급한다 (쿠키가 바뀐다)
        csrfRepo.saveToken(csrfRepo.generateToken(request), request, response);
        return Map.of("loginId", m.getLoginId(), "nickname", m.getNickname());
    }

    @PostMapping("/logout")
    @ResponseStatus(HttpStatus.NO_CONTENT)
    public void logout(HttpServletRequest request, HttpServletResponse response) {
        HttpSession session = request.getSession(false);
        if (session != null) {
            session.invalidate();
        }
        SecurityContextHolder.clearContext();
        csrfRepo.saveToken(null, request, response); // CSRF 쿠키도 지운다
    }

    @GetMapping("/me")
    public Map<String, String> me(@AuthenticationPrincipal MemberPrincipal me) {
        return Map.of("loginId", me.loginId(), "nickname", me.nickname());
    }
}
