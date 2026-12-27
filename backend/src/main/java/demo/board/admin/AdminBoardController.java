package demo.board.admin;

import demo.board.member.MemberPrincipal;
import demo.board.post.Board;
import demo.board.post.BoardRepository;
import demo.board.post.PostController;
import demo.board.post.PostRepository;
import jakarta.validation.Valid;
import jakarta.validation.constraints.NotBlank;
import jakarta.validation.constraints.NotNull;
import jakarta.validation.constraints.Pattern;
import jakarta.validation.constraints.Size;
import java.util.HashMap;
import java.util.List;
import java.util.Map;
import org.springframework.dao.DataIntegrityViolationException;
import org.springframework.dao.PessimisticLockingFailureException;
import org.springframework.http.HttpStatus;
import org.springframework.http.ResponseEntity;
import org.springframework.security.core.Authentication;
import org.springframework.security.core.annotation.AuthenticationPrincipal;
import org.springframework.transaction.annotation.Transactional;
import org.springframework.web.bind.annotation.ExceptionHandler;
import org.springframework.web.bind.annotation.GetMapping;
import org.springframework.web.bind.annotation.PathVariable;
import org.springframework.web.bind.annotation.PostMapping;
import org.springframework.web.bind.annotation.PutMapping;
import org.springframework.web.bind.annotation.RequestBody;
import org.springframework.web.bind.annotation.RequestMapping;
import org.springframework.web.bind.annotation.ResponseStatus;
import org.springframework.web.bind.annotation.RestController;
import org.springframework.web.server.ResponseStatusException;

/**
 * 관리자 게시판 관리 (#1114) — 추가 · 숨김 · 되살림. 관리자(ROLE_ADMIN)만 쓸 수 있고, 판단은 이 서버가 한다 (SEC-007 · 008).
 * 숨겨도 글은 지우지 않는다(board.hidden 만 바꾼다) — 되살리면 그대로 다시 보인다.
 */
@RestController
@RequestMapping("/api/admin/boards")
public class AdminBoardController {

    /** 글 수는 숨긴 게시판도 센다. */
    public record AdminBoardView(Long id, String name, long postCount, boolean hidden, boolean adminOnly) {
    }

    public record NewBoard(
            @NotBlank(message = "이름을 적어 주세요")
            @Size(max = 50, message = "게시판 이름은 50자 이하로 적어 주세요")
            @Pattern(regexp = "^[^\\p{Cntrl}]*$", message = "게시판 이름에 쓸 수 없는 글자가 있어요") String name) {
    }

    /** 숨김 여부를 켜고 끄는 것이 아니라 정해서 보낸다 — 빠르게 두 번 눌러도 같은 결과다. */
    public record HiddenRequest(@NotNull(message = "숨김 여부를 정해 주세요") Boolean hidden) {
    }

    public static final String ADMIN_ONLY = "관리자만 쓸 수 있습니다";

    private final BoardRepository boards;
    private final PostRepository posts;
    private final AdminActions log;

    public AdminBoardController(BoardRepository boards, PostRepository posts, AdminActions log) {
        this.boards = boards;
        this.posts = posts;
        this.log = log;
    }

    private static void requireAdmin(Authentication auth) {
        if (!PostController.isAdmin(auth)) {
            throw new ResponseStatusException(HttpStatus.FORBIDDEN, ADMIN_ONLY);
        }
    }

    @GetMapping
    public List<AdminBoardView> list(Authentication auth) {
        requireAdmin(auth);
        Map<Long, Long> counts = new HashMap<>();
        for (Object[] row : posts.countByBoard()) {
            counts.put((Long) row[0], (Long) row[1]);
        }
        return boards.findAll().stream().sorted((a, b) -> a.getId().compareTo(b.getId()))
                .map(b -> view(b, counts.getOrDefault(b.getId(), 0L))).toList();
    }

    @PostMapping
    @ResponseStatus(HttpStatus.CREATED)
    @Transactional // 게시판을 만드는 것과 처리 기록이 한 번에 (#1128)
    public AdminBoardView add(@Valid @RequestBody NewBoard req, @AuthenticationPrincipal MemberPrincipal me, Authentication auth) {
        requireAdmin(auth);
        String name = req.name().strip();
        if (name.isEmpty()) {
            throw new ResponseStatusException(HttpStatus.BAD_REQUEST, "이름을 적어 주세요");
        }
        if (boards.existsByName(name)) {
            throw new ResponseStatusException(HttpStatus.CONFLICT, "이미 있는 게시판이에요");
        }
        try {
            Board saved = boards.saveAndFlush(new Board(name, false, false));
            log.record(me.id(), "ADD_BOARD", "BOARD", saved.getId(), saved.getName() + " 게시판", null, "새로 만듦");
            return view(saved, 0);
        } catch (DataIntegrityViolationException e) {
            // 동시에 같은 이름이 들어와 UNIQUE 에 걸린 경우 — 500 이 아니라 409
            throw new ResponseStatusException(HttpStatus.CONFLICT, "이미 있는 게시판이에요");
        }
    }

    @PutMapping("/{id}/hidden")
    @Transactional
    public AdminBoardView setHidden(@PathVariable Long id, @Valid @RequestBody HiddenRequest req,
                                    @AuthenticationPrincipal MemberPrincipal me, Authentication auth) {
        requireAdmin(auth);
        long postCount = posts.countByBoard_Id(id); // 잠그기 전에 센다 — 잠금은 바꾸고 기록하는 동안만 쥔다
        // 행을 잠그고 읽는다 — 겹친 다른 관리자의 변경이 끝난 뒤의 값을 보고 정하므로 응답과 실제가 같고 기록이 겹치지 않는다 (#1285)
        Board b = boards.lockById(id)
                .orElseThrow(() -> new ResponseStatusException(HttpStatus.NOT_FOUND, PostController.NO_BOARD));
        boolean was = b.isHidden();
        b.setHidden(req.hidden());
        if (was != req.hidden()) { // 같은 상태를 다시 보내면 기록이 겹쳐 남지 않는다
            log.record(me.id(), req.hidden() ? "HIDE_BOARD" : "SHOW_BOARD", "BOARD", id, b.getName() + " 게시판",
                    was ? "숨김" : "보임", req.hidden() ? "숨김" : "보임");
        }
        return view(boards.save(b), postCount);
    }

    /** 잠금을 못 얻거나 교착으로 밀린 처리 — 서버 오류가 아니라 「다시 해 보세요」다(신고 처리와 같은 답). */
    @ExceptionHandler(PessimisticLockingFailureException.class)
    public ResponseEntity<Map<String, String>> collided() {
        return ResponseEntity.status(HttpStatus.CONFLICT).body(Map.of("message", AdminModerationController.COLLIDED));
    }

    private static AdminBoardView view(Board b, long postCount) {
        return new AdminBoardView(b.getId(), b.getName(), postCount, b.isHidden(), b.isAdminOnly());
    }
}
