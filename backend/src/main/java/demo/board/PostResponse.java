package demo.board;

import java.time.LocalDateTime;

/**
 * 글 한 건 응답 (#1115) — 글 상세 · 쓰기 · 고치기. 목록은 Post 를 그대로 쓴다.
 * mine 은 지금 로그인한 회원이 쓴 글인가(화면이 수정 · 삭제 단추를 보일지) — 막는 것은 서버다.
 * authorPostCount 는 글쓴이가 쓴 글 수(숨긴 게시판 제외).
 * likeCount · liked 는 글 공감 수와 지금 회원이 공감했는지, authorLikeCount 는 글쓴이가 받은 공감 수 (#1116).
 */
public record PostResponse(Long id, String title, String content, Long boardId, String boardName, String author,
                           LocalDateTime createdAt, long viewCount, boolean mine, long authorPostCount,
                           long likeCount, boolean liked, long authorLikeCount) {

    static PostResponse of(Post p, Long meId, long authorPostCount, long likeCount, boolean liked, long authorLikeCount) {
        return new PostResponse(p.getId(), p.getTitle(), p.getContent(), p.getBoardId(), p.getBoardName(),
                p.getAuthor(), p.getCreatedAt(), p.getViewCount(), p.writtenBy(meId), authorPostCount,
                likeCount, liked, authorLikeCount);
    }
}
