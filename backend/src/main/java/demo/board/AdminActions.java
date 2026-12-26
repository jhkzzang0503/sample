package demo.board;

import java.util.List;
import org.springframework.stereotype.Component;
import org.springframework.transaction.annotation.Propagation;
import org.springframework.transaction.annotation.Transactional;

/**
 * 관리자 처리 기록을 남기고 읽는다 (#1128 · SEC-007 · 008). 기록은 처리와 같은 트랜잭션에서 남긴다 —
 * 부르는 쪽 트랜잭션이 없으면 거부한다(MANDATORY) — 처리만 되고 기록이 빠지는 일이 없게.
 */
@Component
public class AdminActions {

    static final int RECENT = 200;

    private final AdminActionRepository actions;
    private final MemberRepository members;

    public AdminActions(AdminActionRepository actions, MemberRepository members) {
        this.actions = actions;
        this.members = members;
    }

    /** 행위자 닉네임은 그때의 것을 적는다(이름을 바꿔도 기록은 그대로). */
    @Transactional(propagation = Propagation.MANDATORY)
    public void record(Long actorId, String action, String targetType, Long targetId, String targetLabel,
                       String before, String after) {
        String name = members.findById(actorId).map(Member::getNickname).orElse("(알 수 없음)");
        actions.save(new AdminAction(actorId, name, action, targetType, targetId, targetLabel, before, after));
    }

    @Transactional(readOnly = true)
    public List<AdminAction> recent() {
        return actions.recent(org.springframework.data.domain.PageRequest.of(0, RECENT));
    }
}
