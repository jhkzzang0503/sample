# AI 작업 규칙 (레포 전체)

이 파일은 AI 도구가 이 레포에서 작업을 시작할 때 읽는 안내다. 어떤 AI 도구를 쓰든 같은 규칙이다.
이 파일을 자동으로 읽지 않는 도구를 쓴다면 작업을 시작할 때 「`AGENTS.md`를 읽고 따르라」고 먼저 지시한다.

## 처음 읽는 순서

| # | 파일 | 언제 읽나 |
|---|---|---|
| 1 | [`README.md`](README.md) | 처음 — 무엇을 하는 레포인가 · 실행 방법 |
| 2 | 이 파일 | 처음 — 작업 환경 · 일하는 규칙 · 무엇을 어디서 보나 |
| 3 | [`docs/ai-work-guide.md`](docs/ai-work-guide.md) (AI 작업 지침 · 규칙 원문) | 항상 — 형상관리 · 이슈 · 세션 · 일정 · 진척 · 기록 · 빌드 |
| 4 | [`docs/secure-coding.md`](docs/secure-coding.md) (보안 개발 지침) | 코드를 만들거나 고칠 때 항상 |
| 5 | [`docs/pm-guide.md`](docs/pm-guide.md) (PM 지침) | 「요청서 접수해」 · 「계획 세워」 · 「이번 주 시작해」 · 「주간보고 써」 등 PM 지시를 받았을 때 |
| 6 | [`docs/sample-ops.md`](docs/sample-ops.md) (sample 운영) | 내부망 회신 반영 · 레포 역할(이 레포 · 시연 레포 · 리허설 레포) · 시연 준비 · 지침 변경 반영 · 규칙은 레포에 · 개선 기록(#175) 때 |

사람용 설명은 GitHub 위키(정책 0~10장)다 — 지침과 다르면 지침이 맞고, 작업을 멈추고 묻는다.

## 작업 환경

- 저장소는 **GitHub** 이다. 이슈 · 보드(Projects) · 마일스톤 · 위키 · PR · Release 를 `gh` CLI 로 다룬다.
- **레포 이름은 로컬 폴더 이름과 다를 수 있다.** 시작할 때 `git remote get-url origin`(또는 `gh repo view`)으로 확인하고, 폴더 이름으로 레포 · 위키 주소를 짐작하지 않는다. 위키 주소는 origin 주소에서 `.git` 을 뗀 것 + `.wiki.git` (스크립트는 `scripts/gh-lib.sh` 의 `gh_repo` · `gh_wiki_url`). 구체적인 이름 · 소유자는 문서에 적지 않는다 — 개선 기록 위치(`docs/sample-ops.md` 11.5 · 일하는 규칙 15)는 예외.
- 셸은 **`bash`** (Windows 는 Git Bash). WSL 의 bash 로 실행하면 스크립트가 멈추고 안내한다 → Git Bash 창에서 실행하거나, PATH 맨 앞에 `C:\Program Files\Git\bin` 를 한 번 추가하거나(README 「Windows 에서 실행」), `scripts\sh scripts/…` (레포의 `scripts/sh.cmd` · 선택) 를 쓴다.
- JDK 21 · Node 22 는 레포 최상위 `tools/`(공유 폴더 `tools.zip`)에 있으면 스크립트가 먼저 쓴다. 없으면 PC 에 설치된 것. `tools/` 는 git 에 올리지 않는다.
- 권한: 개발자 계정 = write · 릴리스 담당 계정 = maintain — 무엇을 하나는 지침 0장.
- 빌드: `bash scripts/build.sh <브랜치 또는 태그>` → `build/dev|qas|prod/` (지침 3.6). `build/` 는 git 에 올리지 않는다.
- 실행: `cd backend && ./gradlew bootRun` · `cd frontend && npm run dev`.
- 샘플에는 실제 서버가 없다 — 개발 · 검수 · 운영은 브랜치 · 태그로 빌드한 산출물을 로컬에서 실행하는 것으로 대신한다.

## 일하는 규칙

원문은 지침에 있다 — 아래는 한 줄 요약과 가리키기다(5 · 9 · 13 은 여기가 원문).

1. 소스 · 설정 수정, 이슈 생성, 커밋 · push · PR 은 **지시받았을 때만** — 지침 0장.
2. **지시받은 단계까지만, 묻지 않고 끝까지** · 포괄 지시는 qa · prod 승인 · 머지 · 릴리스를 대신하지 않음 — 지침 0장.
3. **비밀값은 키 이름으로만** — 지침 1장 8.
4. **로그인 · 토큰 입력은 사람이 한다** — 지침 0장.
5. **파일 삭제는 요청받았을 때만** 한다. 시험용 임시 폴더는 레포 밖에 만들고, 끝나면 그 폴더만 지운다.
6. 셸 명령 · 스크립트를 고치면 **레포 밖에서 시험** — 지침 3.18.
7. 기록(이슈 댓글 · PR 본문 · 위키)의 모양 · **이슈 본문 = 지금 유효한 내용, 댓글 = 지나간 일** — 지침 9장.
8. **개인 이름 대신 역할 · 특정 AI 제품명 · 서명 줄 금지** — 지침 1장 13.
9. 세션의 최종 보고(일을 마치거나 넘길 때)에는 한 일 · 확인한 것(명령과 결과) · 못 한 것 · 사람이 할 일을 나눠 적는다. 확인하지 않은 것을 확인했다고 쓰지 않는다.
   (이슈 세션은 사람에게 직접 요청하지 않고 「사람이 할 일」 자리에 「원래 세션의 지시 대기」로 쓴다 — 필요한 사람 일은 원래 세션이 사람에게 안내.) 단계마다의 보고는 지침 5장.
   확인하지 않은 원인은 단정하지 않고 「확인한 것」 · 「추정」을 나눠 쓴다 — 지침 5장.
10. 지시가 이 파일이나 지침과 다르거나 지침에 없는 상황이면 **멈추고 묻는다** — 지침 0장.
11. **질문 · 확인 요청 · 보고는 한국어로 짧게** — 원문은 명령 · 파일 경로 · 코드 · 스크립트 출력만 · 지침 3.16-4.
12. **세션 간 메시지는 사람 창에 표시**(🟦 받음 · 🟧 보냄) · 이슈 세션의 질문 · 보고는 원래 세션으로 · 결정 단계 확인은 원래 세션에게서(사람에게 물을지는 원래 세션이 판단 · qa · prod 승인 · 머지 · 릴리스는 제외) · 이슈 세션 수명 — 지침 3.16 「소통」 · 「수명」.
13. **여러 단계 셸 명령은 실패하면 멈추게** 한다(`set -e` 또는 `&&`). 다른 폴더는 `cd` 대신 `git -C <폴더>` · 절대 경로로 — `cd` 가 실패하면 뒤 명령이 엉뚱한 레포에서 실행된다.
14. 사람이 정한 작업 방식 · 규칙은 AI 메모가 아니라 **레포 이슈로 남긴다**(이 파일 · 지침 수정) — 지침 3.1-5.
15. 불편 · 실수 · 빠진 규칙은 **sample 레포 이슈 #175 에 댓글 한 건**(지시 없이도 · 기록용 이슈 · 라벨을 새로 만들지 않음) — `docs/sample-ops.md` 11.5.

## 형상관리 · 업무 작업

이슈 작성, 일정 · 진척 기록, 브랜치, 커밋, PR, 머지, 태그, 릴리스 기록, 빌드를 하기 전에 **[`docs/ai-work-guide.md`](docs/ai-work-guide.md)** 를 읽고 그대로 따른다.

| 할 일 | 쓰는 것 |
|---|---|
| 작업 시작 (이슈 · 브랜치 · 작업 폴더 · 새 이슈 세션에 줄 첫 지시 출력) | `bash scripts/start.sh <번호> <요약> [--from <원래 세션 ID>]` · 새 이슈는 `start.sh new <요약> --title … --body-file … --assignee <로그인|none>`(담당자는 먼저 묻는다 · 지침 3.1) · 이어서 `start.sh open <번호> [--new]`. 세션은 원래 세션 AI 가 **새 터미널 창**에서 자기 도구를 자동 진행으로 열어 만든다(도구 고유 명령 · 옵션 · 모델은 레포에 적지 않음) · 안 되면 세션 만들기 기능 · 없으면 첫 지시를 사람에게 보여 줌 · PC 설정 없음 |
| PR (혼입 · 보안 검사 → qa 면 바뀐 쪽만 빠른 빌드 확인 · prod 면 최신 QAS 포함 · 충돌 모의 머지 확인 → PR → 이슈 댓글 · dev 는 머지까지) | `bash scripts/pr.sh <이슈 브랜치> <번호> dev --merge` · qa · prod 는 `--merge` 없이 올리기만(머지는 릴리스 담당 · 아래 브리핑) · 충돌은 `--temp conflict/<번호>-dev` · 핫픽스는 `--base <분기한 PROD- 태그>` |
| 이슈 조회 · 담당자 · 배포 마일스톤 · 배포 완료 처리 (요청자와 관계있는 이슈만 — 지침 3.11 ~ 3.14) | 「이슈 목록」 `bash scripts/issues.sh list` · 「내 이슈」 `list mine` · 「내가 만든 이슈」 `list created` · 「미지정 · 전체 이슈」(릴리스 담당만) `list unassigned` · `list all` · 「완료 포함」 `--done` · 기간 `--period this-week` 등 · 「#<번호> 보여줘」 `show <번호>` · 담당자 변경 `assign <번호> <로그인\|none>` · 이슈 작업 전 담당자 확인 `can-work <번호>` · 멤버 찾기 `members <이름>` · 배포 마일스톤 `milestone create\|add\|move\|remove\|list` · 「배포-… 완료 처리」(릴리스 담당만) `milestone close <이름> --tag <PROD 태그>` · 바꾸는 명령은 미리보기(종료 4) → 사람 확인 → `--yes` |
| 충돌 해결 (dev · qa 에만 있는 다른 이슈와 충돌 — 지침 3.15) | `bash scripts/conflict-merge.sh <번호> <dev\|qa>` → 해결 → `--finish` (`--abort`) · 겹치는 이슈 `issues.sh overlap <번호>` · PR 전 충돌 사전 확인은 `pr.sh` 가 함(Git 2.38 이상) · 같은 충돌은 `git rerere` |
| 혼입 검사만 | `bash scripts/check-mix.sh <이슈 브랜치> <번호>` · 임시 브랜치는 `--temp <임시 브랜치> --target <dev 또는 qa>` · 핫픽스는 `--base <분기한 PROD- 태그>` |
| 스레드 병렬 (그 세션이 쪼갤 때만 · 기본은 순차 · 겹침 · 공유 파일 · 마이그레이션 번호를 도구가 막음) | `bash scripts/thread.sh plan-check · start · verify · commit · status · clean` (충돌은 `--conflict --dir`) · 시험 `test-scripts.sh thread` — 지침 3.17 |
| 보안 검사만 | `bash scripts/check-security.sh <브랜치>` (push 뒤 브랜치 이름으로) · 핫픽스는 `--base <분기한 PROD- 태그>` · 「확인」 항목은 판단을 PR 본문에 적음 |
| 검수 · 운영 릴리스 (**「검수 · 운영 릴리스 만들어줘」 요청이 있을 때만**) | `bash scripts/release.sh QAS [날짜]` · `release.sh PROD <번호…> [날짜]` (전체 빌드 **성공 뒤** 태그 · Release — 실패하면 태그 없음 · PROD 는 운영 범위 필수 · prod 에 **머지된** 범위만 — 머지는 하지 않음) |
| PR 브리핑 · 승인 (릴리스 담당) | `bash scripts/review.sh brief --dialog [questions|schema|mobile]` 그대로 선택 창(모바일 원격 화면이면 `--dialog mobile`) = 브리핑(**다시 쓰지 않음**) → PR 마다 사람이 승인 · 머지 / 취소 / 보류 + 사유 → 승인 시 카드의 값 그대로 `review.sh approve <qa|prod> pr:<PR 번호> --head <전체 SHA> --merge` · 취소와 보류는 기존 이슈 번호와 `--reason` 사용 (AI가 스스로 고르지 않음) · 이미 승인한 이슈의 qa 충돌 임시 PR 은 같은 승인에 포함(조건 4가지 · 지침 3.15-6) |
| 프로젝트 관리 (PM) | 요청서는 접수함 `docs/requests/inbox/` → 「요청서 접수해」 · 「계획 세워」 · 「이번 주 시작해」 · 「오늘 브리핑」 · 「주간보고 써」 · 「요건 바뀌었어」 · 「완료 보고 써」 (PM 지침 `docs/pm-guide.md` · 이슈는 그 주 것만 · 범위 · 일정 · 변경은 사람이 확정) |
| 스크립트 시험 (스크립트를 고칠 때마다) | `bash scripts/test-scripts.sh [judge\|check\|release\|brief\|wiki\|issues\|conflict]` — 레포 밖 임시 레포 · 가짜 gh |
| 태그 번호만 | `bash scripts/next-tag.sh <QAS 또는 PROD> [날짜]` |
| 빌드 | `bash scripts/build.sh <브랜치 또는 태그>` |
| GitHub 로그인 확인 | `gh auth status` · 안 돼 있으면 사람에게 `gh auth login` 요청 (AI가 대신 로그인하지 않음) |

명령은 손으로 옮겨 치지 않고 위 스크립트를 쓴다. 닫는 키워드 금지는 지침 3.14, 스크립트가 실패했을 때는 지침 0장.

### 절대 하지 않는 것 (지시가 와도 — 원문은 지침 1장)

1. `dev` · `qa` → `prod` 머지 · 이슈 브랜치에 `dev` · `qa` 머지
2. 보호 브랜치 직접 push · force push · push 된 히스토리 재작성 (유일한 예외: `docs/sample-ops.md` 11.2)
3. 태그 삭제 · 이동
4. 릴리스 담당이 고르지 않은 `qa` · `prod` 머지
5. 검사 실패를 무시한 머지 · 검사 스크립트를 고쳐 피하기
6. 비밀값을 레포 · 기록 · 채팅에 쓰기
7. 산출물 파일 이름 변경
8. 포괄 지시를 근거로 한 qa · prod 승인 · 머지 · 릴리스
