package demo.board;

import demo.board.image.ImageRules;
import jakarta.servlet.http.HttpServletRequest;
import java.util.Comparator;
import java.util.Map;
import java.util.UUID;
import org.apache.tomcat.util.http.InvalidParameterException;
import org.slf4j.Logger;
import org.slf4j.LoggerFactory;
import org.springframework.dao.PessimisticLockingFailureException;
import org.springframework.http.HttpStatus;
import org.springframework.http.ResponseEntity;
import org.springframework.http.converter.HttpMessageNotReadableException;
import org.springframework.security.access.AccessDeniedException;
import org.springframework.security.core.AuthenticationException;
import org.springframework.web.ErrorResponse;
import org.springframework.web.HttpMediaTypeNotSupportedException;
import org.springframework.web.HttpRequestMethodNotSupportedException;
import org.springframework.web.multipart.MaxUploadSizeExceededException;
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

    /** 잠금 충돌(409)의 문구. */
    public static final String COLLIDED = "다른 처리와 겹쳤어요. 다시 시도해 주세요";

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
     * 주소 · 폼의 값을 풀어 읽지 못한 경우 (#1252) — `%zz` 처럼 깨진 값은 서버 오류가 아니라 보낸 쪽 잘못이라 400 이다(오류 로그도 남기지 않는다).
     * 같은 예외가 「값이 너무 많다 · 너무 크다」(413)를 뜻할 때는 그 코드를 그대로 쓴다.
     */
    @ExceptionHandler(InvalidParameterException.class)
    public ResponseEntity<Map<String, String>> badParameter(InvalidParameterException e) {
        if (e.getErrorCode() == HttpStatus.PAYLOAD_TOO_LARGE.value()) {
            return ResponseEntity.status(HttpStatus.PAYLOAD_TOO_LARGE).body(Map.of("message", BodyLimitFilter.TOO_LARGE));
        }
        return ResponseEntity.badRequest().body(Map.of("message", "요청 값이 올바르지 않습니다"));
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

    /**
     * 잠금을 못 얻거나 교착으로 밀린 처리 (#1295) — 서버 오류가 아니라 「다시 해 보세요」다. 처리는 통째로 되돌아가 있다.
     * 모든 주소에 같다(관리자 주소에만 있던 것을 옮겼다). 잠금 실패 종류만 받는다 — 무결성 오류 · 질의 오류는 여기 오지 않는다.
     * 잠금을 오래 쥐는 문제가 이 답 뒤에 숨지 않게 경고 로그 한 줄을 남긴다(요청 방식 · 주소 · 예외 종류만 — 본문 · 주소의 값은 싣지 않는다).
     */
    @ExceptionHandler(PessimisticLockingFailureException.class)
    public ResponseEntity<Map<String, String>> collided(PessimisticLockingFailureException e, HttpServletRequest request) {
        LOG.warn("잠금 충돌로 409 — {} {} ({})", request.getMethod(), request.getRequestURI(), e.getClass().getSimpleName());
        return ResponseEntity.status(HttpStatus.CONFLICT).body(Map.of("message", COLLIDED));
    }

    /** 사진이 너무 큼 (#1118) — 서버 설정의 한도(한 장 5MB)를 넘은 요청. */
    @ExceptionHandler(MaxUploadSizeExceededException.class)
    @ResponseStatus(HttpStatus.PAYLOAD_TOO_LARGE)
    public Map<String, String> tooBig(MaxUploadSizeExceededException e) {
        return Map.of("message", ImageRules.TOO_BIG);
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

    /** 권한이 없을 때 — 500 이 아니라 403 (앞으로 권한 검사가 컨트롤러 안에서 던져도 같다). */
    @ExceptionHandler(AccessDeniedException.class)
    @ResponseStatus(HttpStatus.FORBIDDEN)
    public Map<String, String> denied(AccessDeniedException e) {
        return Map.of("message", "권한이 없습니다");
    }

    @ExceptionHandler(AuthenticationException.class)
    @ResponseStatus(HttpStatus.UNAUTHORIZED)
    public Map<String, String> unauthenticated(AuthenticationException e) {
        return Map.of("message", "로그인이 필요합니다");
    }

    /**
     * 예상하지 못한 오류 (SEC-015). 응답에는 고정 문구와 추적 번호만 싣고, 원인은 추적 번호와 함께 로그에만 남긴다.
     * 다만 틀이 정한 상태 코드를 가진 예외(406 · 필수 값 없음 등)는 그 코드를 그대로 쓴다 — 500 으로 바꾸지 않는다.
     */
    @ExceptionHandler(Exception.class)
    public ResponseEntity<Map<String, String>> unexpected(Exception e) {
        if (e instanceof ErrorResponse er && er.getStatusCode().is4xxClientError()) {
            return ResponseEntity.status(er.getStatusCode()).body(Map.of("message", "요청을 처리할 수 없습니다"));
        }
        String id = UUID.randomUUID().toString();
        LOG.error("처리하지 못한 오류 correlationId={}", id, e);
        return ResponseEntity.status(HttpStatus.INTERNAL_SERVER_ERROR)
                .body(Map.of("message", "서버에 문제가 생겼습니다. 잠시 뒤 다시 시도하세요", "correlationId", id));
    }
}
