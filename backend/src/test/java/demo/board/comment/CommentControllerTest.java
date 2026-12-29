package demo.board.comment;

import static org.assertj.core.api.Assertions.assertThat;
import static org.springframework.test.web.servlet.request.MockMvcRequestBuilders.delete;
import static org.springframework.test.web.servlet.request.MockMvcRequestBuilders.get;
import static org.springframework.test.web.servlet.request.MockMvcRequestBuilders.post;
import static org.springframework.test.web.servlet.request.MockMvcRequestBuilders.put;
import static org.springframework.test.web.servlet.result.MockMvcResultMatchers.jsonPath;
import static org.springframework.test.web.servlet.result.MockMvcResultMatchers.status;

import demo.board.TestAuth;
import demo.board.member.Member;
import demo.board.member.MemberPrincipal;
import demo.board.member.MemberRepository;
import demo.board.post.Board;
import demo.board.post.BoardRepository;
import demo.board.post.Post;
import demo.board.post.PostRepository;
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
import org.springframework.http.MediaType;
import org.springframework.test.web.servlet.MockMvc;
import org.springframework.web.context.WebApplicationContext;

/** 댓글 · 대댓글 · 본인 삭제 · 질문 게시판의 해결 표시 (#1117). */
@SpringBootTest
class CommentControllerTest {

    @Autowired WebApplicationContext context;
    @Autowired PostRepository posts;
    @Autowired CommentRepository comments;
    @Autowired MemberRepository members;
    @Autowired BoardRepository boards;
    @Autowired jakarta.persistence.EntityManagerFactory emf;
    @Autowired org.springframework.jdbc.core.JdbcTemplate jdbc;

    Member 글쓴이;
    Member 이웃;
    MockMvc 내;
    MockMvc 남;
    Long 자유;
    Long 질문;

    @BeforeEach
    void 비우기() {
        posts.deleteAll(); // 댓글은 글과 함께 지워진다
        members.deleteAll();
        boards.findAll().stream().filter(Board::isHidden).forEach(b -> boards.delete(b));
        자유 = 게시판("자유");
        질문 = 게시판("질문");
        글쓴이 = members.save(new Member("writer1", "글쓴이", "해시"));
        이웃 = members.save(new Member("other001", "이웃", "해시"));
        내 = 로그인(글쓴이);
        남 = 로그인(이웃);
    }

    @AfterEach
    void 치우기() {
        posts.deleteAll(); // 다른 시험이 회원을 지울 수 있게 댓글을 남기지 않는다
    }

    private Long 게시판(String name) {
        return boards.findAll().stream().filter(b -> b.getName().equals(name)).findFirst().orElseThrow().getId();
    }

    private MockMvc 로그인(Member m) {
        return TestAuth.loggedIn(context, new MemberPrincipal(m.getId(), m.getLoginId(), m.getNickname()));
    }

    private Post 글(Long boardId) {
        return posts.save(new Post(boards.findById(boardId).orElseThrow(), "제목", "내용", 글쓴이));
    }

    private static String 본문(String content, Long parentId) {
        return "{\"content\":\"" + content + "\"" + (parentId == null ? "" : ",\"parentId\":" + parentId) + "}";
    }

    private long 쓰기(MockMvc who, Post p, String content, Long parentId) throws Exception {
        String body = who.perform(post("/api/posts/" + p.getId() + "/comments").contentType(MediaType.APPLICATION_JSON)
                        .content(본문(content, parentId)))
                .andExpect(status().isCreated()).andReturn().getResponse().getContentAsString();
        return Long.parseLong(body.replaceAll(".*\"id\":(\\d+).*", "$1"));
    }

    @Test
    void 댓글과_대댓글이_보이고_본인_것을_지운다() throws Exception {
        Post p = 글(자유);
        long a = 쓰기(남, p, "첫 댓글", null);
        long b = 쓰기(내, p, "두 번째", null);
        long r = 쓰기(내, p, "대댓글", a);

        // 댓글은 최신순, 대댓글은 그 댓글 바로 아래
        내.perform(get("/api/posts/" + p.getId() + "/comments"))
                .andExpect(status().isOk())
                .andExpect(jsonPath("$.length()").value(3))
                .andExpect(jsonPath("$[0].id").value(b)).andExpect(jsonPath("$[0].postAuthor").value(true)).andExpect(jsonPath("$[0].mine").value(true))
                .andExpect(jsonPath("$[1].id").value(a)).andExpect(jsonPath("$[1].author").value("이웃")).andExpect(jsonPath("$[1].mine").value(false)).andExpect(jsonPath("$[1].postAuthor").value(false))
                .andExpect(jsonPath("$[2].id").value(r)).andExpect(jsonPath("$[2].parentId").value(a));

        내.perform(delete("/api/comments/" + b)).andExpect(status().isNoContent());
        내.perform(get("/api/posts/" + p.getId() + "/comments")).andExpect(jsonPath("$.length()").value(2));
        // 이미 지운 것을 또 지우면 404
        내.perform(delete("/api/comments/" + b)).andExpect(status().isNotFound());
    }

    @Test
    void 대댓글의_대댓글은_거부한다() throws Exception {
        Post p = 글(자유);
        long a = 쓰기(남, p, "댓글", null);
        long r = 쓰기(내, p, "대댓글", a);
        내.perform(post("/api/posts/" + p.getId() + "/comments").contentType(MediaType.APPLICATION_JSON).content(본문("대대댓글", r)))
                .andExpect(status().isBadRequest())
                .andExpect(jsonPath("$.message").value("대댓글에는 답글을 달 수 없습니다"));
        assertThat(comments.count()).isEqualTo(2);
    }

    @Test
    void 남의_댓글_삭제는_403_이고_댓글이_남는다() throws Exception {
        Post p = 글(자유);
        long a = 쓰기(남, p, "이웃 댓글", null);
        내.perform(delete("/api/comments/" + a)).andExpect(status().isForbidden())
                .andExpect(jsonPath("$.message").value("본인이 쓴 댓글만 지울 수 있습니다"));
        assertThat(comments.findById(a).orElseThrow().isDeleted()).isFalse();
    }

    @Test
    void 대댓글이_있는_댓글을_지우면_삭제된_댓글로_남고_없으면_사라진다() throws Exception {
        Post p = 글(자유);
        long a = 쓰기(남, p, "지울 댓글", null);
        long r = 쓰기(내, p, "대댓글", a);
        남.perform(delete("/api/comments/" + a)).andExpect(status().isNoContent());

        내.perform(get("/api/posts/" + p.getId() + "/comments"))
                .andExpect(jsonPath("$.length()").value(2))
                .andExpect(jsonPath("$[0].id").value(a)).andExpect(jsonPath("$[0].deleted").value(true))
                .andExpect(jsonPath("$[0].content").value("")).andExpect(jsonPath("$[0].author").value(""))
                .andExpect(jsonPath("$[1].id").value(r)).andExpect(jsonPath("$[1].content").value("대댓글"));
        // 남은 대댓글도 지우면 삭제된 부모까지 목록에서 빠진다
        내.perform(delete("/api/comments/" + r)).andExpect(status().isNoContent());
        내.perform(get("/api/posts/" + p.getId() + "/comments")).andExpect(jsonPath("$.length()").value(0));
        내.perform(get("/api/posts/" + p.getId() + "/comments").param("x", "1")).andExpect(status().isOk());
    }

    @Test
    void 삭제된_댓글에는_답글을_거부한다() throws Exception {
        Post p = 글(자유);
        long a = 쓰기(남, p, "지울 댓글", null);
        남.perform(delete("/api/comments/" + a)).andExpect(status().isNoContent());
        내.perform(post("/api/posts/" + p.getId() + "/comments").contentType(MediaType.APPLICATION_JSON).content(본문("답글", a)))
                .andExpect(status().isConflict());
        assertThat(comments.count()).isEqualTo(1);
    }

    @Test
    void 길이_한도를_서버에서_다시_본다() throws Exception {
        Post p = 글(자유);
        String ok = "가".repeat(300);
        쓰기(내, p, ok, null);
        내.perform(post("/api/posts/" + p.getId() + "/comments").contentType(MediaType.APPLICATION_JSON).content(본문("가".repeat(301), null)))
                .andExpect(status().isBadRequest())
                .andExpect(jsonPath("$.message").value("댓글은 300자 이하로 입력하세요"));
        // 이모지는 UTF-16 으로 두 칸이지만 한 글자 — 300자는 받고 301자는 막는다
        쓰기(내, p, "😀".repeat(300), null);
        내.perform(post("/api/posts/" + p.getId() + "/comments").contentType(MediaType.APPLICATION_JSON).content(본문("😀".repeat(301), null)))
                .andExpect(status().isBadRequest());
        // 공백뿐 · 빈 값 · 내용 없는 요청
        내.perform(post("/api/posts/" + p.getId() + "/comments").contentType(MediaType.APPLICATION_JSON).content(본문("   ", null)))
                .andExpect(status().isBadRequest()).andExpect(jsonPath("$.message").value("댓글을 입력하세요"));
        내.perform(post("/api/posts/" + p.getId() + "/comments").contentType(MediaType.APPLICATION_JSON).content("{}"))
                .andExpect(status().isBadRequest());
        // 앞뒤 공백은 지우고 저장한다
        쓰기(내, p, "  앞뒤  ", null);
        assertThat(comments.findAll().stream().map(Comment::getContent)).contains("앞뒤");
        assertThat(comments.count()).isEqualTo(3);
    }

    @Test
    void 없는_글_숨긴_게시판의_글_다른_글의_댓글은_404() throws Exception {
        내.perform(get("/api/posts/999999/comments")).andExpect(status().isNotFound());
        내.perform(post("/api/posts/999999/comments").contentType(MediaType.APPLICATION_JSON).content(본문("a", null))).andExpect(status().isNotFound());
        Board 숨김 = boards.save(new Board("숨김", true, false));
        Post 숨긴 = posts.save(new Post(숨김, "숨긴 글", "내용", 글쓴이));
        내.perform(get("/api/posts/" + 숨긴.getId() + "/comments")).andExpect(status().isNotFound());
        내.perform(post("/api/posts/" + 숨긴.getId() + "/comments").contentType(MediaType.APPLICATION_JSON).content(본문("a", null))).andExpect(status().isNotFound());

        Post p1 = 글(자유);
        Post p2 = 글(자유);
        long a = 쓰기(내, p1, "다른 글의 댓글", null);
        내.perform(post("/api/posts/" + p2.getId() + "/comments").contentType(MediaType.APPLICATION_JSON).content(본문("답글", a)))
                .andExpect(status().isNotFound());
        내.perform(delete("/api/comments/999999")).andExpect(status().isNotFound());
    }

    @Test
    void 글을_지우면_댓글도_같이_지워진다() throws Exception {
        Post p = 글(자유);
        long a = 쓰기(남, p, "댓글", null);
        쓰기(내, p, "대댓글", a);
        내.perform(delete("/api/posts/" + p.getId())).andExpect(status().isNoContent());
        assertThat(comments.count()).isZero();
    }

    @Test
    void 댓글을_쓰고_지워도_조회_수는_오르지_않는다() throws Exception {
        Post p = 글(자유);
        long a = 쓰기(남, p, "댓글", null);
        내.perform(get("/api/posts/" + p.getId() + "/comments")).andExpect(status().isOk());
        남.perform(delete("/api/comments/" + a)).andExpect(status().isNoContent());
        assertThat(posts.findById(p.getId()).orElseThrow().getViewCount()).isZero();
    }

    @Test
    void 댓글_수와_답변_수는_글을_읽는_질의에서_함께_온다() throws Exception {
        Post p = 글(질문);
        long mine = 쓰기(내, p, "글쓴이가 덧붙임", null);        // 글쓴이의 댓글 — 답변이 아니다
        내.perform(get("/api/posts/" + p.getId() + "?count=false"))
                .andExpect(jsonPath("$.commentCount").value(1)).andExpect(jsonPath("$.answerCount").value(0)).andExpect(jsonPath("$.solved").value(false));
        long a = 쓰기(남, p, "답", null);
        쓰기(내, p, "고맙습니다", a);                              // 대댓글 — 댓글 수에는 들고 답변 수에는 안 든다
        내.perform(get("/api/posts/" + p.getId() + "?count=false"))
                .andExpect(jsonPath("$.commentCount").value(3)).andExpect(jsonPath("$.answerCount").value(1));
        // 목록에도 같은 값 — 질의 한 번에
        내.perform(get("/api/posts").param("board", String.valueOf(질문)))
                .andExpect(jsonPath("$.content[0].commentCount").value(3)).andExpect(jsonPath("$.content[0].answerCount").value(1))
                .andExpect(jsonPath("$.content[0].solved").value(false));
        // 글이 늘어도 질의가 늘지 않는다 — 글마다 댓글 수를 따로 세면 글 수만큼 늘어난다
        for (int i = 0; i < 9; i++) {
            Post q = 글(질문);
            쓰기(남, q, "답 " + i, null);
        }
        org.hibernate.stat.Statistics stats = emf.unwrap(org.hibernate.SessionFactory.class).getStatistics();
        stats.setStatisticsEnabled(true);
        stats.clear();
        내.perform(get("/api/posts").param("board", String.valueOf(질문)).param("size", "10"))
                .andExpect(jsonPath("$.content.length()").value(10)).andExpect(jsonPath("$.content[0].answerCount").value(1));
        // 글 쪽지 한 번(댓글 수 · 답변 수는 그 안의 부분 질의) + 전체 개수 한 번 — 게시판 확인까지 합쳐도 글 수(10)에 비례하지 않는다
        assertThat(stats.getPrepareStatementCount()).isLessThanOrEqualTo(4);
        stats.setStatisticsEnabled(false);
        남.perform(delete("/api/comments/" + a)).andExpect(status().isNoContent()); // 대댓글이 남은 삭제 댓글은 세지 않는다
        내.perform(get("/api/posts/" + p.getId() + "?count=false"))
                .andExpect(jsonPath("$.commentCount").value(2)).andExpect(jsonPath("$.answerCount").value(0));
        assertThat(mine).isPositive();
    }

    @Test
    void 글쓴이가_질문_글을_해결로_표시하고_풀_수_있다() throws Exception {
        Post p = 글(질문);
        내.perform(put("/api/posts/" + p.getId() + "/solved").contentType(MediaType.APPLICATION_JSON).content("{\"solved\":true}"))
                .andExpect(status().isOk()).andExpect(jsonPath("$.solved").value(true)).andExpect(jsonPath("$.viewCount").value(0));
        assertThat(posts.findById(p.getId()).orElseThrow().isSolved()).isTrue();
        내.perform(put("/api/posts/" + p.getId() + "/solved").contentType(MediaType.APPLICATION_JSON).content("{\"solved\":false}"))
                .andExpect(status().isOk()).andExpect(jsonPath("$.solved").value(false));
    }

    @Test
    void 해결_표시는_글쓴이만_질문_게시판만_본문이_있어야_한다() throws Exception {
        Post q = 글(질문);
        남.perform(put("/api/posts/" + q.getId() + "/solved").contentType(MediaType.APPLICATION_JSON).content("{\"solved\":true}"))
                .andExpect(status().isForbidden());
        Post f = 글(자유);
        내.perform(put("/api/posts/" + f.getId() + "/solved").contentType(MediaType.APPLICATION_JSON).content("{\"solved\":true}"))
                .andExpect(status().isBadRequest());
        내.perform(put("/api/posts/" + q.getId() + "/solved").contentType(MediaType.APPLICATION_JSON).content("{}"))
                .andExpect(status().isBadRequest());
        내.perform(put("/api/posts/999999/solved").contentType(MediaType.APPLICATION_JSON).content("{\"solved\":true}"))
                .andExpect(status().isNotFound());
        assertThat(posts.findById(q.getId()).orElseThrow().isSolved()).isFalse();
    }

    @Test
    void 질문_게시판_목록을_서버에서_해결_여부로_거른다() throws Exception {
        Post a = 글(질문);
        Post b = 글(질문);
        Post c = 글(질문);
        글(자유);
        posts.markSolved(b.getId(), true);
        String q = String.valueOf(질문);
        내.perform(get("/api/posts").param("board", q).param("status", "waiting"))
                .andExpect(jsonPath("$.totalElements").value(2)).andExpect(jsonPath("$.content[0].id").value(c.getId())).andExpect(jsonPath("$.content[1].id").value(a.getId()));
        내.perform(get("/api/posts").param("board", q).param("status", "solved"))
                .andExpect(jsonPath("$.totalElements").value(1)).andExpect(jsonPath("$.content[0].id").value(b.getId()));
        // 질문 게시판이 아니거나 게시판이 없거나 값이 틀리면 400
        내.perform(get("/api/posts").param("board", String.valueOf(자유)).param("status", "waiting")).andExpect(status().isBadRequest());
        내.perform(get("/api/posts").param("status", "waiting")).andExpect(status().isBadRequest());
        내.perform(get("/api/posts").param("board", q).param("status", "x")).andExpect(status().isBadRequest());
    }

    @Test
    void 안내_띠의_해결률과_첫_답까지_걸린_시간() throws Exception {
        String q = String.valueOf(질문);
        내.perform(get("/api/posts/answer-stats").param("board", q))
                .andExpect(jsonPath("$.total").value(0)).andExpect(jsonPath("$.solvedPercent").value(0)).andExpect(jsonPath("$.firstAnswerMinutes").doesNotExist());
        Post a = 글(질문);
        글(질문);
        글(질문);
        글(질문);
        posts.markSolved(a.getId(), true);
        쓰기(남, a, "답", null);
        내.perform(get("/api/posts/answer-stats").param("board", q))
                .andExpect(jsonPath("$.total").value(4)).andExpect(jsonPath("$.solved").value(1)).andExpect(jsonPath("$.solvedPercent").value(25))
                .andExpect(jsonPath("$.firstAnswerMinutes").isNumber());
        내.perform(get("/api/posts/answer-stats").param("board", String.valueOf(자유))).andExpect(status().isBadRequest());
        내.perform(get("/api/posts/answer-stats")).andExpect(status().isBadRequest());
    }

    /** 첫 답까지 걸린 분을 정해 질문 글을 만든다. */
    private void 답_달린_글(long minutes) throws Exception {
        Post p = 글(질문);
        long c = 쓰기(남, p, "답", null);
        jdbc.update("update post_comment set created_at = (select created_at from post where id = ?) + make_interval(mins => ?) where id = ?",
                p.getId(), (int) minutes, c);
    }

    /** 가운데 값이지 평균이 아니다 — 한쪽으로 치우친 값으로 본다(짝수 개면 가운데 둘의 평균). */
    @Test
    void 첫_답까지_걸린_시간은_평균이_아니라_가운데_값이다() throws Exception {
        String q = String.valueOf(질문);
        답_달린_글(2);
        답_달린_글(30);
        답_달린_글(1);
        내.perform(get("/api/posts/answer-stats").param("board", q)).andExpect(jsonPath("$.firstAnswerMinutes").value(2)); // 평균 11
        답_달린_글(4);
        내.perform(get("/api/posts/answer-stats").param("board", q)).andExpect(jsonPath("$.firstAnswerMinutes").value(3)); // (2+4)/2 · 평균 9
    }

    /** 글을 지우는 순간 댓글을 달아도 없는 글에 댓글 행이 남지 않는다 — 글을 쓰기 잠금으로 읽고 넣기 때문이다. */
    @Test
    void 글을_지우는_순간_댓글을_달아도_없는_글의_댓글이_남지_않는다() throws Exception {
        int rounds = 40;
        int created = 0;
        int gone = 0;
        for (int round = 0; round < rounds; round++) {
            Post p = 글(자유);
            int n = 3;
            ExecutorService pool = Executors.newFixedThreadPool(n + 1);
            CountDownLatch go = new CountDownLatch(1);
            List<Future<Integer>> adds = new ArrayList<>();
            for (int i = 0; i < n; i++) {
                int k = i;
                adds.add(pool.submit(() -> {
                    go.await();
                    return 남.perform(post("/api/posts/" + p.getId() + "/comments").contentType(MediaType.APPLICATION_JSON)
                            .content(본문("댓글 " + k, null))).andReturn().getResponse().getStatus();
                }));
            }
            Future<Integer> del = pool.submit(() -> {
                go.await();
                return 내.perform(delete("/api/posts/" + p.getId())).andReturn().getResponse().getStatus();
            });
            go.countDown();
            for (Future<Integer> f : adds) {
                int s = f.get();
                assertThat(s).as("댓글 등록 응답(500 이면 안 된다)").isIn(201, 404);
                if (s == 201) {
                    created++;
                } else {
                    gone++;
                }
            }
            assertThat(del.get()).isEqualTo(204);
            pool.shutdown();
            Integer orphans = jdbc.queryForObject("select count(*) from post_comment where post_id not in (select id from post)", Integer.class);
            assertThat(orphans).as("없는 글에 남은 댓글 행").isZero();
        }
        // 두 갈래가 다 나오면 겹침을 실제로 겪은 것이다(한쪽만 나와도 시험은 통과 — 시간에 달려 있다)
        System.out.println("글 삭제 · 댓글 등록 동시 " + rounds + "판: 201 " + created + "건 · 404 " + gone + "건");
    }

    /** 부모를 지우는 순간 대댓글이 달려도 500 도 없고 사라진 대댓글도 없다 — 달렸다고 답한 것은 반드시 목록에 있다. */
    @Test
    void 부모를_지우는_순간_대댓글이_달려도_500도_사라진_대댓글도_없다() throws Exception {
        for (int round = 0; round < 15; round++) {
            Post p = 글(자유);
            long parent = 쓰기(남, p, "부모 " + round, null);
            int n = 4;
            ExecutorService pool = Executors.newFixedThreadPool(n + 1);
            CountDownLatch go = new CountDownLatch(1);
            List<Future<Integer>> replies = new ArrayList<>();
            for (int i = 0; i < n; i++) {
                int k = i;
                replies.add(pool.submit(() -> {
                    go.await();
                    return 내.perform(post("/api/posts/" + p.getId() + "/comments").contentType(MediaType.APPLICATION_JSON)
                            .content(본문("답글 " + k, parent))).andReturn().getResponse().getStatus();
                }));
            }
            Future<Integer> del = pool.submit(() -> {
                go.await();
                return 남.perform(delete("/api/comments/" + parent)).andReturn().getResponse().getStatus();
            });
            go.countDown();
            int created = 0;
            for (Future<Integer> f : replies) {
                int s = f.get();
                assertThat(s).as("답글 응답").isIn(201, 409);
                if (s == 201) {
                    created++;
                }
            }
            assertThat(del.get()).isEqualTo(204);
            pool.shutdown();
            // 삭제가 끝난 뒤에 시작한 답글은 늘 거부된다 — 겹친 순간의 결과가 아니라 순서가 있는 경우
            내.perform(post("/api/posts/" + p.getId() + "/comments").contentType(MediaType.APPLICATION_JSON).content(본문("뒤늦은 답글", parent)))
                    .andExpect(status().isConflict());
            // 201 로 답한 대댓글은 전부 남아 있고, 부모는 삭제된 댓글로 보인다
            String json = 내.perform(get("/api/posts/" + p.getId() + "/comments")).andReturn().getResponse().getContentAsString();
            long live = comments.findByPostIdOrderByIdAsc(p.getId()).stream().filter(c -> c.getParentId() != null && !c.isDeleted()).count();
            assertThat(live).isEqualTo(created);
            if (created > 0) {
                assertThat(json).contains("\"deleted\":true");
            }
        }
    }

    /** 전각 공백(U+3000)만 있는 댓글 · 답글은 @NotBlank 가 못 걸러 빈 댓글이 저장되던 것 (#1244). */
    @Test
    void 전각_공백만_있는_댓글과_답글은_400_안내이고_저장되지_않는다() throws Exception {
        Post p = 글(자유);
        long 부모 = 쓰기(내, p, "부모", null);
        long 전 = comments.count();
        for (Long parent : new Long[] {null, 부모}) {
            내.perform(post("/api/posts/" + p.getId() + "/comments").contentType(MediaType.APPLICATION_JSON).content(본문("\u3000\u3000", parent)))
                    .andExpect(status().isBadRequest()).andExpect(jsonPath("$.message").value("댓글을 입력하세요"));
        }
        assertThat(comments.count()).isEqualTo(전);
    }

    // ── 목록 조립 (#1285) ──

    private static Comment 댓글(long id, Long parentId, boolean gone, Member m) {
        Comment c = new Comment(1L, parentId, m, "내용" + id);
        org.springframework.test.util.ReflectionTestUtils.setField(c, "id", id);
        org.springframework.test.util.ReflectionTestUtils.setField(c, "deleted", gone);
        return c;
    }

    /** 고치기 전의 조립(댓글마다 전체를 다시 훑음) — 새 조립이 같은 순서 · 같은 모양을 내는지 견주는 기준. */
    private static List<Comment> 옛_조립(List<Comment> all) {
        java.util.Set<Long> liveParents = new java.util.HashSet<>();
        for (Comment c : all) {
            if (c.getParentId() != null && !c.isGone()) {
                liveParents.add(c.getParentId());
            }
        }
        List<Comment> out = new java.util.ArrayList<>();
        for (int i = all.size() - 1; i >= 0; i--) {
            Comment top = all.get(i);
            if (top.getParentId() != null || (top.isGone() && !liveParents.contains(top.getId()))) {
                continue;
            }
            out.add(top);
            for (Comment r : all) {
                if (top.getId().equals(r.getParentId()) && !r.isGone()) {
                    out.add(r);
                }
            }
        }
        return out;
    }

    /** 댓글 n 개 — 셋에 하나는 댓글, 나머지는 앞선 댓글의 대댓글. 일부는 지운 것(대댓글이 남은 지운 댓글 · 대댓글 없는 지운 댓글 · 지운 대댓글). */
    private List<Comment> 섞은_댓글(int n) {
        java.util.Random rnd = new java.util.Random(1285);
        List<Comment> all = new java.util.ArrayList<>();
        List<Long> tops = new java.util.ArrayList<>();
        for (long id = 1; id <= n; id++) {
            boolean top = tops.isEmpty() || id % 3 == 1;
            Long parent = top ? null : tops.get(rnd.nextInt(tops.size()));
            all.add(댓글(id, parent, rnd.nextInt(5) == 0, 글쓴이));
            if (top) {
                tops.add(id);
            }
        }
        return all;
    }

    @Test
    void 댓글_목록의_순서와_모양은_고치기_전과_같다() {
        List<Comment> all = 섞은_댓글(600);
        List<Comment> got = CommentController.arrange(all);
        assertThat(got).containsExactlyElementsOf(옛_조립(all));
        assertThat(got).isNotEmpty().anyMatch(Comment::isGone); // 대댓글이 남은 지운 댓글도 들어 있다
        assertThat(CommentController.arrange(List.of())).isEmpty();
    }

    /** 원소를 꺼낸 횟수를 세는 목록. */
    private static final class Counting extends java.util.AbstractList<Comment> {
        final List<Comment> inner;
        long reads;

        Counting(List<Comment> inner) {
            this.inner = inner;
        }

        @Override
        public Comment get(int i) {
            reads++;
            return inner.get(i);
        }

        @Override
        public int size() {
            return inner.size();
        }
    }

    @Test
    void 댓글_수천_개에서도_목록_조립이_댓글을_꺼내는_횟수는_수에_비례한다() {
        Counting small = new Counting(섞은_댓글(2000));
        Counting big = new Counting(섞은_댓글(8000));
        CommentController.arrange(small);
        CommentController.arrange(big);
        // 한 번씩만 꺼낸다 — 고치기 전에는 댓글마다 전체를 다시 훑어 수의 제곱으로 늘었다(8000개면 2천만 번 넘게)
        assertThat(small.reads).isLessThanOrEqualTo(2L * 2000);
        assertThat(big.reads).isLessThanOrEqualTo(2L * 8000);
        Counting old = new Counting(섞은_댓글(2000));
        옛_조립(old);
        assertThat(old.reads).as("기준: 옛 조립은 제곱").isGreaterThan(100L * 2000);
    }
}
