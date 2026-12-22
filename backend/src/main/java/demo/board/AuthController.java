package demo.board;

import jakarta.servlet.http.HttpServletRequest;
import jakarta.servlet.http.HttpServletResponse;
import jakarta.servlet.http.HttpSession;
import jakarta.validation.Valid;
import java.util.List;
import java.util.Map;
import java.util.regex.Pattern;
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
import org.springframework.web.bind.annotation.PutMapping;
import org.springframework.web.bind.annotation.RequestBody;
import org.springframework.web.bind.annotation.RequestMapping;
import org.springframework.web.bind.annotation.ResponseStatus;
import org.springframework.web.bind.annotation.RestController;
import org.springframework.web.server.ResponseStatusException;

/** 가입 · 로그인 · 로그아웃 · 내 정보 (#1071). 비밀번호는 로그에 남기지 않는다. */
@RestController
@RequestMapping("/api/auth")
public class AuthController {

    private static final Pattern LOGIN_ID_FORMAT = Pattern.compile("^[a-z0-9_]{4,20}$");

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
            return profile(m);
        } catch (DataIntegrityViolationException e) {
            // 동시에 같은 아이디 · 닉네임이 들어와 UNIQUE 에 걸린 경우 — 500 이 아니라 409
            throw new ResponseStatusException(HttpStatus.CONFLICT, "이미 사용 중인 아이디 또는 닉네임입니다");
        }
    }

    @PostMapping("/login")
    public Map<String, String> login(@Valid @RequestBody LoginRequest req, HttpServletRequest request,
                                     HttpServletResponse response) {
        String loginId = req.loginId();
        Member m = members.findByLoginId(loginId).orElse(null);
        // 형식에 맞지 않는 아이디는 회원일 수 없으니 세지 않는다(문구 · 처리 시간은 같다)
        boolean tracked = LOGIN_ID_FORMAT.matcher(loginId).matches();
        // 비밀번호를 대조하기 전에 횟수를 한 동작으로 올린다 — 동시에 여러 번 보내도 대조는 5번을 넘지 않는다
        if (tracked && !limiter.begin(loginId, m != null)) {
            throw new ResponseStatusException(HttpStatus.TOO_MANY_REQUESTS,
                    "로그인 시도가 너무 많습니다. 15분 뒤에 다시 시도하세요");
        }
        boolean ok = encoder.matches(req.password(), m != null ? m.getPasswordHash() : dummyHash) && m != null;
        if (!ok) {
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
        return profile(m);
    }

    @PostMapping("/logout")
    @ResponseStatus(HttpStatus.NO_CONTENT)
    public void logout(HttpServletRequest request, HttpServletResponse response) {
        HttpSession session = request.getSession(false);
        if (session != null) {
            session.invalidate();
        }
        SecurityContextHolder.clearContext();
        // CSRF 토큰은 지우지 않고 새로 발급한다 — 새로 고침 없이 바로 다시 로그인할 수 있게
        csrfRepo.saveToken(csrfRepo.generateToken(request), request, response);
    }

    /** 로그인한 회원의 지금 정보 — 세션에 담긴 옛 값이 아니라 DB 에서 읽는다(내 정보를 고친 뒤에도 맞게). */
    @GetMapping("/me")
    public Map<String, String> me(@AuthenticationPrincipal MemberPrincipal me) {
        return profile(members.findById(me.id())
                .orElseThrow(() -> new ResponseStatusException(HttpStatus.UNAUTHORIZED, "로그인이 필요합니다")));
    }

    /** 내 정보 고치기 (#1112) — 로그인한 본인 것만. 요청에 회원 번호 · 아이디를 받지 않는다. */
    @PutMapping("/me")
    public Map<String, String> updateMe(@Valid @RequestBody ProfileRequest req, @AuthenticationPrincipal MemberPrincipal me,
                                        HttpServletRequest request, HttpServletResponse response) {
        Member m = members.findById(me.id())
                .orElseThrow(() -> new ResponseStatusException(HttpStatus.UNAUTHORIZED, "로그인이 필요합니다"));
        if (members.existsByNicknameAndIdNot(req.nickname(), m.getId())) {
            throw new ResponseStatusException(HttpStatus.CONFLICT, "이미 사용 중인 닉네임입니다");
        }
        try {
            m.updateProfile(req.nickname(), req.bio().strip());
            members.saveAndFlush(m);
        } catch (DataIntegrityViolationException e) {
            // 동시에 같은 닉네임을 잡아 UNIQUE 에 걸린 경우 — 500 이 아니라 409
            throw new ResponseStatusException(HttpStatus.CONFLICT, "이미 사용 중인 닉네임입니다");
        }
        // 세션에 담긴 닉네임도 새 값으로 — 같은 세션 · 같은 로그인 그대로(세션 번호는 바꾸지 않는다)
        MemberPrincipal principal = new MemberPrincipal(m.getId(), m.getLoginId(), m.getNickname());
        UsernamePasswordAuthenticationToken auth = UsernamePasswordAuthenticationToken.authenticated(
                principal, null, List.of(new SimpleGrantedAuthority("ROLE_USER")));
        SecurityContext context = SecurityContextHolder.createEmptyContext();
        context.setAuthentication(auth);
        SecurityContextHolder.setContext(context);
        new HttpSessionSecurityContextRepository().saveContext(context, request, response);
        return profile(m);
    }

    private static Map<String, String> profile(Member m) {
        return Map.of("loginId", m.getLoginId(), "nickname", m.getNickname(), "bio", m.getBio());
    }
}
