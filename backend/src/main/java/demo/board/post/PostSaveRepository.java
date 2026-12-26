package demo.board.post;

import org.springframework.data.domain.Page;
import org.springframework.data.domain.Pageable;
import org.springframework.data.jpa.repository.JpaRepository;
import org.springframework.data.jpa.repository.Modifying;
import org.springframework.data.jpa.repository.Query;
import org.springframework.data.repository.query.Param;
import org.springframework.transaction.annotation.Transactional;

public interface PostSaveRepository extends JpaRepository<PostSave, PostSave.Key> {

    /**
     * 내가 저장한 글(숨긴 게시판의 글 제외 · 지운 글은 DB 가 함께 지움) 최근 저장부터 한 쪽 (#1126).
     * 게시판 · 제목 · 작성자를 한 질의에서 함께 읽는다. 게시판이 다시 보이면 목록에도 돌아온다(저장 행은 그대로).
     */
    @Query(value = "select new demo.board.post.MySave(p.id, p.board.name, p.title, p.member.nickname, s.createdAt) "
            + "from PostSave s, Post p where s.id.postId = p.id and s.id.memberId = :memberId and p.board.hidden = false "
            + "order by s.createdAt desc, p.id desc",
            countQuery = "select count(s) from PostSave s, Post p where s.id.postId = p.id and s.id.memberId = :memberId "
                    + "and p.board.hidden = false")
    Page<MySave> mine(@Param("memberId") Long memberId, Pageable pageable);

    /** 저장 취소 — 없어도 오류가 아니다(여러 번 보내도 결과가 같다). 숨긴 게시판의 글이어도 된다. */
    @Transactional
    @Modifying(clearAutomatically = true)
    @Query("delete from PostSave s where s.id.postId = :postId and s.id.memberId = :memberId")
    int remove(@Param("postId") Long postId, @Param("memberId") Long memberId);
}
