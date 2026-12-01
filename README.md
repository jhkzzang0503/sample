# 게시판 데모 — 사람은 AI하고만 일한다

개발만이 아니라 **이슈 · 일정 · 진척 · 형상관리 · 기록**까지 AI에게 맡기는 방식을 보여 주는 시연용 레포다.
코드는 일부러 작다(글 목록 · 쓰기 · 삭제). 기능은 시연 중에 AI가 이슈로 받아 추가한다.

## 구성

| 폴더 | 내용 |
|---|---|
| `backend/` | Spring Boot 3.3 · Java 21 · H2 메모리 DB · `/api/posts` |
| `frontend/` | React 19 · Vite · `/api` 는 8080으로 프록시 |
| `AGENTS.md` | AI 작업 규칙 (어떤 AI 도구든 같음) |
| `.github/` | 이슈 · PR 템플릿 |
| `scripts/` | 검사 · 작업 시작 · PR · 릴리스 · 시연 되돌리기 (준비 중) |
| `docs/` | AI 작업 지침 · 보안 개발 지침 (준비 중) |

## 실행

```bash
cd backend && ./gradlew bootRun          # http://localhost:8080/api/posts
cd frontend && npm install && npm run dev  # http://localhost:5173
```

빌드: `cd backend && ./gradlew build` · `cd frontend && npm run build`
라이브러리를 한 번 받은 뒤에는 `./gradlew --offline build` 로 다시 받지 않는다.
