package demo.board;

import java.util.Map;
import org.springframework.http.HttpStatus;
import org.springframework.http.ResponseEntity;
import org.springframework.validation.FieldError;
import org.springframework.web.bind.MethodArgumentNotValidException;
import org.springframework.web.bind.annotation.ExceptionHandler;
import org.springframework.web.bind.annotation.ResponseStatus;
import org.springframework.web.bind.annotation.RestControllerAdvice;
import org.springframework.web.server.ResponseStatusException;

/** 입력 검증 실패(400)에 안내 문구를 담아 돌려준다 (#133). */
@RestControllerAdvice
public class ApiExceptionHandler {

    @ExceptionHandler(MethodArgumentNotValidException.class)
    @ResponseStatus(HttpStatus.BAD_REQUEST)
    public Map<String, String> invalid(MethodArgumentNotValidException e) {
        FieldError fe = e.getBindingResult().getFieldError();
        String message = fe != null ? fe.getDefaultMessage() : "입력값을 확인하세요";
        return Map.of("message", message);
    }

    /** 컨트롤러가 던진 상태 코드 · 안내 문구를 그대로 본문에 담는다 (#351). */
    @ExceptionHandler(ResponseStatusException.class)
    public ResponseEntity<Map<String, String>> status(ResponseStatusException e) {
        String message = e.getReason() != null ? e.getReason() : "요청을 처리하지 못했습니다";
        return ResponseEntity.status(e.getStatusCode()).body(Map.of("message", message));
    }
}
