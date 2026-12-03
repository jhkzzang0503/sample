# 게시판 데모 — 사람은 AI하고만 일한다

## 이 레포의 목적

**AX Battery 의 형상관리 · AI 작업 방식을 GitHub 위에서 그대로 시험하는 샘플**이다.

| 구분 | 내용 |
|---|---|
| 구현한다 | 형상관리(브랜치 · 태그 · 릴리스) · GitHub 기능(이슈 · 보드 · 마일스톤 · 위키 · PR · Release) · 스크립트(`scripts/`) · AI 작업 규칙(`AGENTS.md` · `docs/ai-work-guide.md`) |
| 뺀다 | AX 고유 내용만 — 내부망 GitLab 주소 · 배포통제 · Nexus · 업무 도메인 |

### sample 과 sample2 의 역할

| 레포 | 역할 |
|---|---|
| **sample** (이 레포) | 시연 프로젝트(게시판 고도화)를 **먼저 처음부터 끝까지 리허설**하며 지침 · 스크립트를 다듬는 곳 |
| **sample2** | 리허설 결과를 받아 **시연 날 요청서 접수부터 시작**하는 시연용 레포 |

내부망 회신 반영 · 시연 준비(sample2) · 지침 변경을 운영까지 반영하는 방식은 `docs/ai-work-guide.md` 11장.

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

## Windows 에서 실행

스크립트(`scripts/*.sh`)는 **Git Bash 의 `bash`** 로 실행한다. PowerShell · cmd 에서 `bash` 가 WSL 로 잡히면 스크립트가 멈추고 안내한다. 셋 중 하나로 한다.

1. Git Bash 창에서 실행한다.
2. PowerShell · 처음 한 번 — Git 의 bash 를 사용자 PATH 맨 앞에 추가(이미 있으면 그대로). 새 창부터 적용된다.
   ```powershell
   $g = 'C:\Program Files\Git\bin'; $u = [Environment]::GetEnvironmentVariable('Path','User')
   if (($u -split ';') -notcontains $g) { [Environment]::SetEnvironmentVariable('Path', "$g;$u", 'User') }
   ```
   `Linux` 가 나오면 WSL 의 `bash` 가 시스템 PATH(`C:\Windows\System32`)에 있어 사용자 PATH 설정이 앞서지 못하는 PC다. 그때는 1 또는 3.
3. `scripts\sh <스크립트> [인자…]` — 레포의 `scripts/sh.cmd` 가 Git Bash 로 실행한다. 예) `scripts\sh scripts/check-mix.sh issue/3-title-limit 3`

JDK 21 · Node 22 를 설치하지 않은 PC 는 공유 폴더의 `tools.zip` 을 레포 최상위 `tools/` 에 풀어 두면 빌드 스크립트가 먼저 쓴다(`scripts/use-tools.sh` · git 에 올리지 않음).

## 브랜치

`prod`(운영 · `PROD-` 태그) · `qa`(검수 · `QAS-` 태그) · `dev`(개발). 이슈 브랜치 `issue/<번호>-<요약>` 은 `prod` 에서 만들고 같은 브랜치로 dev → qa → prod 에 PR 한다. 규칙은 위키 「정책 가이드」 · `docs/ai-work-guide.md`.
