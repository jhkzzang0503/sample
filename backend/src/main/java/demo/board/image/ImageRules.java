package demo.board.image;

import java.util.Locale;
import org.springframework.http.HttpStatus;
import org.springframework.web.server.ResponseStatusException;

/**
 * 올리는 사진의 검사 (#1118 · SEC-003). 확장자 · 보낸 형식(Content-Type) · 파일 앞부분(시그니처) 셋이 모두 같은 종류여야 받는다.
 * 원래 파일 이름은 확장자를 보는 데만 쓰고 저장 경로에는 쓰지 않는다.
 * 가로 · 세로는 파일 머리 부분에서만 읽는다(그림을 펼치지 않는다) — 한도를 넘으면 거절하고, 읽지 못하는 파일은 깨진 사진과 같이 거절한다 (#1285).
 */
public final class ImageRules {

    static final long MAX_BYTES = 5L * 1024 * 1024;
    public static final int MAX_PER_POST = 3;
    static final String BAD_TYPE = "jpg · png · webp 사진만 올릴 수 있어요";
    public static final String TOO_BIG = "사진은 한 장에 5MB까지 올릴 수 있어요";
    /** 가로 · 세로 한도 (#1285) — 파일은 작아도 펼치면 아주 큰 사진이 보는 사람의 브라우저를 멈추지 않게. 5천2백만 화소면 요즘 휴대폰 사진(8160×6120 · 8192×6144)이 들어간다. */
    static final int MAX_SIDE = 16384;
    static final long MAX_PIXELS = 52_000_000L;
    static final String TOO_WIDE = "사진이 너무 커요. 가로 · 세로를 줄여서 올려 주세요";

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
        long[] size;
        try {
            size = sizeOf(bySig, bytes);
        } catch (IndexOutOfBoundsException e) { // 범위 밖 읽기 — 깨진 머리
            size = null;
        }
        if (size == null || size[0] <= 0 || size[1] <= 0) {
            throw bad(ImageScrubber.UNREADABLE); // 크기를 읽지 못하는 파일은 통과시키지 않는다 — 깨진 사진과 같은 안내
        }
        if (size[0] > MAX_SIDE || size[1] > MAX_SIDE || size[0] * size[1] > MAX_PIXELS) {
            throw bad(TOO_WIDE);
        }
        return bySig;
    }

    /** [가로, 세로] — 머리 부분에서 읽는다. 읽지 못하면 null. */
    static long[] sizeOf(Type type, byte[] b) {
        return switch (type) {
            case JPEG -> jpegSize(b);
            case PNG -> pngSize(b);
            case WEBP -> webpSize(b);
        };
    }

    /** 크기 조각(SOF)을 찾을 때까지 조각을 건너뛴다. 그림 자료(SOS)가 먼저 나오면 읽지 못한 것이다. */
    private static long[] jpegSize(byte[] b) {
        int n = b.length;
        int pos = 2;
        while (pos < n) {
            if ((b[pos] & 0xFF) != 0xFF) {
                return null;
            }
            while (pos < n && (b[pos] & 0xFF) == 0xFF) {
                pos++;
            }
            if (pos >= n) {
                return null;
            }
            int m = b[pos++] & 0xFF;
            if (m == 0x01 || (m >= 0xD0 && m <= 0xD7)) {
                continue; // 길이 없는 표시
            }
            if (m == 0xD8 || m == 0xD9 || m == 0xDA || m == 0x00 || pos + 2 > n) {
                return null;
            }
            int len = u16be(b, pos);
            if (len < 2 || pos + len > n) {
                return null;
            }
            if (m >= 0xC0 && m <= 0xCF && m != 0xC4 && m != 0xC8 && m != 0xCC) {
                if (len < 7) {
                    return null;
                }
                return new long[] {u16be(b, pos + 5), u16be(b, pos + 3)}; // 길이 2 · 정밀도 1 · 세로 2 · 가로 2
            }
            pos += len;
        }
        return null;
    }

    private static long[] pngSize(byte[] b) {
        if (b.length < 24 || !startsWith(b, 12, "IHDR".getBytes())) {
            return null;
        }
        return new long[] {u32be(b, 16), u32be(b, 20)};
    }

    /** 첫 조각으로 가른다 — VP8X(캔버스 크기) · VP8(손실) · VP8L(무손실). */
    private static long[] webpSize(byte[] b) {
        if (startsWith(b, 12, "VP8X".getBytes())) {
            if (b.length < 30) {
                return null; // 확장 머리는 캔버스 크기까지 30바이트
            }
            long[] canvas = {1 + u24le(b, 24), 1 + u24le(b, 27)};
            return insideCanvas(b, canvas) ? canvas : null;
        }
        if (startsWith(b, 12, "VP8 ".getBytes()) || startsWith(b, 12, "VP8L".getBytes())) {
            return bitstreamSize(b, 12, b.length);
        }
        return null;
    }

    /** 그림 조각(VP8 · VP8L) 하나의 크기를 그 조각의 머리에서 읽는다. at 은 조각 이름의 자리. 읽지 못하면 null. */
    private static long[] bitstreamSize(byte[] b, int at, int end) {
        int d = at + 8;
        if (startsWith(b, at, "VP8 ".getBytes())) {
            if (d + 10 > end) {
                return null; // 손실 그림의 크기 머리는 10바이트
            }
            if ((b[d] & 1) != 0 || (b[d + 3] & 0xFF) != 0x9D || (b[d + 4] & 0xFF) != 0x01 || (b[d + 5] & 0xFF) != 0x2A) {
                return null; // 첫 프레임이 아니거나 시작 표시가 없다
            }
            return new long[] {u24le(b, d + 6) & 0x3FFF, ((b[d + 8] & 0xFF) | ((b[d + 9] & 0xFF) << 8)) & 0x3FFF};
        }
        if (d + 5 > end || (b[d] & 0xFF) != 0x2F) {
            return null; // 무손실 그림의 크기 머리는 5바이트
        }
        long bits = u24le(b, d + 1) | ((long) (b[d + 4] & 0xFF) << 24);
        return new long[] {(bits & 0x3FFF) + 1, ((bits >> 14) & 0x3FFF) + 1};
    }

    /**
     * 확장 머리(VP8X)가 적은 캔버스 크기만 믿지 않는다 — 안쪽 그림 조각(VP8 · VP8L)과 움직이는 사진의 프레임(ANMF)이 적은 크기도 읽어,
     * 읽지 못하거나 캔버스를 벗어나면 거짓(깨진 사진으로 거절)이다. 캔버스는 작게 적고 안쪽 그림만 아주 크게 넣은 파일을 막는다.
     */
    private static boolean insideCanvas(byte[] b, long[] canvas) {
        int end = (int) Math.min(b.length, 8 + (b[4] & 0xFFL | (b[5] & 0xFFL) << 8 | (b[6] & 0xFFL) << 16 | (b[7] & 0xFFL) << 24));
        int pos = 12;
        while (pos + 8 <= end) {
            long len = u24le(b, pos + 4) | ((long) (b[pos + 7] & 0xFF) << 24);
            if (pos + 8 + len > end) {
                return false;
            }
            int dataEnd = (int) (pos + 8 + len);
            if (startsWith(b, pos, "VP8 ".getBytes()) || startsWith(b, pos, "VP8L".getBytes())) {
                if (!fits(bitstreamSize(b, pos, dataEnd), 0, 0, canvas)) {
                    return false;
                }
            } else if (startsWith(b, pos, "ANMF".getBytes())) {
                if (len < 16) {
                    return false;
                }
                int d = pos + 8; // 프레임 머리: 자리 X · Y(각 3바이트 · 2 를 곱한 값) · 가로 · 세로(각 3바이트 · 1 을 뺀 값) · 시간 3 · 표시 1
                long x = 2 * u24le(b, d);
                long y = 2 * u24le(b, d + 3);
                long[] frame = {1 + u24le(b, d + 6), 1 + u24le(b, d + 9)};
                if (!fits(frame, x, y, canvas)) {
                    return false;
                }
                int in = d + 16;
                while (in + 8 <= dataEnd) {
                    long sub = u24le(b, in + 4) | ((long) (b[in + 7] & 0xFF) << 24);
                    if (in + 8 + sub > dataEnd) {
                        return false;
                    }
                    if ((startsWith(b, in, "VP8 ".getBytes()) || startsWith(b, in, "VP8L".getBytes()))
                            && !fits(bitstreamSize(b, in, (int) (in + 8 + sub)), 0, 0, frame)) {
                        return false; // 프레임 안의 그림이 프레임이 적은 크기보다 크다
                    }
                    in += 8 + (int) sub + (int) (sub & 1);
                }
            }
            pos = dataEnd + (int) (len & 1);
        }
        return true;
    }

    private static boolean fits(long[] size, long x, long y, long[] within) {
        return size != null && size[0] > 0 && size[1] > 0 && x + size[0] <= within[0] && y + size[1] <= within[1];
    }

    private static int u16be(byte[] b, int p) {
        return ((b[p] & 0xFF) << 8) | (b[p + 1] & 0xFF);
    }

    private static long u32be(byte[] b, int p) {
        return ((long) u16be(b, p) << 16) | u16be(b, p + 2);
    }

    private static long u24le(byte[] b, int p) {
        return (b[p] & 0xFF) | ((b[p + 1] & 0xFF) << 8) | ((long) (b[p + 2] & 0xFF) << 16);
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
