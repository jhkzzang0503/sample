package demo.board.post;

import static org.assertj.core.api.Assertions.assertThat;
import static org.springframework.security.test.web.servlet.request.SecurityMockMvcRequestPostProcessors.csrf;
import static org.springframework.security.test.web.servlet.setup.SecurityMockMvcConfigurers.springSecurity;
import static org.springframework.test.web.servlet.request.MockMvcRequestBuilders.delete;
import static org.springframework.test.web.servlet.request.MockMvcRequestBuilders.get;
import static org.springframework.test.web.servlet.request.MockMvcRequestBuilders.put;
import static org.springframework.test.web.servlet.result.MockMvcResultMatchers.jsonPath;
import static org.springframework.test.web.servlet.result.MockMvcResultMatchers.status;

import demo.board.TestAuth;
import demo.board.member.Member;
import demo.board.member.MemberPrincipal;
import demo.board.member.MemberRepository;
import java.util.ArrayList;
import java.util.List;
import java.util.concurrent.CountDownLatch;
import java.util.concurrent.ExecutorService;
import java.util.concurrent.Executors;
import java.util.concurrent.Future;
import org.junit.jupiter.api.AfterEach;
import org.junit.jupiter.api.BeforeEach;
import org.junit.jupiter.api.Test;
import org.springframework.beans.factory.annotation.Autowired;
import org.springframework.boot.test.context.SpringBootTest;
import org.springframework.test.web.servlet.MockMvc;
import org.springframework.test.web.servlet.setup.MockMvcBuilders;
import org.springframework.web.context.WebApplicationContext;

/** 글 저장 (#1126) — 저장 · 저장 취소 · 「저장한 글」 · 로그인 · 한 사람 한 글 한 건 · 지운 글 · 숨긴 게시판 · 남의 것 · 겹친 요청 · 질의 수. */
@SpringBootTest
class PostSaveControllerTest {

    @Autowired WebApplicationContext context;
    @Autowired PostRepository posts;
    @Autowired MemberRepository members;
    @Autowired BoardRepository boards;
    @Autowired PostSaveRepository saves;
    @Autowired jakarta.persistence.EntityManagerFactory emf;

    Member 나;
    Member 남;
    Board 자유;
    Board 숨김;
    MockMvc 내가;
    MockMvc 남이;
    /** 이 시험이 만든 게시판 — 끝나면(실패해도) 치운다. 숨김을 풀어 남기면 게시판 시험이 순서에 따라 깨진다. */
    final List<Board> 만든판 = new ArrayList<>();

    private static MockMvc as(WebApplicationContext c, Member m) {
        return TestAuth.loggedIn(c, new MemberPrincipal(m.getId(), m.getLoginId(), m.getNickname()));
    }

    @BeforeEach
    void 준비() {
        posts.deleteAll(); // 저장은 글과 함께 DB 가 지운다
        members.deleteAll();
        boards.findAll().stream().filter(Board::isHidden).forEach(b -> boards.delete(b));
        자유 = boards.findAll().stream().filter(b -> b.getName().equals("자유")).findFirst().orElseThrow();
        숨김 = 판("숨김판", true);
        나 = members.save(new Member("save0001", "나나", "해시"));
        남 = members.save(new Member("save0002", "남남", "해시"));
        내가 = as(context, 나);
        남이 = as(context, 남);
    }

    private Board 판(String name, boolean hidden) {
        Board b = boards.save(new Board(name, hidden, false));
        만든판.add(b);
        return b;
    }

    @AfterEach
    void 치움() {
        posts.deleteAll(); // 게시판을 지우려면 그 글이 먼저 없어야 한다
        만든판.forEach(b -> boards.deleteById(b.getId()));
        만든판.clear();
    }

    private Post 글(Board b, Member m, String title) {
        return posts.save(new Post(b, title, "내용", m));
    }

    private static String url(Post p) {
        return "/api/posts/" + p.getId() + "/save";
    }

    @Test
    void 저장하면_저장한_글에_보이고_취소하면_빠진다() throws Exception {
        Post 글 = 글(자유, 남, "저장할 글");
        내가.perform(get("/api/posts/" + 글.getId() + "?count=false")).andExpect(jsonPath("$.saved").value(false));
        내가.perform(put(url(글))).andExpect(status().isOk()).andExpect(jsonPath("$.saved").value(true));
        내가.perform(get("/api/posts/" + 글.getId() + "?count=false")).andExpect(jsonPath("$.saved").value(true));
        // 저장 상태는 사람마다 따로다
        남이.perform(get("/api/posts/" + 글.getId() + "?count=false")).andExpect(jsonPath("$.saved").value(false));
        내가.perform(get("/api/me/saves")).andExpect(status().isOk())
                .andExpect(jsonPath("$.totalElements").value(1))
                .andExpect(jsonPath("$.content[0].postId").value(글.getId()))
                .andExpect(jsonPath("$.content[0].title").value("저장할 글"))
                .andExpect(jsonPath("$.content[0].boardName").value("자유"))
                .andExpect(jsonPath("$.content[0].author").value("남남"))
                .andExpect(jsonPath("$.content[0].savedAt").exists());

        내가.perform(delete(url(글))).andExpect(status().isOk()).andExpect(jsonPath("$.saved").value(false));
        내가.perform(get("/api/posts/" + 글.getId() + "?count=false")).andExpect(jsonPath("$.saved").value(false));
        내가.perform(get("/api/me/saves")).andExpect(jsonPath("$.totalElements").value(0));
    }

    @Test
    void 로그인하지_않으면_저장_취소_목록_모두_거부한다() throws Exception {
        Post 글 = 글(자유, 남, "글");
        MockMvc 익명 = MockMvcBuilders.webAppContextSetup(context).apply(springSecurity()).build();
        익명.perform(put(url(글)).with(csrf())).andExpect(status().isUnauthorized());
        익명.perform(delete(url(글)).with(csrf())).andExpect(status().isUnauthorized());
        익명.perform(get("/api/me/saves")).andExpect(status().isUnauthorized());
        assertThat(saves.count()).isZero();
    }

    @Test
    void 한_사람_한_글은_한_건만_남고_처음_저장한_시각이_그대로다() throws Exception {
        Post 글 = 글(자유, 남, "글");
        내가.perform(put(url(글))).andExpect(status().isOk());
        var 처음 = saves.findById(new PostSave.Key(글.getId(), 나.getId())).orElseThrow().getCreatedAt();
        Thread.sleep(20);
        내가.perform(put(url(글))).andExpect(status().isOk()).andExpect(jsonPath("$.saved").value(true));
        내가.perform(put(url(글))).andExpect(status().isOk());
        assertThat(saves.count()).isEqualTo(1);
        assertThat(saves.findById(new PostSave.Key(글.getId(), 나.getId())).orElseThrow().getCreatedAt()).isEqualTo(처음);
        // 다른 사람은 따로 한 건
        남이.perform(put(url(글))).andExpect(status().isOk());
        assertThat(saves.count()).isEqualTo(2);
    }

    @Test
    void 저장하지_않은_글_취소는_오류가_아니다_없는_글_저장은_404() throws Exception {
        Post 글 = 글(자유, 남, "글");
        내가.perform(delete(url(글))).andExpect(status().isOk()).andExpect(jsonPath("$.saved").value(false));
        내가.perform(delete("/api/posts/999999/save")).andExpect(status().isOk());
        내가.perform(put("/api/posts/999999/save")).andExpect(status().isNotFound());
    }

    @Test
    void 지운_글은_목록에서_빠지고_저장도_함께_지워진다() throws Exception {
        Post 지울 = 글(자유, 남, "지울 글");
        Post 남길 = 글(자유, 남, "남길 글");
        내가.perform(put(url(지울))).andExpect(status().isOk());
        내가.perform(put(url(남길))).andExpect(status().isOk());
        남이.perform(delete("/api/posts/" + 지울.getId())).andExpect(status().isNoContent());
        내가.perform(get("/api/me/saves")).andExpect(jsonPath("$.totalElements").value(1)).andExpect(jsonPath("$.content[0].title").value("남길 글"));
        assertThat(saves.count()).isEqualTo(1);
        내가.perform(put(url(지울))).andExpect(status().isNotFound());
    }

    @Test
    void 숨긴_게시판의_글은_저장할_수_없고_저장한_뒤_숨겨지면_빠졌다가_다시_보이면_돌아온다() throws Exception {
        Post 숨은글 = 글(숨김, 남, "숨은 글");
        내가.perform(put(url(숨은글))).andExpect(status().isNotFound());

        Board 곧숨김 = 판("곧숨김", false);
        Post 글 = 글(곧숨김, 남, "곧 숨겨질 글");
        Post 보임 = 글(자유, 남, "보임");
        내가.perform(put(url(글))).andExpect(status().isOk());
        내가.perform(put(url(보임))).andExpect(status().isOk());
        곧숨김.setHidden(true);
        boards.save(곧숨김);
        내가.perform(get("/api/me/saves")).andExpect(jsonPath("$.totalElements").value(1)).andExpect(jsonPath("$.content[0].title").value("보임"));
        // 저장 취소는 숨긴 게시판의 글이어도 된다 — 저장 행이 지워진다
        내가.perform(delete(url(글))).andExpect(status().isOk());
        assertThat(saves.existsById(new PostSave.Key(글.getId(), 나.getId()))).isFalse();

        // 취소하지 않은 것은 게시판이 다시 보이면 목록에 돌아온다
        Post 다시 = 글(곧숨김, 남, "다시 보일 글");
        곧숨김.setHidden(false);
        boards.save(곧숨김);
        내가.perform(put(url(다시))).andExpect(status().isOk());
        곧숨김.setHidden(true);
        boards.save(곧숨김);
        내가.perform(get("/api/me/saves")).andExpect(jsonPath("$.totalElements").value(1));
        곧숨김.setHidden(false);
        boards.save(곧숨김);
        내가.perform(get("/api/me/saves")).andExpect(jsonPath("$.totalElements").value(2));
    }

    @Test
    void 저장이_한_쪽을_넘고_숨긴_글이_섞여도_전체_수와_쪽_수가_보이는_글만_센다() throws Exception {
        Board 곧숨김 = 판("곧숨김", false);
        for (int i = 0; i < 12; i++) {
            내가.perform(put(url(글(자유, 남, "보임 " + i)))).andExpect(status().isOk());
        }
        for (int i = 0; i < 13; i++) {
            내가.perform(put(url(글(곧숨김, 남, "숨길 " + i)))).andExpect(status().isOk());
        }
        곧숨김.setHidden(true);
        boards.save(곧숨김);
        // 보이는 글 12건 = 2쪽. 숨긴 글(13건)까지 세면 25건 = 3쪽이 된다
        내가.perform(get("/api/me/saves")).andExpect(jsonPath("$.totalElements").value(12)).andExpect(jsonPath("$.totalPages").value(2))
                .andExpect(jsonPath("$.content.length()").value(10));
        내가.perform(get("/api/me/saves").param("page", "1")).andExpect(jsonPath("$.content.length()").value(2));
        내가.perform(get("/api/me/saves").param("page", "2")).andExpect(jsonPath("$.content.length()").value(0));
    }

    @Test
    void 남의_저장_목록은_볼_수_없다() throws Exception {
        Post 글 = 글(자유, 나, "내 글");
        남이.perform(put(url(글))).andExpect(status().isOk());
        내가.perform(get("/api/me/saves")).andExpect(jsonPath("$.totalElements").value(0));
        // 회원 번호를 실어 보내도 본인 것만 나온다
        내가.perform(get("/api/me/saves").param("memberId", String.valueOf(남.getId()))).andExpect(jsonPath("$.totalElements").value(0));
        남이.perform(get("/api/me/saves")).andExpect(jsonPath("$.totalElements").value(1));
        // 내가 취소해도 남의 저장은 그대로
        내가.perform(delete(url(글))).andExpect(status().isOk());
        assertThat(saves.existsById(new PostSave.Key(글.getId(), 남.getId()))).isTrue();
    }

    @Test
    void 목록은_최근_저장_순이고_쪽으로_나뉘며_잘못된_쪽은_400() throws Exception {
        List<Post> 글들 = new ArrayList<>();
        for (int i = 0; i < 12; i++) {
            글들.add(글(자유, 남, "글 " + i));
        }
        // 글 번호 순이 아니라 저장한 순서 — 번호가 작은 글을 가장 나중에 저장한다
        for (int i = 11; i >= 0; i--) {
            내가.perform(put(url(글들.get(i)))).andExpect(status().isOk());
            Thread.sleep(5);
        }
        내가.perform(get("/api/me/saves")).andExpect(jsonPath("$.totalElements").value(12)).andExpect(jsonPath("$.totalPages").value(2))
                .andExpect(jsonPath("$.content.length()").value(10)).andExpect(jsonPath("$.content[0].title").value("글 0"))
                .andExpect(jsonPath("$.content[9].title").value("글 9"));
        내가.perform(get("/api/me/saves").param("page", "1")).andExpect(jsonPath("$.content.length()").value(2))
                .andExpect(jsonPath("$.content[1].title").value("글 11"));
        내가.perform(get("/api/me/saves").param("page", "-1")).andExpect(status().isBadRequest());
        내가.perform(get("/api/me/saves").param("size", "0")).andExpect(status().isBadRequest());
        내가.perform(get("/api/me/saves").param("page", "abc")).andExpect(status().isBadRequest());
    }

    @Test
    void 목록_질의는_글_수에_비례하지_않는다() throws Exception {
        for (int i = 0; i < 10; i++) {
            Member m = members.save(new Member("nplus" + String.format("%02d", i), "작성" + i, "해시"));
            Post p = 글(자유, m, "글 " + i);
            내가.perform(put(url(p))).andExpect(status().isOk());
        }
        org.hibernate.stat.Statistics stats = emf.unwrap(org.hibernate.SessionFactory.class).getStatistics();
        stats.setStatisticsEnabled(true);
        stats.clear();
        내가.perform(get("/api/me/saves").param("size", "10")).andExpect(status().isOk()).andExpect(jsonPath("$.content.length()").value(10));
        // 한 쪽 한 번 + 전체 개수 한 번 — 작성자 · 게시판 · 글 제목을 줄마다 따로 읽으면 10 이상이 된다
        assertThat(stats.getPrepareStatementCount()).isLessThanOrEqualTo(3); // 목록 질의 · 개수 질의 + 요청마다 정지 확인 한 번(#1128)
        stats.setStatisticsEnabled(false);
    }

    @Test
    void 같은_사람이_동시에_저장해도_한_건만_남고_모두_정상_응답() throws Exception {
        Post 글 = 글(자유, 남, "글");
        int n = 12;
        ExecutorService pool = Executors.newFixedThreadPool(n);
        CountDownLatch go = new CountDownLatch(1);
        List<Future<Integer>> rs = new ArrayList<>();
        for (int i = 0; i < n; i++) {
            rs.add(pool.submit(() -> {
                go.await();
                return 내가.perform(put(url(글))).andReturn().getResponse().getStatus();
            }));
        }
        go.countDown();
        for (Future<Integer> f : rs) {
            assertThat(f.get()).isEqualTo(200);
        }
        pool.shutdown();
        assertThat(saves.count()).isEqualTo(1);
    }

    @Test
    void 저장하는_사이_글이_지워지면_404_또는_정상_그리고_저장은_남지_않는다() throws Exception {
        Post 글 = 글(자유, 남, "글");
        int n = 8;
        ExecutorService pool = Executors.newFixedThreadPool(n + 1);
        CountDownLatch go = new CountDownLatch(1);
        List<Future<Integer>> rs = new ArrayList<>();
        for (int i = 0; i < n; i++) {
            Member m = members.save(new Member("race" + i, "경쟁" + i, "해시"));
            MockMvc mvc = as(context, m);
            rs.add(pool.submit(() -> {
                go.await();
                return mvc.perform(put(url(글))).andReturn().getResponse().getStatus();
            }));
        }
        Future<?> 지움 = pool.submit(() -> {
            go.await();
            남이.perform(delete("/api/posts/" + 글.getId()));
            return null;
        });
        go.countDown();
        지움.get();
        for (Future<Integer> f : rs) {
            assertThat(f.get()).isIn(200, 404); // 500 이 되면 안 된다
        }
        pool.shutdown();
        assertThat(saves.count()).isZero();
    }
}
