package demo.board;

import jakarta.servlet.FilterChain;
import jakarta.servlet.ReadListener;
import jakarta.servlet.ServletException;
import jakarta.servlet.ServletInputStream;
import jakarta.servlet.http.HttpServletRequest;
import jakarta.servlet.http.HttpServletRequestWrapper;
import jakarta.servlet.http.HttpServletResponse;
import java.io.BufferedReader;
import java.io.ByteArrayInputStream;
import java.io.IOException;
import java.io.InputStream;
import java.io.InputStreamReader;
import java.nio.charset.Charset;
import java.nio.charset.StandardCharsets;
import java.util.Arrays;
import java.util.Set;
import org.springframework.boot.autoconfigure.condition.ConditionalOnWebApplication;
import org.springframework.core.Ordered;
import org.springframework.http.MediaType;
import org.springframework.stereotype.Component;
import org.springframework.web.filter.OncePerRequestFilter;

/**
 * 요청 본문의 크기 한도 (#1285). 사진 올리기 밖의 요청은 본문을 {@link #MAX_BYTES} 까지만 받는다 — 로그인 전에도 받는 가입 · 로그인에
 * 아주 큰 본문을 보내 서버가 다 읽게 만들지 못한다. 한도를 넘으면 다 읽지 않고 413 으로 답한다.
 * - 길이를 알린 요청(Content-Length): 그 값이 한도를 넘으면 본문을 읽지 않고 거절한다.
 * - 길이를 알리지 않은 요청(나눠 보내기): 한도보다 1바이트 많은 데까지만 읽어 보고, 넘으면 거절 · 안 넘으면 읽은 것을 그대로 넘긴다.
 * 사진 올리기(POST /api/uploads — 방식과 주소가 정확히 맞을 때만)는 제 한도(한 장 5MB · 요청 6MB)를 그대로 쓴다.
 * 본문을 읽는 다른 필터 · 보안 필터보다 먼저 돈다 — 로그인 여부와 상관없이 같은 답이고, 보안 필터가 붙이는 머리글은 여기서 직접 붙인다. 가장 긴 글(4000자)은 글자마다 유니코드 표기로 풀어 보내도 약 50KB 다.
 */
@Component
@ConditionalOnWebApplication(type = ConditionalOnWebApplication.Type.SERVLET)
public class BodyLimitFilter extends OncePerRequestFilter implements Ordered {

    public static final int MAX_BYTES = 128 * 1024;
    public static final String TOO_LARGE = "요청이 너무 큽니다";
    static final String UPLOAD_PATH = "/api/uploads";
    private static final Set<String> NO_BODY = Set.of("GET", "HEAD", "OPTIONS", "TRACE");

    @Override
    public int getOrder() {
        // 폼 형식 본문을 미리 읽는 틀의 필터(FormContentFilter -9900)보다 앞 — 그 뒤에 두면 폼 형식의 PUT · PATCH · DELETE 는 이 한도에 닿기 전에 다 읽힌다.
        // 문자 인코딩 필터(맨 앞)보다는 뒤라 본문의 글자 해석은 전과 같다. 세션 확인(-150) · 보안 필터 체인(-100)보다도 앞이다.
        return -10000;
    }

    private static boolean upload(HttpServletRequest request) {
        return "POST".equals(request.getMethod()) && UPLOAD_PATH.equals(request.getRequestURI());
    }

    @Override
    protected void doFilterInternal(HttpServletRequest request, HttpServletResponse response, FilterChain chain)
            throws ServletException, IOException {
        if (upload(request)) {
            chain.doFilter(request, response);
            return;
        }
        long declared = request.getContentLengthLong();
        if (declared > MAX_BYTES) {
            tooLarge(response);
            return;
        }
        if (declared >= 0 || NO_BODY.contains(request.getMethod())) {
            chain.doFilter(request, response); // 알린 길이보다 더 오는 본문은 서버가 받지 않는다
            return;
        }
        byte[] head = new byte[MAX_BYTES + 1];
        int got = 0;
        InputStream in = request.getInputStream();
        // 한도 + 1 바이트가 차면 바로 멈춘다 — 0바이트 읽기도 하지 않는다(서버가 다음 조각을 기다리며 멈출 수 있다)
        while (got < head.length) {
            int n = in.read(head, got, head.length - got);
            if (n < 0) {
                break;
            }
            got += n;
        }
        if (got > MAX_BYTES) {
            tooLarge(response);
            return;
        }
        chain.doFilter(new Buffered(request, Arrays.copyOf(head, got)), response);
    }

    private static void tooLarge(HttpServletResponse response) throws IOException {
        response.setStatus(HttpServletResponse.SC_REQUEST_ENTITY_TOO_LARGE);
        response.setHeader("Connection", "close"); // 남은 본문을 받지 않고 연결을 닫는다
        // 보안 필터 앞에서 답하므로 보통 답에 붙는 보안 머리글을 같은 값으로 붙인다
        response.setHeader("X-Content-Type-Options", "nosniff");
        response.setHeader("X-Frame-Options", "DENY");
        response.setHeader("X-XSS-Protection", "0");
        response.setHeader("Cache-Control", "no-cache, no-store, max-age=0, must-revalidate");
        response.setHeader("Pragma", "no-cache");
        response.setHeader("Expires", "0");
        response.setContentType(MediaType.APPLICATION_JSON_VALUE + ";charset=UTF-8");
        response.getWriter().write("{\"message\":\"" + TOO_LARGE + "\"}");
    }

    /** 미리 읽어 둔 본문을 다시 내주는 요청. */
    private static final class Buffered extends HttpServletRequestWrapper {
        private final byte[] body;

        Buffered(HttpServletRequest request, byte[] body) {
            super(request);
            this.body = body;
        }

        @Override
        public ServletInputStream getInputStream() {
            ByteArrayInputStream in = new ByteArrayInputStream(body);
            return new ServletInputStream() {
                @Override
                public int read() {
                    return in.read();
                }

                @Override
                public int read(byte[] b, int off, int len) {
                    return in.read(b, off, len);
                }

                @Override
                public boolean isFinished() {
                    return in.available() == 0;
                }

                @Override
                public boolean isReady() {
                    return true;
                }

                @Override
                public void setReadListener(ReadListener listener) {
                    throw new UnsupportedOperationException();
                }
            };
        }

        @Override
        public BufferedReader getReader() {
            String enc = getCharacterEncoding();
            Charset cs = enc != null ? Charset.forName(enc) : StandardCharsets.UTF_8;
            return new BufferedReader(new InputStreamReader(getInputStream(), cs));
        }
    }
}
