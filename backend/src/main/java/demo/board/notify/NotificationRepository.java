package demo.board.notify;

import java.time.LocalDateTime;
import java.util.List;
import org.springframework.data.domain.Pageable;
import org.springframework.data.jpa.repository.JpaRepository;
import org.springframework.data.jpa.repository.Modifying;
import org.springframework.data.jpa.repository.Query;
import org.springframework.data.repository.query.Param;
import org.springframework.transaction.annotation.Transactional;

public interface NotificationRepository extends JpaRepository<Notification, Long> {

    boolean existsByDedupeKey(String dedupeKey);

    boolean existsByIdAndRecipientId(Long id, Long recipientId);

    /**
     * 내 알림 최근 순 — 알림 · 한 사람 · 글 · 댓글을 한 번의 질의로 읽는다(줄마다 묻지 않는다). 숨긴 게시판의 글에 달린 것은 뺀다.
     * 받는 사람이 조건이라 남의 알림은 나오지 않는다.
     */
    @Query("select new demo.board.notify.AlertRow(n.id, n.kind, a.nickname, a.photoName, n.postId, n.commentId, p.title, c.content, n.createdAt, n.readAt) "
            + "from Notification n join Member a on a.id = n.actorId join Post p on p.id = n.postId join p.board b "
            + "left join Comment c on c.id = n.commentId "
            + "where n.recipientId = :me and b.hidden = false and (c.id is null or c.hidden = false) order by n.id desc")
    List<AlertRow> recent(@Param("me") Long me, Pageable page);

    /** 안 읽은 개수 — 받는 사람 + 안 읽음 색인으로 센다. 숨긴 게시판의 것은 세지 않는다. */
    @Query("select count(n) from Notification n join Post p on p.id = n.postId join p.board b "
            + "left join Comment c on c.id = n.commentId "
            + "where n.recipientId = :me and n.readAt is null and b.hidden = false and (c.id is null or c.hidden = false)")
    long unread(@Param("me") Long me);

    /** 한 건 읽음 — 내 것이고 아직 안 읽은 것만 바꾸고 바뀐 행 수를 돌려준다. */
    @Transactional
    @Modifying(clearAutomatically = true)
    @Query("update Notification n set n.readAt = :now where n.id = :id and n.recipientId = :me and n.readAt is null")
    int markRead(@Param("id") Long id, @Param("me") Long me, @Param("now") LocalDateTime now);

    @Transactional
    @Modifying(clearAutomatically = true)
    @Query("update Notification n set n.readAt = :now where n.recipientId = :me and n.readAt is null")
    int markAllRead(@Param("me") Long me, @Param("now") LocalDateTime now);

    /** 공감을 취소하면 아직 안 읽은 그 알림만 거둔다 — 이미 읽은 것은 남는다. */
    @Transactional
    @Modifying(clearAutomatically = true)
    @Query("delete from Notification n where n.dedupeKey = :key and n.readAt is null")
    int deleteUnreadByKey(@Param("key") String key);

    /** 댓글을 지우면 그 댓글의 알림을 거둔다(댓글 행은 남기고 표시만 하므로 DB 가 대신 지워 주지 않는다). */
    @Transactional
    @Modifying(clearAutomatically = true)
    @Query("delete from Notification n where n.commentId = :commentId")
    int deleteByComment(@Param("commentId") Long commentId);
}
