package demo.board.image;

import java.io.ByteArrayOutputStream;
import java.nio.charset.StandardCharsets;
import java.util.zip.CRC32;

/** 시험용 사진 바이트 만들기 (#1220) — 아주 작은 올바른 구조의 jpg · png · webp 와 위치 정보(GPS 글자)가 든 것. */
final class TestImages {

    /** 위치 정보에 넣는 표시 글자 — 저장된 파일에 이 글자가 남으면 위치가 남은 것이다. */
    static final String GPS = "GPSMARKER37.5665N126.9780E";

    private TestImages() {
    }

    static byte[] ascii(String s) {
        return s.getBytes(StandardCharsets.ISO_8859_1);
    }

    static byte[] cat(byte[]... parts) {
        ByteArrayOutputStream o = new ByteArrayOutputStream();
        for (byte[] p : parts) {
            o.write(p, 0, p.length);
        }
        return o.toByteArray();
    }

    static byte[] hex(int... v) {
        byte[] b = new byte[v.length];
        for (int i = 0; i < v.length; i++) {
            b[i] = (byte) v[i];
        }
        return b;
    }

    /** Exif 의 TIFF 부분 — Orientation(있으면) + 기종 + GPS 하위 표(위치 글자 포함). 바이트 순서는 le 로 고른다. */
    static byte[] tiff(int orientation, boolean le) {
        ByteArrayOutputStream o = new ByteArrayOutputStream();
        int entries = (orientation > 0 ? 1 : 0) + 2;
        int ifdAt = 8;
        int gpsAt = ifdAt + 2 + entries * 12 + 4;
        byte[] model = ascii("PhoneModelX\0");
        int modelAt = gpsAt + 2 + 12 + 4;
        o.writeBytes(ascii(le ? "II" : "MM"));
        w16(o, 42, le);
        w32(o, ifdAt, le);
        w16(o, entries, le);
        if (orientation > 0) {
            w16(o, 0x0112, le);
            w16(o, 3, le);
            w32(o, 1, le);
            w16(o, orientation, le);
            w16(o, 0, le);
        }
        w16(o, 0x0110, le); // Model
        w16(o, 2, le);
        w32(o, model.length, le);
        w32(o, modelAt, le);
        w16(o, 0x8825, le); // GPS IFD 가리킴
        w16(o, 4, le);
        w32(o, 1, le);
        w32(o, gpsAt, le);
        w32(o, 0, le);
        // GPS IFD — 항목 1개(위치 글자를 가리킴)
        w16(o, 1, le);
        w16(o, 0x0001, le);
        w16(o, 2, le);
        byte[] g = ascii(GPS + "\0");
        w32(o, g.length, le);
        w32(o, modelAt + model.length, le);
        w32(o, 0, le);
        o.writeBytes(model);
        o.writeBytes(g);
        return o.toByteArray();
    }

    private static void w16(ByteArrayOutputStream o, int v, boolean le) {
        if (le) {
            o.write(v);
            o.write(v >> 8);
        } else {
            o.write(v >> 8);
            o.write(v);
        }
    }

    private static void w32(ByteArrayOutputStream o, long v, boolean le) {
        if (le) {
            o.write((int) v);
            o.write((int) (v >> 8));
            o.write((int) (v >> 16));
            o.write((int) (v >> 24));
        } else {
            o.write((int) (v >> 24));
            o.write((int) (v >> 16));
            o.write((int) (v >> 8));
            o.write((int) v);
        }
    }

    // ── JPEG ──

    static byte[] seg(int marker, byte[] payload) {
        int len = payload.length + 2;
        return cat(hex(0xFF, marker, len >> 8, len & 0xFF), payload);
    }

    static final byte[] SOI = hex(0xFF, 0xD8);
    static final byte[] EOI = hex(0xFF, 0xD9);
    static final byte[] JFIF = seg(0xE0, cat(ascii("JFIF\0"), hex(1, 1, 0, 0, 1, 0, 1, 0, 0)));
    static final byte[] SOF0 = seg(0xC0, hex(8, 0, 1, 0, 1, 1, 1, 0x11, 0));
    static final byte[] SOF2 = seg(0xC2, hex(8, 0, 1, 0, 1, 1, 1, 0x11, 0));
    static final byte[] SOS = seg(0xDA, hex(1, 1, 0, 0, 0x3F, 0));
    /** 빈 바이트(FF 00) · 재시작(FF D0) 이 든 그림 자료. */
    static final byte[] SCAN = hex(0x12, 0xFF, 0x00, 0x34, 0xFF, 0xD0, 0x56, 0xFF, 0x00);

    /** 위치 · 회전 없는 가장 작은 jpg. */
    static byte[] jpeg() {
        return cat(SOI, JFIF, SOF0, SOS, SCAN, EOI);
    }

    /** 위치(Exif GPS · XMP · 주석)가 든 jpg — 회전 값 orientation(0 이면 없음). */
    static byte[] jpegWithGps(int orientation) {
        byte[] exif = seg(0xE1, cat(ascii("Exif\0\0"), tiff(orientation, false)));
        byte[] xmp = seg(0xE1, ascii("http://ns.adobe.com/xap/1.0/\0<x:xmpmeta>" + GPS + "</x:xmpmeta>"));
        byte[] com = seg(0xFE, ascii("comment " + GPS));
        return cat(SOI, JFIF, exif, xmp, com, SOF0, SOS, SCAN, EOI);
    }

    // ── PNG ──

    static final byte[] PNG_SIG = hex(0x89, 0x50, 0x4E, 0x47, 0x0D, 0x0A, 0x1A, 0x0A);

    static byte[] chunk(String type, byte[] data) {
        byte[] t = ascii(type);
        CRC32 crc = new CRC32();
        crc.update(t);
        crc.update(data);
        long c = crc.getValue();
        return cat(hex(data.length >> 24, data.length >> 16, data.length >> 8, data.length), t, data,
                hex((int) (c >> 24), (int) (c >> 16), (int) (c >> 8), (int) c));
    }

    static final byte[] IHDR = chunk("IHDR", hex(0, 0, 0, 1, 0, 0, 0, 1, 8, 0, 0, 0, 0));
    static final byte[] IDAT = chunk("IDAT", hex(0x78, 0x9C, 0x63, 0, 0, 0, 1, 0, 1));
    static final byte[] IEND = chunk("IEND", new byte[0]);

    static byte[] png() {
        return cat(PNG_SIG, IHDR, IDAT, IEND);
    }

    /** 정확히 total 바이트인 올바른 png(큰 IDAT 로 채움) — 크기 한도 시험용. */
    static byte[] pngOfSize(int total) {
        int fixed = PNG_SIG.length + IHDR.length + IEND.length + 12;
        return cat(PNG_SIG, IHDR, chunk("IDAT", new byte[total - fixed]), IEND);
    }

    static byte[] pngWithGps(int orientation, boolean exifBeforeIdat) {
        byte[] exif = chunk("eXIf", tiff(orientation, true));
        byte[] text = chunk("tEXt", ascii("Comment\0" + GPS));
        byte[] xmp = chunk("iTXt", ascii("XML:com.adobe.xmp\0\0\0\0\0<x>" + GPS + "</x>"));
        return exifBeforeIdat ? cat(PNG_SIG, IHDR, exif, text, xmp, IDAT, IEND) : cat(PNG_SIG, IHDR, text, xmp, IDAT, exif, IEND);
    }

    // ── WebP ──

    static byte[] riff(byte[] chunks) {
        long size = 4 + chunks.length;
        return cat(ascii("RIFF"), hex((int) size, (int) (size >> 8), (int) (size >> 16), (int) (size >> 24)), ascii("WEBP"), chunks);
    }

    static byte[] wchunk(String type, byte[] data) {
        int n = data.length;
        byte[] pad = (n & 1) == 1 ? new byte[1] : new byte[0];
        return cat(ascii(type), hex(n, n >> 8, n >> 16, n >> 24), data, pad);
    }

    /** 손실 그림의 첫 프레임 머리 — 표시 3바이트 · 시작 표시(9D 01 2A) · 가로 1 · 세로 1 (#1285: 서버가 머리에서 크기를 읽는다). */
    static final byte[] VP8_1X1 = hex(0x10, 0, 0, 0x9D, 0x01, 0x2A, 1, 0, 1, 0);

    static byte[] webp() {
        return riff(wchunk("VP8 ", VP8_1X1));
    }

    /** VP8X(flags 에 Exif · XMP 비트) + 그림 + EXIF + XMP 가 든 webp. */
    static byte[] webpWithGps(int orientation) {
        byte[] x = wchunk("VP8X", hex(0x08 | 0x04, 0, 0, 0, 0, 0, 0, 0, 0, 0));
        byte[] exif = wchunk("EXIF", cat(ascii("Exif\0\0"), tiff(orientation, true)));
        byte[] xmp = wchunk("XMP ", ascii("<x>" + GPS + "</x>"));
        return riff(cat(x, wchunk("VP8 ", VP8_1X1), exif, xmp));
    }

    /** 움직이는 webp — 프레임(ANMF) 안쪽에 EXIF · XMP 가 든 것. frames 개의 프레임, 프레임마다 머리 16바이트 + (ALPH) + VP8. */
    static byte[] animatedWebp(int frames, boolean gpsInFrame) {
        ByteArrayOutputStream chunks = new ByteArrayOutputStream();
        chunks.writeBytes(wchunk("VP8X", hex(0x02 | 0x10, 0, 0, 0, 0, 0, 0, 0, 0, 0)));
        chunks.writeBytes(wchunk("ANIM", hex(0, 0, 0, 0, 0, 0)));
        for (int i = 0; i < frames; i++) {
            byte[] head = hex(0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 100, 0, 0, 0, 0, 0);
            byte[] inner = cat(head, wchunk("ALPH", hex(0, 9, 9)), wchunk("VP8 ", hex(1, 2, 3, 4, 5 + i)),
                    gpsInFrame ? cat(wchunk("EXIF", cat(ascii("Exif\0\0"), tiff(6, true))), wchunk("XMP ", ascii("<x>" + GPS + "</x>"))) : new byte[0]);
            chunks.writeBytes(wchunk("ANMF", inner));
        }
        return riff(chunks.toByteArray());
    }
}
