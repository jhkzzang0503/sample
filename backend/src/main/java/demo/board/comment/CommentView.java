package demo.board.comment;

import demo.board.image.Image;
import java.time.LocalDateTime;

/**
 * 댓글 한 건 응답 (#1117). 지운 댓글은 내용 · 글쓴이 · 시각을 싣지 않는다(deleted=true · 대댓글이 남아 있을 때만 목록에 나온다).
 * likeCount · liked 는 댓글 공감(#1119) — 지금 공감 수와 로그인한 회원이 공감했는가.
 * mine 은 지금 로그인한 회원의 것인가(삭제 단추를 보일지 — 막는 것은 서버) · postAuthor 는 글쓴이의 댓글인가(「작성자」 표시).
 */
public record CommentView(Long id, Long parentId, String author, boolean postAuthor, boolean mine, boolean deleted,
                          String content, LocalDateTime createdAt, String authorPhoto, long likeCount, boolean liked) {

    static CommentView of(Comment c, Long postMemberId, Long meId) {
        return of(c, postMemberId, meId, 0, false);
    }

    static CommentView of(Comment c, Long postMemberId, Long meId, long likeCount, boolean liked) {
        if (c.isGone()) { // 지웠거나 관리자가 숨긴 댓글 — 내용 · 글쓴이를 싣지 않는다(숨긴 것은 지운 것과 같게 보인다)
            return new CommentView(c.getId(), c.getParentId(), "", false, false, true, "", null, null, 0, false);
        }
        Long writer = c.getMember().getId();
        return new CommentView(c.getId(), c.getParentId(), c.getMember().getNickname(),
                writer.equals(postMemberId), writer.equals(meId), false, c.getContent(), c.getCreatedAt(),
                Image.urlOf(c.getMember().getPhotoName()), likeCount, liked);
    }
}
