package demo.board.post;

import jakarta.persistence.criteria.Predicate;
import java.util.ArrayList;
import java.util.List;
import java.util.Locale;
import org.springframework.data.jpa.domain.Specification;

/**
 * 글 검색 조건 (#1124) — 제목 · 내용 · 작성자(닉네임)에 검색어가 들어 있는 글. 숨긴 게시판의 글은 항상 뺀다.
 * 검색어는 SQL 에 이어 붙이지 않고 바인딩 값으로만 넣는다(SEC-002). % · _ · 이스케이프 문자는 글자 그대로 찾는다.
 */
final class PostSearch {

    private PostSearch() {
    }

    /** 검색어 최대 글자 수(코드포인트) — 화면의 입력 칸 한도와 같다. */
    static final int Q_MAX = 50;

    /** LIKE 의 이스케이프 문자 — 백슬래시는 DB 마다 다르게 다뤄서 피한다. */
    static final char ESC = '!';

    /** 어디서 찾나 — all 은 제목 · 내용 · 작성자 중 하나라도. */
    enum Field {
        ALL, TITLE, CONTENT, AUTHOR;

        static Field of(String s) {
            return switch (s == null ? "all" : s) {
                case "all" -> ALL;
                case "title" -> TITLE;
                case "content" -> CONTENT;
                case "author" -> AUTHOR;
                default -> null;
            };
        }
    }

    /** 앞뒤 공백을 뗀 검색어 → LIKE 무늬(소문자 · 특수 글자 이스케이프 · 양쪽 %). */
    static String pattern(String q) {
        StringBuilder sb = new StringBuilder("%");
        for (char c : q.toLowerCase(Locale.ROOT).toCharArray()) {
            if (c == '%' || c == '_' || c == ESC) {
                sb.append(ESC);
            }
            sb.append(c);
        }
        return sb.append('%').toString();
    }

    static Specification<Post> of(String pattern, Field field, Long boardId) {
        return (root, query, cb) -> {
            List<Predicate> any = new ArrayList<>();
            if (field == Field.ALL || field == Field.TITLE) {
                any.add(cb.like(cb.lower(root.get("title")), pattern, ESC));
            }
            if (field == Field.ALL || field == Field.CONTENT) {
                any.add(cb.like(cb.lower(root.get("content")), pattern, ESC));
            }
            if (field == Field.ALL || field == Field.AUTHOR) {
                any.add(cb.like(cb.lower(root.join("member").get("nickname")), pattern, ESC));
            }
            Predicate visible = cb.isFalse(root.get("board").get("hidden"));
            Predicate found = cb.or(any.toArray(new Predicate[0]));
            return boardId == null
                    ? cb.and(visible, found)
                    : cb.and(visible, cb.equal(root.get("board").get("id"), boardId), found);
        };
    }
}
