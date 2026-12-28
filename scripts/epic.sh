#!/usr/bin/env bash
# 에픽 도구 (#724) — 에픽(큰 기능 하나를 설명하는 이슈)을 읽고 · 모으고(이 파일) · 만들고 · 묶고 · 줄을 더한다. 지침 3.1-6.
#   정본은 글이다 — 하위 이슈 본문의 「에픽: #n」 줄과 에픽 본문의 표. 서비스의 하위 이슈 연결 · 보드는 보이기 전용.
#
#   bash scripts/epic.sh list                       열린 에픽과 에픽마다 「남은 일」 줄 수 · 종류 (읽기만)
#   bash scripts/epic.sh show <에픽>                「남은 일」(순번) · 「정해야 할 것」 · 하위 이슈 (읽기만)
#   bash scripts/epic.sh gather <이슈…>             묶을 이슈의 요점을 한 장으로 (읽기만): 제목 · 목적 첫 문단 · 하지 않는 것 ·
#   bash scripts/epic.sh gather --epic <에픽>         결정 · 범위 변경 사유 · 사람이 쓴 댓글 첫 줄 · 운영에 들어간 날 · 본문 · 댓글에 나온 다른 이슈.
#                                                   --epic 은 그 에픽의 하위를 닫힌 것까지. 결정 · 사유는 날짜순 한 표.
#   bash scripts/epic.sh new --title "제목" --body-file <파일> [--yes]
#                                                   틀(.github/ISSUE_TEMPLATE/epic.md)의 절 제목 · 차례가 맞으면 에픽을 만든다(라벨 에픽 · 마일스톤 없음 · 브랜치 없음)
#   bash scripts/epic.sh link <에픽> <이슈…> [--row <순번> | --rows <순번,순번…>] [--yes]
#                                                   이미 있는 이슈를 묶는다 — 하위 본문 맨 위 「에픽: #n」 · 에픽 표의 줄 · 서비스의 하위 이슈 연결.
#                                                   닫힌 이슈는 「끝난 일」에 바로(「운영 반영」 칸 = 닫힌 날 · 다시 열지 않음). --row 는 이슈 하나일 때 「남은 일」의 그 순번 줄에 붙임(닫힌 이슈면 그 줄을 「끝난 일」로 옮김 · 목록에 아직 없는 새 이슈는 단건 조회로 읽음)
#                                                   --rows 는 이슈마다 그 줄 순번을 이슈 순서대로 쉼표로 줌(이슈 수와 같아야 함 · 에픽 본문은 한 번만 고침 — start 여러 줄이 씀 · #977)
#                                                   --add-row "할 일 | 왜" 는 이슈 하나일 때 「남은 일」 끝에 새 줄을 더해 그 이슈를 붙임(start.sh new --from-issue 가 씀)
#   bash scripts/epic.sh start <에픽> <줄 순번> <영문 요약> --assignee <로그인|none> [--body-file <파일>] [--decided] [--session <ID>]
#                                                   에픽 「남은 일」의 그 줄로 하위 이슈를 만들고 작업을 시작한다(안에서 start.sh new 를 부름 · 이슈 제목 = 줄의 「할 일」 글 · 줄의 이슈 칸 · 서비스 연결까지).
#                                                   멈춤(--yes 없음 · 본문 파일이 곧 확인): 본문 파일이 없으면 줄의 두 칸으로 「목적」만 채운 초안을 레포 밖에 만들고 종료 4 ·
#                                                   그 줄에 걸린 「정해야 할 것」이 있으면 이슈를 만들기 전에 보여 주고 종료 4(정해졌으면 --decided) · 초안을 만든 뒤 줄이 바뀌었으면 종료 1 · 이미 번호가 있는 줄이면 종료 1
#                                                   --parallel (#1201): 앱 이슈를 나란히 열기 — 진행 중 앱 이슈가 있거나 앱 줄이 둘 이상이면 start.sh 와 같은 기준으로 만들기 전에 멈춤(종료 4) · 이 옵션이면 지나가고 start.sh 가 댓글에 「나란히:」 를 남김
#   bash scripts/epic.sh start <에픽> <순번> <영문 요약> <본문파일> <순번> <영문 요약> <본문파일> […] --assignee <로그인|none> [--decided] [--session <ID>]
#                                                   여러 줄을 한 번에 시작(#977) — 줄마다 위 검사(이미 이슈 · 정해야 할 것 · 줄 바뀜)를 먼저 하고 통과한 줄만 이슈 만들기(GitHub 호출)를 동시에 · worktree · git 설정 · push 는 차례로.
#                                                   에픽 본문은 마지막에 한 번만 고침(link --rows). 한 줄이 실패해도 나머지는 진행하고 실패한 줄 · 다시 할 명령을 알린다(종료 1 · 묶기 실패는 종료 2). 본문 파일은 줄마다 필요(초안 멈춤은 한 줄일 때만)
#   bash scripts/epic.sh verify <에픽>              에픽 라벨 · 본문을 읽을 수 있는지만 본다(읽기만 · start.sh new --epic 이 이슈를 만들기 전에 씀 — 하위 목록은 읽지 않음)
#   bash scripts/epic.sh add <에픽> --row "할 일 | 왜" --by human [--candidate] [--yes]
#                                                   「남은 일」 끝에 한 줄 + 「경과」 한 줄(--candidate 면 「후보」에). 사람이 말했을 때만 — --by human 이 없으면 멈춘다
#   bash scripts/epic.sh done <이슈> [--on <YYYY-MM-DD>] [--yes]
#                                                   끝난 이슈의 줄을 「남은 일」에서 「끝난 일」로 + 「경과」 한 줄(#725). 끝에 알림 둘 — 체크 안 된 완료 조건 · 닫을 수 있음(사람에게 물을 것).
#                                                   --on 은 「운영 반영」 칸에 쓸 날짜(없으면 오늘 · issues.sh milestone close 가 배포일을 줌)
#                                                   에픽이 없으면 「에픽 없음 — 할 일 없음」(종료 0) · 이미 옮겼으면 바꾸지 않음
#   bash scripts/epic.sh move <이슈> --to <에픽> --by human [--from <옛 에픽>] [--yes]
#                                                   하위 이슈를 다른 에픽으로 — ① 새 표에 줄 ② 하위 본문 ③ 옛 표에서 줄 빼기 ④ 서비스 연결 ⑤ 양쪽 「경과」.
#                                                   사람이 말했을 때만. 중간에 실패하면 줄은 두 곳에 남고 이어서 할 명령(--from)이 나온다
#   bash scripts/epic.sh check [<에픽>]             읽기만 — 하위 본문 「에픽:」 ↔ 표 · 두 표에 같은 이슈 · 닫힌 이슈가 남은 일에 · 「에픽:」 줄 없는 열린 이슈 · 글 ↔ 서비스 연결
#   bash scripts/epic.sh close <에픽> [--as-is] [--yes]
#                                                   릴리스 담당만(종료 3). 남은 일 · 미체크 조건이 있으면 멈춤(--as-is 로 닫음) · 열린 하위가 있으면 닫지 않음. 「경과」 한 줄 + 댓글 + 완료로 닫기
# 쓰는 명령(new · link · add · done · move · close)은 --yes 가 없으면 미리보기만 하고 종료 4 로 끝난다(start 는 본문 파일이 확인 — 위).
#
# 종료 코드: 0 성공 · 1 사용법 · 입력 오류 · 2 GitHub 조회 · 변경 실패 · 3 권한(close) · 4 확인 필요(미리보기만)
# 종류: 일하는 명령
set -uo pipefail
if [ "$(uname -s)" = Linux ] && grep -qi microsoft /proc/version 2>/dev/null && [ "${ALLOW_WSL:-0}" != 1 ]; then
  printf 'ERROR: %s\n' "WSL 에서 실행됐습니다. Git Bash 의 bash 로 실행하세요 (README 「Windows 에서 실행」)" >&2; exit 2
fi
die()  { printf 'ERROR: %s\n' "$1" >&2; exit "${2:-1}"; }
conn() { printf 'ERROR: %s\n' "$1" >&2; exit 2; }
usage() { sed -n '2,40p' "$0" | sed 's/^# \{0,1\}//'; }

CMD="${1:-}"; [ $# -gt 0 ] && shift
case "$CMD" in -h|--help|"") usage; [ -n "$CMD" ]; exit $? ;; list|show|gather|new|link|start|add|done|move|check|close|verify) ;; *) die "알 수 없는 명령: $CMD (-h 로 사용법)" ;; esac
ARGS=() BYEPIC="" TITLE="" BODYF="" ROW="" BY="" CAND=0 YES=0 TO="" FROM="" ASIS=0 ASSIGNEE="" DECIDED=0 ON="" ADDROW="" SESSION="" ROWS="" PAR=0
while [ $# -gt 0 ]; do
  case "$1" in
    --epic) [ $# -ge 2 ] || die "--epic 뒤에 에픽 번호를 적으세요"; BYEPIC="${2#\#}"; shift 2 ;;
    --title) [ $# -ge 2 ] || die "--title 뒤에 제목을 적으세요"; TITLE="$2"; shift 2 ;;
    --body-file) [ $# -ge 2 ] || die "--body-file 뒤에 파일을 적으세요"; BODYF="$2"; shift 2 ;;
    --row) [ $# -ge 2 ] || die "--row 뒤에 값을 적으세요"; ROW="$2"; shift 2 ;;
    --rows) [ $# -ge 2 ] || die "--rows 뒤에 순번(쉼표로 나눔)을 적으세요"; ROWS="$2"; shift 2 ;;
    --by) [ $# -ge 2 ] || die "--by 뒤에 human 을 적으세요"; BY="$2"; shift 2 ;;
    --candidate) CAND=1; shift ;;
    --to) [ $# -ge 2 ] || die "--to 뒤에 에픽 번호를 적으세요"; TO="${2#\#}"; shift 2 ;;
    --from) [ $# -ge 2 ] || die "--from 뒤에 에픽 번호를 적으세요"; FROM="${2#\#}"; shift 2 ;;
    --as-is) ASIS=1; shift ;;
    --assignee) [ $# -ge 2 ] || die "--assignee 뒤에 담당자 로그인(없으면 none)을 적으세요"; ASSIGNEE="${2#@}"; shift 2 ;;
    --decided) DECIDED=1; shift ;;
    --parallel) PAR=1; shift ;;
    --on) [ $# -ge 2 ] || die "--on 뒤에 날짜(YYYY-MM-DD)를 적으세요"; ON="$2"; shift 2 ;;
    --add-row) [ $# -ge 2 ] || die "--add-row 뒤에 \"할 일 | 왜\" 를 적으세요"; ADDROW="$2"; shift 2 ;;
    --session) [ $# -ge 2 ] || die "--session 뒤에 원래 세션 ID 를 적으세요"; SESSION="$2"; shift 2 ;;
    --yes) YES=1; shift ;;
    -*) die "알 수 없는 옵션: $1" ;;
    *) ARGS+=("${1#\#}"); shift ;;
  esac
done
NUMARGS=("${ARGS[@]:-}")
if [ "$CMD" = start ]; then   # start 의 셋째 인자는 영문 요약 · 여러 줄이면 <순번> <요약> <본문파일> 이 이어짐(#977)
  NUMARGS=("${ARGS[0]:-}")
  if [ "${#ARGS[@]}" = 3 ]; then NUMARGS+=("${ARGS[1]}"); else for ((i=1;i<${#ARGS[@]};i+=3)); do NUMARGS+=("${ARGS[i]:-}"); done; fi
fi
for a in "${NUMARGS[@]}" ${BYEPIC:+"$BYEPIC"} ${TO:+"$TO"} ${FROM:+"$FROM"}; do [ -z "$a" ] || [[ "$a" =~ ^[0-9]+$ ]] || die "이슈 번호는 숫자: $a"; done
[ -z "$BYEPIC" ] || [ "$CMD" = gather ] || die "--epic 은 gather 에만 씁니다"
[ -z "$TITLE" ] || [ "$CMD" = new ] || die "--title 은 new 에만 씁니다"
[ -z "$BODYF" ] || [ "$CMD" = new ] || [ "$CMD" = start ] || die "--body-file 은 new · start 에만 씁니다"
[ -z "$ASSIGNEE$SESSION" ] && [ "$DECIDED" = 0 ] || [ "$CMD" = start ] || die "--assignee · --decided · --session 은 start 에만 씁니다"
[ "$PAR" = 0 ] || [ "$CMD" = start ] || die "--parallel 은 start 에만 씁니다"
[ -z "$ROWS" ] || [ "$CMD" = link ] || die "--rows 는 link 에만 씁니다"
[ -z "$ROWS" ] || { [ -z "$ROW$ADDROW" ] && [[ "$ROWS" =~ ^[1-9][0-9]*(,[1-9][0-9]*)*$ ]]; } || die "--rows 는 1 이상의 순번을 쉼표로 적고(예: 1,3) --row · --add-row 와 함께 쓰지 않습니다"
[ -z "$ON" ] || [ "$CMD" = done ] || die "--on 은 done 에만 씁니다"
[ -z "$ON" ] || { [[ "$ON" =~ ^[0-9]{4}-[0-9]{2}-[0-9]{2}$ ]] && date -d "$ON" >/dev/null 2>&1; } || die "--on 은 YYYY-MM-DD 날짜: $ON"
[ -z "$ADDROW" ] || [ "$CMD" = link ] || die "--add-row 는 link 에만 씁니다"
[ -z "$ADDROW" ] || [ -z "$ROW" ] || die "--add-row 와 --row 는 함께 쓰지 않습니다"
[ -z "$ROW" ] || [ "$CMD" = link ] || [ "$CMD" = add ] || die "--row 는 link · add 에만 씁니다"
[ -z "$BY" ] || [ "$CMD" = add ] || [ "$CMD" = move ] || die "--by 는 add · move 에만 씁니다"
[ "$CAND" = 0 ] || [ "$CMD" = add ] || die "--candidate 는 add 에만 씁니다"
[ -z "$TO$FROM" ] || [ "$CMD" = move ] || die "--to · --from 은 move 에만 씁니다"
[ -z "$FROM" ] || [[ "$FROM" =~ ^[0-9]+$ ]] || die "--from 은 에픽 번호(숫자)"
[ "$ASIS" = 0 ] || [ "$CMD" = close ] || die "--as-is 는 close 에만 씁니다"
[ "$YES" = 0 ] || case "$CMD" in new|link|add|done|move|close) ;; *) die "--yes 는 new · link · add · done · move · close 에만 씁니다" ;; esac
case "$CMD" in
  list) [ "${#ARGS[@]}" = 0 ] || die "list 는 인자가 없습니다" ;;
  show) [ "${#ARGS[@]}" = 1 ] || die "show <에픽> 형식으로 적으세요" ;;
  gather) { [ "${#ARGS[@]}" -ge 1 ] || [ -n "$BYEPIC" ]; } && { [ "${#ARGS[@]}" = 0 ] || [ -z "$BYEPIC" ]; } || die "gather <이슈…> 또는 gather --epic <에픽> 형식으로 적으세요" ;;
  new) [ "${#ARGS[@]}" = 0 ] && [ -n "$TITLE" ] && [ -n "$BODYF" ] || die "new --title \"제목\" --body-file <파일> 형식으로 적으세요"
       [ -s "$BODYF" ] || die "본문 파일이 없거나 비어 있습니다: $BODYF" ;;
  link) [ "${#ARGS[@]}" -ge 2 ] || die "link <에픽> <이슈…> [--row <순번>] 형식으로 적으세요"
        [ -z "$ADDROW" ] || { [ "${#ARGS[@]}" = 2 ] && case "$ADDROW" in *"|"*) true ;; *) false ;; esac; } || die "--add-row 는 이슈가 하나일 때 \"할 일 | 왜\" 형식으로 적으세요"
        [ -z "$ROW" ] || { [[ "$ROW" =~ ^[0-9]+$ ]] && [ "$ROW" -ge 1 ] && [ "${#ARGS[@]}" = 2 ]; } || die "--row 는 1 이상의 순번이고 이슈가 하나일 때만 씁니다"
        [ -z "$ROWS" ] || [ "$(printf '%s' "$ROWS" | tr ',' '\n' | grep -c .)" = "$(( ${#ARGS[@]} - 1 ))" ] || die "--rows 의 순번 수가 이슈 수와 다릅니다(이슈 순서대로 하나씩)" ;;
  add) [ "${#ARGS[@]}" = 1 ] && [ -n "$ROW" ] || die "add <에픽> --row \"할 일 | 왜\" --by human 형식으로 적으세요"
       [ "$BY" = human ] || die "add 는 사람이 말했을 때만 합니다 — --by human 이 없으면 멈춥니다(AI 가 필요하다고 본 줄은 --candidate 로 「후보」에 적거나 제안만 한다)"
       case "$ROW" in *"|"*) ;; *) die "--row 는 \"할 일 | 왜\" 처럼 | 로 두 칸을 나눠 적으세요" ;; esac ;;
  done) [ "${#ARGS[@]}" = 1 ] || die "done <이슈> 형식으로 적으세요" ;;
  verify) [ "${#ARGS[@]}" = 1 ] || die "verify <에픽> 형식으로 적으세요" ;;
  start) if [ "${#ARGS[@]}" = 3 ]; then
           [[ "${ARGS[1]}" =~ ^[0-9]+$ ]] && [ "${ARGS[1]}" -ge 1 ] || die "start <에픽> <줄 순번> <영문 요약> --assignee <로그인|none> [--body-file <파일>] 형식으로 적으세요"
           [[ "${ARGS[2]}" =~ ^[a-z0-9][a-z0-9-]*$ ]] || die "영문 요약은 소문자 · 숫자 · - 만 (예: title-limit): ${ARGS[2]}"
         else   # 여러 줄(#977) — 에픽 다음에 <순번> <영문 요약> <본문파일> 이 둘 이상
           { [ "${#ARGS[@]}" -ge 7 ] && [ $(( (${#ARGS[@]} - 1) % 3 )) = 0 ]; } || die "start <에픽> <줄 순번> <영문 요약> --assignee <로그인|none> [--body-file <파일>] 형식으로 적으세요(여러 줄은 <순번> <영문 요약> <본문파일> 을 이어 붙임)"
           [ -z "$BODYF" ] || die "여러 줄 start 에는 --body-file 을 쓰지 않습니다 — 줄마다 <순번> <영문 요약> <본문파일> 로 적으세요"
           for ((i=1;i<${#ARGS[@]};i+=3)); do
             [[ "${ARGS[i]}" =~ ^[0-9]+$ ]] && [ "${ARGS[i]}" -ge 1 ] || die "줄 순번은 1 이상의 숫자: ${ARGS[i]}"
             [[ "${ARGS[i+1]}" =~ ^[a-z0-9][a-z0-9-]*$ ]] || die "영문 요약은 소문자 · 숫자 · - 만 (예: title-limit): ${ARGS[i+1]}"
             [ -s "${ARGS[i+2]}" ] || die "본문 파일이 없거나 비어 있습니다: ${ARGS[i+2]}"
           done
           [ -z "$(for ((i=1;i<${#ARGS[@]};i+=3)); do echo "${ARGS[i]}"; done | sort | uniq -d)" ] || die "같은 줄 순번을 두 번 적었습니다"
         fi
         [ -n "$ASSIGNEE" ] || die "start 에는 --assignee 가 필요합니다 — 담당자를 사람에게 묻고(지침 3.1), 「미지정」이면 --assignee none"
         [ -z "$SESSION" ] || [[ "$SESSION" =~ ^[A-Za-z0-9][A-Za-z0-9._:-]{3,127}$ ]] || die "--session 은 원래 세션 ID(영문 · 숫자 · . _ : - · 4~128자)만: $SESSION"
         [ -z "$BODYF" ] || [ -s "$BODYF" ] || die "본문 파일이 없거나 비어 있습니다: $BODYF" ;;
  move) [ "${#ARGS[@]}" = 1 ] && [ -n "$TO" ] || die "move <이슈> --to <에픽> --by human 형식으로 적으세요"
        [ "$BY" = human ] || die "move 는 사람이 말했을 때만 합니다 — --by human 이 없으면 멈춥니다(AI 는 「이 줄은 저 에픽이 맞아 보인다」고 제안만 한다)" ;;
  check) [ "${#ARGS[@]}" -le 1 ] || die "check [<에픽>] 형식으로 적으세요" ;;
  close) [ "${#ARGS[@]}" = 1 ] || die "close <에픽> 형식으로 적으세요" ;;
esac

git rev-parse --show-toplevel >/dev/null 2>&1 || die "git 레포 안에서 실행하세요"
HERE="$(cd "$(dirname "$0")" && pwd)"
# shellcheck disable=SC1091
. "$HERE/gh-lib.sh" || conn "GitHub 준비 실패"
gh_auth_check || exit 2
REPO="$(gh_repo)" || conn "origin 주소를 읽지 못했습니다"
TMP="$(mktemp -d)" || conn "임시 폴더를 만들 수 없습니다"
trap 'rm -rf "$TMP"' EXIT

# ---- 읽기 도우미 ----
# 모든 이슈 한 번에 (PR 제외) — 번호 \t 상태 \t 닫힌 날 \t 에픽 번호(본문 「에픽: #n」) \t 라벨 \t 제목
ISSUE_TSV_JQ='[.number,.state,((.closed_at//"-")|.[0:10]),(try (((.body // "")|[match("(^|\\n)에픽:[ \\t]*#([0-9]+)").captures[1].string][0]) // "-") catch "-"),((.labels|map(.name)|join(","))|if .=="" then "-" else . end),.title]|@tsv'
# (#1288) 쪽을 나란히 읽고 본문(BODY)도 같은 응답에서 받는다 — 하나라도 못 읽으면 실패(일부만 온 것을 「없음」으로 읽지 않는다)
{ [ "${BASH_VERSINFO[0]}" -gt 4 ] || { [ "${BASH_VERSINFO[0]}" = 4 ] && [ "${BASH_VERSINFO[1]}" -ge 2 ]; }; } || conn "bash 4.2 이상이 필요합니다 (지금 ${BASH_VERSION})"
declare -A BODY=()
all_issues() {
  [ -s "$TMP/all.tsv" ] && return 0
  local out l n item="$ISSUE_TSV_JQ"
  case "$CMD" in list|show|check|gather) item="($ISSUE_TSV_JQ), $BODY_ROW" ;; esac   # 그 밖의 명령은 본문을 쓰지 않음
  out="$(PAR_ERR=1 gh_pages_par "repos/$REPO/issues" all "select(.pull_request|not) | $item")" || return 1
  # 본문은 이번에 쓸 번호만 올린다(닫힌 이슈의 본문은 쌓일수록 늘어남) — 열린 에픽 · 인자로 받은 번호 · gather --epic 의 하위. 본문 줄은 그 이슈 줄 뒤에 온다
  : > "$TMP/all.tsv"; : > "$TMP/all.bodies"
  printf '%s\n' "$out" | awk -F'\t' -v args=" ${ARGS[*]:-} " -v by="$BYEPIC" -v all="$TMP/all.tsv" -v bod="$TMP/all.bodies" '
    { sub(/\r$/, "") }
    /^B\t/ { if ($2 in w) print substr($0, 3) > bod; next }
    $0 != "" { print > all; if (($2 == "open" && index("," $5 ",", ",에픽,")) || index(args, " " $1 " ") || (by != "" && $4 == by)) w[$1] = 1 }' || return 1
  while IFS= read -r l; do n="${l%%$'\t'*}"; [ -z "$n" ] || BODY[$n]="${l#*$'\t'}"; done < "$TMP/all.bodies"
}
# 목록에 아직 안 잡힌 이슈(만든 직후 — #780) — 단건 조회로 같은 모양의 줄을 all.tsv 에 붙인다. 0 붙임 · 1 못 읽음(또는 PR)
issue_row_direct() {   # issue_row_direct <번호> — 0 읽음 · 1 없음(404 · PR · 빈 답) · 2 읽지 못함(연결 · 권한 등 — 없다고 단정하지 않음 · #977)
  local t err rc; err="$(mktemp 2>/dev/null)" || return 2
  t="$(gh_ api "repos/$REPO/issues/$1" --jq "select(.pull_request|not) | $ISSUE_TSV_JQ" 2>"$err" | tr -d '\r')"; rc=$?
  if [ "$rc" != 0 ]; then
    if grep -qE 'HTTP 404|Not Found' "$err"; then rm -f "$err"; return 1; fi
    IERR="$(head -1 "$err" | cut -c1-160)"; rm -f "$err"; return 2
  fi
  rm -f "$err"
  [ -n "$t" ] || return 1
  printf '%s\n' "$t" >> "$TMP/all.tsv"
}
# 이슈 본문 → $TMP/body.<n>
#   읽기 명령(list · show · check · gather)은 목록에서 받은 본문을 쓴다 · 본문을 고치는 명령은 늘 지금 본문을 따로 읽는다(#1288)
read_body() {
  [ -f "$TMP/body.$1" ] && return 0
  local t
  case "$CMD" in list|show|check|gather)
    if [ -n "${BODY[$1]+x}" ]; then
      t="${BODY[$1]//$'\x1f'/$'\n'}"; while [[ "$t" == *$'\n' ]]; do t="${t%$'\n'}"; done
      printf '%s\n' "$t" > "$TMP/body.$1"; return 0
    fi ;;
  esac
  t="$(gh_ api "repos/$REPO/issues/$1" --jq '.body // ""' 2>/dev/null)" || return 1; printf '%s\n' "$t" | tr -d '\r' > "$TMP/body.$1"
}
IROW="" IERR=""
issue_row_of() {   # issue_row_of <번호> → IROW (없으면 빈 글 · 읽지 못하면 종료 2) — 하위 셸에서 부르지 않는다
  IROW="$(awk -F'\t' -v n="$1" '$1==n' "$TMP/all.tsv" 2>/dev/null | tail -1)"
  [ -z "$IROW" ] || return 0
  issue_row_direct "$1"; local rc=$?
  [ "$rc" != 2 ] || conn "#$1 을 읽지 못했습니다(연결 · 권한 오류 — 없는 이슈인지는 알 수 없음)${IERR:+: $IERR}"
  [ "$rc" != 0 ] || IROW="$(awk -F'\t' -v n="$1" '$1==n' "$TMP/all.tsv" | tail -1)"
  return 0
}
# 에픽 본문 읽기 · 에픽 라벨 확인 — start · link · verify 는 이슈 전체 목록 대신 그 에픽 하나만 읽는다(#977)
read_epic() {
  local row
  case "$CMD" in
    start|link|verify) issue_row_of "$1"; row="$IROW" ;;
    *) all_issues || conn "이슈 목록을 읽지 못했습니다"; row="$(awk -F'\t' -v n="$1" '$1==n' "$TMP/all.tsv")" ;;
  esac
  [ -n "$row" ] || die "#$1 이슈가 없습니다"
  case ",$(printf '%s' "$row" | cut -f5)," in *,에픽,*) ;; *) die "#$1 은 에픽(라벨 「에픽」)이 아닙니다" ;; esac
  read_body "$1" || conn "#$1 본문을 읽지 못했습니다"
}
# sec <본문파일> <절 이름 앞부분> — 그 「## 」 절의 줄들(제목 줄 제외)
sec() { awk -v h="## $2" '/^## / { on = (index($0, h) == 1); next } on' "$1"; }
# 남은 일 표의 줄들 (머리 · 구분선 제외)
remain_rows() { sec "$1" "남은 일" | awk '/^\|/ { n++; if (n > 2) print }'; }
# 정해야 할 것 목록 — 「남은 일」 안의 「정해야 할 것 · 정하지 않은 것」 표시 줄 아래 「- 」 줄
undecided() { sec "$1" "남은 일" | awk '/정해야 할 것|정하지 않은 것/ { on = 1; next } on && /^[[:space:]]*[-*] / { print }'; }
cdt() { [ "$1" = - ] || printf " %s" "$1"; }
kind_of() { sed -n 's/^종류:[[:space:]]*//p' "$1" | head -1; }
# 표 칸 — cell <줄> <번호(1부터)>
cell() { printf '%s' "$1" | awk -F'|' -v c="$(($2 + 1))" '{ x = $c; gsub(/^[ \t]+|[ \t]+$/, "", x); print x }'; }

children_of() { awk -F'\t' -v e="$1" '$4==e' "$TMP/all.tsv"; }   # 번호 \t 상태 \t 닫힌 날 \t 에픽 \t 라벨 \t 제목

do_list() {
  all_issues || conn "이슈 목록을 읽지 못했습니다"
  local n st cd ep lb ti body cnt any=0
  while IFS=$'\t' read -r n st cd ep lb ti; do
    [ "$st" = open ] || continue
    case ",$lb," in *,에픽,*) ;; *) continue ;; esac
    any=1
    read_body "$n" || { printf '#%s %s — 본문을 읽지 못함\n' "$n" "$ti"; continue; }
    cnt="$(remain_rows "$TMP/body.$n" | grep -c .)"
    printf '#%s [%s] 남은 일 %s줄 · 하위 %s건 — %s\n' "$n" "$(kind_of "$TMP/body.$n")" "$cnt" "$(children_of "$n" | grep -c .)" "$ti"
  done < "$TMP/all.tsv"
  [ "$any" = 1 ] || echo "열린 에픽이 없습니다"
}

do_show() {
  local e="${ARGS[0]}"; read_epic "$e"
  local b="$TMP/body.$e" title; title="$(awk -F'\t' -v n="$e" '$1==n {print $6}' "$TMP/all.tsv")"
  printf '# 에픽 #%s — %s\n종류: %s\n\n[남은 일]\n' "$e" "$title" "$(kind_of "$b")"
  local i=0 line rows; rows="$(remain_rows "$b")"
  if [ -z "$rows" ]; then echo "  (없음)"; else
    while IFS= read -r line; do i=$((i+1)); printf '  %s. %s | %s | 지금: %s | 이슈: %s\n' "$i" "$(cell "$line" 1)" "$(cell "$line" 2)" "$(cell "$line" 3)" "$(cell "$line" 4)"; done <<< "$rows"
  fi
  local u; u="$(undecided "$b")"
  if [ -n "$u" ]; then printf '\n[정해야 할 것]\n%s\n' "$u"; fi
  printf '\n[하위 이슈 — 하위 본문의 「에픽: #%s」 줄]\n' "$e"
  local ch; ch="$(children_of "$e")"
  if [ -z "$ch" ]; then echo "  (없음)"; else
    while IFS=$'\t' read -r n st cd ep lb ti; do printf '  #%s %s%s — %s\n' "$n" "$([ "$st" = open ] && echo 열림 || echo 닫힘)" "$(cdt "$cd")" "$ti"; done <<< "$ch"
  fi
}

# ---- gather ----
# 스크립트가 남기는 진행 댓글 머리말(progress_comment)은 gh-lib.sh 에 있다 — 새 댓글 알림(#727)과 같은 목록
# 목적 첫 문단 (한 줄로)
first_para() { { sec "$1" "목적"; sec "$1" "개요"; } | awk 'NF { p = p (p ? " " : "") $0; next } p { exit } END { print p }' | cut -c1-300; }
# 절의 앞 몇 줄
sec_head() { sec "$1" "$2" | awk -v m="$3" 'NF { print; if (++n >= m) exit }' | cut -c1-200; }

gather_one() {   # gather_one <번호> → $TMP/g.<번호>.head · $TMP/rows (결정 · 사유 줄 추가) · $TMP/refs (나온 번호)
  local n="$1" row st cd ti
  row="$(awk -F'\t' -v n="$n" '$1==n' "$TMP/all.tsv")"
  if [ -z "$row" ] || ! read_body "$n" || ! gh_ api "repos/$REPO/issues/$n/comments?per_page=100" --paginate --jq '.[] | [.created_at[0:10], (.body|@base64)] | @tsv' > "$TMP/c.$n" 2>/dev/null; then
    echo "$n" >> "$TMP/unread"; return 0
  fi
  st="$(printf '%s' "$row" | cut -f2)"; cd="$(printf '%s' "$row" | cut -f3)"; ti="$(printf '%s' "$row" | cut -f6)"
  local b="$TMP/body.$n" prod="" human=""
  local d enc txt first raw why
  {
    printf '## #%s %s — %s%s\n' "$n" "$ti" "$([ "$st" = open ] && echo 열림 || echo 닫힘)" "$(cdt "$cd")"
    printf -- '- 목적: %s\n' "$(first_para "$b")"
    local nots; nots="$(sec_head "$b" "하지 않는 것" 4)"
    [ -z "$nots" ] || printf '%s\n' "- 하지 않는 것:" "$(printf '%s\n' "$nots" | sed 's/^/    /')"
  } > "$TMP/g.$n"
  while IFS=$'\t' read -r d enc; do
    [ -n "$d" ] || continue
    txt="$(printf '%s' "$enc" | base64 -d 2>/dev/null | tr -d '\r')"; raw="$(printf '%s\n' "$txt" | awk 'NF { print; exit }')"; first="$(printf '%s\n' "$txt" | awk 'NF { print; exit }' | sed 's/^[#> ]*//' | cut -c1-200)"
    printf '%s\n' "$txt" | grep -oE '#[0-9]+' >> "$TMP/refs.raw" 2>/dev/null || true
    if grep -qE '^#[0-9]+ → prod 머지|^prod 반영 완료|^운영 반영 완료' <<< "$raw"; then [ -n "$prod" ] || prod="$d"; fi
    if progress_comment "$txt"; then continue; fi
    case "$first" in
      "원래 세션 결정 ("*) printf '%s\t#%s\t결정\t%s\n' "$d" "$n" "$(printf '%s\n' "$txt" | tr '\n' ' ' | sed 's/^원래 세션 결정 ([^)]*): *//' | cut -c1-200)" >> "$TMP/rows" ;;
      [0-9][0-9][0-9][0-9]-[0-9][0-9]-[0-9][0-9]" 범위 변경") why="$(printf '%s\n' "$txt" | sed -n 's/^- 사유: *//p' | head -1 | cut -c1-200)"
        [ -n "$why" ] || why="(사유 줄 없음 · $(printf '%s\n' "$txt" | sed -n 's/^- 바뀐 절: *//p' | head -1 | cut -c1-80))"
        printf '%s\t#%s\t범위 변경\t%s\n' "$d" "$n" "$why" >> "$TMP/rows" ;;
      *) human="$human"$'\n'"$(printf '    - %s %s' "$d" "$first")" ;;
    esac
  done < "$TMP/c.$n"
  { printf '%s\n' "- 운영에 들어간 날: ${prod:-(댓글에서 못 찾음)}"
    if [ -n "$human" ]; then echo "- 사람이 쓴 댓글 첫 줄:"; printf '%s\n' "$human" | sed '/^$/d'; fi; } >> "$TMP/g.$n"
  printf '%s\n' "$(printf '%s' "$b" | grep -oE '#[0-9]+')" >> "$TMP/refs.raw" 2>/dev/null || true
}

do_gather() {
  all_issues || conn "이슈 목록을 읽지 못했습니다"
  local list=() n
  if [ -n "$BYEPIC" ]; then
    read_epic "$BYEPIC"
    while IFS=$'\t' read -r n _; do [ -n "$n" ] && list+=("$n"); done < <(children_of "$BYEPIC" | sort -n)
    [ "${#list[@]}" -gt 0 ] || { echo "에픽 #$BYEPIC 의 하위 이슈가 없습니다"; return 0; }
  else list=("${ARGS[@]}"); fi
  : > "$TMP/rows"; : > "$TMP/refs.raw"; : > "$TMP/unread"
  for n in "${list[@]}"; do gather_one "$n"; done
  for n in "${list[@]}"; do [ -s "$TMP/g.$n" ] && { cat "$TMP/g.$n"; echo; }; done
  if [ -s "$TMP/rows" ]; then
    echo "## 결정 · 사유 (날짜순)"; echo "| 날짜 | 이슈 | 종류 | 내용 |"; echo "|---|---|---|---|"
    sort -s -t$'\t' -k1,1 "$TMP/rows" | awk -F'\t' '{ printf "| %s | %s | %s | %s |\n", $1, $2, $3, $4 }'; echo
  fi
  # 본문 · 댓글에 나온 다른 이슈 — 묶는 이슈 · 자기 에픽은 뺀다
  local r st ti mine=" ${list[*]} ${BYEPIC} " seen=""
  while read -r r; do
    r="${r#\#}"; [ -n "$r" ] || continue; case "$mine$seen" in *" $r "*) continue ;; esac; seen="$seen $r "
    st="$(awk -F'\t' -v n="$r" '$1==n {print $2}' "$TMP/all.tsv")"; ti="$(awk -F'\t' -v n="$r" '$1==n {print $6}' "$TMP/all.tsv")"
    [ -n "$st" ] || continue   # 이슈가 아니면(PR 번호 등) 뺀다
    printf '%s\n' "- #$r — $([ "$st" = open ] && echo 열림 || echo 닫힘) · $ti"
  done < <(sort -u "$TMP/refs.raw" | tr -d ' ' | sort -t'#' -k2,2n) > "$TMP/refs.out"
  if [ -s "$TMP/refs.out" ]; then echo "## 본문 · 댓글에 나온 다른 이슈"; cat "$TMP/refs.out"; echo; fi
  if [ -s "$TMP/unread" ]; then echo "읽지 못함: $(sed 's/^/#/' "$TMP/unread" | tr '\n' ' ')"; fi
}

# ---- 쓰기: 본문 편집 (awk) ----
# epic_edit <동작> <절 앞부분> <입력파일> <출력파일> [값…] — 본문을 읽어 고친 본문을 출력파일에. 종료 코드: 0 고침 · 3 그 절에 표(또는 목록 자리)가 없어 지나감 · 4 절이 없음 · 5 순번이 없음
#   row_add   <절> 표의 끝에 줄 하나(값1 = 줄 전체)        make_table <절> 표가 없는 절에 머리 · 구분선 · 줄(값1 머리 · 값2 줄) — 「없음」 안내 줄은 지움
#   row_del   <절> 표의 데이터 줄 중 값1 과 글자 그대로 같은 첫 줄을 지움(없으면 5)
#   row_cell  <절> n 번째 줄의 c 번째 칸(값1 n · 값2 c · 값3 내용 — 비었으면 바꾸고 아니면 쉼표로 덧붙임)
#   bullet_add <절> 목록 끝에 줄 하나(절이 표면 지나감 · 값1 = 줄 전체)
epic_edit() {
  EP_V1="${5:-}" EP_V2="${6:-}" EP_V3="${7:-}" awk -v op="$1" -v sec="$2" '
    function trim(x) { gsub(/^[ \t]+|[ \t]+$/, "", x); return x }
    BEGIN { v1 = ENVIRON["EP_V1"]; v2 = ENVIRON["EP_V2"]; v3 = ENVIRON["EP_V3"] }
    { L[NR] = $0 }
    END {
      n = NR; s = 0
      for (i = 1; i <= n; i++) if (L[i] ~ /^## / && index(L[i], "## " sec) == 1) { s = i; break }
      if (!s) exit 4
      e = n + 1; for (i = s + 1; i <= n; i++) if (L[i] ~ /^## /) { e = i; break }
      ts = 0; te = 0
      for (i = s + 1; i < e; i++) if (L[i] ~ /^\|/) { ts = i; break }
      if (ts) { te = ts; while (te + 1 < e && L[te + 1] ~ /^\|/) te++ }
      ins = 0; rm_from = 0
      if (op == "row_add") { if (!ts) exit 3; ins = te; txt = v1 }
      else if (op == "row_del") { if (!ts) exit 3; fd = 0; for (i = ts + 2; i <= te; i++) if (L[i] == v1) { L[i] = "\001"; fd = 1; break } if (!fd) exit 5 }
      else if (op == "make_table") { if (ts) exit 3; for (i = s + 1; i < e; i++) if (L[i] ~ /^(아직 없다|지금 없음|없음)[.]?$/) L[i] = "\001" }
      else if (op == "row_cell") {
        if (!ts) exit 3; r = ts + 1 + v1; if (r > te) exit 5
        m = split(L[r], f, "|"); c = v2 + 1; if (c >= m) exit 5
        cur = trim(f[c]); if (cur == "" || cur == "—" || cur == "-") nv = v3; else if (index(cur, v3) == 0) nv = cur ", " v3; else nv = cur
        f[c] = " " nv " "; out = ""; for (k = 2; k < m; k++) out = out "|" f[k]; L[r] = out "|"; ins = 0
      }
      else if (op == "bullet_add") {
        if (ts) exit 3
        last = 0; for (i = s + 1; i < e; i++) if (L[i] ~ /[^ \t]/ && L[i] !~ /^(아직 없다|지금 없음|없음)[.]?$/) last = i
        # 안내용 「없음」 줄은 지운다
        for (i = s + 1; i < e; i++) if (L[i] ~ /^(아직 없다|지금 없음|없음)[.]?$/) L[i] = "\001"
        ins = last ? last : s; first = last ? 0 : 1; txt = v1
      }
      for (i = 1; i <= n; i++) {
        if (L[i] == "\001") continue
        print L[i]
        if (op == "make_table" && i == s) {   # 제목 줄 바로 뒤
          print ""; print v1; k = split(v1, h, "|"); sep = "|"; for (q = 2; q < k; q++) sep = sep "---|"; print sep; print v2
          # 표 뒤에 이어질 본문 앞에 빈 줄 하나
          print ""
        }
        if (i == ins && (op == "row_add" || op == "bullet_add")) { if (op == "bullet_add" && first) print ""; print txt }
      }
    }' "$3" > "$4"
}
# 표의 머리 줄 (절의 첫 표)
table_header() { sec "$1" "$2" | awk '/^\|/ { print; exit }'; }
ncols() { printf '%s' "$1" | awk -F'|' '{ print NF - 2 }'; }
today() { kst_date +%F; }
opday() { printf '%s' "${ON:-$(today)}"; }   # 「운영 반영」 칸에 쓸 날짜 (--on)
edit_issue() { gh_ issue edit "$1" --body-file "$2" >/dev/null || return 1; }

# 에픽 번호 확인 — 열린 에픽이어야 한다 (read_epic 이 에픽 라벨 · 본문을 읽음)
need_open_epic() {
  read_epic "$1"
  [ "$(awk -F'\t' -v n="$1" '$1==n {print $2}' "$TMP/all.tsv")" = open ] || die "#$1 은 닫힌 에픽입니다"
}
show_diff() { diff -u "$1" "$2" | sed '1,2d' | grep -E '^[+-]' | cut -c1-200 | sed 's/^/    /'; }

# ---- new ----
epic_check_body() {   # epic_check_body <파일> — 틀(.github/ISSUE_TEMPLATE/epic.md)의 첫 줄 · 절 제목 · 차례 확인. 어긋난 곳을 모두 출력하고 어긋나면 1
  awk '
    BEGIN { split("개요|배경|동작 방식|남은 일|후보|끝난 일|주요 결정|경과|어떻게 만들었나|완료 조건", N, "|"); for (i = 1; i <= 10; i++) idx[N[i]] = i
            req["개요"] = req["배경"] = req["동작 방식"] = req["남은 일"] = req["끝난 일"] = req["주요 결정"] = req["경과"] = req["어떻게 만들었나"] = req["완료 조건"] = 1; last = 0; bad = 0 }
    { sub(/\r$/, "") }
    /^```/ { fence = !fence }
    !seen && NF { seen = 1; if ($0 !~ /^종류: (끝이 있는 기능|계속 가는 묶음)[ \t]*$/) { print "첫 줄이 「종류: 끝이 있는 기능」 또는 「종류: 계속 가는 묶음」이 아님: " $0; bad = 1 } }
    !fence && /^에픽:[ \t]*#/ { print "에픽 본문에 「에픽: #n」 줄이 있음 — 에픽 아래 에픽은 두지 않는다(층은 하나)"; bad = 1 }
    !fence && /^## / { h = substr($0, 4); sub(/[ \t]+$/, "", h); name = ""
      for (i = 1; i <= 10; i++) if (h == N[i] || index(h, N[i] " ") == 1) { name = N[i]; break }
      if (name == "") { print "틀에 없는 절 제목: ## " h; bad = 1; next }
      if (got[name]) { print "절이 두 번 나옴: " name; bad = 1; next }
      got[name] = 1
      if (idx[name] < last) { print "절 차례가 틀과 다름: 「" name "」 이(가) 「" N[last] "」 뒤에 있음"; bad = 1 } else last = idx[name] }
    END { if (!seen) { print "본문이 비어 있음"; bad = 1 }
          for (r in req) if (!got[r]) { print "빠진 절: " r; bad = 1 }
          exit bad }' "$1" | sort
  [ "${PIPESTATUS[0]}" = 0 ]
}
do_new() {
  local msg
  if ! msg="$(epic_check_body "$BODYF")"; then
    printf '틀(.github/ISSUE_TEMPLATE/epic.md)과 다름 — 에픽을 만들지 않음:\n%s\n' "$(printf '%s\n' "$msg" | sed 's/^/  - /')" >&2; exit 1
  fi
  echo "[에픽 만들기 미리보기] 제목: $TITLE · 라벨 에픽 · 마일스톤 없음 · 브랜치 없음 · 본문 $(wc -l < "$BODYF" | tr -d ' ')줄(틀과 절 제목 · 차례 일치)"
  if [ "$YES" = 0 ]; then echo "확인 뒤 같은 명령에 --yes 를 붙여 실행"; exit 4; fi
  local url; url="$(gh_ issue create --title "$TITLE" --body-file "$BODYF" --label 에픽)" || conn "에픽을 만들지 못했습니다"
  echo "에픽 만듦: $url"
  gh_board_add "${url##*/}" || true   # 진척 보드에 넣기 (#815 · 막지 않음 — 보드 없음 · 권한 없음 · 「안 씀」이면 한 줄 건너뜀)
}

# ---- link ----
do_link() {
  local e="${ARGS[0]}" kids=("${ARGS[@]:1}") k row st cd ti ep lb ki=0 rowsarr=()
  need_open_epic "$e"
  [ -z "$ROWS" ] || IFS=',' read -r -a rowsarr <<< "$ROWS"
  # 이슈가 여럿이면 각 이슈의 줄 · 본문을 동시에 읽어 둔다(#977 · 읽기만 — 글 바꾸기는 아래에서 차례로)
  if [ "${#kids[@]}" -gt 1 ]; then
    for k in "${kids[@]}"; do
      ( t="$(gh_ api "repos/$REPO/issues/$k" --jq "select(.pull_request|not) | $ISSUE_TSV_JQ" 2>/dev/null | tr -d '\r')" && [ -n "$t" ] && printf '%s\n' "$t" > "$TMP/pre.row.$k"; read_body "$k" || true ) 2>/dev/null &
    done
    wait
    for k in "${kids[@]}"; do [ ! -s "$TMP/pre.row.$k" ] || { [ -n "$(awk -F'\t' -v n="$k" '$1==n' "$TMP/all.tsv" 2>/dev/null)" ] || cat "$TMP/pre.row.$k" >> "$TMP/all.tsv"; }; done
  fi
  local nb="$TMP/nb"; cp "$TMP/body.$e" "$nb"
  local seen=" " notes=() skiplines=() plan=() applied=()
  for k in "${kids[@]}"; do
    [ -z "$ROWS" ] || ROW="${rowsarr[ki]}"; ki=$((ki+1))
    case "$seen" in *" $k "*) die "#$k 이(가) 두 번 적혔습니다" ;; esac; seen="$seen$k "
    [ "$k" != "$e" ] || die "에픽 #$e 자신을 묶을 수 없습니다"
    issue_row_of "$k"; row="$IROW"
    [ -n "$row" ] || die "#$k 이슈가 없습니다"
    IFS=$'\t' read -r _ st cd ep lb ti <<< "$row"
    case ",$lb," in *,에픽,*) die "#$k 는 에픽입니다 — 에픽을 다른 에픽에 묶을 수 없습니다(층은 하나)" ;; esac
    if [ "$ep" != "-" ] && [ "$ep" != "$e" ]; then die "#$k 는 에픽 #$ep 에 있음 — 다른 에픽으로 옮기는 일은 이 명령이 아닙니다"; fi
    [ -z "$ROWS" ] || [ "$st" != closed ] || die "--rows 는 열린 이슈에만 씁니다(닫힌 이슈는 한 건씩 --row — 줄을 옮기면 뒤 줄 순번이 밀림)"
    read_body "$k" || conn "#$k 본문을 읽지 못했습니다"
    # 1) 하위 본문 맨 위 「에픽: #e」
    if [ "$ep" = "$e" ]; then plan+=("#$k 본문에 이미 「에픽: #$e」 있음 — 본문은 그대로"); else
      { printf '에픽: #%s\n\n' "$e"; cat "$TMP/body.$k"; } > "$TMP/cb.$k"; applied+=("$k"); plan+=("#$k 본문 맨 위에 「에픽: #$e」 줄을 더함")
    fi
    # 2) 에픽 표의 줄
    local sectxt; sectxt="$(sec "$nb" "끝난 일")"
    # 이미 에픽 표(남은 일 · 끝난 일)에 있는 이슈면 「채우기 · 다시 묶기」 — 글만 보고 판정(#725 · 서비스는 보이기 전용)
    local intable=0 remtxt; remtxt="$(sec "$nb" "남은 일" | awk '/^\|/ { n++; if (n > 2) print }')"
    if grep -qE "#$k([^0-9]|\$)" <<< "$remtxt$sectxt"; then intable=1; fi
    if [ "$st" = closed ]; then
      # --row 로 「남은 일」 줄을 가리켰으면 그 줄을 「끝난 일」로 옮긴다(글은 그 줄 그대로 · #780) — 줄이 없으면 아무것도 바꾸기 전에 멈춤
      local rrow="" rfeat="$ti" rkeep=0
      if [ -n "$ROW" ]; then
        rrow="$(remain_rows "$nb" | sed -n "${ROW}p")"
        [ -n "$rrow" ] || die "「남은 일」에 ${ROW}번 줄이 없습니다 — show $e 로 순번을 확인하세요"
        rfeat="$(cell "$rrow" 1)"
        if [ -n "$(cell "$rrow" 4 | grep -oE '#[0-9]+' | grep -vxF "#$k" || true)" ]; then rkeep=1; fi
      fi
      if grep -qE "#$k([^0-9]|\$)" <<< "$sectxt"; then plan+=("#$k 는 「끝난 일」에 이미 있음 — 표는 그대로")
      elif [ -z "$(awk '/^## 끝난 일/ { f = 1 } f { print; exit }' "$nb")" ]; then plan+=("⚠ 에픽에 「끝난 일」 절이 없어 표를 건드리지 않음"); rkeep=1
      else
        local hd cols cells hdr
        hd="$(table_header "$nb" "끝난 일")"
        if [ -z "$hd" ]; then hdr='| 기능 | 어디서 보이나 | 이슈 | 운영 반영 |'; cols=4; else hdr="$hd"; cols="$(ncols "$hd")"; fi
        local r="| $rfeat | — | #$k |" c
        for ((c = 4; c <= cols; c++)); do
          if printf '%s' "$hdr" | awk -F'|' -v c="$((c+1))" '{ x = $c; exit !(x ~ /운영 반영/) }'; then r="$r ${cd/#-/—} |"; else r="$r — |"; fi
        done
        if [ -z "$hd" ]; then epic_edit make_table "끝난 일" "$nb" "$nb.n" "$hdr" "$r"; else epic_edit row_add "끝난 일" "$nb" "$nb.n" "$r"; fi
        mv "$nb.n" "$nb"; plan+=("#$k 닫힌 이슈 — 「끝난 일」에 줄을 더함(운영 반영 칸은 닫힌 날 ${cd/#-/없음})")
      fi
      if [ -n "$rrow" ]; then
        if [ "$rkeep" = 1 ]; then plan+=("⚠ 「남은 일」 ${ROW}번 줄은 그대로 둠 — 줄의 이슈 칸에 다른 이슈가 있거나 「끝난 일」 절이 없음")
        else epic_edit row_del "남은 일" "$nb" "$nb.n" "$rrow" || { rm -f "$nb.n"; die "「남은 일」 ${ROW}번 줄을 빼지 못했습니다"; }
          mv "$nb.n" "$nb"; plan+=("#$k 「남은 일」 ${ROW}번 줄을 「끝난 일」로 옮김: $rfeat")
        fi
      fi
    else
      local rows; rows="$(sec "$nb" "남은 일" | awk '/^\|/ { n++; if (n > 2) print }')"
      if [ -n "$ADDROW" ]; then
        local aw ay ahd acols ar ac
        aw="$(printf '%s' "${ADDROW%%|*}" | sed 's/^[[:space:]]*//; s/[[:space:]]*$//')"; ay="$(printf '%s' "${ADDROW#*|}" | sed 's/^[[:space:]]*//; s/[[:space:]]*$//')"
        [ -n "$aw" ] && [ -n "$ay" ] || die "--add-row 의 할 일 · 왜 가 비었습니다"
        if [ "$intable" = 1 ]; then plan+=("#$k 는 에픽 표에 이미 있음 — 줄을 더하지 않음")
        else
          ahd="$(table_header "$nb" "남은 일")"
          if [ -z "$ahd" ]; then ar="| $aw | $ay | 시작 전 | #$k |"; epic_edit make_table "남은 일" "$nb" "$nb.n" "| 할 일 | 왜 | 지금 | 이슈 |" "$ar" || die "에픽 #$e 에 「남은 일」 절이 없습니다"
          else
            acols="$(ncols "$ahd")"; [ "$acols" -ge 4 ] || die "「남은 일」 표가 네 칸보다 적어 이슈 칸에 넣지 못합니다"
            ar="| $aw | $ay | 시작 전 | #$k |"; for ((ac = 5; ac <= acols; ac++)); do ar="$ar — |"; done
            epic_edit row_add "남은 일" "$nb" "$nb.n" "$ar" || die "「남은 일」 표에 줄을 더하지 못했습니다"
          fi
          mv "$nb.n" "$nb"; plan+=("#$k 「남은 일」 끝에 새 줄을 더함: $aw")
        fi
      elif [ -n "$ROW" ]; then
        if epic_edit row_cell "남은 일" "$nb" "$nb.n" "$ROW" 4 "#$k"; then mv "$nb.n" "$nb"; plan+=("#$k 「남은 일」 ${ROW}번 줄의 이슈 칸에 넣음")
        else die "「남은 일」에 ${ROW}번 줄(또는 이슈 칸)이 없습니다 — show $e 로 순번을 확인하세요"; fi
      elif grep -qE "#$k([^0-9]|\$)" <<< "$rows"; then plan+=("#$k 는 「남은 일」 표에 이미 있음 — 표는 그대로")
      elif grep -qE "#$k([^0-9]|\$)" <<< "$sectxt"; then plan+=("#$k 는 「끝난 일」 표에 이미 있음 — 표는 그대로(남은 일에 없어도 경고하지 않음)")
      else plan+=("⚠ #$k 가 「남은 일」 표 어느 줄에도 없음 — 표는 그대로. 줄에 붙이려면 --row <순번> · 새 줄이면 사람이 말한 뒤 add")
      fi
    fi
    # 3) 경과
    local line; line="- $(today) $([ "$st" = closed ] && echo '끝난 이슈를 묶음' || echo '이슈를 묶음')(#$k)"
    if [ "$ep" = "$e" ] || [ "$intable" = 1 ]; then plan+=("이미 묶여 있던 이슈 — 「경과」에 줄을 더하지 않음(채우기 · 다시 묶기)")
    elif epic_edit bullet_add "경과" "$nb" "$nb.n" "$line"; then mv "$nb.n" "$nb"; else
      rm -f "$nb.n"; plan+=("「경과」가 표이거나 없어 한 줄을 더하지 않음")
    fi
  done
  echo "[묶기 미리보기] 에픽 #$e ← ${kids[*]/#/#}"; printf '  - %s\n' "${plan[@]}"
  if ! cmp -s "$nb" "$TMP/body.$e"; then echo "  에픽 본문 바뀜:"; show_diff "$TMP/body.$e" "$nb"; fi
  echo "  서비스의 하위 이슈 연결: 각 이슈마다 시도(실패해도 글은 남음)"
  if [ "$YES" = 0 ]; then echo "확인 뒤 같은 명령에 --yes 를 붙여 실행"; exit 4; fi
  local fail=0 rc
  for k in "${applied[@]:-}"; do [ -n "$k" ] || continue; edit_issue "$k" "$TMP/cb.$k" && echo "#$k 본문에 「에픽: #$e」 줄을 더함" || { echo "ERROR: #$k 본문을 바꾸지 못했습니다" >&2; fail=1; }; done
  if ! cmp -s "$nb" "$TMP/body.$e"; then edit_issue "$e" "$nb" && echo "에픽 #$e 본문을 고침" || { echo "ERROR: 에픽 #$e 본문을 바꾸지 못했습니다" >&2; fail=1; }; fi
  for k in "${kids[@]}"; do
    if gh_sub_link "$REPO" "$e" "$k"; then echo "#$k 서비스의 하위 이슈로 연결함"
    else echo "연결 못 함 · 다시 할 명령: gh api -X POST repos/$REPO/issues/$e/sub_issues -F sub_issue_id=\$(gh api repos/$REPO/issues/$k --jq .id)   (글은 남음 — 서비스 연결은 보이기 전용)"; fi
  done
  [ "$fail" = 0 ] || exit 2
}

# ---- add ----
do_add() {
  local e="${ARGS[0]}" what why sect line
  need_open_epic "$e"
  what="$(printf '%s' "${ROW%%|*}" | sed 's/^[[:space:]]*//; s/[[:space:]]*$//')"; why="$(printf '%s' "${ROW#*|}" | sed 's/^[[:space:]]*//; s/[[:space:]]*$//')"
  [ -n "$what" ] && [ -n "$why" ] || die "--row 의 할 일 · 왜 가 비었습니다"
  local nb="$TMP/nb"; cp "$TMP/body.$e" "$nb"
  local lines=()
  if [ "$CAND" = 1 ]; then
    [ -n "$(awk '/^## 후보/ { print "y"; exit }' "$nb")" ] || die "에픽 #$e 에 「후보」 절이 없습니다 — 후보를 더하려면 먼저 사람이 절을 만드세요"
    epic_edit bullet_add "후보" "$nb" "$nb.n" "- $what — $why" || die "「후보」 절이 표라 줄을 더하지 못합니다"
    mv "$nb.n" "$nb"; line="- $(today) 「후보」에 한 줄 더함(사람이 말함): $what"; lines+=("「후보」 끝에 「$what — $why」")
  else
    local hd cols r c; hd="$(table_header "$nb" "남은 일")"
    if [ -z "$hd" ]; then
      r="| $what | $why | 시작 전 | — |"
      epic_edit make_table "남은 일" "$nb" "$nb.n" "| 할 일 | 왜 | 지금 | 이슈 |" "$r" || die "에픽 #$e 에 「남은 일」 절이 없습니다"
    else
      cols="$(ncols "$hd")"; [ "$cols" -ge 2 ] || die "「남은 일」 표가 두 칸보다 적습니다"
      r="| $what | $why |"; for ((c = 3; c <= cols; c++)); do if [ "$c" = 3 ]; then r="$r 시작 전 |"; else r="$r — |"; fi; done
      epic_edit row_add "남은 일" "$nb" "$nb.n" "$r" || die "「남은 일」 표에 줄을 더하지 못했습니다"
    fi
    mv "$nb.n" "$nb"; line="- $(today) 「남은 일」에 한 줄 더함(사람이 말함): $what"; lines+=("「남은 일」 끝에 「$what | $why」")
  fi
  if epic_edit bullet_add "경과" "$nb" "$nb.n" "$line"; then mv "$nb.n" "$nb"; lines+=("「경과」에 한 줄"); else rm -f "$nb.n"; lines+=("「경과」가 표이거나 없어 한 줄을 더하지 않음"); fi
  echo "[줄 더하기 미리보기] 에픽 #$e"; printf '  - %s\n' "${lines[@]}"; echo "  에픽 본문 바뀜:"; show_diff "$TMP/body.$e" "$nb"
  if [ "$YES" = 0 ]; then echo "확인 뒤 같은 명령에 --yes 를 붙여 실행"; exit 4; fi
  edit_issue "$e" "$nb" || conn "에픽 #$e 본문을 바꾸지 못했습니다"
  echo "에픽 #$e 에 줄을 더함"
}

# ---- 에픽 표 · 경과 도우미 (#725) ----
# 표 머리 줄에서 「이슈」 칸의 순번(1부터)
issue_col() { printf '%s' "$1" | awk -F'|' '{ for (i = 2; i < NF; i++) { x = $i; gsub(/^[ \t]+|[ \t]+$/, "", x); if (x == "이슈") { print i - 1; exit } } }'; }
# 절의 표에서 이슈 칸에 #n 이 든 데이터 줄 — 없으면 1
row_of() {   # row_of <본문파일> <절> <번호>
  local hd col l; hd="$(table_header "$1" "$2")"; [ -n "$hd" ] || return 1
  col="$(issue_col "$hd")"; [ -n "$col" ] || return 1
  while IFS= read -r l; do
    if grep -qE "#$3([^0-9]|\$)" <<< "$(cell "$l" "$col")"; then printf '%s\n' "$l"; return 0; fi
  done < <(sec "$1" "$2" | awk '/^\|/ { n++; if (n > 2) print }')
  return 1
}
# 절의 표 이슈 칸에 든 번호들(한 줄에 하나)
table_issues() {   # table_issues <본문파일> <절>
  local hd col l; hd="$(table_header "$1" "$2")"; [ -n "$hd" ] || return 0
  col="$(issue_col "$hd")"; [ -n "$col" ] || return 0
  local f x
  while IFS= read -r l; do   # 칸 꺼내기를 셸 안에서(표 줄마다 프로그램을 띄우지 않음 · #1288) — cell 과 같은 칸
    IFS='|' read -r -a f <<< "$l"; x="${f[col]:-}"
    while [[ "$x" =~ \#([0-9]+) ]]; do printf '%s\n' "${BASH_REMATCH[1]}"; x="${x#*"#${BASH_REMATCH[1]}"}"; done
  done < <(sec "$1" "$2" | awk '/^\|/ { n++; if (n > 2) print }')
}
sec_has() { local t; t="$(sec "$1" "$2")"; grep -qE "#$3([^0-9]|\$)" <<< "$t"; }   # sec_has <본문파일> <절> <번호>
# 「경과」 끝에 한 줄 — 0 붙임 · 1 표이거나 없어 못 붙임
add_keika() {   # add_keika <본문파일> <줄>
  if epic_edit bullet_add "경과" "$1" "$1.n" "$2"; then mv "$1.n" "$1"; return 0; fi
  rm -f "$1.n"; return 1
}
# 「끝난 일」에 넣을 줄 만들기 — 표 머리에 맞춰 칸을 채운다(운영 반영 칸 = 오늘). 출력: 줄 \t 머리 줄(표가 없으면 기본 머리) \t 운영반영칸있음(1|0)
done_row_text() {   # done_row_text <본문파일> <기능 글> <번호>
  local hd hdr cols r c has=1
  hd="$(table_header "$1" "끝난 일")"
  if [ -z "$hd" ]; then hdr='| 기능 | 어디서 보이나 | 이슈 | 운영 반영 |'; cols=4; else hdr="$hd"; cols="$(ncols "$hd")"; fi
  r="| $2 | — | #$3 |"
  for ((c = 4; c <= cols; c++)); do
    if printf '%s' "$hdr" | awk -F'|' -v c="$((c+1))" '{ x = $c; exit !(x ~ /운영 반영/) }'; then r="$r $(opday) |"; else r="$r — |"; fi
  done
  grep -q '운영 반영' <<< "$hdr" || has=0
  printf '%s\t%s\t%s\t%s\n' "$r" "$hdr" "$has" "$([ -z "$hd" ] && echo new || echo old)"
}

# 완료 조건 · 닫을 수 있음 알림 (판정 · 체크는 하지 않는다 — 글 그대로)
epic_alerts() {   # epic_alerts <본문파일>
  local b="$1" un tot rem kind
  un="$(sec "$b" "완료 조건" | grep -E '^[[:space:]]*[-*][[:space:]]+\[ \]' || true)"
  tot="$(sec "$b" "완료 조건" | grep -cE '^[[:space:]]*[-*][[:space:]]+\[[ xX]\]' || true)"
  rem="$(remain_rows "$b" | grep -c . || true)"; kind="$(kind_of "$b")"
  if [ -n "$un" ]; then echo "에픽 완료 조건 — 체크 안 된 것:"; printf '%s\n' "$un" | sed 's/^/  /'; else echo "에픽 완료 조건 — 체크 안 된 것: 없음"; fi
  if [ "$kind" = "계속 가는 묶음" ]; then
    local when; when="$(grep -n '닫는 때' "$b" || true)"
    if [ -n "$when" ]; then echo "계속 가는 묶음 — 「닫는 때」 글(그대로):"; printf '%s\n' "$when" | sed 's/^/  /'; else echo "계속 가는 묶음 — 본문에 「닫는 때」 글이 없음"; fi
  elif [ "$rem" = 0 ] && [ -z "$un" ] && [ "${tot:-0}" -gt 0 ]; then
    echo "닫을 수 있음 — 사람에게 물을 것(남은 일 0 · 완료 조건 모두 체크됨)"
  fi
  return 0
}

# ---- start (#726 · 여러 줄 #977) ----
# 줄 하나의 모양 지문 — 초안을 만든 뒤 그 줄이 바뀌었는지 보는 데 쓴다
row_hash() { printf '%s' "$1" | cksum | cut -d' ' -f1; }
# 줄 하나의 검사 — 줄이 있는지 · 이미 이슈가 있는지 · 「할 일」 칸 · 걸린 「정해야 할 것」. 통과하면 $TMP/row.<순번>(할 일 · 왜 · 줄 지문) · row.<순번>.hit 를 남긴다
# 걸리면 die(종료 1) · 멈춤(종료 4)로 끝낸다 — 여러 줄은 이 함수를 하위 셸에서 불러 줄마다 결과를 따로 본다
start_row_check() {   # start_row_check <에픽> <줄 순번>
  local e="$1" n="$2" b="$TMP/body.$1" row what why isu h un hit
  row="$(remain_rows "$b" | sed -n "${n}p")"
  [ -n "$row" ] || die "에픽 #$e 「남은 일」에 ${n}번 줄이 없습니다 — show $e 로 순번을 확인하세요"
  what="$(cell "$row" 1)"; why="$(cell "$row" 2)"; isu="$(cell "$row" 4)"
  if grep -qE '#[0-9]+' <<< "$isu"; then die "에픽 #$e ${n}번 줄은 이미 이슈가 있음($isu) — 새 이슈를 만들지 않습니다(이어서 일하려면 start.sh open <번호>)"; fi
  { [ -n "$what" ] && [ "$what" != "—" ] && [ "$what" != "-" ]; } || die "에픽 #$e ${n}번 줄의 「할 일」 칸이 비었습니다 — 이슈 제목으로 쓸 글이 없음"
  h="$(row_hash "$row")"
  # 그 줄에 걸린 「정해야 할 것」 — 줄의 「할 일」 글이 든 것 · 「N번 줄」 · 「줄 N」로 가리킨 것. 이슈를 만들기 전에 보여 주고 멈춘다
  un="$(undecided "$b")"
  hit="$({ printf '%s\n' "$un" | grep -F -e "$what" || true; printf '%s\n' "$un" | grep -E "(^|[^0-9])${n}번 줄|줄 ${n}([^0-9]|\$)" || true; } | awk 'NF && !s[$0]++')"
  if [ -n "$hit" ] && [ "$DECIDED" = 0 ]; then
    echo "[멈춤] 에픽 #$e ${n}번 줄(「$what」)에 걸린 「정해야 할 것」이 있어 이슈를 만들지 않음:"; printf '%s\n' "$hit" | sed 's/^/  /'
    echo "사람이 정했는지 확인한 뒤(정해졌으면 에픽 본문에서 그 항목을 정리) 같은 명령에 --decided 를 붙여 다시 실행"; exit 4
  fi
  printf '%s\n%s\n%s\n' "$what" "$why" "$h" > "$TMP/row.$n"; printf '%s' "$hit" > "$TMP/row.$n.hit"
}
do_start() {
  [ "${#ARGS[@]}" = 3 ] || { do_start_many; return; }
  local e="${ARGS[0]}" n="${ARGS[1]}" slug="${ARGS[2]}"
  need_open_epic "$e"
  start_row_check "$e" "$n"
  local what why h hit
  what="$(sed -n 1p "$TMP/row.$n")"; why="$(sed -n 2p "$TMP/row.$n")"; h="$(sed -n 3p "$TMP/row.$n")"; hit="$(cat "$TMP/row.$n.hit")"
  local dir="${EPIC_DRAFT_DIR:-${TMPDIR:-/tmp}}" draft
  draft="$dir/epic-start-$e-$n-$h.md"
  if [ -z "$BODYF" ]; then
    mkdir -p "$dir" 2>/dev/null || conn "초안 폴더를 만들 수 없습니다: $dir"
    printf '## 목적\n\n%s — %s\n' "$what" "$why" > "$draft" && printf '%s\n' "$h" > "$draft.row" || conn "초안을 쓰지 못했습니다: $draft"
    echo "[초안만 만들고 멈춤] 에픽 #$e ${n}번 줄 「$what」 — 이슈를 만들지 않음"
    echo "  초안(레포 밖): $draft  — 「목적」만 채움. 완료 조건 · 하지 않는 것 등은 사람이 정한 내용으로 이슈 틀(.github/ISSUE_TEMPLATE/task.md)대로 채운다(AI 가 지어내지 않음)"
    echo "  채운 파일로 같은 명령에 --body-file <파일> 을 붙여 다시 실행${hit:+ (--decided 포함)}"
    exit 4
  fi
  # 초안 옆 기록(.row)이 있으면 줄이 그 사이 바뀌었는지 본다 — 본문을 읽은 시점 · 이슈를 만들기 직전 두 번
  if [ -f "$BODYF.row" ] && [ "$(tr -d '\r\n' < "$BODYF.row")" != "$h" ]; then die "초안을 만든 뒤 에픽 #$e ${n}번 줄이 바뀌었습니다 — 줄을 다시 확인하고 초안부터 다시(--body-file 없이 실행)"; fi
  rm -f "$TMP/body.$e"; read_body "$e" || conn "에픽 #$e 본문을 다시 읽지 못했습니다"
  [ "$(row_hash "$(remain_rows "$TMP/body.$e" | sed -n "${n}p")")" = "$h" ] || die "에픽 #$e ${n}번 줄이 방금 바뀌었습니다 — 이슈를 만들지 않음. show $e 로 다시 확인"
  local args=(new "$slug" --title "$what" --body-file "$BODYF" --assignee "$ASSIGNEE" --epic "$e" --epic-row "$n")
  [ -z "$SESSION" ] || args+=(--from "$SESSION")
  [ "$PAR" = 0 ] || args+=(--parallel)
  EPIC_VERIFIED=1 bash "$HERE/start.sh" "${args[@]}"; exit $?   # 에픽은 위에서 읽어 확인했으므로 start.sh 가 다시 읽지 않음(#977)
}
# 여러 줄 한 번에 (#977) — ① 줄마다 검사(실패한 줄은 빼고 계속) ② 준비는 한 번(fetch · prod 맞춤 · 권한 · 겹침 목록) ③ 줄마다 start.sh new 를 동시에(GitHub 호출만 겹침 ·
# worktree · git 설정 · push 는 start.sh 가 START_BATCH 잠금으로 차례로) ④ 에픽 본문은 성공한 줄을 모아 link --rows 로 한 번만 고침
do_start_many() {
  local e="${ARGS[0]}" i k n h what rc out
  local ns=() slugs=() bodies=() okidx=() fails=() pids=() nums=() rows=()
  for ((i=1;i<${#ARGS[@]};i+=3)); do ns+=("${ARGS[i]}"); slugs+=("${ARGS[i+1]}"); bodies+=("${ARGS[i+2]}"); done
  need_open_epic "$e"
  for k in "${!ns[@]}"; do
    n="${ns[k]}"
    ( start_row_check "$e" "$n" ) > "$TMP/chk.$n" 2>&1; rc=$?
    if [ "$rc" != 0 ]; then fails+=("줄 $n 시작 안 함 (종료 $rc):"$'\n'"$(sed 's/^/    /' "$TMP/chk.$n")"); continue; fi
    h="$(sed -n 3p "$TMP/row.$n")"
    if [ -f "${bodies[k]}.row" ] && [ "$(tr -d '\r\n' < "${bodies[k]}.row")" != "$h" ]; then fails+=("줄 $n 시작 안 함 (종료 1): 초안을 만든 뒤 줄이 바뀌었습니다 — 줄을 다시 확인하고 초안부터 다시"); continue; fi
    okidx+=("$k")
  done
  if [ "${#okidx[@]}" -gt 0 ]; then   # 이슈를 만들기 직전 한 번 더 — 에픽 본문을 다시 읽어 줄이 바뀌지 않았는지
    rm -f "$TMP/body.$e"; read_body "$e" || conn "에픽 #$e 본문을 다시 읽지 못했습니다"
    local keep=()
    for k in "${okidx[@]}"; do
      n="${ns[k]}"; h="$(sed -n 3p "$TMP/row.$n")"
      if [ "$(row_hash "$(remain_rows "$TMP/body.$e" | sed -n "${n}p")")" = "$h" ]; then keep+=("$k"); else fails+=("줄 $n 시작 안 함 (종료 1): 방금 바뀌었습니다 — show $e 로 다시 확인"); fi
    done
    okidx=("${keep[@]+"${keep[@]}"}")
  fi
  if [ "${#okidx[@]}" = 0 ]; then
    echo "[시작한 줄 없음] 모든 줄이 걸렸습니다:"; printf '  %s\n' "${fails[@]}"; exit 1
  fi
  # 준비는 한 번 — git fetch · 원래 레포 폴더 prod 맞춤 · 권한 · 겹침 검사가 보는 열린 이슈 목록
  bash "$HERE/start.sh" prep || conn "시작 준비 실패(start.sh prep) — 이슈를 만들지 않음"
  local perr; perr="$(gh_need_perm write "이슈 · 브랜치 생성" 2>&1)" || { printf '%s\n' "$perr" >&2; exit 2; }
  if [ -f "$HERE/issues.sh" ]; then
    OVERLAP_LIST_ONLY=1 START_OVERLAP=1 NO_FETCH=1 OVERLAP_ISSUES="$TMP/open.tsv" bash "$HERE/issues.sh" overlap 0 >/dev/null 2>&1 || :
  fi
  # 앱 이슈를 모르고 나란히 열지 않게 (#1201) — 이슈를 만들기 전에 한 번 · 줄마다는 다시 검사하지 않음(START_PARALLEL_CHECKED)
  local pout prc pbl="" pnapp=0 pit=() pcls=() pargs=(parallel --start-ref origin/prod) pl
  if [ -f "$HERE/issues.sh" ]; then
    for k in "${okidx[@]}"; do pit+=("body:${bodies[k]}"); done
    [ "$PAR" = 0 ] || pargs+=(--parallel)
    pout="$(env START_OVERLAP=1 NO_FETCH=1 OVERLAP_ISSUES="$TMP/open.tsv" bash "$HERE/issues.sh" "${pargs[@]}" "${pit[@]}" 2>&1)"; prc=$?
    case "$prc" in
      0) pbl="$(printf '%s\n' "$pout" | sed -n 's/^나란히: //p' | head -1)"
         pnapp="$(printf '%s\n' "$pout" | sed -n 's/^앱 이슈: //p' | head -1)"; pnapp="${pnapp:-0}"
         while read -r pl; do pcls+=("${pl##* }"); done < <(printf '%s\n' "$pout" | grep '^항목: ')
         printf '%s\n' "$pout" | grep -v -e '^나란히: ' -e '^항목: ' -e '^앱 이슈: ' || true ;;
      4) printf '%s\n' "$pout"; exit 4 ;;
      *) echo "주의: 나란히 검사를 하지 못함 — 막지 않음 ($(printf '%s' "$pout" | head -1 | cut -c1-200))" ;;
    esac
  fi
  SECONDS=0; local sj=0; mkdir -p "$TMP/sib" || conn "형제 알림 폴더를 만들 수 없습니다"
  local ci=0 cnote
  for k in "${okidx[@]}"; do
    n="${ns[k]}"; what="$(sed -n 1p "$TMP/row.$n")"
    cnote=""   # 「나란히:」 는 앱 이슈에만 — 진행 중 앞 이슈 + (앱 줄이 둘 이상이면) 「같이 연 앱 이슈 n건」 (줄 번호는 만든 뒤에야 알 수 있어 건수로 적음)
    if [ "${pcls[ci]:-}" = app ]; then cnote="$pbl"; [ "${pnapp:-0}" -lt 2 ] || cnote="${cnote:+$cnote · }같이 연 앱 이슈 ${pnapp}건"; fi
    ci=$((ci+1))
    EPIC_VERIFIED=1 START_BATCH=1 START_GH_OK=1 NO_FETCH=1 START_PARALLEL_CHECKED=1 START_PARALLEL_NOTE="$cnote" OVERLAP_ISSUES="$TMP/open.tsv" START_SIB_DIR="$TMP/sib" START_SIB_IDX="$sj" \
      bash "$HERE/start.sh" new "${slugs[k]}" --title "$what" --body-file "${bodies[k]}" --assignee "$ASSIGNEE" --epic "$e" --epic-row "$n" --no-epic-link ${SESSION:+--from "$SESSION"} > "$TMP/out.$n" 2>&1 &
    pids+=($!); sj=$((sj+1))
  done
  local sum=() nnum failed=0 linkfail=0 j=0
  for k in "${okidx[@]}"; do
    n="${ns[k]}"; wait "${pids[j]}"; rc=$?; : > "$TMP/sib/$j.end"; j=$((j+1))
    echo "===================== 에픽 #$e ${n}번 줄 ${slugs[k]} ====================="
    cat "$TMP/out.$n"; echo
    nnum="$(sed -n 's/^이슈 #\([0-9][0-9]*\) 생성.*/\1/p' "$TMP/out.$n" | head -1)"
    if [ -n "$nnum" ]; then nums+=("$nnum"); rows+=("$n"); fi
    if [ "$rc" = 0 ]; then sum+=("줄 $n 성공 — 이슈 #$nnum")
    elif [ -n "$nnum" ]; then failed=1; sum+=("줄 $n 실패 (종료 코드 $rc) — 이슈 #$nnum 는 만들어졌음(에픽 줄은 아래에서 묶음) · 위 출력 참고 · 이어서: bash scripts/start.sh open $nnum --new")
    else failed=1; sum+=("줄 $n 실패 (종료 코드 $rc) — 이슈가 만들어지지 않음 · 위 출력 참고"); fi
  done
  local took="$SECONDS"
  if [ "${#nums[@]}" -gt 0 ]; then   # 에픽 본문은 한 번만 — 성공한 줄을 모아서
    local rowcsv; rowcsv="$(IFS=,; printf '%s' "${rows[*]}")"
    echo "===================== 에픽 #$e 묶기 (${#nums[@]}건 · 에픽 본문 한 번) ====================="
    if ( ARGS=("$e" "${nums[@]}"); ROWS="$rowcsv"; ROW=""; ADDROW=""; YES=1; rm -f "$TMP/body.$e"; do_link ); then :
    else linkfail=1; echo "주의: 에픽 #$e 에 묶지 못함 — 이슈 · 브랜치는 그대로 두었습니다. 다시 할 명령(이미 된 것은 그대로):" >&2
      echo "  bash scripts/epic.sh link $e ${nums[*]} --rows $rowcsv --yes" >&2; fi
  fi
  echo "===================== 결과 (${#okidx[@]}줄 동시 · 이슈 만들기 ${took}초) ====================="
  printf '%s\n' "${sum[@]}"
  [ "${#fails[@]}" = 0 ] || { echo "시작하지 않은 줄:"; printf '  %s\n' "${fails[@]}"; failed=1; }
  [ "$linkfail" = 0 ] || exit 2
  exit "$failed"
}

# 「끝난 일」에 이미 있는지 — 표가 있으면 이슈 칸으로만 본다(다른 칸 · 절 글의 #번호는 세지 않음) · 표가 없거나 이슈 칸이 없으면 절 글에서 찾는 옛 방식 (#913)
done_has() {   # done_has <본문파일> <번호>
  local hd; hd="$(table_header "$1" "끝난 일")"
  if [ -n "$hd" ] && [ -n "$(issue_col "$hd")" ]; then row_of "$1" "끝난 일" "$2" >/dev/null; else sec_has "$1" "끝난 일" "$2"; fi
}
# 「끝난 일」 줄의 운영 반영 칸이 날짜(YYYY-MM-DD)면 그 날짜를 $3 으로 바꾼 줄을 출력 — 칸이 없거나 날짜가 아니면 줄 그대로
op_date_fix() {   # op_date_fix <본문파일> <줄> <날짜>
  local hd c old
  hd="$(table_header "$1" "끝난 일")"; [ -n "$hd" ] || { printf '%s\n' "$2"; return 0; }
  c="$(printf '%s' "$hd" | awk -F'|' '{ for (i = 2; i < NF; i++) if ($i ~ /운영 반영/) { print i - 1; exit } }')"
  [ -n "$c" ] || { printf '%s\n' "$2"; return 0; }
  old="$(cell "$2" "$c")"
  [[ "$old" =~ ^[0-9]{4}-[0-9]{2}-[0-9]{2}$ ]] || { printf '%s\n' "$2"; return 0; }
  printf '%s\n' "$2" | awk -F'|' -v OFS='|' -v c="$((c + 1))" -v d="$3" '{ $c = " " d " "; print }'
}
# ---- done ----
do_done() {
  local n="${ARGS[0]}" e
  read_body "$n" || conn "#$n 본문을 읽지 못했습니다"
  e="$(epic_of_body "$(cat "$TMP/body.$n")")" || true
  if [ -z "$e" ]; then echo "에픽 없음 — 할 일 없음 (#$n 본문에 「에픽: #n」 줄이 없음)"; return 0; fi
  need_open_epic "$e"
  local nb="$TMP/nb"; cp "$TMP/body.$e" "$nb"
  local lines=() rc=0 row what col others rt
  if done_has "$nb" "$n"; then
    lines+=("#$n 는 「끝난 일」에 이미 있음 — 바꾸지 않음")
    # --on 을 준 호출(완료 처리가 배포일을 줌)만 먼저 넣은 날짜를 고친다 — 손으로 한 done(날짜 없음)은 그대로 둔다 (#913)
    if [ -n "$ON" ] && drow="$(row_of "$nb" "끝난 일" "$n")" && dnew="$(op_date_fix "$nb" "$drow" "$ON")" && [ "$dnew" != "$drow" ]; then
      awk -v o="$drow" -v n="$dnew" '$0 == o && !d { print n; d = 1; next } { print }' "$nb" > "$nb.n" && mv "$nb.n" "$nb"
      lines+=("「끝난 일」 #$n 줄의 운영 반영 날짜를 $ON 로 고침(먼저 넣은 날짜 → 배포일)")
    fi
  elif ! row="$(row_of "$nb" "남은 일" "$n")"; then lines+=("「남은 일」 표에 #$n 줄이 없음 — 옮길 줄 없음")
  else
    col="$(issue_col "$(table_header "$nb" "남은 일")")"
    others="$(cell "$row" "$col" | grep -oE '#[0-9]+' | grep -vxF "#$n" | tr '\n' ' ' || true)"
    if [ -n "$others" ]; then lines+=("줄의 이슈 칸에 다른 이슈(${others% })도 있음 — 줄은 그대로(그 이슈들까지 끝난 뒤 옮김)")
    elif [ -z "$(awk '/^## 끝난 일/ { print "y"; exit }' "$nb")" ]; then lines+=("⚠ 에픽에 「끝난 일」 절이 없어 줄을 옮기지 못함"); rc=1
    else
      what="$(cell "$row" 1)"
      rt="$(done_row_text "$nb" "$what" "$n")"
      epic_edit row_del "남은 일" "$nb" "$nb.n" "$row" || { rm -f "$nb.n"; die "「남은 일」 줄을 빼지 못했습니다"; }; mv "$nb.n" "$nb"
      if [ "$(printf '%s' "$rt" | cut -f4)" = new ]; then epic_edit make_table "끝난 일" "$nb" "$nb.n" "$(printf '%s' "$rt" | cut -f2)" "$(printf '%s' "$rt" | cut -f1)"
      else epic_edit row_add "끝난 일" "$nb" "$nb.n" "$(printf '%s' "$rt" | cut -f1)"; fi || { rm -f "$nb.n"; die "「끝난 일」에 줄을 더하지 못했습니다"; }
      mv "$nb.n" "$nb"
      lines+=("「남은 일」의 #$n 줄을 「끝난 일」로 옮김: $what")
      [ "$(printf '%s' "$rt" | cut -f3)" = 1 ] || lines+=("「끝난 일」 표에 「운영 반영」 칸이 없음 — 칸 없이 줄만 넣음")
      if add_keika "$nb" "- $(today) 끝남(#$n): $what"; then lines+=("「경과」에 한 줄"); else lines+=("경과가 표 — 줄을 못 붙임"); fi
    fi
  fi
  local changed=1; cmp -s "$nb" "$TMP/body.$e" && changed=0
  echo "[끝난 일 옮기기 $([ "$changed" = 1 ] && [ "$YES" = 0 ] && echo 미리보기 || echo 결과)] 에픽 #$e · 이슈 #$n"; printf '  - %s\n' "${lines[@]}"
  if [ "$changed" = 1 ]; then echo "  에픽 본문 바뀜(-전 · +후):"; show_diff "$TMP/body.$e" "$nb"; fi
  if [ "$changed" = 1 ] && [ "$YES" = 1 ]; then
    edit_issue "$e" "$nb" || { echo "ERROR: 에픽 #$e 본문을 바꾸지 못했습니다" >&2; exit 2; }
    echo "에픽 #$e 본문을 고침"
  fi
  echo; epic_alerts "$nb"
  if [ "$changed" = 1 ] && [ "$YES" = 0 ]; then echo "확인 뒤 같은 명령에 --yes 를 붙여 실행"; exit 4; fi
  return "$rc"
}

# ---- move ----
do_move() {
  local n="${ARGS[0]}" new="$TO" old cur s
  read_body "$n" || conn "#$n 본문을 읽지 못했습니다"
  cur="$(epic_of_body "$(cat "$TMP/body.$n")")" || true
  if [ -n "$FROM" ]; then old="$FROM"; else
    [ -n "$cur" ] || die "#$n 본문에 「에픽: #n」 줄이 없음 — 옮기는 일이 아니라 묶는 일이면 link"
    [ "$cur" != "$new" ] || die "#$n 는 이미 에픽 #$new 의 하위입니다 — 중간에 멈춘 이동을 잇는 거면 --from <옛 에픽> 을 붙이세요"
    old="$cur"
  fi
  [ "$old" != "$new" ] || die "같은 에픽입니다(#$new)"
  [ -z "$cur" ] || [ "$cur" = "$old" ] || [ "$cur" = "$new" ] || die "#$n 본문의 에픽(#$cur)이 --from #$old 와 다릅니다"
  need_open_epic "$old"; need_open_epic "$new"
  case ",$(awk -F'\t' -v n="$n" '$1==n {print $5}' "$TMP/all.tsv")," in *,에픽,*) die "#$n 는 에픽입니다 — 에픽은 옮기지 않습니다(층은 하나)" ;; esac
  [ -n "$(awk -F'\t' -v n="$n" '$1==n' "$TMP/all.tsv")" ] || die "#$n 이슈가 없습니다"
  local ob="$TMP/mv.old" nb1="$TMP/mv.new1" ob1="$TMP/mv.old1" nb2="$TMP/mv.new2" ob2="$TMP/mv.old2" cb="$TMP/mv.child"
  cp "$TMP/body.$old" "$ob"; cp "$TMP/body.$new" "$nb1"
  local secname="" row=""
  for s in "남은 일" "끝난 일"; do if row="$(row_of "$ob" "$s" "$n")"; then secname="$s"; break; fi; row=""; done
  if [ -z "$secname" ]; then for s in "남은 일" "끝난 일"; do if sec_has "$nb1" "$s" "$n"; then secname="$s"; break; fi; done; fi
  [ -n "$secname" ] || die "에픽 #$old · #$new 어느 표에도 #$n 줄이 없습니다 — 줄이 없는 이슈는 link 로 묶으세요"
  local plan=() notes=()
  # ① 새 에픽에 줄 넣기(옛 에픽의 그 줄 글 그대로 · 같은 절)
  if [ -n "$row" ] && ! sec_has "$nb1" "$secname" "$n"; then
    [ -n "$(awk -v h="## $secname" 'index($0, h) == 1 { print "y"; exit }' "$nb1")" ] || die "새 에픽 #$new 에 「$secname」 절이 없습니다"
    if [ -n "$(table_header "$nb1" "$secname")" ]; then
      [ "$(ncols "$(table_header "$nb1" "$secname")")" = "$(ncols "$(table_header "$ob" "$secname")")" ] || notes+=("두 에픽의 「$secname」 표 칸 수가 다름 — 줄은 글 그대로 넣음")
      epic_edit row_add "$secname" "$nb1" "$nb1.n" "$row" || { rm -f "$nb1.n"; die "새 에픽의 「$secname」 표에 줄을 더하지 못했습니다"; }
    else
      epic_edit make_table "$secname" "$nb1" "$nb1.n" "$(table_header "$ob" "$secname")" "$row" || { rm -f "$nb1.n"; die "새 에픽의 「$secname」 에 표를 만들지 못했습니다"; }
    fi
    mv "$nb1.n" "$nb1"; plan+=("① 새 에픽 #$new 「$secname」 표에 줄을 넣음(옛 줄 그대로)")
  else plan+=("① 새 에픽 #$new 표에 이미 있음 — 그대로"); fi
  # ② 하위 본문 「에픽:」 줄
  if [ "$cur" = "$new" ]; then plan+=("② #$n 본문에 이미 「에픽: #$new」 — 그대로"); : > "$cb.skip"; else
    rm -f "$cb.skip"
    if [ "$cur" = "$old" ]; then awk -v t="에픽: #$new" '!d && /^에픽:[ \t]*#[0-9]+[ \t]*$/ { print t; d = 1; next } { print }' "$TMP/body.$n" > "$cb"
    else { printf '에픽: #%s\n\n' "$new"; cat "$TMP/body.$n"; } > "$cb"; fi
    plan+=("② #$n 본문의 「에픽: #${cur:-없음}」 → 「에픽: #$new」")
  fi
  # ③ 옛 에픽에서 줄 빼기
  cp "$ob" "$ob1"
  if [ -n "$row" ]; then
    epic_edit row_del "$secname" "$ob" "$ob1" "$row" || { rm -f "$ob1"; die "옛 에픽의 「$secname」 줄을 빼지 못했습니다"; }
    plan+=("③ 옛 에픽 #$old 「$secname」 표에서 줄을 뺌")
  else plan+=("③ 옛 에픽 #$old 표에는 이미 줄이 없음 — 그대로"); fi
  plan+=("④ 서비스의 하위 이슈 연결을 옛 에픽에서 빼고 새 에픽에 붙임(실패해도 글은 남음)")
  # ⑤ 양쪽 「경과」
  cp "$nb1" "$nb2"; cp "$ob1" "$ob2"
  if grep -qF "(#$n · 에픽 #$old 에서" <<< "$(sec "$nb2" "경과")"; then plan+=("⑤ 새 에픽 「경과」에 이미 한 줄 있음 — 그대로")
  elif add_keika "$nb2" "- $(today) 하위 이슈를 다른 에픽에서 옮겨 옴(#$n · 에픽 #$old 에서 · 사람이 말함)"; then plan+=("⑤ 새 에픽 「경과」에 한 줄"); else notes+=("새 에픽의 경과가 표 — 줄을 못 붙임"); fi
  if grep -qF "(#$n · 에픽 #$new 로" <<< "$(sec "$ob2" "경과")"; then plan+=("⑤ 옛 에픽 「경과」에 이미 한 줄 있음 — 그대로")
  elif add_keika "$ob2" "- $(today) 하위 이슈를 다른 에픽으로 옮김(#$n · 에픽 #$new 로 · 사람이 말함)"; then plan+=("⑤ 옛 에픽 「경과」에 한 줄"); else notes+=("옛 에픽의 경과가 표 — 줄을 못 붙임"); fi
  echo "[에픽 옮기기 $([ "$YES" = 0 ] && echo 미리보기 || echo 실행)] #$n : 에픽 #$old → #$new (사람이 말함)"; printf '  - %s\n' "${plan[@]}"
  [ "${#notes[@]}" = 0 ] || printf '  ⚠ %s\n' "${notes[@]}"
  echo "  새 에픽 #$new 본문 바뀜:"; show_diff "$TMP/body.$new" "$nb2"
  echo "  옛 에픽 #$old 본문 바뀜:"; show_diff "$TMP/body.$old" "$ob2"
  [ -f "$cb.skip" ] || { echo "  #$n 본문 바뀜:"; show_diff "$TMP/body.$n" "$cb"; }
  if [ "$YES" = 0 ]; then echo "확인 뒤 같은 명령에 --yes 를 붙여 실행"; exit 4; fi
  local ok=() resume="bash scripts/epic.sh move $n --to $new --from $old --by human --yes"
  mvfail() {   # mvfail <단계>
    echo "ERROR: $1 실패 — 여기서 멈춤" >&2
    echo "어디까지 됐나: ${ok[*]:-아직 아무것도 안 바뀜}" >&2
    echo "이어서 할 명령: $resume   (줄은 사라지지 않음 — 두 에픽 표에 남아 있을 수 있음 · bash scripts/epic.sh check 로 확인)" >&2
    exit 2
  }
  if ! cmp -s "$nb1" "$TMP/body.$new"; then edit_issue "$new" "$nb1" || mvfail "① 새 에픽 #$new 표에 줄 넣기"; ok+=("① 새 에픽 표에 줄 넣음"); fi
  if [ ! -f "$cb.skip" ]; then edit_issue "$n" "$cb" || mvfail "② #$n 본문 「에픽:」 줄"; ok+=("② 하위 본문 고침"); fi
  if ! cmp -s "$ob1" "$TMP/body.$old"; then edit_issue "$old" "$ob1" || mvfail "③ 옛 에픽 #$old 에서 줄 빼기"; ok+=("③ 옛 에픽에서 줄 뺌"); fi
  local id; id="$(gh_ api "repos/$REPO/issues/$n" --jq .id 2>/dev/null)" || id=""
  if [ -n "$id" ]; then gh_ api -X DELETE "repos/$REPO/issues/$old/sub_issue" -F "sub_issue_id=$id" >/dev/null 2>&1 || true; fi
  if gh_sub_link "$REPO" "$new" "$n"; then echo "#$n 서비스의 하위 이슈를 에픽 #$new 로 연결함"; ok+=("④ 서비스 연결")
  else echo "연결 못 함 · 다시 할 명령: gh api -X POST repos/$REPO/issues/$new/sub_issues -F sub_issue_id=\$(gh api repos/$REPO/issues/$n --jq .id)   (글은 남음 — 서비스 연결은 보이기 전용)"; fi
  if ! cmp -s "$nb2" "$nb1"; then edit_issue "$new" "$nb2" || mvfail "⑤ 새 에픽 #$new 경과"; ok+=("⑤ 새 에픽 경과"); fi
  if ! cmp -s "$ob2" "$ob1"; then edit_issue "$old" "$ob2" || mvfail "⑤ 옛 에픽 #$old 경과"; ok+=("⑤ 옛 에픽 경과"); fi
  echo "#$n 를 에픽 #$old 에서 #$new 로 옮겼습니다"
}

# ---- check ----
do_check() {
  all_issues || conn "이슈 목록을 읽지 못했습니다"
  local out="$TMP/chk" pairs="$TMP/pairs" epics=() e n s ep st lb ti
  : > "$out"; : > "$pairs"
  while IFS=$'\t' read -r n st _ _ lb ti; do
    [ "$st" = open ] || continue; case ",$lb," in *,에픽,*) epics+=("$n") ;; esac
  done < "$TMP/all.tsv"
  local only="${ARGS[0]:-}"
  if [ -n "$only" ]; then read_epic "$only"; case " ${epics[*]:-} " in *" $only "*) ;; *) epics+=("$only") ;; esac; fi
  for e in "${epics[@]:-}"; do
    [ -n "$e" ] || continue
    read_body "$e" || { printf '%s\t%s\n' "$e" "#$e 본문을 읽지 못함" >> "$out"; continue; }
    for s in "남은 일" "끝난 일"; do table_issues "$TMP/body.$e" "$s" | while read -r n; do [ -n "$n" ] && printf '%s\t%s\t%s\n' "$n" "$e" "$s"; done >> "$pairs"; done
  done
  # a · c — 표의 이슈마다
  local -A STN=() EPN=()
  local cd2
  while IFS=$'\t' read -r n st cd2 ep lb; do [ -z "$n" ] || { STN[$n]="$st"; EPN[$n]="$ep"; }; done < "$TMP/all.tsv"
  while IFS=$'\t' read -r n e s; do
    [ "$n" != "$e" ] || continue
    ep="${EPN[$n]:-}"; st="${STN[$n]:-}"
    if [ -z "$st" ]; then printf '%s\t%s\n' "$e" "어긋남: 에픽 #$e 「$s」 표의 #$n 은 이슈가 아님" >> "$out"; continue; fi
    [ "$ep" = "$e" ] || printf '%s\t%s\n' "$e" "어긋남: #$n — 에픽 #$e 「$s」 표에 있는데 하위 본문의 「에픽:」 은 $([ "$ep" = - ] && echo '없음(또는 #n 아님)' || echo "#$ep")" >> "$out"
    [ "$st" = open ] || [ "$s" != "남은 일" ] || printf '%s\t%s\n' "$e" "닫힌 이슈가 「남은 일」에 있음: #$n (에픽 #$e) — done 으로 「끝난 일」에 옮길 수 있음" >> "$out"
  done < "$pairs"
  # b — 같은 이슈가 두 에픽 표에
  awk -F'\t' '{ k = $1 SUBSEP $2; if (!(k in seen)) { seen[k] = 1; c[$1]++; l[$1] = l[$1] (l[$1] ? " · " : "") "#" $2 " 「" $3 "」"; e[$1] = e[$1] " " $2 } }
              END { for (n in c) if (c[n] > 1) { split(e[n], a, " "); for (i in a) if (a[i] != "") printf "%s\t같은 이슈가 두 에픽 표에 있음: #%s — %s\n", a[i], n, l[n] } }' "$pairs" | sort >> "$out"
  # e — 글(하위 본문 「에픽:」)과 서비스의 하위 이슈 연결 (#1288 — 에픽마다의 조회를 8개씩 나란히)
  local pids=()
  for e in "${epics[@]:-}"; do
    [ -n "$e" ] || continue
    rm -f "$TMP/sub.$e.ok"
    ( gh_ api "repos/$REPO/issues/$e/sub_issues?per_page=100" --paginate --jq '.[].number' > "$TMP/sub.$e" 2>/dev/null && : > "$TMP/sub.$e.ok" ) & pids+=($!)
    [ $(( ${#pids[@]} % 8 )) != 0 ] || { wait "${pids[@]}"; pids=(); }
  done
  [ "${#pids[@]}" = 0 ] || wait "${pids[@]}"
  for e in "${epics[@]:-}"; do
    [ -n "$e" ] || continue
    if [ -e "$TMP/sub.$e.ok" ]; then
      tr -d '\r' < "$TMP/sub.$e" | sed '/^$/d' | sort -u > "$TMP/sub.$e.s"
      children_of "$e" | cut -f1 | sort -u > "$TMP/txt.$e.s"
      comm -23 "$TMP/txt.$e.s" "$TMP/sub.$e.s" | while read -r n; do printf '%s\t%s\n' "$e" "글과 서비스 연결이 다름: #$n — 하위 본문에는 「에픽: #$e」인데 서비스의 하위 이슈 연결에는 없음"; done >> "$out"
      comm -13 "$TMP/txt.$e.s" "$TMP/sub.$e.s" | while read -r n; do printf '%s\t%s\n' "$e" "글과 서비스 연결이 다름: #$n — 서비스에는 에픽 #$e 의 하위인데 하위 본문에 「에픽: #$e」 줄이 없음"; done >> "$out"
    else printf '%s\t%s\n' "$e" "서비스의 하위 이슈 연결을 읽지 못함(에픽 #$e) — 글과 서비스 비교를 건너뜀" >> "$out"; fi
  done
  # d — 「에픽:」 줄이 아예 없는 열린 이슈 (에픽을 지정하지 않았을 때만 · 「에픽: 없음」은 통과)
  if [ -z "$only" ]; then
    if gh_ api "repos/$REPO/issues?state=open&per_page=100" --paginate --jq '.[] | select(.pull_request|not) | [.number, ((.body // "") | test("(^|\\n)에픽:") | tostring)] | @tsv' > "$TMP/has.part" 2>/dev/null; then
      tr -d '\r' < "$TMP/has.part" > "$TMP/has.tsv"; local miss=""
      local -A HASL=()
      while IFS=$'\t' read -r n st; do [ -z "$n" ] || HASL[$n]="$st"; done < "$TMP/has.tsv"
      while IFS=$'\t' read -r n st _ _ lb ti; do
        [ "$st" = open ] || continue; case ",$lb," in *,에픽,*) continue ;; esac
        [ "${HASL[$n]:-}" = false ] && miss="$miss #$n"
      done < "$TMP/all.tsv"
      [ -z "$miss" ] || printf '%s\t%s\n' "-" "열린 이슈에 「에픽:」 줄이 아예 없음(「에픽: 없음」이라도 적어야 함):$miss" >> "$out"
    else printf '%s\t%s\n' "-" "열린 이슈 본문을 읽지 못함 — 「에픽:」 줄 확인을 건너뜀" >> "$out"; fi
  fi
  echo "[에픽 점검 — 읽기만 · 알리기만 한다]"
  if [ -n "$only" ]; then awk -F'\t' -v e="$only" '$1 == e { print $2 }' "$out" | awk '!s[$0]++' > "$TMP/chk.out"
  else cut -f2 "$out" | awk '!s[$0]++' > "$TMP/chk.out"; fi
  if [ -s "$TMP/chk.out" ]; then sed 's/^/  - /' "$TMP/chk.out"; else echo "이상 없음"; fi
  return 0
}

# ---- close ----
do_close() {
  local e="${ARGS[0]}" perm
  perm="$(gh_perm 2>/dev/null)" || conn "레포 권한을 읽지 못했습니다"
  case "$perm" in maintain|admin) ;; *) printf '릴리스 담당만 할 수 있음 — 에픽 닫기 (지금 계정 권한 %s)\n' "$perm" >&2; exit 3 ;; esac
  need_open_epic "$e"
  local b="$TMP/body.$e" rem un kids open nopen total
  rem="$(remain_rows "$b" | grep . || true)"; un="$(sec "$b" "완료 조건" | grep -E '^[[:space:]]*[-*][[:space:]]+\[ \]' || true)"
  kids="$(children_of "$e")"; total="$(printf '%s' "$kids" | grep -c . || true)"
  open="$(printf '%s\n' "$kids" | awk -F'\t' '$2 == "open" { printf "#%s %s\n", $1, $6 }')"; nopen="$(printf '%s' "$open" | grep -c . || true)"
  if [ -n "$open" ]; then
    echo "열린 하위 이슈가 있어 에픽 #$e 를 닫지 않음(--as-is 로도 닫지 않음) — 하위가 모두 닫힌 뒤:" >&2; printf '%s\n' "$open" | sed 's/^/  /' >&2; exit 1
  fi
  if [ -n "$rem$un" ] && [ "$ASIS" = 0 ]; then
    echo "에픽 #$e 를 닫지 않음 — 아직 남은 것이 있음:"
    [ -z "$rem" ] || { echo "「남은 일」에 줄이 있음:"; printf '%s\n' "$rem" | sed 's/^/  /'; }
    [ -z "$un" ] || { echo "체크 안 된 완료 조건:"; printf '%s\n' "$un" | sed 's/^/  /'; }
    echo "그대로 닫으려면 사람이 정한 뒤 같은 명령에 --as-is"; exit 1
  fi
  local nb="$TMP/nb" nrem; nrem="$(printf '%s' "$rem" | grep -c . || true)"
  cp "$b" "$nb"; local keika=1; add_keika "$nb" "- $(today) 닫음" || keika=0
  local msg; msg="$(today) 에픽 닫음 — 사람 결정 · 남은 일 ${nrem:-0} · 하위 ${total:-0}건 모두 닫힘"
  echo "[에픽 닫기 $([ "$YES" = 0 ] && echo 미리보기 || echo 실행)] #$e$([ -n "$rem$un" ] && echo ' (--as-is — 남은 것을 안고 닫음)')"
  echo "  - 「경과」 끝에 「- $(today) 닫음」$([ "$keika" = 1 ] || echo ' — 경과가 표 — 줄을 못 붙임')"
  echo "  - 댓글: $msg"; echo "  - 완료(completed)로 닫음"
  [ "$keika" = 0 ] || { echo "  에픽 본문 바뀜:"; show_diff "$b" "$nb"; }
  if [ "$YES" = 0 ]; then echo "확인 뒤 같은 명령에 --yes 를 붙여 실행"; exit 4; fi
  if [ "$keika" = 1 ]; then edit_issue "$e" "$nb" || conn "에픽 #$e 본문을 바꾸지 못했습니다"; fi
  gh_ api "repos/$REPO/issues/$e/comments" -f "body=$msg" >/dev/null || conn "에픽 #$e 댓글을 남기지 못했습니다(본문은 바뀜 · 닫지 않음)"
  printf '{"state":"closed","state_reason":"completed"}' | gh_ api -X PATCH "repos/$REPO/issues/$e" --input - >/dev/null || conn "에픽 #$e 댓글은 남았지만 닫지 못했습니다"
  echo "에픽 #$e 를 닫았습니다"
}

case "$CMD" in verify) read_epic "${ARGS[0]}" ;; list) do_list ;; show) do_show ;; gather) do_gather ;; new) do_new ;; link) do_link ;; start) do_start ;; add) do_add ;; done) do_done ;; move) do_move ;; check) do_check ;; close) do_close ;; esac
