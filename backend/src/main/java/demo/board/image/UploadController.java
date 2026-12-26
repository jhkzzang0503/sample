package demo.board.image;

import demo.board.member.MemberPrincipal;
import demo.board.post.PostRepository;
import java.io.IOException;
import java.util.Map;
import java.util.concurrent.ConcurrentHashMap;
import org.springframework.http.CacheControl;
import org.springframework.http.HttpHeaders;
import org.springframework.http.HttpStatus;
import org.springframework.http.MediaType;
import org.springframework.http.ResponseEntity;
import org.springframework.security.core.annotation.AuthenticationPrincipal;
import org.springframework.web.bind.annotation.DeleteMapping;
import org.springframework.web.bind.annotation.GetMapping;
import org.springframework.web.bind.annotation.PathVariable;
import org.springframework.web.bind.annotation.PostMapping;
import org.springframework.web.bind.annotation.RequestMapping;
import org.springframework.web.bind.annotation.RequestParam;
import org.springframework.web.bind.annotation.ResponseStatus;
import org.springframework.web.bind.annotation.RestController;
import org.springframework.web.multipart.MultipartFile;
import org.springframework.web.server.ResponseStatusException;

/**
 * 사진 올리기 · 보기 (#1118). 모두 로그인이 필요하다(공통 필터) — 새로 연 무인증 경로는 없다.
 * 올린 사진은 먼저 임시로 두고(글에 붙지 않은 상태), 글을 저장할 때 · 내 정보를 저장할 때 연결한다.
 */
@RestController
@RequestMapping("/api")
public class UploadController {

    /** 안 쓰는 임시 사진을 쌓아 둘 수 있는 수(한 사람). 남용 막이 — 닿으면 거부하지 않고 가장 오래된 것부터 비운다. */
    static final int MAX_TEMP = 10;

    private final ImageRepository images;
    private final PostRepository posts;
    private final ImageStorage storage;
    /** 같은 사람이 동시에 올려도 한도를 넘지 않게 사람마다 한 줄로 세운다. */
    private final Map<Long, Object> locks = new ConcurrentHashMap<>();

    UploadController(ImageRepository images, PostRepository posts, ImageStorage storage) {
        this.images = images;
        this.posts = posts;
        this.storage = storage;
    }

    /** kind — post(글에 붙일 사진 · 기본) 또는 profile(프로필 사진). 올린 것은 임시이며 저장할 때 연결된다. */
    @PostMapping("/uploads")
    @ResponseStatus(HttpStatus.CREATED)
    public Map<String, Object> upload(@RequestParam(value = "file", required = false) MultipartFile file,
                                      @RequestParam(value = "kind", defaultValue = "post") String kind,
                                      @AuthenticationPrincipal MemberPrincipal me) throws IOException {
        if (file == null || file.isEmpty()) {
            throw new ResponseStatusException(HttpStatus.BAD_REQUEST, "사진 파일을 골라 주세요");
        }
        String imageKind = switch (kind) {
            case "post" -> Image.POST;
            case "profile" -> Image.PROFILE;
            default -> throw new ResponseStatusException(HttpStatus.BAD_REQUEST, "요청 값이 올바르지 않습니다");
        };
        if (file.getSize() > ImageRules.MAX_BYTES) {
            throw new ResponseStatusException(HttpStatus.PAYLOAD_TOO_LARGE, ImageRules.TOO_BIG);
        }
        byte[] bytes = file.getBytes();
        ImageRules.Type type = ImageRules.check(file.getOriginalFilename(), file.getContentType(), bytes);
        // 촬영 위치 등 숨은 정보를 지우고 저장한다(#1220) — 읽을 수 없는 사진은 저장하지 않고 400
        try {
            bytes = ImageScrubber.scrub(type, bytes);
        } catch (IllegalArgumentException e) {
            throw new ResponseStatusException(HttpStatus.BAD_REQUEST, ImageScrubber.UNREADABLE);
        }
        synchronized (locks.computeIfAbsent(me.id(), k -> new Object())) {
            makeRoom(me.id());
            String name = ImageStorage.newName(type);
            storage.write(name, bytes);
            try {
                Image saved = images.saveAndFlush(new Image(me.id(), name, type.mime, bytes.length, imageKind));
                return Map.of("id", saved.getId(), "url", Image.urlOf(name));
            } catch (RuntimeException e) {
                storage.deleteNow(name); // 행이 없는데 파일만 남지 않게
                throw e;
            }
        }
    }

    /**
     * 임시 사진이 한도(MAX_TEMP)에 닿았으면 가장 오래된 것부터 비워 한 장 들어갈 자리를 만든다.
     * 밀려난 사진을 글에 붙이려 하면 「다시 올려 주세요」(400)로 답한다. 비우는 것도 「안 쓰는 것만」 조건이라 그 사이 글에 붙은 사진은 건드리지 않는다.
     */
    private void makeRoom(Long ownerId) {
        for (int guard = 0; guard < MAX_TEMP && images.countByOwnerIdAndUsedFalse(ownerId) >= MAX_TEMP; guard++) {
            Image oldest = images.findFirstByOwnerIdAndUsedFalseOrderByIdAsc(ownerId).orElse(null);
            if (oldest == null) {
                return;
            }
            if (images.deleteIfTemp(oldest.getId()) == 1) {
                storage.deleteNow(oldest.getStoredName());
            }
        }
    }

    /** 내 임시 사진을 버린다(화면에서 빼거나 다른 사진으로 바꿀 때). 이미 쓰는 사진은 지우지 않고 409. */
    @DeleteMapping("/uploads/{id}")
    @ResponseStatus(HttpStatus.NO_CONTENT)
    public void discard(@PathVariable Long id, @AuthenticationPrincipal MemberPrincipal me) {
        // 읽고 나서 지우지 않고 「내 것 · 안 쓰는 것」 조건으로 한 번에 지운다 — 그 사이 글에 붙거나 프로필로 저장됐으면 0 행
        Image im = images.findById(id).filter(i -> me.id().equals(i.getOwnerId())).orElse(null);
        if (im == null) {
            return; // 없거나 남의 것 — 없는 것과 같게 답한다
        }
        if (images.discardTemp(id, me.id()) == 1) {
            storage.deleteNow(im.getStoredName());
        } else if (images.findById(id).isPresent()) {
            throw new ResponseStatusException(HttpStatus.CONFLICT, "이미 쓰고 있는 사진이에요");
        }
    }

    /** 사진 보기 — 글에 붙은 사진은 보이는 글일 때만, 쓰는 중인 임시 사진은 올린 사람만, 프로필 사진은 로그인한 누구나. */
    @GetMapping("/images/{name:" + ImageStorage.NAME_REGEX + "}")
    public ResponseEntity<byte[]> view(@PathVariable String name, @AuthenticationPrincipal MemberPrincipal me) {
        Image im = images.findByStoredName(name).orElseThrow(() -> notFound());
        boolean visible;
        if (im.getPostId() != null) {
            visible = posts.findById(im.getPostId()).filter(p -> !p.inHiddenBoard()).isPresent();
        } else {
            visible = me.id().equals(im.getOwnerId()) || im.isUsed(); // 쓰는 중인 글 없는 사진 = 프로필 사진
        }
        byte[] bytes = visible ? storage.read(name) : null;
        if (bytes == null) {
            throw notFound();
        }
        return ResponseEntity.ok()
                .contentType(MediaType.parseMediaType(im.getContentType()))
                .cacheControl(CacheControl.maxAge(java.time.Duration.ofDays(1)).cachePrivate())
                .header(HttpHeaders.CONTENT_DISPOSITION, "inline")
                .header("Content-Security-Policy", "default-src 'none'; sandbox")
                .body(bytes);
    }

    private static ResponseStatusException notFound() {
        return new ResponseStatusException(HttpStatus.NOT_FOUND, "사진이 없습니다");
    }
}
