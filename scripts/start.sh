#!/usr/bin/env bash
# 이슈 작업 시작 한 번에 — (new 면) 이슈 생성 → origin/prod 에서 이슈 브랜치 · 이슈별 작업 폴더(worktree) → push → 이슈 댓글
#   → 작업지시서 → 「새 이슈 세션에 줄 첫 지시」 출력. AI 작업 지침(docs/ai-work-guide.md) 3.1 · 3.2 · 3.16 을 그대로 실행한다.
#   스크립트는 AI 도구를 실행하지 않는다 — 원래 세션의 AI 가 자기 도구를 새 터미널 창에서 자동 진행으로 실행해(원래 레포 폴더에서 ·
#   세션 이름 「issue-<번호> <짧은 제목>」 · 추가 접근 경로 없음) 이 첫 지시를 프롬프트로 준다(이슈 세션이 첫 단계에서 작업 폴더로 이동 · 지침 3.16-1).
#   안 되면 세션 만들기 기능, 그것도 없으면 첫 지시를 사람에게 보여 주고 사람이 원래 레포 폴더에서 직접 연다 (PC 설정 없음). 작업지시서는 첫 지시에
#   원문으로 넣으므로 이슈 세션은 레포 밖 파일을 열지 않고, 갱신은 원래 세션이 한다(3.16).
#
#   bash scripts/start.sh <이슈 번호> <요약> [--from <원래 세션 ID>]                       있는 이슈로 시작
#   bash scripts/start.sh new <요약> --title "제목" --body-file <파일> --assignee <로그인|none> (--epic <번호|none> [--epic-row <순번>] | --from-issue <이슈>) [--from <ID>]
#                                                                             이슈를 만들고 시작 (본문은 3.1 형식) — 에픽을 아는 길이 하나 있어야 한다(#726 · 지침 3.1-2):
#                                                                             epic.sh start(에픽의 「남은 일」 줄에서 — 안에서 --epic · --epic-row 로 부름) · --epic <번호|none> · --from-issue <이슈>(그 이슈 본문의 에픽을 물려받고 에픽 「남은 일」에 줄을 더함 · 「에픽:」 줄이 없으면 목록을 보이고 종료 4) · 없으면 열린 에픽 목록을 보이고 종료 4(이슈를 만들지 않음).
#                                                                             만든 이슈 본문 맨 위에 「에픽: #n」(없으면 「에픽: 없음」)을 넣고(파일에 이미 있으면 그대로), 에픽 번호면 epic.sh link 로 에픽 표 · 서비스 연결까지 맞춘다.
#                                                                             연결이 실패하면 이슈 · 브랜치는 남고 「다시 할 명령」을 알린다(종료 2)
#   --on <선행 번호[,번호…]>  앞 이슈 위에 이어 쌓기 (#1141 · 지침 3.2-3) — 이슈 본문 「선행:」 줄에 적힌 이슈의 브랜치에서 시작한다(둘 이상이면 첫째 위에서 시작해 나머지를 「#<번호> 선행 #n 받음」 머지로 받음). 켠 것만 · 기본은 origin/prod. 번호로 시작할 때만(new · 여러 건 · --no-worktree 에는 쓰지 않음)
#   --parallel      나란히 가기 (#1201) — 시작점이 품지 않은 진행 중 앱 이슈(아직 prod 에 없고 backend · frontend 등 앱 파일을 바꾸는 것)가 있으면 start.sh 는
#                   이슈 · 브랜치 · 작업 폴더를 만들기 전에 번호 · 제목을 보이고 종료 4 로 멈춘다(파일 겹침으로 판정하지 않음). 지나가는 길은 둘 — 앞 이슈 위에 쌓기(--on)
#                   또는 이 옵션(이유는 받지 않음). 옵션으로 지나가면 「작업 시작」 댓글에 「나란히: #a · #b」 를 남긴다. 앱 이슈 둘 이상을 같이 열 때(여러 건 · epic.sh start 여러 줄)도 같은 기준.
#                   AI 도구 변경만 하는 이슈 · 오래 멈춘 이슈(issues.sh STALE_DAYS) · 앱인지 판정 못 하거나 조회 실패는 막지 않음(한 줄 알림). 시작할 때만(next · open · ack 에는 쓰지 않음)
#   bash scripts/start.sh <번호> <요약> <번호> <요약> […] [--from <ID>]        있는 이슈 여러 건을 동시에 시작 (건마다 결과 · 첫 지시 파일 · 하나가 실패해도 나머지 진행 · 종료 1)
#   첫 지시 · next 메시지는 파일이 정본(<작업 폴더 상위>/first-<번호>.txt · prompt-<번호>.txt) — 출력의 짧은 지시(「이 파일을 읽고 그대로 따를 것」)만 세션에 보낸다 (#382)
#   bash scripts/start.sh open <번호> [--new] [--from <ID>]     이어서 할 지시만 출력 (--new: 새 세션용 첫 지시)
#   bash scripts/start.sh next <번호> <단계> [--note "범위" [--by human|origin]]    작업지시서 4장(다음 할 일)을 그 단계 고정 문구로 바꿔 쓰고,
#                   이슈 세션에 보낼 메시지를 출력한다 (#292 · 지침 3.16-3). 보내기 · 세션 열기는 하지 않음 — 원래 세션이 그대로 보낸다
#                   단계: plan-ok(계획 승인 → 수정 · 커밋 · push) · dev(dev PR · dev 머지 · qa PR) · prod-pr(qa 머지 뒤 prod PR 올리기)
#                         · rework(재작업) · close(prod 머지 뒤 마무리 · 세션 닫기)
#                   작업지시서가 없거나 4장 제목을 못 찾으면 바꾸지 않고 멈춤 · 같은 단계를 두 번 하면 같은 결과
#                   --note 가 있으면 메시지 첫 줄과 4장 첫 줄에 「원래 세션 확인(오늘): <범위>」를 만들어 넣음 — 사람에게 물었으면 --by human (「· 사람 확인」) · 기본 origin (#382)
#                   --msg-only        보낼 메시지(구분선 안의 줄)만 출력 — 손으로 자르지 않게 (#668 · 지시 파일 · 4장 · 댓글은 그대로 갱신 · 경고는 stderr)
#                   --note-file <파일>  --note 를 파일로 받음(--note 와 같이 못 씀). 공백을 줄여 400자 이하면 --note 와 같고, 넘으면 파일의 첫 비어 있지 않은 줄(요약 · 400자 이하여야 함)만
#                                     메시지 · 4장 첫 줄에 넣고 전문은 지시 파일 · 작업지시서 4장(줄마다 「> 」) · 이슈 댓글 「원래 세션 결정」에 남김 (#668 · #1491)
#   bash scripts/start.sh ack <번호>    이슈 본문을 다시 읽었음을 기록 — 지금 본문을 출력하고 그 해시를 기준으로 삼는다 (#381 · pr.sh 가 본문 바뀜으로 멈췄을 때)
#                   본문 해시는 start · open --new 때 첫 지시에 넣은 본문으로, next 는 기록이 없을 때만 남긴다(바뀌었으면 기준은 그대로 두고 메시지에 안내).
#                   기록 위치: <git 공용 폴더>/issue-body/<번호> (git 에 올라가지 않음)
#   --note "결정"   next 에 사람 · 원래 세션의 결정을 한 줄로 덧붙임 (없어도 동작) — 있으면 이슈 댓글로도 남김 「원래 세션 결정 (날짜 · 단계): …」
#                   (#306 · 같은 note 를 두 번 주면 댓글도 두 번 · 댓글 실패는 경고만 하고 4장 갱신 · 메시지 출력은 계속 · --note 없으면 댓글 없음)
#   --assignee <로그인|none>  new 의 담당자(필수 · 지침 3.1) — 레포 멤버(담당 가능자)만 · 담당 없이는 none(「미지정」)
#   --from <ID>     원래 세션 ID — 작업지시서 2장 · 첫 지시에 넣는다(이슈 세션의 질문 · 보고가 갈 곳). 우선순위: --from > 기존 작업지시서 2장 >
#                   <WT_ROOT>/local.env 의 ORIGIN_SESSION(#291). --from 이 작업지시서와 다르면 2장을 고친다(#434).
#                   그것도 없으면 자리표시를 출력하고, 세션을 만드는 AI 가 채운다
#   --no-worktree   작업 폴더를 만들지 않고 이 폴더에서 브랜치로 바꿈 (미커밋 변경이 있으면 멈춤)
#   --dry-run       GitHub · git 을 바꾸지 않음 — 만들 이름 · 위치만 출력
#   --no-epic-link  (new + --epic 번호) 에픽 묶기를 하지 않음 — epic.sh start 여러 줄이 이슈를 모아 에픽 본문을 한 번에 고치려고 씀(#977)
#   bash scripts/start.sh prep    git fetch · 원래 레포 폴더 prod 맞춤만 한 번 (epic.sh start 여러 줄이 이슈 만들기 전에 부름 · #977)
#   첫 지시 · 작업지시서에는 「인계 블록」이 자동으로 들어간다 (#208 · 지침 3.16-2) — 목적 · 현재 상태(담당자 · 마일스톤 · 진행 단계) · 범위 ·
#                   겹치는 열린 이슈(issues.sh overlap) · 사람 승인이 필요한 지점. 첫 지시에는 이슈 본문 · 작업지시서 원문도 붙는다. 사람이 쓸 것은 없음
#                   첫 지시 뒤에 같은 내용의 「메시지용 재전송 지시문」도 출력 — 첫 지시가 안 들어갔을 때 세션 간 메시지로 그대로 보냄 (#254)
#   <요약>: 영문 소문자 · 숫자 · - (예: title-limit) → 브랜치 issue/<번호>-<요약>
#   작업 폴더: <자리>/<번호> · 작업지시서: <자리>/handoff-<번호>.md — 자리(#471): WORKTREE_DIR > git config ax.worktreeDir > 기존 이슈 작업 폴더 > 원래 레포 폴더 옆 ax-wt
#                   작업 폴더를 만들 때 ax.worktreeDir 이 없으면 저장한다
#                   그 안의 기존 작업 폴더가 다른 레포(origin 이 다름) 것이면 멈춘다(#434)
#   예) bash scripts/start.sh 3 title-limit --from 1a2b3c4d
#       bash scripts/start.sh new title-limit --title "게시글 제목 100자 제한" --body-file /tmp/3.md --assignee dev1
# 종료 코드: 0 성공 · 1 이미 있음(브랜치 · 폴더 — start.sh open <번호> --new 안내) · 2 인자 · git · GitHub 오류
# 종류: 일하는 명령
set -uo pipefail
# WSL 에서 실행하면 git 로그인 · 경로가 달라 엉뚱한 결과가 난다 → 멈춤 (Git Bash 로 실행)
if [ "$(uname -s)" = Linux ] && grep -qi microsoft /proc/version 2>/dev/null && [ "${ALLOW_WSL:-0}" != 1 ]; then
  printf 'ERROR: %s\n' "WSL 에서 실행됐습니다. Git Bash 의 bash 로 실행하세요 — Git Bash 창에서 실행하거나, PowerShell · cmd 는 PATH 맨 앞에 C:\\Program Files\\Git\\bin 추가(README 「Windows 에서 실행」) 또는 scripts\\sh 사용" >&2; exit 2
fi

die()  { printf 'ERROR: %s\n' "$1" >&2; exit "${2:-2}"; }
usage() { sed -n '2,54p' "$0" | sed 's/^# \{0,1\}//'; }

ON="" STACKNOTE="" START_REF=origin/prod PAR=0 STACKBR=()
N="" SLUG="" STEP="" NOTE="" TITLE="" BODY="" ASSIGNEE="" WT=1 DRY=0 NEWS=0 FROM="" BY="" MSGONLY=0 NOTEFILE="" LONGNOTE="" EPIC="" EPICROW="" FROMISSUE="" ADDROW=0 NOLINK=0
ARGS=() PASS_ARGS=()
# 여러 줄 시작(epic.sh start)의 형제 알림(#977) — 인자 · 본문 검사에서 일찍 죽어도 <순번>.end 가 남아 뒤 형제가 헛기다리지 않게 맨 앞에서 정한다
SIBD="${START_SIB_DIR:-}" SIBI="${START_SIB_IDX:-}"
[ -n "$SIBD" ] && [[ "$SIBI" =~ ^[0-9]+$ ]] || SIBD=""
trap '[ -z "${SIBD:-}" ] || : > "$SIBD/$SIBI.end"' EXIT
while [ $# -gt 0 ]; do
  case "$1" in
    -h|--help) usage; exit 0 ;;
    --no-worktree) WT=0; shift ;;
    --on) [ $# -ge 2 ] || die "--on 뒤에 선행 이슈 번호(쉼표로 여럿)를 적으세요"; ON="$(printf '%s' "$2" | tr ',#' '  ')"; shift 2 ;;
    --parallel) PAR=1; shift ;;
    --new) NEWS=1; shift ;;
    --from) [ $# -ge 2 ] || die "--from 뒤에 원래 세션 ID 를 적으세요"; FROM="$2"; shift 2 ;;
    --no-open|--auto) die "$1 은 없앤 옵션입니다 — 스크립트는 창 · AI 도구를 열지 않고 첫 지시만 출력합니다 (지침 3.16)" ;;
    --dry-run) DRY=1; shift ;;
    --note) [ $# -ge 2 ] || die "--note 뒤에 결정 내용을 적으세요"; NOTE="$2"; shift 2 ;;
    --msg-only) MSGONLY=1; shift ;;
    --note-file) [ $# -ge 2 ] || die "--note-file 뒤에 파일을 적으세요"; NOTEFILE="$2"; shift 2 ;;
    --by) [ $# -ge 2 ] || die "--by 뒤에 human · origin 중 하나를 적으세요"; BY="$2"; shift 2 ;;
    --title) [ $# -ge 2 ] || die "--title 뒤에 제목을 적으세요"; TITLE="$2"; shift 2 ;;
    --body-file) [ $# -ge 2 ] || die "--body-file 뒤에 파일을 적으세요"; BODY="$2"; shift 2 ;;
    --assignee) [ $# -ge 2 ] || die "--assignee 뒤에 담당자 로그인(없으면 none)을 적으세요"; ASSIGNEE="${2#@}"; shift 2 ;;
    --epic) [ $# -ge 2 ] || die "--epic 뒤에 에픽 번호(없으면 none)를 적으세요"; EPIC="${2#\#}"; shift 2 ;;
    --from-issue) [ $# -ge 2 ] || die "--from-issue 뒤에 이슈 번호를 적으세요"; FROMISSUE="${2#\#}"; shift 2 ;;
    --epic-row) [ $# -ge 2 ] || die "--epic-row 뒤에 에픽 「남은 일」의 줄 순번을 적으세요"; EPICROW="$2"; shift 2 ;;
    --no-epic-link) NOLINK=1; shift ;;
    -*) die "알 수 없는 옵션: $1 (-h 로 사용법)" ;;
    *) ARGS+=("$1"); shift ;;
  esac
done
N="${ARGS[0]:-}"; SLUG="${ARGS[1]:-}"; BATCH=0
case "$N" in
  next) STEP="${ARGS[2]:-}"; [ "${#ARGS[@]}" -le 3 ] || die "인자가 너무 많습니다: ${ARGS[3]}" ;;
  new|open|ack|prep) [ "${#ARGS[@]}" -le 2 ] || die "인자가 너무 많습니다: ${ARGS[2]}" ;;
  *) if [ "${#ARGS[@]}" -gt 2 ]; then   # 여러 건 (#382) — <번호> <요약> 쌍
       [ $(( ${#ARGS[@]} % 2 )) = 0 ] || die "여러 건은 <번호> <요약> 쌍으로 적으세요"
       BATCH=1
     fi ;;
esac
[ -z "$FROM" ] || [[ "$FROM" =~ ^[A-Za-z0-9][A-Za-z0-9._:-]{3,127}$ ]] || die "--from 은 원래 세션 ID(영문 · 숫자 · . _ : - · 4~128자)만: $FROM"
MODE=start
[ "$N" = next ] || [ -z "$NOTE$BY$NOTEFILE" ] || die "--note · --note-file · --by 는 next 에만 씁니다"
[ "$N" = next ] || [ "$MSGONLY" = 0 ] || die "--msg-only 는 next 에만 씁니다"
case "$BY" in ""|human|origin) ;; *) die "--by 는 human · origin 중 하나: $BY" ;; esac
if [ "$N" = next ]; then
  [[ "$SLUG" =~ ^[0-9]+$ ]] || die "next 뒤에 이슈 번호를 적으세요: ${SLUG:-없음}"
  case "$STEP" in plan-ok|dev|prod-pr|rework|close) ;; "") die "next <번호> <단계> — 단계: plan-ok · dev · prod-pr · rework · close" ;; *) die "모르는 단계: $STEP (plan-ok · dev · prod-pr · rework · close)" ;; esac
  if [ -n "$NOTEFILE" ]; then
    [ -z "$NOTE" ] || die "--note 와 --note-file 은 같이 쓰지 않습니다"
    [ -s "$NOTEFILE" ] || die "--note-file 이 없거나 비어 있습니다: $NOTEFILE"
    LONGNOTE="$(tr -d '\r' < "$NOTEFILE")"
    NOTE="$(printf '%s' "$LONGNOTE" | tr '\r\n\t' '   ' | sed 's/  */ /g; s/^ //; s/ $//')"
    if [ "${#NOTE}" -le 400 ]; then LONGNOTE=""   # 짧으면 --note 와 같다
    else
      NOTE="$(printf '%s\n' "$LONGNOTE" | tr '\t' ' ' | sed 's/  */ /g; s/^ //; s/ $//' | awk 'NF { print; exit }')"
      [ "${#NOTE}" -le 400 ] || die "--note-file 이 400자를 넘고 첫 줄 요약도 400자를 넘습니다(첫 줄 ${#NOTE}자) — 첫 줄을 짧은 요약으로 쓰세요"
      NOTE="$NOTE (전문은 지시 파일 4장)"
    fi
  fi
  NOTE="$(printf '%s' "$NOTE" | tr '\r\n\t' '   ' | sed 's/  */ /g; s/^ //; s/ $//')"
  [ "${#NOTE}" -le 400 ] || [ -n "$LONGNOTE" ] || die "--note 는 400자 이하로 (지금 ${#NOTE}자) — 긴 글은 --note-file <파일> (첫 줄 요약 + 전문은 이슈 댓글)"
  [ -z "$BY" ] || [ -n "$NOTE" ] || die "--by 는 --note 와 함께 씁니다"
  MODE=next; N="$SLUG"
elif [ "$BATCH" = 1 ]; then
  [ "$WT" = 1 ] || die "여러 건에는 --no-worktree 를 쓰지 않습니다"
  [ -z "$TITLE$BODY$ASSIGNEE$EPIC$EPICROW$FROMISSUE" ] || die "--title · --body-file · --assignee · --epic · --epic-row · --from-issue 는 new 에만 씁니다"
  [ "$(for ((i=0;i<${#ARGS[@]};i+=2)); do echo "${ARGS[i]}"; done | sort | uniq -d)" = "" ] || die "같은 이슈 번호를 두 번 적었습니다"
  [ -z "$ON" ] || die "--on 은 이슈 하나를 번호로 시작할 때만 씁니다(여러 건에는 쓰지 않음)"
  MODE=batch
elif [ "$N" = prep ]; then   # 준비만 — git fetch · 원래 레포 폴더 prod 맞춤을 한 번 (epic.sh start 여러 줄이 이슈 만들기 전에 부름 · #977)
  [ "${#ARGS[@]}" = 1 ] || die "prep 은 인자가 없습니다"
  MODE=prep
elif [ "$N" = ack ]; then
  [[ "$SLUG" =~ ^[0-9]+$ ]] || die "ack 뒤에 이슈 번호를 적으세요: ${SLUG:-없음}"
  MODE=ack; N="$SLUG"
elif [ "$N" = open ]; then
  [[ "$SLUG" =~ ^[0-9]+$ ]] || die "open 뒤에 이슈 번호를 적으세요: ${SLUG:-없음}"
  MODE=open; N="$SLUG"
else
  [ -n "$N" ] && [ -n "$SLUG" ] || { usage; die "이슈 번호(또는 new) · 요약이 필요합니다"; }
  [[ "$SLUG" =~ ^[a-z0-9][a-z0-9-]*$ ]] || die "요약은 영문 소문자 · 숫자 · - 만: $SLUG"
  # 요약(브랜치 이름 끝)이 닫는 키워드면 머지 메시지가 「fix #번호」로 읽혀 이슈가 닫힐 수 있다 (#343 · 지침 3.14) — gh-lib.sh 와 같은 목록
case "${SLUG##*-}" in close|closes|closed|fix|fixes|fixed|resolve|resolves|resolved) die "요약이 닫는 키워드(${SLUG##*-})로 끝납니다 — 머지 메시지에서 이슈가 자동으로 닫힐 수 있어요(지침 3.14). 다른 낱말로 끝내세요: $SLUG" 1 ;; esac
  if [ "$N" = new ]; then
    [ -z "$ON" ] || die "--on 은 있는 이슈를 번호로 시작할 때만 씁니다(new 에는 쓰지 않음 — 이슈를 만든 뒤 본문에 「선행:」 을 적고 번호로 시작)"
    [ -n "$TITLE" ] && [ -n "$BODY" ] || die "new 에는 --title 과 --body-file 이 필요합니다 (본문은 지침 3.1 형식)"
    [ -s "$BODY" ] || die "본문 파일이 없거나 비어 있습니다: $BODY"
    [ -n "$ASSIGNEE" ] || die "new 에는 --assignee 가 필요합니다 — 담당자를 사람에게 묻고(지침 3.1), 「미지정」이면 --assignee none"
    # 에픽을 아는 길 (#726 · 지침 3.1-2) — 셋 가운데 하나가 있어야 만든다. 없으면 열린 에픽 목록을 보이고 멈춘다(AI 가 고르지 않는다)
    if [ -n "$FROMISSUE" ]; then
      [[ "$FROMISSUE" =~ ^[0-9]+$ ]] || die "--from-issue 는 이슈 번호: $FROMISSUE"
      [ -z "$EPIC$EPICROW" ] || die "--from-issue 는 --epic · --epic-row 와 함께 쓰지 않습니다(그 이슈의 에픽을 물려받음)"
      type gh_ >/dev/null 2>&1 || . "$(dirname "$0")/gh-lib.sh" >/dev/null 2>&1 || die "GitHub 준비 실패"
      SRCBODY="$(gh_ issue view "$FROMISSUE" --json body --jq .body 2>/dev/null)" || die "--from-issue #$FROMISSUE 본문을 읽지 못했습니다 — 이슈를 만들지 않음" 1
      if grep -qE '^에픽:[[:space:]]*없음[[:space:]]*$' <<< "$(tr -d '\r' <<< "$SRCBODY")"; then EPIC=none
      else EPIC="$(printf '%s\n' "$SRCBODY" | tr -d '\r' | sed -n 's/^에픽:[[:space:]]*#\([0-9][0-9]*\)[[:space:]]*$/\1/p' | head -1)"; [ -z "$EPIC" ] || ADDROW=1; fi
      if [ -z "$EPIC" ]; then
        echo "[멈춤] 이슈를 만들지 않음 — #$FROMISSUE 본문에 「에픽:」 줄이 없어 물려받을 에픽을 알 수 없습니다. 에픽을 말해 주면 --epic <번호>, 에픽 없이 만들 일이면 --epic none 입니다."
        echo "열린 에픽:"; bash "$(dirname "$0")/epic.sh" list 2>&1 | sed 's/^/  /' || true
        exit 4
      fi
    fi
    [ -z "$EPICROW" ] || { [[ "$EPICROW" =~ ^[0-9]+$ ]] && [ "$EPICROW" -ge 1 ] && [[ "$EPIC" =~ ^[0-9]+$ ]]; } || die "--epic-row 는 1 이상의 줄 순번이고 --epic <에픽 번호> 와 함께 씁니다"
    if [ -z "$EPIC" ]; then
      echo "[멈춤] 이슈를 만들지 않음 — 에픽을 아는 길이 없습니다. 에픽의 「남은 일」 줄에서 만들면(bash scripts/epic.sh start) 에픽이 정해지고, 에픽을 말해 주면 --epic <번호>, 에픽 없이 만들 일이면 --epic none 입니다(AI 가 고르지 않음 · 지침 3.1-2)."
      echo "열린 에픽:"; bash "$(dirname "$0")/epic.sh" list 2>&1 | sed 's/^/  /' || true
      exit 4
    fi
    [[ "$EPIC" =~ ^[0-9]+$ || "$EPIC" = none ]] || die "--epic 은 에픽 번호 또는 none: $EPIC"
    [ "$NOLINK" = 0 ] || { [[ "$EPIC" =~ ^[0-9]+$ ]] || die "--no-epic-link 는 --epic <에픽 번호> 와 함께 씁니다(epic.sh start 여러 줄이 에픽 묶기를 한 번에 하려고 씀)"; }
    # 에픽 확인 — epic.sh start 에서 왔으면 거기서 이미 읽어 확인했다(EPIC_VERIFIED=1). 아니면 그 에픽 하나만 읽는다(이슈 전체 목록을 받는 show 는 쓰지 않음 · #977)
    [ "$EPIC" = none ] || [ "${EPIC_VERIFIED:-0}" = 1 ] || bash "$(dirname "$0")/epic.sh" verify "$EPIC" >/dev/null 2>"${TMPDIR:-/tmp}/start-epic-err.$$" || { cat "${TMPDIR:-/tmp}/start-epic-err.$$" >&2; rm -f "${TMPDIR:-/tmp}/start-epic-err.$$"; die "--epic #$EPIC 를 에픽으로 읽지 못했습니다 — 이슈를 만들지 않음" 1; }
    rm -f "${TMPDIR:-/tmp}/start-epic-err.$$"
    if grep -qE '^에픽:' "$BODY"; then
      if [ "$EPIC" = none ]; then grep -qE '^에픽:[[:space:]]*없음[[:space:]]*$' "$BODY" || die "본문 파일의 「에픽:」 줄이 --epic none 과 다릅니다"
      else grep -qE "^에픽:[[:space:]]*#$EPIC[[:space:]]*\$" "$BODY" || die "본문 파일의 「에픽:」 줄이 --epic #$EPIC 와 다릅니다"; fi
    fi
  else
    [[ "$N" =~ ^[0-9]+$ ]] || die "이슈 번호는 숫자 또는 new: $N"
    [ "$NOLINK" = 0 ] || die "--no-epic-link 는 new 에만 씁니다"
    [ -z "$ON" ] || [ "$WT" = 1 ] || die "--on 은 작업 폴더로 시작할 때만 씁니다(--no-worktree 와 같이 쓰지 않음)"
    [ -z "$TITLE$BODY$ASSIGNEE$EPIC$EPICROW$FROMISSUE" ] || die "--title · --body-file · --assignee · --epic · --epic-row · --from-issue 는 new 에만 씁니다 (담당자 변경은 scripts/issues.sh assign)"
  fi
fi

[ "$PAR" = 0 ] || case "$MODE" in start|batch) ;; *) die "--parallel 은 이슈를 시작할 때만 씁니다 (next · open · ack · prep 에는 쓰지 않음)" ;; esac

git rev-parse --show-toplevel >/dev/null 2>&1 || die "git 레포 안에서 실행하세요"
HERE="$(cd "$(dirname "$0")" && pwd)"
COMMON="$(git rev-parse --path-format=absolute --git-common-dir)" || die "git 폴더를 찾지 못했습니다"
MAIN="$(cd "$(dirname "$COMMON")" && pwd)"            # 원래 레포 폴더 (worktree 안에서 실행해도 같음)
wtlib() { ( . "$HERE/gh-lib.sh" >/dev/null 2>&1; "$@" ); }   # 작업 폴더 자리 함수(gh-lib.sh · gh 가 없어도 됨)만 하위 셸에서
# ack 는 작업 폴더 자리를 쓰지 않는다
WTBASE=""; [ "$MODE" = ack ] || WTBASE="$(wtlib gh_wt_base "$MAIN")" || die "작업 폴더 자리를 정할 수 없습니다" 1
winpath() { cygpath -w "$1" 2>/dev/null || printf '%s' "$1"; }

# 작업 폴더 루트 안의 기존 작업 폴더가 다른 레포 것이면 멈춘다 (#434 · 다른 레포의 자리를 쓰는 것을 막음 · 검사는 gh_wt_foreign)
check_wtbase_repo() {
  local d other mine
  IFS=$'\t' read -r d other mine < <(wtlib gh_wt_foreign "$WTBASE" "$MAIN") || return 0
  die "작업 폴더 위치에 다른 레포의 작업 폴더가 있습니다: $(winpath "$d") (origin $other · 지금 레포 $mine) — 이 레포용 폴더를 정해 다시 실행하세요: git config ax.worktreeDir <작업 폴더> (한 번만이면 WORKTREE_DIR=<작업 폴더> · 지침 3.16-1)" 1
}
[ "$MODE" = ack ] || check_wtbase_repo

# PC 별 로컬 설정 <WT_ROOT>/local.env (레포 밖 · 값은 레포에 적지 않음 · #291) — source 하지 않고 줄마다 읽는다.
# 키: ORIGIN_SESSION(원래 세션 ID) · ISSUE_SESSION_OPEN(app · wt · manual) · ISSUE_SESSION_MODEL · (pc-check.sh 전용 — 여기서는 읽지 않음: HOOK_CONFIG_FILE · DENY_CONFIG_FILE #680 · 권한 묶음 결정 USE_RELEASE · USE_BOARD · USE_WIKI · USE_TOOLS #728). 없는 파일 · 모르는 키 · 잘못된 값은 무시(안내만).
LOCAL_ENV="$WTBASE/local.env"; L_ORIGIN="" L_OPEN="" L_MODEL=""
load_local_env() {
  [ -f "$LOCAL_ENV" ] || return 0
  local line k v
  while IFS= read -r line || [ -n "$line" ]; do
    line="${line%$'\r'}"
    case "$line" in ''|'#'*) continue ;; esac
    k="${line%%=*}"; v="${line#*=}"; k="${k//[[:space:]]/}"
    [ "$k" != "$line" ] || { echo "주의: local.env 에서 「KEY=값」 모양이 아닌 줄을 무시했습니다" >&2; continue; }
    v="${v#"${v%%[![:space:]]*}"}"; v="${v%"${v##*[![:space:]]}"}"; v="${v#\"}"; v="${v%\"}"; v="${v#\'}"; v="${v%\'}"
    case "$k" in
      ORIGIN_SESSION) [[ "$v" =~ ^[A-Za-z0-9][A-Za-z0-9._:-]{3,127}$ ]] && L_ORIGIN="$v" || echo "주의: local.env 의 ORIGIN_SESSION 값이 원래 세션 ID 형식(영문 · 숫자 · . _ : - · 4~128자)이 아니라 무시했습니다" >&2 ;;
      ISSUE_SESSION_OPEN) case "$v" in app|wt|manual) L_OPEN="$v" ;; *) echo "주의: local.env 의 ISSUE_SESSION_OPEN 은 app · wt · manual 중 하나여야 해서 무시했습니다" >&2 ;; esac ;;
      ISSUE_SESSION_MODEL) [[ "$v" =~ ^[A-Za-z0-9][A-Za-z0-9._:-]{0,63}$ ]] && L_MODEL="$v" || echo "주의: local.env 의 ISSUE_SESSION_MODEL 값이 올바르지 않아 무시했습니다" >&2 ;;
      HOOK_CONFIG_FILE|DENY_CONFIG_FILE) ;;   # pc-check.sh 가 읽는 키 (#680)
      USE_RELEASE|USE_BOARD|USE_WIKI|USE_TOOLS) case "$v" in 0|1) ;; *) echo "주의: local.env 의 $k 는 0(안 씀) 또는 1(씀)이어야 해서 미정으로 봅니다" >&2 ;; esac ;;   # pc-check.sh 가 읽는 사람 결정 (#728)
      *) echo "주의: local.env 의 모르는 키 「$k」 를 무시했습니다 (ORIGIN_SESSION · ISSUE_SESSION_OPEN · ISSUE_SESSION_MODEL)" >&2 ;;
    esac
  done < "$LOCAL_ENV"
}
load_local_env
FROM_ARG="$FROM"
[ -n "$FROM" ] || FROM="$L_ORIGIN"      # --from 인자가 있으면 인자가 이김 · 작업지시서가 있으면 resolve_from 이 다시 정함

# resolve_from <작업지시서> — 원래 세션 ID: --from > 작업지시서 2장 > local.env (#434). FROM · FROMV 를 정하고 2장이 다르면 고친다.
resolve_from() {
  local hf="$1" cur="" id=""
  if [ -f "$hf" ]; then
    cur="$(sed -n 's/^- 원래 세션 ID: //p' "$hf" | head -1 | tr -d '\r')"
    [[ "$cur" =~ ^[A-Za-z0-9][A-Za-z0-9._:-]{3,127}$ ]] && id="$cur"
  fi
  FROM="${FROM_ARG:-${id:-$L_ORIGIN}}"
  FROMV="${FROM:-<원래 세션 ID — 이 지시를 주는 세션이 채움>}"
  [ -z "$FROM_ARG" ] && [ -n "$id" ] && [ -n "$L_ORIGIN" ] && [ "$id" != "$L_ORIGIN" ] \
    && echo "주의: 원래 세션 ID 는 작업지시서의 $id 를 씀 (local.env 의 $L_ORIGIN 과 다름 · 바꾸려면 --from)" >&2
  { [ -f "$hf" ] && [ -n "$FROM" ] && [ -n "$cur" ] && [ "$cur" != "$FROM" ] && [ "$DRY" = 0 ]; } || return 0
  hf_replace "$hf" '^- 원래 세션 ID: ' "- 원래 세션 ID: $FROM" && echo "작업지시서 2장 원래 세션 ID 갱신: $cur → $FROM" >&2
}
# hf_replace <파일> <줄 정규식> <새 줄> — 처음 걸리는 한 줄만 바꾼다
hf_replace() {
  local tmp="$1.tmp.$$"
  RE="$2" NEW="$3" awk '!done && $0 ~ ENVIRON["RE"] { print ENVIRON["NEW"]; done = 1; next } { print }' "$1" > "$tmp" && [ -s "$tmp" ] && mv -f "$tmp" "$1" \
    || { rm -f "$tmp"; die "작업지시서를 바꾸지 못했습니다: $1"; }
}
# 출력 끝 한 줄 — 파일에 여는 방법 · 모델이 없으면 아무것도 내지 않는다(파일이 없으면 지금과 같음)
print_local_hint() {
  [ -n "$L_OPEN$L_MODEL" ] || return 0
  local how=""
  case "$L_OPEN" in
    app) how="앱의 세션 만들기 기능으로 연다 (터미널 창 열기는 쓰지 않음)" ;;
    wt) how="새 터미널 창에서 자동 진행으로 연다" ;;
    manual) how="첫 지시를 사람에게 보여 주고 사람이 원래 레포 폴더에서 직접 연다" ;;
  esac
  # 앱으로 열 때: 원래 레포 폴더로 열고 작업 폴더로 옮긴다(지침 3.16-1) — 작업 폴더는 이 표기 그대로 쓴다. 슬래시 · 직접 조합은 앱이 다른 표기라며 거절함 (#310 · #367)
  [ "$L_OPEN" = app ] && [ -n "${1:-}" ] && { echo "세션 열 폴더: $(winpath "$MAIN")"; echo "세션을 옮길 작업 폴더 (이 표기 그대로): $(winpath "$1")"; }
  echo "이 PC 에서 여는 방법: ${how:-(ISSUE_SESSION_OPEN 없음 — 지침 3.16-1 순서대로)}${L_MODEL:+ · 이슈 세션 모델 $L_MODEL}"
}

# 원래 레포 폴더를 최신 origin/prod 로 맞춘다 — 이슈 세션이 거기서 읽는 AGENTS.md · 지침이 옛것이 아니게 (#101).
# prod 브랜치 · 추적 파일 미커밋 변경 없음 · fast-forward 가능할 때만. 아니면 바꾸지 않고 경고만(진행은 계속). 추적 안 된 파일은 그대로.
show_cause() { printf '%s\n' "$1" | awk 'NR<=15 { print "  " $0 } END { if (NR>15) print "  … 외 " NR-15 "줄" }' >&2; }
sync_main() {
  local cur old new
  old="$(git -C "$MAIN" rev-parse --short=9 HEAD 2>/dev/null)" || return 0
  new="$(git -C "$MAIN" rev-parse --short=9 origin/prod 2>/dev/null)" || return 0
  [ "$old" = "$new" ] && return 0
  cur="$(git -C "$MAIN" branch --show-current 2>/dev/null)"
  if [ "$cur" != prod ]; then echo "주의: 원래 레포 폴더가 prod 가 아니라(${cur:-detached}) 최신 prod 로 맞추지 않습니다 — 지침이 옛것일 수 있음" >&2; return 0; fi
  local why
  why="$(git -C "$MAIN" -c core.quotepath=false status --porcelain --untracked-files=no)"
  if [ -n "$why" ]; then echo "주의: 원래 레포 폴더에 커밋하지 않은 변경이 있어 최신 prod 로 맞추지 않습니다 (prod $old · origin/prod $new)" >&2; show_cause "$why"; return 0; fi
  if ! git -C "$MAIN" merge-base --is-ancestor HEAD origin/prod; then echo "주의: 원래 레포 폴더 prod 가 origin/prod 와 갈라져 맞추지 않습니다 (prod $old · origin/prod $new) — origin 에 없는 커밋:" >&2; show_cause "$(git -C "$MAIN" log --oneline origin/prod..HEAD)"; return 0; fi
  if [ "$DRY" = 1 ]; then echo "[--dry-run] 원래 레포 폴더: prod $old → $new (맞출 예정)"; return 0; fi
  why="$(git -C "$MAIN" -c core.quotepath=false merge --quiet --ff-only origin/prod 2>&1)" || { echo "주의: 원래 레포 폴더를 최신 prod 로 맞추지 못했습니다 (prod $old · origin/prod $new) — git 출력:" >&2; show_cause "$why"; return 0; }
  echo "원래 레포 폴더: prod $old → $new"
}

# 첫 지시 · next 지시 공통 — 앱의 「자동 전달」 안내를 따라 보고를 빼먹지 않게 매 지시에 넣음 (#530)
REPORT_LINE="쓰는 도구 · 앱의 안내와 달라도 질문 · 확인 요청 · 결과 보고는 세션 간 메시지로 원래 세션에 보낸다(자동 전달이 있어도)."
# 원래 세션 ID — 없으면 자리표시 (세션을 만드는 AI 가 자기 세션 ID 로 채운다)
FROMV="${FROM:-<원래 세션 ID — 이 지시를 주는 세션이 채움>}"

# ---- 인계 블록 (#208) — 새 이슈 세션이 되묻거나 범위를 벗어나지 않게, 시작할 때 자동으로 모은다 ----
#   handoff_block <이슈 번호> <이슈 브랜치> → 블록 텍스트 (GitHub 조회 · issues.sh 가 안 되면 해당 항목만 「확인하지 못함」 · 멈추지 않음)
#   겹치는 열린 이슈: issues.sh overlap <번호> — 커밋한 파일 + 이슈 본문 「영향 범위」 (#474)
ISSUE_BODY="" ISSUE_CMT=""
# 로그인 확인 · 이슈 조회는 실행당 한 번 (#431) — 결과를 전역에 둔다. $( ) 안에서 부르면 남지 않으므로 먼저 부모 셸에서 부른다.
GH_OK=0
gh_ready() {
  [ "$GH_OK" = 1 ] && return 0
  type gh_ >/dev/null 2>&1 || . "$HERE/gh-lib.sh" >/dev/null 2>&1 || return 1
  gh_auth_check >/dev/null 2>&1 && GH_OK=1
}
I_N="" I_STATE="" I_TITLE="" I_AS="" I_MS="" HB="" HB_KEY=""
# load_issue <번호> — 상태 · 제목 · 담당자 · 마일스톤 · 본문을 gh issue view 한 번으로. 실패하면 1 (값은 비움)
load_issue() {
  [ "$I_N" = "$1" ] && return 0
  local out nl=$'\n'
  I_STATE="" I_TITLE="" I_AS="" I_MS="" ISSUE_BODY="" ISSUE_CMT=""
  # 마지막 "." 은 $( ) 가 끝 빈 줄(마일스톤 없음 · 본문 없음)을 지우지 않게 하는 표시
  out="$(gh_ issue view "$1" --json state,title,assignees,milestone,body,comments --jq '.state, .title, ([.assignees[].login] | join(",")), (.milestone.title // ""), (.body // ""), "@@COMMENTS@@", (.comments[]? | [.id, .createdAt, (.author.login // "ghost"), (.body | @base64)] | @tsv), "."')" || return 1
  out="${out%"$nl".}"
  I_STATE="${out%%"$nl"*}"; out="${out#*"$nl"}"
  I_TITLE="${out%%"$nl"*}"; out="${out#*"$nl"}"
  I_AS="${out%%"$nl"*}"; out="${out#*"$nl"}"
  I_MS="${out%%"$nl"*}"; out="${out#*"$nl"}"
  # 본문 뒤의 「@@COMMENTS@@」 줄부터는 댓글(#727) — 본문에서 떼어 둔다
  case "$out" in *"$nl$CMT_MARK"*) ISSUE_CMT="${out#*"$nl$CMT_MARK"}"; out="${out%%"$nl$CMT_MARK"*}" ;; esac
  while [ "${out%"$nl"}" != "$out" ]; do out="${out%"$nl"}"; done
  ISSUE_BODY="$out"; I_N="$1"
}
# prep_handoff <번호> <브랜치> — 인계 블록을 한 번만 만든다 (작업지시서 · 첫 지시가 같은 결과 · overlap 도 한 번)
prep_handoff() {
  [ "$HB_KEY" = "$1 $2" ] && return 0
  if gh_ready; then load_issue "$1" 2>/dev/null || true; fi
  HB="$(build_handoff "$1" "$2")"; HB_KEY="$1 $2"
}
handoff_block() { prep_handoff "$1" "$2"; printf '%s\n' "$HB"; }
issue_purpose() { printf '%s\n' "$ISSUE_BODY" | awk '/^## 목적/ { f = 1; next } f && /^## / { exit } f && NF { print; exit }'; }
purpose_line() { echo "- 목적: #$1 ${2:-확인하지 못함}${3:+ — $3}"; }
build_handoff() {
  local n="$1" br="$2" ti as ms purpose stg ov=""
  ti="${ITITLE:-}"; as="확인하지 못함"; ms="확인하지 못함"
  if [ "$I_N" = "$n" ]; then
    ti="${ti:-$I_TITLE}"
    as="${I_AS:+@${I_AS//,/ @}}"; as="${as:-미지정}"
    ms="${I_MS:-없음}"
  fi
  purpose="$(issue_purpose)"
  stg="미착수"
  git rev-parse --verify --quiet "origin/$br" >/dev/null 2>&1 && stg="작업 중 (브랜치 있음)"
  for b in dev qa prod; do
    git rev-parse --verify --quiet "origin/$b" >/dev/null 2>&1 || continue
    grep "^#$n " <<< "$(git log --no-merges --format=%s "origin/$b" 2>/dev/null)" >/dev/null && stg="$b 반영"
  done
  if [ -f "$HERE/issues.sh" ]; then
    ov="$(START_OVERLAP="$GH_OK" OVERLAP_SKIP_STACKED=1 OVERLAP_SKIP_NUMS="$ON" bash "$HERE/issues.sh" overlap "$n" 2>&1)" || ov="확인하지 못함 (issues.sh overlap 실패)"
  else ov="확인하지 못함 (scripts/issues.sh 가 이 브랜치에 없음 — 담당자 · 겹침 조회는 #204 가 prod 에 들어간 뒤)"; fi
  echo "## 인계 블록 (자동 생성 · 사람이 쓰지 않음)"
  purpose_line "$n" "$ti" "$purpose"
  echo "- 현재 상태: 담당자 $as · 마일스톤 $ms · 진행 단계 $stg · 브랜치 $br (origin/prod @ ${BASE_SHA:-?})"
  echo "- 범위: **이 이슈 브랜치($br)만** · **지시된 단계: 수정 · 로컬 커밋 · push · dev PR · dev 머지 · qa PR · prod PR · 충돌 해결 · 이슈 댓글까지**(최대 범위 — **지금 할 단계는 작업지시서 4장 · 처음은 계획 보고에서 멈춤** · 사람 지시 · qa · prod 머지 · 릴리스는 하지 않음 · 지침 3.16-3) · **다른 이슈의 파일 · 브랜치를 건드리지 않음**"
  echo "- 검증: 이 세션은 **컴파일 + 고친 부분 관련 테스트**(\`--tests <클래스>\`)만 · 이슈 「확인 방법」에 화면 동작이 있으면 개발 서버로 한 번 — 전체 빌드 · 전체 테스트는 하지 않음(릴리스 때 · 지침 3.16-3)"
  echo "  스크립트는 지침 3.18 — **바꾼 스크립트를 부르는 묶음만**(\`bash scripts/test-scripts.sh <묶음>\` · 묶음은 \`-h\`) 개발 중 한 번 · dev · qa 머지 전 · 릴리스 때 다시 돌리지 않음 · 전체 실행은 사람이 지시할 때만(#254)"
  echo "- 겹치는 열린 이슈:"; printf '%s\n' "$ov" | sed 's/^/    /'
  echo "- 사람 승인이 필요한 지점: qa · prod 머지(릴리스 담당이 브리핑 선택 창에서 고른 것만) · QAS · PROD 릴리스 · 파일 · 브랜치 삭제 · 담당자 · 마일스톤 변경(확인 뒤 --yes) · 그 밖의 결정은 원래 세션에게 확인(qa · prod 승인 · 머지 · 릴리스는 원래 세션의 확인으로도 하지 않음)"
}
# 이슈 본문 원문 (첫 지시에만 · 아주 길면 앞부분만)
print_issue_body() {
  [ -n "$ISSUE_BODY" ] || { echo "## 이슈 본문 (원문) — 확인하지 못함 (gh issue view $1)"; return 0; }
  echo "## 이슈 본문 (원문 · 이슈 #$1)"
  printf '%s\n' "$ISSUE_BODY" | head -n 200
  [ "$(printf '%s\n' "$ISSUE_BODY" | wc -l)" -le 200 ] || echo "(…이하 생략 — gh issue view $1 --comments)"
}

# 작업지시서 원문을 출력한다(#229 · 지침 3.16) — 파일은 레포 밖(ax-wt)이라 이슈 세션이 열지 않는다. 인계 블록은 첫 지시에 최신 것을 따로 넣으므로 뺀다.
# print_handoff <줄 앞 들여쓰기>
print_handoff() {
  [ -n "${HF:-}" ] && [ -f "$HF" ] || return 0
  echo "$1------ 작업지시서 원문 (파일 $(winpath "$HF") — 레포 밖이라 이슈 세션은 열지 않는다 · 고치지 않는다 · 갱신은 원래 세션) ------"
  awk '/^## 인계 블록/{skip=1; print "## 인계 블록 — 위의 최신 블록 참고"; print ""; next} skip && /^## /{skip=0} !skip' "$HF" | sed "s/^/$1/"
  echo "$1------ 작업지시서 끝 ------"
}

# 이슈 세션이 읽을 파일 (고정 · 지침 3.16-2) — 공통(역할 · 금지 · 이름 · 혼입 · 보고) + 이슈 작업 + 이슈 세션 운영 · 필요할 때만 충돌 · 시험 · 스레드 · 보안.
# 이슈 세션은 작업 폴더로 옮겨 가므로 경로는 원래 레포 폴더 기준 절대 경로로 낸다(상대 경로면 이슈 브랜치 쪽 파일을 읽게 된다).
read_files() {
  local g="$MAIN/docs/guide"
  printf '%s' "AGENTS · $(winpath "$MAIN/docs/ai-work-guide.md")(공통) · $(winpath "$g/issue-work.md") · $(winpath "$g/issue-session.md")" \
    " · 필요할 때만: $(winpath "$g/conflict.md")(충돌 안내를 받았을 때) · $(winpath "$g/script-test.md")(스크립트를 고칠 때) · $(winpath "$g/thread.md")(쪼갤 때) · $(winpath "$MAIN/docs/secure-coding.md")(코드를 고칠 때)"
}
# guide_base — 첫 지시 「지침 기준」 값. 이슈 세션은 원래 레포 폴더의 지침을 읽으므로, 그 폴더가 prod 최신이 아니면 실제 브랜치 · 커밋과 경고를 붙인다 (#442 · #277)
guide_base() {
  local p cur head
  p="$(git -C "$MAIN" rev-parse --short=7 origin/prod 2>/dev/null)" || { echo "prod 확인하지 못함"; return 0; }
  cur="$(git -C "$MAIN" branch --show-current 2>/dev/null)"; head="$(git -C "$MAIN" rev-parse --short=7 HEAD 2>/dev/null)"
  if [ "$cur" = prod ] && [ "$head" = "$p" ]; then echo "prod $p"
  else echo "prod $p · ⚠ 원래 레포 폴더는 ${cur:-브랜치 없음} @ ${head:-확인하지 못함} — prod 최신이 아니라 읽는 지침이 옛것일 수 있음(일을 시작하기 전에 원래 세션에 알릴 것)"; fi
}
# 앱 이슈의 첫 지시에만 넣는 「첫 보고 전에 볼 것」 한 줄 (#1291 · 지침에는 쓰지 않음 — 이슈 33건의 검토 지적에서 가장 많이 되풀이된 셋).
# 시작할 때는 바뀐 파일이 없어 본문 「영향 범위」에 적힌 경로(` ` 안 · / 가 든 것)로 판정한다 — 경로가 하나 이상이고 모두 AI 도구 파일(gh-lib tool_only_files)일 때만 뺀다.
# 경로를 안 적었거나 본문을 못 읽었으면 넣는다(앱 이슈에서 빠지는 쪽이 더 나쁘다).
app_watch_line() {
  local paths
  paths="$(printf '%s\n' "$ISSUE_BODY" | tr -d '\r' | awk '/^## / { on = ($0 ~ /^## 영향 범위/); next } on' | grep -oE '`[^` ]+`' | tr -d '`' | grep -F / || true)"
  if [ -n "$paths" ] && wtlib tool_only_files <<< "$paths"; then return 0; fi
  echo "- 첫 보고 전에 볼 것(앱 이슈 · 검토에서 자주 되풀이된 셋): ① 늦게 온 응답과 연타 ② 로그인이 풀리거나 시간이 넘었을 때 쓰던 글 ③ 같은 행을 바꾸는 두 요청"
}
# 첫 지시 본문 — 실행 인자로 넘길 첫 지시와 메시지용 재전송 지시문이 같은 내용을 쓴다(#254).
# first_body <폴더> <이슈 번호> <할 일>
first_body() {
  local dirw inst dirs; dirw="$(winpath "$1")"; inst="$(winpath "$MAIN")"; dirs="\"${dirw//\\//}\""   # 셸용: 슬래시 + 따옴표 — Git Bash 가 따옴표 없는 역슬래시를 지운다 (#943)
  echo "[첫 단계 — 작업 폴더로 이동 (지침 3.16-2)] 이 세션은 원래 레포 폴더 $inst 에서 열렸다. 먼저 세션 폴더 이동 기능으로 세션 폴더를 작업 폴더 $dirw 로 옮기고, 원래 세션에 「#$2 첫 지시 받음 · 이동 요청함」(병렬 여부 한 줄 · 거절되면 오류 원문)만 세션 간 메시지로 보낸 뒤 이 턴을 끝낸다. 이 턴에는 경로 없는 명령을 쓰지 않고 절대 경로 · git -C 만 쓴다. 원래 세션의 「계속」을 받으면 먼저 경로 없이 pwd · git status -sb 로 작업 폴더 · 이슈 브랜치를 확인한 뒤 시작한다. pwd 가 작업 폴더가 아니면 먼저 셸에서 cd $dirs 를 한 뒤 **다음 명령에서** pwd · git status -sb 로 다시 확인한다(같은 명령 안에서는 cd 가 보이지 않는다). 그래도 작업 폴더가 아니면 일을 시작하지 않고 원래 세션에 「#$2 이동 대기 — 계속 다시」를 보낸 뒤 이 턴을 끝낸다(이동은 턴이 끝날 때 적용 · 이동이 거절된 경우는 제외 — 그때는 세션 폴더를 다른 길로 옮기지 않고 오류 원문을 보고한 뒤 절대 경로 · git -C 로만 작업)."
  echo "[기억] AI 도구의 기억(메모)은 읽지 않는다. 열린 폴더 때문에 원래 세션용 기억이 자동으로 보여도 따르지 않는다 — 승인 · 릴리스 · 사람에게 묻기는 원래 세션 몫이고, 이 지시와 읽을 파일만 따른다 (지침 3.16-2)."
  echo "작업 폴더: $dirw (이슈 #$2)"
  echo "먼저 원래 레포 폴더 $inst 의 AGENTS.md 를 읽고 따를 것."
  echo "- 지침 기준: $(guide_base) · 읽을 파일: $(read_files)"
  echo "$3"
  prep_handoff "$2" "${B:-issue/$2-…}"   # 본문(ISSUE_BODY)이 이 셸에 남게 먼저
  app_watch_line
  echo; handoff_block "$2" "${B:-issue/$2-…}"; echo; print_issue_body "$2"; echo
  # 첫 지시에 넣은 본문이 이 세션이 읽는 본문 — 해시를 기록한다 (#381 · pr.sh 가 비교)
  if [ "$DRY" = 0 ] && [ -n "$ISSUE_BODY" ]; then
    body_hash_save "$2" "$ISSUE_BODY" || echo "주의: 이슈 본문 기록 실패" >&2
    # 그때의 마지막 댓글을 기록 (#727) — 이 뒤에 달린 사람 댓글을 단계 지시(next)가 알린다. 댓글이 없으면 지금 시각
    # 기준이 이미 있으면 덮어쓰지 않는다(#868) — 세션을 다시 열 때(open --new) 덮으면 그 사이 사람 댓글을 놓친다. 기준은 처음 시작과 next 에서만 만들고 옮긴다 · 에픽 기준(둘째 줄)도 그대로
    [ -n "$(issue_seen_line "$2" 1)" ] || issue_seen_save "$2" "$(raw_seen_line "$CMT_MARK"$'\n'"$ISSUE_CMT")" 2>/dev/null || true
  fi
  print_handoff ""
  echo "원래 세션 ID: $FROMV"
  echo "질문 · 확인 요청 · 결과 보고는 사람에게 묻지 말고 원래 세션으로 보낼 것 · 결정 단계 확인도 원래 세션에게서 받는다 — 보고의 「사람이 할 일」 자리는 「원래 세션의 지시 대기」. 애매하거나 의견이 필요하면 작업 중에도 원래 세션에 자기 의견을 붙여 묻는다. 물은 것에 걸린 부분은 답을 받을 때까지 고치지 않는다. 나머지 부분은 계속한다. 보고에는 「스스로 정한 것」 · 「지우거나 합친 것(전 · 후 문장)」 칸을 둔다(없으면 「없음」) (AGENTS 12 · 16 · 지침 3.16-4)."
  echo "$REPORT_LINE"
  echo "첫 응답: 위 첫 단계의 「#$2 첫 지시 받음 · 이동 요청함」 한 건만 세션 간 메시지로 보내고(병렬 여부 한 줄) 그 턴을 끝낸다 — 원래 세션이 전달을 확인한다(지침 3.16-2)."
}

# 세션 이름 = issue-<번호> <짧은 제목> (#559 · 지침 3.16-1) — 제목은 ITITLE, 없으면 작업지시서 첫 줄. 「AI 도구 — 」 머리말 · 끝 괄호 설명을 빼고, 30자가 넘으면 마지막 「 · 」(없으면 빈칸) 앞에서 자름
session_name() {   # session_name <번호>
  local LC_ALL=C.UTF-8 t="${ITITLE:-}"
  [ -n "$t" ] || t="$(sed -n "1s/^# 작업지시서 — 이슈 #$1 //p" "$WTBASE/handoff-$1.md" 2>/dev/null | tr -d '\r')"
  case "$t" in "(제목"*) t="" ;; esac
  t="${t#AI 도구 — }"; t="${t%% (*}"
  if [ "${#t}" -gt 30 ]; then
    t="${t:0:31}"
    case "$t" in *" · "*) t="${t% · *}" ;; *" "*) t="${t% *}" ;; *) t="${t:0:30}" ;; esac
    # 자르다가 「 만 남으면(닫는 」 가 잘려 나감) 닫히지 않은 마지막 「 앞에서 다시 자르고 끝의 빈칸 · 「 · 」 를 뗀다 (#621)
    local o c
    o="${t//[^「]/}"; c="${t//[^」]/}"
    if [ "${#o}" -gt "${#c}" ]; then
      t="${t%「*}"
      while [ "${t% }" != "$t" ] || [ "${t%·}" != "$t" ]; do t="${t% }"; t="${t%·}"; done
    fi
  fi
  printf 'issue-%s%s' "$1" "${t:+ $t}"
}

# 새 이슈 세션에 줄 첫 지시 + 메시지용 재전송 지시문을 출력한다. 스크립트는 AI 도구를 열지 않는다(지침 3.16-1 「새 세션」).
# print_first <폴더> <이슈 번호> <제목> <할 일>
# 같은 파일을 적은 열린 이슈 셋 이상 (#1284) — 겹침 검사(issues.sh overlap)의 그 줄은 인계 블록(파일)에만 들어가므로 원래 세션이 보도록 화면에도 한 줄 낸다. 없으면 아무것도 안 냄 · 멈추지 않음
print_tri() { local l; l="$(grep -m1 '같은 파일을 적은 열린 이슈 셋 이상: ' <<< "${HB:-}" || true)"; [ -z "$l" ] || echo "알림: $(sed 's/^ *//' <<< "$l")"; }
print_first() {
  local dirw inst ff ffw; dirw="$(winpath "$1")"; inst="$(winpath "$MAIN")"
  ff="$WTBASE/first-$2.txt"
  echo "$3"
  if [ "$DRY" = 1 ]; then echo "[--dry-run] 첫 지시 파일을 만들지 않고 내용만 출력"; first_body "$1" "$2" "$4"; print_tri; return 0; fi
  # 첫 지시 원문은 파일이 정본 — 세션에는 짧은 지시만 보낸다 (#382 · 원래 세션이 원문을 다시 쓰지 않음)
  mkdir -p "$WTBASE" && first_body "$1" "$2" "$4" > "$ff" && [ -s "$ff" ] || die "첫 지시 파일을 저장하지 못했습니다: $ff"
  ffw="$(winpath "$ff")"
  echo "첫 지시 파일 (원문 · 정본 — 줄이거나 고쳐 쓰지 않음): $ffw"
  echo "세션에 보낼 짧은 지시:"
  echo "------------------------------------------------------------"
  echo "#$2 이슈 세션 첫 지시 — 이 파일을 읽고 그대로 따를 것: $ffw (이미 읽고 진행 중이면 이 지시는 무시)"
  echo "------------------------------------------------------------"
  echo "원래 세션: 자기 AI 도구를 새 터미널 창에서 자동 진행으로 실행해 이슈 세션을 연다 — 시작 폴더 $inst (원래 레포 폴더) · 세션 이름 「$(session_name "$2")」(이 표기 그대로) · 추가 접근 경로 없음 · 위 짧은 지시를 프롬프트로(대기 창을 먼저 열었으면 메시지로)."
  echo "  작업 폴더($dirw)는 시작 폴더가 아니라 이동 대상 — 이슈 세션이 첫 단계에서 옮기고 턴을 끝내면, 이동 보고를 받아 「계속」을 보낸다(지침 3.16-1)."
  echo "  세션을 띄운 셸 창이 작업 폴더를 현재 폴더로 잡고 남지 않게 한다 — 띄우는 셸의 현재 폴더와 시작 폴더는 원래 레포 폴더에 둔다(창 잠금 · 지침 3.16-1)."
  echo "  안 되면 도구의 세션 만들기 기능으로, 그것도 없으면 위 짧은 지시를 사람에게 보여 주고 사람이 원래 레포 폴더에서 직접 연다(지침 3.16-1 「사람이 직접 열기」)."
  echo "  첫 지시 전달 확인: 연 뒤 이슈 세션의 첫 응답이 「#$2 첫 지시 받음」인지 본다. 아니면(빈 입력 · 엉뚱한 응답) 위 짧은 지시를 그대로 세션 간 메시지로 보낸다 — 파일 내용을 옮겨 적거나 요약해 보내지 않는다."
  echo "  5분 안에 첫 응답이 없으면 사람에게 알린다(그 창 상태 확인 · 필요하면 사람이 직접 열기)."
  echo "  새 창 세션은 원래 세션이 닫지 못할 수 있다 — 일이 끝나면 사람에게 창 닫기를 안내한다."
  print_tri
}

# 작업지시서 (레포 밖 · 이 PC 경로). 요구사항 · 지침은 복사하지 않고 정본(GitHub 이슈 · 원래 레포 폴더)을 가리킨다.
write_handoff() {
  prep_handoff "$N" "$B"
  cat > "$HF" <<EOF
# 작업지시서 — 이슈 #$N $ITITLE

## 1. 기준 (복사본이 아니라 정본을 본다)
- 요구사항: GitHub 이슈 #$N 본문 + 댓글 — \`gh issue view $N --comments\`
  이슈 본문 = 지금 유효한 내용 · 댓글 = 지나간 일 — 범위가 바뀌면(사람 결정) 원래 세션이 \`issues.sh scope\` 로 본문과 「범위 변경」 댓글을 함께 쓴다(지침 9장).
- 지침: 원래 레포 폴더의 읽을 파일 — $(read_files) (형상관리 작업 전 읽음).
  작업 폴더의 지침이 원래 레포 폴더 것과 다르면 원래 레포 폴더 것을 따른다.

## 2. 경로 (이 PC) · 원래 세션
- 원래 레포 폴더: $(winpath "$MAIN")
- 작업 폴더: $(winpath "$DIR")
- 브랜치: $B (origin/prod @ $BASE_SHA 에서 시작${STACKNOTE:+ · $STACKNOTE})
- 원래 세션 ID: $FROMV
- 이 문서를 만든 때: $1
- **질문은 원래 세션으로** — 질문 · 확인 요청 · 결과 보고는 사람에게 직접 묻지 않고 위 원래 세션에 세션 간 메시지로 보낸다.
  로그인 · 비밀번호 · 토큰 입력처럼 사람이 해야 하는 일도 원래 세션이 사람에게 안내한다.

$(handoff_block "$N" "$B")

## 4. 다음 할 일
1. 1장의 지침과 이슈 #$N 본문 · 댓글을 읽는다.
2. 요구사항 · 완료 조건 · 바꿀 파일(예상) · 영향받는 기존 기능 · 지침 · 그대로 도는지 확인 방법 · 진행 상태를 짧게 정리해 **원래 세션에 보고**하고 멈춘다. 그다음 단계는 원래 세션이 이 4장을 고쳐 지시한다(인계 블록의 「지시된 단계」 안에서).
3. 최종 보고는 AGENTS 9번 형식(한 일 · 확인한 것 · 못 한 것 · 사람이 할 일) · 「스스로 정한 것」 · 「지우거나 합친 것」으로 원래 세션에 보내고, 「사람이 할 일」 자리에는 「원래 세션의 지시 대기」를 쓴다 — 필요한 사람 일은 원래 세션이 사람에게 안내한다.

## 5. 이 문서 갱신 (원래 세션)
- 이 파일은 레포 밖(ax-wt)이라 이슈 세션은 열거나 고치지 않는다 — 첫 지시 · 이어서 할 지시에 원문이 들어 있다(\`start.sh\` · 지침 3.16).
- 이슈 세션은 한 일 · 커밋 여부 · 확인 결과 · 결정 대기를 원래 세션에 보고하고, **원래 세션이** 4장(다음 할 일)을 고친다. 7장은 \`thread.sh\` 가 기록한다.
- 중요한 결정은 이슈 #$N 댓글로도 남긴다 (이 파일은 이 PC에만 있다).
- 이슈 세션은 prod 머지 뒤 마무리 보고까지 연다(prod 충돌 · 재작업 포함). 원래 세션이 마무리 지시 → 보고를 받고 완료 조건 체크 → 일반 이슈는 이 세션 닫기(작업 폴더 · 브랜치는 완료 처리 때 정리) · AI 도구 변경은 이 세션 닫기 → 완료 처리 issues.sh finish(지침 3.14-9 · 닫은 뒤 일이 다시 생기면 start.sh open <번호> --new · 이슈가 닫힌 뒤의 일은 새 이슈).

## 6. 병렬 후보 · 이슈 머지 순서 (원래 세션이 초안 · 이슈 세션이 \`thread.sh plan-check <이 파일>\` 로 확인 — 기본은 순차)
- 병렬 후보: 없음   ← 있으면 「있음」과 아래 스레드 표 · 없으면 이유 한 줄 (바뀌는 파일 3개 이하 · 담당 겹침 · 서로 기다림 등)
| 스레드 | 담당 파일 | 읽기만 | 빌드 | 완료 조건 |
|---|---|---|---|---|
- 이슈 머지 순서 (여러 이슈를 동시에 열 때 원래 세션이 순서 · 이유 · 마이그레이션 번호를 적음 — 번호는 머지 순서대로 배정)
| 순서 | 이슈 | 이유 | 마이그레이션 |
|---|---|---|---|
- 이슈 세션: \`plan-check\` 결과로 진행하거나(병렬) 이유를 적고 순차로 돌린다. 어느 쪽이든 「이슈 댓글용 한 줄」을 원래 세션에 보고한다.

<!-- thread-state:begin -->
## 7. 스레드 상태 (\`thread.sh\` 가 기록 — 고치지 않는다)
- 아직 스레드 없음
<!-- thread-state:end -->
EOF
  echo "작업지시서: $(winpath "$HF")"
}

# ---- ack — 이슈 본문을 다시 읽었음을 기록 (#381) ----
if [ "$MODE" = ack ]; then
  gh_ready || die "GitHub 를 쓸 수 없어 본문을 읽지 못했습니다 — 기준을 바꾸지 않음"
  cur="$(body_fetch "$N")" || die "이슈 #$N 본문을 읽지 못했습니다 — 기준을 바꾸지 않음"
  echo "## 이슈 본문 (지금 · 이슈 #$N)"; printf '%s\n' "$cur"; echo
  if [ "$DRY" = 1 ]; then echo "[--dry-run] 기준을 바꾸지 않음"; exit 0; fi
  body_hash_save "$N" "$cur" || die "기준을 기록하지 못했습니다"
  echo "#$N 본문 기준 갱신 — 위 본문에 맞춘 뒤 pr.sh 를 다시 실행하세요"
  exit 0
fi

# ---- next — 단계별 지시 (#292) : 작업지시서 4장을 고정 문구로 바꿔 쓰고 이슈 세션에 보낼 메시지를 출력 ----
# 고정 문구는 지침 3.16-3 「지시된 단계」와 맞춘다. 파일 · 제목이 이상하면 아무것도 바꾸지 않는다. 시각 · 난수 없음 → 같은 단계 두 번이면 같은 결과.
if [ "$MODE" = next ]; then
  HF="$WTBASE/handoff-$N.md"
  [ -f "$HF" ] || die "작업지시서가 없습니다: $(winpath "$HF") — 바꾸지 않음 (start.sh open $N 으로 다시 만든 뒤)"
  c4="$(grep -c '^## 4\. 다음 할 일' "$HF")"
  [ "$c4" = 1 ] || die "작업지시서에서 「## 4. 다음 할 일」 제목을 하나만 찾지 못했습니다(${c4}개) — 바꾸지 않음: $(winpath "$HF")"
  resolve_from "$HF"
  # 새 댓글 (#727) — 지금 본문을 읽는 조회에 댓글을 함께 읽는다(호출 수 그대로 · 에픽이 있으면 에픽 조회 1회 더). 알리기만 하고 멈추지 않는다 · 단계 지시이므로 기준을 옮긴다.
  NEWRAW=""; CMT_OUT=""
  if gh_ready && NEWRAW="$(issue_raw "$N")" && [ -n "$NEWRAW" ]; then comments_next "$N" "$NEWRAW"
  else NEWRAW=""; CMT_OUT="댓글 확인 못 함 — 이슈 #$N 조회 실패 (기준은 그대로 · 하던 일은 계속)"; fi
  if [ -n "$CMT_OUT" ]; then if [ "$MSGONLY" = 1 ]; then printf '%s\n' "$CMT_OUT" >&2; else printf '%s\n\n' "$CMT_OUT"; fi; fi
  NB="$(sed -n 's/^- 브랜치: \([^ ]*\) .*/\1/p' "$HF" | head -1 | tr -d '\r')"; NB="${NB:-issue/$N-…}"
  # AI 도구 변경(#327 · 지침 3.4-7)이면 qa 다음이 prod-pr 이 아니라 qa+prod · 완료 처리다 (일반 이슈 문구는 그대로)
  TOOLCHG=0
  type tool_only_files >/dev/null 2>&1 || . "$HERE/gh-lib.sh" >/dev/null 2>&1
  if git rev-parse --verify --quiet "origin/$NB" >/dev/null 2>&1 && is_tool_only "$NB"; then TOOLCHG=1; fi
  # pr.sh · conflict-merge.sh 를 어느 자리의 것으로 부르게 적을지 (#1356) — 이 이슈가 scripts/ 를 고치지 않았으면 원래 레포 폴더의 것(작업 폴더의 scripts/ 는 갈라진 때의 옛 판일 수 있다 ·
  #   판 맞춤 코드가 없는 이미 갈라진 작업 폴더도 이 문구로 prod 판이 돈다), 고쳤거나 알 수 없으면 지금처럼 작업 폴더의 것(scripts/…)
  SCR="scripts" SCRNOTE=""
  # 판정은 pr.sh · conflict-merge.sh 의 판 맞춤과 같다 — 이 이슈 번호의 커밋(머지 빼고)이 scripts/ 를 건드렸나 (prod 를 받은 머지 · 앞 이슈의 커밋은 세지 않음 · push 전 커밋도 보려고 로컬 브랜치도 봄)
  schg="" sseen=0
  for sref in "origin/$NB" "refs/heads/$NB"; do
    git rev-parse --verify --quiet "$sref^{commit}" >/dev/null 2>&1 || continue
    sc="$(git log --no-merges -E --grep="^#$N( |\$)" --format=%h -1 "origin/prod..$sref" -- :/scripts 2>/dev/null)" || { schg="?"; break; }
    sseen=1; [ -z "$sc" ] || schg="$sc"
  done
  if [ "$sseen" = 1 ] && [ -z "$schg" ]; then
    SCR="\"$(cygpath -m "$MAIN" 2>/dev/null || printf '%s' "$MAIN")/scripts\""   # 경로에 빈칸이 있어도 되게 따옴표로 감싼다
    SCRNOTE=" pr.sh · conflict-merge.sh 는 **작업 폴더에서** 원래 레포 폴더의 것(\`bash $SCR/…\`)으로 실행한다 — 이 이슈는 scripts/ 를 고치지 않았고 작업 폴더의 scripts/ 는 갈라진 때의 옛 판일 수 있다."
  fi
  QA3="3. dev 머지가 끝나면 \`bash $SCR/pr.sh $NB $N qa\` 로 qa PR 을 올리기만 한다(\`--merge\` 없음 · 보고 두 칸을 \`--decided\` · \`--removed\` 로 붙임 — 지침 3.4-2). qa 승인 · 머지는 릴리스 담당이 브리핑 선택 창에서 고른 것만 — 하지 않는다."
  CLOSE3="3. 원래 세션이 이 보고를 받으면 완료 조건을 체크하고 이 세션을 닫는다(지침 3.14-9). 작업 폴더 · 브랜치는 배포 완료 처리(지침 3.14) 때 정리한다. 닫은 뒤 일이 다시 생기면 새 이슈 세션으로 연다."
  if [ "$TOOLCHG" = 1 ]; then
    QA3="3. 이 이슈는 AI 도구 변경(지침 3.4-7)이다 — dev 머지가 끝나면 \`bash $SCR/pr.sh $NB $N qa+prod\` 로 qa · prod PR 을 함께 올리기만 한다(보고 두 칸을 \`--decided\` · \`--removed\` 로 붙임 — 지침 3.4-2 · QAS · PROD 릴리스 없음 · \`--merge\` 없음 · scripts/ 를 바꿨으면 도구가 바꾼 묶음 시험을 직접 돌려 PR 본문에 「스크립트 시험: … 새 실패 K …」 줄을 씀 · 새 실패 0 이 prod 머지 조건 · 손으로 쓴 결과는 받지 않음). qa + prod 승인 · 머지는 릴리스 담당이 카드 한 장에서 고른 것만 — 하지 않는다."
    CLOSE3="3. 원래 세션이 이 보고를 받으면 완료 조건을 체크하고 이 세션을 닫은 뒤 \`issues.sh finish $N\`(AI 도구 변경 완료 처리 · 정리 · 지침 3.14-9)으로 이슈를 닫는다. 이슈가 닫힌 뒤의 일은 새 이슈로 한다(지침 3.16-5)."
  fi
  T="" S4=""
  case "$STEP" in
    plan-ok)
      T="계획 승인 — 수정 · 시험 · 커밋 · push"
      S4="1. 보고한 계획대로 이슈 브랜치($NB)에서만 수정한다. 검증은 컴파일 + 고친 부분 관련 테스트 + 이슈 「확인 방법」의 화면 동작 한 번만(스크립트를 고치면 바꾼 묶음만 한 번 — 지침 3.18).
2. 로컬 커밋(\`#$N <한 줄 요약>\`)과 push 까지 한다. dev PR 은 하지 않는다 — 다음 지시(dev 단계)를 기다린다.
3. 끝나면 AGENTS 9번 형식으로 원래 세션에 보고하고 멈춘다(커밋 해시 · 브랜치 · 확인한 명령과 결과)." ;;
    dev)
      T="dev 반영 — dev PR · dev 머지 · qa PR"
      S4="1. \`bash scripts/issues.sh can-work $N\` 로 담당을 확인한다(지침 3.2). 이슈 브랜치가 아직 push 전이면 먼저 push 한다.
2. \`bash $SCR/pr.sh $NB $N dev --merge\` — 검사 실패면 우회하지 않고 출력 그대로 보고하고 멈춘다. 충돌이면 지침 3.15 대로 풀고(\`bash $SCR/conflict-merge.sh\`), 판단이 필요한 충돌만 보고하고 멈춘다.$SCRNOTE
$QA3
4. dev 머지 · qa PR 까지 마친 뒤 커밋 해시 · 브랜치 · PR 번호를 한 번에 원래 세션에 보고하고 멈춘다(진행 보고는 나눠 보내지 않음 · 질문은 작업 중에도 원래 세션에 보낸다 — 검사 실패 · 판단이 필요한 충돌이면 그 자리에서 보고)." ;;
    prod-pr)
      T="prod PR — qa 머지 뒤"
      S4="1. \`bash $SCR/pr.sh $NB $N prod\` — 올리기만 한다(\`--merge\` 거부 · 보고 두 칸을 \`--decided\` · \`--removed\` 로 붙임 — 지침 3.4-2). 이슈 브랜치가 최신 QAS- 태그에 없거나 충돌이면 PR 을 만들지 않고 보고하고 멈춘다(QAS 릴리스는 원래 세션 · 릴리스 담당 · prod 충돌은 지침 3.15-5).$SCRNOTE
2. prod 승인 · 머지와 PROD 릴리스는 하지 않는다 — 릴리스 담당이 원래 세션의 브리핑 선택 창에서 고른다(지침 3.10).
3. 커밋 해시 · 브랜치 · PR 번호를 원래 세션에 보고하고 멈춘다." ;;
    rework)
      T="재작업"
      S4="1. 재작업 내용(${NOTE:-원래 세션이 따로 보낸 지시})을 확인한다 — 불명확하면 원래 세션에 질문한다(사람에게 직접 묻지 않음).
2. 이슈 브랜치($NB)에서만 수정 · 시험 · 커밋 · push 한다. 범위가 바뀌면 커밋 전에 원래 세션에 알린다 — 본문은 원래 세션이 \`issues.sh scope\` 로 고친다(지침 9장).
3. 이미 열린 PR 은 같은 브랜치 push 로 반영된다 — 새 PR · 머지는 이 지시에 없다(그 단계는 원래 세션이 다시 지시한다).
4. 커밋 해시 · 브랜치 · 확인 결과를 원래 세션에 보고하고 멈춘다." ;;
    close)
      T="마무리 — prod 머지 뒤"
      S4="1. 새 수정 · 커밋 · PR 을 하지 않는다.
2. 최종 보고를 AGENTS 9번 형식으로 원래 세션에 한 번 보내고 멈춘다 — 「사람이 할 일」 자리에는 「원래 세션의 지시 대기」.
$CLOSE3" ;;
  esac
  # 「원래 세션 확인」 첫 줄 (#382 · 지침 3.16-4) — 손으로 쓰지 않고 여기서만 만든다
  CONFIRM=""
  if [ -n "$NOTE" ]; then
    type kst_date >/dev/null 2>&1 || . "$HERE/gh-lib.sh" >/dev/null 2>&1   # 한국 날짜 (#943)
    CTAG="$(if type kst_date >/dev/null 2>&1; then kst_date +%F; else date +%F; fi)"; [ "$BY" != human ] || CTAG="$CTAG · 사람 확인"
    CONFIRM="원래 세션 확인($CTAG): $NOTE"
    # 긴 결정(#1491) — 이슈 세션이 읽는 지시 파일에는 전문을 줄 그대로. 작업지시서는 줄마다 「> 」(전문의 「## 」 줄이 다음 4장 교체를 깨지 않게 · 세션을 다시 열 때도 전달)
    S4PF="$CONFIRM"$'\n'"${LONGNOTE:+$LONGNOTE$'\n'--- 전문 끝 · 아래는 이 단계의 고정 지시 ---$'\n'}$S4"
    S4="$CONFIRM"$'\n'"${LONGNOTE:+$(sed 's/^/> /' <<< "$LONGNOTE")$'\n'}$S4"
  else S4PF="$S4"
  fi
  TMPHF="$HF.next.$$"
  # 옛 작업지시서에 남은 3장(현재 상태)은 걷어 낸다 (#441)
  S4="$S4" awk '
    /^## / { skip = 0
      if ($0 ~ /^## 3\. 현재 상태/) { skip = 1; next }
      if ($0 ~ /^## 4\. 다음 할 일/) { print; print ENVIRON["S4"]; print ""; skip = 1; next } }
    !skip { print }' "$HF" > "$TMPHF" && [ -s "$TMPHF" ] && mv -f "$TMPHF" "$HF" || { rm -f "$TMPHF"; die "작업지시서를 바꾸지 못했습니다: $(winpath "$HF")"; }
  [ "$MSGONLY" = 1 ] || echo "작업지시서 4장 갱신: $(winpath "$HF") (단계 $STEP)"
  # 본문 기록 (#381) — 기록이 없으면 남기고, 바뀌었으면 기준을 덮지 않는다(이슈 세션이 읽었다는 확인은 ack 로만)
  BODYNOTE=""
  if [ -n "$NEWRAW" ] && cur="$(raw_body "$NEWRAW")" && [ -n "$cur" ]; then
    if [ ! -f "$(body_hash_file "$N")" ]; then body_hash_save "$N" "$cur" || echo "주의: 이슈 본문 기록 실패" >&2
    elif [ "$(body_hash "$cur")" != "$(cat "$(body_hash_file "$N")")" ]; then
      BODYNOTE="주의: 이슈 #$N 본문이 바뀜 — 먼저 gh issue view $N 으로 다시 읽고 맞춘 뒤 bash scripts/start.sh ack $N (안 하면 pr.sh 가 멈춤)."
    fi
  fi
  if [ -n "$NOTE" ]; then
    if gh_ready && gh_ issue comment "$N" --body "원래 세션 결정 ($(kst_date +%F) · $STEP): ${LONGNOTE:+$'\n\n'}${LONGNOTE:-$NOTE}" >/dev/null 2>&1; then [ "$MSGONLY" = 1 ] || echo "이슈 #$N 댓글 남김 (원래 세션 결정 · $STEP)"
    else echo "주의: 이슈 #$N 댓글을 남기지 못했습니다 — 4장 갱신 · 메시지는 그대로 진행합니다. 결정은 직접 이슈 댓글로 남기세요" >&2; fi
  fi
  [ "$MSGONLY" = 1 ] || echo
  PF="$WTBASE/prompt-$N.txt"
  {
  [ -z "$CONFIRM" ] || echo "$CONFIRM"
  echo "#$N 이슈 세션 지시 — $T"
  [ -z "$BODYNOTE" ] || echo "$BODYNOTE"
  echo "아래 4장이 이번 단계의 지시다. 4장 밖의 일은 하지 말고, 질문 · 보고는 원래 세션($FROMV)으로. 작업 중에도 애매하면 자기 의견을 붙여 묻는다. 물은 것에 걸린 부분은 답을 받을 때까지 고치지 않는다. 나머지 부분은 계속한다."
  echo "$REPORT_LINE"
  echo
  echo "## 4. 다음 할 일"; printf '%s\n' "$S4PF"; echo
  echo "공통: 커밋 · PR 에 서명 줄(공동 작성자 · 생성 도구 표시) · AI 제품명 · 개인 이름을 넣지 않는다(AGENTS 8). 보고는 한 일 · 확인한 것(명령과 결과) · 못 한 것 · 사람이 할 일(「원래 세션의 지시 대기」) · 스스로 정한 것 · 지우거나 합친 것(전 · 후 문장)으로 나눠 쓰고, 확인하지 않은 것을 확인했다고 쓰지 않는다(AGENTS 9). 가짜 저장소 시험만 돌리고 「완료」라고 보고하지 않는다 — 실제 레포에서 돌릴 수 있는 확인이면 그 명령의 출력을 보고에 붙인다(지침 3.18). qa · prod 승인 · 머지와 QAS · PROD 릴리스는 하지 않는다."
  } > "$PF" && [ -s "$PF" ] || die "지시 파일을 저장하지 못했습니다: $(winpath "$PF")"
  if [ "$MSGONLY" = 1 ]; then   # 보낼 메시지만 (#668)
    [ -z "$CONFIRM" ] || echo "$CONFIRM"
    echo "#$N 이슈 세션 지시 — $T · 이 파일을 읽고 그대로 따를 것: $(winpath "$PF")"
    [ -z "$BODYNOTE" ] || echo "$BODYNOTE"
    exit 0
  fi
  echo "이슈 세션 지시 파일 (원문 · 정본): $(winpath "$PF")"
  echo "이슈 세션에 보낼 메시지 (#$N · $T — 아래 짧은 지시를 그대로 세션 간 메시지로 · 이 스크립트는 보내지 않음):"
  echo "------------------------------------------------------------"
  [ -z "$CONFIRM" ] || echo "$CONFIRM"
  echo "#$N 이슈 세션 지시 — $T · 이 파일을 읽고 그대로 따를 것: $(winpath "$PF")"
  [ -z "$BODYNOTE" ] || echo "$BODYNOTE"
  echo "------------------------------------------------------------"
  echo "확인 (AGENTS 11 · 12 · 지침 3.16-4): 방금 받은 보고에 🟦 표시와 내 판단을 썼는가 · 사람이 정할 것은 무슨 일 · 내 판단을 쓴 뒤 AGENTS 11 대로(창 또는 글) 물었는가"
  echo "보낸 뒤 사람 창에 그대로:"
  echo "### 🟧 [#$N 이슈에게 보냄]"
  echo "$T 지시${NOTE:+ — $NOTE}"
  exit 0
fi

if [ "$MODE" = open ]; then
  git worktree prune 2>/dev/null
  git fetch --quiet origin 2>/dev/null && sync_main
  DIR="$WTBASE/$N"; B=""
  if [ ! -d "$DIR" ]; then
    B="$(git for-each-ref --format='%(refname:short)' "refs/heads/issue/$N-*" | head -1)"
    if [ -z "$B" ]; then
      git fetch --quiet origin 2>/dev/null
      B="$(git for-each-ref --format='%(refname:short)' "refs/remotes/origin/issue/$N-*" | head -1)"; B="${B#origin/}"
      [ -n "$B" ] || die "#$N 작업 폴더도 이슈 브랜치도 없습니다 — start.sh $N <요약> 으로 시작하세요" 1
      git branch --quiet --track "$B" "origin/$B" || die "브랜치를 가져오지 못했습니다: $B"
    fi
    if [ "$DRY" = 1 ]; then echo "[--dry-run] 작업 폴더 다시 만듦: $DIR ← $B"
    else mkdir -p "$WTBASE"; git worktree add --quiet "$DIR" "$B" || die "작업 폴더를 다시 만들지 못했습니다: $DIR"; echo "작업 폴더를 다시 만들었습니다: $(winpath "$DIR") ← $B"; wtlib gh_wt_base_save "$MAIN" "$WTBASE"; type gh_install_commit_hook >/dev/null 2>&1 || . "$HERE/gh-lib.sh" >/dev/null 2>&1; gh_install_commit_hook "$DIR" || echo "주의: 서명 줄 거부 훅을 설치하지 못했습니다" >&2; gh_install_prepush_hook "$DIR" || echo "주의: push 막기 훅을 설치하지 못했습니다(이미 다른 pre-push 훅이 있으면 그대로 둠)" >&2; fi
  fi
  HF="$WTBASE/handoff-$N.md"
  # 인계 블록의 브랜치 · 기준 커밋 — 작업 폴더 · 작업지시서가 이미 있어도 채운다 (#382 · 비면 「미착수 · origin/prod @ ?」로 나옴)
  B="${B:-$(git for-each-ref --format='%(refname:short)' "refs/heads/issue/$N-*" | head -1)}"
  B="${B:-$(git -C "$DIR" branch --show-current 2>/dev/null)}"
  BASE_SHA="$(git merge-base "$B" origin/prod 2>/dev/null | cut -c1-9)"
  resolve_from "$HF"
  # 새 세션용이면 이슈 제목 · 본문을 다시 읽어 작업지시서에 반영 (#434) — 못 읽으면 그대로 둔다
  ITITLE=""
  if { [ "$NEWS" = 1 ] || [ ! -f "$HF" ]; } && gh_ready && load_issue "$N" 2>/dev/null; then ITITLE="$I_TITLE"; fi
  if [ "$NEWS" = 1 ] && [ -n "$ITITLE" ] && [ -f "$HF" ] && [ "$DRY" = 0 ]; then
    hf_replace "$HF" '^# 작업지시서 ' "# 작업지시서 — 이슈 #$N $ITITLE"
    hf_replace "$HF" '^- 목적: ' "$(purpose_line "$N" "$ITITLE" "$(issue_purpose)")"
  fi
  if [ ! -f "$HF" ] && [ "$DRY" = 0 ]; then
    ITITLE="${ITITLE:-(제목 · 요구사항은 GitHub 이슈 #$N)}"
    write_handoff "작업지시서가 없어 다시 만듦. 브랜치 커밋 $(git rev-list --count "origin/prod..$B" 2>/dev/null || echo '?')개 · 미커밋 변경 $(git -C "$DIR" status --porcelain | wc -l | tr -d ' ')건. 진행 내용은 이슈 #$N 댓글 · git log 로 확인."
  fi
  if [ "$NEWS" = 1 ]; then
    print_first "$DIR" "$N" "새 이슈 세션에 줄 첫 지시 (#$N 이어서 · 새 세션):" "아래 작업지시서 원문(4장 갱신분 포함)의 4장 「다음 할 일」을 진행해."
  else
    echo "이어서 할 지시 (#$N 이슈 세션에 그대로 보냄):"
    echo "  「아래 작업지시서 원문(4장 갱신분 포함)의 4장 「다음 할 일」을 진행해. 질문 · 보고는 원래 세션($FROMV)으로.」"
    print_handoff "  "
  fi
  print_local_hint "$DIR"
  exit 0
fi

# ---- prep — fetch · prod 맞춤만 한 번 (#977) ----
if [ "$MODE" = prep ]; then
  git fetch --quiet --prune origin || die "git fetch 실패 (GitHub 연결 확인)"
  sync_main
  exit 0
fi

# ---- 앱 이슈를 모르고 나란히 열지 않게 (#1201) — 이슈 · 브랜치 · 작업 폴더를 만들기 전에 한 번 멈춘다 ----
#   판정은 issues.sh parallel (읽기만) — 시작점(START_REF)이 품지 않은 진행 중 앱 이슈가 있으면 번호 · 제목을 보이고 종료 4.
#   지나가는 길: --on(시작점이 앞 이슈를 품음) · --parallel(「나란히: #a · #b」 를 댓글에 남김). 검사가 안 되면 막지 않고 한 줄로 알린다.
PNOTE="${START_PARALLEL_NOTE:-}"   # 「작업 시작」 댓글의 「나란히:」 — 여러 건 · epic.sh start 여러 줄은 부모가 한 번 검사하고 이 값으로 넘긴다
PBL="" PNAPP=0 PCLS=()             # 마지막 검사의 진행 중 앞 이슈(「#a · #b」) · 같이 여는 앱 이슈 수 · 항목별 판정(app · tool · unknown)
parallel_gate() {   # parallel_gate <열린 이슈 목록 파일(없으면 빈 값)> <START_OVERLAP 값> <항목: 이슈 번호 또는 body:<파일>…>
  local lf="$1" so="$2" out rc line i args=(parallel --start-ref "$START_REF")
  shift 2
  for ((i=1;i<${#STACKBR[@]};i++)); do args+=(--start-ref "origin/${STACKBR[i]}"); done   # --on 에 선행이 여럿이면 모두 시작점
  [ -z "$ON" ] || args+=(--covered "$ON")
  [ "$PAR" = 0 ] || args+=(--parallel)
  PBL="" PNAPP=0 PCLS=()
  [ -f "$HERE/issues.sh" ] || { echo "주의: scripts/issues.sh 가 없어 나란히 검사를 하지 못함 — 막지 않음"; return 0; }
  out="$(env START_OVERLAP="$so" NO_FETCH=1 ${lf:+OVERLAP_ISSUES="$lf"} bash "$HERE/issues.sh" "${args[@]}" "$@" 2>&1)"; rc=$?
  case "$rc" in
    0) PBL="$(printf '%s\n' "$out" | sed -n 's/^나란히: //p' | head -1)"
       PNAPP="$(printf '%s\n' "$out" | sed -n 's/^앱 이슈: //p' | head -1)"; PNAPP="${PNAPP:-0}"
       while read -r line; do PCLS+=("${line##* }"); done < <(printf '%s\n' "$out" | grep '^항목: ')
       printf '%s\n' "$out" | grep -v -e '^나란히: ' -e '^항목: ' -e '^앱 이슈: ' || true ;;
    4) printf '%s\n' "$out"; exit 4 ;;
    *) echo "주의: 나란히 검사를 하지 못함 — 막지 않음 ($(printf '%s' "$out" | head -1 | cut -c1-200))" ;;
  esac
  return 0
}
note_for() {   # note_for <항목 순번(0부터)> <이슈 번호 목록…(같이 여는 항목 전부)> — 이 항목이 앱일 때만: 진행 중 앞 이슈 + 같이 여는 다른 앱 이슈. AI 도구 이슈 · 판정 못 한 이슈에는 남기지 않음
  local k="$1" j o=() its; shift; its=("$@")
  [ "${PCLS[k]:-}" = app ] || return 0
  [ -z "$PBL" ] || o+=("$PBL")
  for ((j=0;j<${#its[@]};j++)); do [ "$j" = "$k" ] || [ "${PCLS[j]:-}" != app ] || o+=("#${its[j]}"); done
  (IFS='|'; printf '%s' "${o[*]:-}" | sed 's/|/ · /g')
}

# ---- 여러 건 동시 시작 (#382) — fetch · prod 맞춤은 여기서 한 번, 건마다는 이 스크립트를 다시 실행 ----
if [ "$MODE" = batch ]; then
  git fetch --quiet --prune origin || die "git fetch 실패 (GitHub 연결 확인)"
  sync_main
  TMPB="$(mktemp -d)" || die "임시 폴더를 만들지 못했습니다"; trap 'rm -rf "$TMPB"' EXIT
  [ -z "$FROM_ARG" ] || PASS_ARGS+=(--from "$FROM_ARG"); [ "$DRY" = 0 ] || PASS_ARGS+=(--dry-run)
  SECONDS=0; PIDS=()
  GHB=0; [ "$DRY" = 1 ] || { . "$HERE/gh-lib.sh" >/dev/null 2>&1 && gh_need_perm write "이슈 · 브랜치 생성" >/dev/null 2>&1 && GHB=1; }   # 실패하면 건마다 확인 · 안내
  # 겹침 검사가 보는 열린 이슈 목록은 여기서 한 번만 받아 건마다 파일로 넘긴다 (#474)
  if [ "$DRY" = 0 ] && [ -f "$HERE/issues.sh" ]; then
    export OVERLAP_ISSUES="$TMPB/open.tsv"
    OVERLAP_LIST_ONLY=1 START_OVERLAP="$GHB" NO_FETCH=1 bash "$HERE/issues.sh" overlap 0 >/dev/null 2>&1 || :
  fi
  BITEMS=(); for ((i=0;i<${#ARGS[@]};i+=2)); do BITEMS+=("${ARGS[i]}"); done
  parallel_gate "${OVERLAP_ISSUES:-}" "$GHB" "${BITEMS[@]}"   # 앱 이슈 둘 이상 · 진행 중 앱 이슈가 있으면 여기서 멈춤(건마다는 다시 검사하지 않음)
  for ((i=0;i<${#ARGS[@]};i+=2)); do
    START_BATCH=1 START_GH_OK="$GHB" NO_FETCH=1 START_PARALLEL_CHECKED=1 START_PARALLEL_NOTE="$(note_for $((i/2)) "${BITEMS[@]}")" bash "$0" "${ARGS[i]}" "${ARGS[i+1]}" "${PASS_ARGS[@]+"${PASS_ARGS[@]}"}" > "$TMPB/$((i/2)).out" 2>&1 &
    PIDS+=($!)
  done
  SUM=() FAILED=0
  for ((k=0;k<${#PIDS[@]};k++)); do
    wait "${PIDS[k]}"; rc=$?
    n="${ARGS[k*2]}"
    echo "===================== #$n ${ARGS[k*2+1]} ====================="
    cat "$TMPB/$k.out"; echo
    if [ "$rc" = 0 ]; then SUM+=("#$n 성공$([ "$DRY" = 1 ] || printf ' · 첫 지시 파일 %s' "$(winpath "$WTBASE/first-$n.txt")")")
    else FAILED=1; SUM+=("#$n 실패 (종료 코드 $rc) — 위 #$n 출력 참고"); fi
  done
  echo "===================== 결과 (${#PIDS[@]}건 동시 · ${SECONDS}초) ====================="
  printf '%s\n' "${SUM[@]}"
  exit "$FAILED"
fi

# 여러 건 실행 중에는 git 설정 · 작업 폴더를 고치는 구간만 차례로 (config.lock 충돌 방지)
LOCK="$COMMON/start-batch.lock" LOCKED=0
lock() {
  [ "${START_BATCH:-0}" = 1 ] || return 0
  local i; for ((i=0;i<600;i++)); do mkdir "$LOCK" 2>/dev/null && { LOCKED=1; return 0; }; sleep 0.2; done
  die "다른 start.sh 실행을 기다리다 시간 초과 — 실행 중인 것이 없으면 이 폴더를 지우세요: $(winpath "$LOCK")"
}
unlock() { [ "$LOCKED" = 0 ] || { rmdir "$LOCK" 2>/dev/null; LOCKED=0; }; }

[ "${START_BATCH:-0}" = 1 ] || git fetch --quiet --prune origin || die "git fetch 실패 (GitHub 연결 확인)"
export NO_FETCH=1   # 겹침 검사(issues.sh)가 방금 받은 것을 다시 받지 않게 (#474)
git rev-parse --verify --quiet origin/prod >/dev/null || die "origin/prod 를 찾을 수 없습니다"
BASE_SHA="$(git rev-parse --short=9 origin/prod)"
[ "${START_BATCH:-0}" = 1 ] || sync_main
if [ "$WT" = 0 ] && [ -n "$(git status --porcelain --untracked-files=no)" ]; then
  die "이 폴더에 커밋하지 않은 변경이 있습니다 — 작업 폴더(worktree)로 시작하거나 정리 후 다시" 1
fi

# ---- 이어 쌓기 (#1141) — --on 으로 켠 것만. 본문 「선행:」 에 있는 이슈의 브랜치이고, 그 브랜치가 선행 검사(①~③)를 통과해야 시작한다 ----
STACKBR=()
if [ -n "$ON" ]; then
  type stack_allow >/dev/null 2>&1 || . "$HERE/gh-lib.sh" >/dev/null 2>&1 || die "GitHub 준비 실패"
  stack_reset
  PRELIST="$(stack_pre_of "$N")" || die "이슈 #$N 의 본문을 읽지 못했습니다 — 이어 쌓기를 시작하지 않음"
  for q in $ON; do
    [[ "$q" =~ ^[0-9]+$ ]] || die "--on 은 이슈 번호만: $q"
    [ "$q" != "$N" ] || die "--on 에 자기 번호를 적을 수 없습니다"
    case " $(echo $PRELIST) " in *" $q "*) ;; *) die "#$q 는 이슈 #$N 본문 「선행:」 줄에 없습니다 — 먼저 본문에 선행을 적어야 합니다(본문 수정은 원래 세션 · issues.sh scope)" ;; esac
    qb="$(stack_branches_of "$q")"
    case "$qb" in *$'\n'*) die "선행 #$q 의 브랜치가 여럿이라 고를 수 없습니다 — 어느 것인지 정해 주세요: $(printf '%s' "$qb" | tr '\n' ' ')" ;; esac
    qb="${qb#origin/}"
    [ -n "$qb" ] || die "선행 #$q 의 브랜치(origin/issue/$q-…)가 없습니다 — 이미 prod 에 들어갔으면 --on 없이 시작"
    stack_verify "$q" origin/prod "$N" || die "선행 #$q 를 확인하지 못했습니다: $STACK_ERR"
    STACKBR+=("$qb")
  done
  START_REF="origin/${STACKBR[0]}"
  STACKNOTE="이어 쌓기: 선행 $(printf '#%s ' $ON)브랜치 위에서 시작"
fi

PITEM="$N"; [ "$N" != new ] || PITEM="body:$BODY"
if [ "$DRY" = 1 ]; then
  [ "${START_PARALLEL_CHECKED:-0}" = 1 ] || parallel_gate "" 0 "$PITEM"
  [ "${PCLS[0]:-}" != app ] || PNOTE="$PBL"
  [ -z "$PNOTE" ] || echo "[--dry-run] 나란히: $PNOTE (「작업 시작」 댓글에 남김)"
  NN="$([ "$N" = new ] && echo '<번호>' || echo "$N")"
  echo "[--dry-run] 이슈: $([ "$N" = new ] && echo "새로 만듦 「$TITLE」 · 담당 $([ "$ASSIGNEE" = none ] && echo 미지정 || echo "$ASSIGNEE") · 에픽 $([ "$EPIC" = none ] && echo 없음 || echo "#$EPIC${EPICROW:+ ${EPICROW}번 줄}")" || echo "#$N")"
  echo "브랜치: issue/$NN-$SLUG ← $START_REF$([ "$START_REF" = origin/prod ] && echo " @ $BASE_SHA")${STACKNOTE:+ ($STACKNOTE)}"
  [ "$WT" = 1 ] && echo "작업 폴더: $WTBASE/$NN" || echo "작업 폴더: 만들지 않음 (이 폴더에서 브랜치 전환)"
  echo "작업지시서: $WTBASE/handoff-$NN.md"
  exit 0
fi

# shellcheck disable=SC1091
. "$HERE/gh-lib.sh" || die "GitHub 준비 실패"
# 겹침 검사가 보는 열린 이슈 목록(느림 · 약 10초)은 이슈를 만들기 전에 받기 시작해 다른 호출과 겹친다 (#977). 여러 건 부모가 이미 받아 넘겼으면(OVERLAP_ISSUES) 그 사본에 새 이슈 줄만 더한다.
OVF="" OVPID="" OVFLAT=""
trap 'unlock; [ -z "$OVF" ] || rm -f "$OVF"; [ -z "${SIBD:-}" ] || : > "$SIBD/$SIBI.end"' EXIT
if [ -f "$HERE/issues.sh" ]; then
  if [ -z "${OVERLAP_ISSUES:-}" ]; then
    OVF="$(mktemp 2>/dev/null)" && { OVERLAP_LIST_ONLY=1 START_OVERLAP=1 NO_FETCH=1 OVERLAP_ISSUES="$OVF" bash "$HERE/issues.sh" overlap 0 >/dev/null 2>&1 & OVPID=$!; } || OVF=""
  elif [ "$N" = new ] && [ -f "$OVERLAP_ISSUES" ]; then
    OVF="$(mktemp 2>/dev/null)" && cp "$OVERLAP_ISSUES" "$OVF" 2>/dev/null || OVF=""
  fi
fi
# 여러 줄 시작(epic.sh start)의 형제 이슈 — 같이 만드는 이슈끼리도 겹침 검사에 보이게 한다(#977). 전 판처럼 차례로 돌렸을 때와 같게: 앞 순번 형제의 줄만 보인다.
# 부모가 START_SIB_DIR · START_SIB_IDX 를 준다. 이슈를 만들면 <순번>.line 을 남기고, 끝나면(실패 포함) <순번>.end 를 남긴다.
publish_sibling() {   # 새 이슈 줄(번호 TAB 본문)을 형제에게 알린다
  [ -n "$SIBD" ] && [ -n "$OVFLAT" ] || return 0
  printf '%s\t%s\n' "$N" "$OVFLAT" > "$SIBD/$SIBI.line.tmp" && mv -f "$SIBD/$SIBI.line.tmp" "$SIBD/$SIBI.line"
}
wait_siblings() {   # 앞 순번 형제가 이슈를 만들었거나(.line) 끝날 때까지(.end · 최대 2분) 기다려 그 줄을 내 목록 사본에 더한다
  [ -n "$SIBD" ] && [ -n "$OVF" ] || return 0
  local j w
  for ((j=0;j<SIBI;j++)); do
    for ((w=0;w<600;w++)); do [ -e "$SIBD/$j.line" ] || [ -e "$SIBD/$j.end" ] && break; sleep 0.2; done
    [ ! -s "$SIBD/$j.line" ] || cat "$SIBD/$j.line" >> "$OVF"
  done
}
wait_overlap_list() {   # 목록을 기다리고(받는 중이면) 새로 만든 이슈의 줄을 더해 issues.sh overlap 이 쓰게 한다
  [ -n "$OVF" ] || return 0
  [ -z "$OVPID" ] || { wait "$OVPID" 2>/dev/null; OVPID=""; }
  wait_siblings
  [ -z "$OVFLAT" ] || { printf '%s\t%s\n' "$N" "$OVFLAT" >> "$OVF"; OVFLAT=""; }
  export OVERLAP_ISSUES="$OVF"
}
# 권한을 읽었으면 로그인은 된 것 — auth status 는 실패했을 때만 불러 원인을 가른다 (#431) · 여러 건은 부모가 한 번 확인
if [ "${START_BATCH:-0}" != 1 ] || [ "${START_GH_OK:-0}" != 1 ]; then
  if ! PERR="$(gh_need_perm write "이슈 · 브랜치 생성" 2>&1)"; then
    gh_auth_check || exit 2
    printf '%s\n' "$PERR" >&2; exit 2
  fi
fi
GH_OK=1
EPIC_FAIL=""
if [ "${START_PARALLEL_CHECKED:-0}" != 1 ]; then   # 이슈를 만들기 전에 — 열린 이슈 목록은 위에서 받기 시작한 것을 기다려 쓴다(한 번 조회)
  [ -z "$OVPID" ] || { wait "$OVPID" 2>/dev/null; OVPID=""; }
  parallel_gate "${OVERLAP_ISSUES:-$OVF}" 1 "$PITEM"
  [ "${PCLS[0]:-}" != app ] || PNOTE="$PBL"   # 한 건: 진행 중 앞 이슈만(자기 번호 · AI 도구 이슈는 넣지 않음)
fi

# ---- 1. 이슈 ----
if [ "$N" = new ]; then
  AS=()
  if [ "$ASSIGNEE" != none ]; then
    gh_ api "repos/$(gh_repo)/assignees/$ASSIGNEE" >/dev/null 2>&1 \
      || die "「$ASSIGNEE」 은(는) 이 레포 멤버(담당 가능자)가 아닙니다 — 후보: bash scripts/issues.sh members <이름 일부>" 1
    AS=(--assignee "$ASSIGNEE")
  fi
  # 본문 맨 위 「에픽:」 줄 — 파일에 이미 있으면 그대로(위에서 같은 값인지 확인함)
  EBODY="$BODY"
  if ! grep -qE '^에픽:' "$BODY"; then
    EBODY="$(mktemp)" || die "임시 파일을 만들 수 없습니다"
    { if [ "$EPIC" = none ]; then printf '에픽: 없음\n\n'; else printf '에픽: #%s\n\n' "$EPIC"; fi; cat "$BODY"; } > "$EBODY"
  fi
  URL="$(gh_ issue create --title "$TITLE" --body-file "$EBODY" "${AS[@]}")" || { [ "$EBODY" = "$BODY" ] || rm -f "$EBODY"; die "이슈를 만들지 못했습니다"; }
  [ -z "$OVF" ] || OVFLAT="$(tr -d '\r' < "$EBODY" | tr '\t' ' ' | awk 'NR > 1 { printf "\037" } { printf "%s", $0 }')"   # 겹침 검사 목록에 더할 새 이슈 본문 한 줄(줄바꿈 = \037)
  [ "$EBODY" = "$BODY" ] || rm -f "$EBODY"
  N="${URL##*/}"; ITITLE="$TITLE"; echo "이슈 #$N 생성: $TITLE · 담당 $([ "$ASSIGNEE" = none ] && echo 미지정 || echo "$ASSIGNEE") · 에픽 $([ "$EPIC" = none ] && echo 없음 || echo "#$EPIC")"
  publish_sibling
  # 에픽 줄 채우기 — 실패해도 이슈 · 브랜치는 남기고 끝에서 다시 할 명령을 알린다(종료 2)
  if [ "$EPIC" != none ] && [ "$NOLINK" = 1 ]; then echo "에픽 #$EPIC 묶기는 부르는 쪽이 한 번에 합니다(--no-epic-link)"
  elif [ "$EPIC" != none ]; then
    if [ "$ADDROW" = 1 ]; then ELINK=(link "$EPIC" "$N" --add-row "$TITLE | #$FROMISSUE 에서 나온 일" --yes)
    elif [ -n "$EPICROW" ]; then ELINK=(link "$EPIC" "$N" --row "$EPICROW" --yes); else ELINK=(link "$EPIC" "$N" --yes); fi
    if bash "$HERE/epic.sh" "${ELINK[@]}" 2>&1 | sed 's/^/  /'; [ "${PIPESTATUS[0]}" = 0 ]; then echo "에픽 #$EPIC 에 이슈 #$N 을 묶음"
    else EPIC_FAIL="bash scripts/epic.sh $(printf '%q ' "${ELINK[@]}")"; EPIC_FAIL="${EPIC_FAIL% }"; echo "주의: 에픽 #$EPIC 에 묶지 못함 — 이슈 · 브랜치는 그대로 두고 계속합니다(끝에 다시 할 명령)" >&2; fi
  fi
else
  load_issue "$N" || die "이슈 #$N 을 읽지 못했습니다"
  [ "$I_STATE" = OPEN ] || die "이슈 #$N 이 열려 있지 않습니다 ($I_STATE)" 1
  ITITLE="$I_TITLE"; echo "이슈 #$N: $ITITLE"
fi
B="issue/$N-$SLUG"

# ---- 2. 브랜치 · 작업 폴더 ----
# 이미 시작한 이슈면 멈추고 이어서 여는 명령을 알려 준다 (#254 · 종료 코드 1 그대로)
AGAIN="이미 시작한 이슈입니다 — 이어서 새 이슈 세션으로 열려면: bash scripts/start.sh open $N --new (이어서 할 지시만: open $N · 지침 3.16-1)"
[ -z "$(git ls-remote --heads origin "refs/heads/issue/$N-*")" ] || die "원격에 #$N 이슈 브랜치가 이미 있습니다: $(git ls-remote --heads origin "refs/heads/issue/$N-*" | sed 's#.*refs/heads/##' | tr '\n' ' ')
$AGAIN" 1
git rev-parse --verify --quiet "refs/heads/$B" >/dev/null && die "로컬에 $B 브랜치가 이미 있습니다
$AGAIN" 1
if [ "$WT" = 1 ]; then
  DIR="$WTBASE/$N"
  [ ! -e "$DIR" ] || die "작업 폴더가 이미 있습니다: $DIR
$AGAIN" 1
  mkdir -p "$WTBASE" || die "작업 폴더 위치를 만들 수 없습니다: $WTBASE"
  lock
  git worktree add --quiet --no-track -b "$B" "$DIR" "$START_REF" || die "작업 폴더 생성 실패"
  gh_install_commit_hook "$DIR" && echo "서명 줄 거부 훅 설치(이 작업 폴더만)" || echo "주의: 서명 줄 거부 훅을 설치하지 못했습니다 — 커밋에 서명 줄을 넣지 마세요(pr.sh ⑥ 이 막음)" >&2
  gh_install_prepush_hook "$DIR" && echo "push 막기 훅 설치(보호 브랜치 · force · 태그)" || echo "주의: push 막기 훅을 설치하지 못했습니다(이미 다른 pre-push 훅이 있으면 그대로 둠) — 보호 브랜치에 직접 push 하지 마세요" >&2
  gh_wt_base_save "$MAIN" "$WTBASE"
  unlock
else
  DIR="$(git rev-parse --show-toplevel)"
  git switch --quiet --no-track -c "$B" "$START_REF" || die "브랜치 생성 실패"
fi
# 선행이 둘 이상이면 나머지 선행 브랜치를 머지로 받는다 (#1141 · 메시지 「#<번호> 선행 #n 받음」)
for ((i=1;i<${#STACKBR[@]};i++)); do
  qn="${STACKBR[i]#issue/}"; qn="${qn%%-*}"
  git -C "$DIR" merge --no-ff -q -m "#$N 선행 #$qn 받음" "origin/${STACKBR[i]}" || { git -C "$DIR" merge --abort 2>/dev/null; git worktree remove --force "$DIR" 2>/dev/null; git branch -D "$B" >/dev/null 2>&1; die "선행 #$qn 브랜치를 받지 못했습니다(충돌) — 방금 만든 작업 폴더 · 로컬 브랜치 $B 를 치웠고 push 하지 않았습니다. 선행끼리 충돌하면 한 선행만 --on 으로 쌓거나 원래 세션에 알리세요" 1; }
done
# push · 업스트림 설정은 여러 건이어도 차례로(#977 — worktree · git 설정 · push 는 순서대로, GitHub 호출만 동시에)
lock
git -C "$DIR" push --quiet origin "$B" 2>/dev/null || { unlock; die "push 실패: $B"; }
git -C "$DIR" branch --quiet --set-upstream-to="origin/$B" "$B" >/dev/null 2>&1 || echo "주의: 업스트림 설정 실패: $B" >&2
unlock
echo "브랜치 $B ← $START_REF$([ "$START_REF" = origin/prod ] && echo " @ $BASE_SHA")${STACKNOTE:+ ($STACKNOTE)} · push 완료"

# ---- 3. 이슈 댓글 · 보드 ---- 서로 기다릴 필요 없는 GitHub 호출 셋을 동시에 하고, 결과 출력은 원래 순서대로 (#977)
BG="$(mktemp -d)" || die "임시 폴더를 만들 수 없습니다"
( gh_ issue comment "$N" --body "작업 시작 — 브랜치 \`$B\` (origin/prod @ $BASE_SHA${STACKNOTE:+ · $STACKNOTE})${PNOTE:+ · 나란히: $PNOTE}" >/dev/null || echo "주의: 이슈 댓글 실패" >&2 ) > "$BG/c.out" 2> "$BG/c.err" &
# 보드 Status 칸 → In Progress (#642 · 막지 않음 — 권한 없음 · 보드에 없음이면 한 줄 건너뜀)
( [ "$DRY" = 1 ] || gh_board_move "$N" "In Progress" || true ) > "$BG/m.out" 2> "$BG/m.err" &
( [ "$DRY" = 1 ] || gh_board_date "$N" "시작일" || true ) > "$BG/d.out" 2> "$BG/d.err" &   # 보드 시작일 → 오늘 (#809 · 값이 있으면 그대로)
wait_overlap_list   # 겹침 검사가 쓸 열린 이슈 목록 — 위에서 이슈를 만들기 전에 받기 시작했다
wait
for x in c m d; do cat "$BG/$x.out"; cat "$BG/$x.err" >&2; done; rm -rf "$BG"

# ---- 4. 작업지시서 ----
HF="$WTBASE/handoff-$N.md"; mkdir -p "$WTBASE"
resolve_from "$HF"
if [ -e "$HF" ]; then echo "작업지시서가 이미 있어 그대로 둡니다: $(winpath "$HF")"
else write_handoff "작업 시작. 아직 변경 없음."; fi

echo
print_first "$DIR" "$N" "새 이슈 세션에 줄 첫 지시 (#$N):" "아래 작업지시서 원문의 4장 「다음 할 일」을 진행해."
echo "이어서 지시할 때: bash scripts/start.sh open $N (새 세션으로: open $N --new)"
print_local_hint "$DIR"
if [ -n "$EPIC_FAIL" ]; then
  echo "주의: 이슈 #$N 은 만들어졌고 브랜치도 있지만 에픽 #$EPIC 에는 묶이지 않았습니다. 다시 할 명령(같은 명령을 다시 해도 이미 된 것은 그대로):" >&2
  echo "  $EPIC_FAIL" >&2
  exit 2
fi
exit 0
