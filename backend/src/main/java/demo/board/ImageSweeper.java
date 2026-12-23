package demo.board;

import java.io.IOException;
import java.nio.file.Files;
import java.nio.file.Path;
import java.time.Duration;
import java.time.Instant;
import java.time.LocalDateTime;
import java.util.List;
import org.slf4j.Logger;
import org.slf4j.LoggerFactory;
import org.springframework.boot.context.event.ApplicationReadyEvent;
import org.springframework.context.event.EventListener;
import org.springframework.scheduling.annotation.Scheduled;
import org.springframework.stereotype.Component;

/**
 * 쓰지 않는 사진 정리 (#1118) — 글에 붙지 않은 채 하루가 지난 임시 사진과, DB 에 없는데 남은 파일을 지운다.
 * 기준이 DB 라서 서버를 다시 켜도 이어진다 — 켤 때 한 번, 그 뒤 한 시간마다 돈다.
 */
@Component
class ImageSweeper {

    private static final Logger LOG = LoggerFactory.getLogger(ImageSweeper.class);
    static final Duration KEEP = Duration.ofHours(24);

    private final ImageRepository images;
    private final ImageStorage storage;

    ImageSweeper(ImageRepository images, ImageStorage storage) {
        this.images = images;
        this.storage = storage;
    }

    @EventListener(ApplicationReadyEvent.class)
    void onStart() {
        sweep(KEEP);
    }

    @Scheduled(fixedDelayString = "PT1H", initialDelayString = "PT1H")
    void scheduled() {
        sweep(KEEP);
    }

    /** keep 보다 오래된 것만 지운다. 지운 수(행 + 떠도는 파일)를 돌려준다. */
    int sweep(Duration keep) {
        int n = 0;
        try {
            List<Image> old = images.findExpiredTemp(LocalDateTime.now().minus(keep));
            images.deleteAll(old);
            images.flush();
            old.forEach(i -> storage.deleteNow(i.getStoredName()));
            n += old.size();
            Instant cutoff = Instant.now().minus(keep);
            for (Path f : storage.files()) {
                String name = f.getFileName().toString();
                if (ImageStorage.validName(name) && !images.existsByStoredName(name) && Files.getLastModifiedTime(f).toInstant().isBefore(cutoff)) {
                    storage.deleteNow(name);
                    n++;
                }
            }
        } catch (IOException | RuntimeException e) {
            LOG.warn("사진 정리 중 오류", e);
        }
        return n;
    }
}
