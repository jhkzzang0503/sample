package demo.board.post;

import static org.assertj.core.api.Assertions.assertThat;

import demo.board.member.Member;
import demo.board.member.MemberRepository;
import org.junit.jupiter.api.BeforeEach;
import org.junit.jupiter.api.Test;
import org.springframework.beans.factory.annotation.Autowired;
import org.springframework.boot.test.context.SpringBootTest;

/** 반응 서비스 (#1121) — 새로 넣음 · 바꿈 · 그대로 · 지움을 구분해 돌려준다(#1120 알림이 쓴다). 바꿀 때 행은 그대로 두고 종류만 고친다. */
@SpringBootTest
class PostLikeServiceTest {

    @Autowired PostRepository posts;
    @Autowired MemberRepository members;
    @Autowired BoardRepository boards;
    @Autowired PostLikeRepository likes;
    @Autowired PostLikeService service;

    Post 글;
    Member 회원;

    @BeforeEach
    void 준비() {
        posts.deleteAll();
        members.deleteAll();
        Board 자유 = boards.findAll().stream().filter(b -> b.getName().equals("자유")).findFirst().orElseThrow();
        회원 = members.save(new Member("svc01", "서비스", "해시"));
        글 = posts.save(new Post(자유, "서비스 글", "내용", 회원));
    }

    @Test
    void 새로_넣음_바꿈_그대로_지움을_구분한다() {
        ReactionChange 넣음 = service.set(글.getId(), 회원.getId(), ReactionKind.LIKE);
        assertThat(넣음.added()).isTrue();
        assertThat(넣음.unchanged()).isFalse();

        ReactionChange 그대로 = service.set(글.getId(), 회원.getId(), ReactionKind.LIKE);
        assertThat(그대로.unchanged()).isTrue();
        assertThat(그대로.added()).isFalse();

        ReactionChange 바꿈 = service.set(글.getId(), 회원.getId(), ReactionKind.HELPFUL);
        assertThat(바꿈.switched()).isTrue();
        assertThat(바꿈.before()).isEqualTo(ReactionKind.LIKE);
        assertThat(바꿈.after()).isEqualTo(ReactionKind.HELPFUL);
        assertThat(바꿈.added()).isFalse(); // 바꾼 것은 「새로 생긴」 반응이 아니다
        assertThat(likes.count()).isEqualTo(1);

        ReactionChange 지움 = service.clear(글.getId(), 회원.getId());
        assertThat(지움.removed()).isTrue();
        assertThat(지움.before()).isEqualTo(ReactionKind.HELPFUL);
        assertThat(likes.count()).isZero();

        ReactionChange 없는데_지움 = service.clear(글.getId(), 회원.getId());
        assertThat(없는데_지움.unchanged()).isTrue();
        assertThat(없는데_지움.removed()).isFalse();
    }
}
