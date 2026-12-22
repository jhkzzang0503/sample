package demo.board;

import jakarta.validation.Valid;
import org.springframework.data.domain.PageRequest;
import org.springframework.http.HttpStatus;
import org.springframework.security.core.annotation.AuthenticationPrincipal;
import org.springframework.web.bind.annotation.DeleteMapping;
import org.springframework.web.bind.annotation.GetMapping;
import org.springframework.web.bind.annotation.PathVariable;
import org.springframework.web.bind.annotation.PostMapping;
import org.springframework.web.bind.annotation.RequestBody;
import org.springframework.web.bind.annotation.RequestMapping;
import org.springframework.web.bind.annotation.RequestParam;
import org.springframework.web.bind.annotation.ResponseStatus;
import org.springframework.web.bind.annotation.RestController;
import org.springframework.web.server.ResponseStatusException;

@RestController
@RequestMapping("/api/posts")
public class PostController {

    private final PostRepository posts;
    private final MemberRepository members;

    public PostController(PostRepository posts, MemberRepository members) {
        this.posts = posts;
        this.members = members;
    }

    static final int MAX_SIZE = 50;

    /**
     * 목록 한 페이지 (#134). 최신 글부터, page 는 0부터, size 는 1~50.
     * page · size 없이 부르면 첫 10개. 마지막 페이지를 넘는 page 는 빈 목록.
     */
    @GetMapping
    public PostPage list(@RequestParam(defaultValue = "0") int page,
                         @RequestParam(defaultValue = "10") int size) {
        if (page < 0) {
            throw new ResponseStatusException(HttpStatus.BAD_REQUEST, "page 는 0 이상이어야 합니다");
        }
        if (size < 1 || size > MAX_SIZE) {
            throw new ResponseStatusException(HttpStatus.BAD_REQUEST, "size 는 1~" + MAX_SIZE + " 이어야 합니다");
        }
        return PostPage.of(posts.findAllByOrderByIdDesc(PageRequest.of(page, size)));
    }

    @GetMapping("/{id}")
    public Post get(@PathVariable Long id) {
        return posts.findById(id).orElseThrow(() -> new ResponseStatusException(HttpStatus.NOT_FOUND, "글이 없습니다"));
    }

    @PostMapping
    @ResponseStatus(HttpStatus.CREATED)
    public Post create(@Valid @RequestBody PostRequest req, @AuthenticationPrincipal MemberPrincipal me) {
        // 제목 앞뒤 공백은 지운다 (#45). 제목이 공백뿐이면 @NotBlank 가 400 으로 막는다
        // 작성자는 입력받지 않고 로그인 회원으로 저장한다 (#1071)
        Member member = members.findById(me.id())
                .orElseThrow(() -> new ResponseStatusException(HttpStatus.UNAUTHORIZED, "로그인이 필요합니다"));
        return posts.save(new Post(req.title().strip(), req.content(), member));
    }

    @DeleteMapping("/{id}")
    @ResponseStatus(HttpStatus.NO_CONTENT)
    public void delete(@PathVariable Long id) {
        if (!posts.existsById(id)) {
            throw new ResponseStatusException(HttpStatus.NOT_FOUND, "글이 없습니다");
        }
        posts.deleteById(id);
    }
}
