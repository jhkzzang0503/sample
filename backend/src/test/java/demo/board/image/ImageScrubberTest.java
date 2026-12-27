package demo.board.image;

import static demo.board.image.TestImages.EOI;
import static demo.board.image.TestImages.GPS;
import static demo.board.image.TestImages.SCAN;
import static demo.board.image.TestImages.SOF0;
import static demo.board.image.TestImages.SOF2;
import static demo.board.image.TestImages.SOI;
import static demo.board.image.TestImages.SOS;
import static demo.board.image.TestImages.ascii;
import static demo.board.image.TestImages.cat;
import static demo.board.image.TestImages.hex;
import static demo.board.image.TestImages.seg;
import static org.assertj.core.api.Assertions.assertThat;
import static org.assertj.core.api.Assertions.assertThatThrownBy;

import java.io.ByteArrayOutputStream;
import java.nio.charset.StandardCharsets;
import java.time.Duration;
import java.util.Random;
import org.junit.jupiter.api.Test;
import org.junit.jupiter.api.Timeout;

/** 사진에서 위치 정보 지우기 시험 (#1220) — 바이트만 본다(서버 없이). */
class ImageScrubberTest {

    private static final ImageRules.Type JPEG = ImageRules.Type.JPEG;
    private static final ImageRules.Type PNG = ImageRules.Type.PNG;
    private static final ImageRules.Type WEBP = ImageRules.Type.WEBP;

    private static String text(byte[] b) {
        return new String(b, StandardCharsets.ISO_8859_1);
    }

    private static int indexOf(byte[] b, byte[] sig) {
        return text(b).indexOf(text(sig));
    }

    private static void 위치_흔적이_없다(byte[] b) {
        String s = text(b);
        assertThat(s).doesNotContain("GPS").doesNotContain("PhoneModelX").doesNotContain("xmp").doesNotContain("comment");
    }

    // ── JPEG ──

    @Test
    void jpeg_위치와_기종과_XMP_주석이_사라지고_그림_자료는_그대로다() {
        byte[] out = ImageScrubber.scrub(JPEG, TestImages.jpegWithGps(0));
        위치_흔적이_없다(out);
        assertThat(out).isEqualTo(TestImages.jpeg()); // 남길 조각만 같은 순서로 · 그림 자료는 한 바이트도 안 바뀜
    }

    @Test
    void jpeg_회전_값은_남고_나머지_Exif는_사라진다() {
        for (int o = 2; o <= 8; o++) {
            byte[] out = ImageScrubber.scrub(JPEG, TestImages.jpegWithGps(o));
            위치_흔적이_없다(out);
            int at = indexOf(out, ascii("Exif\0\0"));
            assertThat(at).isPositive();
            assertThat(ImageScrubber.orientation(out, at + 6, out.length)).isEqualTo(o);
            assertThat(indexOf(out, SCAN)).isPositive(); // 그림 자료 그대로
            assertThat(out[2]).isEqualTo((byte) 0xFF);
            assertThat(out[3]).isEqualTo((byte) 0xE0); // JFIF 가 맨 앞
        }
    }

    @Test
    void jpeg_회전_값이_1이면_Exif를_넣지_않고_리틀엔디언도_읽는다() {
        byte[] one = ImageScrubber.scrub(JPEG, jpegWithTiff(TestImages.tiff(1, false)));
        assertThat(text(one)).doesNotContain("Exif");
        byte[] le = ImageScrubber.scrub(JPEG, jpegWithTiff(TestImages.tiff(6, true)));
        assertThat(ImageScrubber.orientation(le, indexOf(le, ascii("Exif\0\0")) + 6, le.length)).isEqualTo(6);
        위치_흔적이_없다(le);
    }

    private static byte[] jpegWithTiff(byte[] tiff) {
        return cat(SOI, TestImages.JFIF, seg(0xE1, cat(ascii("Exif\0\0"), tiff)), SOF0, SOS, SCAN, EOI);
    }

    @Test
    void jpeg_Exif_안쪽이_깨져도_받고_위치는_남지_않는다() {
        byte[] broken = cat(ascii("MM"), hex(0, 42, 0xFF, 0xFF, 0xFF, 0xF0), ascii(GPS));
        byte[] out = ImageScrubber.scrub(JPEG, jpegWithTiff(broken));
        위치_흔적이_없다(out);
        assertThat(text(out)).doesNotContain("Exif");
        byte[] shortExif = ImageScrubber.scrub(JPEG, jpegWithTiff(ascii("MM")));
        assertThat(text(shortExif)).doesNotContain("Exif");
    }

    @Test
    void jpeg_끝_표시_뒤에_붙은_둘째_사진이나_동영상의_위치는_버린다() {
        byte[] trailer = cat(TestImages.jpegWithGps(6), ascii("....ftypmp42" + GPS));
        byte[] out = ImageScrubber.scrub(JPEG, cat(TestImages.jpeg(), trailer));
        위치_흔적이_없다(out);
        assertThat(out).isEqualTo(TestImages.jpeg());
    }

    @Test
    void jpeg_끝_표시가_없이_다음_사진이_붙어도_뒤는_버린다() {
        byte[] noEoi = cat(SOI, TestImages.JFIF, SOF0, SOS, SCAN);
        byte[] out = ImageScrubber.scrub(JPEG, cat(noEoi, TestImages.jpegWithGps(6)));
        위치_흔적이_없다(out);
        assertThat(out).isEqualTo(TestImages.jpeg());
    }

    @Test
    void jpeg_여러_번_나눠_그리는_사진_채움_바이트_끝_표시_없음은_받는다() {
        byte[] dht = seg(0xC4, hex(0, 1, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 5));
        byte[] fill = hex(0xFF, 0xFF, 0xFF);
        byte[] progressive = cat(SOI, TestImages.JFIF, fill, SOF2, dht, SOS, SCAN, dht, SOS, hex(0x77, 0xFF, 0x00, 0x88, 0xFF, 0xD7, 0x99), EOI);
        byte[] out = ImageScrubber.scrub(JPEG, progressive);
        // 채움 바이트만 빠지고 나머지는 같다
        assertThat(out).isEqualTo(cat(SOI, TestImages.JFIF, SOF2, dht, SOS, SCAN, dht, SOS, hex(0x77, 0xFF, 0x00, 0x88, 0xFF, 0xD7, 0x99), EOI));
        byte[] noEoi = ImageScrubber.scrub(JPEG, cat(SOI, TestImages.JFIF, SOF0, SOS, SCAN));
        assertThat(noEoi).isEqualTo(TestImages.jpeg()); // 끝 표시를 붙여 준다
        byte[] fillAtEnd = ImageScrubber.scrub(JPEG, cat(SOI, TestImages.JFIF, SOF0, SOS, SCAN, fill));
        assertThat(fillAtEnd).isEqualTo(TestImages.jpeg());
    }

    @Test
    void jpeg_색정보와_Adobe는_남기고_확대그림과_여러장_묶음은_버린다() {
        byte[] icc = seg(0xE2, cat(ascii("ICC_PROFILE\0"), hex(1, 1, 9, 9)));
        byte[] adobe = seg(0xEE, cat(ascii("Adobe"), hex(0, 100, 0, 0, 0, 0, 1)));
        byte[] mpf = seg(0xE2, cat(ascii("MPF\0"), ascii(GPS)));
        byte[] jfxx = seg(0xE0, cat(ascii("JFXX\0"), ascii(GPS)));
        byte[] out = ImageScrubber.scrub(JPEG, cat(SOI, TestImages.JFIF, jfxx, icc, mpf, adobe, SOF0, SOS, SCAN, EOI));
        assertThat(out).isEqualTo(cat(SOI, TestImages.JFIF, icc, adobe, SOF0, SOS, SCAN, EOI));
    }

    @Test
    @Timeout(20)
    void jpeg_길이가_거짓이거나_조각이_아주_많아도_멈추거나_500이_나지_않는다() {
        byte[] zero = cat(SOI, hex(0xFF, 0xFE, 0, 0), SOF0, SOS, SCAN, EOI);
        byte[] one = cat(SOI, hex(0xFF, 0xFE, 0, 1), SOF0, SOS, SCAN, EOI);
        byte[] huge = cat(SOI, hex(0xFF, 0xE1, 0xFF, 0xFF), ascii("Exif\0\0" + GPS), SOF0, SOS, SCAN, EOI);
        byte[] cut = cat(SOI, TestImages.JFIF, hex(0xFF, 0xC0, 0x00));
        for (byte[] b : new byte[][] {zero, one, huge, cut}) {
            assertThatThrownBy(() -> ImageScrubber.scrub(JPEG, b)).isInstanceOf(IllegalArgumentException.class);
        }
        ByteArrayOutputStream many = new ByteArrayOutputStream();
        many.writeBytes(SOI);
        many.writeBytes(SOF0);
        for (int i = 0; i < 1_000_000; i++) {
            many.writeBytes(hex(0xFF, 0xFE, 0, 2)); // 길이 2(내용 없음) 조각 백만 개
        }
        many.writeBytes(SOS);
        many.writeBytes(SCAN);
        many.writeBytes(EOI);
        assertThat(ImageScrubber.scrub(JPEG, many.toByteArray())).isEqualTo(cat(SOI, SOF0, SOS, SCAN, EOI));
    }

    @Test
    void jpeg_그림_구조가_없으면_거부한다() {
        assertThatThrownBy(() -> ImageScrubber.scrub(JPEG, hex(0xFF, 0xD8, 0xFF, 0xE0, 1, 2, 3, 4))).isInstanceOf(IllegalArgumentException.class);
        assertThatThrownBy(() -> ImageScrubber.scrub(JPEG, cat(SOI, TestImages.JFIF, EOI))).isInstanceOf(IllegalArgumentException.class);
        assertThatThrownBy(() -> ImageScrubber.scrub(JPEG, cat(SOI, ascii("garbage")))).isInstanceOf(IllegalArgumentException.class);
    }

    // ── PNG ──

    @Test
    void png_위치_글자_XMP가_사라지고_그림은_그대로다() {
        for (boolean before : new boolean[] {true, false}) {
            byte[] out = ImageScrubber.scrub(PNG, TestImages.pngWithGps(0, before));
            위치_흔적이_없다(out);
            assertThat(out).isEqualTo(TestImages.png());
        }
    }

    @Test
    void png_회전_값은_남고_나머지는_사라진다() {
        for (boolean before : new boolean[] {true, false}) {
            byte[] out = ImageScrubber.scrub(PNG, TestImages.pngWithGps(8, before));
            위치_흔적이_없다(out);
            int at = indexOf(out, ascii("eXIf"));
            assertThat(at).isPositive();
            assertThat(ImageScrubber.orientation(out, at + 4, out.length)).isEqualTo(8);
            assertThat(indexOf(out, ascii("eXIf"))).isLessThan(indexOf(out, ascii("IDAT")));
            // 새로 쓴 eXIf 의 CRC 가 맞다 — 같은 조각을 만들어 비교
            assertThat(indexOf(out, TestImages.chunk("eXIf", cat(hex('M', 'M', 0, 42, 0, 0, 0, 8, 0, 1, 1, 0x12, 0, 3, 0, 0, 0, 1, 0, 8, 0, 0, 0, 0, 0, 0))))).isPositive();
        }
    }

    @Test
    void png_끝_조각_뒤에_붙은_자료는_버린다() {
        byte[] out = ImageScrubber.scrub(PNG, cat(TestImages.png(), TestImages.pngWithGps(6, true), ascii("ftyp" + GPS)));
        위치_흔적이_없다(out);
        assertThat(out).isEqualTo(TestImages.png());
    }

    @Test
    void png_길이가_거짓이거나_끝이_없으면_거부한다() {
        byte[] lie = cat(TestImages.PNG_SIG, TestImages.IHDR, hex(0x7F, 0xFF, 0xFF, 0xFF), ascii("tEXt"), ascii(GPS));
        byte[] noEnd = cat(TestImages.PNG_SIG, TestImages.IHDR, TestImages.IDAT);
        byte[] noHdr = cat(TestImages.PNG_SIG, TestImages.IDAT, TestImages.IEND);
        for (byte[] b : new byte[][] {lie, noEnd, noHdr, TestImages.PNG_SIG, cat(TestImages.PNG_SIG, hex(1, 2, 3))}) {
            assertThatThrownBy(() -> ImageScrubber.scrub(PNG, b)).isInstanceOf(IllegalArgumentException.class);
        }
    }

    // ── WebP ──

    @Test
    void webp_위치와_XMP가_사라지고_그림은_그대로이며_길이와_표시_비트가_맞다() {
        byte[] out = ImageScrubber.scrub(WEBP, TestImages.webpWithGps(0));
        위치_흔적이_없다(out);
        assertThat(text(out)).doesNotContain("EXIF").doesNotContain("XMP ");
        assertThat(out[20] & 0x0C).isZero(); // VP8X 의 Exif · XMP 비트
        assertThat(riffSizeOk(out)).isTrue();
        assertThat(indexOf(out, TestImages.VP8_1X1)).isPositive();
    }

    @Test
    void webp_회전_값은_남고_표시_비트와_전체_길이가_맞다() {
        byte[] out = ImageScrubber.scrub(WEBP, TestImages.webpWithGps(6));
        위치_흔적이_없다(out);
        int at = indexOf(out, ascii("EXIF"));
        assertThat(at).isPositive();
        assertThat(ImageScrubber.orientation(out, at + 8, out.length)).isEqualTo(6);
        assertThat(out[20] & 0x08).isEqualTo(0x08);
        assertThat(out[20] & 0x04).isZero();
        assertThat(riffSizeOk(out)).isTrue();
    }

    @Test
    void webp_평범한_사진은_그대로이고_뒤에_붙은_자료는_버린다() {
        assertThat(ImageScrubber.scrub(WEBP, TestImages.webp())).isEqualTo(TestImages.webp());
        byte[] out = ImageScrubber.scrub(WEBP, cat(TestImages.webp(), ascii("ftyp" + GPS), TestImages.webpWithGps(6)));
        위치_흔적이_없다(out);
        assertThat(out).isEqualTo(TestImages.webp());
    }

    @Test
    void webp_길이가_거짓이면_거부한다() {
        byte[] lie = cat(ascii("RIFF"), hex(0xFF, 0xFF, 0xFF, 0x7F), ascii("WEBPVP8 "), hex(4, 0, 0, 0, 1, 2, 3, 4));
        byte[] chunkLie = cat(ascii("RIFF"), hex(20, 0, 0, 0), ascii("WEBPVP8 "), hex(0xFF, 0xFF, 0, 0, 1, 2, 3, 4));
        byte[] noImage = TestImages.riff(TestImages.wchunk("EXIF", ascii(GPS)));
        for (byte[] b : new byte[][] {lie, chunkLie, noImage}) {
            assertThatThrownBy(() -> ImageScrubber.scrub(WEBP, b)).isInstanceOf(IllegalArgumentException.class);
        }
    }

    @Test
    void webp_움직이는_사진의_프레임_안쪽_EXIF와_XMP도_사라진다() {
        byte[] out = ImageScrubber.scrub(WEBP, TestImages.animatedWebp(2, true));
        위치_흔적이_없다(out);
        assertThat(text(out)).doesNotContain("EXIF").doesNotContain("XMP ");
        assertThat(riffSizeOk(out)).isTrue();
        assertThat(out).isEqualTo(TestImages.animatedWebp(2, false)); // 프레임 머리 · 알파 · 그림 조각은 그대로, 길이는 맞춰짐
    }

    @Test
    void webp_정상_움직이는_사진은_프레임_수와_그림_바이트가_그대로다() {
        byte[] src = TestImages.animatedWebp(3, false);
        byte[] out = ImageScrubber.scrub(WEBP, src);
        assertThat(out).isEqualTo(src);
        assertThat(text(out).split("ANMF", -1)).hasSize(4);
        for (int i = 0; i < 3; i++) {
            assertThat(indexOf(out, cat(ascii("VP8 "), hex(5, 0, 0, 0, 1, 2, 3, 4, 5 + i, 0)))).isPositive();
        }
    }

    @Test
    void webp_프레임_안쪽_길이가_거짓이면_거부한다() {
        byte[] head = hex(0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 100, 0, 0, 0, 0, 0);
        byte[] lie = cat(head, ascii("VP8 "), hex(0xFF, 0xFF, 0, 0, 1, 2, 3, 4));
        byte[] shortFrame = TestImages.wchunk("ANMF", hex(1, 2, 3));
        byte[] noPicture = TestImages.wchunk("ANMF", cat(head, TestImages.wchunk("EXIF", ascii(GPS))));
        for (byte[] frame : new byte[][] {TestImages.wchunk("ANMF", lie), shortFrame, noPicture}) {
            byte[] b = TestImages.riff(cat(TestImages.wchunk("VP8X", hex(0x02, 0, 0, 0, 0, 0, 0, 0, 0, 0)), frame));
            assertThatThrownBy(() -> ImageScrubber.scrub(WEBP, b)).isInstanceOf(IllegalArgumentException.class);
        }
    }

    private static boolean riffSizeOk(byte[] b) {
        long size = (b[4] & 0xFFL) | ((b[5] & 0xFFL) << 8) | ((b[6] & 0xFFL) << 16) | ((b[7] & 0xFFL) << 24);
        return size + 8 == b.length;
    }

    // ── 아무 입력에도 오류 종류가 하나 ──

    @Test
    @Timeout(60)
    void 잘리거나_망가진_입력도_받거나_IllegalArgument로만_거부한다() {
        Random rnd = new Random(1220);
        Object[][] cases = {
                {JPEG, TestImages.jpegWithGps(6)}, {PNG, TestImages.pngWithGps(6, true)}, {WEBP, TestImages.webpWithGps(6)}};
        for (Object[] c : cases) {
            ImageRules.Type t = (ImageRules.Type) c[0];
            byte[] src = (byte[]) c[1];
            for (int i = 0; i < 3000; i++) {
                byte[] m = src.clone();
                boolean cut = i % 3 == 0;
                if (cut) {
                    m = java.util.Arrays.copyOf(m, rnd.nextInt(m.length + 1));
                } else {
                    for (int k = 0; k < 1 + rnd.nextInt(4); k++) {
                        m[rnd.nextInt(m.length)] = (byte) rnd.nextInt(256);
                    }
                }
                try {
                    byte[] out = ImageScrubber.scrub(t, m);
                    if (cut) { // 잘린 파일은 받더라도 위치가 남지 않는다
                        assertThat(text(out)).as(t + " " + i).doesNotContain(GPS).doesNotContain("PhoneModelX");
                    }
                } catch (IllegalArgumentException expected) {
                    // 거부 — 컨트롤러가 400 으로 답한다
                }
            }
        }
    }

    @Test
    void jpeg_Exif_속_바이트를_어떻게_망가뜨려도_받으면_위치는_남지_않는다() {
        Random rnd = new Random(37);
        byte[] src = TestImages.jpegWithGps(6);
        int from = indexOf(src, ascii("Exif\0\0")) + 6;
        int to = from + TestImages.tiff(6, false).length;
        for (int i = 0; i < 3000; i++) {
            byte[] m = src.clone();
            for (int k = 0; k < 1 + rnd.nextInt(6); k++) {
                m[from + rnd.nextInt(to - from)] = (byte) rnd.nextInt(256);
            }
            byte[] out = ImageScrubber.scrub(JPEG, m);
            assertThat(text(out)).doesNotContain(GPS).doesNotContain("PhoneModelX");
        }
    }
}
