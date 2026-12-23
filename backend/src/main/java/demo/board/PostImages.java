package demo.board;

import java.util.ArrayList;
import java.util.HashSet;
import java.util.List;
import java.util.Map;
import java.util.Set;
import java.util.function.Function;
import java.util.stream.Collectors;
import org.springframework.http.HttpStatus;
import org.springframework.stereotype.Component;
import org.springframework.web.server.ResponseStatusException;

/** 글에 붙은 사진 다루기 (#1118). 부르는 쪽 트랜잭션 안에서 쓴다 — 실패하면 DB 가 되돌아가고 파일은 지우지 않는다. */
@Component
class PostImages {

    static final String BAD_IMAGES = "사진을 확인할 수 없어요. 다시 올려 주세요";

    private final ImageRepository images;
    private final ImageStorage storage;

    PostImages(ImageRepository images, ImageStorage storage) {
        this.images = images;
        this.storage = storage;
    }

    /**
     * 글의 사진을 ids(순서 그대로)로 맞춘다. ids 가 null 이면 그대로 둔다. 빠진 사진은 지운다(파일은 커밋 뒤).
     * 내가 올린 · 글에 쓰는 · 아직 다른 글에 붙지 않은(또는 이 글에 붙은) 사진만 받는다.
     */
    void sync(Long postId, Long meId, List<Long> ids) {
        if (ids == null) {
            return;
        }
        if (ids.size() > ImageRules.MAX_PER_POST || new HashSet<>(ids).size() != ids.size() || ids.contains(null)) {
            throw new ResponseStatusException(HttpStatus.BAD_REQUEST,
                    ids.size() > ImageRules.MAX_PER_POST ? "사진은 " + ImageRules.MAX_PER_POST + "장까지 넣을 수 있어요" : BAD_IMAGES);
        }
        Map<Long, Image> wanted = images.findAllById(ids).stream().collect(Collectors.toMap(Image::getId, Function.identity()));
        for (Long id : ids) {
            Image im = wanted.get(id);
            if (im == null || !Image.POST.equals(im.getKind()) || !meId.equals(im.getOwnerId())
                    || (im.getPostId() != null && !im.getPostId().equals(postId))) {
                throw new ResponseStatusException(HttpStatus.BAD_REQUEST, BAD_IMAGES);
            }
        }
        Set<Long> keep = new HashSet<>(ids);
        List<Image> removed = new ArrayList<>();
        for (Image cur : images.findByPostIdOrderBySortOrderAscIdAsc(postId)) {
            if (!keep.contains(cur.getId())) {
                removed.add(cur);
            }
        }
        images.deleteAll(removed);
        storage.deleteAfterCommit(removed.stream().map(Image::getStoredName).toList());
        for (int i = 0; i < ids.size(); i++) {
            wanted.get(ids.get(i)).attachTo(postId, i);
        }
        images.saveAll(wanted.values());
    }

    List<ImageRef> of(Long postId) {
        return images.findByPostIdOrderBySortOrderAscIdAsc(postId).stream()
                .map(i -> new ImageRef(i.getId(), Image.urlOf(i.getStoredName()))).toList();
    }

    /** 글을 지울 때 — 행은 DB 가 함께 지우고, 파일 이름만 모아 커밋 뒤에 지운다. */
    void forgetFilesOf(Long postId) {
        storage.deleteAfterCommit(images.findByPostIdOrderBySortOrderAscIdAsc(postId).stream().map(Image::getStoredName).toList());
    }
}
