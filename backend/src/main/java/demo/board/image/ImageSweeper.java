package demo.board.image;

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
 * 쓰지 않는 사진 정리 (#1118) — 쓰지 않은 채 하루가 지난 임시 사진(DB 행이 있는 것)을 지운다. DB 에 없는 파일은 지우지 않고 알리기만 한다.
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

    /**
     * keep 보다 오래된 임시 사진(DB 행이 있고 아직 안 쓰는 것)만 지운다. 지운 수를 돌려준다.
     * DB 에 없는 파일은 지우지 않고 개수만 로그로 남긴다 — 옛 백업 DB 로 켰을 때 멀쩡한 사진이 지워지지 않게.
     * 지울 때도 「안 쓰는 것만」 조건을 다시 걸어서, 그 사이 글에 붙은 사진은 건드리지 않는다.
     */
    int sweep(Duration keep) {
        int n = 0;
        try {
            for (Image i : images.findByUsedFalseAndCreatedAtBefore(LocalDateTime.now().minus(keep))) {
                if (images.deleteIfTemp(i.getId()) == 1) {
                    storage.deleteNow(i.getStoredName());
                    n++;
                }
            }
            Instant cutoff = Instant.now().minus(keep);
            int stray = 0;
            for (Path f : storage.files()) {
                String name = f.getFileName().toString();
                if (ImageStorage.validName(name) && !images.existsByStoredName(name) && Files.getLastModifiedTime(f).toInstant().isBefore(cutoff)) {
                    stray++;
                }
            }
            if (stray > 0) {
                LOG.warn("DB 에 없는 사진 파일 {}개가 저장 폴더에 있습니다 — 지우지 않았습니다(DB 를 바꿨거나 백업으로 켠 것인지 확인하세요)", stray);
            }
        } catch (IOException | RuntimeException e) {
            LOG.warn("사진 정리 중 오류", e);
        }
        return n;
    }
}
