package demo.boomtest;

import org.springframework.security.access.AccessDeniedException;
import org.springframework.web.bind.annotation.GetMapping;
import org.springframework.web.bind.annotation.RequestMapping;
import org.springframework.web.bind.annotation.RestController;

/**
 * 일부러 예상 밖 오류를 내는 시험용 주소 (#1071). 앱의 스캔 범위(demo.board) 밖에 두고
 * 이 시험이 @Import 할 때만 등록한다 — 다른 시험 · 운영 코드에는 들어가지 않는다.
 */
@RestController
@RequestMapping("/api/boom")
public class BoomController {

    @GetMapping
    public String boom() {
        throw new IllegalStateException("SECRET-INTERNAL-DETAIL jdbc:h2:file:/srv/data");
    }

    /** 권한 거부를 컨트롤러 안에서 던지는 경우 — 500 이 되면 안 된다. */
    @GetMapping("/denied")
    public String denied() {
        throw new AccessDeniedException("SECRET-DENIED-DETAIL");
    }
}
