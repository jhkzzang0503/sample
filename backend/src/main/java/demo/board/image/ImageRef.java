package demo.board.image;

/** 응답에 담는 사진 한 장 (#1118) — 번호(고치기에서 다시 보낼 때 씀)와 보이는 주소. */
public record ImageRef(Long id, String url) {
}
