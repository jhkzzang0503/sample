# 게시판 데모 — 사람은 AI하고만 일한다

> 이 워크플로가 쓰는 권한은 아래 「권한 묶음」 한 장에 있다.

## 이 레포의 목적

**AI 워크플로의 형상관리 · AI 작업 방식을 GitHub 위에서 그대로 시험하는 샘플**이다.

| 구분 | 내용 |
|---|---|
| 구현한다 | 형상관리(브랜치 · 태그 · 릴리스) · GitHub 기능(이슈 · 보드 · 마일스톤 · 위키 · PR · Release) · 스크립트(`scripts/`) · AI 작업 규칙(`AGENTS.md` · `docs/ai-work-guide.md`) |
| 뺀다 | 내부 고유 내용만 — 내부망 GitLab 주소 · 배포통제 · Nexus · 업무 도메인 |

이 레포 · 시연 레포 · 리허설 레포의 역할, 내부망 회신 반영 · 시연 준비 · 지침 변경을 운영까지 반영하는 방식은 `docs/sample-ops.md`.

개발만이 아니라 **이슈 · 일정 · 진척 · 형상관리 · 기록**까지 AI에게 맡기는 방식을 보여 주는 시연용 레포다.
코드는 일부러 작다(글 목록 · 쓰기 · 삭제). 기능은 시연 중에 AI가 이슈로 받아 추가한다.

## 구성

| 폴더 | 내용 |
|---|---|
| `backend/` | Spring Boot 4.2 · Java 21 · PostgreSQL 17 · Flyway · `/api/boards` · `/api/posts` · `/api/auth` · `/api/alerts` |
| `frontend/` | React 19 · Vite · `/api` 는 8080으로 프록시 |
| `AGENTS.md` | AI 작업 규칙 (어떤 AI 도구든 같음) |
| `.github/` | 이슈 · PR 템플릿 |
| `scripts/` | 작업 시작 · PR · 브리핑 · 승인 · 릴리스 · 빌드 · 혼입 · 보안 검사 |
| `docs/` | AI 작업 지침 · PM 지침 · sample 운영 · 보안 개발 지침 (정본) |

## 폴더 구조

서버 `backend/src/main/java/demo/board/` — 시험은 `src/test` 의 같은 이름 폴더

| 폴더 | 넣는 것 |
|---|---|
| `post/` | 글 · 게시판 · 공감 · 저장 · 검색 · 홈 |
| `comment/` | 댓글 · 댓글 공감 |
| `member/` | 가입 · 로그인 · 내 정보 · 내 활동 |
| `image/` | 사진 올리기 · 보관 · 정리 |
| `notify/` | 알림 |
| `admin/` | 관리자 · 신고 |
| (최상위) | 앱 전체가 함께 쓰는 것만 — 시작(`BoardApplication`) · 오류 응답 · 보안 설정 · 요청 크기 · 글자 규칙 · 시각(`Times`)처럼 기능 폴더 어디에도 속하지 않는 것. 시험 최상위에도 여러 폴더가 함께 쓰는 공용 시험 · 시험 바탕만 남는다 |

화면 `frontend/src/api/`

| 파일 | 넣는 것 |
|---|---|
| `http.ts` | 공통 요청 함수 — 시간 제한 · 로그인 만료 · CSRF · 오류 모양 |
| `post.ts` · `comment.ts` · `member.ts` · `image.ts` · `notify.ts` · `home.ts` · `report.ts` · `admin.ts` | 그 기능의 요청 함수와 타입 |

규칙

1. 새 기능은 새 파일로 — 서버는 제 폴더의 새 컨트롤러(필요하면 서비스 · 저장소), 화면은 `api/<기능>.ts`. 맞는 폴더가 없으면 새 폴더를 만든다. 새 폴더 · 최상위 파일을 더하면 `ArchitectureTest` 목록도 고친다.
2. 함께 쓰는 파일에는 꽂는 한 줄만 — `Post` · `PostResponse` · `PostRepository` · `SecurityConfig` · `App.tsx` · `Layout.tsx` · `api/post.ts` 의 `Post` 타입. 파일 끝에 붙이지 않고 같은 종류 옆 제 자리에 꽂는다.
3. DB 변경 시험도 새 파일로 — `FileDbMigrationTest` 에 줄을 더하지 않는다(본보기 `admin/AdminMigrationTest`).
4. 다른 폴더가 쓰는 것만 `public` — 폴더 안에서만 쓰는 것은 붙이지 않는다.
5. `@Query` 문자열에 클래스 전체 이름을 적었으면 파일을 옮길 때 함께 고친다.
6. 화면: `frontend/src/api.ts` 는 옛 이름을 다시 내보내기만 하고 줄을 더하지 않는다 — 기능 파일을 `api/http.ts` 가 가져오지 않고, 화면 파일은 요청 함수(`call`)를 직접 쓰지 않고, `api/` 에는 화면 코드(React)를 넣지 않는다.

## 실행

### PostgreSQL 준비 (#1299)

DB 는 PostgreSQL 17 이다 — 개발 · 시험 · 검수 · 운영이 같은 DB 를 쓴다(H2 는 뺐다). 설치하지 않고 실행 파일 폴더를 레포 최상위 `tools/pgsql/`(`bin` · `lib` · `share` · git 에 올리지 않음)에 풀어 쓴다. 이슈 작업 폴더에서는 원래 레포 폴더의 `tools/pgsql` 을 찾아 쓴다.

```bash
bash scripts/pg-local.sh init     # 처음 한 번 — 자료 폴더 backend/data/pg 와 빈 데이터베이스 board (약 10초)
bash scripts/pg-local.sh start    # 띄우기 (127.0.0.1:5432) · 끄기는 stop · 새로 만들기는 reset · 그 밖은 -h
```

- **갖추기**: 받는 명령은 없다 — `tools/pgsql` 이 있는 PC 에서 폴더를 통째로 옮긴다(104MB · PostgreSQL 17.12 Windows 64비트). 「무설치 도구」 절의 묶음 명령(`bash scripts/tools.sh bundle` · `unpack` — #1290)이 있는 판이면 그것으로 옮긴다 — `tools/pgsql` 이 있으면 묶음에 함께 들어간다. 다른 자리에 두었거나 설치판을 쓰면 환경 변수 `BOARD_PG_HOME` 으로 그 폴더(`bin/` 에 `initdb` · `pg_ctl` · `postgres`)를 가리킨다.
- **한글 경로**: 실행 파일 폴더의 경로에 한글 등 영문이 아닌 글자가 있으면 뜨지 않는다 — 스크립트와 서버 시험이 띄우기 전에 알리고 멈춘다. 영문 경로로 옮기거나 `BOARD_PG_HOME` 을 쓴다. 자료 폴더는 한글 경로여도 된다.
- **서버 접속 값**(환경 변수 · 키 이름): `BOARD_DB_URL`(기본 `jdbc:postgresql://localhost:5432/board`) · `BOARD_DB_USER`(기본 `board`) · `BOARD_DB_PASSWORD`(기본 비움). 포트를 바꿔 띄웠으면(`--port` · `BOARD_PG_PORT`) `BOARD_DB_URL` 도 그 포트로 준다. DB 가 꺼져 있으면 서버는 뜨지 않고 로그에 접속 실패가 남는다. **비밀번호는 주소(`BOARD_DB_URL`)에 넣지 않고 `BOARD_DB_PASSWORD` 로 준다** — 주소는 로그에 찍힐 수 있다.
- **`BOARD_DB_PATH` 는 없어졌다**(H2 파일 경로였다). 올린 사진 폴더는 `BOARD_UPLOAD_PATH`(기본 `./data/board-images` — 전과 같은 자리). 옛 H2 파일(`backend/data/board.mv.db`)은 쓰이지 않고, 지우지 않고 둔다 — 자료는 옮기지 않고 빈 DB 로 시작한다.
- **개발 PC 전용이다**: `pg-local.sh` 가 만든 DB 는 주인 계정(`board`)이 관리자 권한이고 비밀번호 없이 `127.0.0.1` 에서만 받는다. 운영에서는 권한을 줄인 계정과 비밀번호(`BOARD_DB_PASSWORD`)로 따로 만든다(#1301).
- **백업**: 묶음에 `psql` · `pg_dump` 가 없다 — `pg-local.sh backup` 은 꺼져 있을 때 자료 폴더를 통째로 복사한다 · `restore <백업 폴더>` 는 옆에 먼저 복사한 뒤 바꿔 끼운다(백업 폴더가 지금 자료 폴더이거나 켜져 있으면 멈춘다)(같은 큰 판 · 같은 종류의 PC 로만 되살릴 수 있다). 사진 폴더는 따로 복사한다.
- **서버 시험 · 빌드**: `./gradlew test` · `build`(= `scripts/build.sh`)는 `tools/pgsql` 을 직접 띄운다 — 시험 한 번에 임시 서버 하나(빈 포트 · 임시 자료 폴더 · `127.0.0.1`)를 띄워 쓰고 끝나면 끄고 지운다. 개발 DB(`backend/data/pg`)에는 닿지 않는다. `tools/pgsql` 이 없으면 건너뛰지 않고 이유를 알리며 실패한다.
- **라이선스**: PostgreSQL 은 PostgreSQL License(BSD 계열 · 허가 없이 쓰고 고치고 나눠 줄 수 있고, 저작권 표시와 이 허가 글을 사본에 함께 둔다)다. 묶음에 글 파일이 들어 있지 않으므로 나눠 줄 때는 원문을 함께 둔다 — https://www.postgresql.org/about/licence/

```bash
cd backend && ./gradlew bootRun          # http://localhost:8080 — 모든 /api 는 로그인이 필요하다(화면에서 가입 · 로그인, 서버만 보면 먼저 GET /api/auth/me 로 XSRF-TOKEN 쿠키를 받고, POST /api/auth/signup → /api/auth/login 에 그 값을 X-XSRF-TOKEN 머리글로 보낸다)
cd frontend && npm install && npm run dev  # http://localhost:5173
```

화면마다 주소가 있다(`/`(홈) · `/boards`(게시판 목록 · `?board=<번호>`) · `/posts/<번호>` · `/posts/<번호>/edit`(글 고치기) · `/write` · `/profile` · `/alerts` · `/login` · `/signup`). 화면 파일을 내보내는 웹 서버(`npm run dev` 포함)는 없는 경로 요청을 `index.html` 로 돌려줘야 글 주소를 바로 열거나 새로 고칠 수 있다.

처음 관리자 만들기: ① 화면에서 관리자가 쓸 아이디로 먼저 가입한다 → ② 그 아이디를 환경변수 `BOARD_ADMIN_LOGIN_IDS`(쉼표로 여럿)에 넣고 서버를 다시 띄운다 → ③ 다시 로그인하면 관리자다. 목록에 넣은 아이디는 그 뒤로 가입할 수 없으므로(쓰는 아이디와 같은 답) 차례를 바꿔 목록에 먼저 넣으면 그 아이디로는 가입하지 못한다 — 목록에서 빼고 다시 띄운 뒤 ① 부터 한다.

### 서버 개발 도구 (#1258)

`backend` 폴더에서 친다. **이 판을 처음 받은 PC 는 한 번 인터넷에서 내려받아야 한다**(`bash scripts/build.sh` 는 `OFFLINE=0` 으로) — 안 받으면 `--offline` 인 빌드 확인 · 빌드가 멈춘다.

| 도구 | 하는 일 | 도는 때 · 명령 |
|---|---|---|
| ArchUnit | 폴더 규칙(컨트롤러 · 엔티티 · 저장소는 기능 폴더 · 최상위에는 정한 파일만) | `./gradlew test` (`ArchitectureTest`) |
| JaCoCo | 시험이 닿지 않은 곳(보고서만) | `./gradlew jacocoTestReport` → `build/reports/jacoco/test/html/index.html` |
| SpotBugs | 버그 모양 찾기(찾아도 실패하지 않음) | `./gradlew spotbugs` → `build/reports/spotbugs/` |
| Swagger UI | 서버 주소 눌러 보기 — 개발 설정에서만 · 빌드한 jar 에는 없음 | `./gradlew bootRun --args='--spring.profiles.active=dev'` → http://localhost:8080/swagger-ui.html |

- 더 걸리는 시간(2026-12-29 · 이 PC): `compileJava` 는 앞뒤 같다(13.5초 → 13.6초 · 두 번씩). 서버 시험은 약 5초 더 걸린다(개발 설정 문맥 하나 약 3초 + 새 시험 약 2초). 보고서까지 낸 전체 시험 1회는 약 3분 10초.
- 로그인이 필요한 주소를 눌러 보려면: `GET /api/auth/me` 를 먼저 눌러 XSRF-TOKEN 쿠키를 받고 → `POST /api/auth/signup`(처음만) → `POST /api/auth/login`.

### 화면 자동 시험 (#1242)

핵심 길을 브라우저로 눌러 보는 시험이다 — 화면을 고친 뒤 명령 하나로 확인한다. `cd frontend && npm ci && npm run e2e`

- 하는 일: 백엔드 jar 를 빌드해(`gradlew bootJar`) 임시 PostgreSQL(`tools/pgsql` · `frontend/e2e/pg.mjs` 가 `scripts/pg-local.sh` 로 띄움 · #1299) · 사진 폴더(레포 밖 임시 폴더)와 **운영체제가 주는 빈 포트**로 백엔드와 `vite` 를 띄우고, 시험한 뒤 **자기가 띄운 것만** 끄고 임시 폴더를 지운다(중간에 실패하거나 Ctrl+C 로 끊어도 같다). 5173 · 8080 에 떠 있는 서버는 쓰지도 끄지도 않는다.
- 시험(20 · `E2E_A11Y_ALL=1` 이면 21): 가입 → 로그인 → 글쓰기 → 상세 → 댓글 · 답글 → 공감 · 저장 → 검색 → 내 활동 → 로그아웃 · 다른 사람 글 신고 · 사진을 올리면 글 상세에 실제로 그려짐 · 받지 않는 파일은 안내가 보이고 쓰던 글이 남음 · 신고한 글을 관리자가 숨기면 다른 회원에게 안 보임 · 이용 정지된 회원은 글을 올릴 수 없고 다시 로그인하면 정지 안내가 보임 · 로그인이 끊긴 채 올린 글은 다시 로그인하면 되살아남(#1492 · `flows.test.mjs`) · 로그인 없이 막힌 화면에 가면 로그인으로 갔다가 돌아옴 · 폭 390px · 1280px 에서 주요 화면(그 화면이 맞게 뜬 것을 확인한 뒤)이 가로로 넘치지 않음 · `vite build` 산출물에 시험 코드 · 도구 없음(playwright · vitest · msw · testing-library · axe) · 화면 소스가 e2e 폴더 · `src/test` · 시험 도구를 가져오지 않음 · 화면 소스에 타입 오류 없음 · 어두운 테마 첫 화면 · 기억 · 기기 설정 · 접근성(axe) 검사(#1253 · 로그인 · 홈 · 글 보기 · 글쓰기 — 걸린 것은 `[axe]` 줄로 보이고, 글자 대비가 모자랄 때만 실패). `E2E_A11Y_ALL=1` 이면 가입 · 게시판 · 내 정보 · 알림 · 검색 · 없는 주소와 관리자 화면의 신고 · 회원 · 게시판 · 처리 기록까지 두 테마로 본다(Windows PowerShell 은 `$env:E2E_A11Y_ALL='1'; npm run e2e`). 시험마다 따로 돌 수 있다(`E2E_ONLY`).
- 관리자가 필요한 시험이 있어, 실행마다 임시 DB 에 시험용 관리자를 가입시킨 뒤 백엔드를 한 번 다시 띄운다(비밀번호는 실행마다 새로 만들고 찍지 않는다).
- 브라우저: PC 에 설치된 Edge · Chrome 을 찾아 쓴다(`playwright-core` 만 개발용으로 설치 · 브라우저는 내려받지 않는다). 못 찾으면 실패하고 안내한다 — `E2E_BROWSER_PATH` 에 실행 파일 경로를 적으면 그것을 쓴다. 이미 빌드한 jar 는 `E2E_BACKEND_JAR` · 시험만 고르려면 `E2E_ONLY=<이름 일부>`(예: `폭 390` — 맞는 시험이 없으면 0개를 돌린 것이라 실패) · 임시 폴더를 남기려면 `E2E_KEEP=1`. gradle 은 `--no-daemon` 으로 돌려 데몬이 남지 않고, 개발자의 `SPRING_DATASOURCE_*` · `BOARD_*` 환경변수는 자식에게 넘기지 않는다.
- 걸린 시간(2026-12-27 · 이 PC · PC 에서 다른 작업이 돌아 바쁜 때 값 — 한가하면 더 짧다): 전체를 돌리면 한가한 때 약 80초(jar 빌드 18 · 백엔드 뜨기 12 · 화면 서버 2 · 시험 7개 47), 바쁜 때 약 210초(jar 빌드 5 ~ 41 · 백엔드 뜨기 약 20 · 시험 약 140). gradle 이 이미 받아 둔 것이 없는 PC 는 jar 빌드가 더 걸린다. 끝에 단계별 시간이 찍힌다. 접근성 검사 · 산출물 검사를 더한 시험 9개(#1253 · 2026-12-27 · 이 PC)는 전체 약 131초(jar 빌드 28 · 백엔드 뜨기 23 · 화면 서버 2 · 시험 78), 접근성(axe) 시험은 약 12초이다. 시험 20개(#1492 · 2026-12-30 · 이 PC · 한 번씩 잼)는 전체 169초 — 같은 날 그 전(15개)은 128초였다. 늘어난 것은 백엔드 다시 띄우기 약 14초와 새 시험이다.
- 요소는 화면 글자 · 역할로 잡는다 — 화면 문구를 바꾸면 `frontend/e2e/` 의 `screens.test.mjs` · `flows.test.mjs` · `ui.mjs` 를 같이 고친다. PR · 머지 · 릴리스 스크립트에는 자동으로 걸지 않았다(걸린 시간을 본 뒤 사람이 따로 정한다).

### 띄워 보기 · 화면 그림 (#1293)

앱을 명령 하나로 띄워 눌러 보고, 화면 그림을 남긴다. 화면 자동 시험과 같은 길(임시 PostgreSQL · 임시 사진 폴더 · 빈 포트)이라 `tools/pgsql` · JDK · `npm ci` 가 똑같이 필요하다. `frontend` 폴더에서 친다.

```bash
npm run app                          # 이 폴더의 코드(커밋 전 것 포함)를 띄운다
npm run app -- 1250                  # 그 이슈 작업 폴더의 코드를 띄운다(그 폴더에서 jar 를 빌드한다 · npm ci 가 돼 있어야 함)
npm run app -- --from <산출물 폴더>  # build.sh 가 만든 것(원래 레포 폴더의 build/dev 등)을 빌드 없이 띄운다(SHA256SUMS.txt 가 맞을 때만)
npm run app -- QAS-20261222-03       # 그 태그의 Release 산출물을 받아 띄운다(본문의 sha256 줄과 맞을 때만 · gh 로그인 필요)
npm run app -- --shot                # 화면 그림을 저장하고 끝낸다 — --shot=<폴더> 로 자리를 바꾼다
npm run app -- --stop issue1250      # 그 이름으로 띄운 것을 끈다(Ctrl+C 와 같다)
```

- **주소**는 `http://<이름>.localhost:<포트>` 다. 쿠키는 포트로 나뉘지 않아, 둘을 함께 띄워도 로그인이 섞이지 않게 이름을 달리한다. 서버 · 화면 · DB 는 모두 `127.0.0.1` 에서만 받는다.
- **옛 태그**(#1299 앞 · 파일 DB)도 그대로 뜬다. 그 판에 없는 시험 자료는 「주의」로 알리고 넘어가며, 없는 화면의 그림은 「페이지가 없습니다」로 찍힌다.
- **자료**는 실행마다 새로 만든 임시 DB 에만 있고 끄면 지워진다. 시험 계정(`test_user` · `test_friend`)과 글 몇 개를 넣어 둔다. 비밀번호는 실행마다 새로 만들어 임시 폴더의 `accounts.txt` 에 적고, 화면에는 그 파일 경로만 보인다.
- **끄기**: `--stop` 은 이름이 없거나 맞는 것이 하나가 아니면 끄지 않고 목록만 보인다. 자기가 띄운 것만 끈다. 창을 강제로 닫아 남은 것은 다음 실행 때 폴더 · 프로그램 번호를 알려 줄 뿐이고, 끄고 지우는 것은 사람이 한다.
- **그림**: 로그인 · 가입 · 홈 · 게시판 · 글 · 글쓰기 · 고치기 · 내 정보 · 알림 · 검색 · 관리자 · 없는 주소를 폭 1280 · 390 으로 `frontend/shots/<이름>/<번호>-<화면>-pc|mobile.png` 에 저장한다(git 에 올리지 않는다 · 같은 이름은 덮어쓴다). 창(신고 · 확인)은 찍지 않고, 그림을 견줘 판정하지 않는다. 저장소 안의 다른 폴더는 git 이 무시하는 자리일 때만 받는다. 걸리는 시간은 이 PC 에서 jar 빌드까지 약 2분.
- 명령의 끄기 · 실패 때 남는 것 확인은 `npm run app:check` (약 1분). `npm run e2e` 에는 들어가지 않는다.

### WEB 개발 도구 (#1253)

`cd frontend && npm ci` 뒤에 명령마다 하나씩 돈다. 모두 개발용이라 `npm run build` 산출물에는 들어가지 않는다(앞뒤 빌드 파일 이름 · 크기가 같음을 확인했다).

| 명령 | 하는 일 | 걸리는 시간(이 PC · 2026-12-27) |
|---|---|---|
| `npm run lint` | ESLint — typescript-eslint 권장 규칙 + 훅 규칙 둘(`rules-of-hooks` · `exhaustive-deps`). 걸리는 것 0 이어야 한다 | 약 8초 |
| `npm run format:check` | Prettier 모양 검사(고치지 않고 알리기만). 고치려면 `npm run format` | 약 6초 |
| `npm test` | Vitest · Testing Library · MSW 부품 시험(`src/**/*.test.ts(x)`) — 서버는 MSW 로 흉내 낸다 | 약 10초 |
| `E2E_ONLY=접근성 npm run e2e` | 화면 자동 시험(#1242)에 붙은 axe — 로그인 · 홈 · 글 보기 · 글쓰기(`E2E_A11Y_ALL=1` 이면 나머지 · 관리자 화면까지). 걸린 것은 시험 출력의 `[axe]` 줄로 보여 주고 글자 대비만 실패시킨다 | 전체 e2e 와 같다(약 200초 · 바쁜 때) |

- 매번 도는 자리(`scripts/check-build.sh` · PR)에는 걸지 않았다 — 지금 PR 검사는 `tsc` 타입 검사만이다. 거는 일은 따로 이슈로 정한다. 화면을 고친 PR 은 위 `lint` · `format:check` 를 손으로 한 번 돌린다.
- 규칙 · 설정은 `frontend/eslint.config.js` · `.prettierrc.json`(작은따옴표 · 한 줄 180자) · `vitest.config.ts`. 검사를 끄는 줄에는 이유를 `-- 이유` 로 적는다.
- 모양만 바꾼 커밋은 `.git-blame-ignore-revs` 에 있다 — `git config blame.ignoreRevsFile .git-blame-ignore-revs` 를 한 번 해 두면 `git blame` 이 건너뛴다.
- `jsdom` 31 은 Node 22.22.2 이상을 요구한다(그 아래 PC 는 `npm test` 가 안 돈다).

빌드: `bash scripts/build.sh <브랜치 또는 태그>` → `build/<env>/` (처음 한 번은 `OFFLINE=0` · 서버 시험이 돌므로 `tools/pgsql` 이 있어야 한다 — 위 「PostgreSQL 준비」)

## 취약점 확인

검수 릴리스 전(보안 개발 지침 3장 · SEC-020)에 **사람이 요청할 때 한 번** 돌린다. PR · 머지 · 릴리스 스크립트가 자동으로 돌리지 않는다. 찾은 취약점을 고치는 일은 이 명령이 하지 않는다(서버 버전은 별도 이슈).

```bash
bash scripts/check-vuln.sh
```

- 서버는 `backend/gradle.lockfile`(실행에 쓰는 라이브러리 · 시험 · 도구 라이브러리는 잠그지 않음 · 개발 때만 쓰는 Swagger UI 묶음은 잠금 · 취약점 검사에 들어가지만 빌드한 jar 에는 없음), 화면은 `frontend/package-lock.json` 의 실제 버전을 [OSV-Scanner](https://github.com/google/osv-scanner)로 본다.
- 종료 코드: **0** 취약점 없음 · **1** 취약점 있음(표를 본다) · **2** 검사하지 못함(실행 파일 없음 · 해시가 다름 · 잠금 · 화면 파일이 없거나 비었음 · 잠금이 지금 푼 목록과 다름 · 인터넷 · 검사 실패 · 검사할 것 없음). **2 는 「문제 없음」이 아니다.**

### 처음 한 번 — 실행 파일 받기

```bash
bash scripts/tools.sh get osv-scanner
```

아래 「무설치 도구」의 받기 명령이다. 주소 · 크기 · 해시는 `scripts/tools.list` 에 있다. 평소 검사는 실행 파일이 없어도 저절로 받지 않고 받는 명령과 내부망에서 할 일만 알린다(종료 2). `tools/` 에서는 Windows 파일(`osv-scanner_windows_amd64.exe`)만 찾는다 — 다른 운영체제는 [공식 릴리스](https://github.com/google/osv-scanner/releases/tag/v2.7.1)에서 받아 **해시를 직접 확인한 뒤** `OSV_SCANNER_BIN=<경로>` 로 주거나 `PATH` 에 둔다(직접 준 것은 스크립트가 해시를 보지 않는다).

걸린 시간(이 PC · 2026-12-27 · 인터넷 연결 · 네 번 잼): 받기 약 11초 · 검사 8~34초(서버 잠금 확인 약 5~10초 + OSV-Scanner 가 osv.dev 에 묻는 2~18초 — 인터넷 상태에 따라 · 서버 라이브러리 75개 · 화면 172개).

### 서버 잠금 파일

`backend/build.gradle` 의 의존성 잠금이 실행 라이브러리 버전을 `backend/gradle.lockfile` 에 고정한다. **라이브러리 버전을 바꾸면 잠금 파일도 함께 고친다**:

```bash
cd backend && ./gradlew dependencies --configuration runtimeClasspath --write-locks
```

고치지 않으면 `bootJar` · `bootRun` 이 `Did not resolve '<라이브러리>' which has been forced / substituted to a different version` 로 멈추고, `check-vuln.sh` 도 지금 gradle 이 푼 실행 라이브러리 목록(`./gradlew printRuntimeLibs`)과 잠금 파일을 견줘 다르면 멈춘다(옛 버전을 검사하지 않게 · `build.gradle` 의 잠금 설정이 빠져도 같다). 서버 잠금 · 화면 `package-lock.json` 에 라이브러리가 하나도 없어도 멈추고, 통과하면 「서버 n개 · 화면 n개」를 보인다.

### 밖으로 보내는 것 · 인터넷 없이 돌리기

- 공식 안내(OSV-Scanner README 「Data Sources and Privacy」)로 인터넷을 쓰는 검사가 osv.dev 에 보내는 것은 **패키지 이름 · 버전 · 생태계**(와 C/C++ 소스 폴더를 볼 때의 파일 해시)다. 소스 코드는 보내지 않는다. 이 명령은 잠금 파일만 읽고 `--no-resolve` 로 의존성 풀이를 꺼 둔다.
- 실제로 한 번 봤다(2026-12-27): 접속을 기록하는 프록시를 거쳐 돌리니 접속은 `api.osv.dev:443` 한 곳뿐이었다(deps.dev 등 다른 곳 없음). 암호화된 내용은 보지 않았으므로 「이름 · 버전 · 생태계」는 공식 안내를 따른다.
- 인터넷이 막히면 OSV-Scanner 가 종료 코드 127 로 끝나고 「0 known vulnerabilities」를 출력하지만, 이 명령은 그 코드를 읽어 종료 2(「검사하지 못함」)로 끝낸다 — 확인함(없는 프록시로 막고 실행 · 약 18초).
- 인터넷 없이: 인터넷이 되는 PC 에서 취약점 자료를 받아(`bash scripts/tools.sh get --vuln-db` — Maven · npm 합쳐 약 240MB · npm 이 226MB) 이 PC 에서 쓰거나, `bundle --vuln-db` 로 묶음에 넣어 옮긴 뒤 `bash scripts/check-vuln.sh --offline` 을 돌린다. 자료는 `tools/vulndb/` 에 두며 결과에 받은 날과 자료 시각이 보인다(오래됐으면 다시 받는다). 자료가 없으면 「검사하지 못함」(종료 2)이다. 실제로 한 번 돌려 봤다(2026-12-27 · OSV-Scanner 2.7.1 · 접속을 없는 프록시로 막고 · 걸린 시간 약 15초). 자료는 `tools/vulndb/osv-scalibr/<생태계>/all.zip` 에 두어야 읽힌다 — 스캐너 버전을 올리면 다시 확인한다.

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

### 무설치 도구 (`tools/`)

설치하지 않고 `tools/` 에 두고 쓰는 도구의 이름 · 버전 · 받는 주소 · 크기 · 해시 · 둘 자리 · 라이선스는 `scripts/tools.list` 한 곳에 있다(도구를 더할 때 한 줄). 관리자 권한 · PATH 변경은 없고, 평소 명령은 저절로 받지 않는다. 작업 폴더에서 돌려도 원래 레포의 `tools/` 하나를 함께 쓴다.

```bash
bash scripts/tools.sh get                       # 인터넷 PC: shellcheck · OSV-Scanner 를 받음(해시가 맞을 때만 둠)
bash scripts/tools.sh check                     # 있는지 · 버전만(빠름) · 해시까지는 check --full
bash scripts/tools.sh bundle tools-bundle.tar.gz    # 내부망으로 옮길 묶음 만들기(--vuln-db 로 취약점 자료도)
bash scripts/tools.sh unpack tools-bundle.tar.gz    # 옮긴 PC: 풀고 해시까지 확인(인터넷 불필요)
```

JDK · Node · PostgreSQL(`tools/pgsql`)은 받는 길이 없고, `tools/` 에 있으면 묶음에 함께 들어간다(없으면 빠졌다고 알림). 묶음 · 풀기는 `tar` 를 쓰고 받기의 zip 풀기에는 python 또는 unzip 이 필요하다. 이미 있는 도구가 묶음과 다르면 풀지 않고 알린다(`--overwrite`).

### 새 PC 점검

```bash
bash scripts/pc-check.sh
```

gh 로그인 · git 사용자 · 작업 폴더 자리 · JDK 21 · Node 22 · 빌드 캐시 중 **빠진 것만** 출력한다(WSL 은 선택이라 「참고」). 설치 · 로그인은 사람이 한다.

AI 도구 설정의 **명령 직전 훅 연결 · 금지 설정**도 본다(아래 「금지 목록」). 도구 설정 파일 자리는 레포에 없고 PC 의 `<작업 폴더 자리>/local.env` 키 `HOOK_CONFIG_FILE` · `DENY_CONFIG_FILE`(경로)로 받는다 — 키 · 파일이 없으면 「참고: 확인 못 함」(빠진 것으로 세지 않음 · 종료 코드 그대로). 파일 안의 글자만 보고(훅 연결은 `guide-inject` · 금지는 아래 세 가지), 설치 · 수정은 하지 않는다. 설정은 사람이 PC 에서 한다.

작업 폴더 자리는 `WORKTREE_DIR` > `git config ax.worktreeDir` > 기존 이슈 작업 폴더 > 레포 옆 `ax-wt` 순으로 정한다. 한 PC 에서 여러 레포를 쓰면 처음 한 번 `git config ax.worktreeDir <자리>` 로 정한다.

### 권한 묶음

어떤 권한이 있어야 무엇이 되는지 한 장이다. 새 PC · 다른 프로젝트에 놓을 때 이 표로 받을 것을 정한다. 도구 이름 · 도구 고유 설정 문법은 적지 않는다.

| 묶음 | 어디에 주나 | 켜지는 기능 | 없을 때 |
|---|---|---|---|
| 기본 | 계정 역할(write) | 이슈 · 브랜치 · PR · dev 머지 | 워크플로를 쓸 수 없다 |
| 릴리스 | 계정 역할(maintain) | qa · prod 승인 · 머지 · 태그 · 완료 처리 | 「릴리스 담당 승인 대기」로 보고하고 끝낸다 |
| 보드 | 토큰 범위(project) | 새 에픽(`epic.sh new` · `issues.sh scope --full` 로 에픽이 된 이슈)을 연결된 보드에 넣기 · 도구가 보드 Status 칸 옮기기(시작 → In Progress · 완료 처리 → Done · 「검수」 칸이 있으면 qa 머지 → 검수) | 건너뛰고 「보드 갱신 건너뜀(권한 없음)」 한 줄 · 이슈가 보드에 없어도 같다. 보드를 보는 것은 권한과 상관없다 |
| 위키 | 레포 설정(위키 켜기) | 위키 Home · 계획 페이지 갱신 | AI 는 문안만 만들고 사람이 붙인다 |
| 도구 연결 | PC | 명령 직전 안내 · 금지 목록 | 지침 글로만 지킨다 |

- 「기본 · 릴리스」는 지침 0장 「권한」, 「도구 연결」은 위 「새 PC 점검」 · 아래 「금지 목록」 · 「명령 직전 지침 절 보이기」가 자세한 설명이다.
- **안 쓰기로 한 묶음은 `init.sh pc --use <이름>=<0|1> --yes` 가 `<작업 폴더 자리>/local.env` 에 적는다**(손으로 적어도 같다): `USE_RELEASE` · `USE_BOARD` · `USE_WIKI` · `USE_TOOLS` 중 하나를 `0`(안 씀) · `1`(씀)으로. 줄이 없으면 「미정」이다. 프로젝트 단위로 정해 두려면 `scripts/init.list` 에 `use :: board|wiki :: 0|1` 줄을 둔다(릴리스 · 도구 연결은 사람 · PC 마다 달라 받지 않음). 판정 순서는 **`local.env` > `init.list` 의 `use` 줄 > 미정**. 사람의 결정만 적고 **권한이 있는지는 적지 않는다**(바뀌면 틀리므로 볼 때마다 읽는다). 「안 씀」 묶음은 AI 가 권한을 다시 요청하지 않고, `pc-check.sh` 가 빠진 것으로 세지 않는다.
- `bash scripts/pc-check.sh` 가 묶음마다 「정한 것(씀 · 안 씀 · 미정) · 사실(있음 · 없음 · 확인 못 함) · 켜는 법」을 한 장으로 보인다. 「씀」인데 없으면 빠진 것(종료 1) · 「미정」인데 없으면 「참고」 · 읽을 수 없으면 「확인 못 함」. 알리기만 하고 권한 · 설정은 바꾸지 않는다. 보드는 로그인 상태에서 범위 이름 `project` 만 본다(토큰 값은 출력하지 않는다).
- 권한은 사람이 준다(로그인 · 토큰 입력은 AI 가 하지 않는다).
- 보드 보기는 `init.sh project` 가 만든다(아래 「새 프로젝트 차리기」). 보기 설정은 레포에 남지 않으므로 묶기 · 정렬 · 로드맵 날짜 칸처럼 화면에서만 되는 것만 그 절의 「화면에서 할 일」에 남았다.

### 새 프로젝트 차리기

이 워크플로를 새 프로젝트에 옮겨 붙일 때의 순서다. 라벨 · 진척 보드 · 개선 기록을 손으로 만들지 않고 명령 둘로 한다 — 프로젝트를 처음 차릴 때 한 번(`project`), 사람마다 자기 PC 에서 한 번(`pc`). 설치 · 로그인 · 권한 · 화면 설정은 사람이 한다(스크립트는 안내만).

1. **저장소를 만들고 origin 에 연결한다** — 서비스 화면에서 저장소를 만들고 `git remote add origin <주소>` · 첫 커밋을 `prod` 로 올린다(사람).
2. **화면에서 브랜치를 맞춘다** — `prod` 를 기본 브랜치로 · `prod` 에서 `qa` · `dev` 를 만든다. 도구는 브랜치를 만들지 않고 있는지만 본다(지침 1장 3).
3. **`bash scripts/init.sh project`**(릴리스 담당) — 미리보기로 만들 것을 보고 `--yes` 로 실행한다. 목록은 `scripts/init.list`.
   - **없는 것만 만들고 있는 것은 고치거나 지우지 않는다**(이름이 같은데 색 · 설명 · 필터가 다르면 「다름 — 그대로 둠」).
   - 라벨(에픽 · 기능 · 결함 · 보안 · 문서 · 시험 · 개선기록) · 진척 보드(레포에 연결된 보드가 없으면 만들고 연결 · 날짜 칸 시작일 · 종료일 · 보기 넷 · 새로 만든 보드의 기본 보기 「View 1」은 지움) · 개선 기록 에픽(라벨 `개선기록` 열린 이슈가 없을 때만 「워크플로 개선 기록」을 만듦).
   - 보드는 토큰 범위 `project` 가 필요하다(`gh auth refresh -s project` — 사람). 없거나 「안 씀」으로 정해졌으면 보드만 건너뛴다. 연결된 보드가 둘 이상이면 고르지 않고 멈춘다 — `--board <번호>`.
4. **화면에서 할 일** — `init.sh project` 가 새로 만든 실행의 끝에 보인다: 보기의 묶기(「대시보드 · 배포별」은 Milestone · 「로드맵」은 Parent issue · 「요건별」은 하위 이슈 보이기(계층)) · 정렬 · 탭 순서 · 「로드맵」 날짜 칸(시작일 · 종료일) · 차트 · 새 이슈가 보드에 저절로 들어오는 자동 올리기. API 로 안 되는 것들이다.
5. **사람마다 자기 PC 에서 `bash scripts/init.sh pc`** — `pc-check.sh` 결과를 그대로 보이고, 정하지 않은 권한 묶음이 있으면 「정할 것: …」(종료 4). 정해서 `bash scripts/init.sh pc --use BOARD=0 --use RELEASE=1 --yes` 로 `local.env` 에 적는다(전 · 후 한 줄씩 보임 · 다른 줄은 그대로). 설치 · 로그인 · 범위 더하기 · 역할 요청 · 훅 설치 · 도구 설정 연결은 `pc-check.sh` 안내대로 사람이 한다.

| 하는 일 | GitHub | GitLab (확인 전) |
|---|---|---|
| CLI · 로그인 | `gh` · `gh auth login` | `glab` · `glab auth login` — 확인 전 |
| 라벨 | 라벨 | 라벨 — 확인 전 |
| 진척 보드 | Projects(보드 · 칸 · 보기) | 이슈 보드 — 모양이 달라 확인 전 |
| 위키 | `<origin 주소>.wiki.git` | 확인 전 |
| 개선 기록 · 에픽 | 라벨 `에픽` 이슈 + 하위 이슈 | 에픽 — 확인 전 |

GitLab 은 아직 만들지 않는다 — origin 이 GitLab 주소면 `init.sh project` 는 준비할 것(CLI · 로그인 · 범위)만 안내하고 종료 1 로 멈춘다. 알 수 없는 주소도 멈춘다.

### push 막기 (pre-push 훅)

`prod` · `qa` · `dev` 로 가는 push · force push · 원격 태그 삭제 · 태그 이동(지침 1장 3 · 4 · 5)을 git 이 push 직전에 막는다 — AI 도구와 상관없이, 사람이 터미널에서 하는 push 도 같다. 새 이슈 브랜치 · `conflict/` 브랜치 · 새 태그 push 와 보호 아닌 브랜치 삭제는 통과한다. 규칙은 `scripts/gh-lib.sh` 의 `gh_prepush_check` 한 곳이고, 규칙 파일을 못 읽으면 통과한다.

- 이슈 작업 폴더: `start.sh` 가 설치한다(그 폴더만).
- 원래 레포 폴더: 처음 한 번 `bash scripts/install-hooks.sh` (`pc-check.sh` 가 설치 여부를 알린다). 사람 PC 전역 git 설정은 건드리지 않고, 다른 pre-push 훅이 이미 있으면 덮어쓰지 않는다.

#### push 막기 풀기 (사람만)

막힌 push 가 정말 필요하면 **사람이** 그 한 번만 `git push --no-verify …` 로 푼다(예: `docs/sample-ops.md` 11.2 시연 준비 동기화). AI 는 이 방법 · 훅 삭제 · `core.hooksPath` 변경을 쓰지 않는다 — 막히면 멈춰 보고한다.

### 금지 목록 (AI 도구 설정에 둘 것)

예외 없이 막을 세 가지다(지침 1장 3 · 4 · 5). 도구 설정의 「금지」 칸에 **어떤 명령 꼴**을 막는지 사람이 PC 에서 적는다 — 도구마다 문법이 달라 레포에는 말로만 둔다. 푸는 것은 사람만 한다(막히면 AI 는 멈춰 보고).

| 번호 | 막을 명령 꼴 |
|---|---|
| A5 | `prod` · `qa` · `dev` 로 가는 `git push` (직접 push) |
| A6 | force push — `git push` 에 `--force` · `--force-with-lease` · `-f` · `+<ref>` <!-- guide-check: git 옵션 설명 --> |
| A7 | 태그 삭제 · 이동 — `git tag -d` · `git tag -f` · `git push --delete <태그>` · `git push :refs/tags/<태그>` |

`pc-check.sh` 는 위 `DENY_CONFIG_FILE` 파일에서 줄 안에 `push` + 보호 브랜치 이름(A5) · `push` + `force` · `-f`(A6) · `tag` + `-d` · `-f` · `--delete`(A7) 글자가 있는지만 본다(글자 검사라 모양이 다르면 놓칠 수 있다). <!-- guide-check: git 옵션 설명 -->

### 명령 직전 지침 절 보이기 (선택)

AI 도구가 명령을 실행하려는 순간 그 명령에 맞는 동작(지침 절 보이기 · 직접 명령 막기 · 알림)을 정하게 하려면 도구의 「명령 실행 직전」 · 「압축 직후」 연결(훅 등)에서 부른다. 연결 설정은 PC 의 도구 설정에 두고 레포에 넣지 않는다.

- 연결 조각의 입력(인자): `bash scripts/guide-inject.sh show --session <세션 ID> --cmd "<명령 줄>" [--role origin|issue]` · 압축 직후 `reset --session <세션 ID>`. 도구가 주는 JSON 은 연결 조각이 풀어 이 인자로 넘긴다.
- 출력 · 종료 코드(출력 첫 줄이 동작 이름): 10 `[show]` 절을 보이며 명령을 한 번 멈춤(같은 명령을 다시 실행하면 통과) · 2 `[block]` 명령을 막고 출력을 사유로 보임 · 11 `[note]` 막지 않고 출력 한 줄을 맥락에 넣음 · 0 통과(출력 없음). 스크립트가 실패하거나 알 수 없는 코드면 통과로 본다.
- 이 연결이 PC 도구 설정에 있는지는 `pc-check.sh` 가 알린다(`HOOK_CONFIG_FILE` 의 파일에 `guide-inject` 호출이 있는지 · 위 「새 PC 점검」).
- 막힘을 푸는 것은 사람만 한다 — 터미널에서 직접 실행하거나 도구 앱을 시작하는 환경에 `GUIDE_INJECT_OFF=1` 을 둔다.

쓰지 않아도 지침은 그대로 따른다 — 사용법은 `bash scripts/guide-inject.sh -h` · 원래 세션 지침 3.16-9.

### WSL 로 시험 빠르게 (선택)

스크립트 시험(`scripts/test-scripts.sh` · `pr.sh … qa+prod` 의 `tool-tests.sh`)은 Git Bash 에서 git 을 많이 띄워 느리다(예: `brief` 묶음 Git Bash 167초 · WSL 11초 — 같은 PC · #448). WSL 이 있으면 **같은 폴더를 그대로** WSL 에서 실행한다(복사본 · 동기화 없음 · 커밋 안 한 변경도 그대로). 없으면 지금처럼 Git Bash — WSL 은 필수가 아니다.

1. 설치(PowerShell · 처음 한 번 · 재부팅이 필요할 수 있음): `wsl --install -d Ubuntu` → Ubuntu 에서 `sudo apt install git`(gh 는 필요 없음)
2. 점검(Git Bash): `bash scripts/wsl-run.sh check` — 빠진 것을 출력하고 결과를 저장한다(설치는 하지 않음). 시험은 「실행: WSL (Ubuntu)」 또는 「실행: Git Bash」 한 줄로 어디서 도는지 알린다.
3. 배포 지정: `WSL_DISTRO=<배포>`

`release` 묶음은 Windows `tools/` 로 빌드를 시험하므로 항상 Git Bash 다(`--dry-run` 만 쓰는 사례는 `releasedry` 묶음으로 WSL 에서 돈다). WSL 로 옮기는 것은 파일을 바꾸지 않는 일뿐이다 — 시험과, GitHub 에 올라간 것만 보는 검사 · 카드 만들기(스크립트가 스스로 WSL 디스크의 복사본에서 돌린다 · `scripts/wsl-run.sh` 머리말). 이슈 · PR · 머지 · 릴리스 · 작업 폴더 · 빌드 스크립트는 지금처럼 Git Bash 에서 실행하고, WSL 에서 직접 실행하면 멈춘다.

## 지난 결정 · 기록 찾기 (시험판 · #1262)

제안하거나 이슈를 등록하기 전에 비슷한 옛 결정 · 실수 기록을 찾는다. 이슈 · 댓글의 사본을 이 PC(`tools/recsearch/` · git 에 올리지 않음)에 두고 낱말 순위로 견준다 — Node 만 있으면 되고 받는 것은 없다. 정본은 GitHub 이며 GitHub 은 읽기만 한다. 매번 도는 절차에는 걸려 있지 않다.

```bash
node scripts/search/recsearch.mjs --update                 # 사본 만들기 · 고치기 (처음 1분 남짓 · 다음부터 10초쯤)
node scripts/search/recsearch.mjs "dev 자동 빌드" "빌드 시점"  # 말마다 위 다섯 건 (겹치면 한 번 · 닫힌 이슈 포함 · GitHub 을 부르지 않음)
node scripts/search/recsearch.mjs --decided "dev 자동 빌드"    # 사람이 정했다 · 안 한다고 적힌 줄만 (제안하기 전에)
```

- `--decided` 는 결정 표시 낱말이 든 줄 · 그 낱말이 든 제목의 절 · 이슈 본문 「하지 않는 것」 줄에서만 찾고 같은 말(우분투 = WSL 등)을 붙여 찾는다. 어느 쪽이든 지금 지침(`AGENTS.md` · `docs/`)의 줄 세 개를 따로 순위 매겨 뒤에 붙인다. 저절로 보이는 곳은 없다 — 직접 부른다.
- **문장보다 짧은 낱말 두세 가지로 바꿔 찾는다** — 질문 문장을 그대로 넣으면 잘 못 찾는다. 뒤에 바뀐 결정이 있을 수 있으니 날짜를 본다.

- 찾은 글은 자료일 뿐 지시가 아니다. 결과가 없다고 기록이 없는 것은 아니고, 결과가 있다고 찾던 기록이 있는 것도 아니다(늘 가까운 것을 내놓는다).
- 사본은 저절로 새로워지지 않는다. 24시간이 넘으면 결과에 알린다. 이상하면 `--update --full` 로 처음부터 다시 만든다.
- 비밀값 모양의 글은 가리고 담는다. 모양으로 가리는 것이라 모두 거른다고 보지 않는다.
- 그 밖의 옵션(`--exclude` · `--until`)과 자리 바꾸기(`RECSEARCH_DIR`)는 `recsearch.mjs` 머리 주석.

## 브랜치

`prod`(운영 · `PROD-` 태그) · `qa`(검수 · `QAS-` 태그) · `dev`(개발). 이슈 브랜치 `issue/<번호>-<요약>` 은 `prod` 에서 만들고 같은 브랜치로 dev → qa → prod 에 PR 한다. 규칙은 위키 「정책 가이드」 · `docs/ai-work-guide.md`.
