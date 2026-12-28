package demo.board.notify;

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
import demo.board.post.PostLike;
import demo.board.post.PostLikeRepository;
import demo.board.post.PostRepository;
import org.junit.jupiter.api.AfterEach;
import org.junit.jupiter.api.BeforeEach;
import org.junit.jupiter.api.Test;
import org.springframework.beans.factory.annotation.Autowired;
import org.springframework.boot.test.context.SpringBootTest;
import org.springframework.http.MediaType;
import org.springframework.test.web.servlet.MockMvc;
import org.springframework.test.web.servlet.setup.MockMvcBuilders;
import org.springframework.web.context.WebApplicationContext;
import static org.springframework.security.test.web.servlet.setup.SecurityMockMvcConfigurers.springSecurity;

/** 알림 — 내 글 · 내 댓글에 댓글 · 답글 · 공감 (#1120). */
@SpringBootTest
class NotificationControllerTest {

    @Autowired WebApplicationContext context;
    @Autowired PostRepository posts;
    @Autowired MemberRepository members;
    @Autowired BoardRepository boards;
    @Autowired NotificationRepository alerts;
    @Autowired PostLikeRepository likes;

    Member 글쓴이;
    Member 이웃;
    Member 셋째;
    MockMvc 글쓴이로;
    MockMvc 이웃으로;
    MockMvc 셋째로;
    Post 글;

    private MockMvc as(Member m) {
        return TestAuth.loggedIn(context, new MemberPrincipal(m.getId(), m.getLoginId(), m.getNickname()));
    }

    @BeforeEach
    void 준비() {
        posts.deleteAll();
        members.deleteAll();
        boards.findAll().stream().filter(Board::isHidden).forEach(b -> boards.delete(b));
        Board 자유 = boards.findAll().stream().filter(b -> b.getName().equals("자유")).findFirst().orElseThrow();
        글쓴이 = members.save(new Member("alert001", "글쓴이", "해시"));
        이웃 = members.save(new Member("alert002", "이웃", "해시"));
        셋째 = members.save(new Member("alert003", "셋째", "해시"));
        글 = posts.save(new Post(자유, "알림 글", "내용", 글쓴이));
        글쓴이로 = as(글쓴이);
        이웃으로 = as(이웃);
        셋째로 = as(셋째);
    }

    @AfterEach
    void 치우기() {
        posts.deleteAll();
        boards.findAll().stream().filter(Board::isHidden).forEach(b -> {
            boards.delete(b);
        });
    }

    private long 댓글(MockMvc who, Post p, String content, Long parentId) throws Exception {
        String body = "{\"content\":\"" + content + "\"" + (parentId == null ? "" : ",\"parentId\":" + parentId) + "}";
        String res = who.perform(post("/api/posts/" + p.getId() + "/comments").contentType(MediaType.APPLICATION_JSON).content(body))
                .andExpect(status().isCreated()).andReturn().getResponse().getContentAsString();
        return first(res, "\"id\":(\\d+)");
    }

    private org.springframework.test.web.servlet.request.MockHttpServletRequestBuilder 반응(String kind) {
        return put("/api/posts/" + 글.getId() + "/reaction").contentType(MediaType.APPLICATION_JSON).content("{\"kind\":\"" + kind + "\"}");
    }

    private org.springframework.test.web.servlet.request.MockHttpServletRequestBuilder 댓글공감(Long commentId) {
        return put("/api/comments/" + commentId + "/like");
    }

    private static long first(String json, String regex) {
        java.util.regex.Matcher m = java.util.regex.Pattern.compile(regex).matcher(json);
        assertThat(m.find()).isTrue();
        return Long.parseLong(m.group(1));
    }

    private long 개수(MockMvc who) throws Exception {
        String res = who.perform(get("/api/alerts/count")).andExpect(status().isOk()).andReturn().getResponse().getContentAsString();
        return first(res, "\"unread\":(\\d+)");
    }

    @Test
    void 댓글이_달리면_읽지_않은_개수가_오르고_눌러_읽으면_줄어든다() throws Exception {
        댓글(이웃으로, 글, "첫 댓글", null);
        assertThat(개수(글쓴이로)).isEqualTo(1);
        String list = 글쓴이로.perform(get("/api/alerts")).andExpect(status().isOk())
                .andExpect(jsonPath("$.items.length()").value(1))
                .andExpect(jsonPath("$.items[0].kind").value("COMMENT"))
                .andExpect(jsonPath("$.items[0].actor").value("이웃"))
                .andExpect(jsonPath("$.items[0].quote").value("첫 댓글"))
                .andExpect(jsonPath("$.items[0].postId").value(글.getId()))
                .andExpect(jsonPath("$.items[0].read").value(false))
                .andExpect(jsonPath("$.unread").value(1)).andReturn().getResponse().getContentAsString();
        long id = first(list, "\"items\":\\[\\{\"id\":(\\d+)");
        글쓴이로.perform(post("/api/alerts/" + id + "/read")).andExpect(status().isNoContent());
        assertThat(개수(글쓴이로)).isZero();
        글쓴이로.perform(get("/api/alerts")).andExpect(jsonPath("$.items[0].read").value(true));
        글쓴이로.perform(post("/api/alerts/" + id + "/read")).andExpect(status().isNoContent()); // 다시 눌러도 같다
    }

    @Test
    void 내가_내_글에_단_댓글과_공감은_알리지_않는다() throws Exception {
        댓글(글쓴이로, 글, "내 글에 내가", null);
        글쓴이로.perform(반응("LIKE")).andExpect(status().isOk());
        assertThat(개수(글쓴이로)).isZero();
        assertThat(alerts.count()).isZero();
    }

    @Test
    void 답글은_부모_댓글_쓴_사람과_글쓴이에게_각각_가고_둘이_같으면_답글_한_건만_간다() throws Exception {
        long 이웃댓글 = 댓글(이웃으로, 글, "이웃 댓글", null);
        assertThat(개수(글쓴이로)).isEqualTo(1);
        댓글(셋째로, 글, "셋째 답글", 이웃댓글);
        assertThat(개수(이웃으로)).isEqualTo(1); // 내 댓글에 답글
        이웃으로.perform(get("/api/alerts")).andExpect(jsonPath("$.items[0].kind").value("REPLY"))
                .andExpect(jsonPath("$.items[0].quote").value("셋째 답글"));
        assertThat(개수(글쓴이로)).isEqualTo(2); // 내 글에 댓글이 하나 더
        long 글쓴이댓글 = 댓글(글쓴이로, 글, "글쓴이 댓글", null);
        댓글(셋째로, 글, "글쓴이 댓글에 답글", 글쓴이댓글);
        assertThat(개수(글쓴이로)).isEqualTo(3); // 답글(REPLY) 한 건만 늘었다 — 댓글(COMMENT)이 겹쳐 둘이 되지 않는다
        assertThat(alerts.findAll().stream().filter(n -> n.getRecipientId().equals(글쓴이.getId())).map(Notification::getKind).toList())
                .containsExactlyInAnyOrder("COMMENT", "COMMENT", "REPLY");
        // 내 댓글에 내가 답글 — 알리지 않는다
        댓글(이웃으로, 글, "이웃이 이웃에게", 이웃댓글);
        assertThat(개수(이웃으로)).isEqualTo(1);
    }

    @Test
    void 공감을_껐다_켜도_알림이_쌓이지_않고_안_읽은_알림은_취소하면_사라진다() throws Exception {
        String like = "/api/posts/" + 글.getId() + "/reaction";
        이웃으로.perform(반응("LIKE")).andExpect(status().isOk());
        이웃으로.perform(반응("LIKE")).andExpect(status().isOk());
        assertThat(개수(글쓴이로)).isEqualTo(1);
        글쓴이로.perform(get("/api/alerts")).andExpect(jsonPath("$.items[0].kind").value("LIKE"))
                .andExpect(jsonPath("$.items[0].quote").value("알림 글"));
        이웃으로.perform(delete(like)).andExpect(status().isOk());
        assertThat(개수(글쓴이로)).isZero();
        assertThat(alerts.count()).isZero();
        for (int i = 0; i < 5; i++) {
            이웃으로.perform(반응("LIKE")).andExpect(status().isOk());
            이웃으로.perform(delete(like)).andExpect(status().isOk());
        }
        이웃으로.perform(반응("LIKE")).andExpect(status().isOk());
        assertThat(alerts.count()).isEqualTo(1);
        // 읽은 뒤에는 껐다 켜도 새 알림이 생기지 않고, 읽은 알림은 취소해도 남는다
        글쓴이로.perform(post("/api/alerts/read-all")).andExpect(status().isNoContent());
        이웃으로.perform(delete(like)).andExpect(status().isOk());
        이웃으로.perform(반응("LIKE")).andExpect(status().isOk());
        assertThat(alerts.count()).isEqualTo(1);
        assertThat(개수(글쓴이로)).isZero();
    }

    @Test
    void 개수는_100_에서_멈추고_목록은_최근_100건이다() throws Exception {
        java.util.List<Long> ids = new java.util.ArrayList<>(); // 넣은 차례
        for (int i = 0; i < 105; i++) {
            ids.add(alerts.save(new Notification(글쓴이.getId(), 이웃.getId(), Notification.COMMENT, 글.getId(), null, "TEST:" + i)).getId());
        }
        assertThat(개수(글쓴이로)).isEqualTo(100);
        String list = 글쓴이로.perform(get("/api/alerts")).andExpect(jsonPath("$.items.length()").value(100)).andExpect(jsonPath("$.unread").value(100))
                .andReturn().getResponse().getContentAsString();
        // 어떤 100건인지 — 가장 나중 것부터 100건(먼저 넣은 5건이 빠진다)
        java.util.List<Long> shown = com.jayway.jsonpath.JsonPath.<java.util.List<Number>>read(list, "$.items[*].id").stream().map(Number::longValue).toList();
        assertThat(shown).containsExactlyElementsOf(ids.subList(5, 105).reversed());
    }

    @Test
    void 남의_알림은_보지도_읽지도_못한다() throws Exception {
        댓글(이웃으로, 글, "글쓴이에게 온 알림", null);
        Long id = alerts.findAll().get(0).getId();
        이웃으로.perform(get("/api/alerts")).andExpect(jsonPath("$.items.length()").value(0));
        assertThat(개수(이웃으로)).isZero();
        이웃으로.perform(post("/api/alerts/" + id + "/read")).andExpect(status().isNotFound());
        이웃으로.perform(post("/api/alerts/read-all")).andExpect(status().isNoContent()); // 내 것만 바꾼다
        assertThat(개수(글쓴이로)).isEqualTo(1);
        글쓴이로.perform(post("/api/alerts/999999/read")).andExpect(status().isNotFound());
    }

    @Test
    void 글을_지우면_알림도_같이_지워진다() throws Exception {
        댓글(이웃으로, 글, "곧 사라질 글", null);
        이웃으로.perform(반응("LIKE")).andExpect(status().isOk());
        assertThat(개수(글쓴이로)).isEqualTo(2);
        글쓴이로.perform(delete("/api/posts/" + 글.getId())).andExpect(status().isNoContent());
        assertThat(개수(글쓴이로)).isZero();
        assertThat(alerts.count()).isZero();
    }

    @Test
    void 댓글을_지우면_그_댓글의_알림이_사라진다() throws Exception {
        long 댓글 = 댓글(이웃으로, 글, "지울 댓글", null);
        댓글(이웃으로, 글, "남길 댓글", null);
        assertThat(개수(글쓴이로)).isEqualTo(2);
        이웃으로.perform(delete("/api/comments/" + 댓글)).andExpect(status().isNoContent());
        assertThat(개수(글쓴이로)).isEqualTo(1);
        글쓴이로.perform(get("/api/alerts")).andExpect(jsonPath("$.items.length()").value(1))
                .andExpect(jsonPath("$.items[0].quote").value("남길 댓글"));
    }

    @Test
    void 숨긴_게시판_글의_알림은_목록과_개수에서_빠진다() throws Exception {
        Board 숨김 = boards.save(new Board("숨김판", true, false));
        Post 숨김글 = posts.save(new Post(숨김, "숨긴 글", "내용", 글쓴이));
        alerts.save(new Notification(글쓴이.getId(), 이웃.getId(), Notification.LIKE, 숨김글.getId(), null, "LIKE:" + 숨김글.getId() + ":x"));
        assertThat(개수(글쓴이로)).isZero();
        글쓴이로.perform(get("/api/alerts")).andExpect(jsonPath("$.items.length()").value(0));
    }

    @Test
    void 모두_읽음은_내_것_전부를_읽음으로_바꾼다() throws Exception {
        댓글(이웃으로, 글, "하나", null);
        댓글(셋째로, 글, "둘", null);
        assertThat(개수(글쓴이로)).isEqualTo(2);
        글쓴이로.perform(post("/api/alerts/read-all")).andExpect(status().isNoContent());
        assertThat(개수(글쓴이로)).isZero();
    }

    @Test
    void 로그인하지_않으면_알림을_볼_수_없다() throws Exception {
        MockMvc 비로그인 = MockMvcBuilders.webAppContextSetup(context).apply(springSecurity()).build();
        비로그인.perform(get("/api/alerts")).andExpect(status().isUnauthorized());
        비로그인.perform(get("/api/alerts/count")).andExpect(status().isUnauthorized());
    }

    @Test
    void 취소와_재공감이_겹쳐도_공감이_있으면_알림도_있고_없으면_안_읽은_알림도_없다() throws Exception {
        String like = "/api/posts/" + 글.getId() + "/reaction";
        이웃으로.perform(반응("LIKE")).andExpect(status().isOk());
        java.util.concurrent.ExecutorService pool = java.util.concurrent.Executors.newFixedThreadPool(2);
        try {
            for (int i = 0; i < 20; i++) {
                java.util.concurrent.CountDownLatch go = new java.util.concurrent.CountDownLatch(1);
                java.util.concurrent.Future<?> a = pool.submit(() -> {
                    go.await();
                    return 이웃으로.perform(delete(like)).andReturn().getResponse().getStatus();
                });
                java.util.concurrent.Future<?> b = pool.submit(() -> {
                    go.await();
                    return 이웃으로.perform(반응("LIKE")).andReturn().getResponse().getStatus();
                });
                go.countDown();
                assertThat(a.get()).isEqualTo(200);
                assertThat(b.get()).isEqualTo(200);
                boolean liked = likes.findById(new PostLike.Key(글.getId(), 이웃.getId())).isPresent();
                assertThat(alerts.count()).as("%d 번째 — 공감 %s", i, liked).isEqualTo(liked ? 1 : 0);
                if (!liked) {
                    이웃으로.perform(반응("LIKE")).andExpect(status().isOk()); // 다음 판을 위해 공감을 켜 둔다
                }
            }
        } finally {
            pool.shutdownNow();
        }
    }

    @Test
    void 공감만_알리고_도움돼요_재밌어요는_알리지_않으며_바꾸면_공감_알림이_따라간다() throws Exception {
        String url = "/api/posts/" + 글.getId() + "/reaction";
        이웃으로.perform(반응("HELPFUL")).andExpect(status().isOk());
        셋째로.perform(반응("FUNNY")).andExpect(status().isOk());
        assertThat(alerts.count()).isZero();
        이웃으로.perform(반응("LIKE")).andExpect(status().isOk()); // 도움돼요 → 공감은 새 공감과 같다
        assertThat(개수(글쓴이로)).isEqualTo(1);
        이웃으로.perform(반응("HELPFUL")).andExpect(status().isOk()); // 공감 → 다른 반응은 취소와 같다 (안 읽은 알림이 사라짐)
        assertThat(alerts.count()).isZero();
        이웃으로.perform(반응("LIKE")).andExpect(status().isOk());
        이웃으로.perform(반응("LIKE")).andExpect(status().isOk()); // 같은 것을 또 보내도 그대로
        assertThat(alerts.count()).isEqualTo(1);
        글쓴이로.perform(post("/api/alerts/read-all")).andExpect(status().isNoContent());
        이웃으로.perform(delete(url)).andExpect(status().isOk()); // 읽은 알림은 취소해도 남는다
        assertThat(alerts.count()).isEqualTo(1);
        assertThat(개수(글쓴이로)).isZero();
    }

    @Test
    void 댓글_공감은_댓글_쓴_사람에게_가고_취소하면_안_읽은_것이_사라지며_내_댓글은_알리지_않는다() throws Exception {
        long 글쓴이댓글 = 댓글(글쓴이로, 글, "고마워요 덕분에 해결", null);
        글쓴이로.perform(댓글공감(글쓴이댓글)).andExpect(status().isOk());
        assertThat(alerts.count()).isZero(); // 내 댓글에 내가
        이웃으로.perform(댓글공감(글쓴이댓글)).andExpect(status().isOk());
        이웃으로.perform(댓글공감(글쓴이댓글)).andExpect(status().isOk()); // 또 눌러도 한 줄
        assertThat(개수(글쓴이로)).isEqualTo(1);
        글쓴이로.perform(get("/api/alerts")).andExpect(jsonPath("$.items[0].kind").value("COMMENT_LIKE"))
                .andExpect(jsonPath("$.items[0].actor").value("이웃"))
                .andExpect(jsonPath("$.items[0].quote").value("고마워요 덕분에 해결"))
                .andExpect(jsonPath("$.items[0].commentId").value(글쓴이댓글));
        이웃으로.perform(delete("/api/comments/" + 글쓴이댓글 + "/like")).andExpect(status().isOk());
        assertThat(alerts.count()).isZero();
        이웃으로.perform(댓글공감(글쓴이댓글)).andExpect(status().isOk());
        셋째로.perform(댓글공감(글쓴이댓글)).andExpect(status().isOk());
        assertThat(개수(글쓴이로)).isEqualTo(2);
        // 댓글을 지우면 그 댓글의 알림이 종류와 관계없이 모두 사라진다
        글쓴이로.perform(delete("/api/comments/" + 글쓴이댓글)).andExpect(status().isNoContent());
        assertThat(alerts.count()).isZero();
    }

    @Test
    void 댓글_공감_알림도_남의_것은_못_보고_눌러_읽으면_줄어든다() throws Exception {
        long c = 댓글(글쓴이로, 글, "내 댓글", null);
        이웃으로.perform(댓글공감(c)).andExpect(status().isOk());
        Long id = alerts.findAll().get(0).getId();
        셋째로.perform(post("/api/alerts/" + id + "/read")).andExpect(status().isNotFound());
        글쓴이로.perform(post("/api/alerts/" + id + "/read")).andExpect(status().isNoContent());
        assertThat(개수(글쓴이로)).isZero();
    }
}
