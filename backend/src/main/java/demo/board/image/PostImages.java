package demo.board.image;

import java.util.ArrayList;
import java.util.HashSet;
import java.util.List;
import java.util.Set;
import org.springframework.http.HttpStatus;
import org.springframework.stereotype.Component;
import org.springframework.web.server.ResponseStatusException;

/** 글에 붙은 사진 다루기 (#1118). 부르는 쪽 트랜잭션 안에서 쓴다 — 실패하면 DB 가 되돌아가고 파일은 지우지 않는다. */
@Component
public class PostImages {

    public static final String BAD_IMAGES = "사진을 확인할 수 없어요. 다시 올려 주세요";

    private final ImageRepository images;
    private final ImageStorage storage;

    PostImages(ImageRepository images, ImageStorage storage) {
        this.images = images;
        this.storage = storage;
    }

    /**
     * 글의 사진을 ids(순서 그대로)로 맞춘다. ids 가 null 이면 그대로 둔다. 빠진 사진은 지운다(파일은 커밋 뒤).
     * 붙이는 것은 「내 글 사진이고 아직 안 쓰는(또는 이 글에 붙은) 것만」이라는 조건을 건 한 문장이고 바뀐 행 수를 본다 —
     * 버리기 · 정리 · 다른 글이 먼저 가져간 사진은 0 행이라 400 으로 답하고, 부르는 쪽 트랜잭션이 통째로 되돌아간다.
     * 같은 글을 동시에 고치는 요청은 글 행의 잠금(posts.edit)으로 한 줄로 선다.
     */
    public void sync(Long postId, Long meId, List<Long> ids) {
        if (ids == null) {
            return;
        }
        if (ids.size() > ImageRules.MAX_PER_POST || new HashSet<>(ids).size() != ids.size() || ids.contains(null)) {
            throw new ResponseStatusException(HttpStatus.BAD_REQUEST,
                    ids.size() > ImageRules.MAX_PER_POST ? "사진은 " + ImageRules.MAX_PER_POST + "장까지 넣을 수 있어요" : BAD_IMAGES);
        }
        Set<Long> keep = new HashSet<>(ids);
        List<Image> removed = new ArrayList<>();
        for (Image cur : images.findByPostIdOrderBySortOrderAscIdAsc(postId)) {
            if (!keep.contains(cur.getId())) {
                removed.add(cur);
            }
        }
        if (!removed.isEmpty()) {
            images.deleteFromPost(postId, removed.stream().map(Image::getId).toList());
            storage.deleteAfterCommit(removed.stream().map(Image::getStoredName).toList());
        }
        // 사진 행은 번호(id) 순서로 잡는다 — 두 글이 같은 사진 둘을 반대 순서로 붙여도 서로를 기다리며 막히지 않는다.
        // 화면에 보이는 순서(sortOrder)는 보낸 순서 그대로 준다.
        List<Integer> byId = new ArrayList<>();
        for (int i = 0; i < ids.size(); i++) {
            byId.add(i);
        }
        byId.sort(java.util.Comparator.comparing(ids::get));
        for (int i : byId) {
            if (images.claimForPost(ids.get(i), meId, postId, i) != 1) {
                throw new ResponseStatusException(HttpStatus.BAD_REQUEST, BAD_IMAGES);
            }
        }
    }

    public List<ImageRef> of(Long postId) {
        return images.findByPostIdOrderBySortOrderAscIdAsc(postId).stream()
                .map(i -> new ImageRef(i.getId(), Image.urlOf(i.getStoredName()))).toList();
    }

    /** 글을 지울 때 — 행은 DB 가 함께 지우고, 파일 이름만 모아 커밋 뒤에 지운다. */
    public void forgetFilesOf(Long postId) {
        storage.deleteAfterCommit(images.findByPostIdOrderBySortOrderAscIdAsc(postId).stream().map(Image::getStoredName).toList());
    }
}
