package demo.board.image;

import java.io.ByteArrayOutputStream;
import java.nio.charset.StandardCharsets;
import java.util.Set;
import java.util.zip.CRC32;

/**
 * 올리는 사진에서 촬영 위치(EXIF GPS) 같은 숨은 정보를 지운다 (#1220).
 * 지울 것을 고르지 않고 <b>남길 조각만</b> 골라 다시 쓴다 — 모르는 조각은 버린다. 그림 자료(픽셀)는 한 바이트도 바꾸지 않는다(다시 압축 · 크기 변경 없음).
 * 사진이 끝난 뒤에 붙은 자료(둘째 사진 · 동영상)도 버린다.
 * 사진이 눕지 않게 회전 값(Orientation) 하나만 읽어 그것만 든 최소 EXIF 를 새로 써 넣는다 — 기종 · 시각 같은 다른 촬영 정보는 함께 사라진다.
 * 구조가 깨져 읽을 수 없으면 {@link IllegalArgumentException} — 호출한 쪽이 400 으로 답하고 저장하지 않는다.
 */
final class ImageScrubber {

    static final String UNREADABLE = "사진을 읽을 수 없어요. 다른 사진으로 올려 주세요";

    private static final byte[] EXIF_HEAD = {'E', 'x', 'i', 'f', 0, 0};

    private ImageScrubber() {
    }

    static byte[] scrub(ImageRules.Type type, byte[] in) {
        try {
            return switch (type) {
                case JPEG -> jpeg(in);
                case PNG -> png(in);
                case WEBP -> webp(in);
            };
        } catch (IllegalArgumentException e) {
            throw e;
        } catch (RuntimeException e) { // 범위 밖 읽기 등 — 어떤 깨짐도 500 이 되지 않게
            throw bad();
        }
    }

    private static IllegalArgumentException bad() {
        return new IllegalArgumentException(UNREADABLE);
    }

    // ── 회전 값 ──

    /** TIFF 머리(바이트 순서 표시부터)에서 회전 값(2~8)을 읽는다. 없거나 깨졌거나 1 이면 0. */
    static int orientation(byte[] b, int off, int end) {
        try {
            if (end - off < 8) {
                return 0;
            }
            boolean le;
            if (b[off] == 'I' && b[off + 1] == 'I') {
                le = true;
            } else if (b[off] == 'M' && b[off + 1] == 'M') {
                le = false;
            } else {
                return 0;
            }
            if (u16(b, off + 2, le) != 42) {
                return 0;
            }
            long ifd = u32(b, off + 4, le);
            if (ifd < 8 || off + ifd + 2 > end) {
                return 0;
            }
            int p = (int) (off + ifd);
            int count = u16(b, p, le);
            p += 2;
            for (int i = 0; i < count; i++, p += 12) {
                if (p + 12 > end) {
                    return 0;
                }
                if (u16(b, p, le) == 0x0112) {
                    int o = u16(b, p + 8, le);
                    return o >= 2 && o <= 8 ? o : 0;
                }
            }
        } catch (RuntimeException e) {
            return 0;
        }
        return 0;
    }

    /** 회전 값만 든 TIFF(바이트 순서 MM) — 26바이트. */
    private static byte[] tiffOf(int orientation) {
        return new byte[] {'M', 'M', 0, 42, 0, 0, 0, 8, 0, 1, 0x01, 0x12, 0, 3, 0, 0, 0, 1, 0, (byte) orientation, 0, 0, 0, 0, 0, 0};
    }

    private static int u16(byte[] b, int p, boolean le) {
        int x = b[p] & 0xFF;
        int y = b[p + 1] & 0xFF;
        return le ? x | (y << 8) : (x << 8) | y;
    }

    private static long u32(byte[] b, int p, boolean le) {
        long r = 0;
        for (int i = 0; i < 4; i++) {
            int v = b[p + (le ? 3 - i : i)] & 0xFF;
            r = (r << 8) | v;
        }
        return r;
    }

    private static boolean has(byte[] b, int p, int end, byte[] sig) {
        if (p < 0 || p + sig.length > end) {
            return false;
        }
        for (int i = 0; i < sig.length; i++) {
            if (b[p + i] != sig[i]) {
                return false;
            }
        }
        return true;
    }

    private static byte[] ascii(String s) {
        return s.getBytes(StandardCharsets.ISO_8859_1);
    }

    // ── JPEG ──

    private static final byte[] JFIF = ascii("JFIF\0");
    private static final byte[] ICC = ascii("ICC_PROFILE\0");
    private static final byte[] ADOBE = ascii("Adobe");

    private static byte[] jpeg(byte[] b) {
        int n = b.length;
        if (n < 4 || (b[0] & 0xFF) != 0xFF || (b[1] & 0xFF) != 0xD8) {
            throw bad();
        }
        ByteArrayOutputStream kept = new ByteArrayOutputStream(n);
        int orientation = 0;
        boolean sof = false;
        boolean sos = false;
        int pos = 2;
        while (pos < n) {
            if ((b[pos] & 0xFF) != 0xFF) {
                throw bad(); // 조각 사이에 표시가 아닌 바이트
            }
            while (pos < n && (b[pos] & 0xFF) == 0xFF) {
                pos++; // 채움 바이트
            }
            if (pos >= n) {
                break; // 끝 표시가 빠진 사진 — 받는다
            }
            int m = b[pos++] & 0xFF;
            if (m == 0xD9 || m == 0xD8) {
                break; // 끝 표시(또는 끝 표시 없이 다음 사진이 붙은 것) — 이 뒤는 버린다
            }
            if (m == 0x00) {
                throw bad();
            }
            if (m == 0x01 || (m >= 0xD0 && m <= 0xD7)) {
                continue; // 길이 없는 표시
            }
            if (pos + 2 > n) {
                throw bad();
            }
            int len = ((b[pos] & 0xFF) << 8) | (b[pos + 1] & 0xFF);
            if (len < 2 || pos + len > n) {
                throw bad(); // 길이가 0 · 1 이거나 파일보다 큼
            }
            int bodyStart = pos + 2;
            int bodyEnd = pos + len;
            boolean keep;
            if (m == 0xE1) { // APP1 — Exif 에서 회전 값만 읽고 조각은 버린다(XMP 도 버림)
                if (orientation == 0 && has(b, bodyStart, bodyEnd, EXIF_HEAD)) {
                    orientation = orientation(b, bodyStart + 6, bodyEnd);
                }
                keep = false;
            } else if (m == 0xE0) {
                keep = has(b, bodyStart, bodyEnd, JFIF); // 확대 그림(JFXX)은 버림
            } else if (m == 0xE2) {
                keep = has(b, bodyStart, bodyEnd, ICC); // 색 정보만 — 여러 장 묶음(MPF)은 버림
            } else if (m == 0xEE) {
                keep = has(b, bodyStart, bodyEnd, ADOBE);
            } else {
                // 그림 해석에 필요한 것만: 표(DQT · DHT · DAC) · 크기(SOF) · 재시작 간격 · 줄 수 · 계층
                keep = m == 0xDB || m == 0xC4 || m == 0xCC || (m >= 0xC0 && m <= 0xCF)
                        || m == 0xDD || m == 0xDC || m == 0xDE || m == 0xDF || m == 0xDA;
            }
            if (m >= 0xC0 && m <= 0xCF && m != 0xC4 && m != 0xC8 && m != 0xCC) {
                sof = true;
            }
            if (keep) {
                kept.write(0xFF);
                kept.write(m);
                kept.write(b, pos, len);
            }
            pos += len;
            if (m == 0xDA) { // 압축된 그림 자료 — 다음 표시(재시작 · 빈 바이트 제외)까지 그대로 복사
                sos = true;
                int s = pos;
                int stop = -1;
                while (pos < n) {
                    if ((b[pos] & 0xFF) != 0xFF) {
                        pos++;
                        continue;
                    }
                    int q = pos + 1;
                    while (q < n && (b[q] & 0xFF) == 0xFF) {
                        q++;
                    }
                    if (q >= n) {
                        stop = pos; // 끝에 남은 채움 바이트는 복사하지 않는다
                        pos = n;
                        break;
                    }
                    int c = b[q] & 0xFF;
                    if (c == 0x00 || (c >= 0xD0 && c <= 0xD7)) {
                        pos = q + 1;
                        continue;
                    }
                    break; // 진짜 표시 — pos 는 그 앞 FF
                }
                kept.write(b, s, (stop < 0 ? pos : stop) - s);
            }
        }
        if (!sof || !sos) {
            throw bad();
        }
        byte[] body = kept.toByteArray();
        ByteArrayOutputStream out = new ByteArrayOutputStream(body.length + 40);
        out.write(0xFF);
        out.write(0xD8);
        byte[] exif = null;
        if (orientation != 0) {
            byte[] tiff = tiffOf(orientation);
            exif = new byte[EXIF_HEAD.length + tiff.length];
            System.arraycopy(EXIF_HEAD, 0, exif, 0, EXIF_HEAD.length);
            System.arraycopy(tiff, 0, exif, EXIF_HEAD.length, tiff.length);
        }
        int at = 0;
        // 첫 조각이 JFIF 이면 그 바로 뒤에 Exif 를 둔다(JFIF 가 맨 앞이어야 하는 읽개를 위해)
        if (exif != null && body.length >= 4 && (body[1] & 0xFF) == 0xE0) {
            at = 2 + (((body[2] & 0xFF) << 8) | (body[3] & 0xFF));
        }
        out.write(body, 0, at);
        if (exif != null) {
            out.write(0xFF);
            out.write(0xE1);
            out.write((exif.length + 2) >> 8);
            out.write((exif.length + 2) & 0xFF);
            out.write(exif, 0, exif.length);
        }
        out.write(body, at, body.length - at);
        out.write(0xFF);
        out.write(0xD9);
        return out.toByteArray();
    }

    // ── PNG ──

    private static final byte[] PNG_SIG = {(byte) 0x89, 0x50, 0x4E, 0x47, 0x0D, 0x0A, 0x1A, 0x0A};
    private static final Set<String> PNG_KEEP = Set.of(
            "IHDR", "PLTE", "IDAT", "IEND", "tRNS", "gAMA", "cHRM", "sRGB", "iCCP", "sBIT", "cICP", "bKGD",
            "acTL", "fcTL", "fdAT");

    private static byte[] png(byte[] b) {
        int n = b.length;
        if (!has(b, 0, n, PNG_SIG)) {
            throw bad();
        }
        ByteArrayOutputStream out = new ByteArrayOutputStream(n);
        out.write(PNG_SIG, 0, 8);
        int pos = 8;
        int orientation = 0;
        boolean ihdr = false;
        boolean idat = false;
        boolean exifWritten = false;
        boolean end = false;
        // 회전 값은 IDAT 보다 뒤에 있을 수도 있어 먼저 한 번 훑어 읽는다
        pos = 8;
        while (pos + 12 <= n) {
            long len = u32(b, pos, false);
            if (len > n || pos + 12 + len > n) {
                throw bad();
            }
            String t = new String(b, pos + 4, 4, StandardCharsets.ISO_8859_1);
            if (t.equals("eXIf") && orientation == 0) {
                int s = pos + 8;
                int e = (int) (s + len);
                if (has(b, s, e, EXIF_HEAD)) {
                    s += 6;
                }
                orientation = orientation(b, s, e);
            }
            if (t.equals("IEND")) {
                break;
            }
            pos += 12 + (int) len;
        }
        pos = 8;
        while (pos + 12 <= n && !end) {
            long len = u32(b, pos, false);
            if (len > n || pos + 12 + len > n) {
                throw bad();
            }
            int total = 12 + (int) len;
            String t = new String(b, pos + 4, 4, StandardCharsets.ISO_8859_1);
            if (!ihdr) {
                if (!t.equals("IHDR")) {
                    throw bad();
                }
                ihdr = true;
            }
            if (t.equals("IDAT")) {
                idat = true;
                if (orientation != 0 && !exifWritten) {
                    pngChunk(out, "eXIf", tiffOf(orientation));
                    exifWritten = true;
                }
            }
            if (PNG_KEEP.contains(t)) {
                out.write(b, pos, total);
            }
            if (t.equals("IEND")) {
                end = true;
            }
            pos += total;
        }
        if (!ihdr || !idat || !end) {
            throw bad(); // 끝 뒤 자료는 버리지만 끝 표시가 없는 PNG 는 깨진 파일
        }
        return out.toByteArray();
    }

    private static void pngChunk(ByteArrayOutputStream out, String type, byte[] data) {
        byte[] t = ascii(type);
        out.write(data.length >>> 24);
        out.write(data.length >>> 16);
        out.write(data.length >>> 8);
        out.write(data.length);
        out.write(t, 0, 4);
        out.write(data, 0, data.length);
        CRC32 crc = new CRC32();
        crc.update(t);
        crc.update(data);
        long c = crc.getValue();
        out.write((int) (c >>> 24));
        out.write((int) (c >>> 16));
        out.write((int) (c >>> 8));
        out.write((int) c);
    }

    // ── WebP ──

    private static final Set<String> WEBP_KEEP = Set.of("VP8 ", "VP8L", "VP8X", "ALPH", "ICCP", "ANIM", "ANMF");

    private static byte[] webp(byte[] b) {
        int n = b.length;
        if (n < 12 || !has(b, 0, n, ascii("RIFF")) || !has(b, 8, n, ascii("WEBP"))) {
            throw bad();
        }
        long riff = u32(b, 4, true);
        if (riff < 4 || riff + 8 > n) {
            throw bad(); // 전체 길이가 파일보다 큼 — 잘린 파일 (뒤에 더 붙은 것은 버린다)
        }
        int end = (int) (riff + 8);
        // 먼저 한 번 훑어 회전 값을 읽는다
        int orientation = 0;
        int pos = 12;
        while (pos + 8 <= end) {
            long len = u32(b, pos + 4, true);
            if (pos + 8 + len > end) {
                throw bad();
            }
            String t = new String(b, pos, 4, StandardCharsets.ISO_8859_1);
            if (t.equals("EXIF") && orientation == 0) {
                int s = pos + 8;
                int e = (int) (s + len);
                if (has(b, s, e, EXIF_HEAD)) {
                    s += 6;
                }
                orientation = orientation(b, s, e);
            }
            pos += 8 + (int) len + (int) (len & 1);
        }
        ByteArrayOutputStream body = new ByteArrayOutputStream(n);
        boolean image = false;
        boolean x = false;
        int xFlagsAt = -1;
        pos = 12;
        while (pos + 8 <= end) {
            long len = u32(b, pos + 4, true);
            if (pos + 8 + len > end) {
                throw bad();
            }
            String t = new String(b, pos, 4, StandardCharsets.ISO_8859_1);
            int padded = (int) len + (int) (len & 1);
            int total = 8 + padded;
            if (WEBP_KEEP.contains(t)) {
                if (t.equals("ANMF")) {
                    byte[] frame = anmf(b, pos + 8, (int) len);
                    body.write(frame, 0, frame.length);
                } else if (pos + total > end) { // 마지막 조각의 맞춤 바이트가 빠진 파일
                    byte[] one = new byte[total];
                    System.arraycopy(b, pos, one, 0, 8 + (int) len);
                    body.write(one, 0, total);
                } else {
                    body.write(b, pos, total);
                }
                if (t.equals("VP8X")) {
                    if (len < 10 || x) {
                        throw bad();
                    }
                    x = true;
                    xFlagsAt = body.size() - total + 8;
                }
                if (t.equals("VP8 ") || t.equals("VP8L") || t.equals("ANMF")) {
                    image = true;
                }
            }
            pos += total;
        }
        if (!image) {
            throw bad();
        }
        byte[] kept = body.toByteArray();
        boolean exif = orientation != 0 && x;
        if (x) {
            // 표시 비트 맞추기 — Exif · XMP 비트는 새로 쓰는 것에 맞춘다
            kept[xFlagsAt] = (byte) ((kept[xFlagsAt] & ~(0x08 | 0x04)) | (exif ? 0x08 : 0));
        }
        byte[] tiff = tiffOf(orientation);
        int extra = exif ? 8 + tiff.length : 0;
        long newRiff = 4 + kept.length + extra;
        ByteArrayOutputStream out = new ByteArrayOutputStream((int) newRiff + 8);
        out.write(ascii("RIFF"), 0, 4);
        le32(out, newRiff);
        out.write(ascii("WEBP"), 0, 4);
        out.write(kept, 0, kept.length);
        if (exif) {
            out.write(ascii("EXIF"), 0, 4);
            le32(out, tiff.length);
            out.write(tiff, 0, tiff.length);
        }
        return out.toByteArray();
    }

    /** 움직이는 사진의 프레임(ANMF) — 머리 16바이트 뒤를 다시 훑어 그림 조각(ALPH · VP8 · VP8L)만 남기고 길이를 다시 맞춘다. */
    private static byte[] anmf(byte[] b, int start, int len) {
        if (len < 16) {
            throw bad();
        }
        ByteArrayOutputStream inner = new ByteArrayOutputStream(len);
        inner.write(b, start, 16);
        int pos = start + 16;
        int end = start + len;
        boolean image = false;
        while (pos + 8 <= end) {
            long sub = u32(b, pos + 4, true);
            if (pos + 8 + sub > end) {
                throw bad(); // 안쪽 길이가 거짓
            }
            String t = new String(b, pos, 4, StandardCharsets.ISO_8859_1);
            if (t.equals("ALPH") || t.equals("VP8 ") || t.equals("VP8L")) {
                int total = 8 + (int) sub + (int) (sub & 1);
                int have = Math.min(total, end - pos); // 맞춤 바이트가 프레임 끝에 빠진 경우
                inner.write(b, pos, have);
                for (int i = have; i < total; i++) {
                    inner.write(0);
                }
                image |= !t.equals("ALPH");
            }
            pos += 8 + (int) sub + (int) (sub & 1);
        }
        if (!image) {
            throw bad();
        }
        byte[] payload = inner.toByteArray();
        ByteArrayOutputStream out = new ByteArrayOutputStream(payload.length + 9);
        out.write(ascii("ANMF"), 0, 4);
        le32(out, payload.length);
        out.write(payload, 0, payload.length);
        if ((payload.length & 1) == 1) {
            out.write(0);
        }
        return out.toByteArray();
    }

    private static void le32(ByteArrayOutputStream out, long v) {
        out.write((int) v);
        out.write((int) (v >>> 8));
        out.write((int) (v >>> 16));
        out.write((int) (v >>> 24));
    }
}
