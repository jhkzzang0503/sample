package demo.boomtest;

import org.springframework.web.bind.annotation.GetMapping;
import org.springframework.web.bind.annotation.RestController;

/**
 * 메서드 확인이 빠진 관리자 주소 (#1128) — 공통 설정이 막는지 보려고 시험에서만 둔다. 앱의 스캔 범위(demo.board) 밖이라
 * 관리자 시험(AdminAppTest)이 @Import 할 때만 등록된다.
 */
@RestController
public class AdminProbeController {

    @GetMapping("/api/admin/probe")
    public String open() {
        return "열림";
    }
}
