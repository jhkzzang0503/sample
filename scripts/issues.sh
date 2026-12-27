#!/usr/bin/env bash
# 이슈 조회 범위 · 담당자 · 배포 마일스톤 · 배포 완료 처리 (#204) — AI 작업 지침(docs/ai-work-guide.md) 3.1 · 3.11 ~ 3.14 를 그대로 실행한다.
#   요청자 = 지금 gh 로그인 계정(GET /user) · 릴리스 담당 = 레포 권한 maintain · admin · 멤버 = 레포 담당 가능자(assignees).
#   AI가 보여 주고 바꾸는 범위를 줄이는 규칙이다 — GitHub 화면에서는 레포 멤버가 여전히 모든 이슈를 본다(접근 통제 아님).
#
#   bash scripts/issues.sh list [mine|created|unassigned|all] [--done] [--period <기간>] [--with-test]
#        (구분 없음) 「이슈 목록」 — [내 담당 이슈] · [내가 만든 이슈] (+ 릴리스 담당은 [담당자 미지정])
#        mine · created · unassigned · all   「내 이슈」 · 「내가 만든 이슈」 · 「미지정 이슈」(릴리스 담당만) · 「전체 이슈」(릴리스 담당만)
#        --done      「완료 포함」 — 완료 · 닫힌 이슈도 보여 줌 (기본은 뺌 · 완료 = 배포 완료 처리로 닫힘)
#        --with-test 「시험」 라벨 이슈도 보여 줌 (기본은 뺌)
#        --period    기간 조회(완료 포함) — this-week · last-week · this-month · last-month · YYYY-MM-DD~YYYY-MM-DD (한국 시간 · 주는 월~일)
#   bash scripts/issues.sh show <번호>                     「#<번호> 보여줘」 — 조회 범위 안일 때만 본문 · 댓글
#   bash scripts/issues.sh assign <번호> <로그인|none> [--yes]          담당자 변경 (--yes 없으면 미리보기만 · 종료 4)
#   bash scripts/issues.sh scope <번호> --body-file <파일> [--reason "사유"] [--yes]   범위 변경 한 번에 (#381 · 담당자 · 생성자 · 릴리스 담당)
#        --yes 없으면 미리보기(종료 4) → 본문 수정 + 「범위 변경」 댓글(사유 · 바뀐 절 · 이전 내용은 접힌 칸) + 이슈 세션에 보낼 메시지 한 건 출력(보내기는 원래 세션)
#        --full  절 비교 · 40줄 자르기 없이 이전 본문 전문을 접힌 칸 하나로 남김(본문을 통째로 갈 때 — 이슈를 에픽으로 바꿀 때 등 · 지침 3.1-6). 없으면 출력 · 종료 코드는 그대로
#   bash scripts/issues.sh can-work <번호>                 그 이슈의 작업(시작 · dev · qa · 핫픽스)을 요청자가 해도 되는지 — 담당자만 통과
#   bash scripts/issues.sh status [<번호>…]               원래 세션 상황판(읽기 전용 · #290) — 이슈별 dev · qa · QAS · prod · PROD · 다음 할 일 + prod 머지 · 완료 조건 미체크(#618) + 열린 PR · 사람 결정 대기 · 닫을 세션
#        번호 없으면 열린 배포 마일스톤 전체(닫힌 이슈 포함 · 릴리스 담당 아니면 조회 범위 안만) · 번호를 주면 그 이슈만 · 읽지 못한 것은 「확인 못 함」으로 적고 0 으로 끝남
#        (#852) 헤더 아래 [운영 릴리스 준비] · [검수 릴리스 준비] — release.sh PROD · QAS --dry-run 판정을 그대로 한 줄씩(직전 태그 · 지난 날 · 나갈 이슈 수 · 막히면 첫 이유 · 실패 · 시간 초과(RELEASE_TIMEOUT 기본 60초)는 「확인 못 함」 · 번호를 주면 생략)
#        (#869) [사람 결정 대기] 뒤 [오래 멈춘 것] — 열린 qa · prod PR(마지막 변경 뒤) · QAS · PROD 릴리스 · 완료 처리 대기 · 검수에만 있는 이슈가 STALE_DAYS(기본 3)일 이상 그대로면 담당자별 「n일째 그대로」(한국 날짜 · 날짜를 못 읽으면 그 줄만 「확인 못 함」 · 없으면 구역 생략 · 알리거나 권하지 않음 · 번호를 주면 생략)
#        (#726) 끝에 [에픽] 구역 — 열린 에픽마다 「남은 일」 줄과 지금 단계(시작 전 · 개발 중 · 개발 확인 · 검수 · 운영 반영 대기 · 운영 반영) + 「에픽 없음: n건」.
#        prod 에 들어갔는데 배포 마일스톤이 없는 열린 이슈(AI 도구 변경 아님)는 「배포 마일스톤에 넣기」를 다음 할 일로 보인다. 목록의 이슈 줄에는 본문 「에픽: #n」이 있으면 에픽 표시.
#        (#1294) 번호 없이 부르면 [누구 차례 — 작업 폴더] 구역도 — 이 PC 작업 폴더의 열린 이슈마다 마지막 지시(prompt- · first- 파일의 단계 · 시각)와 그 뒤 이 이슈 커밋 · 열린 PR. 확인 못 함 → 커밋 있고 PR 없음 → 커밋 없음 → 지시 없음 순 한 줄씩 · 기다리는 것이 확실한 것만 번호를 묶음 — PR 올라옴(마지막 지시가 dev · 운영 PR 이고 그 뒤 열렸거나 커밋이 더해진 qa · prod PR · 보류 · dev PR 이 남으면 뺌) · qa 에 들어감(qa 머지가 마지막 지시보다 늦음 · 재작업 · 계획 승인 뒤 커밋이 없으면 뺌) · 운영에 들어감(마무리 지시 전 → 지시함). 보고를 받았는지는 판정하지 않음
#   bash scripts/issues.sh status --turn                  (#1294) 그 구역만(읽기 전용) — 조회는 열린 이슈 · 열린 PR 두 가지(폴더마다 묻지 않음) · git fetch 없음(마지막으로 받은 origin/prod · qa) · 조회가 안 되면 그 칸만 「확인 못 함」
#   bash scripts/issues.sh status --stage <번호>          그 이슈의 단계 이름 하나만 출력(시작 전 · 개발 중 · 개발 확인 · 검수 · 운영 반영 대기 · 운영 반영) — epic.sh 가 씀
#   bash scripts/issues.sh now                             (#890) 지금 사람이 할 일만 최대 세 줄(읽기 전용 · 10초 안) — 첫 줄 「카드 대기 n장」(#1291 · 세 줄에 잘려도 장수는 보임) · 승인 대기 qa · prod PR · 마일스톤 완료 처리 대기 · 확인 필요 이슈 · 오래 멈춘 것 중 내 몫 · 넘치면 「그 밖 n건」 · 없으면 「지금 할 일 없음」 · 조회 실패는 「확인 못 함」 한 줄(종료 0). status 의 판정 함수를 그대로 쓰고 느린 구역(릴리스 준비 · 완료 조건 미체크 · 새 댓글 · 에픽)만 건너뜀. 릴리스 대기는 보이지 않음
#   bash scripts/issues.sh comments [<번호>…]              (#868) 내 진행 중 이슈(이 PC 에 작업 폴더 · 작업지시서가 있는 것)의 새 사람 댓글을 이슈별로 한 번에 — 읽기만 · 기준(issue-seen)은 옮기지 않음
#        새 댓글 = issue-seen 기준과 마지막 「YYYY-MM-DD 댓글 확인」 댓글 중 늦은 것 뒤 · 내 댓글 · 도구 댓글 제외 · 기준 기록이 없는 이슈는 알리지 않음 · 조회 실패는 「확인 못 함」 한 줄 · 번호를 주면 그 이슈만. 상황판에도 [새 댓글] 구역
#   bash scripts/issues.sh notice <태그> [<앞 태그>]      운영 안내문 · 검수 요청서 재료(읽기만 · #866) — 두 태그 사이 포함 이슈마다 제목 · 라벨 · 안내 대상 표시 · 완료 조건 체크 수 · 목적 · 확인 방법 · 영향 범위
#        태그 하나면 같은 종류(PROD- · QAS-)의 바로 앞 태그와 비교(QAS 는 앞 QAS 이후 qa 에 들어간 신규(그 시점 prod 태그에 있던 것은 뺌)). 안내 대상 = 영향 범위에 FE 이거나 라벨 기능 · 결함 · AI 도구 변경 · 문서만은 아님 · 그 밖은 판단 필요. 본문을 못 읽거나 완료 조건이 미체크여도 멈추지 않고 표시 · 초안은 원래 세션이 쓴다(지침 3.5 · 3.7)
#   bash scripts/issues.sh members [<검색어>]              담당자로 고를 수 있는 멤버
#   bash scripts/issues.sh overlap <번호> [파일…]          같은 파일을 고치는 다른 이슈 (커밋한 파일 + 본문 「영향 범위」 · 머지 순서 안내 · 막지 않음 · #474)
#   bash scripts/issues.sh parallel [--start-ref <ref>]… [--covered "번호…"] [--parallel] <번호|body:<파일>>…   (#1201) 앱 이슈를 모르고 나란히 여는 일 — 시작하기 전에 한 번 멈춤 (읽기만)
#        아직 prod 에 없고 시작점이 품지 않은 진행 중 앱 이슈(backend · frontend · 그 밖의 앱 파일을 바꾸는 것)를 번호 · 제목으로 보이고 종료 4. 파일 겹침으로 판정하지 않음.
#        --parallel 이면 멈추지 않고 「나란히: #a · #b」 한 줄을 냄 · AI 도구 변경만 하는 이슈 · 앱인지 판정 못 하는 이슈 · 조회 실패는 막지 않음(한 줄 알림)
#        --start-ref 는 시작점마다 한 번씩(--on 에 선행이 여럿이면 모두) · hotfix 브랜치는 보지 않음(운영 태그에서 갈라지는 급한 일 — 여는 것을 멈추지 않음)
#        오래 멈춘 이슈(STALE_DAYS)는 뺌 — 뺀 앱 이슈는 「오래 멈춰 뺀 것: #a · #b」 한 줄로 보임(멈추지는 않음)
#   bash scripts/issues.sh milestone create <날짜> [--weekday <요일>] [--yes]    배포 마일스톤 만들기 (릴리스 담당만)
#        <날짜>: YYYY-MM-DD · MM/DD · next-week · this-week(요일 필요 — --weekday 월~일). 이름 배포-YYYYMMDD · 마감 = 배포 예정일
#   bash scripts/issues.sh milestone add <날짜|이름|next|this-week|next-week> <번호…> [--yes]     이슈 묶기 (에픽은 거부 — 배포 마일스톤에 넣지 않음)
#   bash scripts/issues.sh milestone move <번호…> [--yes]    다음 배포 마일스톤으로 미루기
#   bash scripts/issues.sh milestone remove <번호…> [--yes]  배포에서 빼기
#   bash scripts/issues.sh milestone list <날짜|이름|next|this-week|next-week>   배포 이슈 목록 (완료 포함 · 진척 줄)
#   bash scripts/issues.sh milestone close <이름|날짜> [--tag <PROD 태그>] [--yes]  배포 완료 처리 (릴리스 담당만)
#        --yes 로 닫은 뒤 이슈마다 issue/<번호>-… 작업 폴더 → 로컬 브랜치 → 원격 브랜치 → ax-wt 의 작업지시서 · 첫 지시 · 스레드 파일 정리 (#243)
#        prod 에 머지 안 된 커밋 · 미커밋 변경 · 잠긴 폴더면 그 이슈만 건너뛰고 「이 폴더는 직접 지우세요: <경로>」 (완료 처리는 막지 않음)
#   bash scripts/issues.sh tool-done <번호> [--yes]          AI 도구 변경(지침 3.4-7)의 완료 처리 — prod 머지 직후 · 릴리스 · 마일스톤 없이 (릴리스 담당만 · 지침 3.14-7)
#        파일이 모두 AGENTS.md · README.md · docs · scripts(build.sh 제외) · .github/ISSUE_TEMPLATE · .github/pull_request_template.md 인 이슈만. --yes 없으면 미리보기(종료 4) → 댓글 「운영 반영 완료 · AI 도구 변경 · 릴리스 없음 · prod <SHA>」 · 닫기(completed) · 3.14 와 같은 정리
#   bash scripts/issues.sh finish <번호> [--yes]             AI 도구 변경 마무리 한 번에 (#668) — tool-done(완료 처리 · 정리) + 정리를 건너뛴 이슈의 다시 정리 + 비어 있는 작업 폴더 <자리>/<번호> 지움 (릴리스 담당만)
#        세션이 폴더를 잡고 있어 정리가 건너뛰어지면 기록 · 알림만 하고 끝남 — 세션을 닫은 뒤 같은 명령을 다시 실행. 작업 폴더는 비어 있을 때만 지우고 아니면 알림만. --yes 없으면 미리보기(종료 4)
#   bash scripts/issues.sh check <번호> <조건 번호…|all> --evidence "근거" [--unchecked "번호: 이유"]… [--yes]   완료 조건 체크 한 번에 (#668 · 지침 9장 진척)
#        본문 「## 완료 조건」 절의 체크박스를 1부터 센다. 고른 조건만 체크(all = 아직 안 한 것 전부 · --unchecked 로 적은 번호는 뺌) + 댓글 「YYYY-MM-DD 완료 조건 체크 > 진행 공유」(근거 · 미체크 이유)를 한 번에
#        없는 번호 · 중복 · 이미 체크된 번호면 아무것도 바꾸지 않고 알림(종료 1). --yes 없으면 미리보기(종료 4). 체크 표시만 바꾸므로 범위 변경이 아님 · 근거 판단은 호출한 쪽 몫(자동 판정 없음)
#   bash scripts/issues.sh cleanup [<번호>…] [--yes]        정리를 건너뛴 이슈(번호를 주면 그 이슈만 · 닫힌 이슈 · 되돌린 이슈 포함 #620)를 한 번에 다시 정리 (릴리스 담당 · 개발자는 닫힌 내 이슈의 내 PC 것만 · 원격 브랜치는 릴리스 담당 #816 · --yes 없으면 미리보기 · 종료 4)
#        milestone close · tool-done 이 건너뛴 번호는 git 공용 폴더 cleanup-pending 에 남는다 · 다시 건너뛰면 그대로 남김 · 다시 열린 이슈는 정리하지 않음
# 환경: ISSUES_PER_PAGE(기본 100 · 시험용으로 줄임) · STALE_DAYS(오래 멈춘 것 기준 일수 · 기본 3 · #869)
#       OVERLAP_SKIP_STACKED=1 · OVERLAP_SKIP_NUMS="번호…" — overlap 이 이미 품은(자기 커밋이 이 브랜치에 있는) · 이어 쌓기로 받은 앞 이슈를 뺌(start.sh 가 첫 지시를 만들 때만 · #1201)
#
# 상태 칸: 완료(배포-YYYYMMDD) — 배포 완료 처리로 닫힘 · 닫힘(그 밖의 이유) · prod 반영 · qa 반영 · dev 반영 · 작업 중(이슈 브랜치 있음) · 미착수
#   prod · qa · dev 에 「#<번호> …」 비머지 커밋이 들어갔는지로 본다. prod 반영만으로는 완료가 아니다 — 완료 처리 전까지 열려 있다.
#   남은 프로그램(#1390): finish · cleanup · milestone close · status 가 끝난 이슈 폴더를 쓰는 프로그램을 보인다(끄지 않음) — 못 보는 것: 우분투(WSL) 안 · 명령 글에 폴더 경로가 없는 것(빌드 데몬 · 상대 경로로 띄운 것 등)
# 종료 코드: 0 성공 · 1 사용법 · 입력 오류(멤버 아님 · 후보 여럿 포함) · 2 GitHub · git 연결 · 조회 실패 · 3 권한 없음(조회 범위 밖 포함) · 4 확인 필요(미리보기만 함)
# 종류: 일하는 명령
set -uo pipefail
STALE_DAYS="${STALE_DAYS:-3}"; [[ "$STALE_DAYS" =~ ^[0-9]+$ ]] || { printf 'ERROR: STALE_DAYS 는 숫자: %s\n' "$STALE_DAYS" >&2; exit 1; }   # 상황판 「오래 멈춘 것」 기준 일수 — 한 곳 설정 (#869)
if [ "$(uname -s)" = Linux ] && grep -qi microsoft /proc/version 2>/dev/null && [ "${ALLOW_WSL:-0}" != 1 ]; then
  printf 'ERROR: %s\n' "WSL 에서 실행됐습니다. Git Bash 의 bash 로 실행하세요 — Git Bash 창에서 실행하거나, PowerShell · cmd 는 PATH 맨 앞에 C:\\Program Files\\Git\\bin 추가(README 「Windows 에서 실행」) 또는 scripts\\sh 사용" >&2; exit 2
fi
die()  { printf 'ERROR: %s\n' "$1" >&2; exit "${2:-1}"; }
conn() { printf 'ERROR: %s\n' "$1" >&2; exit 2; }
deny() { printf '%s\n' "$1" >&2; exit 3; }
usage() { sed -n '2,62p' "$0" | sed 's/^# \{0,1\}//'; }

CMD="${1:-}"; [ $# -gt 0 ] && shift
case "$CMD" in -h|--help|"") usage; [ -n "$CMD" ]; exit $? ;; scope|list|show|assign|members|can-work|overlap|parallel|status|now|comments|milestone|tool-done|finish|check|cleanup|notice) ;; *) die "알 수 없는 명령: $CMD (-h 로 사용법)" ;; esac
PSTARTS=() PCOV="" PPAR=0
SUB="" ARGS=() DONE=0 PERIOD="" YES=0 WITHTEST=0 TAG="" WEEKDAY="" BODYF="" REASON="" EVID="" UNCH=() FULL=0 STAGE=0 TURN=0
while [ $# -gt 0 ]; do
  case "$1" in
    --done) DONE=1; shift ;;
    --period) [ $# -ge 2 ] || die "--period 뒤에 기간을 적으세요"; PERIOD="$2"; shift 2 ;;
    --yes) YES=1; shift ;;
    --with-test) WITHTEST=1; shift ;;
    --full) FULL=1; shift ;;
    --stage) STAGE=1; shift ;;
    --turn) TURN=1; shift ;;
    --start-ref) [ $# -ge 2 ] || die "--start-ref 뒤에 시작점(ref)을 적으세요"; PSTARTS+=("$2"); shift 2 ;;
    --covered) [ $# -ge 2 ] || die "--covered 뒤에 번호를 적으세요"; PCOV="$2"; shift 2 ;;
    --parallel) PPAR=1; shift ;;
    --body-file) [ $# -ge 2 ] || die "--body-file 뒤에 파일을 적으세요"; BODYF="$2"; shift 2 ;;
    --reason) [ $# -ge 2 ] || die "--reason 뒤에 사유를 적으세요"; REASON="$2"; shift 2 ;;
    --evidence) [ $# -ge 2 ] || die "--evidence 뒤에 근거를 적으세요"; EVID="$2"; shift 2 ;;
    --unchecked) [ $# -ge 2 ] || die "--unchecked 뒤에 「번호: 이유」를 적으세요"; UNCH+=("$2"); shift 2 ;;
    --tag) [ $# -ge 2 ] || die "--tag 뒤에 PROD 태그를 적으세요"; TAG="$2"; shift 2 ;;
    --weekday) [ $# -ge 2 ] || die "--weekday 뒤에 요일(월~일)을 적으세요"; WEEKDAY="$2"; shift 2 ;;
    -*) die "알 수 없는 옵션: $1" ;;
    *) ARGS+=("$1"); shift ;;
  esac
done
if [ "$CMD" = milestone ]; then
  [ "${#ARGS[@]}" -gt 0 ] || die "milestone 뒤에 create · add · move · remove · list · close 중 하나를 적으세요"
  SUB="${ARGS[0]}"; ARGS=("${ARGS[@]:1}")
  case "$SUB" in create|add|move|remove|list|close) ;; *) die "milestone 하위 명령은 create · add · move · remove · list · close: $SUB" ;; esac
fi
if [ "$CMD" != list ] && { [ "$DONE" = 1 ] || [ -n "$PERIOD" ]; }; then die "--done · --period 는 list 에만 씁니다"; fi
if [ "$WITHTEST" = 1 ] && [ "$CMD" != list ]; then die "--with-test 는 list 에만 씁니다"; fi
if [ "$YES" = 1 ] && [ "$CMD" != assign ] && [ "$CMD" != milestone ] && [ "$CMD" != tool-done ] && [ "$CMD" != finish ] && [ "$CMD" != check ] && [ "$CMD" != scope ] && [ "$CMD" != cleanup ]; then die "--yes 는 assign · milestone · tool-done · finish · check · scope · cleanup 에만 씁니다"; fi
if [ "$CMD" != check ] && [ -n "$EVID${UNCH[*]:-}" ]; then die "--evidence · --unchecked 는 check 에만 씁니다"; fi
if [ "$CMD" != scope ] && [ -n "$BODYF$REASON" ]; then die "--body-file · --reason 은 scope 에만 씁니다"; fi
if [ "$FULL" = 1 ] && [ "$CMD" != scope ]; then die "--full 은 scope 에만 씁니다"; fi
if [ "$CMD" != parallel ] && [ -n "${PSTARTS[*]:-}$PCOV" -o "$PPAR" = 1 ]; then die "--start-ref · --covered · --parallel 은 parallel 에만 씁니다"; fi
if [ "$STAGE" = 1 ] && [ "$CMD" != status ]; then die "--stage 는 status 에만 씁니다"; fi
if [ "$TURN" = 1 ] && { [ "$CMD" != status ] || [ "$STAGE" = 1 ] || [ "${#ARGS[@]}" != 0 ]; }; then die "--turn 은 status 에 번호 · --stage 없이 씁니다"; fi
if [ -n "$TAG" ] && [ "$SUB" != close ]; then die "--tag 는 milestone close 에만 씁니다"; fi
if [ -n "$WEEKDAY" ] && [ "$SUB" != create ] && [ "$SUB" != add ]; then die "--weekday 는 milestone create · add 에만 씁니다"; fi
SCOPE=""
case "$CMD" in
  cleanup) for a in "${ARGS[@]}"; do [[ "${a#\#}" =~ ^[0-9]+$ ]] || die "cleanup 의 번호는 숫자: $a"; done ;;
  list) [ "${#ARGS[@]}" -le 1 ] || die "인자가 너무 많습니다: ${ARGS[*]}"
        SCOPE="${ARGS[0]:-}"; case "$SCOPE" in ""|mine|created|unassigned|all) ;; *) die "list 구분은 mine · created · unassigned · all 중 하나: $SCOPE" ;; esac ;;
  show|can-work) [ "${#ARGS[@]}" = 1 ] && [[ "${ARGS[0]#\#}" =~ ^[0-9]+$ ]] || die "이슈 번호를 하나 적으세요: ${ARGS[*]:-없음}" ;;
  assign) [ "${#ARGS[@]}" = 2 ] && [[ "${ARGS[0]#\#}" =~ ^[0-9]+$ ]] || die "assign <번호> <로그인|none> 형식으로 적으세요" ;;
  members) [ "${#ARGS[@]}" -le 1 ] || die "인자가 너무 많습니다" ;;
  comments) for n in "${ARGS[@]}"; do [[ "${n#\#}" =~ ^[0-9]+$ ]] || die "comments 인자는 이슈 번호: $n"; done ;;
  now) [ "${#ARGS[@]}" = 0 ] || die "now 는 인자가 없습니다: ${ARGS[*]}" ;;
  status) for n in "${ARGS[@]}"; do [[ "${n#\#}" =~ ^[0-9]+$ ]] || die "status 인자는 이슈 번호: $n"; done
          [ "$STAGE" = 0 ] || [ "${#ARGS[@]}" = 1 ] || die "status --stage <번호> 형식으로 적으세요(이슈 하나)" ;;
  tool-done|finish) [ "${#ARGS[@]}" = 1 ] && [[ "${ARGS[0]#\#}" =~ ^[0-9]+$ ]] || die "$CMD <번호> [--yes] 형식으로 적으세요" ;;
  check) [ "${#ARGS[@]}" -ge 2 ] && [[ "${ARGS[0]#\#}" =~ ^[0-9]+$ ]] || die "check <번호> <조건 번호…|all> --evidence \"근거\" [--unchecked \"번호: 이유\"] [--yes] 형식으로 적으세요"
         [ -n "${EVID//[[:space:]]/}" ] || die "--evidence 는 필수입니다 — 체크는 근거(커밋 · PR · 시험 결과)가 있을 때만 (지침 9장)" ;;
  scope) [ "${#ARGS[@]}" = 1 ] && [[ "${ARGS[0]#\#}" =~ ^[0-9]+$ ]] && [ -n "$BODYF" ] || die "scope <번호> --body-file <파일> [--reason \"사유\"] [--yes] 형식으로 적으세요"
         [ -s "$BODYF" ] || die "본문 파일이 없거나 비어 있습니다: $BODYF" ;;
  notice) [ "${#ARGS[@]}" -ge 1 ] && [ "${#ARGS[@]}" -le 2 ] || die "notice <태그> [<앞 태그>] 형식으로 적으세요"
          for a in "${ARGS[@]}"; do [[ "$a" =~ ^(PROD|QAS)-[0-9]{8}-[0-9]{2}$ ]] || die "notice 의 태그는 PROD-YYYYMMDD-NN 또는 QAS-YYYYMMDD-NN: $a"; done
          [ "${#ARGS[@]}" = 1 ] || [ "${ARGS[0]%%-*}" = "${ARGS[1]%%-*}" ] || die "notice 의 두 태그는 같은 종류여야 합니다: ${ARGS[0]} · ${ARGS[1]}" ;;
  overlap) [ "${#ARGS[@]}" -ge 1 ] && [[ "${ARGS[0]#\#}" =~ ^[0-9]+$ ]] || die "overlap <번호> [파일…] 형식으로 적으세요" ;;
  parallel) [ "${#ARGS[@]}" -ge 1 ] || die "parallel <번호|body:<파일>>… 형식으로 적으세요"
            for a in "${ARGS[@]}"; do [[ "${a#\#}" =~ ^[0-9]+$ || "$a" == body:* ]] || die "parallel 의 항목은 이슈 번호 또는 body:<파일>: $a"; done ;;
esac

git rev-parse --show-toplevel >/dev/null 2>&1 || die "git 레포 안에서 실행하세요"
HERE="$(cd "$(dirname "$0")" && pwd)"
# shellcheck disable=SC1091
. "$HERE/gh-lib.sh" || conn "GitHub 준비 실패"
# start.sh 가 overlap 을 부를 때(START_OVERLAP=1 · 로그인은 start.sh 가 이미 확인)는 로그인 · 권한 조회를 하지 않는다 (#431) — overlap 이 gh 로 읽는 것은 열린 이슈 본문 목록뿐 (#474)
NOGH=0; { [ "$CMD" = overlap ] || [ "$CMD" = parallel ]; } && [ "${START_OVERLAP:-0}" = 1 ] && NOGH=1
[ "$NOGH" = 1 ] || [ "$TURN" = 1 ] || gh_auth_check || exit 2
[ "$NOGH" = 1 ] || REPO="$(gh_repo)" || conn "origin 주소를 읽지 못했습니다"
TMP="$(mktemp -d)" || conn "임시 폴더를 만들 수 없습니다"
trap 'rm -rf "$TMP"' EXIT
PP="${ISSUES_PER_PAGE:-100}"; { [[ "$PP" =~ ^[0-9]+$ ]] && [ "$PP" -ge 1 ]; } || PP=100

# ---- 요청자 · 릴리스 담당 (판별 못 하면 조회 · 변경하지 않음 — 요청서 3.7) ----
# 명령마다 필요한 것만 조회 (#472): overlap 은 둘 다 안 씀 · members 는 권한을 안 씀 · show · can-work 는 담당자 · 생성자가 아닐 때만 권한
OWNER="" PERM="" ROLE=""
need_perm() {
  [ -z "$OWNER" ] || return 0
  PERM="$(gh_perm 2>/dev/null)"; PERM="${PERM//[$'\r\n']/}"
  [ -n "$PERM" ] || conn "레포 권한을 읽지 못했습니다 — 릴리스 담당 여부를 몰라 멈춤"
  OWNER=0; case "$PERM" in maintain|admin) OWNER=1 ;; esac
  ROLE="$([ "$OWNER" = 1 ] && echo 릴리스 담당 || echo 개발자)"
}
if [ "$CMD" != overlap ] && [ "$CMD" != parallel ] && [ "$TURN" = 0 ]; then   # status --turn 은 이 PC 의 작업 폴더만 봄(#1294)
  ME="$(gh_ api user --jq .login 2>/dev/null)"; ME="${ME//[$'\r\n']/}"
  [ -n "$ME" ] || conn "요청자를 판별하지 못했습니다(gh api user 실패) — 조회 · 변경하지 않고 멈춤"
  case "$CMD" in members|show|can-work|comments) ;; *) need_perm ;; esac
fi

# 모든 페이지를 끝까지 읽는다 — gh_pages <경로> <jq(항목마다 정확히 한 줄)> · 다 못 읽으면 일부 결과로 보여 주지 않고 실패
gh_pages() {
  local path="$1" jq="$2" p=1 sep='?' out n
  case "$path" in *\?*) sep='&' ;; esac
  while :; do
    out="$(gh_ api "${path}${sep}per_page=$PP&page=$p" --jq ".[] | ($jq)")" || return 1
    [ -n "$out" ] || break
    printf '%s\n' "$out"
    n="$(printf '%s\n' "$out" | wc -l)"; [ "$n" -ge "$PP" ] || break
    p=$((p+1)); [ "$p" -le 200 ] || { echo "ERROR: 페이지가 너무 많아 끝까지 읽지 못했습니다 ($path)" >&2; return 1; }
  done
}

# 이슈 한 건 = 한 줄 (탭 구분): 번호 · 상태 · 생성자 · 담당자(,) · 라벨(,) · 마감 · 수정(초) · 생성(초) · 닫힘(초) · 수정일(한국) · 마일스톤 · 제목
#   마감 = 본문 「단계」의 마지막 종료일(9장) · 없으면 마일스톤 마감
ROW='[.number, .state, .user.login, ((.assignees // []) | map(.login) | join(",")), ((.labels // []) | map(.name) | join(",")),
  (([(.body // "") | scan("~ *([0-9]{4}-[0-9]{2}-[0-9]{2})")] | last | .[0]?) // ((.milestone.due_on // "")[0:10])),
  (.updated_at | fromdateiso8601), (.created_at | fromdateiso8601), (if .closed_at then (.closed_at | fromdateiso8601) else "" end),
  (.updated_at | fromdateiso8601 + 32400 | strftime("%Y-%m-%d")), (.milestone.title // ""), (.title | gsub("[\t\r\n]"; " ")),
  (((.body // "") | capture("(^|\\n)에픽:[ \\t]*#(?<e>[0-9]+)")? | .e) // "")] | map(tostring) | join("\t")'

# (#1288) 상황판은 본문도 같은 목록 응답에서 함께 받는다(이슈마다 다시 묻지 않음 · BODY_ROW 는 gh-lib.sh) — WITH_BODY=1 이면 $TMP/bodies.tsv = 번호<TAB>본문(CR 없음 · 줄바꿈 = \037)
fetch_issues() {   # fetch_issues [all|open] — 이슈(PR 제외) → $TMP/issues.tsv
  local out st="${1:-all}" item="$ROW"
  [ "${WITH_BODY:-0}" != 1 ] || item="($ROW), $BODY_ROW"
  if [ "${NOW:-0}" = 1 ] || [ "$CMD" = status ]; then   # (#946) status 도 쪽을 동시에 읽는다 — 결과 순서는 같음
    out="$(gh_pages_par "repos/$REPO/issues" "$st" "if .pull_request then \"PR\" else ($item) end")" || conn "이슈 목록을 끝까지 읽지 못했습니다 (gh api repos/$REPO/issues)"
    if [ "${WITH_BODY:-0}" = 1 ]; then
      : > "$TMP/issues.tsv"; : > "$TMP/bodies.tsv"
      printf '%s\n' "$out" | awk -v i="$TMP/issues.tsv" -v b="$TMP/bodies.tsv" '/^B\t/ { print substr($0, 3) > b; next } $0 != "PR" && $0 != "" { print > i }' || conn "이슈 목록을 나누지 못했습니다"
    else printf '%s\n' "$out" | grep -v '^PR$' | grep . > "$TMP/issues.tsv" || : > "$TMP/issues.tsv"; fi
    return 0
  fi
  out="$(gh_pages "repos/$REPO/issues?state=$st" "if .pull_request then \"PR\" else ($ROW) end")" || conn "이슈 목록을 끝까지 읽지 못했습니다 (gh api repos/$REPO/issues)"
  printf '%s\n' "$out" | grep -v '^PR$' | grep . > "$TMP/issues.tsv" || : > "$TMP/issues.tsv"
}
fetch_one() {      # fetch_one <번호> → 한 줄 (PR 이면 실패)
  local r; r="$(gh_ api "repos/$REPO/issues/$1" --jq "if .pull_request then \"PR\" else ($ROW) end" 2>/dev/null)" || conn "이슈 #$1 을 읽지 못했습니다"
  [ "$r" != PR ] || die "#$1 은 이슈가 아니라 PR 입니다"
  printf '%s\n' "$r"
}
# 표 칸 꺼내기 — 탭으로 나뉜 줄의 $2 번째 칸. cut 과 같은 결과(탭이 없는 줄은 줄 전체 · 칸 수를 넘으면 빈 값)를 bash 내장만으로 낸다(#763 · 호출마다 cut 프로세스를 띄우면 느림)
col() {
  local s="$1" i=$(( $2 - 1 )) t=$'\t'
  case "$s" in *"$t"*) ;; *) printf '%s' "$s"; return 0 ;; esac
  while [ "$i" -gt 0 ]; do
    case "$s" in *"$t"*) s="${s#*"$t"}" ;; *) return 0 ;; esac
    i=$((i - 1))
  done
  printf '%s' "${s%%"$t"*}"
}

# 새 사람 댓글 (#868) — 이 PC 에 작업 폴더와 작업지시서가 있는 이슈(issue/ · hotfix/ worktree)의 댓글을 GraphQL 한 번으로 읽는다(이슈마다 부르면 느림) · 읽기만(기준을 옮기지 않음)
#   watch_start [<번호>…]  → 조회를 백그라운드로 시작 · 번호를 주면 그 이슈만 · WATCH_N 에 대상
#   watch_wait             → 끝나길 기다려 $TMP/cw-<번호> 에 결과를 둠(빈 파일 = 새 댓글 없음 · 첫 줄 FAIL = 조회 실패 · 닫힌 이슈는 건너뜀)
WATCH_N=() WATCH_PID=""
watch_start() {
  local n w main_wt q=""
  WATCH_N=() WATCH_PID=""
  if [ "$#" -gt 0 ]; then WATCH_N=("$@")
  else
    main_wt="$(git worktree list --porcelain 2>/dev/null | sed -n '1s/^worktree //p')"
    while IFS=$'\t' read -r n w; do
      [ -n "$n" ] && [ -d "$w" ] && [ "$w" != "$main_wt" ] && [ -f "${w%/*}/handoff-$n.md" ] && WATCH_N+=("$n")
    done < <(git worktree list --porcelain 2>/dev/null | awk '/^worktree /{ w = substr($0, 10) } /^branch refs\/heads\/(issue|hotfix)\//{ b = substr($0, 19); sub(/^(issue|hotfix)\//, "", b); sub(/-.*/, "", b); print b "\t" w }' | sort -un)
  fi
  [ "${#WATCH_N[@]}" -gt 0 ] || return 0
  SEEN_BASE="$(git rev-parse --path-format=absolute --git-common-dir)"
  for n in "${WATCH_N[@]}"; do q="$q i$n: issue(number: $n) { state comments(last: 100) { nodes { id createdAt author { login } body } } }"; done
  rm -f "$TMP/cw-ok"
  ( gh_ api graphql -f query="query(\$o:String!,\$r:String!){repository(owner:\$o,name:\$r){$q}}" -F o="${REPO%%/*}" -F r="${REPO#*/}" \
      --jq '.data.repository | to_entries[] | .key as $k | .value | if . == null then [$k, "NULL"] | @tsv else ([$k, "STATE", .state] | @tsv), (.comments.nodes[]? | [$k, .id, .createdAt, (.author.login // "ghost"), ((.body | split("\n") | map(select(test("\\S"))) | (.[0] // "")) | gsub("[\t\r]"; " ") | .[0:300])] | @tsv) end' \
      > "$TMP/cw-raw.tsv" 2>/dev/null && : > "$TMP/cw-ok" ) &
  WATCH_PID=$!
}
watch_wait() {
  local n st rows
  [ -z "$WATCH_PID" ] || wait "$WATCH_PID" 2>/dev/null
  WATCH_PID=""
  [ "${#WATCH_N[@]}" -gt 0 ] || return 0
  if [ -e "$TMP/cw-ok" ]; then   # 한 번에 이슈별 파일로 나눔: cws-<번호> = 상태(OPEN · CLOSED · NULL) · cwr-<번호> = 댓글 줄
    awk -F'\t' -v d="$TMP" '{ k = substr($1, 2); if ($2 == "NULL") print "NULL" > (d "/cws-" k); else if ($2 == "STATE") print $3 > (d "/cws-" k); else { sub(/^[^\t]*\t/, ""); print > (d "/cwr-" k) } }' "$TMP/cw-raw.tsv"
  fi
  for n in "${WATCH_N[@]}"; do
    st=""; [ ! -e "$TMP/cw-ok" ] || [ ! -f "$TMP/cws-$n" ] || read -r st < "$TMP/cws-$n"
    case "$st" in OPEN) ;; CLOSED) : > "$TMP/cw-$n"; continue ;; *) echo FAIL > "$TMP/cw-$n"; continue ;; esac   # 닫힌 이슈는 건너뜀 · 상태를 못 읽으면 조회 실패
    rows=""; [ ! -f "$TMP/cwr-$n" ] || rows="$(<"$TMP/cwr-$n")"
    comments_watch "$n" "$rows" "$ME" > "$TMP/cw-$n"
  done
}

# 마일스톤: 번호 · 이름 · 상태 · 마감일 → $TMP/ms.tsv
fetch_ms() {
  local out
  out="$(gh_pages "repos/$REPO/milestones?state=all" '[.number, .title, .state, (.due_on // "")[0:10]] | map(tostring) | join("\t")')" || conn "마일스톤 목록을 끝까지 읽지 못했습니다"
  printf '%s\n' "$out" | grep . > "$TMP/ms.tsv" || : > "$TMP/ms.tsv"
}

# 완료 처리 코멘트가 있는 이슈 → $TMP/done (번호) — 닫힌 이슈 중 마일스톤이 배포-… 이거나 없는 것(AI 도구 변경 · #620)만 댓글을 본다
MARK='운영 반영 완료 · 배포-'
MARK_TOOL='운영 반영 완료 · AI 도구 변경'   # AI 도구 변경 완료 처리(tool-done · #327) 댓글의 머리말
has_done_comment() {  # has_done_comment <번호> → 0 있음 (배포 완료 처리 또는 AI 도구 변경 완료 처리)
  local r; r="$(gh_pages "repos/$REPO/issues/$1/comments" "if ((.body | startswith(\"$MARK\")) or (.body | startswith(\"$MARK_TOOL\"))) then \"Y\" else \"N\" end" 2>/dev/null)" || return 1
  grep -q '^Y$' <<< "$r"
}
fetch_done() {
  : > "$TMP/done"
  local n
  while read -r n; do [ -n "$n" ] || continue; if has_done_comment "$n"; then echo "$n" >> "$TMP/done"; fi; done \
    < <(awk -F'\t' '$2 == "closed" && ($11 ~ /^배포-/ || $11 == "") { print $1 }' "$TMP/issues.tsv")
}

# ---- 정리를 건너뛴 이슈 기록 (#398) — git 공용 폴더(어느 작업 폴더에서 실행해도 같은 파일) · 한 줄에 번호 하나 ----
# 헛도는 프로그램 보이기 (#1291) — 한 시간 넘게 돌며 쓴 CPU 시간이 지난 시간의 절반 이상인 셸 도구(bash · node · java 등)를 한 줄씩 보인다. 읽기만 — 어떤 프로그램도 끄지 않는다.
#   없으면 아무것도 내지 않음 · 목록을 읽지 못하면 「확인 못 함」 한 줄 · 언제나 0 으로 끝남 · Windows(Git Bash)가 아니면 조용히 건너뜀.
#   잣대: 켜 둔 개발 서버 · 백신 · 앱은 평소 0.3 아래(잰 값 0.02 ~ 0.22)이고 빈 명령이 코어 하나를 내내 쓰면 1.0 이다. 평생 평균이라 방금 헛돌기 시작한 것은 늦게 보인다.
#   명령줄은 비밀값이 섞일 수 있어(지침 1장 8 · 주소 안의 토큰 · -p값 · -u 이름:값 등) 그대로 보이지 않는다 — 프로그램 이름과 스크립트 파일 이름(경로 뺀 이름)만 보인다.
#   스크립트 파일은 옵션(-로 시작) 뒤 첫 낱말이 파일 이름 모양(글자 · 숫자 · . _ - 와 .sh · .py · .js · .jar 등)일 때만이고, 아니면(`python -` · `bash -c …` 포함) 「(글 생략)」.
#   BUSY_PROCS_FILE=<파일> — 목록을 그 파일에서 읽는다(시험용 · 줄 모양: 번호<TAB>지난 초<TAB>쓴 CPU 초<TAB>시작 MM-DD HH:MM<TAB>이름<TAB>명령줄<TAB>부모 번호)
#   목록은 한 번만 읽는다 — procs_read 가 변수 PROCS 에 담고 busy_report(헛도는 것) · left_report(닫힌 이슈 폴더에 남은 것 · #1390)가 같은 셸에서 같이 쓴다(명령 글이 섞여 있어 파일로 쓰지 않음). PROCS_RC: 0 읽음 · 1 못 읽음 · 2 건너뜀
SCRIPT_AWK='
    function script(c,   n, t, i, b) {   # 명령줄 → 스크립트 파일 이름 또는 「(글 생략)」 · 인자가 없으면 빈 값
      if (c ~ /^"/) sub(/^"[^"]*" */, "", c); else sub(/^[^ ]+ */, "", c)
      if (c == "") return ""
      n = split(c, t, " ")
      for (i = 1; i <= n; i++) {
        if (t[i] == "") continue
        if (t[i] ~ /^-/) { if (tolower(t[i]) ~ /^(-|-c|-e|-m|-p|--eval|--print|-command|-encodedcommand|-enc)$/) return "(글 생략)"; continue }
        b = t[i]; gsub(/["\047]/, "", b); sub(/^.*[\/\\]/, "", b)
        return (b ~ /^[A-Za-z0-9._-]+\.(sh|bash|py|js|mjs|cjs|ts|jar|ps1|cmd|bat)$/) ? b : "(글 생략)"
      }
      return "(글 생략)"
    }'
PROCS="" PROCS_RC=2
procs_read() {
  local raw
  if [ -n "${BUSY_PROCS_FILE:-}" ]; then raw="$(cat "$BUSY_PROCS_FILE" 2>/dev/null)" || raw=""
  else
    case "$(uname -s 2>/dev/null)" in MINGW*|MSYS*) ;; *) PROCS="" PROCS_RC=2; return 0 ;; esac
    raw="$(timeout 15 powershell.exe -NoProfile -NonInteractive -Command '$n = Get-Date; Get-CimInstance Win32_Process -Property ProcessId,Name,CreationDate,KernelModeTime,UserModeTime,CommandLine,ParentProcessId | Where-Object { $_.CreationDate } | ForEach-Object { "{0}`t{1:F0}`t{2:F0}`t{3:MM-dd HH:mm}`t{4}`t{5}`t{6}" -f $_.ProcessId, ($n - $_.CreationDate).TotalSeconds, (($_.KernelModeTime + $_.UserModeTime) / 1e7), $_.CreationDate, $_.Name, (($_.CommandLine -replace "\s+", " ")), $_.ParentProcessId }' 2>/dev/null)" || raw=""
  fi
  PROCS="${raw//$'\r'/}"; PROCS_RC=0; [ -n "$raw" ] || PROCS_RC=1
  return 0
}
busy_report() {
  local out
  [ "$PROCS_RC" != 2 ] || return 0
  if [ "$PROCS_RC" != 0 ]; then echo "한 시간 넘게 CPU 를 쓰는 프로그램: 확인 못 함 (프로그램 목록을 읽지 못함)"; return 0; fi
  out="$(printf '%s\n' "$PROCS" | awk -F'\t' "$SCRIPT_AWK"'
    $1 + 0 > 4 && $2 + 0 > 3600 && $3 + 0 >= ($2 + 0) / 2 && tolower($5) ~ /^(bash|sh|node|java|javaw|python|python3|py|git|powershell|pwsh|cmd)(\.exe)?$/ {
      s = script($6)
      printf "  번호 %s · 시작 %s · CPU %.1f시간 · %s%s\n", $1, $4, $3 / 3600, $5, (s == "" ? "" : " " s)
    }' 2>/dev/null)" || { echo "한 시간 넘게 CPU 를 쓰는 프로그램: 확인 못 함 (목록을 읽다 실패)"; return 0; }
  [ -n "$out" ] || return 0
  echo "⚠ 한 시간 넘게 CPU 를 쓰는 프로그램 $(printf '%s\n' "$out" | grep -c .)개 — 끄지 않음 · 끝난 일의 것이면 사람이 확인하고 끈다"
  printf '%s\n' "$out"
  return 0
}
# 끝난 이슈 폴더에 남은 프로그램 (#1390) — 명령 글에 <작업 폴더 자리>/<번호> · out-<번호> · thread-<번호> 가 든 셸 도구와 그 자식(부모보다 늦게 시작한 것). 보이기만 — 끄지 않는다.
#   빼는 것: 이 명령 자신 · 위 프로세스 · 시작한 지 3분이 안 된 것(방금 돌린 명령의 글에 경로가 든 것). 누가 띄웠는지는 가르지 않는다.
left_self() {   # 자신과 위 프로세스의 Windows 번호 (첫 번째 = 자신 · Git Bash 가 아니면 빈 값)
  local p=$$ w i=0 out=""
  while [ "$p" -gt 1 ] 2>/dev/null && [ "$i" -lt 30 ] && [ -r "/proc/$p/winpid" ]; do
    read -r w < "/proc/$p/winpid" || break; out="$out $w"; read -r p < "/proc/$p/ppid" || break; i=$((i+1))
  done
  printf '%s' "$out"
}
left_rows() {   # left_rows <작업 폴더 자리> <번호…> → 「표시<TAB>번호<TAB>시작<TAB>이름」
  local base="$1"; shift
  local self; self="$(left_self)"
  printf '%s\n' "$PROCS" | LEFT_BASE="$base" LEFT_NUMS="$*" LEFT_SELF="$self" awk -F'\t' "$SCRIPT_AWK"'
    function norm(p) { p = tolower(p); gsub(/\\/, "/", p); gsub(/\/\/+/, "/", p); return p }
    function refs(c,   i, k, s, r, m, n, x, out) {   # 명령 글에 든 이슈 번호들 " 1 2"
      out = ""
      for (k = 1; k <= nv; k++) {
        s = c
        while ((i = index(s, v[k] "/")) > 0) {
          r = substr(s, i + length(v[k]) + 1); s = substr(s, i + 1)
          if (!match(r, /^(out-|thread-)?[0-9]+/)) continue
          m = substr(r, 1, RLENGTH); x = substr(r, RLENGTH + 1, 1)
          if (x != "" && x !~ /[\/ "\047;:)&|]/) continue
          n = m; sub(/^[a-z]+-/, "", n)
          if (index(out " ", " " n " ") == 0) out = out " " n
        }
      }
      return out
    }
    BEGIN {
      b = norm(ENVIRON["LEFT_BASE"]); sub(/\/$/, "", b)
      if (b ~ /^\/mnt\/[a-z]\//) b = substr(b, 6, 1) ":" substr(b, 7); else if (b ~ /^\/[a-z]\//) b = substr(b, 2, 1) ":" substr(b, 3)
      v[nv = 1] = b
      if (b ~ /^[a-z]:\//) { v[++nv] = "/" substr(b, 1, 1) substr(b, 3); v[++nv] = "/mnt/" substr(b, 1, 1) substr(b, 3) }
      n = split(ENVIRON["LEFT_NUMS"], t, " "); for (i = 1; i <= n; i++) want[t[i]] = 1
      n = split(ENVIRON["LEFT_SELF"], t, " "); for (i = 1; i <= n; i++) { up[t[i]] = 1; if (i == 1) me = t[i] }
      tool = "^(bash|sh|node|java|javaw|python|python3|py|git|powershell|pwsh|cmd|esbuild|wsl)(\\.exe)?$"
    }
    $1 + 0 > 4 { c++; id[c] = $1; sec[$1] = $2 + 0; st[c] = $4; nm[c] = $5; cmd[c] = $6; par[$1] = $7 }
    END {
      for (i = 1; i <= c; i++) {
        p = id[i]; q = p
        for (d = 0; d < 30 && q != ""; d++) { if (q == me) { mine[p] = 1; break }; q = par[q] }
        if (!(p in up) && !(p in mine) && tolower(nm[i]) ~ tool) { r = refs(norm(cmd[i])); if (r != "") tag[p] = r }
      }
      do {
        more = 0
        for (i = 1; i <= c; i++) {
          p = id[i]; q = par[p]
          if (!(p in tag) && !(p in up) && !(p in mine) && (q in tag) && sec[p] <= sec[q]) { tag[p] = tag[q]; more = 1 }
        }
      } while (more)
      for (i = 1; i <= c; i++) {
        p = id[i]; if (!(p in tag) || sec[p] < 180 || tolower(nm[i]) !~ tool) continue
        n = split(tag[p], t, " "); hit = ""; other = 0
        for (k = 1; k <= n; k++) if (t[k] in want) hit = t[k]; else other = 1
        if (hit == "") continue
        s = script(cmd[i])
        printf "%s\t%s\t%s\t%s%s\n", (other ? "모름(여러 이슈 폴더)" : "#" hit), p, st[i], nm[i], (s == "" || s == "(글 생략)" ? "" : " " s)
      }
    }' 2>/dev/null
}
left_report() {   # left_report <list|close|status> <번호…> — list 는 busy_report 뒤(못 읽음은 거기서 알림) · close 는 혼자 · status 는 한 줄
  local mode="$1" main base rows note=""; shift
  [ "$#" -gt 0 ] || return 0
  [ "$PROCS_RC" != 2 ] || return 0
  if [ "$PROCS_RC" != 0 ]; then [ "$mode" != close ] || echo "폴더에 남은 프로그램: 확인 못 함 (프로그램 목록을 읽지 못함)"; return 0; fi
  main="$(git worktree list --porcelain 2>/dev/null | sed -n '1s/^worktree //p')"
  base="$(gh_wt_base "$main" 2>/dev/null)" || { echo "폴더에 남은 프로그램: 모름 (작업 폴더 자리를 정할 수 없음)"; return 0; }
  rows="$(left_rows "$base" "$@")" || { echo "폴더에 남은 프로그램: 확인 못 함 (목록을 읽다 실패)"; return 0; }
  [ -n "$rows" ] || return 0
  ! gh_wt_foreign "$base" "$main" >/dev/null 2>&1 || note=" · 어느 레포 것인지 모름(작업 폴더 자리를 다른 레포와 같이 씀)"
  if [ "$mode" = status ]; then
    echo "⚠ 닫힌 이슈의 폴더를 쓰는 프로그램 $(grep -c . <<< "$rows")개 — $(awk -F'\t' '!($1 in a) { o[++n] = $1 } { a[$1] = a[$1] " " $2 } END { for (i = 1; i <= n; i++) printf "%s%s(번호%s)", (i > 1 ? " · " : ""), o[i], a[o[i]] }' <<< "$rows") · 끄지 않음 · 누가 띄웠는지는 모름$note"
  else
    echo "⚠ 닫힌 이슈의 폴더를 쓰는 프로그램 $(grep -c . <<< "$rows")개 — 끄지 않음 · 누가 띄웠는지는 모름$note"
    awk -F'\t' '{ printf "  %s · 번호 %s · 시작 %s · %s\n", $1, $2, $3, $4 }' <<< "$rows"
  fi
  return 0
}
# 완료 조건 체크 뒤 다음 할 일 한 줄 (#1390) — 창 닫기는 prod 머지 뒤(3.16-5). 이슈 브랜치에 prod 에 없는 커밋이 있으면(PR 을 나눠 올리는 이슈) 닫기 · 완료 처리를 권하지 않는다.
#   방금(10분 안) prod 와 그 이슈 브랜치를 받았으면 다시 받지 않는다 — 단 prod 에서 그 이슈 커밋을 못 찾으면 한 번 받고 다시 본다.
check_next() {   # check_next <번호> <남은 미체크 수>
  local n="$1" tail="" fh got=0 subj refs left files own
  [ "$2" = 0 ] || tail=" · 미체크 $2개"
  say() { echo "$1$tail"; }
  fh="$(git rev-parse --git-path FETCH_HEAD 2>/dev/null)"
  if [ -n "$(find "$fh" -mmin -10 2>/dev/null)" ] && grep -q "branch 'prod' of" "$fh" && grep -qE "branch '(issue|hotfix)/$n-" "$fh"; then :
  else git fetch --quiet origin 2>/dev/null || { say "다음: 확인 못 함 (prod 를 받지 못함) — 완료 조건 체크는 끝남"; return 0; }; got=1; fi
  subj="$(git log --no-merges --format=%s origin/prod 2>/dev/null)" || { say "다음: 확인 못 함 (origin/prod 가 없음) — 완료 조건 체크는 끝남"; return 0; }
  if ! grep -q "^#$n " <<< "$subj" && [ "$got" = 0 ]; then
    git fetch --quiet origin 2>/dev/null || { say "다음: 확인 못 함 (prod 를 받지 못함) — 완료 조건 체크는 끝남"; return 0; }
    subj="$(git log --no-merges --format=%s origin/prod)"
  fi
  refs="$(git for-each-ref --format='%(refname)' "refs/heads/issue/$n-*" "refs/heads/hotfix/$n-*" "refs/remotes/origin/issue/$n-*" "refs/remotes/origin/hotfix/$n-*" 2>/dev/null)"
  [ -n "$refs" ] || { say "다음: 확인 못 함 (#$n 이슈 브랜치가 안 보임) — 완료 조건 체크는 끝남"; return 0; }
  # shellcheck disable=SC2086
  left="$(git log --no-merges --format=%H $refs --not origin/prod 2>/dev/null)" || { say "다음: 확인 못 함 (#$n 이슈 브랜치를 읽지 못함) — 완료 조건 체크는 끝남"; return 0; }
  # 말하는 수와 AI 도구 변경인지는 이 이슈의 커밋(#번호)만 — 앞 이슈 위에 쌓으면 남은 커밋에 앞 이슈 것이 섞인다. prod 와 브랜치를 git log 한 번으로 읽는다
  # shellcheck disable=SC2086
  files="$(git -c core.quotepath=false log --no-merges --no-renames --name-only --format='%x01%s' -E --grep="^#$n( |\$)" origin/prod $refs 2>/dev/null \
    | awk -v a="#$n" '/^\001/ { s = substr($0, 2); on = (s == a || index(s, a " ") == 1); if (on) print "@"; next } on && NF')"
  own="$(grep -c '^@' <<< "$files" || true)"
  files="$(grep -v '^@' <<< "$files" || true)"
  if [ "$own" = 0 ]; then say "다음: 이 이슈의 커밋이 없음 — 창 닫기 · 완료 처리를 권하지 않음"
  elif [ -n "$left" ] || ! grep -q "^#$n " <<< "$subj"; then
    # 막는 판정은 남은 모든 커밋 · 수는 이 이슈 것만(0 이면 수를 말하지 않음)
    # shellcheck disable=SC2086
    left="$(git log --no-merges --format=%s $refs --not origin/prod 2>/dev/null | grep -cE "^#$n( |\$)" || true)"
    if [ "$left" = 0 ]; then left="운영에 없는 커밋이 있음"; else left="남은 커밋 ${left}개"; fi
    if tool_only_files < <(printf '%s\n' "$files"); then say "다음: 운영에 아직 없음 — ${left} · 마지막 PR 이 운영에 들어간 뒤"
    else say "다음: ${left} — 창 닫기는 마지막 PR 이 운영에 들어간 뒤 (qa 에 들어가 보고까지 끝났으면 프로세스만 끈다)"; fi
  elif ! tool_only_files < <(printf '%s\n' "$files"); then say "다음(묻지 않고): 이슈 세션 닫기 — 작업 폴더 · 브랜치 정리는 배포 완료 처리 때"
  elif [ "$OWNER" = 1 ]; then say "다음(묻지 않고): 이슈 세션 닫기 → bash scripts/issues.sh finish $n"
  else say "다음(묻지 않고): 이슈 세션 닫기 (완료 처리 issues.sh finish $n 은 릴리스 담당)"; fi
  return 0
}
pending_file() { printf '%s/cleanup-pending' "$(git rev-parse --path-format=absolute --git-common-dir)"; }
pending_list() { local f; f="$(pending_file)"; [ ! -f "$f" ] || tr -d '\r' < "$f" | grep -xE '[0-9]+' | sort -un; }
pending_set() {   # pending_set <번호> <1 남김 · 0 지움>
  local f rest; f="$(pending_file)"
  rest="$(pending_list | grep -vx "$1")"
  [ "$2" = 0 ] || rest="$rest${rest:+$'\n'}$1"
  if [ -n "$rest" ]; then printf '%s\n' "$rest" > "$f"; else rm -f "$f"; fi || echo "주의: 정리 기록을 쓰지 못함: $f" >&2
}
cleanup_one() {   # cleanup_one <번호> — 정리하고 결과를 기록 · 건너뛰면 1
  if gh_issue_cleanup "$1"; then pending_set "$1" 0; else pending_set "$1" 1; return 1; fi
}

# ---- 에픽 줄 옮기기 (#726) — 닫은 이슈의 에픽 「남은 일」 줄을 「끝난 일」로(「운영 반영」 칸 = 두 번째 인자). 실패해도 완료 처리는 계속 · 끝에 알린다 ----
EPIC_FAILS=() EPIC_ON=""
epic_done_one() {   # epic_done_one <번호> <YYYY-MM-DD> — 에픽이 없으면 조용히 지나감 · 실패는 EPIC_FAILS 에 모음
  local out rc
  EPIC_ON="$2"
  out="$(bash "$HERE/epic.sh" done "$1" ${2:+--on "$2"} --yes 2>&1)"; rc=$?
  if [ "$rc" != 0 ]; then EPIC_FAILS+=("$1"); echo "  #$1 에픽 줄 옮기기 실패(종료 $rc) — 완료 처리는 계속:"; printf '%s\n' "$out" | tail -3 | sed 's/^/    /'; return 0; fi
  grep -qF '에픽 없음 — 할 일 없음' <<< "$out" && return 0
  printf '%s\n' "$out" | grep -E '^  - |^닫을 수 있음' | sed "s/^/  #$1 에픽: /; s/에픽:   - /에픽: /"
  return 0
}
epic_fail_notice() {
  [ "${#EPIC_FAILS[@]}" = 0 ] || { echo "주의: 에픽 줄 옮기기 실패 ${#EPIC_FAILS[@]}건(#${EPIC_FAILS[*]// /, #}) — 완료 처리는 끝남. 다시: $(for f in "${EPIC_FAILS[@]}"; do printf 'bash scripts/epic.sh done %s %s--yes ; ' "$f" "${EPIC_ON:+--on $EPIC_ON }"; done)"; }
  return 0
}

# 열린 PR 한 번 조회 → $TMP/prs.tsv (번호 · 대상 · 브랜치 · 초안 · mergeable · 보류 · 마지막 변경 · 연 때와 마지막 커밋 중 늦은 것) · 실패하면 빈 파일 · 1
prs_fetch() {
  gh_ api graphql -f query='query($o:String!,$r:String!){repository(owner:$o,name:$r){pullRequests(states:OPEN,first:100){nodes{number updatedAt createdAt commits(last:1){nodes{commit{committedDate}}} headRefName baseRefName isDraft mergeable comments(last:30){nodes{body}} reviews(last:30){nodes{body}}}}}}' \
    -F o="${REPO%%/*}" -F r="${REPO#*/}" \
    --jq '.data.repository.pullRequests.nodes[] | [.number, .baseRefName, .headRefName, (.isDraft | tostring), .mergeable, (([.comments.nodes[]?, .reviews.nodes[]? | .body | select(startswith("릴리스 담당 보류"))] | length > 0) | tostring), .updatedAt, ([.createdAt, .commits.nodes[]?.commit.committedDate] | max)] | @tsv' \
    > "$TMP/prs.tsv" 2>/dev/null || { : > "$TMP/prs.tsv"; return 1; }
}

# ---- 누구 차례 (#1294) — status 와 status --turn 이 같은 함수를 부름. 읽기만 · 네트워크 없음(부르는 쪽이 받은 $TMP/issues.tsv · prs.tsv 와 이 PC 의 git · 파일)
#   turn_section <이슈 목록 1 읽음 · 0 못 읽음> <PR 목록 1|0> · 폴더 · 이슈마다 프로그램을 띄우지 않음(git · stat 몇 번)
turn_section() {
  local iok="$1" pok="$2" l r n w b d i main="" base="" has_prod=0 has_qa=0 gok_c=1 gok_q=1 re_br='^refs/heads/(issue|hotfix)/([0-9]+)-' re_num='^[0-9]+$'
  local -a DIR=()   # 번호를 색인으로 — 돌 때 번호 순 (sort 를 띄우지 않음)
  local -A OPEN=() TITLE=() PRT=() BAD=() LAST=() PRODHAS=() PRODLEFT=() QAHAS=() QALEFT=() QAAT=() PRODAT=() PRAT=() PRKEEP=() MT=()
  local -a files=()
  echo; echo "[누구 차례 — 작업 폴더 · 보고를 받았는지는 알 수 없음 · 마지막으로 받은 origin/prod · qa 기준]"
  [ "$iok" = 1 ] || echo "  이슈 목록 확인 못 함 — 닫힌 이슈의 폴더도 섞여 보일 수 있음"
  local src=/dev/null; [ "$iok" != 1 ] || src="$TMP/issues.tsv"
  while IFS= read -r l; do
    n="${l%%$'\t'*}"; r="${l#*$'\t'}"; [ "${r%%$'\t'*}" = open ] || continue
    OPEN[$n]=1; for ((i = 0; i < 10; i++)); do r="${r#*$'\t'}"; done; TITLE[$n]=" ${r%%$'\t'*}"
  done < "$src"
  if [ "$pok" = 1 ]; then
    local re_h='^(issue|hotfix|conflict)/([0-9]+)-'
    while IFS=$'\t' read -r i b r _ _ l _ d; do
      [[ "$r" =~ $re_h ]] || continue; n=$((10#${BASH_REMATCH[2]}))
      [[ ! "$d" > "${PRAT[$n]:-}" ]] || PRAT[$n]="$d"   # 연 때 · 마지막 커밋 중 늦은 것(UTC ISO · 댓글로는 안 바뀜)
      { [ "$l" != true ] && [ "$b" != dev ]; } || PRKEEP[$n]=1   # 보류한 PR · 남은 dev PR 은 묶지 않음
      case " ${PRT[$n]:-} " in *" $b "*) ;; *) PRT[$n]="${PRT[$n]:-}${PRT[$n]:+ }$b" ;; esac
    done < "$TMP/prs.tsv"
  fi
  # 작업 폴더 — 첫 항목은 원래 레포 폴더. 같은 번호가 둘이면 이름이 번호인 폴더
  git worktree list --porcelain > "$TMP/wtl" 2>/dev/null || { echo "  확인 못 함 — 작업 폴더 목록을 읽지 못함"; return 0; }
  w="" b="" r=""
  while IFS= read -r l; do
    case "$l" in
      "worktree "*) w="${l#worktree }"; b="" r="" ;;
      "HEAD "*) r="${l#HEAD }" ;;
      "branch "*) b="${l#branch }" ;;
      "") [ -n "$w" ] || continue
          if [ -z "$main" ]; then main="$w"; base="$(gh_wt_base "$main" 2>/dev/null)"; base="${base//\\//}"
          else
            n=""; d="${w##*/}"
            if [[ "$b" =~ $re_br ]]; then n="${BASH_REMATCH[2]}"
              if [ -z "${DIR[$n]:-}" ] || [ "$d" = "$n" ]; then DIR[$n]="$w"; unset "BAD[$n]"; [ -f "$w/.git" ] || BAD[$n]="작업 폴더가 없거나 깨짐"; [ -n "${r//0/}" ] || BAD[$n]="브랜치를 읽지 못함"; fi
            elif [[ "$d" =~ $re_num ]] && [ -n "$base" ] && [ "${w%/*}" -ef "$base" ] && [ -z "${DIR[$d]:-}" ]; then DIR[$d]="$w"; BAD[$d]="이슈 브랜치가 아님"; fi
          fi
          w="" ;;
    esac
  done < "$TMP/wtl"   # porcelain 은 항목마다 빈 줄로 끝남
  # git 이 모르는 번호 폴더 — 열린 이슈 것만(닫힌 이슈의 남은 폴더는 여기서 보이지 않음)
  if [ -n "$base" ] && [ "$iok" = 1 ]; then
    for w in "$base"/*/; do w="${w%/}"; d="${w##*/}"
      [[ "$d" =~ $re_num ]] && [ -z "${DIR[$d]:-}" ] && [ -n "${OPEN[$d]:-}" ] || continue
      DIR[$d]="$w"; BAD[$d]="git 작업 폴더가 아님"
    done
  fi
  # 이 이슈 커밋 = 제목 「#번호 …」 인 비머지 커밋(이어 쌓은 선행 이슈의 커밋은 세지 않음)
  # git log 를 나란히 (Windows 는 프로그램 하나 띄우는 값이 커서 차례로 돌리면 더 느림). 하나가 실패하면 그것에 기대는 판정만 「확인 못 함」 · 묶지 않음
  local has
  local -a k=()
  has="$(git for-each-ref --format='%(refname)' refs/remotes/origin/prod refs/remotes/origin/qa 2>/dev/null)"
  case "$has" in *origin/prod*) has_prod=1 ;; esac
  case "$has" in *origin/qa*) has_qa=1 ;; esac
  tlog() { local f="$TMP/tl-$1" tag="$2"; shift 2; { git log "$@" > "$f" 2>/dev/null || echo "FAIL $tag" >> "$f"; } & }
  # qa · prod 에 든 때 = 그 대상의 PR 머지 커밋(본문 「연결 이슈: #번호」) — 충돌을 임시 브랜치에서 풀면 이슈 브랜치에는 새 커밋이 없음
  if [ "$has_prod" = 1 ]; then
    tlog prod c --no-merges --format='P %ct %s' origin/prod
    tlog prodat c --merges --format='%x01MP %ct %s%n%b' origin/prod
    k=(--not origin/prod)
  fi
  if [ "$has_qa" = 1 ]; then
    tlog qa q --no-merges --format='Q %ct %s' origin/qa
    tlog qaat q --merges --format='%x01MQ %ct %s%n%b' origin/qa
    tlog left-qa q --no-merges --format='q %ct %s' --branches='issue/*' --branches='hotfix/*' --not origin/qa
  fi
  tlog left-prod c --no-merges --format='p %ct %s' --branches='issue/*' --branches='hotfix/*' ${k[@]+"${k[@]}"}
  wait $(jobs -p) 2>/dev/null
  awk '
      $1 == "FAIL" { print "FAIL", $2; next }
      substr($0, 1, 1) == "\001" { kind = substr($1, 2); at = $2 + 0; to = (kind == "MQ" ? "qa" : "prod"); keep = (index($0, "→ " to) > 0 && index($0, "동기화") == 0); next }
      $1 == "연결" { if (keep && match($0, /#[0-9]+/)) { n = substr($0, RSTART + 1, RLENGTH - 1); if (at > m[kind " " n]) m[kind " " n] = at } next }
      ($1 == "P" || $1 == "p" || $1 == "Q" || $1 == "q") && $3 ~ /^#[0-9]+$/ { n = substr($3, 2); if ($2 + 0 > last[n]) last[n] = $2 + 0; f[$1 " " n] = 1 }
      END { for (n in last) print n, last[n], (("P " n) in f), (("p " n) in f), (("Q " n) in f), (("q " n) in f), m["MQ " n] + 0, m["MP " n] + 0 }' "$TMP"/tl-* > "$TMP/turn-log" || gok_c=0
  while read -r n l r i b d f t; do
    if [ "$n" = FAIL ]; then [ "$l" = q ] && gok_q=0 || gok_c=0; continue; fi
    LAST[$n]="$l"; [ "$r" = 0 ] || PRODHAS[$n]=1; [ "$i" = 0 ] || PRODLEFT[$n]=1; [ "$b" = 0 ] || QAHAS[$n]=1; [ "$d" = 0 ] || QALEFT[$n]=1; QAAT[$n]="$f"; PRODAT[$n]="$t"
  done < "$TMP/turn-log"
  # 지시 파일 — 시각은 stat 한 번
  for n in "${!DIR[@]}"; do w="${DIR[$n]%/*}"
    for d in "$w/prompt-$n.txt" "$w/first-$n.txt"; do [ ! -e "$d" ] || files+=("$d"); done
  done
  if [ "${#files[@]}" -gt 0 ]; then
    while read -r r d; do MT["$d"]="$r"; done < <(stat -c '%Y %n' "${files[@]}" 2>/dev/null)
  fi
  local TZ=KST-9; export TZ
  local t pf ff f stage line at later cell pr why iso after qa_after
  : > "$TMP/turn-1"; : > "$TMP/turn-2"; : > "$TMP/turn-3"; : > "$TMP/turn-4"
  local g_pr="" g_qa="" g_open="" g_done="" shown=0
  for n in "${!DIR[@]}"; do
    [ "$iok" != 1 ] || [ -n "${OPEN[$n]:-}" ] || continue
    shown=$((shown+1)); why="${BAD[$n]:-}"
    f="" t="" stage=""
    if [ -z "$why" ]; then
      w="${DIR[$n]%/*}"; pf="$w/prompt-$n.txt"; ff="$w/first-$n.txt"
      [ ! -e "$pf" ] || f="$pf"
      [ ! -e "$ff" ] || { [ -n "$f" ] && [ "${MT[$f]:-0}" -ge "${MT[$ff]:-0}" ]; } || f="$ff"
      if [ -n "$f" ]; then
        t="${MT[$f]:-}"
        if [ -z "$t" ] || [ ! -f "$f" ] || [ ! -s "$f" ]; then why="지시 파일을 읽지 못함"
        elif [ "$f" = "$ff" ]; then stage="첫 지시"
        else
          i=0
          while [ "$i" -lt 4 ] && IFS= read -r line; do i=$((i+1))
            case "$line" in "#$n 이슈 세션 지시 — "*) stage="${line#"#$n 이슈 세션 지시 — "}"; stage="${stage%$'\r'}"; stage="${stage%% — *}"; break ;; esac
          done < "$f" 2>/dev/null
          [ -n "$stage" ] || why="지시 파일에 단계 줄이 없음"
        fi
      fi
    fi
    if [ -n "$why" ]; then echo "  #$n${TITLE[$n]:-} — 확인 못 함 ($why)" >> "$TMP/turn-1"; continue; fi
    later=0; [ -z "$t" ] || [ "${LAST[$n]:-0}" -le "$t" ] || later=1
    pr="${PRT[$n]:-}"
    # 묶는 것은 기다리는 것이 확실할 때만 — 나머지는 한 줄
    if [ -n "$pr" ] && [ -z "${PRKEEP[$n]:-}" ] && [ -n "$t" ] && { [ "$stage" = "dev 반영" ] || [ "$stage" = "prod PR" ]; }; then
      printf -v iso '%(%Y-%m-%dT%H:%M:%SZ)T' $((t - 32400))   # TZ=KST-9 에서 9시간 빼면 UTC 표기
      if [[ "${PRAT[$n]:-}" > "$iso" ]]; then g_pr="$g_pr #$n(${pr// / · })"; continue; fi
    fi
    if [ -z "$pr" ] && [ "$gok_c" = 1 ] && [ -n "${PRODHAS[$n]:-}" ] && [ -z "${PRODLEFT[$n]:-}" ]; then
      if [ "$stage" = 마무리 ]; then g_done="$g_done #$n"; continue; fi
      # 운영에 든 뒤에 새로 시킨 것은 묶지 않음 (든 때를 못 찾으면 지시 뒤 커밋이 있을 때만)
      after=0
      if [ -z "$t" ]; then after=1; elif [ "${PRODAT[$n]:-0}" != 0 ]; then [ "${PRODAT[$n]}" -le "$t" ] || after=1; else after=$later; fi
      [ "$after" = 0 ] || { g_open="$g_open #$n"; continue; }
    fi
    qa_after=""
    if [ -z "$pr" ] && [ "$gok_c" = 1 ] && [ "$gok_q" = 1 ] && [ -z "${PRODHAS[$n]:-}" ] && [ -n "${QAHAS[$n]:-}" ] && [ -z "${QALEFT[$n]:-}" ] && [ -n "$t" ] && [ "${QAAT[$n]:-0}" -gt "$t" ]; then
      # 새로 시킨 일 뒤에 커밋이 없으면 옛 PR 이 머지된 것 — 묶지 않음
      if [ "$later" = 0 ] && { [ "$stage" = 재작업 ] || [ "$stage" = "계획 승인" ]; }; then printf -v qa_after ' · 지시 뒤 qa 에 듦 %(%m-%d %H:%M)T' "${QAAT[$n]}"
      else g_qa="$g_qa #$n"; continue; fi
    fi
    if [ "$pok" != 1 ]; then cell="PR 확인 못 함"; elif [ -n "$pr" ]; then cell="PR 열림(${pr// / · })"; else cell="PR 없음"; fi
    if [ "$gok_c" != 1 ]; then
      at="지시 없음"; [ -z "$t" ] || { printf -v at '%(%m-%d %H:%M)T' "$t"; at="지시 $stage $at"; }
      echo "  #$n${TITLE[$n]:-} · $at · 커밋 확인 못 함 · $cell" >> "$TMP/turn-1"; continue
    fi
    if [ -z "$t" ]; then
      at="커밋 없음"; [ -z "${LAST[$n]:-}" ] || { printf -v at '%(%m-%d %H:%M)T' "${LAST[$n]}"; at="커밋 $at"; }
      echo "  #$n${TITLE[$n]:-} · 지시 없음 · $at · $cell" >> "$TMP/turn-4"; continue
    fi
    printf -v at '%(%m-%d %H:%M)T' "$t"
    if [ "$later" = 1 ]; then printf -v line '%(%m-%d %H:%M)T' "${LAST[$n]}"; echo "  #$n${TITLE[$n]:-} · 지시 $stage $at · 지시 뒤 커밋 $line · $cell" >> "$TMP/turn-2"
    else echo "  #$n${TITLE[$n]:-} · 지시 $stage $at · 지시 뒤 커밋 없음 · $cell$qa_after" >> "$TMP/turn-3"; fi
  done
  cat "$TMP/turn-1" "$TMP/turn-2" "$TMP/turn-3" "$TMP/turn-4"
  local nopr=""; [ "$pok" = 1 ] || nopr=" · PR 확인 못 함"
  [ -z "$g_open" ] || echo "  운영에 들어감 · 마무리 지시 전$nopr:$g_open"
  [ -z "$g_pr" ] || echo "  PR 올라옴:$g_pr"
  [ -z "$g_qa" ] || echo "  qa 에 들어감${nopr:- · PR 없음}:$g_qa"
  [ -z "$g_done" ] || echo "  운영에 들어감 · 마무리 지시함(완료 조건 · 닫기는 status 전체)$nopr:$g_done"
  [ "$shown" -gt 0 ] || echo "  없음"
}
turn_only() {   # status --turn — 조회 두 가지를 나란히 (열린 이슈 · 열린 PR)
  local iok=1 pok=1 pid
  prs_fetch & pid=$!
  if gh_pages "repos/$REPO/issues?state=open" "if .pull_request then \"PR\" else ($ROW) end" > "$TMP/open-raw" 2>/dev/null; then
    grep -v '^PR$' "$TMP/open-raw" > "$TMP/issues.tsv"
  else iok=0; fi
  wait "$pid" || pok=0
  [ "$pok" = 1 ] || echo "주의: 열린 PR 을 읽지 못함 — PR 칸은 「확인 못 함」"
  turn_section "$iok" "$pok"
}

# ---- 진행 단계 (git) ----
stages() {   # NO_FETCH=1 이면 방금 받은 것으로 본다 (start.sh · #474)
  [ "${NO_FETCH:-0}" = 1 ] || git fetch --quiet --prune origin 2>/dev/null || echo "주의: git fetch 실패 — 마지막으로 받은 브랜치 기준" >&2
  local b
  for b in prod qa dev; do
    if git rev-parse --verify --quiet "origin/$b" >/dev/null; then
      git log --no-merges --format=%s "origin/$b" | grep -oE '^#[0-9]+' | tr -d '#' | sort -u > "$TMP/in-$b"
    else : > "$TMP/in-$b"; fi
  done
  git for-each-ref --format='%(refname:short)' 'refs/remotes/origin/issue/' 'refs/remotes/origin/hotfix/' | sed -nE 's#^origin/(issue|hotfix)/([0-9]+)-.*#\2#p' | sort -u > "$TMP/branch"
}

# ---- 기간 (한국 시간) → 시작 · 끝 (유닉스 초, 끝은 포함 안 함) ----
kst() { kst_date "$@"; }
utc_of() { date -d "$1 00:00:00 +0900" +%s; }
period_bounds() {
  local s e dow today
  today="$(kst +%Y-%m-%d)"; dow="$(kst +%u)"
  case "$1" in
    this-week)  s="$(date -d "$today -$((dow-1)) days" +%Y-%m-%d)"; e="$(date -d "$s +7 days" +%Y-%m-%d)" ;;
    last-week)  e="$(date -d "$today -$((dow-1)) days" +%Y-%m-%d)"; s="$(date -d "$e -7 days" +%Y-%m-%d)" ;;
    this-month) s="$(kst +%Y-%m-01)"; e="$(date -d "$s +1 month" +%Y-%m-%d)" ;;
    last-month) e="$(kst +%Y-%m-01)"; s="$(date -d "$e -1 month" +%Y-%m-%d)" ;;
    *~*) s="${1%%~*}"; e="${1#*~}"
         [[ "$s" =~ ^[0-9]{4}-[0-9]{2}-[0-9]{2}$ && "$e" =~ ^[0-9]{4}-[0-9]{2}-[0-9]{2}$ ]] || die "기간 형식: YYYY-MM-DD~YYYY-MM-DD ($1)"
         date -d "$s" >/dev/null 2>&1 && date -d "$e" >/dev/null 2>&1 || die "없는 날짜: $1"
         [[ ! "$e" < "$s" ]] || die "끝 날짜가 시작보다 앞입니다: $1"
         e="$(date -d "$e +1 day" +%Y-%m-%d)" ;;
    *) die "기간은 this-week · last-week · this-month · last-month · YYYY-MM-DD~YYYY-MM-DD: $1" ;;
  esac
  P_LABEL="$s ~ $(date -d "$e -1 day" +%Y-%m-%d)"
  P_FROM="$(utc_of "$s")"; P_TO="$(utc_of "$e")"
}

# ---- 이슈 줄 → 표시 줄 (awk) ----
#   출력: 구역<TAB>정렬(진행 순)<TAB>번호<TAB>표시 줄<TAB>상태 이름
#   정렬: 미착수 · 작업 중 0 → dev 1 → qa 2 → prod 3 → 완료 · 닫힘 4
#   MSF 가 있으면 그 마일스톤 이슈만 (완료 포함) — 릴리스 담당은 마일스톤 전체를 한 구역(4)으로
render() {
  awk -F'\t' -v me="$ME" -v owner="$OWNER" -v scope="$SCOPE" -v done_="$DONE" -v pfrom="${P_FROM:-}" -v pto="${P_TO:-}" -v msf="${MSF:-}" -v hidetest="${HIDETEST:-0}" \
      -v fprod="$TMP/in-prod" -v fqa="$TMP/in-qa" -v fdev="$TMP/in-dev" -v fbr="$TMP/branch" -v fdone="$TMP/done" '
    BEGIN {
      while ((getline l < fprod) > 0) prod[l] = 1
      while ((getline l < fqa) > 0) qa[l] = 1
      while ((getline l < fdev) > 0) dev[l] = 1
      while ((getline l < fbr) > 0) br[l] = 1
      while ((getline l < fdone) > 0) dn[l] = 1
    }
    function inp(t) { return (t != "" && t + 0 >= pfrom + 0 && t + 0 < pto + 0) }
    {
      n = $1; st = $2; au = $3; as = $4; lb = $5; due = $6; up = $7; cr = $8; cl = $9; ud = $10; ms = $11; ti = $12; ep = $13
      split(as, asa, ","); a1 = asa[1]; extra = (as ~ /,/) ? " 외" : ""
      mine = 0; for (i in asa) if (asa[i] == me) mine = 1
      made = (au == me)
      if (st == "closed") { fin = 1; if (n in dn) s = (ms == "" ? "완료(릴리스 없음)" : "완료(" ms ")"); else s = "닫힘"; o = 4 }
      else { fin = 0
        if (n in prod) { s = "prod 반영"; o = 3 } else if (n in qa) { s = "qa 반영"; o = 2 } else if (n in dev) { s = "dev 반영"; o = 1 }
        else if (n in br) { s = "작업 중"; o = 0 } else { s = "미착수"; o = 0 } }
      if (hidetest + 0 && index("," lb ",", ",시험,")) next
      if (msf != "") { if (ms != msf) next }
      else if (pfrom != "") { if (!(inp(up) || inp(cr) || inp(cl))) next }
      else if (fin && !done_) next
      sec = ""
      if (msf != "" && owner)         sec = "4"
      else if (scope == "mine")       { if (mine) sec = "1" }
      else if (scope == "created")    { if (made) sec = "2" }
      else if (scope == "unassigned") { if (as == "") sec = "3" }
      else if (scope == "all")        { sec = "4" }
      else { if (mine) sec = "1"; else if (made) sec = "2"; else if (owner && as == "" && msf == "") sec = "3" }
      if (sec == "") next
      tag = (mine && made && scope != "created") ? " (내가 만듦)" : ""
      line = sprintf("#%s %s%s · %s · 담당 %s · 생성 %s · 라벨 %s · 마감 %s · 수정 %s%s", n, ti, tag, s, (a1 == "" ? "미지정" : a1 extra), au, (lb == "" ? "-" : lb), (due == "" ? "-" : due), ud, (ep == "" ? "" : " · 에픽 #" ep))
      printf "%s\t%d\t%08d\t%s\t%s\n", sec, o, n, line, s
    }' "$TMP/issues.tsv"
}

can_change() {   # can_change <이슈 줄> — 담당자 · 생성자 · 릴리스 담당이면 0
  local au as
  au="$(col "$1" 3)"; as="$(col "$1" 4)"
  [ "$au" != "$ME" ] && [[ ",$as," != *",$ME,"* ]] || return 0
  need_perm; [ "$OWNER" = 1 ]
}

# ---- 멤버(담당 가능자) ----
members_list() {
  local out l nm
  out="$(gh_pages "repos/$REPO/assignees" '.login')" || conn "멤버 목록을 끝까지 읽지 못했습니다 (gh api repos/$REPO/assignees)"
  printf '%s\n' "$out" | grep . > "$TMP/members" || : > "$TMP/members"
  while read -r l; do
    [ -n "$l" ] || continue
    nm="$(gh_ api "users/$l" --jq '.name // ""' 2>/dev/null)" || nm=""
    printf '%s\t%s\n' "$l" "${nm//[$'\r\n\t']/}"
  done < "$TMP/members" > "$TMP/members.tsv"
}
resolve() {   # resolve <입력> → 로그인 한 개를 출력 · 아니면 후보를 stderr 에 내고 1
  local q="${1#@}" hits cnt
  if gh_ api "repos/$REPO/assignees/$q" >/dev/null 2>&1; then printf '%s' "$q"; return 0; fi
  members_list
  hits="$(awk -F'\t' -v q="$q" 'BEGIN { q = tolower(q) } index(tolower($1), q) || index(tolower($2), q)' "$TMP/members.tsv")"
  cnt="$(printf '%s' "$hits" | grep -c . || true)"
  if [ "$cnt" = 1 ]; then printf '%s' "${hits%%$'\t'*}"; return 0; fi
  if [ "$cnt" = 0 ]; then
    echo "「$q」 은(는) 이 레포 멤버(담당 가능자)가 아닙니다 — 멤버 중에서 고르세요:" >&2
    awk -F'\t' '{ printf "  - %s%s\n", $1, ($2 == "" ? "" : " (" $2 ")") }' "$TMP/members.tsv" >&2
  else
    echo "「$q」 와(과) 맞는 멤버가 여럿입니다 — 하나를 고르세요:" >&2
    printf '%s\n' "$hits" | awk -F'\t' '{ printf "  - %s%s\n", $1, ($2 == "" ? "" : " (" $2 ")") }' >&2
  fi
  return 1
}

# ---- 마일스톤 도우미 ----
MS_RE='^배포-[0-9]{8}$'
week_start() { local dow; dow="$(kst_date -d "$1" +%u)"; date -d "$1 -$((dow-1)) days" +%Y-%m-%d; }
wd_num() {   # 월 → 1 … 일 → 7
  case "$1" in 월|월요일|mon|Mon) echo 1 ;; 화|화요일|tue|Tue) echo 2 ;; 수|수요일|wed|Wed) echo 3 ;; 목|목요일|thu|Thu) echo 4 ;; 금|금요일|fri|Fri) echo 5 ;; 토|토요일|sat|Sat) echo 6 ;; 일|일요일|sun|Sun) echo 7 ;; *) return 1 ;; esac
}
parse_date() {   # parse_date <YYYY-MM-DD|MM/DD|next-week|this-week> → YYYY-MM-DD (next-week · this-week 는 --weekday 필요)
  local s="$1" y d wk n
  case "$s" in
    [0-9][0-9][0-9][0-9]-[0-9][0-9]-[0-9][0-9]) d="$s" ;;
    [0-9]*/[0-9]*) y="$(kst +%Y)"; d="$(printf '%s-%02d-%02d' "$y" "$((10#${s%%/*}))" "$((10#${s#*/}))")" ;;
    next-week|this-week)
      [ -n "$WEEKDAY" ] || die "배포 요일이 필요합니다 — 기본 배포 요일이 「미정」이면 사람에게 요일을 묻고 --weekday 로 (지침 3.13)"
      n="$(wd_num "$WEEKDAY")" || die "요일은 월 · 화 · 수 · 목 · 금 · 토 · 일: $WEEKDAY"
      wk="$(week_start "$(kst +%Y-%m-%d)")"; if [ "$s" = next-week ]; then wk="$(date -d "$wk +7 days" +%Y-%m-%d)"; fi
      d="$(date -d "$wk +$((n-1)) days" +%Y-%m-%d)" ;;
    *) die "날짜 형식: YYYY-MM-DD · MM/DD · next-week · this-week ($s)" ;;
  esac
  date -d "$d" >/dev/null 2>&1 || die "없는 날짜: $s"
  printf '%s' "$d"
}
ms_name_of() { printf '배포-%s' "$(printf '%s' "$1" | tr -d '-')"; }
ms_find() {   # ms_find <참조> → 마일스톤 줄(번호 · 이름 · 상태 · 마감)들 (배포- 만)
  local ref="$1" ws we today
  today="$(kst +%Y-%m-%d)"
  case "$ref" in
    배포-*) awk -F'\t' -v n="$ref" '$2 == n' "$TMP/ms.tsv" ;;
    next) awk -F'\t' -v t="$today" '$2 ~ /^배포-/ && $3 == "open" && $4 >= t' "$TMP/ms.tsv" | sort -t$'\t' -k4,4 | sed -n 1p ;;
    this-week|next-week)
      ws="$(week_start "$today")"; if [ "$ref" = next-week ]; then ws="$(date -d "$ws +7 days" +%Y-%m-%d)"; fi; we="$(date -d "$ws +6 days" +%Y-%m-%d)"
      awk -F'\t' -v a="$ws" -v b="$we" '$2 ~ /^배포-/ && $4 >= a && $4 <= b' "$TMP/ms.tsv" | sort -t$'\t' -k4,4 ;;
    *) dd="$(parse_date "$ref")" || return 1; awk -F'\t' -v n="$(ms_name_of "$dd")" '$2 == n' "$TMP/ms.tsv" ;;
  esac
}
json_issue_ms() { if [ -n "$1" ]; then printf '{"milestone":%s}' "$1"; else printf '{"milestone":null}'; fi; }

# =========================================================== 명령
case "$CMD" in
status|now)
  if [ "$TURN" = 1 ]; then turn_only; exit 0; fi
  NOW=0; [ "$CMD" = now ] && NOW=1   # now (#890) — 같은 판정 함수를 쓰고 느린 구역만 건너뜀 · 건너뛴 구역의 출력은 /dev/null(fd 3 = 진짜 출력)
  exec 3>&1
  # 읽기 전용 상황판 (#290) — git(이슈 브랜치 · origin/dev|qa|prod · 태그)과 GitHub(이슈 · 마일스톤 · 열린 PR 한 번)만 읽는다
  git fetch --quiet --prune --tags origin 2>/dev/null || echo "주의: git fetch 실패 — 마지막으로 받은 브랜치 · 태그 기준" >&2
  SB=(); for b in dev qa prod; do if git rev-parse --verify --quiet "origin/$b" >/dev/null; then SB+=("origin/$b"); else echo "주의: origin/$b 없음 — 그 단계는 ❌ 로 표시" >&2; fi; done
  # (#1288) 번호로 꺼내는 표(연관 배열)를 쓴다 — 옛 bash 에서 조용히 틀리지 않게 먼저 알린다
  { [ "${BASH_VERSINFO[0]}" -gt 4 ] || { [ "${BASH_VERSINFO[0]}" = 4 ] && [ "${BASH_VERSINFO[1]}" -ge 2 ]; }; } || conn "bash 4.2 이상이 필요합니다 (지금 ${BASH_VERSION})"
  WITH_BODY=$((1 - NOW)); [ "$STAGE" = 0 ] || WITH_BODY=0   # --stage · now 는 본문을 쓰지 않음
  if ! ( fetch_issues && fetch_ms ) 2>"$TMP/err"; then
    if [ "$NOW" = 1 ]; then echo "확인 못 함 — GitHub 에서 이슈 · 마일스톤을 읽지 못했습니다 (잠시 뒤 다시 · 자세히: issues.sh status)"; exit 0; fi
    echo "확인 못 함 — GitHub 에서 이슈 · 마일스톤을 읽지 못했습니다. 잠시 뒤 다시 실행하세요."; sed 's/^/  /' "$TMP/err"; exit 0
  fi
  PRS_OK=1
  prs_fetch || PRS_OK=0
  if [ "$NOW" = 1 ] && [ "$PRS_OK" = 0 ]; then echo "확인 못 함 — 열린 PR 을 읽지 못했습니다 (자세히: issues.sh status)"; exit 0; fi
  main_wt="$(git worktree list --porcelain 2>/dev/null | sed -n '1s/^worktree //p')"
  git worktree list --porcelain 2>/dev/null | awk '/^worktree /{ w = substr($0, 10) } /^branch refs\/heads\/(issue|hotfix)\//{ b = substr($0, 19); sub(/^(issue|hotfix)\//, "", b); sub(/-.*/, "", b); print b "\t" w }' > "$TMP/wts.tsv"
  if [ "${#ARGS[@]}" = 0 ] && [ "$NOW" = 0 ]; then watch_start; fi   # (#868) 새 사람 댓글 조회를 먼저 백그라운드로 — 아래 계산과 겹쳐 돈다
  # (#1288) 이슈 · 본문 · 열린 PR · 작업 폴더 표를 셸 안에 한 번 올린다 — 이슈마다 awk 를 띄워 표를 다시 훑지 않는다(이슈가 늘어도 띄우는 프로그램 수가 따라 늘지 않게)
  declare -A ROWS=() BODY=() PRS_OF=() WT=()
  while IFS= read -r l; do n="${l%%$'\t'*}"; [ -z "$n" ] || ROWS[$n]="$l"; done < "$TMP/issues.tsv"
  re_pr='^[^'$'\t'']*'$'\t''[^'$'\t'']*'$'\t''(issue|hotfix|conflict)/([0-9]+)-'
  while IFS= read -r l; do [[ "$l" =~ $re_pr ]] || continue; n=$((10#${BASH_REMATCH[2]})); PRS_OF[$n]="${PRS_OF[$n]:-}${PRS_OF[$n]:+$'\n'}$l"; done < "$TMP/prs.tsv"
  while IFS=$'\t' read -r n w; do [ -z "$n" ] || [ -n "${WT[$n]:-}" ] || WT[$n]="$w"; done < "$TMP/wts.tsv"
  # 이슈별 기준 커밋 · 반영 여부를 git 호출 몇 번으로 한꺼번에 계산(이슈마다 git 을 부르면 느림)
  #   기준 커밋 = origin/issue|hotfix/<번호>-… 브랜치 끝 · 브랜치가 지워졌으면 origin/dev · qa · prod 의 「#번호 …」 비머지 커밋 중 최신
  #   반영 = 기준 커밋이 origin/<대상> · 태그에 들어 있는지(조상) — pr.sh 의 「최신 QAS 포함」 확인과 같은 기준
  declare -A TIP INDEV INQA INPROD QTAG PTAG
  git for-each-ref --format='%(refname) %(objectname)' refs/remotes/origin/issue refs/remotes/origin/hotfix 2>/dev/null \
    | sed -nE 's#^refs/remotes/origin/(issue|hotfix)/([0-9]+)-[^ ]* ([0-9a-f]+)$#\2 \3#p' | while read -r n h; do echo "$n $h"; done > "$TMP/tips.txt"
  [ "${#SB[@]}" -eq 0 ] || git log --no-merges --format='%H %s' "${SB[@]}" 2>/dev/null | awk -v mf="$TMP/mentions.txt" '{
      if (match($2, /^#[0-9]+$/)) { lead = substr($2, 2); print lead " " $1 }
      else lead = ""
      # 제목 안에서 앞의 「#번호」 가 아닌 다른 「#번호」 언급 — 다른 이슈의 커밋이 이 이슈의 변경을 옮겼을 수 있음(판정 불가 표시용)
      t = $0; sub(/^[0-9a-f]+ /, "", t)
      while (match(t, /#[0-9]+/)) { m = substr(t, RSTART + 1, RLENGTH - 1); t = substr(t, RSTART + RLENGTH); if (m != lead && !(m in seen)) { seen[m] = 1; print m " #" (lead == "" ? "?" : lead) > mf } }
    }' > "$TMP/tips-log.txt"
  : >> "$TMP/tips-log.txt"; : >> "$TMP/mentions.txt"
  declare -A MENT
  while read -r n l; do [ -n "${MENT[$n]:-}" ] || MENT[$n]="$l"; done < "$TMP/mentions.txt"
  # 커밋 0 인 이슈 브랜치(끝 = prod 커밋)는 「들어 있음」으로 읽힌다 — 「#번호 …」 비머지 커밋이 하나라도 있는 이슈만 브랜치 끝을 기준으로 삼는다 (#559)
  declare -A HAS NOCOMMIT
  while read -r n; do HAS[$n]=1; done < <(git log --no-merges --format='%s' ${SB[@]+"${SB[@]}"} --glob=refs/remotes/origin/issue --glob=refs/remotes/origin/hotfix 2>/dev/null | sed -nE 's/^#([0-9]+)( .*)?$/\1/p' | sort -u)
  while read -r n h; do
    if [ -z "${HAS[$n]:-}" ]; then NOCOMMIT[$n]=1; continue; fi
    [ -n "${TIP[$n]:-}" ] || TIP[$n]="$h"
  done < "$TMP/tips.txt"
  while read -r n h; do [ -n "${TIP[$n]:-}" ] || TIP[$n]="$h"; done < "$TMP/tips-log.txt"
  for b in dev qa prod; do
    git rev-parse --verify --quiet "origin/$b" >/dev/null || continue
    git rev-list "origin/$b" 2>/dev/null | sort > "$TMP/set-$b"
  done
  for n in "${!TIP[@]}"; do printf '%s %s\n' "$n" "${TIP[$n]}"; done | sort -k2,2 > "$TMP/tipsorted"
  for b in dev qa prod; do
    [ -s "$TMP/set-$b" ] || continue
    while read -r n h; do case "$b" in dev) INDEV[$n]=1 ;; qa) INQA[$n]=1 ;; prod) INPROD[$n]=1 ;; esac; done < <(join -1 2 -2 1 -o 1.1,1.2 "$TMP/tipsorted" "$TMP/set-$b")
  done
  if :; then   # (#890 · #946) status · now 모두: 같은 결과(이슈마다 처음 들어간 태그)를 태그별로 동시에 구해 모은다 — 순차로 하면 태그 수만큼 git 을 띄워 느림
    for kind in QAS PROD; do
      git tag -l "$kind-*" 2>/dev/null | grep -E "^$kind-[0-9]{8}-[0-9]{2}\$" | sort > "$TMP/tags-$kind"
      xargs -P 8 -I{} sh -c 'git rev-list "refs/tags/$1" 2>/dev/null | sort | join -1 2 -2 1 -o 1.1 "$2/tipsorted" - > "$2/tg-$1"' _ {} "$TMP" < "$TMP/tags-$kind"
      while read -r tg; do
        [ -n "$tg" ] || continue
        while read -r n; do
          if [ "$kind" = QAS ]; then [ -n "${QTAG[$n]:-}" ] || QTAG[$n]="$tg"; else [ -n "${PTAG[$n]:-}" ] || PTAG[$n]="$tg"; fi
        done < "$TMP/tg-$tg"
      done < "$TMP/tags-$kind"
    done
  fi
  # 이슈 한 건의 단계 이름 (#726) — 시작 전 · 개발 중 · 개발 확인(dev 반영) · 검수(qa 반영) · 운영 반영 대기(prod 반영 · 아직 열림) · 운영 반영(닫힘)
  STAGES=("시작 전" "개발 중" "개발 확인" "검수" "운영 반영 대기" "운영 반영")
  stage_of() {   # stage_of <번호> <open|closed>
    local n="$1" st="$2"
    if [ "$st" = closed ]; then echo "운영 반영"
    elif [ -n "${INPROD[$n]:-}" ]; then echo "운영 반영 대기"
    elif [ -n "${INQA[$n]:-}" ]; then echo "검수"
    elif [ -n "${INDEV[$n]:-}" ]; then echo "개발 확인"
    elif [ -n "${TIP[$n]:-}" ] || { [ -f "$TMP/branch" ] && grep -qx "$n" "$TMP/branch"; }; then echo "개발 중"
    else echo "시작 전"; fi
  }
  if [ "$STAGE" = 1 ]; then
    n="${ARGS[0]#\#}"; row="${ROWS[$n]:-}"
    if [ -z "$row" ]; then echo "확인 못 함"; else stage_of "$n" "$(col "$row" 2)"; fi
    exit 0
  fi
  : > "$TMP/w-qas"; : > "$TMP/w-prod"; : > "$TMP/w-win"; : > "$TMP/w-unk"; : > "$TMP/w-done"; : > "$TMP/w-close"; : > "$TMP/w-prs"
  BUSY_PID=""; if [ "$NOW" = 0 ]; then { procs_read; busy_report; left_report status $(awk -F'\t' '$2 == "closed" { print $1 }' "$TMP/issues.tsv"); } > "$TMP/busy" 2>/dev/null & BUSY_PID=$!; fi   # 헛도는 프로그램(#1291) — 이슈 줄을 계산하는 동안 나란히 읽는다(약 1초 · 상황판에 더하는 시간을 줄임)
  # 운영 · 검수 릴리스 준비 (#852) — release.sh --dry-run 판정을 그대로 읽는다(판정을 두 벌로 만들지 않음 · 읽기만).
  # 이슈 줄을 계산하는 동안 백그라운드로 돌려 늘어나는 시간을 줄인다. 시간 초과(RELEASE_TIMEOUT · 기본 60초) · 실패는 「확인 못 함」.
  RELSH="${RELEASE_SH:-$HERE/release.sh}"; RELPIDS=()
  if [ "${#ARGS[@]}" = 0 ] && [ "$NOW" = 0 ]; then
    for k in PROD QAS; do
      ( timeout "${RELEASE_TIMEOUT:-60}" bash "$RELSH" "$k" --dry-run > "$TMP/rel-$k.out" 2>&1 < /dev/null; echo $? > "$TMP/rel-$k.rc" ) &
      RELPIDS+=($!)
    done
  fi
  rel_section() {   # rel_section <PROD|QAS> — 구역 제목 + 한 줄
    local k="$1" out="$TMP/rel-$1.out" rc tag td ts days="" tl what msg n m
    rc="$(cat "$TMP/rel-$k.rc" 2>/dev/null)"
    tag="$(git tag -l "$k-*" 2>/dev/null | grep -E "^$k-[0-9]{8}-[0-9]{2}$" | sort | tail -1)"
    if [ -n "$tag" ]; then
      td="${tag#*-}"; td="${td%-*}"
      ts="$(date -d "${td:0:4}-${td:4:2}-${td:6:2}" +%s 2>/dev/null)" && days="$(( ($(date +%s) - ts) / 86400 ))"
      tl="직전 $tag${days:+ (${days}일 전)}"
    else tl="직전 $k 태그 없음"; fi
    [ "$k" = PROD ] && what="운영" || what="검수"
    echo; echo "[$what 릴리스 준비]"
    if [ "$rc" = 0 ]; then
      if [ "$k" = PROD ]; then
        n="$(grep -m1 '^\[PROD\]' "$out" | sed -n 's/.*포함: //p' | grep -oE '#[0-9]+' | wc -l | tr -d ' ')"
        msg="준비됨 · 지금 나갈 이슈 ${n}건"
      else
        n="$(sed -n 's/^  이번 신규: //p' "$out" | grep -oE '#[0-9]+' | wc -l | tr -d ' ')"
        m="$(sed -n 's/^  qa 에만 있음(이전부터): //p' "$out" | grep -oE '#[0-9]+' | wc -l | tr -d ' ')"
        msg="준비됨 · 신규 이슈 ${n}건 (이전부터 qa 에만 있음 ${m}건)"
      fi
    elif [ "$rc" = 1 ] && grep -qE '바뀌지 않았습니다|새로 들어간 이슈가 없습니다|포함할 이슈가 없습니다' "$out"; then msg="나갈 것 없음"
    elif [ "$rc" = 1 ] && grep -qm1 '^ERROR: ' "$out"; then msg="막힘 — $(grep -m1 '^ERROR: ' "$out" | sed 's/^ERROR: //')"
    elif [ "$rc" = 124 ]; then msg="확인 못 함 — 시간 초과(${RELEASE_TIMEOUT:-60}초)"
    else msg="확인 못 함 — 판정 실패(종료 ${rc:-?})${rc:+ · release.sh $k --dry-run 으로 직접 확인}"; fi
    echo "  $tl · $msg"
  }
  pr_of() {   # pr_of <번호> <대상> → PR 줄(번호 · 대상 · 브랜치 · 초안 · 충돌 · 보류) 하나
    local l re='^[^'$'\t'']*'$'\t'"$2"$'\t'
    [ -n "${PRS_OF[$1]:-}" ] || return 0
    while IFS= read -r l; do if [[ "$l" =~ $re ]]; then printf '%s\n' "$l"; return 0; fi; done <<< "${PRS_OF[$1]}"
  }
  pr_note() {   # pr_note <PR 줄> → 초안 · 충돌 · 보류 표시
    local t=""
    [ "$(col "$1" 4)" = true ] && t="$t 초안"
    case "$(col "$1" 5)" in CONFLICTING) t="$t 충돌" ;; UNKNOWN) t="$t 충돌확인중" ;; esac
    [ "$(col "$1" 6)" = true ] && t="$t 보류"
    printf '%s' "${t# }"
  }
  # 커밋 기준으로 대상 단계 반영 여부를 확정 못 하는 경우 — 안내 문구를 출력하고 0 (행동 지시를 내지 않음). 이슈 커밋 = 제목 「#번호 …」 인 dev · qa · prod 의 비머지 커밋
  #   A) 대상에 없는 이슈 커밋의 변경이 대상에 이미 들어 있음 — 그 변경(c^..c)을 대상 트리에 거꾸로 적용할 수 있는지 git apply --reverse --check 로 본다(되면 변경 이후 모양이 대상에 있다는 뜻)
  #   B) 이슈 커밋 일부는 대상에 있는데 나머지는 없고, 대상에 그 파일을 고친 다른 이슈 커밋이 있음(그 커밋이 없는 쪽 변경을 옮겼는지 알 수 없음 — 같은 자리가 다시 고쳐져 A 가 안 될 때)
  #   처음 반영하려는 이슈(대상에 이슈 커밋이 하나도 없음)는 해당 없음 → 기존대로 PR 안내
  same_content() {   # same_content <번호> <앞 단계> <대상>
    local c cnt=0 idx="$TMP/idx-same" pf="$TMP/same.patch" miss=() present=0 files=() other="" ok=1 f
    git rev-parse --verify --quiet "origin/$3" >/dev/null || return 1
    while read -r c; do
      [ -n "$c" ] || continue
      if git merge-base --is-ancestor "$c" "origin/$3" 2>/dev/null; then present=$((present+1)); else miss+=("$c"); fi
    done < <(git log --no-merges --format=%H -E --grep="^#$1( |\$)" "${SB[@]}" 2>/dev/null)
    [ "${#miss[@]}" -gt 0 ] || return 1
    rm -f "$idx"; GIT_INDEX_FILE="$idx" git read-tree "origin/$3" 2>/dev/null || ok=0
    for c in "${miss[@]}"; do
      [ "$ok" = 1 ] || break
      git diff "$c^" "$c" > "$pf" 2>/dev/null; [ -s "$pf" ] || { ok=0; break; }
      GIT_INDEX_FILE="$idx" git apply --cached --reverse --check "$pf" 2>/dev/null || ok=0
    done
    if [ "$ok" = 1 ]; then
      printf '확인 필요(커밋 기준 판정 불가 — 커밋은 %s 에 없지만 그 이슈 커밋 %s개의 변경 내용이 %s 에 이미 들어 있음 · 다른 이슈가 옮겼을 수 있음)' "$3" "${#miss[@]}" "$3"; return 0
    fi
    [ "$present" -gt 0 ] || return 1
    mapfile -t files < <(for c in "${miss[@]}"; do git diff-tree --no-commit-id --name-only -r "$c"; done | sort -u | grep .)
    [ "${#files[@]}" -gt 0 ] || return 1
    other="$(git log --no-merges --format='%s' "origin/$3" --not "${miss[@]}" -- "${files[@]}" 2>/dev/null | awk -v n="#$1" '{ if (substr($0, 1, length(n) + 1) != n " " && match($1, /^#[0-9]+$/)) { print $1; exit } }')"
    [ -n "$other" ] || return 1
    printf '확인 필요(커밋 기준 판정 불가 — 이 이슈 커밋 일부는 %s 에 있고 나머지 %s개는 없는데, %s 에는 같은 파일을 고친 다른 이슈 커밋(%s)이 있어 변경이 옮겨졌는지 알 수 없음)' "$3" "${#miss[@]}" "$3" "$other"
  }
  # AI 도구 변경 판정 (#946) — gh-lib 의 issue_tool_only_in_prod 를 이슈마다 부르면 이슈마다 git log · git show 를 띄워 느리다.
  # 범위(전체 또는 <태그>..origin/prod)별로 prod 로그를 한 번만 읽어 AI 도구 변경 이슈 번호 목록을 만들어 둔다. 판정 기준은 gh-lib 의 tool_only_files 와 같다 — 같이 고칠 것
  declare -A TOOLSET
  tool_in_prod() {   # tool_in_prod <번호> [<범위 시작>] — 0 AI 도구 변경 · 1 아님(또는 prod 에 커밋 없음)
    local k="${2:-ALL}"
    if [ -z "${TOOLSET[$k]+x}" ]; then
      TOOLSET[$k]=" $(git log --no-merges --no-renames --format='%x01%s' --name-only "${2:+$2..}origin/prod" 2>/dev/null | tr -d '\r' | awk '
        substr($0, 1, 1) == "\001" { s = substr($0, 2); cur = ""; if (match(s, /^#[0-9]+ /)) cur = substr(s, 2, RLENGTH - 2); next }
        $0 == "" || cur == "" { next }
        { files[cur] = 1; f = $0
          if (f == "scripts/build.sh" || !(f == "AGENTS.md" || f == "README.md" || f ~ /^docs\// || f ~ /^scripts\// || f ~ /^\.github\/ISSUE_TEMPLATE\// || f == ".github/pull_request_template.md")) bad[cur] = 1 }
        END { for (k in files) if (!(k in bad)) print k }' | tr '\n' ' ') "
    fi
    case "${TOOLSET[$k]}" in *" $1 "*) return 0 ;; *) return 1 ;; esac
  }
  # st_one <번호> <이슈 줄> — 한 줄 출력 · 요약 재료 기록 (PROD 까지 갔거나 작업 없이 닫혔는지를 ST_PROD_OK 에)
  st_one() {
    local n="$1" row="$2" tip="" d q p qt pt next st ti as pr pn pnote tg w ib
    ti="$(col "$row" 12)"; as="$(col "$row" 4)"; st="$(col "$row" 2)"
    tip="${TIP[$n]:-}"
    d=❌; q=❌; p=❌; qt=-; pt=-
    if [ -n "$tip" ]; then
      [ -n "${INDEV[$n]:-}" ] && d=✅; [ -n "${INQA[$n]:-}" ] && q=✅; [ -n "${INPROD[$n]:-}" ] && p=✅
      qt="${QTAG[$n]:--}"; pt="${PTAG[$n]:--}"
    fi
    pnote=""
    # 커밋 기준으로 확정 못 하는 경우: 행동 지시(PR 만들기 · 수정 중 · 착수 전)가 될 자리에서, 다른 이슈의 커밋 제목이 이 이슈 번호를 언급하면(예: 「#244 … #215 변경을 prod 로」) 그 커밋이 변경을 옮겼을 수 있어 판정하지 않는다
    unsure=""
    if [ -n "${MENT[$n]:-}" ]; then unsure="확인 필요(커밋 기준 판정 불가 — ${MENT[$n]} 커밋이 #$n 을 언급)"; fi
    if [ -z "$tip" ]; then
      if [ -n "$unsure" ]; then next="$unsure"; elif [ "$st" = closed ]; then next="닫힘(작업 없음)"; elif [ -n "${NOCOMMIT[$n]:-}" ]; then next="커밋 없음"; else next="착수 전"; fi
    elif [ "$d" = ❌ ]; then pr="$(pr_of "$n" dev)"; if [ -n "$pr" ]; then next="dev PR #$(col "$pr" 1) 열림"; pnote="$(pr_note "$pr")"; elif [ -n "$unsure" ]; then next="$unsure"; else next="수정 중 → dev PR"; fi
    elif [ "$q" = ❌ ]; then pr="$(pr_of "$n" qa)"; if [ -n "$pr" ]; then next="qa 선택 창 (PR #$(col "$pr" 1))"; pnote="$(pr_note "$pr")"; elif [ -n "$unsure" ] || unsure="$(same_content "$n" dev qa)"; then next="$unsure"; else next="qa PR 만들기"; fi
    elif [ "$qt" = - ] && [ "$p" = ❌ ]; then next="QAS 릴리스"; echo "$n" >> "$TMP/w-qas"
    elif [ "$p" = ❌ ]; then pr="$(pr_of "$n" prod)"; if [ -n "$pr" ]; then next="prod 선택 창 (PR #$(col "$pr" 1))"; pnote="$(pr_note "$pr")"; elif [ -n "$unsure" ] || unsure="$(same_content "$n" qa prod)"; then next="$unsure"; else next="prod PR 만들기"; fi
    elif [ "$pt" = - ]; then next="PROD 릴리스"; echo "$n" >> "$TMP/w-prod"
    elif [ "$st" = open ]; then next="배포 완료 처리"
    else next="배포 완료 처리(이미 닫힘)"; fi
    # prod 에 들어갔는데 배포 마일스톤이 없는 열린 이슈(AI 도구 변경 아님) — 열린 채 남지 않게 (#726)
    if [ "$st" = open ] && [ "$p" = ✅ ] && [ -z "$(col "$row" 11)" ] && ! tool_in_prod "$n"; then next="배포 마일스톤에 넣기 → $next"; fi
    [ -n "$pnote" ] && next="$next ⚠ $pnote"
    # 선행 관계 (#637) — 본문 「선행: #n」 인 이슈가 다음 PR 대상(dev · qa · prod)에 아직 없으면 경고(막지 않음). 아직 prod 에 안 간 열린 이슈만 본문을 읽고, 읽지 못하면 조용히 건너뜀
    if [ "$NOW" = 0 ] && [ -n "$tip" ] && [ "$p" = ❌ ] && [ "$st" = open ]; then
      local tgt=prod pre m miss=""
      [ "$q" = ❌ ] && tgt=qa; [ "$d" = ❌ ] && tgt=dev
      if body_get "$n"; then
        pre=""
        while IFS= read -r m; do if [[ "$m" =~ ^[[:space:]]*선행[[:space:]]*: ]]; then pre_numbers_line "$m" "$n"; pre="${STACK_PREV//$'\n'/ }"; break; fi; done <<< "$body_v"
        for m in $pre; do
          case "$tgt" in dev) [ -n "${INDEV[$m]:-}" ] ;; qa) [ -n "${INQA[$m]:-}" ] ;; *) [ -n "${INPROD[$m]:-}" ] ;; esac || miss="$miss${miss:+ }#$m"
        done
        [ -z "$miss" ] || next="$next ⚠ 선행 $miss 이 $tgt 에 아직 없음"
      fi
    fi
    # 열린 PR 요약 재료 — 이 이슈의 열린 PR 모두
    while IFS=$'\t' read -r pn pb ph pd pm pk; do
      [ -n "$pn" ] || continue
      tg="$(pr_note "$(printf '%s\t%s\t%s\t%s\t%s\t%s' "$pn" "$pb" "$ph" "$pd" "$pm" "$pk")")"
      printf '#%s %s ← %s (이슈 #%s)%s\n' "$pn" "$pb" "$ph" "$n" "${tg:+ — $tg}" >> "$TMP/w-prs"
      if { [ "$pb" = qa ] || [ "$pb" = prod ]; } && [ -z "$tg" ]; then printf '#%s (이슈 #%s) %s 선택 창\n' "$pn" "$n" "$pb" >> "$TMP/w-win"; fi
      if { [ "$pb" = qa ] || [ "$pb" = prod ]; } && [ "$tg" = "충돌확인중" ]; then printf '#%s (이슈 #%s) %s\n' "$pn" "$n" "$pb" >> "$TMP/w-unk"; fi   # GitHub 가 충돌 여부를 아직 계산 중 — 카드 수에 따로 보임(#1291)
    done < <([ -z "${PRS_OF[$n]:-}" ] || printf '%s\n' "${PRS_OF[$n]}")
    # 세션 닫기 대상 (지침 3.14-9 · #559) — 작업 폴더가 남은 것 중: 일반 이슈는 prod 머지(열려 있어도) · AI 도구 변경은 이슈 닫힘(완료 처리 뒤)
    if [ "$p" = ✅ ]; then
      w="${WT[$n]:-}"
      if [ -n "$w" ] && [ -d "$w" ] && [ "$w" != "$main_wt" ] && { [ "$st" = closed ] || ! tool_in_prod "$n"; }; then
        printf '#%s (%s) — %s\n' "$n" "$([ "$st" = closed ] && echo '이슈 닫힘' || echo '일반 이슈 · prod 머지')" "$w" >> "$TMP/w-close"
      fi
    fi
    ST_PROD_OK=0; { [ "$pt" != - ] || { [ -z "$tip" ] && [ "$st" = closed ] && [ -z "${MENT[$n]:-}" ]; }; } && ST_PROD_OK=1
    [ "$NOW" = 0 ] || printf '#%s\t%s\t%s\t%s\n' "$n" "$ti" "${as%%,*}" "$next" >> "$TMP/now-rows"
    printf '#%s %s · 담당 %s · %s | dev %s | qa %s | QAS %s | prod %s | PROD %s | 다음: %s\n' "$n" "$ti" "${as:-미지정}" "$([ "$st" = open ] && echo 열림 || echo 닫힘)" "$d" "$q" "$qt" "$p" "$pt" "$next"
  }
  # 이슈 본문 — 목록 응답에서 함께 받은 것 중 이번에 쓸 번호만 셸에 올린다(#1288 · 닫힌 이슈의 본문은 이슈가 쌓일수록 늘어남):
  #   열린 이슈(선행 줄 · 에픽) · 마지막 PROD- 태그 뒤 prod 에 든 앱 이슈(완료 조건 미체크). 거기 없는 번호만 하나씩 읽는다(실패 표시도 그대로)
  ptag=""; : > "$TMP/since"
  if [ "${#ARGS[@]}" = 0 ] && [ "$NOW" = 0 ]; then
    ptag="$(git tag -l 'PROD-*' 2>/dev/null | grep -E '^PROD-[0-9]{8}-[0-9]{2}$' | sort | tail -1)"
    [ -z "$ptag" ] || for n in $(git log --no-merges --format=%s "$ptag..origin/prod" 2>/dev/null | grep -oE '^#[0-9]+' | tr -d '#' | sort -un); do
      tool_in_prod "$n" "$ptag" || echo "$n"   # AI 도구 변경은 미체크 대상이 아님(체크 시점이 다름 · 3.14-7)
    done > "$TMP/since"
  fi
  if [ -f "$TMP/bodies.tsv" ]; then
    while IFS= read -r l; do n="${l%%$'\t'*}"; l="${l#*$'\t'}"; [ -z "$n" ] || BODY[$n]="${l//$'\x1f'/$'\n'}"; done < <(
      awk -F'\t' 'FILENAME == ARGV[1] { if ($2 == "open") w[$1] = 1; next } FILENAME == ARGV[2] { w[$1] = 1; next } $1 in w' "$TMP/issues.tsv" "$TMP/since" "$TMP/bodies.tsv")
  fi
  # body_get <번호> → body_v (하위 셸을 띄우지 않음) · 읽지 못하면 1
  body_get() { if [ -n "${BODY[$1]+x}" ]; then body_v="${BODY[$1]}"; else body_v="$(body_fetch "$1")"; fi; }
  [ "$NOW" = 0 ] || exec 1>/dev/null   # now: 아래 상황판 출력은 버리고 재료 파일(w-win · w-done · stale.tsv · now-rows)만 쓴다
  echo "요청자 $ME($ROLE) · 읽기 전용 · origin/dev · qa · prod 와 태그 기준"
  [ "$PRS_OK" = 1 ] || echo "주의: 열린 PR 을 읽지 못함(확인 못 함) — PR 열림 · 충돌 · 초안 · 보류 표시 없음"
  if [ "${#RELPIDS[@]}" -gt 0 ]; then wait "${RELPIDS[@]}" 2>/dev/null; rel_section PROD; rel_section QAS; fi
  shown=0
  one() {   # one <번호> — 조회 범위 확인 후 출력
    local n="${1#\#}" row
    row="${ROWS[$n]:-}"
    if [ -z "$row" ]; then echo "#$n — 확인 못 함 (이슈를 찾을 수 없음 · PR 이거나 없는 번호)"; return; fi
    if ! can_change "$row"; then echo "#$n — 조회 범위 밖 (담당 · 생성한 이슈가 아님)"; return; fi
    shown=$((shown+1)); st_one "$n" "$row"
  }
  if [ "${#ARGS[@]}" -gt 0 ]; then
    echo; echo "[지정 이슈] ${#ARGS[@]}건"
    for n in "${ARGS[@]}"; do one "$n"; done
  else
    mscount=0
    while IFS=$'\t' read -r mn mt mst md; do
      [ -n "$mt" ] || continue
      mscount=$((mscount+1))
      echo; echo "[$mt (배포일 $md)]"
      open_n=0; prod_n=0
      while read -r n; do
        [ -n "$n" ] || continue
        row="${ROWS[$n]:-}"
        can_change "$row" || continue
        shown=$((shown+1)); open_n=$((open_n+1)); st_one "$n" "$row"; prod_n=$((prod_n+ST_PROD_OK))
      done < <(awk -F'\t' -v m="$mt" '$11 == m { print $1 }' "$TMP/issues.tsv" | sort -n)
      if [ "$open_n" = 0 ]; then echo "  이슈 없음"
      elif [ "$prod_n" = "$open_n" ] && [ "$OWNER" = 1 ]; then echo "$mt 완료 처리 (이슈 ${open_n}건 모두 PROD 또는 작업 없이 닫힘)" >> "$TMP/w-done"; fi
    done < <(awk -F'\t' '$2 ~ /^배포-/ && $3 == "open"' "$TMP/ms.tsv" | sort -t$'\t' -k4,4)
    [ "$mscount" -gt 0 ] || { echo; echo "열린 배포 마일스톤 없음 — 번호를 주면 그 이슈만 봅니다 (issues.sh status <번호>)"; }
    # 배포 마일스톤 없이 prod 에 들어간 열린 이슈 (#726) — 있을 때만 구역을 낸다(AI 도구 변경은 마일스톤에 넣지 않으므로 뺌)
    : > "$TMP/nomsl"
    [ "$NOW" = 1 ] || while read -r n; do
      [ -n "$n" ] && [ -n "${INPROD[$n]:-}" ] || continue
      row="${ROWS[$n]:-}"
      can_change "$row" || continue
      ! tool_in_prod "$n" || continue
      shown=$((shown+1)); st_one "$n" "$row" >> "$TMP/nomsl"
    done < <(awk -F'\t' '$2 == "open" && $11 == "" && ("," $5 ",") !~ /,에픽,/ && ("," $5 ",") !~ /,시험,/ { print $1 }' "$TMP/issues.tsv" | sort -n)
    if [ -s "$TMP/nomsl" ]; then echo; echo "[배포 마일스톤 없음 · prod 에 들어간 열린 이슈 — 다음 배포 마일스톤에 넣기]"; cat "$TMP/nomsl"; fi
  fi
  if [ "${#ARGS[@]}" = 0 ] && [ "$NOW" = 0 ]; then   # prod 머지 · 완료 조건 미체크 (#618) — 기준은 마일스톤이 아니라 마지막 PROD- 태그 뒤 origin/prod 의 앱 이슈 · AI 도구 변경 제외
    echo; echo "[prod 머지 · 완료 조건 미체크 — 마지막 PROD- 태그 뒤 앱 이슈 (체크는 원래 세션 · 지침 9장 「진척」)]"
    if ! git rev-parse --verify --quiet origin/prod >/dev/null; then echo "  확인 못 함 — origin/prod 없음"
    elif [ -z "$ptag" ]; then echo "  PROD 태그 없음 — 확인 못 함"
    else
      unc=0; re_box='^[[:blank:]]*[-*] \[ \]'
      while read -r n; do
        [ -n "$n" ] || continue
        row="${ROWS[$n]:-}"
        [ -n "$row" ] && can_change "$row" || continue
        if ! body_get "$n"; then echo "  #$n $(col "$row" 12) — 확인 못 함 (이슈 본문을 읽지 못함)"; unc=$((unc+1)); continue; fi
        k=0; sec=0
        while IFS= read -r l; do
          l="${l//$'\r'/}"
          case "$l" in "## "*) sec=0; case "$l" in "## 완료 조건"*) sec=1 ;; esac ;; esac
          [ "$sec" = 0 ] || ! [[ "$l" =~ $re_box ]] || k=$((k+1))
        done <<< "$body_v"
        [ "$k" -gt 0 ] || continue
        echo "  #$n $(col "$row" 12) — 미체크 ${k}개$([ "$(col "$row" 2)" = closed ] && echo ' · 닫힘')"; unc=$((unc+1))
      done < "$TMP/since"
      [ "$unc" -gt 0 ] || echo "  없음"
    fi
  fi
  if [ "${#ARGS[@]}" = 0 ] && [ "$NOW" = 0 ]; then turn_section 1 "$PRS_OK"; fi   # (#1294) status --turn 과 같은 함수
  echo; echo "[열린 PR] $(grep -c . "$TMP/w-prs" || true)건"; [ "$PRS_OK" = 1 ] || echo "  확인 못 함"; sed 's/^/  /' "$TMP/w-prs"
  echo "[사람 결정 대기]"
  none=1
  for f in qas:QAS\ 릴리스 prod:PROD\ 릴리스; do
    k="${f%%:*}"; lab="${f#*:}"; v="$(sed 's/^/#/' "$TMP/w-$k" | tr '\n' ' ')"
    [ -z "$v" ] || { echo "  $lab 대기: $v"; none=0; }
  done
  if [ -s "$TMP/w-win" ]; then sed 's/^/  /' "$TMP/w-win"; none=0; fi
  if [ -s "$TMP/w-done" ]; then sed 's/^/  /' "$TMP/w-done"; none=0; fi
  [ "$none" = 0 ] || echo "  없음"
  if [ "${#ARGS[@]}" = 0 ]; then   # 오래 멈춘 것 (#869) — 기준 일수(STALE_DAYS) 이상 그대로인 것을 담당자별로. 읽기만 · 알리거나 권하지 않음
    : > "$TMP/stale.tsv"; today_n=$(( ($(kst_date +%s) + 32400) / 86400 ))   # 한국 날짜 번호(KST = UTC+9)
    stale_days() {   # stale_days <날짜 또는 ISO 시각> → 한국 날짜 기준 지난 날 수(못 읽으면 빈 값 · date 한 번)
      local e
      [ -n "${1:-}" ] || return 0
      if [[ "$1" =~ $re_iso ]]; then   # (#1288) git · GitHub 의 시각 모양은 셸 안에서 계산(이슈마다 date 를 띄우지 않음)
        local y=$((10#${BASH_REMATCH[1]})) mo=$((10#${BASH_REMATCH[2]})) d=$((10#${BASH_REMATCH[3]})) off=0 era yoe doy
        [ "${BASH_REMATCH[7]}" = Z ] || off=$(( (10#${BASH_REMATCH[9]} * 3600 + 10#${BASH_REMATCH[10]} * 60) * (${BASH_REMATCH[8]}1) ))
        [ "$mo" -gt 2 ] || y=$((y - 1))
        era=$((y / 400)); yoe=$((y - era * 400)); doy=$(( (153 * (mo > 2 ? mo - 3 : mo + 9) + 2) / 5 + d - 1 ))
        e=$(( (era * 146097 + yoe * 365 + yoe / 4 - yoe / 100 + doy - 719468) * 86400 + 10#${BASH_REMATCH[4]} * 3600 + 10#${BASH_REMATCH[5]} * 60 + 10#${BASH_REMATCH[6]} - off ))
      else e="$(kst_date -d "$1" +%s 2>/dev/null)" || return 0; fi
      echo $(( today_n - (e + 32400) / 86400 ))
    }
    re_iso='^([0-9]{4})-([0-9]{2})-([0-9]{2})T([0-9]{2}):([0-9]{2}):([0-9]{2})(Z|([+-])([0-9]{2}):([0-9]{2}))$'
    # 이슈가 qa · prod 에 들어간 날 = 그 이슈 끝 커밋이 처음 들어온 first-parent 커밋의 시각(커밋 로그 한 번 훑기)
    declare -A MDATE
    for b in qa prod; do
      git rev-parse --verify --quiet "origin/$b" >/dev/null || continue
      while read -r mb mn md; do MDATE["$mb:$mn"]="$md"; done < <(git log --format='%H %P|%cI' "origin/$b" 2>/dev/null | awk -v b="$b" '
        NR == FNR { want[$2] = $1; next }
        { split($0, a, "|"); k = split(a[1], f, " "); h = f[1]; date[h] = a[2]; np[h] = k - 1; for (i = 2; i <= k; i++) par[h, i - 1] = f[i]; if (first == "") first = h }
        END {
          c = 0; for (h = first; h != "" && !(h in seen); h = par[h, 1]) { seen[h] = 1; chain[++c] = h }
          for (i = c; i >= 1; i--) { m = chain[i]; sp = 0; st[++sp] = m
            while (sp > 0) { x = st[sp--]; if (x in mark) continue; mark[x] = 1
              if (x in want) print b, want[x], date[m]
              for (j = 1; j <= np[x]; j++) st[++sp] = par[x, j] } }
        }' "$TMP/tipsorted" -)
    done
    stale_add() {   # stale_add <담당 줄칸> <지난 날 수(빈 값 = 못 읽음)> <앞 글> <뒤 글> — 기준 미만은 건너뜀 · 날짜를 못 읽으면 「확인 못 함」
      local who="${1%%,*}" dd="$2"
      [ -n "$who" ] || who="미지정"
      if [ -z "$dd" ]; then printf '%s\t-1\t%s — 확인 못 함 (날짜를 읽지 못함)\n' "$who" "$3" >> "$TMP/stale.tsv"
      elif [ "$dd" -ge "$STALE_DAYS" ]; then printf '%s\t%s\t%s — %s%s일째 그대로\n' "$who" "$dd" "$3" "$4" "$dd" >> "$TMP/stale.tsv"; fi
    }
    while IFS= read -r row; do   # 이슈 줄을 바로 읽음(이슈마다 awk 를 띄우지 않음) — 열린 일반 이슈 중 qa · prod 에 들어간 것만
      n="${row%%$'\t'*}"   # 부분 문자열 치환만 써서 이슈마다 서브셸을 띄우지 않음
      [ -n "${TIP[$n]:-}" ] || continue
      if [ -n "${INPROD[$n]:-}" ]; then d0="${MDATE[prod:$n]:-}"; elif [ -n "${INQA[$n]:-}" ]; then d0="${MDATE[qa:$n]:-}"; else continue; fi
      dd="$(stale_days "$d0")"
      [ -z "$dd" ] || [ "$dd" -ge "$STALE_DAYS" ] || continue   # 기준 미만이면 더 보지 않음
      can_change "$row" || continue
      if [ -n "${INPROD[$n]:-}" ]; then
        if [ "${PTAG[$n]:--}" = - ]; then kind="PROD 릴리스 대기"; else kind="배포 완료 처리 대기"; fi
        if tool_in_prod "$n"; then kind="AI 도구 변경 완료 처리 대기"; fi
      elif [ "${QTAG[$n]:--}" = - ]; then kind="QAS 릴리스 대기"; else kind="검수에만 있음"; fi
      stale_add "$(col "$row" 4)" "$dd" "#$n $(col "$row" 12)" "$kind · "
    done < <(awk -F'\t' '$2 == "open" && ("," $5 ",") !~ /,에픽,/ && ("," $5 ",") !~ /,시험,/' "$TMP/issues.tsv")
    if [ "$PRS_OK" = 1 ]; then
      while IFS=$'\t' read -r pn pb ph pd pm pk pu _; do
        [ "$pb" = qa ] || [ "$pb" = prod ] || continue
        pin=""; [[ ! "$ph" =~ ^(issue|hotfix|conflict)/([0-9]+)- ]] || pin="${BASH_REMATCH[2]}"
        prow=""; [ -z "$pin" ] || prow="${ROWS[$((10#$pin))]:-}"
        tg="$(pr_note "$(printf '%s\t%s\t%s\t%s\t%s\t%s' "$pn" "$pb" "$ph" "$pd" "$pm" "$pk")")"
        stale_add "$(col "$prow" 4)" "$(stale_days "$pu")" "PR #$pn → $pb${pin:+ (이슈 #$pin)}${tg:+ [$tg]}" "마지막 변경 뒤 "
      done < "$TMP/prs.tsv"
    fi
    if [ -s "$TMP/stale.tsv" ]; then
      echo; echo "[오래 멈춘 것 — ${STALE_DAYS}일 이상 그대로 · 한국 날짜 · 담당자별 · 읽기만]"
      sort -t$'\t' -k1,1 -k2,2nr "$TMP/stale.tsv" | awk -F'\t' '$1 != w { w = $1; print "  " w } { print "    " $3 }'
    fi
  fi
  if [ "${#ARGS[@]}" = 0 ] && [ "$NOW" = 0 ]; then   # [새 댓글] (#868) — 작업 폴더가 있는 내 이슈의 새 사람 댓글 · 없으면 구역 생략 · 조회 실패는 「확인 못 함」 한 줄 · 읽기만
    watch_wait; : > "$TMP/w-cmt"
    for n in ${WATCH_N[@]+"${WATCH_N[@]}"}; do
      first=""; [ ! -e "$TMP/cw-$n" ] || IFS= read -r first < "$TMP/cw-$n"
      if [ ! -e "$TMP/cw-$n" ] || [ "$first" = FAIL ]; then printf '#%s — 확인 못 함 (이슈 조회 실패)\n' "$n" >> "$TMP/w-cmt"; continue; fi
      [ -s "$TMP/cw-$n" ] || continue
      printf '#%s %s건 — %s\n' "$n" "$(grep -c . "$TMP/cw-$n")" "$(head -1 "$TMP/cw-$n" | cut -f3)" >> "$TMP/w-cmt"
    done
    if [ -s "$TMP/w-cmt" ]; then echo "[새 댓글 — 기준 뒤 · 본 뒤 「댓글 확인」 한 줄 · 자세히: bash scripts/issues.sh comments]"; sed 's/^/  /' "$TMP/w-cmt"; fi
  fi
  echo "[세션 닫기 대상 — 작업 폴더 남음 · 일반 이슈는 prod 머지 · AI 도구 변경은 이슈 닫힘] $(grep -c . "$TMP/w-close" || true)건"; sed 's/^/  /' "$TMP/w-close"
  [ ! -s "$TMP/w-close" ] || echo "  (일반 이슈: 마무리 보고를 받았으면 닫기 · 폴더는 완료 처리 때 정리 — 이미 닫은 세션도 그때까지 남음)"
  if [ "${#ARGS[@]}" = 0 ] && [ "$NOW" = 0 ]; then   # 내가 담당한 이슈 중 머지돼 이어서 할 것 (#816) — 닫힌 이슈도 · 이 PC 에 작업 폴더가 남은 것만 · 읽기만
    : > "$TMP/w-mine"
    while IFS=$'\t' read -r n w; do
      [ -n "$n" ] && [ -d "$w" ] && [ "$w" != "$main_wt" ] && [ -n "${INPROD[$n]:-}" ] || continue
      row="${ROWS[$n]:-}"
      [ -n "$row" ] || continue
      [ "$(col "$row" 3)" = "$ME" ] || [[ ",$(col "$row" 4)," == *",$ME,"* ]] || continue
      if [ "$(col "$row" 2)" = closed ]; then
        printf '#%s %s — 닫힘(완료 처리됨) · 세션을 닫은 뒤: bash scripts/issues.sh cleanup %s (내 PC 것만)\n' "$n" "$(col "$row" 12)" "$n" >> "$TMP/w-mine"
      else
        printf '#%s %s — prod 머지 · 열림 → 마무리 지시(start.sh next %s close) · 보고 · 완료 조건 체크 · 세션 닫기 (완료 처리는 릴리스 담당)\n' "$n" "$(col "$row" 12)" "$n" >> "$TMP/w-mine"
      fi
    done < <(cat "$TMP/wts.tsv")
    echo "[내 이슈 중 머지돼 내가 이어서 할 것 — 담당 · 생성한 이슈 · 이 PC 에 작업 폴더가 남은 것] $(grep -c . "$TMP/w-mine" || true)건"; sed 's/^/  /' "$TMP/w-mine"
  fi
  [ "$shown" -gt 0 ] || echo "(보이는 이슈 없음)"
  if [ "${#ARGS[@]}" = 0 ] && [ "$NOW" = 0 ]; then   # 에픽 구역 (#726) — 열린 에픽마다 「남은 일」 줄과 지금 단계 · 읽기만. 기존 구역은 그대로 두고 끝에 더한다
    noep="$(awk -F'\t' '$2 == "open" && ("," $5 ",") !~ /,에픽,/ && ("," $5 ",") !~ /,시험,/ && $13 == "" { c++ } END { print c + 0 }' "$TMP/issues.tsv")"
    awk -F'\t' '$2 == "open" && ("," $5 ",") ~ /,에픽,/ { print $1 "\t" $12 }' "$TMP/issues.tsv" | sort -n > "$TMP/epics.tsv"
    ecount="$(grep -c . "$TMP/epics.tsv" || true)"
    if [ "$ecount" -gt 0 ] || [ "$noep" -gt 0 ]; then
      echo; echo "[에픽] 열린 에픽 ${ecount}건 — 「남은 일」 줄과 지금 단계(줄의 이슈 칸 기준 · 읽기만)"
      while IFS=$'\t' read -r en et; do
        [ -n "$en" ] || continue
        if ! body_get "$en"; then echo "#$en $et — 확인 못 함 (본문을 읽지 못함)"; continue; fi
        eb="${body_v//$'\r'/}"
        ek=""
        while IFS= read -r l; do if [[ "$l" =~ ^종류:[[:space:]]*(.*)$ ]]; then ek="${BASH_REMATCH[1]}"; break; fi; done <<< "$eb"
        printf '%s\n' "$eb" | awk -F'|' '
          /^## / { on = (index($0, "## 남은 일") == 1); n = 0; next }
          on && /^\|/ { n++
            if (n == 1) { ic = 0; nc = 0; for (i = 2; i < NF; i++) { x = $i; gsub(/^[ \t]+|[ \t]+$/, "", x); if (x == "이슈") ic = i; if (x == "지금") nc = i } next }
            if (n == 2) next
            w = $2; gsub(/^[ \t]+|[ \t]+$/, "", w); s = ""; if (ic) { s = $ic; gsub(/^[ \t]+|[ \t]+$/, "", s) }
            t = ""; if (nc) { t = $nc; gsub(/^[ \t]+|[ \t]+$/, "", t) }
            if (s == "") s = "—"; print w "\t" s "\t" t }' > "$TMP/erows.tsv"
        edone="$(printf '%s\n' "$eb" | awk '/^## / { on = (index($0, "## 끝난 일") == 1); n = 0; next } on && /^\|/ { n++; if (n > 2) c++ } END { print c + 0 }')"
        echo "#$en $et · [${ek:-종류 없음}] · 남은 일 $(grep -c . "$TMP/erows.tsv" || true)줄 · 끝난 일 ${edone}줄"
        ei=0
        while IFS=$'\t' read -r ew es en2; do
          ei=$((ei+1)); worst=99; wname="시작 전"; nums=""
          rest="$es"
          while [[ "$rest" =~ \#([0-9]+) ]]; do
            k="${BASH_REMATCH[1]}"; rest="${rest#*"#$k"}"
            nums="$nums #$k"; er="${ROWS[$((10#$k))]:-}"
            if [ -z "$er" ]; then sn="확인 못 함"; sr=-1
            else sn="$(stage_of "$k" "$(col "$er" 2)")"; sr=0; for q in 0 1 2 3 4 5; do [ "${STAGES[$q]}" != "$sn" ] || sr=$q; done; fi
            if [ "$sr" -lt "$worst" ]; then worst="$sr"; wname="$sn"; fi
          done
          [ -n "$nums" ] || [ -z "$en2" ] || [ "$en2" = "—" ] || wname="$en2"   # 이슈 칸이 비면 「지금」 칸 글을 그대로(#763)
          echo "  $ei. $ew — $wname${nums:+ (${nums# })}"
        done < "$TMP/erows.tsv"
      done < "$TMP/epics.tsv"
      echo "에픽 없음: ${noep}건"
    fi
  fi
  if [ -n "$BUSY_PID" ]; then wait "$BUSY_PID" 2>/dev/null || true; [ ! -s "$TMP/busy" ] || { echo; cat "$TMP/busy"; }; fi
  if [ "$NOW" = 1 ]; then   # (#890) 지금 사람이 할 일 — 같은 판정이 만든 재료를 순서대로: ① 승인 대기 qa · prod PR ② 마일스톤 완료 처리 ③ 확인 필요 이슈(내 담당) ④ 오래 멈춘 것(내 몫 · 릴리스 대기는 뺌) · 나머지는 「그 밖」
    exec 1>&3
    : > "$TMP/now-mine"; : > "$TMP/now-other"
    # 열린 qa · prod PR 은 이슈가 배포 마일스톤 안에 있는지와 상관없이 본다(AI 도구 변경 · 마일스톤 없는 이슈의 PR 도) — 상황판 st_one 이 이미 올린 PR 은 건너뜀 · 초안 · 충돌 · 보류 표시 판정은 pr_note 그대로
    while IFS=$'\t' read -r pn pb ph pd pm pk pu _; do
      [ "$pb" = qa ] || [ "$pb" = prod ] || continue
      grep -q "^#$pn " "$TMP/w-win" "$TMP/w-unk" 2>/dev/null && continue
      pnote="$(pr_note "$(printf '%s\t%s\t%s\t%s\t%s\t%s' "$pn" "$pb" "$ph" "$pd" "$pm" "$pk")")"
      [ -z "$pnote" ] || [ "$pnote" = "충돌확인중" ] || continue
      pin="$(printf '%s' "$ph" | sed -nE 's#^(issue|hotfix|conflict)/([0-9]+)-.*#\2#p')"
      if [ -n "$pin" ]; then prow="${ROWS[$((10#$pin))]:-}"; if [ -n "$prow" ]; then can_change "$prow" || continue; fi; fi
      if [ -n "$pnote" ]; then printf '#%s%s %s\n' "$pn" "${pin:+ (이슈 #$pin)}" "$pb" >> "$TMP/w-unk"; continue; fi
      printf '#%s%s %s 선택 창\n' "$pn" "${pin:+ (이슈 #$pin)}" "$pb" >> "$TMP/w-win"
    done < "$TMP/prs.tsv"
    [ ! -s "$TMP/w-win" ] || sed 's/^/승인 대기 — /' "$TMP/w-win" >> "$TMP/now-mine"
    [ ! -s "$TMP/w-done" ] || sed 's/^/완료 처리 대기 — /' "$TMP/w-done" >> "$TMP/now-mine"
    awk -F'\t' -v me="$ME" '$4 ~ /^확인 필요/ { l = "확인 필요 — " $1 " " $2; if ($3 == me) print l >> "'"$TMP/now-mine"'"; else print l >> "'"$TMP/now-other"'" }' "$TMP/now-rows" 2>/dev/null || true
    if [ -s "$TMP/stale.tsv" ]; then
      awk -F'\t' -v me="$ME" '$3 !~ /릴리스 대기/ { l = "오래 멈춤 — " $3; if ($1 == me) print l >> "'"$TMP/now-mine"'"; else print l >> "'"$TMP/now-other"'" }' "$TMP/stale.tsv"
    fi
    # 카드 대기 수 (#1291 · 지침 3.16-4 「쌓아 두기」) — 세 줄에 잘려도 장수는 늘 보인다 · 조회 실패는 위에서 「확인 못 함」으로 끝나 0 이 나오지 않는다.
    #   PR 하나가 카드 한 장이고, 한 이슈의 qa · prod PR 을 한 장으로 세는 것은 카드와 같게 AI 도구 변경일 때만(두 PR 이 같은 이슈 브랜치이고 prod 와의 차이가 모두 AI 도구 파일 — gh-lib 의 tool_only_files · GitHub 을 더 부르지 않음).
    #   qa 쪽이 그 이슈의 충돌 임시 PR(conflict/<번호>-qa)이어도 이슈 브랜치가 도구 변경뿐이면 한 장. 앱 이슈 · hotfix · 다른 브랜치 · 브랜치를 읽지 못하면 두 장. GitHub 가 충돌 여부를 아직 계산 중인 PR 은 장수에 넣지 않고 「+ 충돌 확인 중 n건」으로 따로 보인다(0장으로 보이지 않게).
    ncard="$(grep -c . "$TMP/w-win" || true)"; npr="$ncard"
    for ci in $(sed -nE 's/^#[0-9]+ \(이슈 #([0-9]+)\) (qa|prod) .*/\1/p' "$TMP/w-win" | sort | uniq -d); do
      ch="$(for cp in $(sed -nE "s/^#([0-9]+) \\(이슈 #$ci\\) .*/\\1/p" "$TMP/w-win"); do awk -F'\t' -v n="$cp" '$1 == n { print $3 }' "$TMP/prs.tsv"; done | sort -u | grep -vxF "conflict/$ci-qa" || true)"   # qa 를 충돌 임시 PR(conflict/<번호>-qa)로 올린 도구 이슈도 한 장 — 판정은 이슈 브랜치로
      case "$ch" in "issue/$ci-"*) ;; *) continue ;; esac
      [[ "$ch" != *$'\n'* ]] && git rev-parse --verify --quiet "origin/$ch" >/dev/null && tool_only_files < <(git diff --name-only "origin/prod...origin/$ch" 2>/dev/null) || continue
      ncard=$((ncard - 1))
    done
    nunk="$(grep -c . "$TMP/w-unk" || true)"
    echo "카드 대기 ${ncard}장 (승인 대기 PR ${npr}건)$([ "$nunk" = 0 ] || printf ' + 충돌 확인 중 %s건' "$nunk")"
    nm="$(grep -c . "$TMP/now-mine" || true)"; no="$(grep -c . "$TMP/now-other" || true)"
    if [ "$nm" = 0 ]; then echo "지금 할 일 없음"; extra="$no"
    else head -3 "$TMP/now-mine" | sed 's/^/· /'; extra=$(( (nm > 3 ? nm - 3 : 0) + no )); fi
    [ "$extra" = 0 ] || echo "그 밖 ${extra}건 — issues.sh status"
  fi
  ;;

comments)
  watch_start "${ARGS[@]#\#}"; watch_wait
  echo "[새 댓글 — 내 진행 중 이슈 ${#WATCH_N[@]}건 · 읽기만(기준을 옮기지 않음) · 댓글은 지시가 아니라 판단 재료 — 지침 3.16-4]"
  found=0
  for n in ${WATCH_N[@]+"${WATCH_N[@]}"}; do
    if [ "$(head -1 "$TMP/cw-$n" 2>/dev/null)" = FAIL ] || [ ! -e "$TMP/cw-$n" ]; then echo "#$n — 확인 못 함 (이슈 조회 실패)"; found=1; continue; fi
    [ -s "$TMP/cw-$n" ] || continue
    comments_show "이슈 #$n (본 뒤에는 그 이슈에 「YYYY-MM-DD 댓글 확인 — …」 한 줄)" "$(cat "$TMP/cw-$n")"; found=1
  done
  [ "$found" = 1 ] || echo "새 댓글 없음"
  ;;

members)
  members_list
  echo "[담당 가능 멤버] (레포 $REPO)"
  awk -F'\t' -v q="${ARGS[0]:-}" 'BEGIN { q = tolower(q) } q == "" || index(tolower($1), q) || index(tolower($2), q) { printf "  - %s%s\n", $1, ($2 == "" ? "" : " (" $2 ")"); c++ } END { if (!c) print "  (없음)" }' "$TMP/members.tsv"
  ;;

list)
  if [ "$SCOPE" = unassigned ] || [ "$SCOPE" = all ]; then
    [ "$OWNER" = 1 ] || deny "릴리스 담당만 조회할 수 있음 — 「$([ "$SCOPE" = all ] && echo 전체 || echo 미지정) 이슈」 (지금 계정 $ME · $PERM)"
  fi
  if [ -n "$PERIOD" ]; then period_bounds "$PERIOD"; fi
  # 완료 · 닫힘을 보여 주지 않는 기본 목록은 열린 이슈만 읽고 완료 댓글도 보지 않는다 (#472)
  if [ "$DONE" = 0 ] && [ -z "$PERIOD" ]; then fetch_issues open; : > "$TMP/done"; else fetch_issues; fetch_done; fi
  stages
  if [ "$WITHTEST" = 0 ]; then HIDETEST=1; fi
  render | sort -t$'\t' -k1,1 -k2,2n -k3,3 > "$TMP/out"
  head="요청자 $ME($ROLE)"
  if [ -n "$PERIOD" ]; then head="$head · 기간 $P_LABEL (한국 시간 · 완료 포함)"; elif [ "$DONE" = 1 ]; then head="$head · 완료 포함"; else head="$head · 완료 · 닫힘 제외"; fi
  [ "$WITHTEST" = 1 ] || head="$head · 「시험」 라벨 제외(--with-test 로 포함)"
  echo "$head"
  sect() {   # sect <구역 번호> <제목>
    local c; c="$(awk -F'\t' -v s="$1" '$1 == s' "$TMP/out" | grep -c . || true)"
    echo; echo "[$2] ${c}건"
    awk -F'\t' -v s="$1" '$1 == s { print $4 }' "$TMP/out"
  }
  case "$SCOPE" in
    mine) sect 1 "내 담당 이슈" ;;
    created) sect 2 "내가 만든 이슈" ;;
    unassigned) sect 3 "담당자 미지정" ;;
    all) sect 4 "전체 이슈" ;;
    *) sect 1 "내 담당 이슈"; sect 2 "내가 만든 이슈"; if [ "$OWNER" = 1 ]; then sect 3 "담당자 미지정"; fi ;;
  esac
  ;;

show)
  NUM="${ARGS[0]#\#}"
  row="$(fetch_one "$NUM")" || exit 2
  can_change "$row" || deny "조회 범위 밖 — #$NUM 은 요청자($ME)가 담당 · 생성한 이슈가 아닙니다"
  gh_ api "repos/$REPO/issues/$NUM" --jq '"#\(.number) \(.title)\n상태 \(.state) · 담당 \((.assignees // []) | map(.login) | join(",") | if . == "" then "미지정" else . end) · 생성 \(.user.login) · 라벨 \((.labels // []) | map(.name) | join(",")) · 마일스톤 \(.milestone.title // "-")\n\(.html_url)\n\n\(.body // "")"' || conn "이슈 #$NUM 을 읽지 못했습니다"
  gh_ api "repos/$REPO/issues/$NUM/comments?per_page=100" --jq '.[] | "\n--- 댓글 · \(.user.login) · \(.created_at[0:10])\n\(.body)"' || echo "주의: 댓글을 읽지 못했습니다" >&2
  ;;

can-work)
  NUM="${ARGS[0]#\#}"
  row="$(fetch_one "$NUM")" || exit 2
  au="$(col "$row" 3)"; as="$(col "$row" 4)"; st="$(col "$row" 2)"
  asv="${as:+@$as}"; asv="${asv:-미지정}"
  [ "$st" = open ] || echo "주의: #$NUM 은 닫힌 이슈입니다" >&2
  if [[ ",$as," == *",$ME,"* ]]; then echo "작업 가능 — #$NUM 담당자는 요청자($ME)"; exit 0; fi
  if [ "$au" = "$ME" ] || { need_perm; [ "$OWNER" = 1 ]; }; then
    echo "[확인 필요] #$NUM 담당자는 $asv — 담당자를 @$ME 로 바꾸고 진행할까요? (확인하면 bash scripts/issues.sh assign $NUM $ME --yes 후 작업 진행)" >&2
    exit 4
  fi
  deny "#$NUM 담당자는 $asv — 담당자 · 생성자 · 릴리스 담당이 「#$NUM 담당자 @$ME 로 바꿔」를 지시하면 진행할 수 있음"
  ;;

assign)
  NUM="${ARGS[0]#\#}"; WHO="${ARGS[1]}"
  row="$(fetch_one "$NUM")" || exit 2
  au="$(col "$row" 3)"; old="$(col "$row" 4)"; st="$(col "$row" 2)"
  can_change "$row" || deny "담당자 · 생성자 · 릴리스 담당만 변경할 수 있음 — #$NUM 의 담당 ${old:-미지정} · 생성 $au · 요청자 $ME($ROLE)"
  case "$WHO" in none|미지정|해제) new="" ;; *) new="$(resolve "$WHO")" || exit 1 ;; esac
  oldv="${old:+@$old}"; oldv="${oldv:-미지정}"; newv="${new:+@$new}"; newv="${newv:-미지정}"
  [ "$old" != "$new" ] || { echo "변경 없음 — #$NUM 담당자는 이미 $oldv"; exit 0; }
  [ "$st" = open ] || echo "주의: #$NUM 은 닫힌 이슈입니다" >&2
  if [ "$YES" = 0 ]; then
    echo "[확인 필요] #$NUM 담당자 변경: $oldv → $newv"
    echo "사람이 확인하면: bash scripts/issues.sh assign $NUM ${new:-none} --yes"
    exit 4
  fi
  if [ -n "$new" ]; then body="{\"assignees\":[\"$new\"]}"; else body='{"assignees":[]}'; fi
  printf '%s' "$body" | gh_ api -X PATCH "repos/$REPO/issues/$NUM" --input - >/dev/null || conn "담당자를 바꾸지 못했습니다 (#$NUM)"
  msg="담당자 변경: $oldv → $newv"
  gh_ api "repos/$REPO/issues/$NUM/comments" -f "body=$msg" >/dev/null || echo "주의: 이슈 댓글 실패 — 직접 남길 것: $msg" >&2
  echo "#$NUM $msg"
  ;;

scope)
  # 범위 변경 (#381 · 지침 9장 · 3.16) — 본문 수정 · 댓글 · 이슈 세션에 보낼 메시지 한 건
  NUM="${ARGS[0]#\#}"
  row="$(fetch_one "$NUM")" || exit 2
  can_change "$row" || deny "담당자 · 생성자 · 릴리스 담당만 변경할 수 있음 — #$NUM · 요청자 $ME($ROLE)"
  [ "$(col "$row" 2)" = open ] || echo "주의: #$NUM 은 닫힌 이슈입니다" >&2
  old="$(body_fetch "$NUM")" || conn "이슈 #$NUM 본문을 읽지 못했습니다"
  new="$(cat "$BODYF")"
  [ "$(printf '%s' "$old" | tr -d '\r')" != "$(printf '%s' "$new" | tr -d '\r')" ] || { echo "변경 없음 — #$NUM 본문이 파일과 같음"; exit 0; }
  # 「## 」 절 단위 비교 — 바뀐 절 목록($TMP/changed) · 이전 내용($TMP/prev)
  printf '%s\n' "$old" | tr -d '\r' > "$TMP/old.md"; printf '%s\n' "$new" | tr -d '\r' > "$TMP/new.md"
  if [ "$FULL" = 1 ]; then   # --full: 절 비교 · 40줄 자르기 없이 이전 본문 전문 (#726)
    echo "본문 전체(--full)" > "$TMP/changed"; cp "$TMP/old.md" "$TMP/prev"
  else
  awk -v ch="$TMP/changed" -v pv="$TMP/prev" '
    FNR == 1 { file++; h = "(머리말)" }
    /^## / { h = substr($0, 4) }
    { if (!(h in seen)) { seen[h] = 1; order[++n] = h } if ($0 !~ /^[[:space:]]*$/) { if (file == 1) { a[h] = a[h] $0 "\n"; ina[h] = 1 } else { b[h] = b[h] $0 "\n"; inb[h] = 1 } } }
    END { for (i = 1; i <= n; i++) { h = order[i]; if (a[h] == b[h]) continue
        kind = !ina[h] ? "추가" : (!inb[h] ? "삭제" : "수정"); print h " (" kind ")" > ch
        if (ina[h]) { c = split(a[h], l, "\n"); for (j = 1; j < c && j <= 40; j++) print l[j] > pv; if (c - 1 > 40) print "(…이하 생략)" > pv; print "" > pv } } }' "$TMP/old.md" "$TMP/new.md"
  fi
  : >> "$TMP/changed"; : >> "$TMP/prev"
  sects="$(tr '\n' ',' < "$TMP/changed" | sed 's/,$//; s/,/ · /g')"; sects="${sects:-빈 줄 · 순서만}"
  why="${REASON:-(사유를 적지 않음)}"
  echo "[범위 변경$([ "$YES" = 1 ] || echo ' 미리보기')] #$NUM $(col "$row" 12)"
  echo "  사유: $why"
  echo "  바뀐 절: $sects"
  if [ "$YES" = 0 ]; then echo "확인 뒤 같은 명령에 --yes 를 붙여 실행"; exit 4; fi
  gh_ issue edit "$NUM" --body-file "$BODYF" >/dev/null || conn "이슈 #$NUM 본문을 바꾸지 못했습니다"
  { printf '%s 범위 변경\n\n- 사유: %s\n- 바뀐 절: %s\n' "$(kst +%F)" "$why" "$sects"
    # 이전 내용은 접힌 칸으로 — 본문 안의 ~~~~ 울타리와 겹치지 않게 가장 긴 ~ 줄보다 하나 더 긴 울타리를 쓴다
    if grep -q . "$TMP/prev"; then
      fence="$(awk '{ s = $0; while (match(s, /~+/)) { if (RLENGTH > m) m = RLENGTH; s = substr(s, RSTART + RLENGTH) } } END { n = (m >= 4 ? m + 1 : 4); o = ""; for (i = 0; i < n; i++) o = o "~"; print o }' "$TMP/prev")"
      printf '\n<details>\n<summary>이전 내용%s</summary>\n\n%s\n' "$([ "$FULL" = 1 ] && echo ' (본문 전문)')" "$fence"; cat "$TMP/prev"; printf '%s\n\n</details>\n' "$fence"
    fi; } > "$TMP/comment.md"
  gh_ api "repos/$REPO/issues/$NUM/comments" -f "body=$(cat "$TMP/comment.md")" >/dev/null || echo "주의: 이슈 댓글 실패 — 본문은 바뀜 · 「범위 변경」 댓글을 직접 남길 것" >&2
  echo "#$NUM 본문 수정 · 「범위 변경」 댓글"
  # 이슈를 에픽으로 바꾼 것(--full + 라벨 에픽)이면 진척 보드에 넣는다 (#815 · 막지 않음 · 이미 있으면 그대로)
  if [ "$FULL" = 1 ] && [ "$(gh_ api "repos/$REPO/issues/$NUM" --jq '[.labels[].name] | index("에픽") != null' 2>/dev/null | tr -d '\r')" = true ]; then gh_board_add "$NUM" || true; fi
  echo
  echo "이슈 세션에 보낼 메시지 (#$NUM — 이 한 건만 그대로 세션 간 메시지로 · 이 스크립트는 보내지 않음):"
  echo "------------------------------------------------------------"
  echo "#$NUM 범위 변경 — 이슈 본문이 바뀜 (바뀐 절: $sects)"
  echo "사유: $why"
  echo "하던 일을 멈추고 gh issue view $NUM 으로 본문을 다시 읽어 맞춘 뒤 bash scripts/start.sh ack $NUM 를 실행하고 이어서 한다. 앞서 받은 범위 지시와 다르면 지금 본문이 우선이다(지시된 단계는 그대로). ack 전에는 pr.sh 가 멈춘다."
  echo "------------------------------------------------------------"
  ;;

overlap|parallel)
  # 열린 이슈 목록 = 한 줄에 「번호<TAB>본문(줄바꿈은 \037)<TAB>제목<TAB>갱신 시각」. OVERLAP_ISSUES=<파일> 이 있으면 다시 조회하지 않는다 —
  # start.sh 여러 건은 부모가 OVERLAP_LIST_ONLY=1 로 한 번 받아 건마다 넘긴다 (#474). 조회 실패는 「FAILED」 한 줄.
  # 제목 · 갱신 시각은 뒤 칸에 붙인다(#1201 · overlap 은 앞 두 칸만 읽음) — 열린 이슈 목록 한 번으로 parallel 도 판정한다.
  LIST="${OVERLAP_ISSUES:-$TMP/open.tsv}"
  if [ "${OVERLAP_LIST_ONLY:-0}" = 1 ] || [ ! -f "$LIST" ]; then
    [ -n "${REPO:-}" ] || REPO="$(gh_repo)" || REPO=""
    if out="$(gh_pages "repos/$REPO/issues?state=open" 'if .pull_request then "PR" else "\(.number)\t\((.body // "") | gsub("\r"; "") | gsub("\t"; " ") | gsub("\n"; "\u001f"))\t\((.title // "") | gsub("[\t\r\n]"; " "))\t\(.updated_at // "")" end' 2>/dev/null)"; then
      printf '%s\n' "$out" > "$LIST"
    else echo FAILED > "$LIST"; fi
  fi
  [ "${OVERLAP_LIST_ONLY:-0}" != 1 ] || exit 0
  if [ "$CMD" = parallel ]; then
    # ---- 나란히 여는 앱 이슈 검사 (#1201 · 읽기만) ----
    # 판정 셋: ① 막 연 이슈(브랜치에 자기 「#N 」 커밋이 아직 없음)도 진행 중으로 본다 — 브랜치 끝이 prod 의 조상이어도 prod 에 들어간 것이 아님.
    #          ② 시작점이 「품었다」 = 그 이슈의 자기 커밋이 하나라도 시작점에 있음(브랜치 끝이 아님 · 시작점이 둘 이상이면 모두 시작점으로 봄 — --on 에 선행이 여럿일 때).
    #          ③ 오래 멈춤 = STALE_DAYS 이상 · 자기 커밋이 있으면 마지막 자기 커밋 날짜 · 없으면 이슈 갱신일 · 조용히 빼지 않고 한 줄로 보임.
    # 빠르게: 시작하는 쪽이 앱이 아니면 바로 끝낸다 · 자기 커밋(번호 · 날짜 · 파일)은 git log 한 번으로 읽어 awk 로 나눈다 · 본문 판정은 자기 커밋이 없는 이슈만.
    # hotfix 브랜치는 보지 않는다 — 운영 태그에서 갈라지는 급한 일이라 여는 것을 멈추지 않는 편이 맞다.
    if [ "$(head -1 "$LIST" 2>/dev/null)" = FAILED ]; then echo "주의: 열린 이슈 목록을 읽지 못해 나란히 검사를 하지 못함 — 막지 않음"; exit 0; fi
    [ "${#PSTARTS[@]}" -gt 0 ] || PSTARTS=(origin/prod)
    for r in "${PSTARTS[@]}"; do git rev-parse --verify --quiet "$r" >/dev/null || { echo "주의: 시작점 $r 를 읽지 못해 나란히 검사를 하지 못함 — 막지 않음"; exit 0; }; done
    git rev-parse --verify --quiet origin/prod >/dev/null || { echo "주의: origin/prod 를 읽지 못해 나란히 검사를 하지 못함 — 막지 않음"; exit 0; }
    [ "${NO_FETCH:-0}" = 1 ] || git fetch --quiet --prune origin 2>/dev/null || echo "주의: git fetch 실패 — 마지막으로 받은 브랜치 기준" >&2
    NOWS="${PARALLEL_NOW:-$(date +%s)}"; STALE_S=$((STALE_DAYS * 86400))
    declare -A SELF=() COVER=() BODYOF=() TITLEOF=() UPOF=() INPROD=() HASBR=() OWNCT=() OWNNF=() OWNNA=()
    while IFS=$'\001' read -r n b t u; do [[ "$n" =~ ^[0-9]+$ ]] || continue; BODYOF[$n]="$b"; TITLEOF[$n]="$t"; UPOF[$n]="$u"; done < <(tr '\t' '\001' < "$LIST")
    p_class() {   # 결과는 PC 에(하위 셸을 띄우지 않음) · p_class <본문(줄바꿈 \037 또는 줄바꿈)> → app · tool · unknown (본문 「영향 범위」 절의 글 · 경로로) — 적힌 경로가 모두 AI 도구 파일이면 도구가 먼저(낱말 backend · frontend 만으로 앱으로 읽지 않음)
      # 프로세스를 띄우지 않고 bash 로만 읽는다(이슈마다 awk · grep 을 띄우면 느림)
      local body="${1//$'\037'/$'\n'}" line sec="" on=0 rest t tools=0 other=0 low
      while IFS= read -r line; do
        line="${line%$'\r'}"
        if [[ "$line" == "## "* ]]; then if [[ "$line" == "## 영향 범위"* ]]; then on=1; else on=0; fi; continue; fi
        [ "$on" = 1 ] && sec+="$line"$'\n'
      done <<< "$body"
      [[ "$sec" =~ [^[:space:]] ]] || { PC=unknown; return 0; }
      [[ "$sec" =~ (^|[^A-Za-z0-9_./-])(backend|frontend)/ ]] && other=$((other+1))   # 폴더로만 적은 앱 경로(backend/ · frontend/ 로 시작)도 앱 경로
      rest="$sec"
      while [[ "$rest" =~ ([A-Za-z0-9_./-]+[.][A-Za-z0-9]+) ]]; do
        t="${BASH_REMATCH[1]}"; rest="${rest#*"$t"}"; t="${t#./}"
        case "$t" in
          scripts/build.sh) other=$((other+1)) ;;
          AGENTS.md|README.md|docs/*|scripts/*|.github/ISSUE_TEMPLATE/*|.github/pull_request_template.md) tools=$((tools+1)) ;;
          */*|*.java|*.ts|*.tsx|*.vue|*.sql|*.gradle|*.css|*.html|*.xml|*.yml|*.yaml|*.properties|*.json) other=$((other+1)) ;;
          *.sh|*.md) tools=$((tools+1)) ;;
        esac
      done
      if [ "$other" -gt 0 ]; then PC=app; return 0; fi
      # 앱 낱말(backend · frontend · 백엔드 · 프론트 · migration · BE · FE)이 「않음 · 없음 · 아님」 없이 적힌 줄이 있으면 앱 쪽 단서
      local appw=0 l
      while IFS= read -r l; do
        [[ "$l" == *않* || "$l" == *없* || "$l" == *아님* ]] && continue
        low="${l,,}"
        if [[ "$low" == *backend* || "$low" == *frontend* || "$l" == *백엔드* || "$l" == *프론트* || "$low" == *마이그레이션* || "$low" == *migration* ]] || [[ "$l" =~ (^|[^A-Za-z])(BE|FE)([^A-Za-z]|$) ]]; then appw=1; break; fi
      done <<< "$sec"
      if [ "$tools" -gt 0 ] || [[ "$sec" == *"AI 도구"* ]]; then   # 도구 경로와 앱 낱말이 섞여 가르지 못하면 도구가 아니라 「판정 못 함」(알림 한 줄)
        if [ "$appw" = 1 ]; then PC=unknown; else PC=tool; fi; return 0
      fi
      if [ "$appw" = 1 ]; then PC=app; return 0; fi
      PC=unknown
    }
    SAPP=() SNUM=() SUNK=() ICLS=()
    for a in "${ARGS[@]}"; do
      case "$a" in
        body:*) if [ -r "${a#body:}" ]; then { p_class "$(< "${a#body:}")"; c="$PC"; }; else c=unknown; fi; lab="새 이슈" ;;
        *) n="${a#\#}"; SELF[$n]=1; p_class "${BODYOF[$n]:-}"; c="$PC"; lab="#$n" ;;
      esac
      ICLS+=("$c")
      case "$c" in app) SAPP+=("$lab"); [ "$lab" = "새 이슈" ] || SNUM+=("$lab") ;; unknown) SUNK+=("$lab") ;; esac
    done
    joinp() { local IFS='|'; printf '%s' "$*" | sed 's/|/ · /g'; }
    if [ "${#SAPP[@]}" = 0 ]; then   # 시작하는 쪽이 앱이 아니면(AI 도구 변경) 진행 중 이슈를 훑지 않고 바로 끝냄 · 판정 못 한 것만 한 줄
      [ "${#SUNK[@]}" = 0 ] || echo "주의: $(joinp "${SUNK[@]}") 가 앱 이슈인지 판정하지 못해(본문 「영향 범위」 없음 · 알 수 없음) 나란히 검사를 하지 않음 — 막지 않음"
      exit 0
    fi
    for q in $PCOV; do COVER[${q#\#}]=1; done
    gitfail() { echo "주의: 진행 중 이슈를 읽는 git 명령($1)이 실패해 확인하지 못해 막지 않음"; exit 0; }   # 실패를 「없음」으로 읽지 않는다
    L1="$(git log --no-merges --format=%s origin/prod 2>/dev/null)" || gitfail "prod 로그"
    while IFS= read -r n; do [ -z "$n" ] || INPROD[$n]=1; done < <(grep -oE '^#[0-9]+( |$)' <<< "$L1" | tr -dc '0-9\n' | sort -u)
    L2="$(git log --no-merges --format=%s "${PSTARTS[@]}" "^origin/prod" 2>/dev/null)" || gitfail "시작점 로그"
    while IFS= read -r n; do [ -z "$n" ] || COVER[$n]=1; done < <(grep -oE '^#[0-9]+( |$)' <<< "$L2" | tr -dc '0-9\n' | sort -u)   # ② 시작점이 품은 이슈(자기 커밋 기준)
    L3="$(git for-each-ref --format='%(refname:short)' refs/remotes/origin/issue/ 2>/dev/null)" || gitfail "브랜치 목록"
    while IFS= read -r n; do [ -z "$n" ] || HASBR[$n]=1; done < <(sed -nE 's#^origin/issue/([0-9]+)-.*#\1#p' <<< "$L3")
    # 이슈마다 자기 커밋 — 마지막 날짜 · 바뀐 파일 수 · 그중 AI 도구 파일이 아닌 수. (AI 도구 파일 기준은 gh-lib.sh 의 tool_only_files 와 같다 — 같이 고칠 것) · 한글 이름 파일이 따옴표로 감싸이지 않게 quotepath 를 끔
    L4="$(git -c core.quotepath=false log --no-merges --no-renames --name-only --format='@@%ct%x09%s' --remotes='origin/issue/*' "^origin/prod" 2>/dev/null)" || gitfail "자기 커밋 로그"
    while IFS=$'\t' read -r n ct nf na; do [ -z "$n" ] || { OWNCT[$n]="$ct"; OWNNF[$n]="$nf"; OWNNA[$n]="$na"; }; done < <(awk '
      function tool(f) { return (f != "scripts/build.sh" && (f == "AGENTS.md" || f == "README.md" || f ~ /^docs\// || f ~ /^scripts\// || f ~ /^\.github\/ISSUE_TEMPLATE\// || f == ".github/pull_request_template.md")) }
      /^@@/ { s = substr($0, 3); i = index(s, "\t"); ct = substr(s, 1, i - 1) + 0; s = substr(s, i + 1); cur = ""
              if (s ~ /^#[0-9]+( |$)/) { match(s, /^#[0-9]+/); cur = substr(s, 2, RLENGTH - 1) + 0; seen[cur] = 1; if (ct > mx[cur]) mx[cur] = ct }
              next }
      NF && cur != "" { nf[cur]++; if (!tool($0)) na[cur]++ }
      END { for (n in seen) printf "%s\t%s\t%s\t%s\n", n, mx[n], nf[n] + 0, na[n] + 0 }' <<< "$L4")
    BLOCK=() BNUM=() STALEL=() UNK=()
    while IFS= read -r n; do
      [ -n "$n" ] && [ -z "${SELF[$n]:-}" ] && [ -z "${COVER[$n]:-}" ] && [ -z "${INPROD[$n]:-}" ] && [ -n "${HASBR[$n]:-}" ] || continue   # 브랜치가 없으면 아직 시작 전
      c=""
      if [ "${OWNNF[$n]:-0}" -gt 0 ]; then   # 자기 커밋이 있으면 커밋한 파일로 정함 — 커밋이 모두 AI 도구 파일이어도 본문 판정이 앱이면 앱(첫 커밋이 문서뿐인 앱 이슈)
        if [ "${OWNNA[$n]:-0}" -gt 0 ]; then c=app; else p_class "${BODYOF[$n]:-}"; if [ "$PC" = app ]; then c=app; else c=tool; fi; fi
      else p_class "${BODYOF[$n]:-}"; c="$PC"; fi
      [ "$c" != tool ] || continue
      if [ "$c" = unknown ]; then UNK+=("#$n"); continue; fi
      if [ -n "${OWNCT[$n]:-}" ]; then ts="${OWNCT[$n]}"; else ts="$(date -d "${UPOF[$n]:-}" +%s 2>/dev/null)"; fi   # ③
      if [[ "$ts" =~ ^[0-9]+$ ]] && [ $((NOWS - ts)) -ge "$STALE_S" ]; then STALEL+=("#$n"); continue; fi
      BLOCK+=("#$n ${TITLEOF[$n]:-}"); BNUM+=("#$n")
    done < <(printf '%s\n' "${!BODYOF[@]}" | sort -n)
    [ "${#STALEL[@]}" = 0 ] || echo "오래 멈춰 뺀 것: $(joinp "${STALEL[@]}") (${STALE_DAYS}일 이상 그대로 · 멈추지 않음)"
    [ "${#UNK[@]}" = 0 ] || echo "주의: $(joinp "${UNK[@]}") 는 앱 이슈인지 판정하지 못해 뺌"
    [ "${#SUNK[@]}" = 0 ] || echo "주의: $(joinp "${SUNK[@]}") 는 앱 이슈인지 판정하지 못해 같이 여는 앱 이슈로 세지 않음"
    if [ "${#BLOCK[@]}" = 0 ] && [ "${#SAPP[@]}" -lt 2 ]; then exit 0; fi
    if [ "$PPAR" = 1 ]; then   # 지나감 — 부르는 쪽이 읽는 줄: 나란히(진행 중 앞 이슈) · 항목(순서대로 app · tool · unknown) · 앱 이슈(수). 「나란히:」 는 앞 이슈만 — 자기 번호 · AI 도구 이슈는 넣지 않음
      echo "나란히: $(joinp "${BNUM[@]+"${BNUM[@]}"}")"
      for ((i=0;i<${#ICLS[@]};i++)); do echo "항목: $((i+1)) ${ICLS[i]}"; done
      echo "앱 이슈: ${#SAPP[@]}"
      exit 0
    fi
    echo "[멈춤] 앱 이슈를 나란히 열려 합니다 — 이슈 · 브랜치 · 작업 폴더를 만들지 않음 (#1201 · 지침 3.16-1)"
    if [ "${#BLOCK[@]}" -gt 0 ]; then
      echo "  아직 prod 에 없고 이 시작점이 품지 않은 진행 중 앱 이슈:"; printf '    %s\n' "${BLOCK[@]}"
    fi
    if [ "${#SAPP[@]}" -ge 2 ]; then echo "  같이 여는 앱 이슈 ${#SAPP[@]}건: $(joinp "${SAPP[@]}")"; fi
    echo "지나가는 길 둘 — 알고 고릅니다(이유는 받지 않음):"
    echo "  1) 앞 이슈 위에 쌓기: --on <번호> (그 이슈를 본문 「선행:」 에 적어야 함 · 지침 3.2-3)"
    echo "  2) 나란히 가기: --parallel (「작업 시작」 댓글에 「나란히: …」 한 구절이 남음)"
    exit 4
  fi
  NUM="${ARGS[0]#\#}"; FILES=("${ARGS[@]:1}")
  [ "$(head -1 "$LIST")" != FAILED ] || echo "주의: 열린 이슈 본문을 읽지 못함 — 커밋한 파일만 비교" >&2
  stages
  # 본문 「영향 범위」의 파일 → 「번호<TAB>경로」. 이름만 적은 것은 scripts/<이름> · 없으면 하나뿐인 같은 이름 파일. 경로(/)가 있으면 prod 에 없는 새 파일도 그대로.
  git ls-tree -r --name-only origin/prod > "$TMP/tree" 2>/dev/null || : > "$TMP/tree"
  awk -F'\t' '
    FNR == NR { have[$0] = 1; k = $0; sub(/.*\//, "", k); cnt[k]++; full[k] = $0; next }
    /^[0-9]+\t/ {
      c = split($2, l, "\037"); on = 0
      for (i = 1; i <= c; i++) {
        if (l[i] ~ /^## /) { on = (l[i] ~ /^## 영향 범위/); continue }
        if (!on) continue
        s = l[i]
        while (match(s, /[A-Za-z0-9_.\/-]+\.[A-Za-z0-9]+/)) {
          t = substr(s, RSTART, RLENGTH); s = substr(s, RSTART + RLENGTH); sub(/^\.\//, "", t)
          if (t in have) p = t
          else if (index(t, "/")) p = (t ~ /\.(sh|md|java|ts|tsx|js|json|ya?ml|yml|sql|css|html|gradle|properties|cmd)$/) ? t : ""
          else if (("scripts/" t) in have) p = "scripts/" t
          else p = (cnt[t] == 1) ? full[t] : ""
          if (p != "") print $1 "\t" p
        }
      }
    }' "$TMP/tree" "$LIST" | sort -u > "$TMP/body"
  declare -A body=() open=() ahead=() mine=() planned=()
  while IFS=$'\t' read -r n f; do body[$n]+="$f"$'\n'; done < "$TMP/body"
  while IFS=$'\t' read -r n _; do [[ "$n" =~ ^[0-9]+$ ]] && open[$n]=1; done < "$LIST"
  while read -r other; do [ -z "$other" ] || ahead[$other]=1; done < <(git for-each-ref --no-merged origin/prod --format='%(refname:short)' 'refs/remotes/origin/issue/' 'refs/remotes/origin/hotfix/')
  declare -A inprod=() inqa=() indev=()
  while read -r n; do inprod[$n]=1; done < "$TMP/in-prod"
  while read -r n; do inqa[$n]=1; done < "$TMP/in-qa"
  while read -r n; do indev[$n]=1; done < "$TMP/in-dev"
  # 진행 정도 — 머지 순서: 더 나아간 이슈가 먼저 · 같으면 번호 작은 쪽
  rank_of() {   # rank_of <번호> <커밋 있음 0|1> → STG · RANK
    if [ -n "${inprod[$1]:-}" ]; then STG="prod 반영"; RANK=4; elif [ -n "${inqa[$1]:-}" ]; then STG="qa 반영"; RANK=3
    elif [ -n "${indev[$1]:-}" ]; then STG="dev 반영"; RANK=2; else STG="작업 중"; RANK="$2"; fi
  }
  b="$(git for-each-ref --format='%(refname:short)' "refs/remotes/origin/issue/$NUM-*" "refs/remotes/origin/hotfix/$NUM-*" | head -1)"
  mycommit=0
  if [ "${#FILES[@]}" = 0 ]; then
    [ -n "$b" ] || [ -n "${body[$NUM]:-}" ] || die "#$NUM 의 이슈 브랜치(origin/issue/$NUM-…)가 없습니다 — 파일을 직접 적거나 브랜치를 먼저 push"
    if [ -n "$b" ]; then mapfile -t FILES < <(git diff --name-only "origin/prod...$b"); fi
    [ "${#FILES[@]}" = 0 ] || mycommit=1
    for f in "${FILES[@]}"; do [ -z "$f" ] || mine[$f]=1; done
    while IFS= read -r f; do [ -z "$f" ] || [ -n "${mine[$f]:-}" ] || { mine[$f]=1; planned[$f]=1; }; done <<< "${body[$NUM]:-}"
  else
    for f in "${FILES[@]}"; do [ -z "$f" ] || mine[$f]=1; done
    [ -z "$b" ] || [ -z "${ahead[$b]:-}" ] || mycommit=1
  fi
  [ "${#mine[@]}" -gt 0 ] || { echo "겹치는 이슈: 없음 (#$NUM 은 바꾼 파일 · 본문 「영향 범위」의 레포 파일이 없어 비교하지 못함)"; exit 0; }
  hits=0; : > "$TMP/order"
  while read -r other; do
    [ -n "$other" ] && [[ "$other" =~ ^origin/(issue|hotfix)/([0-9]+)- ]] || continue
    on="${BASH_REMATCH[2]}"
    [ "$on" != "$NUM" ] || continue
    # 이 이슈가 이미 품은 앞 이슈는 뺀다 (#1201 · start.sh 가 첫 지시를 만들 때만 켬 — 기본 출력은 그대로) — 「품었다」 = 그 이슈의 자기 커밋이 하나라도 이 브랜치에 있음(끝이 아님)
    case " ${OVERLAP_SKIP_NUMS:-} " in *" $on "*) continue ;; esac
    # (#1288) prod 에 다 든 브랜치(앞선 커밋 없음)는 본문 비교 대상(열려 있고 아직 prod 반영 전)일 때만 겹칠 수 있다 — 아니면 git 을 부르기 전에 넘긴다(끝난 브랜치가 쌓여도 호출이 늘지 않게)
    [ -n "${ahead[$other]:-}" ] || { [ -n "${open[$on]:-}" ] && [ -z "${inprod[$on]:-}" ]; } || continue
    if [ "${OVERLAP_SKIP_STACKED:-0}" = 1 ] && [ -n "$b" ] && [ -n "$(git log --no-merges -E --grep="^#$on( |\$)" -n1 --format=%h "$b" "^origin/prod" 2>/dev/null)" ]; then continue; fi
    theirs=""; committed=0
    [ -z "${ahead[$other]:-}" ] || { theirs="$(git diff --name-only "origin/prod...$other")"; [ -z "$theirs" ] || committed=1; }
    declare -A got=(); common=""; fromtext=0
    while IFS= read -r f; do
      [ -n "$f" ] && [ -n "${mine[$f]:-}" ] || continue
      got[$f]=1; common+="$f"$'\n'; [ -z "${planned[$f]:-}" ] || fromtext=1
    done <<< "$theirs"
    # 본문 파일은 열려 있고 아직 prod 반영이 끝나지 않은 이슈만 (머지 끝난 브랜치의 본문은 지난 일)
    if [ -n "${open[$on]:-}" ] && { [ "$committed" = 1 ] || [ -z "${inprod[$on]:-}" ]; }; then
      while IFS= read -r f; do
        [ -n "$f" ] && [ -n "${mine[$f]:-}" ] && [ -z "${got[$f]:-}" ] || continue
        got[$f]=1; common+="$f"$'\n'; fromtext=1
      done <<< "${body[$on]:-}"
    fi
    unset got
    [ -n "$common" ] || continue
    common="$(printf '%s' "$common" | sort -u)"
    hits=$((hits+1))
    rank_of "$on" "$committed"; printf '%s %s\n' "$RANK" "$on" >> "$TMP/order"
    note=""; [ "$fromtext" = 0 ] || note=" (본문 「영향 범위」 포함)"
    # 이어 쌓은 이슈(#1141) — 한쪽이 다른 쪽 이슈의 커밋을 받아 쌓았으면 그 파일 목록에 앞 이슈의 파일이 들어 있다
    stkc=""; [ -z "$b" ] || stkc="$(git log --no-merges --format=%h -n 1 -E --grep="^#$on( |\$)" "$b" "^origin/prod" 2>/dev/null)"
    [ -n "$stkc" ] || stkc="$(git log --no-merges --format=%h -n 1 -E --grep="^#$NUM( |\$)" "$other" "^origin/prod" 2>/dev/null)"
    [ -z "$stkc" ] || note="$note (이어 쌓은 이슈 — 앞 이슈 파일 포함)"
    echo "#$on ($other · $STG) — 겹치는 파일 $(printf '%s\n' "$common" | grep -c .)개: $(printf '%s\n' "$common" | tr '\n' ' ')$note"
  done < <(git for-each-ref --format='%(refname:short)' 'refs/remotes/origin/issue/' 'refs/remotes/origin/hotfix/')
  if [ "$hits" = 0 ]; then echo "겹치는 이슈: 없음 (#$NUM · 파일 ${#mine[@]}개 기준)"
  else
    rank_of "$NUM" "$mycommit"; printf '%s %s\n' "$RANK" "$NUM" >> "$TMP/order"
    echo "머지 순서 권장 (안내 · 막지 않음): $(sort -k1,1nr -k2,2n -u "$TMP/order" | awk '{ printf "%s#%s", (NR > 1 ? " → " : ""), $2 }') — 뒤 이슈는 앞 이슈가 prod 에 들어간 뒤 prod 를 받는다(앞 이슈 위에 쌓아 시작한 이슈는 선행 브랜치를 받고 선행이 그 대상에 있어야 반영 · 지침 3.2-3)"
  fi
  # 같은 파일을 영향 범위에 적은 열린 이슈가 셋 이상 (#1284 · 지침 3.1-3) — 이 이슈의 파일 가운데 그런 것을 파일과 번호로 한 줄 알린다. 막지 않는다(종료 코드 그대로).
  # 위에서 읽은 열린 이슈 본문 표($TMP/body)만 쓴다(추가 조회 없음) · 이미 prod 에 들어간 이슈는 세지 않는다 · 이 이슈 자신도 본문에 적었으면 센다.
  tri="$( { for f in "${!mine[@]}"; do printf 'M\t%s\n' "$f"; done; sort -t"$(printf '\t')" -k1,1n "$TMP/body"; } | awk -F'\t' -v fp="$TMP/in-prod" '
      BEGIN { while ((getline l < fp) > 0) P[l] = 1 }
      $1 == "M" { m[$2] = 1; next }
      ($2 in m) && !($1 in P) { c[$2]++; who[$2] = who[$2] " #" $1 }
      END { for (f in c) if (c[f] >= 3) print f " —" who[f] }' | sort | awk '{ printf "%s%s", (NR > 1 ? " · " : ""), $0 } END { if (NR) print "" }' )" || tri=""
  [ -z "$tri" ] || echo "같은 파일을 적은 열린 이슈 셋 이상: $tri (함께 가면 충돌이 이어짐 — 먼저 그 파일을 나누는 이슈를 맨 앞에 · 안내 · 막지 않음 · 지침 3.1-3)"
  ;;

tool-done|finish)
  # finish(#668) = 아래 tool-done 흐름 + 끝에 비어 있는 작업 폴더 지움
  # AI 도구 변경 완료 처리 (#327 · 지침 3.14-7) — prod 머지 직후 · QAS · PROD 태그 · 배포 마일스톤 없이 닫는다
  NUM="${ARGS[0]#\#}"
  [ "$OWNER" = 1 ] || deny "릴리스 담당만 할 수 있음 — AI 도구 변경 완료 처리 (지금 계정 $ME · $PERM)"
  git fetch --quiet origin prod 2>/dev/null || echo "주의: git fetch 실패 — 마지막으로 받은 origin/prod 기준" >&2
  git rev-parse --verify --quiet origin/prod >/dev/null || conn "origin/prod 를 찾을 수 없습니다"
  issue_tool_only_in_prod "$NUM" || die "#$NUM 은 완료 처리할 AI 도구 변경이 아님 — $TOOL_WHY (일반 이슈는 운영 릴리스 뒤 milestone close · 지침 3.14)"
  row="$(gh_ api "repos/$REPO/issues/$NUM" --jq "$ROW" 2>/dev/null)" || conn "이슈 #$NUM 을 읽지 못했습니다"
  ist="$(col "$row" 2)"; ims="$(col "$row" 11)"; ititle="$(col "$row" 12)"
  [ -z "$ims" ] || die "#$NUM 은 배포 마일스톤($ims)에 들어 있음 — AI 도구 변경은 마일스톤에 넣지 않음. 마일스톤에서 뺀 뒤(milestone remove $NUM) 다시"
  # 코멘트가 있어도 열려 있으면 닫기만 다시 (#620) — ALREADY 1 코멘트 있음 · 닫혀 있음 / 2 코멘트 있음 · 열려 있음
  if has_done_comment "$NUM"; then
    if [ "$ist" = closed ]; then echo "#$NUM 이미 완료 코멘트가 있음 — 정리만 다시 실행"; ALREADY=1
    else echo "#$NUM 완료 코멘트는 있는데 이슈가 열려 있음 — 닫기만 다시 실행"; ALREADY=2; fi
  else ALREADY=0; fi
  PSHA="$(git log --no-merges --format='%H %s' origin/prod | awk -v p="#$NUM " 'index($0, " " p) == 41 { print substr($1,1,9); exit }')"
  echo "[AI 도구 변경 완료 처리 미리보기] #$NUM $ititle · 상태 $ist · prod $PSHA"
  if [ "$ALREADY" = 0 ]; then echo "  코멘트 「$MARK_TOOL · 릴리스 없음 · prod $PSHA」 + 닫기(completed) — QAS · PROD 태그 · 배포 마일스톤 없음"
  elif [ "$ALREADY" = 2 ]; then echo "  닫기(completed)만 — 완료 코멘트는 이미 있음"; fi
  echo "  이어서 정리 — 작업 폴더 · 로컬 브랜치 · 원격 브랜치 · 작업지시서 · 첫 지시 파일 (prod 에 머지 안 된 커밋 · 미커밋 변경 · 잠긴 폴더면 건너뜀)"
  [ "$CMD" != finish ] || echo "  끝으로 비어 있는 작업 폴더 <자리>/$NUM 지움 (비어 있을 때만 · 아니면 알림만 · 세션이 폴더를 잡고 있으면 먼저 세션을 닫을 것)"
  [ "$YES" = 1 ] || { echo "확인 뒤 같은 명령에 --yes 를 붙여 실행"; exit 4; }
  if [ "$ALREADY" != 1 ]; then
    [ "$ALREADY" = 2 ] || gh_ api "repos/$REPO/issues/$NUM/comments" -f "body=$MARK_TOOL · 릴리스 없음 · prod $PSHA" >/dev/null || conn "#$NUM 완료 코멘트를 남기지 못함"
    if [ "$ist" != closed ]; then
      printf '{"state":"closed","state_reason":"completed"}' | gh_ api -X PATCH "repos/$REPO/issues/$NUM" --input - >/dev/null || conn "#$NUM 코멘트는 남았지만 이슈를 닫지 못함"
    fi
    echo "  #$NUM 완료 처리 (AI 도구 변경 · 릴리스 없음 · prod $PSHA)"
  fi
  gh_board_move "$NUM" "Done" || true   # 보드 Status 칸 → Done (#642 · 막지 않음)
  [ "$ALREADY" = 1 ] || gh_board_date "$NUM" "종료일" 덮어씀 || true   # 보드 종료일 → 오늘 (#809 · 이미 완료 처리된 이슈를 정리만 다시 돌릴 때는 날짜를 밀지 않음 · #913)
  epic_done_one "$NUM" "$([ "$ALREADY" = 1 ] || kst +%F)"   # 이미 완료 처리된 이슈의 정리만 다시 돌릴 때는 --on 없이 불러 옮기기만 재시도하고 이미 있는 날짜는 그대로 둔다(#913)
  echo "이슈 정리 (작업 폴더 → 로컬 브랜치 → 원격 브랜치 → 작업지시서 · 첫 지시 파일):"
  skipped=0
  cleanup_one "$NUM" || { skipped=1; echo "정리 건너뜀 — 완료 처리는 끝남. 위 안내대로 정리한 뒤 bash scripts/issues.sh cleanup 으로 다시 정리 (기록해 둠)"; }
  if [ "$CMD" = finish ]; then
    fmain="$(git worktree list --porcelain 2>/dev/null | sed -n '1s/^worktree //p')"
    if fbase="$(gh_wt_base "$fmain" 2>/dev/null)" && [ -n "$fbase" ] && [ -d "$fbase/$NUM" ]; then
      if [ -n "$(ls -A "$fbase/$NUM" 2>/dev/null)" ]; then echo "  작업 폴더가 비어 있지 않아 지우지 않음 — 확인 후 직접: $fbase/$NUM"
      elif rmdir "$fbase/$NUM" 2>/dev/null; then echo "  빈 작업 폴더 지움: $fbase/$NUM"
      else echo "  빈 작업 폴더를 지우지 못함(잠김 · 열린 창) — 창을 닫고 같은 명령을 다시 실행: $fbase/$NUM"; fi
    fi
  fi
  echo "다음: 닫은 이슈와 파일이 겹치는 열린 이슈는 prod 반영 권장 — bash scripts/issues.sh overlap $NUM (지침 3.14)"
  epic_fail_notice
  if [ "$skipped" != 0 ]; then
    if [ "$CMD" = finish ]; then echo "다음: 이슈 세션 닫기 → bash scripts/issues.sh finish $NUM --yes (정리 · 빈 폴더 삭제를 이어서)"
    else echo "다음: 이슈 세션 닫기 → bash scripts/issues.sh cleanup"; fi
  fi
  procs_read; busy_report; left_report list "$NUM"
  ;;

notice)
  # 운영 안내문 · 검수 요청서 재료 (#866 · 지침 3.5 · 3.7) — 읽기만. 글은 원래 세션이 쓴다(체크된 완료 조건이 받치는 것만)
  git fetch --quiet --prune --tags origin 2>/dev/null || echo "주의: git fetch 실패 — 마지막으로 받은 브랜치 · 태그 기준" >&2
  NT="${ARGS[0]}"; NP="${ARGS[1]:-}"; NK="${NT%%-*}"
  git rev-parse --verify --quiet "refs/tags/$NT^{commit}" >/dev/null || die "태그 $NT 가 없습니다"
  if [ -z "$NP" ]; then   # 같은 종류의 바로 앞 태그
    NP="$(git tag -l "$NK-*" | grep -E "^$NK-[0-9]{8}-[0-9]{2}$" | sort | awk -v t="$NT" '$0 == t { print p; exit } { p = $0 }')"
  fi
  [ -z "$NP" ] || git rev-parse --verify --quiet "refs/tags/$NP^{commit}" >/dev/null || die "태그 $NP 가 없습니다"
  if [ "$NK" = QAS ]; then   # 앞 QAS 이후 qa 에 들어간 것 중 그 태그 시점에 prod 태그에 이미 있던 것은 뺀다
    NPP=""; for c in $(git tag -l 'PROD-*' | sort -r); do if git merge-base --is-ancestor "refs/tags/$c^{commit}" "refs/tags/$NT^{commit}" 2>/dev/null; then NPP="$c"; break; fi; done
    NRANGE=("$NT" ${NP:+"^$NP"} ${NPP:+"^$NPP"})
  else NRANGE=("${NP:+$NP..}$NT"); fi
  NLIST="$(git log --no-merges --format=%s "${NRANGE[@]}" | grep -oE '^#[0-9]+' | tr -d '#' | sort -nu | tr '\n' ' ')"
  echo "[$NK 재료] $NT · 비교 ${NP:-없음(처음부터)} · 포함 이슈 $(printf '%s\n' $NLIST | grep -c .)건 — 읽기만 · 글은 원래 세션이 쓴다(체크된 완료 조건이 받치는 것만 · 쉬운 말)"
  sect() {   # sect <본문> <절 이름> — 그 절의 내용(빈 줄 앞뒤 정리 · 15줄까지)
    printf '%s\n' "$1" | tr -d '\r' | awk -v h="## $2" '/^## / { on = (index($0, h) == 1); next } on && !/^[ \t]*-{3,}[ \t]*$/ { if (NF) { while (b-- > 0 && started) print ""; b = 0; print; started = 1 } else b++ }' | head -15
  }
  for n in $NLIST; do
    echo; echo "=== #$n ==="
    row=""; row="$(fetch_one "$n" 2>/dev/null)" || row=""
    title="$(git log --no-merges --format=%s "${NRANGE[@]}" | grep -E "^#$n " | head -1)"
    [ -z "$row" ] || title="$(col "$row" 12)"
    labels=""; [ -z "$row" ] || labels="$(col "$row" 5)"
    echo "제목: ${title:-?}"; echo "라벨: ${labels:-없음}"
    # AI 도구 변경 — 범위 안 그 이슈 커밋이 바꾼 파일이 모두 지침 · 스크립트면 안내 대상 아님
    tool=0
    if tool_only_files < <(git log --no-merges --format=%H "${NRANGE[@]}" --grep="^#$n " | while read -r c; do git show --no-renames --name-only --format= "$c"; done); then tool=1; fi
    body=""; bodyok=0
    if body="$(body_fetch "$n" 2>/dev/null)" && [ -n "${body//[[:space:]]/}" ]; then bodyok=1; fi
    scope=""; [ "$bodyok" = 0 ] || scope="$(sect "$body" "영향 범위" | tr '\n' ' ')"
    why=""
    if [ "$tool" = 1 ]; then why="대상 아님 — AI 도구 변경(지침 · 스크립트만)"
    elif case ",$labels," in *,에픽,*) true ;; *) false ;; esac; then why="대상 아님 — 에픽"
    elif case ",$labels," in *,기능,*|*,결함,*) true ;; *) false ;; esac; then why="대상 — 라벨 ${labels}"
    elif [ "$bodyok" = 1 ] && grep -qE '(^|[^A-Za-z])FE([^A-Za-z]|$)' <<< "$scope"; then why="대상 — 영향 범위에 FE"
    elif case ",$labels," in *,문서,*) true ;; *) false ;; esac; then why="대상 아님 — 문서만"
    elif [ "$bodyok" = 0 ]; then why="판단 필요 — 확인 못 함(본문을 읽지 못해 영향 범위를 모름)"
    else why="판단 필요 — 영향 범위 ${scope:-없음} · 라벨 기능 · 결함 아님"; fi
    echo "안내: $why"
    if [ "$bodyok" = 0 ]; then echo "완료 조건: 확인 못 함 (본문을 읽지 못함)"; continue; fi
    cnt="$(printf '%s\n' "$body" | tr -d '\r' | awk '/^## / { s = ($0 ~ /^## 완료 조건/) } s && /^[ \t]*[-*] \[[ xX]\]/ { if ($0 ~ /\[ \]/) u++; else c++ } END { print c+0, u+0 }')"
    echo "완료 조건: 체크 ${cnt% *} · 미체크 ${cnt#* }$([ "${cnt#* }" -gt 0 ] && echo ' — 미체크 조건이 받치는 기능은 「확인 중」으로 두거나 뺀다')"
    for s in 목적 "확인 방법" "영향 범위"; do
      t="$(sect "$body" "$s")"; echo "[$s]"; if [ -n "$t" ]; then printf '%s\n' "$t" | sed 's/^/  /'; else echo "  (없음)"; fi
    done
  done
  ;;

check)
  # 완료 조건 체크 (#668 · 지침 9장 진척) — 고른 조건만 체크 + 근거 · 미체크 이유 댓글. 체크 표시만 바꾸므로 범위 변경이 아님
  NUM="${ARGS[0]#\#}"; SEL=("${ARGS[@]:1}")
  row="$(fetch_one "$NUM")" || exit 2
  can_change "$row" || deny "담당자 · 생성자 · 릴리스 담당만 할 수 있음 — #$NUM 완료 조건 체크 (요청자 $ME · $ROLE)"
  old="$(body_fetch "$NUM")" || conn "이슈 #$NUM 본문을 읽지 못했습니다"
  # 「## 완료 조건」 절의 체크박스 → 「번호 TAB c(체크됨)|u(안 됨) TAB 문구」
  printf '%s\n' "$old" | awk '/^## / { sec = ($0 ~ /^## 완료 조건/) }
    sec && /^[[:space:]]*- \[[ xX]\]/ { n++; t = $0; st = (t ~ /^[[:space:]]*- \[ \]/) ? "u" : "c"; sub(/^[[:space:]]*- \[[ xX]\] */, "", t); sub(/\r$/, "", t); print n "\t" st "\t" t }' > "$TMP/conds"
  total="$(grep -c . "$TMP/conds")"
  [ "$total" -gt 0 ] || die "#$NUM 본문의 「## 완료 조건」 절에 체크박스(- [ ])가 없습니다 — 바꾸지 않음"
  cstate() { awk -F'\t' -v n="$1" '$1 == n { print $2 }' "$TMP/conds"; }
  ctext() { awk -F'\t' -v n="$1" '$1 == n { print $3 }' "$TMP/conds"; }
  errs=(); CHK=(); UNN=(); UNR=()
  # --unchecked "번호: 이유"
  for u in "${UNCH[@]}"; do
    un="${u%%:*}"; un="${un//[[:space:]]/}"; ur="${u#*:}"; ur="$(printf '%s' "$ur" | sed 's/^ *//; s/ *$//')"
    if [ "$u" = "$un" ] || ! [[ "$un" =~ ^[0-9]+$ ]] || [ -z "$ur" ]; then errs+=("--unchecked 는 「번호: 이유」 형식: $u"); continue; fi
    st="$(cstate "$un")"
    if [ -z "$st" ]; then errs+=("없는 조건 번호(--unchecked): $un (조건은 1~$total)"); continue; fi
    if [ "$st" = c ]; then errs+=("이미 체크된 조건(--unchecked): $un"); continue; fi
    UNN+=("$un"); UNR+=("$ur")
  done
  if [ "${#SEL[@]}" = 1 ] && [ "${SEL[0]}" = all ]; then
    while IFS=$'\t' read -r n st _; do
      [ "$st" = u ] || continue
      skip=0; for x in "${UNN[@]}"; do [ "$x" != "$n" ] || skip=1; done
      [ "$skip" = 1 ] || CHK+=("$n")
    done < "$TMP/conds"
  else
    for c in "${SEL[@]}"; do
      if ! [[ "$c" =~ ^[0-9]+$ ]]; then errs+=("조건 번호는 숫자 또는 all: $c"); continue; fi
      c=$((10#$c)); st="$(cstate "$c")"
      if [ -z "$st" ]; then errs+=("없는 조건 번호: $c (조건은 1~$total)"); continue; fi
      if [ "$st" = c ]; then errs+=("이미 체크된 조건: $c"); continue; fi
      dup=0; for x in "${CHK[@]}"; do [ "$x" != "$c" ] || dup=1; done
      if [ "$dup" = 1 ]; then errs+=("같은 번호를 두 번 적음: $c"); continue; fi
      for x in "${UNN[@]}"; do [ "$x" != "$c" ] || errs+=("체크할 번호와 --unchecked 가 겹침: $c"); done
      CHK+=("$c")
    done
  fi
  if [ "${#errs[@]}" -gt 0 ]; then
    echo "ERROR: #$NUM 완료 조건을 바꾸지 않았습니다 — 아래를 고쳐 다시 실행:" >&2
    printf '  - %s\n' "${errs[@]}" >&2; exit 1
  fi
  [ "${#CHK[@]}" -gt 0 ] || { echo "체크할 조건 없음 — #$NUM 은 이미 모두 체크됨(또는 남은 것은 --unchecked 로 뺌)"; exit 0; }
  echo "[완료 조건 체크 미리보기] #$NUM $(col "$row" 12) — 조건 ${total}개 중 ${#CHK[@]}개 체크"
  for c in "${CHK[@]}"; do echo "  체크 $c. $(ctext "$c")"; done
  for i in "${!UNN[@]}"; do echo "  미체크 ${UNN[$i]}. $(ctext "${UNN[$i]}") — ${UNR[$i]}"; done
  echo "  근거: $EVID"
  if [ "$YES" = 0 ]; then echo "확인 뒤 같은 명령에 --yes 를 붙여 실행 (본문 체크 표시 + 댓글 「완료 조건 체크 > 진행 공유」 한 번에)"; exit 4; fi
  CHKS="|$(IFS='|'; echo "${CHK[*]}")|"
  printf '%s\n' "$old" | CHKS="$CHKS" awk '/^## / { sec = ($0 ~ /^## 완료 조건/) }
    sec && /^[[:space:]]*- \[[ xX]\]/ { n++; if (index(ENVIRON["CHKS"], "|" n "|") && $0 ~ /^[[:space:]]*- \[ \]/) sub(/\[ \]/, "[x]") }
    { print }' > "$TMP/newbody.md"
  [ -s "$TMP/newbody.md" ] || conn "새 본문을 만들지 못했습니다"
  gh_ issue edit "$NUM" --body-file "$TMP/newbody.md" >/dev/null || conn "이슈 #$NUM 본문을 바꾸지 못했습니다"
  { printf '%s 완료 조건 체크\n> 진행 공유\n\n- 체크한 조건 %s개: %s\n' "$(kst +%F)" "${#CHK[@]}" "$(printf '%s · ' "${CHK[@]}" | sed 's/ · $//')"
    for c in "${CHK[@]}"; do printf '  - %s. %s\n' "$c" "$(ctext "$c")"; done
    printf -- '- 근거: %s\n' "$EVID"
    if [ "${#UNN[@]}" -gt 0 ]; then printf -- '- 미체크:\n'; for i in "${!UNN[@]}"; do printf '  - %s. %s — %s\n' "${UNN[$i]}" "$(ctext "${UNN[$i]}")" "${UNR[$i]}"; done; fi; } > "$TMP/comment.md"
  gh_ api "repos/$REPO/issues/$NUM/comments" -f "body=$(cat "$TMP/comment.md")" >/dev/null || echo "주의: 이슈 댓글 실패 — 본문 체크는 바뀜 · 근거 댓글을 직접 남길 것" >&2
  echo "#$NUM 완료 조건 ${#CHK[@]}개 체크 · 근거 댓글"
  [ "$(col "$row" 2)" = closed ] || check_next "$NUM" "$(( $(awk -F'\t' '$2 == "u"' "$TMP/conds" | grep -c .) - ${#CHK[@]} ))"
  ;;

cleanup)
  # 정리를 건너뛴 이슈를 한 번에 다시 정리 (#398) — 판단은 gh_issue_cleanup 그대로
  # 릴리스 담당이 아닌 개발자(#816): 완료 처리로 닫힌 이슈 중 내가 담당 · 생성한 것의 「내 PC 것」(작업 폴더 · 로컬 브랜치 · 번호 파일)만 · 원격 브랜치는 지우지 않음
  if [ "$OWNER" = 1 ]; then LOCALONLY=0; else LOCALONLY=1; fi
  if [ "${#ARGS[@]}" -gt 0 ]; then mapfile -t PEND < <(printf '%s\n' "${ARGS[@]#\#}" | sort -un); else mapfile -t PEND < <(pending_list); fi
  [ "${#PEND[@]}" -gt 0 ] || { echo "정리할 것 없음 — 건너뛴 이슈 기록이 없음"; exit 0; }
  echo "[다시 정리 미리보기] ${#PEND[@]}건: $(printf '#%s ' "${PEND[@]}")"
  if [ "$LOCALONLY" = 1 ]; then
    echo "  개발자 정리(지금 계정 $ME · $PERM) — 닫힌 이슈 중 내가 담당 · 생성한 것만 · 이 PC 의 작업 폴더 · 로컬 브랜치 · 작업지시서 · 첫 지시 파일만 (원격 브랜치는 릴리스 담당이 지움 · prod 에 머지 안 된 커밋 · 미커밋 변경 · 잠긴 폴더 · 다시 열린 이슈는 건너뜀)"
  else
    echo "  이슈마다 작업 폴더 · 로컬 브랜치 · 원격 브랜치 · 작업지시서 · 첫 지시 파일 (prod 에 머지 안 된 커밋 · 미커밋 변경 · 잠긴 폴더 · 다시 열린 이슈는 건너뜀)"
  fi
  [ "$YES" = 1 ] || { echo "확인 뒤 같은 명령에 --yes 를 붙여 실행"; exit 4; }
  git fetch --quiet origin prod 2>/dev/null || echo "주의: git fetch 실패 — 마지막으로 받은 origin/prod 기준" >&2
  cskip=0; CLOSED=()
  for n in "${PEND[@]}"; do
    row="$(gh_ api "repos/$REPO/issues/$n" --jq "$ROW" 2>/dev/null)" || row=""
    if [ "$(col "$row" 2)" != closed ]; then echo "  #$n 정리 건너뜀 — 이슈가 닫혀 있지 않음(다시 열림 · 확인 못 함)"; cskip=$((cskip+1)); continue; fi
    CLOSED+=("$n")
    if [ "$LOCALONLY" = 1 ] && ! can_change "$row"; then echo "  #$n 정리 건너뜀 — 내가 담당 · 생성한 이슈가 아님 (담당 $(col "$row" 4) · 생성 $(col "$row" 3) · 릴리스 담당이 정리)"; cskip=$((cskip+1)); continue; fi
    if [ "$LOCALONLY" = 1 ]; then GH_CLEANUP_LOCAL_ONLY=1 cleanup_one "$n" || cskip=$((cskip+1)); else cleanup_one "$n" || cskip=$((cskip+1)); fi
  done
  [ "$cskip" = 0 ] || echo "정리 건너뜀 ${cskip}건 — 기록에 남김. 안내대로 정리한 뒤 다시 실행"
  procs_read; busy_report; left_report list ${CLOSED[@]+"${CLOSED[@]}"}
  ;;

milestone)
  fetch_ms
  case "$SUB" in
  create)
    [ "${#ARGS[@]}" = 1 ] || die "milestone create <날짜> 형식으로 적으세요"
    [ "$OWNER" = 1 ] || deny "릴리스 담당만 할 수 있음 — 마일스톤 만들기 (지금 계정 $ME · $PERM)"
    d="$(parse_date "${ARGS[0]}")" || exit 1; name="$(ms_name_of "$d")"
    if awk -F'\t' -v n="$name" '$2 == n { f = 1 } END { exit !f }' "$TMP/ms.tsv"; then echo "이미 있음 — $name"; exit 0; fi
    echo "[확인 필요] 마일스톤 만들기: $name (배포일 $d)"
    [ "$YES" = 1 ] || { echo "사람이 확인하면: bash scripts/issues.sh milestone create ${ARGS[0]}${WEEKDAY:+ --weekday $WEEKDAY} --yes"; exit 4; }
    gh_ api "repos/$REPO/milestones" -f "title=$name" -f "due_on=${d}T12:00:00Z" -f "description=배포 예정일 $d" >/dev/null || conn "마일스톤을 만들지 못했습니다 ($name)"
    echo "만듦: $name (배포일 $d)"
    ;;
  add|move|remove)
    fetch_issues
    TO=""; NUMS=()
    if [ "$SUB" = add ]; then
      [ "${#ARGS[@]}" -ge 2 ] || die "milestone add <날짜|이름|next|this-week|next-week> <번호…> 형식으로 적으세요"
      TO="${ARGS[0]}"; NUMS=("${ARGS[@]:1}")
    else
      [ "${#ARGS[@]}" -ge 1 ] || die "milestone $SUB <번호…> 형식으로 적으세요"
      NUMS=("${ARGS[@]}")
    fi
    for n in "${NUMS[@]}"; do [[ "${n#\#}" =~ ^[0-9]+$ ]] || die "이슈 번호가 아닙니다: $n"; done
    target_num="" target_name=""
    if [ "$SUB" = add ]; then
      found="$(ms_find "$TO")" || exit 1
      cnt="$(printf '%s' "$found" | grep -c . || true)"
      [ "$cnt" -le 1 ] || die "배포 마일스톤이 여럿입니다 — 이름이나 날짜로 하나를 고르세요: $(printf '%s\n' "$found" | cut -f2 | tr '\n' ' ')"
      if [ "$cnt" = 0 ]; then
        case "$TO" in 배포-*) nm="$TO" ;; next|this-week|next-week) nm="" ;; *) nm="$(ms_name_of "$(parse_date "$TO")")" ;; esac
        if [ "$OWNER" = 1 ]; then echo "[확인 필요] 배포 마일스톤 없음${nm:+ — $nm} — 만들까요? (확인하면 milestone create … --yes 후 다시)" >&2; exit 4; fi
        deny "배포 마일스톤 없음 — 릴리스 담당에게 요청 필요"
      fi
      target_num="$(col "$found" 1)"; target_name="$(col "$found" 2)"
      [ "$(col "$found" 3)" = open ] || die "$target_name 은 이미 닫힌 마일스톤입니다"
    fi
    okl="$TMP/ok"; : > "$okl"; skip=0
    echo "[미리보기] 마일스톤 $SUB"
    for n in "${NUMS[@]}"; do
      n="${n#\#}"
      row="$(awk -F'\t' -v n="$n" '$1 == n' "$TMP/issues.tsv")"
      if [ -z "$row" ]; then echo "  #$n 제외 — 이슈를 찾을 수 없음"; skip=$((skip+1)); continue; fi
      if ! can_change "$row"; then echo "  #$n 제외 — 담당자 · 생성자 · 릴리스 담당만 바꿀 수 있음 (담당 $(col "$row" 4) · 생성 $(col "$row" 3))"; skip=$((skip+1)); continue; fi
      case "$SUB:,$(col "$row" 5)," in add:*,에픽,*) echo "  #$n 제외 — 에픽은 배포 마일스톤에 넣지 않음"; skip=$((skip+1)); continue ;; esac
      cur="$(col "$row" 11)"
      case "$SUB" in
        add) nn="$target_num"; nname="$target_name" ;;
        remove) if [ -z "$cur" ]; then echo "  #$n 제외 — 마일스톤이 없음"; skip=$((skip+1)); continue; fi; nn=""; nname="" ;;
        move)
          if ! [[ "$cur" =~ $MS_RE ]]; then echo "  #$n 제외 — 현재 배포 마일스톤이 없음(${cur:-없음})"; skip=$((skip+1)); continue; fi
          curdue="$(awk -F'\t' -v n="$cur" '$2 == n { print $4 }' "$TMP/ms.tsv")"
          nxt="$(awk -F'\t' -v d="$curdue" '$2 ~ /^배포-/ && $3 == "open" && $4 > d' "$TMP/ms.tsv" | sort -t$'\t' -k4,4 | head -1)"
          if [ -z "$nxt" ]; then
            if [ "$OWNER" = 1 ]; then echo "  #$n 제외 — 다음 배포 마일스톤 없음 (만들까요?)"; else echo "  #$n 제외 — 다음 배포 마일스톤 없음 — 릴리스 담당에게 요청 필요"; fi
            skip=$((skip+1)); continue
          fi
          nn="$(col "$nxt" 1)"; nname="$(col "$nxt" 2)" ;;
      esac
      if [ "$cur" = "$nname" ]; then echo "  #$n 변경 없음 — 이미 ${cur:-없음}"; continue; fi
      echo "  #$n $(col "$row" 12): ${cur:-없음} → ${nname:-없음}"
      printf '%s\t%s\t%s\t%s\n' "$n" "${cur:-없음}" "${nname:-없음}" "$nn" >> "$okl"
    done
    if [ ! -s "$okl" ]; then echo "처리할 이슈가 없음 (제외 ${skip}건)"; [ "$skip" = 0 ] && exit 0 || exit 3; fi
    if [ "$YES" = 0 ]; then echo "확인 뒤 같은 명령에 --yes 를 붙여 실행 (제외 ${skip}건은 처리하지 않음)"; exit 4; fi
    fail=0
    while IFS=$'\t' read -r n o nw nn; do
      if ! json_issue_ms "$nn" | gh_ api -X PATCH "repos/$REPO/issues/$n" --input - >/dev/null; then echo "  #$n 실패 — 마일스톤을 바꾸지 못함" >&2; fail=$((fail+1)); continue; fi
      gh_ api "repos/$REPO/issues/$n/comments" -f "body=마일스톤 변경: $o → $nw" >/dev/null || echo "주의: #$n 댓글 실패" >&2
      echo "  #$n 마일스톤 변경: $o → $nw"
    done < "$okl"
    [ "$fail" = 0 ] || conn "${fail}건 실패 — 처리된 이슈와 안 된 이슈를 나눠 보고"
    ;;
  list)
    [ "${#ARGS[@]}" = 1 ] || die "milestone list <날짜|이름|next|this-week|next-week> 형식으로 적으세요"
    found="$(ms_find "${ARGS[0]}")" || exit 1
    if [ -z "$found" ]; then
      case "${ARGS[0]}" in this-week) echo "이번주 배포 마일스톤 없음" ;; next-week) echo "다음주 배포 마일스톤 없음" ;; *) echo "배포 마일스톤 없음 — ${ARGS[0]}" ;; esac
      exit 0
    fi
    fetch_issues; stages; fetch_done
    echo "요청자 $ME($ROLE) · 완료 포함"
    cnt_() { awk -F'\t' -v s="$1" '$5 == s' "$TMP/out" | grep -c . || true; }
    while IFS=$'\t' read -r mn mt mst md; do
      MSF="$mt" render | sort -t$'\t' -k1,1 -k2,2n -k3,3 > "$TMP/out"
      tot="$(grep -c . "$TMP/out" || true)"
      dn_="$(awk -F'\t' '$5 ~ /^완료\(/' "$TMP/out" | grep -c . || true)"
      un="$(awk -F'\t' '$5 == "미착수" || $5 == "작업 중"' "$TMP/out" | grep -c . || true)"
      echo; echo "$mt (배포일 $md) · 완료 $dn_ / 전체 $tot · prod $(cnt_ 'prod 반영') · qa $(cnt_ 'qa 반영') · dev $(cnt_ 'dev 반영') · 미착수 $un"
      if [ "$OWNER" = 1 ]; then awk -F'\t' '{ print $4 }' "$TMP/out"
      else
        for s in 1 2; do
          c="$(awk -F'\t' -v s="$s" '$1 == s' "$TMP/out" | grep -c . || true)"; echo "[$([ "$s" = 1 ] && echo '내 담당 이슈' || echo '내가 만든 이슈')] ${c}건"; awk -F'\t' -v s="$s" '$1 == s { print $4 }' "$TMP/out"
        done
      fi
    done <<< "$found"
    if [ "$OWNER" = 1 ]; then
      echo
      q="$(awk -F'\t' -v fq="$TMP/in-qa" -v fp="$TMP/in-prod" 'BEGIN { while ((getline l < fq) > 0) Q[l] = 1; while ((getline l < fp) > 0) P[l] = 1 } $2 == "open" && $11 == "" && ($1 in Q) && !($1 in P) { printf "#%s ", $1 }' "$TMP/issues.tsv")"
      m="$(awk -F'\t' -v fp="$TMP/in-prod" 'BEGIN { while ((getline l < fp) > 0) P[l] = 1 } $2 == "open" && $11 == "" && ($1 in P) { printf "#%s ", $1 }' "$TMP/issues.tsv")"
      o="$(awk -F'\t' '$2 == "open" && $11 == "" { c++ } END { print c + 0 }' "$TMP/issues.tsv")"
      echo "qa 반영됐지만 마일스톤 없는 이슈 $(printf '%s' "$q" | wc -w)건 ${q}"
      echo "prod 반영됐지만 마일스톤 없는 열린 이슈 $(printf '%s' "$m" | wc -w)건 ${m}"
      echo "마일스톤 미지정 열린 이슈 ${o}건"
    fi
    ;;
  close)
    [ "${#ARGS[@]}" = 1 ] || die "milestone close <이름|날짜> [--tag <PROD 태그>] 형식으로 적으세요"
    [ "$OWNER" = 1 ] || deny "릴리스 담당만 할 수 있음 — 배포 완료 처리 (지금 계정 $ME · $PERM)"
    found="$(ms_find "${ARGS[0]}")" || exit 1; [ -n "$found" ] || die "배포 마일스톤을 찾을 수 없음: ${ARGS[0]}"
    [ "$(printf '%s\n' "$found" | grep -c .)" = 1 ] || die "배포 마일스톤이 여럿입니다 — 이름으로 하나를 고르세요: $(printf '%s\n' "$found" | cut -f2 | tr '\n' ' ')"
    mn="$(col "$found" 1)"; mt="$(col "$found" 2)"; md="$(col "$found" 4)"
    git fetch --quiet --tags origin 2>/dev/null || echo "주의: git fetch 실패 — 마지막으로 받은 태그 기준" >&2
    if [ -z "$TAG" ]; then
      cand="$(git tag -l 'PROD-*' | grep -E '^PROD-[0-9]{8}-[0-9]{2}$' | awk -v d="$(printf '%s' "$md" | tr -d '-')" '{ t = substr($0, 6, 8); if (t <= d) print }' | sort | tail -1)"
      if [ -n "$cand" ]; then echo "[확인 필요] PROD 태그를 지정하지 않았습니다 — 후보: $cand (그 배포일 이전의 가장 최근 PROD- 태그). 맞으면 --tag $cand" >&2
      else echo "[확인 필요] PROD 태그를 지정하지 않았습니다 — $mt($md) 이전의 PROD- 태그가 없음. 운영 릴리스(3.7)가 끝난 뒤 --tag 로 지정" >&2; fi
      exit 4
    fi
    git rev-parse --verify --quiet "refs/tags/$TAG" >/dev/null || die "태그를 찾을 수 없음: $TAG"
    git rev-parse --verify --quiet origin/prod >/dev/null || conn "origin/prod 를 찾을 수 없습니다"
    gh_pages "repos/$REPO/issues?state=all&milestone=$mn" "if .pull_request then \"PR\" else ($ROW) end" > "$TMP/mi.raw" || conn "마일스톤 이슈를 끝까지 읽지 못했습니다"
    grep -v '^PR$' "$TMP/mi.raw" | grep . > "$TMP/mi.tsv" || : > "$TMP/mi.tsv"
    : > "$TMP/c-todo"; : > "$TMP/c-skip"; : > "$TMP/c-other"; : > "$TMP/c-miss"; : > "$TMP/c-reclose"
    while IFS=$'\t' read -r n st; do
      row="$(awk -F'\t' -v n="$n" '$1 == n' "$TMP/mi.tsv")"; ti="$(col "$row" 12)"
      if has_done_comment "$n"; then
        # 코멘트는 있는데 열려 있으면 닫기만 다시 (#620 · 지난번 닫기 실패) — 정리 대상 · 코멘트는 다시 남기지 않음
        if [ "$st" = open ]; then echo "$n $st only" >> "$TMP/c-todo"; echo "#$n $ti" >> "$TMP/c-reclose"; else echo "#$n $ti" >> "$TMP/c-skip"; fi
        continue
      fi
      # prod 에 들어간 #n 커밋(비머지)이 모두 태그에 들어 있어야 한다
      commits="$(git log --no-merges --format='%H %s' origin/prod | awk -v p="#$n " 'index($0, " " p) == 41 { print $1 }')"
      ok=1; [ -n "$commits" ] || ok=0
      for c in $commits; do git merge-base --is-ancestor "$c" "refs/tags/$TAG" || ok=0; done
      if [ "$ok" = 0 ]; then echo "#$n $ti" >> "$TMP/c-miss"; continue; fi
      if [ "$st" = closed ]; then echo "#$n $ti" >> "$TMP/c-other"; fi
      echo "$n $st" >> "$TMP/c-todo"
    done < <(cut -f1,2 "$TMP/mi.tsv")
    if [ -s "$TMP/c-miss" ]; then
      echo "[중단] $mt 완료 처리 — $TAG 에 들어 있지 않은 이슈가 있어 아무것도 닫지 않음:"; sed 's/^/  /' "$TMP/c-miss"
      echo "다음 배포(배포-…)로 옮길까요? (milestone move <번호…> · 옮기거나 빼기 전에는 닫지 않음)"; exit 4
    fi
    echo "[완료 처리 미리보기] $mt (배포일 $md) · $TAG"
    echo "  처리할 이슈 $(grep -c . "$TMP/c-todo" || true)건 — 코멘트 「운영 반영 완료 · $mt · $TAG」 + 닫기, 마지막에 마일스톤 닫기"
    echo "  닫은 뒤 이슈마다 정리 — 작업 폴더 · 로컬 브랜치 · 원격 브랜치 · 작업지시서 · 첫 지시 파일 (prod 에 머지 안 된 커밋 · 미커밋 변경 · 잠긴 폴더면 그 이슈만 건너뜀)"
    if [ -s "$TMP/c-other" ]; then echo "  완료 처리 외 닫힘(자동 닫힘 등 · 다시 열지 않고 완료 코멘트만):"; sed 's/^/    /' "$TMP/c-other"; fi
    if [ -s "$TMP/c-reclose" ]; then echo "  완료 코멘트는 있는데 열려 있어 닫기만 다시:"; sed 's/^/    /' "$TMP/c-reclose"; fi
    if [ -s "$TMP/c-skip" ]; then echo "  이미 완료 코멘트가 있어 건너뜀:"; sed 's/^/    /' "$TMP/c-skip"; fi
    [ "$YES" = 1 ] || { echo "확인 뒤 같은 명령에 --yes 를 붙여 실행"; exit 4; }
    fail=0
    while read -r n st only; do
      [ -n "$n" ] || continue
      if [ "$only" != only ] && ! gh_ api "repos/$REPO/issues/$n/comments" -f "body=운영 반영 완료 · $mt · $TAG" >/dev/null; then echo "  #$n 실패 — 완료 코멘트를 남기지 못함" >&2; fail=$((fail+1)); break; fi
      if [ "$st" != closed ]; then
        if ! printf '{"state":"closed","state_reason":"completed"}' | gh_ api -X PATCH "repos/$REPO/issues/$n" --input - >/dev/null; then echo "  #$n 실패 — 코멘트는 남음 · 이슈를 닫지 못함" >&2; fail=$((fail+1)); break; fi
      fi
      echo "  #$n 완료 처리"
    done < "$TMP/c-todo"
    if [ "$fail" != 0 ]; then echo "중간에 실패 — 마일스톤은 닫지 않음. 다시 실행하면 코멘트는 다시 남기지 않고 열려 있는 이슈만 닫음" >&2; exit 2; fi
    printf '{"state":"closed"}' | gh_ api -X PATCH "repos/$REPO/milestones/$mn" --input - >/dev/null || conn "이슈는 처리했지만 마일스톤을 닫지 못했습니다 ($mt)"
    echo "배포 완료 처리: $mt · $TAG · 이슈 $(grep -c . "$TMP/c-todo" || true)건 처리 · 마일스톤 닫음"
    # 이슈마다 보드 Status 칸 → Done (#642 · 건너뛰어도 완료 처리는 그대로)
    for n in $( { cut -d' ' -f1 "$TMP/c-todo"; sed -nE 's/^#([0-9]+) .*/\1/p' "$TMP/c-skip"; } | grep . | sort -un); do gh_board_move "$n" "Done" || true; gh_board_date "$n" "종료일" 덮어씀 || true; done
    # 이슈마다 에픽 줄을 「끝난 일」로 (#726 · 「운영 반영」 칸 = 배포일) — 실패해도 완료 처리는 그대로
    for n in $( { cut -d' ' -f1 "$TMP/c-todo"; sed -nE 's/^#([0-9]+) .*/\1/p' "$TMP/c-skip"; } | grep . | sort -un); do epic_done_one "$n" "${md:-$(kst +%F)}"; done
    # 이슈마다 작업 폴더 · 브랜치 · 작업지시서 파일 정리 (#243) — 건너뛴 이슈가 있어도 완료 처리는 그대로 (종료 0)
    echo "이슈 정리 (작업 폴더 → 로컬 브랜치 → 원격 브랜치 → 작업지시서 · 첫 지시 파일):"
    cskip=0
    for n in $( { cut -d' ' -f1 "$TMP/c-todo"; sed -nE 's/^#([0-9]+) .*/\1/p' "$TMP/c-skip"; } | grep . | sort -un); do
      cleanup_one "$n" || cskip=$((cskip+1))
    done
    [ "$cskip" = 0 ] || echo "정리 건너뜀 ${cskip}건 — 완료 처리는 끝남. 위 「이 폴더는 직접 지우세요」 폴더를 정리한 뒤 bash scripts/issues.sh cleanup 으로 남은 것만 다시 정리 (기록해 둠)"
    echo "다음: 닫힌 이슈와 파일이 겹치는 열린 이슈는 prod 반영 권장 — bash scripts/issues.sh overlap <닫은 번호> (지침 3.14)"
    epic_fail_notice
    procs_read; left_report close $( { cut -d' ' -f1 "$TMP/c-todo"; sed -nE 's/^#([0-9]+) .*/\1/p' "$TMP/c-skip"; } | grep . | sort -un)
    ;;
  esac
  ;;
esac
