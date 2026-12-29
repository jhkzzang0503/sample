package demo.archfixture.util;

import org.springframework.web.bind.annotation.RestController;

/** ArchitectureTest 가 잡아야 하는 틀린 자리의 컨트롤러 — 앱의 스캔 범위(demo.board) 밖이라 등록되지 않는다. */
@RestController
public class StrayController {
}
