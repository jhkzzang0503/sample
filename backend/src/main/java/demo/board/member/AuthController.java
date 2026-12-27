package demo.board.member;

import demo.board.admin.AdminProperties;
import demo.board.image.Image;
import demo.board.image.ImageRepository;
import demo.board.image.ImageStorage;
import demo.board.image.PostImages;
import demo.board.post.PostController;
import jakarta.servlet.http.HttpServletRequest;
import jakarta.servlet.http.HttpServletResponse;
import jakarta.servlet.http.HttpSession;
import jakarta.validation.Valid;
import java.util.ArrayList;
import java.util.LinkedHashMap;
import java.util.List;
import java.util.Map;
import java.util.regex.Pattern;
import org.springframework.dao.DataIntegrityViolationException;
import org.springframework.http.HttpStatus;
import org.springframework.security.authentication.UsernamePasswordAuthenticationToken;
import org.springframework.security.core.annotation.AuthenticationPrincipal;
import org.springframework.security.core.Authentication;
import org.springframework.security.core.context.SecurityContext;
import org.springframework.security.core.context.SecurityContextHolder;
import org.springframework.security.crypto.password.PasswordEncoder;
import org.springframework.security.web.context.HttpSessionSecurityContextRepository;
import org.springframework.security.web.csrf.CsrfTokenRepository;
import org.springframework.transaction.annotation.Transactional;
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
    private final ImageRepository images;
    private final ImageStorage storage;
    private final AdminProperties admins;
    /** 없는 아이디도 같은 해시 비교를 하게 해 응답 시간 차이로 아이디를 알아내지 못하게 한다. */
    private final String dummyHash;

    public AuthController(MemberRepository members, PasswordEncoder encoder, LoginAttemptLimiter limiter,
                          CsrfTokenRepository csrfRepo, AdminProperties admins, ImageRepository images, ImageStorage storage) {
        this.images = images;
        this.storage = storage;
        this.members = members;
        this.encoder = encoder;
        this.limiter = limiter;
        this.csrfRepo = csrfRepo;
        this.admins = admins;
        this.dummyHash = encoder.encode("dummy-not-a-real-password-1");
    }

    @PostMapping("/signup")
    @ResponseStatus(HttpStatus.CREATED)
    public Map<String, Object> signup(@Valid @RequestBody SignupRequest req) {
        // 관리자 목록의 아이디는 가입으로 차지할 수 없다 — 쓰는 아이디와 같은 답이라 목록이 드러나지 않는다 (#1285).
        // 목록과는 가입이 저장하는 글자 그대로 견준다(로그인 때 역할을 주는 것과 같은 비교 · 아이디 형식 검증을 지난 값).
        if (admins.isAdmin(req.loginId()) || members.existsByLoginId(req.loginId())) {
            throw new ResponseStatusException(HttpStatus.CONFLICT, "이미 사용 중인 아이디입니다");
        }
        if (members.existsByNickname(req.nickname())) {
            throw new ResponseStatusException(HttpStatus.CONFLICT, "이미 사용 중인 닉네임입니다");
        }
        try {
            Member m = members.saveAndFlush(new Member(req.loginId(), req.nickname(), encoder.encode(req.password())));
            return profile(m, admins.isAdmin(m.getLoginId()));
        } catch (DataIntegrityViolationException e) {
            // 동시에 같은 아이디 · 닉네임이 들어와 UNIQUE 에 걸린 경우 — 500 이 아니라 409
            throw new ResponseStatusException(HttpStatus.CONFLICT, "이미 사용 중인 아이디 또는 닉네임입니다");
        }
    }

    @PostMapping("/login")
    public Map<String, Object> login(@Valid @RequestBody LoginRequest req, HttpServletRequest request,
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
        // 비밀번호가 맞은 뒤에만 정지를 알린다 — 틀린 비밀번호로는 정지된 계정인지 알 수 없다 (#1128)
        if (m.isSuspended()) {
            throw new ResponseStatusException(HttpStatus.FORBIDDEN, "이용이 정지된 계정입니다");
        }

        // 세션 고정 방어: 로그인 성공 때 세션 ID 를 바꾼다
        if (request.getSession(false) != null) {
            request.changeSessionId();
        } else {
            request.getSession(true);
        }
        MemberPrincipal principal = new MemberPrincipal(m.getId(), m.getLoginId(), m.getNickname());
        UsernamePasswordAuthenticationToken auth = UsernamePasswordAuthenticationToken.authenticated(
                principal, null, admins.authoritiesFor(m.getLoginId()));
        SecurityContext context = SecurityContextHolder.createEmptyContext();
        context.setAuthentication(auth);
        SecurityContextHolder.setContext(context);
        new HttpSessionSecurityContextRepository().saveContext(context, request, response);
        // 로그인 뒤 CSRF 토큰을 새로 발급한다 (쿠키가 바뀐다)
        csrfRepo.saveToken(csrfRepo.generateToken(request), request, response);
        return profile(m, admins.isAdmin(m.getLoginId()));
    }

    @PostMapping("/logout")
    @ResponseStatus(HttpStatus.NO_CONTENT)
    public void logout(HttpServletRequest request, HttpServletResponse response) {
        HttpSession session = request.getSession(false);
        if (session != null) {
            try {
                session.invalidate();
            } catch (IllegalStateException e) {
                // 겹친 다른 로그아웃이 먼저 끝냈다 — 같은 결과 (#1285)
            }
        }
        SecurityContextHolder.clearContext();
        // CSRF 토큰은 지우지 않고 새로 발급한다 — 새로 고침 없이 바로 다시 로그인할 수 있게
        csrfRepo.saveToken(csrfRepo.generateToken(request), request, response);
    }

    /** 로그인한 회원의 지금 정보 — 세션에 담긴 옛 값이 아니라 DB 에서 읽는다(내 정보를 고친 뒤에도 맞게). */
    @GetMapping("/me")
    public Map<String, Object> me(@AuthenticationPrincipal MemberPrincipal me, Authentication auth) {
        return profile(members.findById(me.id())
                .orElseThrow(() -> new ResponseStatusException(HttpStatus.UNAUTHORIZED, "로그인이 필요합니다")),
                PostController.isAdmin(auth));
    }

    /**
     * 내 정보 고치기 (#1112) — 로그인한 본인 것만. 요청에 회원 번호 · 아이디를 받지 않는다.
     * 세션에는 아무것도 다시 담지 않는다 — 닉네임은 /me · 글 작성 때마다 DB 에서 읽으므로, 로그아웃과 겹쳐도 되살아나지 않는다.
     */
    @PutMapping("/me")
    @Transactional
    public Map<String, Object> updateMe(@Valid @RequestBody ProfileRequest req, @AuthenticationPrincipal MemberPrincipal me,
                                        Authentication auth) {
        // 같은 회원의 저장이 겹치면 줄을 세운다 — 옛 사진을 둘이 지우거나 새 사진이 어긋나지 않게 (#1118)
        Member m = members.findByIdForUpdate(me.id())
                .orElseThrow(() -> new ResponseStatusException(HttpStatus.UNAUTHORIZED, "로그인이 필요합니다"));
        if (members.existsByNicknameAndIdNot(req.nickname(), m.getId())) {
            throw new ResponseStatusException(HttpStatus.CONFLICT, "이미 사용 중인 닉네임입니다");
        }
        try {
            m.updateProfile(req.nickname(), req.bio().strip());
            List<String> gone = changePhoto(m, req);
            members.saveAndFlush(m);
            storage.deleteAfterCommit(gone); // 옛 사진 파일은 저장이 커밋된 뒤에만 지운다
        } catch (DataIntegrityViolationException e) {
            // 동시에 같은 닉네임을 잡아 UNIQUE 에 걸린 경우 — 500 이 아니라 409
            throw new ResponseStatusException(HttpStatus.CONFLICT, "이미 사용 중인 닉네임입니다");
        }
        return profile(m, PostController.isAdmin(auth));
    }

    /**
     * 프로필 사진을 바꾸거나 되돌린다 (#1118). 먼저 올려 둔 내 프로필 사진만 받는다(남의 것 · 글 사진 · 이미 쓰는 것은 거절).
     * 바뀐 뒤 쓰지 않게 된 옛 사진의 행은 지우고 파일 이름을 돌려준다(파일은 커밋 뒤에 지운다).
     */
    private List<String> changePhoto(Member m, ProfileRequest req) {
        String old = m.getPhotoName();
        String next = old;
        if (req.photoId() != null) {
            Image im = images.findById(req.photoId()).orElse(null);
            if (im == null || !Image.PROFILE.equals(im.getKind()) || !m.getId().equals(im.getOwnerId())) {
                throw new ResponseStatusException(HttpStatus.BAD_REQUEST, PostImages.BAD_IMAGES);
            }
            if (!im.getStoredName().equals(old)) {
                // 「내 프로필 사진이고 아직 안 쓰는 것만」 조건으로 쓰는 중으로 바꾼다 — 그 사이 버려지거나 정리됐으면 0 행
                if (images.claimForProfile(im.getId(), m.getId()) != 1) {
                    throw new ResponseStatusException(HttpStatus.BAD_REQUEST, PostImages.BAD_IMAGES);
                }
                next = im.getStoredName();
            }
        } else if (Boolean.TRUE.equals(req.removePhoto())) {
            next = null;
        }
        List<String> gone = new ArrayList<>();
        if (old != null && !old.equals(next)) {
            images.findByStoredName(old).ifPresent(i -> {
                images.delete(i);
                gone.add(i.getStoredName());
            });
        }
        m.setPhotoName(next);
        return gone;
    }

    /** admin — 관리자 화면 · 메뉴를 보일지(읽기용 표시). 막는 것은 서버다. */
    private static Map<String, Object> profile(Member m, boolean admin) {
        Map<String, Object> p = new LinkedHashMap<>();
        p.put("loginId", m.getLoginId());
        p.put("nickname", m.getNickname());
        p.put("bio", m.getBio());
        p.put("admin", admin);
        if (m.getPhotoName() != null) {
            p.put("photo", Image.urlOf(m.getPhotoName())); // 없으면 키가 없다 = 기본 아이콘
        }
        return p;
    }
}
