package demo.board.image;

import java.util.Locale;
import org.springframework.http.HttpStatus;
import org.springframework.web.server.ResponseStatusException;

/**
 * 올리는 사진의 검사 (#1118 · SEC-003). 확장자 · 보낸 형식(Content-Type) · 파일 앞부분(시그니처) 셋이 모두 같은 종류여야 받는다.
 * 원래 파일 이름은 확장자를 보는 데만 쓰고 저장 경로에는 쓰지 않는다.
 */
public final class ImageRules {

    static final long MAX_BYTES = 5L * 1024 * 1024;
    public static final int MAX_PER_POST = 3;
    static final String BAD_TYPE = "jpg · png · webp 사진만 올릴 수 있어요";
    public static final String TOO_BIG = "사진은 한 장에 5MB까지 올릴 수 있어요";

    /** 받는 종류 — 저장 확장자 · 내려줄 Content-Type. */
    enum Type {
        JPEG("jpg", "image/jpeg"), PNG("png", "image/png"), WEBP("webp", "image/webp");

        final String ext;
        final String mime;

        Type(String ext, String mime) {
            this.ext = ext;
            this.mime = mime;
        }
    }

    private ImageRules() {
    }

    static Type check(String originalName, String contentType, byte[] bytes) {
        if (bytes == null || bytes.length == 0) {
            throw bad("사진 파일을 골라 주세요");
        }
        if (bytes.length > MAX_BYTES) {
            throw new ResponseStatusException(HttpStatus.PAYLOAD_TOO_LARGE, TOO_BIG);
        }
        Type byExt = byExtension(originalName);
        Type byMime = byMime(contentType);
        Type bySig = bySignature(bytes);
        if (byExt == null || byMime == null || bySig == null || byExt != bySig || byMime != bySig) {
            throw bad(BAD_TYPE);
        }
        return bySig;
    }

    private static ResponseStatusException bad(String m) {
        return new ResponseStatusException(HttpStatus.BAD_REQUEST, m);
    }

    private static Type byExtension(String name) {
        if (name == null) {
            return null;
        }
        int dot = name.lastIndexOf('.');
        if (dot < 0) {
            return null;
        }
        return switch (name.substring(dot + 1).toLowerCase(Locale.ROOT)) {
            case "jpg", "jpeg" -> Type.JPEG;
            case "png" -> Type.PNG;
            case "webp" -> Type.WEBP;
            default -> null;
        };
    }

    private static Type byMime(String contentType) {
        if (contentType == null) {
            return null;
        }
        String base = contentType.split(";", 2)[0].trim().toLowerCase(Locale.ROOT);
        for (Type t : Type.values()) {
            if (t.mime.equals(base)) {
                return t;
            }
        }
        return null;
    }

    private static Type bySignature(byte[] b) {
        if (b.length >= 3 && (b[0] & 0xFF) == 0xFF && (b[1] & 0xFF) == 0xD8 && (b[2] & 0xFF) == 0xFF) {
            return Type.JPEG;
        }
        byte[] png = {(byte) 0x89, 0x50, 0x4E, 0x47, 0x0D, 0x0A, 0x1A, 0x0A};
        if (startsWith(b, 0, png)) {
            return Type.PNG;
        }
        // WebP — "RIFF" + 크기 4바이트 + "WEBP"
        if (b.length >= 12 && startsWith(b, 0, "RIFF".getBytes()) && startsWith(b, 8, "WEBP".getBytes())) {
            return Type.WEBP;
        }
        return null;
    }

    private static boolean startsWith(byte[] b, int at, byte[] sig) {
        if (b.length < at + sig.length) {
            return false;
        }
        for (int i = 0; i < sig.length; i++) {
            if (b[at + i] != sig[i]) {
                return false;
            }
        }
        return true;
    }
}
