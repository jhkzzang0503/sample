package demo.board;

import java.util.Comparator;
import java.util.Map;
import java.util.UUID;
import org.slf4j.Logger;
import org.slf4j.LoggerFactory;
import org.springframework.http.HttpStatus;
import org.springframework.http.ResponseEntity;
import org.springframework.http.converter.HttpMessageNotReadableException;
import org.springframework.web.HttpMediaTypeNotSupportedException;
import org.springframework.web.HttpRequestMethodNotSupportedException;
import org.springframework.web.servlet.resource.NoResourceFoundException;
import org.springframework.validation.FieldError;
import org.springframework.web.bind.MethodArgumentNotValidException;
import org.springframework.web.bind.annotation.ExceptionHandler;
import org.springframework.web.bind.annotation.ResponseStatus;
import org.springframework.web.bind.annotation.RestControllerAdvice;
import org.springframework.web.method.annotation.MethodArgumentTypeMismatchException;
import org.springframework.web.server.ResponseStatusException;

/** 입력 검증 실패(400)에 안내 문구를 담아 돌려준다 (#133). */
@RestControllerAdvice
public class ApiExceptionHandler {

    private static final Logger LOG = LoggerFactory.getLogger(ApiExceptionHandler.class);

    @ExceptionHandler(MethodArgumentNotValidException.class)
    @ResponseStatus(HttpStatus.BAD_REQUEST)
    public Map<String, String> invalid(MethodArgumentNotValidException e) {
        // 같은 입력이면 늘 같은 문구가 나가게 순서를 정한다: 「입력하세요(빈 값)」 먼저, 그다음 항목 이름 · 문구 순
        String message = e.getBindingResult().getFieldErrors().stream()
                .sorted(Comparator.comparing((FieldError f) -> !"NotBlank".equals(f.getCode()))
                        .thenComparing(FieldError::getField)
                        .thenComparing(f -> String.valueOf(f.getDefaultMessage())))
                .map(FieldError::getDefaultMessage)
                .findFirst().orElse("입력값을 확인하세요");
        return Map.of("message", message);
    }

    @ExceptionHandler(HttpMessageNotReadableException.class)
    @ResponseStatus(HttpStatus.BAD_REQUEST)
    public Map<String, String> unreadable(HttpMessageNotReadableException e) {
        return Map.of("message", "요청 형식이 올바르지 않습니다");
    }

    /** 글 번호 · page · size 자리에 숫자가 아닌 값이나 범위를 넘는 값이 온 경우 (#572). */
    @ExceptionHandler(MethodArgumentTypeMismatchException.class)
    @ResponseStatus(HttpStatus.BAD_REQUEST)
    public Map<String, String> typeMismatch(MethodArgumentTypeMismatchException e) {
        return Map.of("message", "요청 값이 올바르지 않습니다");
    }

    /**
     * 코드에 적어 둔 문구(글이 없습니다 · page 범위 등)를 그대로 싣는다 (#577).
     * 서버 오류(5xx)이거나 문구가 비어 있으면 내용을 싣지 않고 상태 코드만 돌려준다.
     */
    @ExceptionHandler(ResponseStatusException.class)
    public ResponseEntity<Map<String, String>> status(ResponseStatusException e) {
        String reason = e.getReason();
        if (e.getStatusCode().is5xxServerError() || reason == null || reason.isBlank()) {
            return ResponseEntity.status(e.getStatusCode()).build();
        }
        return ResponseEntity.status(e.getStatusCode()).body(Map.of("message", reason));
    }

    /** 요청 본문 형식(Content-Type)이 JSON 이 아닐 때 (#1071). */
    @ExceptionHandler(HttpMediaTypeNotSupportedException.class)
    @ResponseStatus(HttpStatus.UNSUPPORTED_MEDIA_TYPE)
    public Map<String, String> mediaType(HttpMediaTypeNotSupportedException e) {
        return Map.of("message", "지원하지 않는 요청 형식입니다 (JSON 으로 보내세요)");
    }

    @ExceptionHandler(HttpRequestMethodNotSupportedException.class)
    @ResponseStatus(HttpStatus.METHOD_NOT_ALLOWED)
    public Map<String, String> method(HttpRequestMethodNotSupportedException e) {
        return Map.of("message", "지원하지 않는 요청 방식입니다");
    }

    @ExceptionHandler(NoResourceFoundException.class)
    @ResponseStatus(HttpStatus.NOT_FOUND)
    public Map<String, String> noResource(NoResourceFoundException e) {
        return Map.of("message", "없는 주소입니다");
    }

    /**
     * 예상하지 못한 오류 (SEC-015). 응답에는 고정 문구와 추적 번호만 싣고, 원인은 추적 번호와 함께 로그에만 남긴다.
     */
    @ExceptionHandler(Exception.class)
    public ResponseEntity<Map<String, String>> unexpected(Exception e) {
        String id = UUID.randomUUID().toString();
        LOG.error("처리하지 못한 오류 correlationId={}", id, e);
        return ResponseEntity.status(HttpStatus.INTERNAL_SERVER_ERROR)
                .body(Map.of("message", "서버에 문제가 생겼습니다. 잠시 뒤 다시 시도하세요", "correlationId", id));
    }
}
