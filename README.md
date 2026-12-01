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
| `scripts/` | 작업 시작 · PR · 브리핑 · 승인 · 릴리스 · 빌드 · 혼입 · 보안 검사 |
| `docs/` | AI 작업 지침 · 보안 개발 지침 (정본) |

## 실행

```bash
cd backend && ./gradlew bootRun          # http://localhost:8080/api/posts
cd frontend && npm install && npm run dev  # http://localhost:5173
```

빌드: `bash scripts/build.sh <브랜치 또는 태그>` → `build/<env>/` (처음 한 번은 `OFFLINE=0`)

산출물로 실행 (검수 · 운영 확인 — 위키 정책 4장 「반영」과 같음):

```bash
java -jar build/<env>/board-demo-backend.jar                       # http://localhost:8080/api/posts
mkdir -p /tmp/web && tar -xzf build/<env>/board-demo-frontend.tar.gz -C /tmp/web   # index.html · assets/ → 정적 서버로 열기
```

## 브랜치

`prod`(운영 · `PROD-` 태그) · `qa`(검수 · `QAS-` 태그) · `dev`(개발). 이슈 브랜치 `issue/<번호>-<요약>` 은 `prod` 에서 만들고 같은 브랜치로 dev → qa → prod 에 PR 한다. 규칙은 위키 「정책 가이드」 · `docs/ai-work-guide.md`.
