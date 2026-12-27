package demo.board.image;

import java.io.IOException;
import java.nio.file.Files;
import java.nio.file.Path;
import java.nio.file.StandardOpenOption;
import java.util.Collection;
import java.util.List;
import java.util.UUID;
import java.util.regex.Pattern;
import java.util.stream.Stream;
import org.slf4j.Logger;
import org.slf4j.LoggerFactory;
import org.springframework.beans.factory.annotation.Value;
import org.springframework.stereotype.Component;
import org.springframework.transaction.support.TransactionSynchronization;
import org.springframework.transaction.support.TransactionSynchronizationManager;

/**
 * 올린 사진 파일을 두는 곳 (#1118 · SEC-003). 웹 자원 폴더가 아니라 서버 설정(board.upload-dir)의 폴더이고,
 * 파일은 컨트롤러(UploadController)를 거쳐서만 내려간다 — 웹에서 바로 열거나 실행할 수 없다.
 * 파일 이름은 서버가 만든 UUID + 허용 확장자뿐이라 경로를 벗어날 수 없다.
 */
@Component
public class ImageStorage {

    private static final Logger LOG = LoggerFactory.getLogger(ImageStorage.class);

    /** 서버가 만드는 저장 이름의 모양 — 주소 · 경로로 받는 이름은 이것만 통한다. */
    static final String NAME_REGEX = "[0-9a-f]{32}\\.(?:jpg|png|webp)";
    private static final Pattern NAME = Pattern.compile(NAME_REGEX);

    private final Path dir;

    ImageStorage(@Value("${board.upload-dir}") String dir) {
        this.dir = Path.of(dir).toAbsolutePath().normalize();
    }

    static String newName(ImageRules.Type type) {
        return UUID.randomUUID().toString().replace("-", "") + "." + type.ext;
    }

    static boolean validName(String name) {
        return name != null && NAME.matcher(name).matches();
    }

    private Path pathOf(String name) {
        if (!validName(name)) {
            throw new IllegalArgumentException("잘못된 저장 이름");
        }
        Path p = dir.resolve(name).normalize();
        if (!p.startsWith(dir)) {
            throw new IllegalArgumentException("잘못된 저장 이름");
        }
        return p;
    }

    void write(String name, byte[] bytes) throws IOException {
        Files.createDirectories(dir);
        Files.write(pathOf(name), bytes, StandardOpenOption.CREATE_NEW, StandardOpenOption.WRITE);
    }

    /** 없으면 null. */
    byte[] read(String name) {
        try {
            return Files.readAllBytes(pathOf(name));
        } catch (IOException | IllegalArgumentException e) {
            return null;
        }
    }

    void deleteNow(String name) {
        try {
            Files.deleteIfExists(pathOf(name));
        } catch (IOException | IllegalArgumentException e) {
            LOG.warn("사진 파일을 지우지 못했습니다 name={}", name); // 지우지 못한 파일은 DB 에 행이 없어 정리 작업도 지우지 않는다 — 경고 기록만 남는다(「남은 위험」)
        }
    }

    /**
     * 파일은 DB 가 커밋된 뒤에만 지운다 — 저장이 실패해 되돌아가면 글 · 프로필이 가리키는 파일이 그대로 남아야 한다.
     * 트랜잭션 밖에서 부르면 바로 지운다.
     */
    public void deleteAfterCommit(Collection<String> names) {
        if (names.isEmpty()) {
            return;
        }
        List<String> copy = List.copyOf(names);
        if (TransactionSynchronizationManager.isSynchronizationActive()) {
            TransactionSynchronizationManager.registerSynchronization(new TransactionSynchronization() {
                @Override
                public void afterCommit() {
                    copy.forEach(ImageStorage.this::deleteNow);
                }
            });
        } else {
            copy.forEach(this::deleteNow);
        }
    }

    /** 폴더 안의 파일 이름들(없는 폴더면 빈 목록) — 정리 작업용. */
    List<Path> files() {
        if (!Files.isDirectory(dir)) {
            return List.of();
        }
        try (Stream<Path> s = Files.list(dir)) {
            return s.filter(Files::isRegularFile).toList();
        } catch (IOException e) {
            LOG.warn("사진 폴더를 읽지 못했습니다");
            return List.of();
        }
    }
}
