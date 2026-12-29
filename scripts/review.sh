#!/usr/bin/env bash
# PR 브리핑 · 승인 — 릴리스 담당용. qa · prod 로 올라온 열린 PR 을 모아 보여 주고, 고른 것만 승인(· 머지)한다.
# AI 작업 지침(docs/ai-work-guide.md) 3.10. 사람이 「PR 브리핑해」 → AI 가 list 로 브리핑 → 대상별 체크 목록으로 고르게 함
#   → 사람이 PR 마다 승인 · 머지 / 취소 / 보류 중 고르고 사유를 적음 → 그대로 실행. AI 가 스스로 고르지 않는다.
#
#   bash scripts/review.sh brief [qa|prod]               **브리핑 표 (고정 형식) — AI 는 출력을 그대로 보여 준다** (바꾸지 않음)
#   bash scripts/review.sh brief [qa|prod] [번호…]        번호를 적으면 그 PR 만 — 이슈 번호 또는 pr:<PR 번호>
#   bash scripts/review.sh brief --dialog [questions|schema]   선택 창 정의 — 쓰는 AI 도구 형식으로 골라 그대로 넘긴다
#        questions: {questions:[{header, options:[{label, preview}]}]} (탭 · 미리보기 · 메모) · 창 하나 = 한 줄 · PR 4개까지 · 카드(미리보기)는 승인 선택지에만 (#387)
#        schema   : {message, requestedSchema:{properties:{<대상>_<이슈 번호>: enum + 카드(description), <대상>_<이슈 번호>_reason}}} · 대상 하나 = 한 줄
#   bash scripts/review.sh list [qa|prod]                 열린 PR 브리핑 (기본: qa · prod 둘 다) — 바꾸지 않음
#   bash scripts/review.sh show <PR 번호> [<번호> …]      브리핑 재료 — PR · 연결 이슈 본문 · 바뀐 파일 · 변경 내용 (바꾸지 않음)
#   bash scripts/review.sh approve <qa|prod> pr:<PR 번호> --head <브리핑 SHA>   승인 (자기 PR 은 댓글로 기록)
#   bash scripts/review.sh approve prod pr:<a> pr:<b> … --head <a 의 SHA> --head <b 의 SHA> … --merge   prod 여러 장을 한 명령에 (#1093) — PR · SHA 는 순서대로 짝 · 한 장씩 차례로 재확인 → 머지 · qa · dev 동기화는 끝에 한 번 · 가운데가 실패하면 거기서 멈추고 그때까지 머지된 것만 동기화
#   bash scripts/review.sh approve qa+prod pr:<qa PR> pr:<prod PR> --head <qa SHA> --head <prod SHA> --merge   AI 도구 변경(지침 3.4-7) 한 카드 승인 · 머지 (#327)
#        qa 머지 → prod 머지 차례 · 시작 전 확인(같은 이슈 브랜치 · 파일이 모두 AI 도구 파일 · scripts/ 를 바꿨으면 PR 본문 「스크립트 시험」 통과) · prod 가 실패하면 멈추고 「qa 만 들어간 상태」 보고 — 다시 실행하면 prod 만
#   bash scripts/review.sh reject <qa|prod> <이슈 번호> [<번호> …] --reason "사유"   취소 — PR 닫기 · 사유 댓글 (이슈 브랜치는 남김)
#   bash scripts/review.sh hold <qa|prod> <이슈 번호> [<번호> …] --reason "사유"     보류 — PR 열어 둠 · 사유 댓글 (다음 브리핑에 표시)
#   취소 · 보류 번호는 이슈 번호다. 승인은 브리핑에 나온 pr:<PR 번호>와 전체 HEAD SHA를 사용한다.
#   --reason    사유 — PR 리뷰 의견 칸(승인 = Approve · 취소 = Request changes · 보류 = Comment)에 남김 · 이슈 댓글에도.
#               자기 PR 은 GitHub 이 리뷰를 막아 PR 댓글로 남김 (approve 는 선택 · reject · hold 는 필수)
#   --merge     승인한 뒤 머지까지 — qa · prod 머지는 이 명령으로만 (Merge commit · 승인 뒤 상태를 다시 읽어 머지 가능일 때만 ·
#               브랜치 삭제: conflict/ 만 켬 · 이슈 댓글). prod 머지 뒤 태그 · Release 는 release.sh PROD
#               conflict/ 브랜치를 지우기 전에 작업 폴더 확인(#100): 어느 작업 폴더에든 체크아웃돼 있으면 멈춤 ·
#               이슈 → prod 머지는 이슈 브랜치 · 작업 폴더를 건드리지 않음(#243) — 그 폴더에 미커밋 변경이 있으면 경고만 하고 머지.
#               이슈 작업 폴더 · 브랜치 정리는 배포 완료 처리(issues.sh milestone close --yes · 지침 3.14)
#   --dry-run   GitHub 을 바꾸지 않음 — 할 일만 출력
#   카드(#1205): 앞 장만 기다리는 쌓은 이슈의 qa PR 은 ❌ 가 아니라 「앞 장 #n 다음에 들어감」으로 앞 장 순서대로 나옴 · approve 는 앞 장이 qa 에 든 뒤에만 · 본문에 통과한 빌드 확인 줄이 없는 쌓은 이슈 qa PR 은 머지 직전에 그때의 qa 와 합친 결과로 빌드 확인
#   approve 는 승인 직전에 다시 확인(#502) — head 브랜치 모양 · 혼입 · 보안 검사(origin/prod 판) · prod 는 최신 QAS 포함 · 하나라도 실패하거나 확인하지 못하면 승인하지 않음
#   예) bash scripts/review.sh list
#       bash scripts/review.sh approve qa pr:43 --head <브리핑의 전체 SHA> --merge --reason "검수 확인"
#
# list 한 줄: 대상 · PR 번호 · 연결 이슈 · 제목 · 작성자 · 작성일 · 머지 가능 · 리뷰 · 혼입 · 보안 · 빌드 결과(본문 줄)
# 브리핑은 list + 건별 show 를 읽고 지침 3.10 형식(PR 마다 표 · 배경 · 변경 · 확인)으로 쓴다.
# SHOW_LINES  show 의 변경 내용 최대 줄 수 (기본 120)
# prod PR 은 승인 = 운영 범위 지정이다 (지침 1장 6). 승인 권한은 실행한 사람의 gh 로그인 권한 — 없으면 GitHub 이 막는다.
# 종료 코드: 0 성공 · 1 승인 · 머지 실패(보고하고 멈춤) · 2 인자 · GitHub 오류
# 종류: 일하는 명령
set -uo pipefail
# WSL 에서 실행하면 git 로그인 · 경로가 달라 엉뚱한 결과가 난다 → 멈춤 (Git Bash 로 실행)
if [ "$(uname -s)" = Linux ] && grep -qi microsoft /proc/version 2>/dev/null && [ "${ALLOW_WSL:-0}" != 1 ]; then
  printf 'ERROR: %s\n' "WSL 에서 실행됐습니다. Git Bash 의 bash 로 실행하세요 — Git Bash 창에서 실행하거나, PowerShell · cmd 는 PATH 맨 앞에 C:\\Program Files\\Git\\bin 추가(README 「Windows 에서 실행」) 또는 scripts\\sh 사용" >&2; exit 2
fi

die()  { printf 'ERROR: %s\n' "$1" >&2; exit "${2:-2}"; }
usage() { sed -n '2,37p' "$0" | sed 's/^# \{0,1\}//'; }

ARGV=("$@")   # 복사본에서 돌릴 때 같은 인자로 (#1404)
CMD="${1:-}"; [ $# -gt 0 ] && shift
TGTS=() NUMS=() MERGE=0 DRY=0 REASON="" DIALOG=0 DFMT=questions EXPECTED_HEAD="" PAIR=0 HEADS=()
while [ $# -gt 0 ]; do
  case "$1" in
    -h|--help) usage; exit 0 ;;
    --merge) MERGE=1; shift ;;
    --dry-run) DRY=1; shift ;;
    --head) [ $# -ge 2 ] && [[ "$2" =~ ^[0-9a-f]{40}$ ]] || die "--head 에 브리핑의 전체 SHA 를 적으세요 (qa+prod 는 둘 · prod 여러 장은 PR 마다 하나 · 나머지는 하나)"; HEADS+=("$2"); [ -n "$EXPECTED_HEAD" ] || EXPECTED_HEAD="$2"; shift 2 ;;
    --dialog) DIALOG=1; shift; case "${1:-}" in questions|schema) DFMT="$1"; shift ;; esac ;;
    --reason) [ $# -ge 2 ] || die "--reason 뒤에 사유를 적으세요"; REASON="$2"; shift 2 ;;
    qa|prod) TGTS+=("$1"); shift ;;
    qa+prod) PAIR=1; shift ;;
    pr:[0-9]*) NUMS+=("$1"); shift ;;
    \#[0-9]*|[0-9]*) n="${1#\#}"; [[ "$n" =~ ^[0-9]+$ ]] || die "이슈 번호는 숫자만: $1"; NUMS+=("$n"); shift ;;
    *) die "알 수 없는 인자: $1 (-h 로 사용법)" ;;
  esac
done
case "$CMD" in list|show|brief|approve|reject|hold) ;; -h|--help|"") usage; exit 0 ;; *) die "명령은 list · show · brief · approve · reject · hold: $CMD" ;; esac
case "$CMD" in reject|hold) [ -n "$REASON" ] || die "$CMD 는 사유가 필요합니다 — --reason \"사유\"" ;; esac
if [ "$PAIR" = 1 ]; then
  # AI 도구 변경 한 카드 승인 (#327 · 지침 3.10) — qa PR · prod PR 둘 · 전체 HEAD SHA 둘 (qa → prod 순서)
  [ "$CMD" = approve ] && [ "${#TGTS[@]}" = 0 ] && [ "${#NUMS[@]}" = 2 ] && [[ "${NUMS[0]}" =~ ^pr:[0-9]+$ ]] && [[ "${NUMS[1]}" =~ ^pr:[0-9]+$ ]] && [ "${#HEADS[@]}" = 2 ] && [ "$MERGE" = 1 ] \
    || die "qa+prod 승인은 카드의 값 둘이 필요합니다 — review.sh approve qa+prod pr:<qa PR 번호> pr:<prod PR 번호> --head <qa 전체 SHA> --head <prod 전체 SHA> --merge"
elif [ "$CMD" = approve ]; then
  # prod 여러 장 (#1093) — PR 과 SHA 는 순서대로 짝 · 수가 다르거나 같은 PR 이 두 번이면 아무것도 하지 않음 · qa 는 한 장만
  [ "${#TGTS[@]}" = 1 ] && [ "${#NUMS[@]}" -ge 1 ] && [ "${#HEADS[@]}" = "${#NUMS[@]}" ] \
    || die "브리핑의 승인 대상이 필요합니다 — review.sh approve <qa|prod> pr:<PR 번호> --head <전체 SHA> (prod 여러 장은 PR 마다 --head 하나씩 · 같은 수)"
  for x in "${NUMS[@]}"; do [[ "$x" =~ ^pr:[0-9]+$ ]] || die "승인 대상은 pr:<PR 번호> 로 적으세요: $x"; done
  [ "${#NUMS[@]}" = 1 ] || [ "${TGTS[0]}" = prod ] || die "여러 장을 한 명령에 받는 것은 prod 뿐입니다 — qa 는 PR 마다 한 번"
  [ "$(( $(printf '%s\n' "${NUMS[@]}" | sort -u | wc -l) ))" = "${#NUMS[@]}" ] || die "같은 PR 이 두 번 적혔습니다"
else
  [ -z "$EXPECTED_HEAD" ] || die "--head 는 approve 에서만 씁니다"
fi
[ "$PAIR" = 0 ] || [ "$CMD" = approve ] || die "qa+prod 는 approve 에서만 씁니다"
[ "${#TGTS[@]}" -gt 0 ] || [ "$PAIR" = 1 ] || TGTS=(qa prod)

HERE="$(cd "$(dirname "$0")" && pwd)"
# 카드 만들기(brief)는 WSL 디스크의 복사본에서 (#1404 · wsl-run.sh) — GitHub 에 올라간 것만 읽는다. 승인 · 취소 · 보류 · list · show 는 지금처럼.
# 진짜 레포 쪽에 있는 두 가지는 자리만 넘긴다: 잡은 것 기록(같은 파일에 씀) · 본문 확인 기록(issue-seen · 읽기만). 못 옮기면 까닭 한 줄 뒤 아래로 이어진다(Git Bash).
if [ "$CMD" = brief ] && [ -f "$HERE/wsl-run.sh" ]; then
  # shellcheck disable=SC1091
  . "$HERE/wsl-run.sh"
  _cm="$(git rev-parse --path-format=absolute --git-common-dir 2>/dev/null)" || _cm=""
  if [ -n "$_cm" ]; then
    _gl="${GATE_LOG_FILE:-}"
    [ -n "$_gl" ] || { _gb="$( . "$HERE/gh-lib.sh" >/dev/null 2>&1 && gh_wt_base "${_cm%/.git}" 2>/dev/null )" && [ -n "$_gb" ] && _gl="$_gb/gate-log.tsv"; }
    [ -n "$_gl" ] || _gl=/dev/null   # 자리를 못 정하면 남기지 않는다(안쪽이 진짜 레포에서 자리를 찾지 않게)
    WSL_COPY_PATHENV=("GATE_LOG_FILE=$_gl" "SEEN_BASE=${SEEN_BASE:-$_cm}")
    [ -z "${SHOW_LINES:-}" ] || WSL_COPY_ENV=("SHOW_LINES=$SHOW_LINES")
    WSL_COPY_TAGS=must   # 카드는 QAS · PROD 태그를 읽는다 — 복사본이 태그를 못 받으면 옮기지 않는다
    wsl_copy_dispatch "$0" ${ARGV[@]+"${ARGV[@]}"} || :
  fi
fi
rlog() { [ -f "$HERE/gate-log.sh" ] && bash "$HERE/gate-log.sh" add review.sh "$1" "$2" "$3" "$4" --once || true; }   # 잡은 것 기록 (#891) — rlog <검사> <이슈> <막음|확인 필요> <사유> · 같은 날 같은 줄은 한 번만 · 실패해도 멈추지 않음
card_gate() {   # card_gate <이슈> <확인할 점 글> — 카드의 ❌ → 막음 · ⚠ ❔ 🟡 → 확인 필요 (충돌 · draft · 보류 · 시연용은 세지 않음)
  local t="$2" r lbl
  case "$t" in ❌*) r=막음 ;; ⚠*|❔*|🟡*) r="확인 필요" ;; *) return 0 ;; esac
  case "$t" in *충돌*|*draft*|*시연용*) return 0 ;; esac
  lbl="${t#* }"; lbl="${lbl%% — *}"; lbl="${lbl%% (*}"; lbl="${lbl%%:*}"; lbl="${lbl:0:30}"
  rlog "카드 $lbl" "$1" "$r" "$t"
}
TMP="$(mktemp -d)"
# 이어 쌓기 확인 결과를 하위 셸(stack_call)끼리 나눠 쓰는 폴더 — 이 명령의 임시 폴더라 명령이 끝나면 지워진다(커밋 해시가 키 · 실패는 저장하지 않음 · #1246)
export STACK_MEMO_DIR="$TMP/stack-memo"; mkdir -p "$STACK_MEMO_DIR" 2>/dev/null || unset STACK_MEMO_DIR
# 임시 폴더 정리 (#102) — 남은 백그라운드 작업을 기다리고, 다른 프로세스가 폴더를 잠깐 잡고 있으면(Windows: Device or resource busy)
# 0.5초 간격으로 다시 지운다. 끝내 못 지우면 주의 한 줄만 낸다. 종료 코드는 바꾸지 않는다.
rm_tmp() { local i; wait 2>/dev/null; for i in 1 2 3 4 5 6; do rm -rf "$TMP" 2>/dev/null; [ -e "$TMP" ] || return 0; sleep 0.5; done; echo "주의: 임시 폴더를 지우지 못함 $TMP" >&2; }
trap rm_tmp EXIT

# qa 이슈 PR 의 파일 · +/− · 변경 내용은 이슈가 바꾼 것(origin/prod...HEAD) 기준 (#459 · #473) — qa 와는 공통 조상이 여럿이라 GitHub 값에 다른 이슈 변경이 섞인다.
# own_summary <PR 번호> <HEAD SHA> <머리 브랜치> — 0: $TMP/own-files · own-stat 에 씀 · 1: GitHub 값 그대로(대상 아님 · 이미 prod 에 있음) · 2: 확인 못 함
# conflict/ 는 qa 를 받아 온 브랜치라 GitHub 값 그대로. 부르기 전에 origin/prod 를 fetch 하고 그 성공 여부를 local_ok 에 둔다.
OWN_STACKED=0 OWN_BASE=""   # OWN_STACKED=1 이면 $TMP/own-commits 에 이 이슈의 커밋 제목도 씀(#1364) · OWN_BASE — 이어 쌓은 이슈의 「이 이슈 첫 커밋의 부모」(옮기기만 한 파일 판정의 기준 · #1284)
# 이어 쌓기 판정 함수는 origin/prod 판 gh-lib.sh 로 하위 셸에서 부른다 — 이슈 브랜치가 고친 판정으로 자기를 통과시키지 않는다. 그 판에 함수가 없으면 2
stack_call() { prod_tools || return 2; ( . "$TMP/prod-tools/gh-lib.sh" >/dev/null 2>&1 || exit 2; type "$1" >/dev/null 2>&1 || exit 2; "$@" ); }
own_summary() {
  local inum fr=1
  OWN_STACKED=0 OWN_BASE=""
  [[ "$3" =~ ^(issue|hotfix)/([0-9]+)- ]] || return 1
  inum="${BASH_REMATCH[2]}"
  git cat-file -e "$2^{commit}" 2>/dev/null || git fetch --quiet origin "refs/pull/$1/head" 2>/dev/null || true
  [ "$local_ok" = 1 ] \
    && git -c core.quotePath=false diff --name-only "origin/prod...$2" > "$TMP/own-files" 2>/dev/null \
    && git -c core.quotePath=false diff --numstat "origin/prod...$2" > "$TMP/own-stat" 2>/dev/null || return 2
  # 이어 쌓은 이슈(#1141) — 앞 이슈의 변경은 빼고 이 이슈의 커밋이 바꾼 파일 + 선행을 받은 머지가 자동 머지와 다르게 만든 파일(+/− 는 이 이슈 첫 커밋 이후 그 파일들의 변화 — 앞 이슈를 다시 받은 머지가 있으면 근사값).
  # 판정은 origin/prod 판 gh-lib.sh 로(stack_call) — 그 판에 함수가 없거나 선행을 확인하지 못하면 2(확인 못 함)
  if [[ "$3" == issue/* ]]; then fr=0; stack_foreign "$2" origin/prod "$inum" || fr=$?; fi
  [ "$fr" != 2 ] || return 2   # 커밋 목록을 읽지 못함 — 이어 쌓았는지 알 수 없어 확인 못 함(#1236)
  if [ "$fr" = 0 ]; then
    local tips tiprc ofl fo ex=() t p
    tips="$(stack_call stack_tips "$2" "$inum" 2>/dev/null)"; tiprc=$?
    if [ "$tiprc" = 0 ] && [ -n "$tips" ]; then
      ofl="$(stack_call stack_own_files "$2" "$inum" 2>/dev/null)" || return 2
      printf '%s\n' "$ofl" | cut -f2- | sed '/^$/d' | sort -u > "$TMP/own-files" || return 2
      for t in $tips; do ex+=("^$t"); done
      fo="$(git rev-list --reverse --no-merges "$2" "^origin/prod" "${ex[@]}")"; fo="${fo%%$'\n'*}"
      : > "$TMP/own-stat"
      OWN_BASE=""; [ -z "$fo" ] || OWN_BASE="$(git rev-parse --verify --quiet "$fo^" 2>/dev/null)" || OWN_BASE=""
      if [ -n "$fo" ]; then
        while IFS= read -r p; do [ -z "$p" ] || git -c core.quotePath=false diff --numstat "$fo^" "$2" -- "$p" >> "$TMP/own-stat" 2>/dev/null || return 2; done < "$TMP/own-files"
      fi
      git -c core.quotePath=false log -p --no-merges --format= "$2" "^origin/prod" "${ex[@]}" > "$TMP/own-diff" 2>/dev/null || return 2
      # 카드 「변경」 줄 — GitHub 의 커밋 목록에는 앞 이슈 것이 섞여 이 이슈의 커밋만 (pr.sh 의 PR 본문과 같은 기준 · #1364)
      git -c i18n.logOutputEncoding=UTF-8 log --reverse --no-merges --format=%s "$2" "^origin/prod" "${ex[@]}" > "$TMP/own-commits" 2>/dev/null || return 2
      OWN_STACKED=1
    elif [ "$tiprc" != 3 ]; then return 2; fi
  fi
  [ -s "$TMP/own-files" ] || return 1
}
# PR 본문의 「이슈 세션 보고」 절 (#559 · pr.sh --decided · --removed) — 검사 · 시험 줄은 이 절을 뺀 본문(nr)에서만 읽는다 (인용한 글이 검사 줄로 읽히지 않게)
JQ_REP='def rtext: (.body // "") | gsub("\r"; "");
def nr: rtext | split("<!-- 이슈 세션 보고 -->") | if length > 1 then .[0] + ((.[1:] | join("") | split("<!-- /이슈 세션 보고 -->"))[1:] | join("")) else (.[0] // "") end;
def part(h): rtext | (split("<!-- 이슈 세션 보고 -->")[1] // "") | (split("<!-- /이슈 세션 보고 -->")[0] // "") | (split("\n### " + h + "\n")[1] // "") | (split("\n### ")[0] // "") | [split("\n")[] | select(startswith(">")) | ltrimstr(">") | ltrimstr(" ") | select(length > 0)] | join(" · ");
'
# shellcheck disable=SC1091
. "$HERE/gh-lib.sh" || die "GitHub 준비 실패"
# 로그인 · 권한 · 계정 확인은 아래 cache_owner_ok 정의 뒤에서 한다 (#1093)

# ---- 충돌 임시 PR 짝 (#496 · 지침 3.10 · 3.15) — brief · approve 가 같은 판정을 쓴다
# temp_pair_ok <임시 HEAD> <이슈 HEAD> — conflict/<번호>-qa 를 qa+prod 짝의 qa 쪽으로 받아도 되면 0 · 아니면 1 + PAIR_WHY
# 임시 HEAD 는 부모가 「이슈 HEAD + origin/qa 에 있는 커밋」 둘인 머지 커밋 하나이고, qa 에 실제 들어가는 것(qa 부모 → 임시 HEAD)이 모두 AI 도구 파일이어야 한다.
# GitHub 파일 목록은 쓰지 않는다(공통 조상이 여럿이면 다른 이슈 변경이 섞임 · #459). 부르기 전에 origin/qa · 두 커밋을 가져온다.
temp_pair_ok() {
  local c p1 p2 extra files
  PAIR_WHY=""
  read -r c p1 p2 extra <<<"$(git rev-list --parents -n 1 "$1" 2>/dev/null)"
  [ -n "$p2" ] && [ -z "$extra" ] && [ "$p1" = "$2" ] || { PAIR_WHY="임시 브랜치가 「이슈 HEAD + qa 머지 커밋 1개」가 아님"; return 1; }
  git merge-base --is-ancestor "$p2" origin/qa 2>/dev/null || { PAIR_WHY="임시 브랜치가 머지한 커밋이 origin/qa 에 없음"; return 1; }
  files="$(git -c core.quotePath=false diff --no-renames --name-only "$p2" "$1" 2>/dev/null)" || { PAIR_WHY="임시 브랜치 변경을 읽지 못함"; return 1; }
  tool_only_files <<<"$files" || { PAIR_WHY="qa 에 들어가는 변경 — $TOOL_WHY"; return 1; }
}
# ---- 승인 직전 재확인 (#502) — pr.sh 가 PR 을 올릴 때 한 검사는 그 뒤의 push · 손으로 만든 PR 에는 없으므로 승인할 SHA 로 다시 한다 ----
# recheck <PR 번호> <대상> <머리 브랜치> <SHA> — 0 통과 · 1 거부(사유 RECHECK_WHY). 조회 · 검사 실행 실패도 거부(fail-closed)
# PAIRDRY=1 — qa+prod 의 사전 점검(--dry-run)에서만: 같은 실행이 qa 를 먼저 머지하므로 「qa 에 있음」을 아직 보지 않는다
PAIRDRY=0; [ "$DRY" != 1 ] || PAIRDRY="${REVIEW_PAIR_DRY:-0}"
# 검사 스크립트는 origin/prod 판을 꺼내 쓴다 (check-mix 는 같은 폴더의 gh-lib.sh 를 불러 씀)
# 승인 직전 재확인은 방금 이 레포에 받은 것(fetch_all)을 본다 — WSL 복사본으로 옮기지 않는다(WSL_COPY=0 · #1404)
# 같은 실행에서 origin/prod 커밋이 같으면 다시 꺼내지 않는다(#1284 · 카드마다 여러 번 불림) — 꺼낸 커밋은 파일(.sha)에 적는다(하위 셸에서 불려도 이어 쓰도록).
# 승인 중 prod 가 바뀌면(커밋이 다름) 새로 꺼낸다. 꺼내다 실패하면 표식이 없어 다음에 처음부터 다시 꺼낸다.
prod_tools() {
  local f d="$TMP/prod-tools" s
  s="$(git rev-parse --verify --quiet "origin/prod^{commit}" 2>/dev/null)" || return 1
  [ -n "$s" ] || return 1
  if [ -s "$d/.sha" ] && [ "$(cat "$d/.sha" 2>/dev/null)" = "$s" ]; then return 0; fi
  mkdir -p "$d" || return 1
  rm -f "$d/.sha"
  for f in check-mix.sh check-security.sh gh-lib.sh; do git show "$s:scripts/$f" > "$d/$f" 2>/dev/null || return 1; done
  printf '%s\n' "$s" > "$d/.sha"
}
# 검사 결과 재사용은 qa+prod 부모 실행이 만든 캐시 폴더일 때만 (1장 9 — 밖에서 환경변수로 폴더를 넣어 검사를 건너뛰게 못 하도록)
# 부모가 폴더에 표식($$)을 쓰고, 하위 실행은 표식이 자기 부모 프로세스($PPID · $(…) 안이면 그 위)와 같을 때만 쓴다. 아니면 무시하고 검사한다.
ppid_of() { local v; v="$(cat "/proc/$1/ppid" 2>/dev/null)" || v=""; [ -n "$v" ] || v="$(awk '{print $4}' "/proc/$1/stat" 2>/dev/null)"; [ -n "$v" ] || v="$(ps -o ppid= -p "$1" 2>/dev/null | tr -d ' ')"; printf '%s' "$v"; }
cache_owner_ok() {
  local own up
  [ -n "${REVIEW_CHECK_CACHE:-}" ] && [ -d "$REVIEW_CHECK_CACHE" ] && [ -s "$REVIEW_CHECK_CACHE/owner" ] || return 1
  own="$(cat "$REVIEW_CHECK_CACHE/owner" 2>/dev/null)"; [[ "$own" =~ ^[0-9]+$ ]] && [ "$own" -gt 1 ] || return 1   # 1 이하는 거부 — 셸 위 부모가 1 로 읽히는 PC 에서 가짜 폴더(표식 1)가 통과하지 않게
  # 한계: 바깥 셸이 자기 $$ 를 표식으로 쓰고 이 스크립트를 직접 부르는 경우는 못 막는다 — 일부러 피하는 것은 1장 9 위반
  [ "$own" = "$PPID" ] && return 0
  up="$(ppid_of "$PPID")"; [ -n "$up" ] && [ "$own" = "$up" ]
}
# 로그인 · 권한 · 계정 확인 (#1093) — qa+prod 부모가 이미 한 결과(캐시 폴더의 auth 파일: 1줄 계정 · 2줄 perm = 권한 확인까지 함)는 하위 실행이 이어 쓴다.
# 같은 표식 검사(cache_owner_ok)를 통과할 때만 · 아니면 그대로 처음부터 확인한다(바깥에서 폴더 · 값을 넣어 로그인 · 권한 확인을 건너뛸 수 없음). 권한이 필요한 실행은 2줄이 있어야 이어 쓴다.
AUTH_REUSED=0 ME=""
if cache_owner_ok && [ -s "$REVIEW_CHECK_CACHE/auth" ]; then
  ME="$(sed -n 1p "$REVIEW_CHECK_CACHE/auth" 2>/dev/null)"
  if [[ "$ME" =~ ^[A-Za-z0-9-]+$ ]] && { [ "$DRY" = 1 ] || [ "$(sed -n 2p "$REVIEW_CHECK_CACHE/auth" 2>/dev/null)" = perm ]; }; then AUTH_REUSED=1; else ME=""; fi
fi
if [ "$AUTH_REUSED" = 0 ]; then
  gh_auth_check || exit 2
  case "$CMD" in approve|reject|hold) [ "$DRY" = 1 ] || gh_need_perm maintain "qa · prod PR $CMD(릴리스 담당)" || exit 2 ;; esac
  ME="$(gh_ api user --jq .login)" || die "로그인 계정을 읽지 못했습니다"
fi
# 같은 한 번의 실행 안에서 git fetch 를 이어 쓴다 (#1093) — 한 PR 을 처리하는 동안(분류 → 재확인) 한 번만 가져오고, PR 이 바뀌면(앞 장이 머지돼 origin 이 바뀜) 다시 가져온다.
# 사전 확인(--dry-run) 둘째 패스는 qa+prod 부모가 첫 패스 직후 남긴 표식(fetch-ok)이 있을 때만 첫 PR 의 fetch 를 이어 쓴다(머지 전이라 origin 이 안 바뀜 · 표식 검사는 위와 같음 · 부모가 실제 머지 전에 지움).
FETCH_DONE=0 PRESET_FETCH=0
if [ "$DRY" = 1 ] && cache_owner_ok && [ -e "$REVIEW_CHECK_CACHE/fetch-ok" ]; then PRESET_FETCH=1; fi
fetch_all() {   # origin 의 모든 브랜치 · 정리(prune) — 이미 이번 PR 에서 가져왔으면 건너뜀
  [ "$FETCH_DONE" = 1 ] && return 0
  git fetch --quiet --prune origin 2>/dev/null || return 1
  FETCH_DONE=1
  stack_data_reset 2>/dev/null || true   # 브랜치 · 기준이 바뀌었을 수 있어 이어 쌓기 확인의 원자료를 다시 받는다(#1246)
  if [ "$DRY" = 1 ] && cache_owner_ok; then : > "$REVIEW_CHECK_CACHE/fetch-ok" 2>/dev/null || true; fi
  return 0
}
# merge_retry <PR 번호> <SHA> — 머지 명령. 실패하면(일시 오류든 아니든) 정해진 간격만큼 기다린 뒤 PR 상태 · HEAD 를 한 번 읽어 판정한다 (#943 · #1093 — 응답이 끊겨도 GitHub 는 머지했을 수 있다)
#   MERGED + 고른 SHA → 성공(0 · 소스 브랜치 삭제 대상이면 남았는지 확인해 지움 — 못 지우면 MERGE_DEL_FAIL=1) · MERGED + 다른 HEAD → 1 · OPEN → 일시 오류면 같은 명령을 다시(정한 횟수 MERGE_TRIES · 기본 4) · 아니면 다시 머지하지 않고 1
#   읽지 못하면(API) git 으로 한 번 더: 승인 전에 대상에 없던 SHA(PRE_IN_BASE=1)가 fetch 뒤 대상에 들어 있으면 머지된 것 · 그래도 모르면 2(머지 여부 확인 못 함 — 부르는 쪽이 멈추고 보고)
#   실패 이유는 MERGE_WHY(다시 읽은 상태) · 오류 원문은 $TMP/merge.err
merge_ok_after() {   # <SHA> — 머지가 끝난 것으로 확인된 뒤: 머지 명령이 도중에 끊겼으면 --delete-branch 가 안 됐을 수 있다 — 원격 브랜치가 남았고 머지한 HEAD 와 같을 때만 지우고, 다르거나 못 지우면 알린다
  local want="$1" rp rsha
  echo "#${iss:-?} → $base (PR #$n): 머지 오류 뒤 다시 확인하니 이미 머지됨 (HEAD ${want:0:7}) — 이어 감"
  if [ "${#DEL[@]}" -gt 0 ]; then
    rsha="$(git ls-remote origin "refs/heads/$hr" 2>/dev/null | cut -f1)"
    if [ -n "$rsha" ]; then
      if [ "$rsha" = "$want" ]; then rp="$(gh_repo 2>/dev/null)" && gh_ api -X DELETE "repos/$rp/git/refs/heads/$hr" >/dev/null 2>&1 || MERGE_DEL_FAIL=1
      else MERGE_DEL_FAIL=1; fi
    fi
  fi
}
merge_retry() {
  local n="$1" want="$2" try=1 max="${MERGE_TRIES:-4}" st="" hd="" transient unk
  MERGE_DEL_FAIL=0 MERGE_WHY=""
  while :; do
    gh_ pr merge "$n" --merge --match-head-commit "$want" "${GH_MERGE_MSG[@]}" "${DEL[@]}" >/dev/null 2>"$TMP/merge.err" && return 0
    transient=0 unk=0
    grep -qiE 'HTTP 50[0-9]|Something went wrong|already in progress|Bad Gateway|Service Unavailable|Gateway Time-?out' "$TMP/merge.err" && transient=1
    sleep "$((try * ${MERGE_RETRY_WAIT:-10}))"   # 오류 종류와 상관없이 같은 간격으로 기다린 뒤 읽는다(진행 중이던 머지가 끝날 시간)
    st="" hd=""; IFS=$'\t' read -r st hd <<<"$(gh_ pr view "$n" --json state,headRefOid --jq '[.state,.headRefOid]|@tsv' 2>/dev/null)"
    if [ "$st" = MERGED ]; then
      [ "$hd" = "$want" ] || { MERGE_WHY="다시 읽은 상태 MERGED · HEAD ${hd:0:7} — 고른 것(${want:0:7})과 다름"; return 1; }
      merge_ok_after "$want"; return 0
    fi
    if [ -z "$st" ] || [ -z "$hd" ]; then   # API 로 못 읽음 — git 으로 한 번 더 (승인 전에 대상에 없었던 SHA 만)
      unk=1
      if [ "${PRE_IN_BASE:-0}" = 1 ] && git fetch --quiet origin "$base" 2>/dev/null && { stack_data_reset 2>/dev/null || true; }; then
        if git merge-base --is-ancestor "$want" "origin/$base" 2>/dev/null; then merge_ok_after "$want"; return 0; fi
        unk=0; MERGE_WHY="PR 상태는 읽지 못했고 git 으로는 고른 SHA 가 $base 에 없음"
      fi
    else
      MERGE_WHY="다시 읽은 상태 $st · HEAD ${hd:0:7}"
    fi
    if [ "$transient" = 1 ] && [ "$try" -lt "$max" ]; then try=$((try + 1)); continue; fi   # 일시 오류만 다시 시도 — 마지막 시도도 다시 읽은 뒤에 판정한다
    [ "$unk" = 1 ] && return 2
    return 1
  done
}
# 쌓은 이슈 qa PR 의 빌드 확인 (#1205) — 앞 장이 qa 에 들기 전에 올린 PR 은 pr.sh 가 빌드 확인을 건너뛰었다(앞 장이 빠진 qa 로는 헛결과). 머지 직전에 그때의 qa 와 합친 결과로 돌린다.
# 돌리는 때(qa · issue/ 브랜치): git 으로 봐서 쌓은 이슈(이 브랜치의 커밋 가운데 다른 이슈 번호가 있음)면 본문과 관계없이 늘 돌린다 — 본문의 「통과」 글을 읽어 건너뛰지 않는다.
#   쌓은 것으로 안 보여도(앞 장이 prod 까지 들어감) 본문 빌드 줄이 「빌드 확인: 승인 때 확인」 이거나 「빌드 확인: qa 머지 결과 실패」면 돌린다. 그 밖(쌓지 않은 이슈)은 돌리지 않는다. git · 본문을 읽지 못하면 통과가 아니라 멈춤.
# 0 통과(돌릴 필요 없음 포함 · 돌렸으면 GATE_PASSLINE 에 본문에 쓸 통과 줄 — 머지가 끝난 뒤에만 쓴다) · 1 머지하지 않고 멈춤 — GATE_KIND: fail(check-build.sh 가 「검사 결과: 실패」 — 본문 줄을 「실패」로) · retry(빌드 중 qa 가 바뀜 — 같은 명령을 다시) · stop(판정 못 함 — 종료 코드 2 · 네트워크 · 검사 폴더 오류 · git · 본문 읽기 실패 · 여기서 합치니 충돌 · 본문은 그대로).
# 빌드는 늘 지금의 origin/qa 와 승인한 HEAD 를 여기서 합친 결과(git merge-tree · 충돌 없을 때만) 한 길로 한다(#1284) — GitHub 의 머지 결과(refs/pull/N/merge)는 앞 장이 방금 머지된 직후 옛 qa 기준으로 남아 기다려도 다시 계산되지 않아(PR 을 닫았다 열어야 했음) 쓰지 않는다.
# 합친 트리(GATE_LOCAL_TREE) · 그때의 qa(GATE_LOCAL_QA)를 남기고, 머지 뒤 gate_after_merge 가 실제 머지 커밋과 견준다.
GATE_WHY="" GATE_KIND="" GATE_PASSLINE="" GATE_LOCAL_TREE="" GATE_LOCAL_QA="" GATE_AFTER_WHY=""
gate_body_line() {   # gate_body_line <PR> <새 빌드 줄(「- 」 없이)> — 본문의 「- 빌드 확인:」 줄을 바꿔 씀 · 줄이 없으면 「## 검사 결과」 절 맨 끝에 넣음 · 절도 없으면 쓰지 않고 2 · 읽기 · 쓰기 실패는 1
  local old
  old="$(gh_ pr view "$1" --json body --jq '.body // ""' 2>/dev/null)" || return 1
  printf '%s\n' "$old" | awk -v nl="- $2" '
    { l = $0; sub(/\r$/, "", l); line[++n] = $0 }
    END {
      for (i = 1; i <= n; i++) { l = line[i]; sub(/\r$/, "", l); if (index(l, "- 빌드 확인:") == 1) { hit = i; break } }
      if (!hit) {
        for (i = 1; i <= n; i++) { l = line[i]; sub(/\r$/, "", l); if (l == "## 검사 결과") { sec = i; break } }
        if (!sec) exit 2
        hit = sec; for (i = sec + 1; i <= n; i++) { l = line[i]; sub(/\r$/, "", l); if (index(l, "## ") == 1) break; if (l ~ /^- /) hit = i }
        ins = 1
      }
      for (i = 1; i <= n; i++) { if (i == hit && !ins) print nl; else print line[i]; if (i == hit && ins) print nl }
    }' > "$TMP/gate-body.md"; local rc=$?
  [ "$rc" = 0 ] || return "$rc"
  gh_ pr edit "$1" --body-file "$TMP/gate-body.md" >/dev/null 2>&1
}
stack_build_gate() {   # stack_build_gate <PR> <머리 브랜치> <승인한 HEAD> <이슈>
  local n="$1" hr="$2" sha="$3" iss="$4" body subj foreign=0 mc="" qa out rc line
  GATE_WHY="" GATE_KIND="" GATE_PASSLINE="" GATE_LOCAL_TREE="" GATE_LOCAL_QA="" GATE_AFTER_WHY=""
  [[ "$hr" == issue/* ]] && [ -n "$iss" ] || return 0
  subj="$(git log --no-merges --format=%s "origin/$hr" "^origin/prod" 2>/dev/null)" || { GATE_WHY="이슈 브랜치의 커밋을 읽지 못해 쌓은 이슈인지 알 수 없음"; GATE_KIND=stop; return 1; }
  if [ -n "$subj" ] && grep -qvE "^#$iss([^0-9]|\$)" <<< "$subj"; then foreign=1; fi
  body="$(gh_ pr view "$n" --json body --jq "$JQ_REP"'nr' 2>/dev/null)" || { GATE_WHY="PR 본문을 읽지 못해 빌드 확인 여부를 알 수 없음"; GATE_KIND=stop; return 1; }
  if [ "$foreign" = 0 ] && ! grep -qE -- '^- 빌드 확인: (승인 때 확인|qa 머지 결과 실패)' <<< "$body"; then return 0; fi
  # 지금의 qa 와 승인한 HEAD 를 여기서 합친 결과 한 길로 빌드한다(#1284 · 브랜치 · 작업 폴더는 바꾸지 않음). GitHub 의 머지 결과(refs/pull/N/merge)는 앞 장이 방금 머지된 직후 옛 qa 기준으로 남아 기다려도 다시 계산되지 않았다 — 쓰지 않는다.
  # fetch 직후의 origin/qa 와 승인한 HEAD 를 고정해 합치고, 충돌 없이 합쳐질 때(종료 0)만 쓴다. 실제 머지는 그대로 GitHub 이 한다 — 머지 뒤 실제 머지 커밋이 빌드한 것과 같은지 견준다(GATE_LOCAL_TREE · gate_after_merge).
  local lt lrc=0
  git fetch --quiet origin qa 2>/dev/null || { GATE_KIND=stop; GATE_WHY="origin/qa 를 다시 읽지 못해 합친 결과를 만들지 못함"; return 1; }
  qa="$(git rev-parse --verify --quiet origin/qa)" || qa=""
  [ -n "$qa" ] && git cat-file -e "$sha^{commit}" 2>/dev/null || { GATE_KIND=stop; GATE_WHY="origin/qa 또는 승인한 HEAD 커밋을 읽지 못해 합친 결과를 만들지 못함"; return 1; }
  lt="$(git merge-tree --write-tree "$qa" "$sha" 2>/dev/null)" || lrc=$?
  lt="${lt%%$'\n'*}"
  if [ "$lrc" = 1 ]; then GATE_KIND=stop; GATE_WHY="지금의 qa(${qa:0:7})와 승인한 HEAD(${sha:0:7})를 합치면 충돌 — 머지하지 않음 (conflict/ 임시 브랜치로 · 3.15)"; return 1; fi
  [ "$lrc" = 0 ] && [[ "$lt" =~ ^[0-9a-f]{40,64}$ ]] || { GATE_KIND=stop; GATE_WHY="지금의 qa 와 승인한 HEAD 를 합친 결과를 만들지 못함(git merge-tree 종료 코드 $lrc — git 2.38 이상 필요)"; return 1; }
  mc="$(git -c user.name=review-gate -c user.email=review-gate@localhost commit-tree "$lt" -p "$qa" -p "$sha" -m "승인 때 빌드 확인용 합친 결과 (PR #$n)" 2>/dev/null)" || mc=""
  [ -n "$mc" ] || { GATE_KIND=stop; GATE_WHY="합친 결과의 커밋을 만들지 못함(git commit-tree)"; return 1; }
  GATE_LOCAL_TREE="$lt" GATE_LOCAL_QA="$qa"
  echo "#$iss 승인 때 빌드 확인 (PR #$n): 지금의 qa(${qa:0:7})와 승인한 HEAD(${sha:0:7})를 여기서 합친 결과(${mc:0:7}) — 머지 뒤 실제 머지 결과와 견줌"
  out="$(bash "$HERE/check-build.sh" "$mc" origin/qa 2>&1)"; rc=$?
  if [ "$rc" != 0 ]; then
    printf '%s\n' "$out" | tail -30 >&2
    if [ "$rc" = 1 ] && grep -qF '검사 결과: 실패' <<< "$out"; then   # 정말 깨졌을 때만 「실패」 — 본문 줄을 바꿔 다음 카드가 🔴
      GATE_KIND=fail; GATE_WHY="승인 때 빌드 확인 실패 — 앞 장이 든 qa 와 합친 결과가 깨짐"
      gate_body_line "$n" "빌드 확인: qa 머지 결과 실패 (승인 때 확인 · 앞 장이 든 qa 와 합친 결과 — 고친 뒤 pr.sh 를 다시 실행하면 풀림)"; [ "$?" = 0 ] || echo "주의: PR #$n 본문의 빌드 줄을 「실패」로 바꾸지 못함" >&2
    else GATE_KIND=stop; GATE_WHY="빌드 확인을 판정하지 못함(종료 코드 $rc · 검사 폴더 · 네트워크 · 인자 오류일 수 있음 — 깨졌다는 뜻이 아님)"; fi
    return 1
  fi
  line="$(printf '%s\n' "$out" | tail -1)"; printf '%s\n' "$line"
  git fetch --quiet origin qa 2>/dev/null || { GATE_KIND=stop; GATE_WHY="빌드 뒤 origin/qa 를 다시 읽지 못함"; return 1; }
  [ "$(git rev-parse --verify --quiet origin/qa)" = "$qa" ] || { GATE_KIND=retry; GATE_WHY="빌드하는 동안 qa 가 바뀜 — 실패가 아님 · 합친 결과가 달라져 머지하지 않음 · 잠시 뒤 같은 명령을 다시"; return 1; }
  GATE_PASSLINE="빌드 확인: qa 머지 결과 · ${line#검사 결과: } (승인 때 합쳐 돌림 · qa ${qa:0:7})"   # 본문에는 머지가 끝난 뒤에만 쓴다
  return 0
}
# gate_after_merge <승인한 HEAD> — 승인 때 빌드 확인을 돌린 장만(GATE_LOCAL_TREE): 머지 뒤 origin/qa 에서 이 HEAD 를 들인 머지 커밋을 찾아 빌드한 것과 같은지 본다.
# 0 같음(또는 견줄 것 없음) · 1 다르거나 견주지 못함(GATE_AFTER_WHY) — 머지는 이미 끝난 뒤라 되돌리지 않고 알리기만 한다(통과 줄은 쓰지 않음)
gate_after_merge() {
  local sha="$1" m="" c
  GATE_AFTER_WHY=""
  [ -n "$GATE_LOCAL_TREE" ] || return 0
  git fetch --quiet origin qa 2>/dev/null || { GATE_AFTER_WHY="머지 뒤 origin/qa 를 읽지 못해 실제 머지 결과와 견주지 못함"; return 1; }
  for c in $(git rev-list --first-parent --merges -n 30 origin/qa 2>/dev/null); do
    [ "$(git rev-parse --verify --quiet "$c^2" 2>/dev/null)" = "$sha" ] && { m="$c"; break; }
  done
  [ -n "$m" ] || { GATE_AFTER_WHY="머지 뒤 origin/qa 에서 이 HEAD 를 들인 머지 커밋을 찾지 못해 견주지 못함"; return 1; }
  [ "$(git rev-parse --verify --quiet "$m^1" 2>/dev/null)" = "$GATE_LOCAL_QA" ] || { GATE_AFTER_WHY="실제 머지(${m:0:7})가 빌드 때의 qa(${GATE_LOCAL_QA:0:7})가 아닌 다른 qa 위에 됨"; return 1; }
  [ "$(git rev-parse --verify --quiet "$m^{tree}" 2>/dev/null)" = "$GATE_LOCAL_TREE" ] || { GATE_AFTER_WHY="실제 머지 결과(${m:0:7})의 내용이 빌드한 것과 다름"; return 1; }
  return 0
}
recheck() {
  local n="$1" base="$2" hr="$3" sha="$4" cached=0 ckey res line iss="" ib="" bsha m mbase=origin/prod refs lastq rc out tmpa=() bbody bdoc bnow bst
  RECHECK_WHY=""; BUNDLE_WITH=""
  if [[ "$hr" =~ ^(issue|hotfix)/([0-9]+)- ]]; then iss="${BASH_REMATCH[2]}"; ib="$hr"
  elif [ "$base" = qa ] && [[ "$hr" =~ ^conflict/([0-9]+)-qa$ ]]; then iss="${BASH_REMATCH[1]}"
  else RECHECK_WHY="$hr → $base 는 승인할 수 없는 브랜치 — qa 는 issue/ · hotfix/ · conflict/<번호>-qa · prod 는 issue/ · hotfix/ 만"; return 1; fi
  fetch_all || { RECHECK_WHY="git fetch 실패 — 확인하지 못함"; return 1; }
  [ "$(git rev-parse --verify --quiet "origin/$hr")" = "$sha" ] || { RECHECK_WHY="origin/$hr 가 승인하려는 커밋이 아니거나 없음"; return 1; }
  if [ -z "$ib" ]; then   # 충돌 임시 PR — 그 이슈의 브랜치가 하나여야 한다
    ib="$(git for-each-ref --format='%(refname:short)' "refs/remotes/origin/issue/$iss-*" "refs/remotes/origin/hotfix/$iss-*")" || ib=""
    ib="${ib#origin/}"
    [ -n "$ib" ] && [[ "$ib" != *$'\n'* ]] || { RECHECK_WHY="#$iss 의 이슈 브랜치(issue/ · hotfix/)가 없거나 여럿"; return 1; }
    tmpa=(--temp "$hr" --target qa)
  fi
  # 이미 prod 에 머지된 브랜치의 qa PR(핫픽스 역반영 등) — 기준을 prod 에 들인 머지 커밋의 첫 부모로 (origin/prod 로 보면 「커밋 없음」)
  bsha="$(git rev-parse --verify --quiet "origin/$ib")" || { RECHECK_WHY="origin/$ib 를 찾을 수 없음"; return 1; }
  if [ "$base" = qa ] && git merge-base --is-ancestor "$bsha" origin/prod 2>/dev/null; then
    m="$(git rev-list --topo-order --reverse --ancestry-path --merges "$bsha..origin/prod")" || m=""
    m="${m%%$'\n'*}"
    [ -n "$m" ] || { RECHECK_WHY="prod 에 들어간 머지 커밋을 찾지 못함"; return 1; }
    mbase="$m^1"
  fi
  # 같은 입력(이슈 브랜치 · 기준 · 임시 브랜치 · 커밋)으로 이미 통과한 혼입 · 보안 검사는 다시 돌리지 않는다 (#662) — qa+prod 한 카드의 사전 확인 · 실제 실행이 한 번만 검사하게.
  # 통과만 남기고(실패는 남기지 않아 fail-closed) · 캐시 폴더는 qa+prod 실행이 만들어 넘긴다. 입력에 커밋 · 기준(origin/prod · 임시 PR 이면 origin/qa)이 들어 있어 바뀌면 다시 돌린다.
  ckey=""
  if cache_owner_ok; then
    ckey="$(printf '%s\n' "$iss" "$ib" "$bsha" "$mbase" "$(git rev-parse --verify --quiet "$mbase")" "$hr" "$sha" \
      "$([ "${#tmpa[@]}" = 0 ] || git rev-parse --verify --quiet origin/qa)" | git hash-object --stdin 2>/dev/null)" || ckey=""
    if [ -n "$ckey" ] && [ -s "$REVIEW_CHECK_CACHE/$ckey" ]; then
      sed "s/재확인 (PR #[0-9]*)/재확인 (PR #$n)/" "$REVIEW_CHECK_CACHE/$ckey"; cached=1   # 앞 PR 번호가 아니라 지금 PR 번호로 (#790)
    fi
  fi
  if [ "$cached" != 1 ]; then
  prod_tools || { RECHECK_WHY="origin/prod 의 검사 스크립트를 꺼내지 못함"; return 1; }
  out="$(NO_FETCH=1 WSL_COPY=0 bash "$TMP/prod-tools/check-mix.sh" "$ib" "$iss" --base "$mbase" "${tmpa[@]+"${tmpa[@]}"}" 2>&1)"; rc=$?
  [ "$rc" = 0 ] || { printf '%s\n' "$out" >&2; RECHECK_WHY="혼입 검사 실패 (종료 코드 $rc)"; return 1; }
  out="$(NO_FETCH=1 WSL_COPY=0 bash "$TMP/prod-tools/check-security.sh" "$ib" --base "$mbase" 2>&1)"; rc=$?
  [ "$rc" = 0 ] || { printf '%s\n' "$out" >&2; RECHECK_WHY="보안 검사 실패 (종료 코드 $rc)"; return 1; }
  # 「확인」 항목은 거부하지 않고 보여 주기만
  res="$(grep -F '[확인]' <<< "$out" || true)"
  [ -z "$res" ] || printf '%s\n' "$res"
  line="#$iss 재확인 (PR #$n): 혼입 검사 통과 · ${out##*$'\n'}"
  echo "$line"
  [ -z "$ckey" ] || { [ -z "$res" ] || printf '%s\n' "$res"; printf '%s\n' "$line (앞에서 한 검사 결과 재사용)"; } > "$REVIEW_CHECK_CACHE/$ckey" 2>/dev/null || true
  fi
  # 이어 쌓기 (#1141) — 다른 이슈 커밋이 든 브랜치(앞 이슈 위에 쌓은 것)는 선행 이슈 커밋이 대상(qa · prod)에 먼저 있어야 승인한다. 승인 직전에 다시 보므로
  # 같은 명령으로 여러 장을 승인할 때 앞 장이 방금 머지된 것이 반영된다(PR 마다 fetch). 이어 쌓지 않은 이슈는 본문을 읽지 않는다. 판정은 origin/prod 판 gh-lib.sh(없으면 통과시키지 않음).
  # --dry-run 은 앞 장이 아직 머지 전이라 알리기만 한다
  # 묶음 PR (#1456 · pr.sh --bundle) — prod PR 에서만 본문의 「함께 들어가는 이슈」 절을 읽는다(qa PR 본문에 같은 절이 있어도 보지 않음). 절이 있으면 쌓였든 아니든
  # 번호 집합이 지금 커밋으로 다시 센 것(bundle_now)과 똑같을 때만 통과 — 사람이 카드에서 본 목록 = 들어가는 것. 깨진 절(둘 이상 · 끝 표시 없음 · 번호 없음) · 다른 목록 · 읽지 못함은 거부
  if [ "$base" = prod ]; then
    bbody="$(gh_ pr view "$n" --json body --jq '.body // ""' 2>/dev/null)" || { RECHECK_WHY="PR 본문을 읽지 못해 묶음인지 알 수 없음"; return 1; }
    bdoc="$(bundle_parse "$bbody")"; bst=$?
    case "$bst" in
      3) ;;
      0) bnow="$(bundle_now "$sha" "$iss" 2>&1)" || { RECHECK_WHY="묶음 — 품은 이슈를 커밋으로 세지 못함${bnow:+ · $bnow}"; return 1; }
         bdoc="$(tr '\n' ' ' <<< "$bdoc")"; bdoc="${bdoc% }"; bnow="$(tr '\n' ' ' <<< "$bnow")"; bnow="${bnow% }"
         [ "$bdoc" = "$bnow" ] || { RECHECK_WHY="묶음 — PR 본문의 함께 들어가는 이슈(#${bdoc// / #})가 지금 품은 이슈($([ -n "$bnow" ] && printf '#%s' "${bnow// / #}" || printf 없음))와 다름 · pr.sh … prod --bundle 을 다시 실행해 본문을 맞춘 뒤 카드를 다시"; return 1; }
         BUNDLE_WITH="$bnow"; echo "#$iss 묶음: 함께 들어가는 앞 이슈 $(wc -w <<< "$bnow" | tr -d ' ')건 — 본문 목록과 같음 (#${bnow// / #})" ;;
      *) RECHECK_WHY="묶음 — PR 본문의 「함께 들어가는 이슈」 절이 깨짐(시작 · 끝 표시가 하나씩이 아님 · 번호 없음 · 같은 번호 두 번) · pr.sh … prod --bundle 을 다시 실행해 본문을 맞춘 뒤 카드를 다시"; return 1 ;;
    esac
  fi
  local sfr=0; stack_foreign "origin/$ib" "$mbase" "$iss" || sfr=$?
  [ "$sfr" != 2 ] || { RECHECK_WHY="이어 쌓기 확인 못 함 — 커밋 목록을 읽지 못함(git 실패)"; return 1; }
  if [ "$sfr" = 0 ]; then
    pend="$(stack_call stack_pending "$ib" "$iss" "$base" 2>"$TMP/stack.err")"; rc=$?
    case "$rc" in
      0|4) ;;
      1) if [ -n "$BUNDLE_WITH" ]; then :   # 묶음 PR — 위에서 본문 목록과 지금 품은 이슈가 같음을 확인함 · 선행이 prod 에 없어도 이 한 장에 함께 들어간다
         elif [ "$DRY" = 1 ]; then echo "#$iss 이어 쌓기: 선행 #$(printf '%s' "$pend" | tr '\n' ' ')가 $base 에 아직 없음 — 사전 확인이라 알리기만 함(실제 승인에서는 앞 장이 머지된 뒤 다시 확인)"
         else RECHECK_WHY="이어 쌓기 — 선행 #$(printf '%s' "$pend" | tr '\n' ' ')의 커밋이 $base 에 아직 없음(그 이슈를 먼저 승인 · 머지)"; return 1; fi ;;
      *) RECHECK_WHY="이어 쌓기 선행 확인 못 함 — 판정 도구(origin/prod 판)가 없거나 선행을 읽지 못함: $(head -1 "$TMP/stack.err" 2>/dev/null)"; return 1 ;;
    esac
  fi
  # 핵심 규칙 (#678) — 승인할 SHA 로 직접 다시 돌린다 (캐시 · 본문 줄을 쓰지 않음). 없음 · 읽는 파일 밖 · 못 돌림은 거부
  core_recheck "$sha"
  if [ "$CORE_RC" = 2 ]; then RECHECK_WHY="핵심 규칙 점검을 하지 못함 ($CORE_WHY)"; return 1
  elif [ "$CORE_RC" = 3 ]; then :
  elif [ "$CORE_RC" = 1 ]; then RECHECK_WHY="핵심 규칙 점검 실패 — 없음 $CORE_MISS · 읽는 파일 밖 $CORE_OUTS: $CORE_DETAIL (bash scripts/guide-check.sh core --ref $sha)"; return 1; fi
  [ "$CORE_RC" = 3 ] || [ "${CORE_CHG:-0}" = 0 ] || echo "#$iss 재확인 (PR #$n): 핵심 규칙 목록이 기준(prod)과 다름 — 바뀐 줄 $CORE_CHG (카드의 🟡 에서 확인한 것)"
  # prod — 최신 QAS 에 들어 있어야 함 (hotfix 는 해당 없음 · pr.sh 와 같음)
  [ "$base" = prod ] && [[ "$hr" == issue/* ]] || return 0
  refs="$(git ls-remote --tags --refs origin 'refs/tags/QAS-*' 2>/dev/null)" || { RECHECK_WHY="QAS- 태그를 조회하지 못함"; return 1; }
  lastq="$(printf '%s\n' "$refs" | sed 's#.*refs/tags/##' | grep -E '^QAS-[0-9]{8}-[0-9]{2}$' | sort | tail -1)"
  if [ -n "$lastq" ]; then
    git rev-parse --verify --quiet "refs/tags/$lastq" >/dev/null || git fetch --quiet origin "refs/tags/$lastq:refs/tags/$lastq" 2>/dev/null \
      || { RECHECK_WHY="태그 $lastq 를 가져오지 못함"; return 1; }
    git merge-base --is-ancestor "$sha" "$lastq" 2>/dev/null; rc=$?
    [ "$rc" != 0 ] || return 0
    [ "$rc" = 1 ] || { RECHECK_WHY="최신 검수 $lastq 포함 여부를 확인하지 못함"; return 1; }
  fi
  # 예외는 카드와 같음 — AI 도구 변경이고 qa 에 들어감 (#496 · 지침 3.4-7)
  if [ "$TOOLCHG" = 1 ]; then
    [ "$PAIRDRY" != 1 ] || return 0
    git merge-base --is-ancestor "$sha" origin/qa 2>/dev/null && return 0
  fi
  RECHECK_WHY="$([ -n "$lastq" ] && echo "최신 검수 $lastq 에 없음" || echo "원격에 QAS- 태그가 없음") — 검수 먼저"
  return 1
}
# 되돌림 판정 (#435 · 지침 3.19) — 이슈 브랜치에 커밋은 있는데 prod 대비 바뀐 내용이 없음 (conflict-merge.sh 에도 같은 두 줄)
# is_revert_head <머리 브랜치> <SHA> — issue/ 는 그 SHA · conflict/<번호>-qa 는 첫 부모(이슈 HEAD) · origin/prod 는 부르기 전에 fetch
is_revert_head() {
  local r="$2"
  case "$1" in issue/*) ;; conflict/*-qa) r="$2^1" ;; *) return 1 ;; esac
  if [ -n "$(git rev-list --no-merges "origin/prod..$r" 2>/dev/null)" ] && git diff --quiet "origin/prod...$r" 2>/dev/null; then return 0; fi
  # 이어 쌓은 이슈(#1141 · 선행 끝이 하나) — 이 이슈의 커밋만 되돌렸으면 선행 끝과 내용이 같다(origin/prod 판 gh-lib.sh)
  local inum; [[ "$1" =~ ^(issue|conflict)/([0-9]+)- ]] || return 1; inum="${BASH_REMATCH[2]}"
  local fr=0; stack_foreign "$r" origin/prod "$inum" || fr=$?
  [ "$fr" != 2 ] || return 2   # 커밋 목록을 읽지 못함 — 되돌림인지 알 수 없음(#1236 · 부르는 곳이 확인 못 함으로 받음)
  [ "$fr" = 0 ] || return 1
  stack_call stack_is_revert "$r" "$inum"
}
fetch_pr_commit() { git cat-file -e "$2^{commit}" 2>/dev/null || git fetch --quiet origin "refs/pull/$1/head" 2>/dev/null || true; }   # <PR> <SHA>
# 새 API 주소 (#1284) — api_new <PR> <SHA> → API_NEW(쉼표로 이은 주소 · 없으면 빈 값) · API_MOVED(자리만 옮긴 것으로 뺀 줄 수). 입력은 $TMP/diff-<PR>
# diff 의 + 주소 줄에서 같은 글(빈칸 무시)의 - 주소 줄을 개수까지 맞춰 뺀다. 빼는 때는 하나뿐 — 주소 줄이 바뀐 파일들의 클래스 앞부분(@RequestMapping("…") 한 줄)이 기준 쪽 · 끝 쪽을 통틀어 한 가지일 때
# (이때는 새로 생긴 @RequestMapping 줄도 같은 앞부분이라 뺀다 · 기준 쪽 파일에서 그 앞부분을 실제로 읽었을 때만 — 기준에 없는 경로는 이름 바꿈의 옛 경로로 읽고, 기준 쪽을 하나도 못 읽으면 빼지 않음). 앞부분이 둘 이상 · 없는 파일이 섞임 · 못 읽는 표기(상수 · value= · 여러 줄) · git 실패면 빼지 않고 + 주소 줄을 전부 띄운다. + 주소 줄이 없으면 바로 끝.
API_NEW="" API_MOVED=0
api_new() {
  local n="$1" sha="$2" d="$TMP/diff-$1" a="$TMP/api-$1" base pf="" one=1 bp=0 k o nw side v
  API_NEW="" API_MOVED=0
  [ -s "$d" ] && grep -qE '^\+.*@(Get|Post|Put|Delete|Patch|Request)Mapping' "$d" || return 0
  awk '/^diff --git /{o=""; w=""} /^--- /{o=substr($0,5); next} /^\+\+\+ /{w=substr($0,5); next}
       /^[+-].*@(Get|Post|Put|Delete|Patch|Request)Mapping/{ t=substr($0,2); gsub(/[ \t\r]/,"",t); print substr($0,1,1) "\t" t; if (!((o,w) in f)) { f[o,w]=1; print "F\t" o "\t" w } }' "$d" > "$a"
  fetch_pr_commit "$n" "$sha"
  base="${MOVEBASE[$n]:-}"; [ -n "$base" ] || base="$(git merge-base origin/prod "$sha" 2>/dev/null)" || base=""
  [ -n "$base" ] && git cat-file -e "$base^{commit}" 2>/dev/null && git cat-file -e "$sha^{commit}" 2>/dev/null || one=0
  while [ "$one" = 1 ] && IFS=$'\t' read -r k o nw; do
    [ "$k" = F ] || continue
    for side in "$base:${o#a/}" "$sha:${nw#b/}"; do
      case "$side" in *:/dev/null) continue ;; esac
      if [ "${side%%:*}" = "$base" ] && ! git cat-file -e "$side" 2>/dev/null; then   # 기준에는 그 경로가 없음 — 이 이슈가 옮긴 파일이면 옛 경로로 읽는다(이름 바꿈으로 잡힐 때만)
        v="$(git -c core.quotePath=false diff -M --name-status --diff-filter=R "$base" "$sha" 2>/dev/null | awk -F'\t' -v p="${side#*:}" '$3 == p { print $2; exit }')" || v=""
        [ -n "$v" ] || continue; side="$base:$v"
      fi
      git cat-file -e "$side" 2>/dev/null || continue   # 그쪽에는 그 경로가 없음(이 이슈 안에서 생겼다 없어진 파일) — 있는 쪽만 읽는다
      v="$(git show "$side" 2>/dev/null | grep -F '@RequestMapping' | tr -d ' \t\r')" || v=""
      [[ "$v" =~ ^@RequestMapping\(\"[^\"]*\"\)$ ]] && { [ -n "$pf" ] || pf="$v"; [ "$pf" = "$v" ]; } || { one=0; break; }
      [ "${side%%:*}" != "$base" ] || bp=1
    done
  done < "$a"
  [ "$bp" = 1 ] || one=0   # 기준 쪽 앞부분을 하나도 못 읽음(새 컨트롤러만 더함 등) — 원래 있던 주소라고 볼 근거가 없어 아무것도 빼지 않는다
  # 앞부분을 하나도 못 읽었거나, diff 에 그 앞부분과 다른 @RequestMapping 줄(+ · -)이 하나라도 있으면 빼지 않는다
  [ -n "$pf" ] && awk -F'\t' -v pf="$pf" '$1 != "F" && $2 ~ /^@RequestMapping/ && $2 != pf { b = 1 } END { exit b }' "$a" || one=0
  v="$(awk -F'\t' -v one="$one" '$1=="-"{m[$2]++} $1=="+"{p[++c]=$2}
    END { for (i=1;i<=c;i++) { t=p[i]; if (one && t ~ /^@RequestMapping/) mv++; else if (one && m[t]>0) { m[t]--; mv++ } else print t }; print "=" mv+0 }' "$a")"
  API_MOVED="${v##*=}"
  # 남은 줄의 주소 — 따옴표 안의 글. 경로 글자가 없는 줄(@PostMapping 만)도 새 주소이므로 버리지 않고 표기 그대로 보인다(앞부분을 읽었으면 붙여서 — 예: @PostMapping /api/posts)
  pf="${pf#@RequestMapping(\"}"; pf="${pf%\")}"; [ "$one" = 1 ] || pf=""
  API_NEW="$(grep -v '^=' <<< "$v" | while IFS= read -r k; do [ -n "$k" ] || continue; o="$(grep -oE '"[^"]*"' <<< "$k" | tr -d '"' | paste -sd, -)" || o=""; printf '%s\n' "${o:-${k%%(*}${pf:+ $pf}}"; done | paste -sd, - || true)"
}
# 명령 줄만 바뀐 package.json (#1364) — scripts_only <PR> <SHA> <경로>: 맨 바깥의 "scripts" 묶음을 뺀 나머지가 같으면 0(「라이브러리 변경」을 띄우지 않음).
# 나머지(dependencies · devDependencies · overrides · engines 등)가 하나라도 다르거나 읽지 못하면(새 파일 · 지운 파일 · 깨진 JSON) 1 — 지금처럼 띄운다. 기준은 옮기기 판정과 같다.
pj_rest() {   # pj_rest <package.json> → 「scripts」를 뺀 글자 묶음을 한 줄에 하나(빈칸 · 쉼표는 빼고) · 읽지 못하면 1
  LC_ALL=C awk '
    { s = s $0 "\n" }
    END {
      len = length(s); i = 1
      while (i <= len) {
        c = substr(s, i, 1)
        if (c ~ /[ \t\r\n,]/) { i++; continue }
        if (c == "\"") { j = i + 1; while (j <= len) { d = substr(s, j, 1); if (d == "\\") { j += 2; continue } if (d == "\"") break; j++ } if (j > len) exit 1; t[++n] = substr(s, i, j - i + 1); i = j + 1; continue }
        if (c ~ /[][{}:]/) { t[++n] = c; i++; continue }
        j = i; while (j <= len && substr(s, j, 1) !~ /[][{}:, \t\r\n"]/) j++
        t[++n] = substr(s, i, j - i); i = j
      }
      if (t[1] != "{" || t[n] != "}") exit 1
      for (k = 1; k <= n; k++) {
        if (dep == 1 && t[k] == "\"scripts\"" && t[k+1] == ":" && t[k+2] == "{") {
          e = 0; for (k += 2; k <= n; k++) { if (t[k] == "{" || t[k] == "[") e++; else if (t[k] == "}" || t[k] == "]") { if (--e == 0) break } }
          if (e != 0) exit 1
          continue
        }
        if (t[k] == "{" || t[k] == "[") dep++; else if (t[k] == "}" || t[k] == "]") { if (--dep < 0 || (dep == 0 && k < n)) exit 1 }
        print t[k]
      }
      if (dep != 0) exit 1
    }' "$1"
}
scripts_only() {
  local n="$1" s="$2" f="$3" b
  fetch_pr_commit "$n" "$s"
  b="${MOVEBASE[$n]:-}"; [ -n "$b" ] || b="$(git merge-base origin/prod "$s" 2>/dev/null)" || return 1
  # HEAD 가 이미 prod 에 있거나(역반영) 그 첫 부모가 prod 에 든 머지(먼저 prod 에 든 이슈의 충돌 임시 PR)면 이 이슈의 변경이 비교에서 빠진다 — 경고를 띄움
  git merge-base --is-ancestor "$s" origin/prod 2>/dev/null && return 1
  if git rev-parse -q --verify "$s^2" >/dev/null && git merge-base --is-ancestor "$s^1" origin/prod 2>/dev/null; then return 1; fi
  [ -n "$b" ] && git show "$b:$f" > "$TMP/pj.old" 2>/dev/null && git show "$s:$f" > "$TMP/pj.new" 2>/dev/null || return 1
  pj_rest "$TMP/pj.old" > "$TMP/pj.old.rest" && pj_rest "$TMP/pj.new" > "$TMP/pj.new.rest" && cmp -s "$TMP/pj.old.rest" "$TMP/pj.new.rest"
}
# 옮기기만 한 파일 (#1284) — moved_only <PR> <SHA> → $TMP/moved-<PR> 에 새 경로를 한 줄에 하나. 0 · 판정하지 못하면 1(부르는 곳은 「옮긴 것 아님」으로 받는다 — 경고가 그대로 뜸)
# 부르는 곳은 **내용** 패턴에만 걸린 파일에 쓴다 — **경로** 패턴(*.sql · 마이그레이션 폴더 등)에 걸린 파일은 이름만 바뀌어도 실제 DB 변경일 수 있어(V1__init.sql → V2__init.sql) 빼지 않는다.
# 옮기기만 = git 이 이름 바꿈으로 알아본 파일이면서 바뀐 줄이 없거나(100%) package · import · 빈 줄뿐. 내용도 바꿨거나 이름 바꿈으로 안 잡히면(새 파일로 보임) 넣지 않는다.
# 기준은 이 이슈가 갈라진 지점(origin/prod 와의 공통 조상) · 이어 쌓은 이슈는 이 이슈 첫 커밋의 부모(MOVEBASE). 카드 하나에 한 번만 계산한다.
moved_only() {
  local n="$1" s="$2" b st a c d rest ra out="$TMP/moved-$1"
  [ ! -e "$out" ] || return 0
  [ ! -e "$out.fail" ] || return 1
  fetch_pr_commit "$n" "$s"
  b="${MOVEBASE[$n]:-}"; [ -n "$b" ] || b="$(git merge-base origin/prod "$s" 2>/dev/null)" || b=""
  [ -n "$b" ] || { : > "$out.fail"; return 1; }
  st="$(git -c core.quotePath=false diff -M --name-status --diff-filter=R "$b" "$s" 2>/dev/null)" || { : > "$out.fail"; return 1; }
  : > "$out.tmp"
  while IFS=$'\t' read -r a c d; do
    [ -n "$d" ] || continue
    # 옛 경로와 새 경로가 같은 소스 뿌리(…/src/<main 등>/)일 때만 — 시험 폴더에서 main 으로 옮긴 엔티티는 실제 변경이다
    [[ "$c" =~ ^(.*/)?src/[^/]+/ ]] && ra="${BASH_REMATCH[0]}" && [[ "$d" =~ ^(.*/)?src/[^/]+/ ]] && [ "$ra" = "${BASH_REMATCH[0]}" ] || continue
    if [ "$a" != R100 ]; then
      rest="$(git -c core.quotePath=false diff -M -U0 --no-color --no-ext-diff "$b" "$s" -- "$c" "$d" 2>/dev/null)" || continue
      grep -q '^rename from ' <<< "$rest" || continue   # 두 경로만으로는 이름 바꿈으로 안 보임 — 옮긴 것으로 치지 않음
      rest="$(grep -E '^[+-]' <<< "$rest" | grep -vE '^(\+\+\+|---) ' | grep -vE '^[+-][[:space:]]*((package|import)[[:space:]][^;]*;?)?[[:space:]]*$' || true)"
      [ -z "$rest" ] || continue
    fi
    printf '%s\n' "$d" >> "$out.tmp"
  done <<< "$st"
  mv -f "$out.tmp" "$out"
}

# core_oneline <글자 수> — 줄마다 글자 단위(UTF-8 이어지는 바이트는 세지 않음)로 잘라 「 ¦ 」 로 한 줄에 잇는다
core_oneline() { LC_ALL=C awk -v N="$1" '{ s = $0; n = 0; for (i = 1; i <= length(s); i++) { c = substr(s, i, 1); if (c !~ /[\200-\277]/) { n++; if (n > N) { s = substr(s, 1, i - 1) "…"; break } } } out = out (NR > 1 ? " ¦ " : "") s } END { print out }'; }
# 핵심 규칙 (#678 · 지침 3.10) — PR head 로 guide-check.sh core 를 직접 다시 돌린다. PR 본문 「핵심 규칙:」 줄은 표시용이라 믿지 않는다(손으로 고쳐도 통과 못 함).
# core_recheck <SHA> → CORE_RC(0 통과 · 1 없음 · 읽는 파일 밖 · 목록을 지움 · 2 못 돌림 · 3 기준에도 목록이 없어 건너뜀) · CORE_N · CORE_MISS · CORE_OUTS · CORE_CHG · CORE_DETAIL(걸린 규칙 · 줄바꿈 → ¦) · CORE_CHGTXT(바뀐 목록 줄 · ¦) · CORE_WHY(못 돌린 이유)
core_recheck() {
  local out rc sum mb
  CORE_RC=2 CORE_N="" CORE_MISS="" CORE_OUTS="" CORE_CHG="" CORE_DETAIL="" CORE_CHGTXT="" CORE_WHY=""
  # 분기점 이후 지침 · 목록을 안 건드린 PR 은 prod 자신과 같은 결과라 돌리지 않는다(건너뜀 3 · #696) — 앱 + 지침이 섞인 PR 은 건드린 경로가 있어 그대로 돈다
  mb="$(git merge-base origin/prod "$1" 2>/dev/null)" && git diff --quiet "$mb" "$1" -- AGENTS.md README.md docs scripts/core-rules.list 2>/dev/null && { CORE_RC=3; return 0; }
  out="$(bash "$HERE/guide-check.sh" core --ref "$1" --against origin/prod 2>&1)"; rc=$?
  sum="$(grep -m1 '^핵심 규칙: ' <<<"$out")"
  if grep -q '^  주의: 기준 ' <<<"$out"; then CORE_WHY="$(grep -m1 '^  주의: 기준 ' <<<"$out" | sed 's/^  주의: //')"; return 0; fi   # 기준(prod)을 못 찾으면 확인 못 함(2) — 건너뛰지 않고 거부
  if [ "$rc" = 1 ] && [[ "$sum" == "핵심 규칙: 목록 파일 없음"* ]]; then   # 기준(prod)에도 목록이 없으면 이 점검을 안 쓰는 레포 — 건너뜀(3) · 기준에는 있는데 이 커밋에서 없어졌으면 지운 것 — 걸림(1)
    if [[ "$sum" == *"기준에는 있음"* ]]; then CORE_RC=1 CORE_N=0 CORE_MISS=0 CORE_OUTS=0 CORE_CHG=0 CORE_DETAIL="scripts/core-rules.list 를 지움"; else CORE_RC=3; fi
    return 0
  fi
  if [ "$rc" -gt 1 ] || ! [[ "$sum" =~ ^핵심\ 규칙:\ ([0-9]+)개\ 중\ 없음\ ([0-9]+)\ ·\ 읽는\ 파일\ 밖\ ([0-9]+)\ ·\ 목록\ 변경\ ([0-9]+) ]]; then
    CORE_WHY="$(grep -m1 -E '^ERROR|^핵심 규칙: ' <<<"$out")"; CORE_WHY="${CORE_WHY:-점검 출력을 읽지 못함}"; return 0
  fi
  CORE_N="${BASH_REMATCH[1]}" CORE_MISS="${BASH_REMATCH[2]}" CORE_OUTS="${BASH_REMATCH[3]}" CORE_CHG="${BASH_REMATCH[4]}" CORE_RC="$rc"
  # 카드 표시용 — 한 줄로 잇고 글자 단위로 자른다(cut · paste 는 한글 · 「¦」 를 바이트로 처리해 깨짐). 걸린 규칙은 번호 · 이유, 바뀐 목록 줄은 부호 · 번호 · 찾을 문구(파일)
  CORE_DETAIL="$(LC_ALL=C awk '/^  (없음|읽는 파일 밖) /{m=1;next} /^  목록 변경/{m=0} m && /^    /{sub(/^    /, ""); i = index($0, " — "); if (i > 0) { id = $0; sub(/  .*$/, "", id); print id " — " substr($0, i + 5) } else print}' <<<"$out" | core_oneline 90)"
  CORE_CHGTXT="$(LC_ALL=C awk -F' :: ' '/^  목록 변경/{m=1;next} m && /^    [-+] /{sub(/^    /, ""); print $1 " " $4 " (" $3 ")"}' <<<"$out" | core_oneline 90)"
}

# ---- approve qa+prod (#327 · 지침 3.10) — AI 도구 변경 한 카드 승인: qa 머지 → prod 머지 (각각 이 스크립트의 approve 를 다시 실행) ----
# 시작 전에 모두 확인한다: 두 PR 이 같은 이슈 브랜치(issue/…)이고 카드의 SHA 와 같고 · 파일이 모두 AI 도구 파일이고 · scripts/ 를 바꿨으면 시험 통과 줄이 있어야 한다.
# 하나라도 안 맞으면 아무것도 머지하지 않는다. qa 머지 뒤 prod 가 실패하면 멈추고 「qa 만 들어간 상태」를 보고한다 — 같은 명령을 다시 실행하면 prod 만 진행한다.
if [ "$PAIR" = 1 ]; then
  QPR="${NUMS[0]#pr:}"; PPR="${NUMS[1]#pr:}"; QH="${HEADS[0]}"; PH="${HEADS[1]}"
  pinfo() { gh_ pr view "$1" --json state,baseRefName,headRefName,headRefOid,labels --jq '[.state,.baseRefName,.headRefName,.headRefOid,([.labels[].name] | index("시연용") != null | tostring)]|@tsv'; }
  IFS=$'\t' read -r qst qbase qhr qsha qdemo <<<"$(pinfo "$QPR")" || die "PR #$QPR 을 읽지 못했습니다"
  IFS=$'\t' read -r pst pbase phr psha pdemo <<<"$(pinfo "$PPR")" || die "PR #$PPR 을 읽지 못했습니다"
  pbad() { rlog "qa+prod 확인" "${PIS:-}" 막음 "$1"; echo "qa+prod: $1 — 아무것도 머지하지 않음 (다시 브리핑 · 한 카드로 묶이지 않으면 qa · prod 를 따로 승인)" >&2; exit 1; }
  [ "$qbase" = qa ] && [ "$pbase" = prod ] || pbad "PR #$QPR 은 qa · PR #$PPR 은 prod 대상이어야 함 (지금 $qbase · $pbase)"
  TEMPQ=0
  if [ "$qhr" = "$phr" ] && [[ "$qhr" =~ ^issue/([0-9]+)- ]]; then PIS="${BASH_REMATCH[1]}"
  elif [[ "$qhr" =~ ^conflict/([0-9]+)-qa$ ]] && PIS="${BASH_REMATCH[1]}" && [[ "$phr" == "issue/$PIS-"* ]]; then TEMPQ=1
  else pbad "두 PR 이 같은 이슈 브랜치(issue/…)나 같은 이슈의 임시 PR(conflict/<번호>-qa)이 아님 ($qhr · $phr)"; fi
  [ "$pst" = OPEN ] && [ "$psha" = "$PH" ] || pbad "prod PR #$PPR 의 상태 · HEAD 가 브리핑과 다름 (상태 $pst)"
  case "$qst" in
    OPEN) [ "$qsha" = "$QH" ] || pbad "qa PR #$QPR 의 HEAD 가 브리핑과 다름" ;;
    MERGED) echo "qa PR #$QPR 은 이미 머지됨 — prod 만 진행" ;;
    *) pbad "qa PR #$QPR 상태가 $qst" ;;
  esac
  [ "$qdemo" != true ] && [ "$pdemo" != true ] || pbad "시연용 라벨 PR 은 승인 · 머지하지 않음"
  fetch_pr_commit "$PPR" "$PH"
  git fetch --quiet origin prod 2>/dev/null || pbad "origin/prod 를 가져오지 못함"
  if [ "$TEMPQ" = 1 ]; then   # 임시 PR 은 이미 머지됐어도 카드의 SHA 와 같아야 한다
    [ "$qsha" = "$QH" ] || pbad "qa PR #$QPR 의 HEAD 가 브리핑과 다름"
    fetch_pr_commit "$QPR" "$QH"
    git fetch --quiet origin qa 2>/dev/null || pbad "origin/qa 를 가져오지 못함"
    temp_pair_ok "$QH" "$PH" || pbad "임시 PR #$QPR 은 짝이 아님 — $PAIR_WHY"
  fi
  is_tool_only_ref "$PH" origin/prod || pbad "AI 도구 변경이 아님 — $TOOL_WHY"
  tool_scripts_changed_ref "$PH" origin/prod; src=$?
  [ "$src" != 2 ] || pbad "scripts/ 를 바꿨는지 확인하지 못함"
  if [ "$src" = 0 ]; then
    pbody="$(gh_ pr view "$PPR" --json body --jq "$JQ_REP"'nr' 2>/dev/null)" || pbad "prod PR 본문을 읽지 못함"
    tool_tests_ok "$pbody" || pbad "scripts/ 를 바꿨는데 PR 본문에 스크립트 시험 통과 결과가 없거나 실패 ($TOOL_TESTS_WHY) — prod 머지 조건(지침 3.18) · pr.sh 가 시험을 돌려 쓴 「스크립트 시험:」 줄(새 실패 0)이어야 함"
  fi
  echo "qa+prod 한 카드 승인 — 이슈 #$PIS · qa PR #$QPR → prod PR #$PPR (AI 도구 변경 · QAS · PROD 릴리스 없음)"
  SUBA=(--merge); [ "$DRY" = 0 ] || SUBA+=(--dry-run); [ -z "$REASON" ] || SUBA+=(--reason "$REASON")
  # 재확인(#502)을 두 PR 모두 먼저 --dry-run 으로 — 하나라도 실패하면 아무것도 머지하지 않는다
  export REVIEW_CHECK_CACHE="$TMP/check-cache"; mkdir -p "$REVIEW_CHECK_CACHE" && printf '%s' "$$" > "$REVIEW_CHECK_CACHE/owner" || unset REVIEW_CHECK_CACHE   # 같은 검사는 한 번만 (#662)
  [ -z "${REVIEW_CHECK_CACHE:-}" ] || printf '%s\n%s\n' "$ME" "$([ "$DRY" = 0 ] && echo perm)" > "$REVIEW_CHECK_CACHE/auth" 2>/dev/null || true   # 로그인 · 권한 확인 결과도 하위 실행에 이어 줌 (#1093)
  if [ "$DRY" = 0 ]; then
    PRE=(--merge --dry-run)
    if [ "$qst" = OPEN ]; then
      pre="$(bash "$0" approve qa "pr:$QPR" --head "$QH" "${PRE[@]}" 2>&1)" || { printf '%s\n' "$pre" >&2; pbad "qa PR #$QPR 재확인 실패"; }
      pre="$(REVIEW_PAIR_DRY=1 bash "$0" approve prod "pr:$PPR" --head "$PH" "${PRE[@]}" 2>&1)"
    else
      pre="$(bash "$0" approve prod "pr:$PPR" --head "$PH" "${PRE[@]}" 2>&1)"
    fi || { printf '%s\n' "$pre" >&2; pbad "prod PR #$PPR 재확인 실패"; }
    [ -z "${REVIEW_CHECK_CACHE:-}" ] || rm -f "$REVIEW_CHECK_CACHE/fetch-ok" 2>/dev/null   # 사전 확인의 fetch 는 실제 머지 쪽으로 이어 주지 않음 (#1093)
  fi
  if [ "$qst" = OPEN ]; then
    bash "$0" approve qa "pr:$QPR" --head "$QH" "${SUBA[@]}" || { echo "qa 단계 실패 — prod 는 하지 않음 (qa · prod 둘 다 머지 전)" >&2; exit 1; }
  fi
  # --dry-run 은 qa 를 실제로 머지하지 않으므로 「qa 에 있음」을 아직 보지 않는다
  PD=0; [ "$DRY" = 0 ] || [ "$qst" != OPEN ] || PD=1
  REVIEW_PAIR_DRY="$PD" bash "$0" approve prod "pr:$PPR" --head "$PH" "${SUBA[@]}" || { echo "⚠ prod 단계 실패 — qa 만 들어간 상태입니다(qa PR #$QPR 머지됨 · prod PR #$PPR 머지 전). 원인을 해결한 뒤 같은 명령을 다시 실행하면 prod 만 진행합니다" >&2; exit 1; }
  [ "$DRY" = 1 ] || echo "qa + prod 머지 완료 — 릴리스 없음. 다음(이 이슈의 마지막 PR 이면 · 지침 3.14-9): 이슈 세션 마무리 지시 bash scripts/start.sh next $PIS close → 보고를 받고 완료 조건 체크 → 이슈 세션 닫기 → 완료 처리 · 정리 bash scripts/issues.sh finish $PIS"
  exit 0
fi

if [ "$CMD" = list ]; then
  echo "PR 브리핑 — $(date '+%Y-%m-%d %H:%M') · 승인 계정: $ME"
  for t in "${TGTS[@]}"; do
    echo; echo "## → $t"
    rows="$(gh_ pr list --base "$t" --state open --json number,title,author,createdAt,headRefName,body,mergeable,reviewDecision,comments,reviews \
      --jq "$JQ_REP"'sort_by(.number) | .[] | [ (.number|tostring), .headRefName, .title, .author.login, .createdAt[0:10], .mergeable, .reviewDecision,
                   (nr | [scan("(?:혼입 검사|보안 검사|빌드 확인): [^\n]*")] | join(" / ")),
                   ([.comments[]?, .reviews[]? | .body | select(startswith("릴리스 담당 보류")) | gsub("\n"; " ")] | last) ]
                 | map(if . == null or . == "" then "-" else . end) | @tsv')" || die "PR 목록을 읽지 못했습니다"
    if [ -z "$rows" ]; then echo "  (열린 PR 없음)"; continue; fi
    printf '%s\n' "$rows" | while IFS=$'\t' read -r num head title author since mg rv checks held; do
      iss="$(printf '%s' "$head" | sed -nE 's#^(issue|hotfix|conflict)/([0-9]+)-.*#\#\2#p')"
      [ -n "$iss" ] || iss="$(printf '%s' "$title" | grep -oE '#[0-9]+' | head -1)"
      printf '  - PR #%s · %s · %s · 작성 %s · %s · 머지 %s · 리뷰 %s\n' "$num" "${iss:-?}" "$title" "$author" "$since" \
        "$([ "$mg" = MERGEABLE ] && echo 가능 || echo "$mg")" "$([ "$rv" = APPROVED ] && echo 승인됨 || echo 아직)"
      [ "$checks" = - ] && checks=""
      [ "$held" = - ] || printf '      ⏸ %s\n' "$held"
      printf '      검사: %s\n' "${checks:-(본문에 검사 결과 없음 — scripts/pr.sh 로 올린 PR 이 아님)}"
    done
  done
  echo; echo "고를 때: 대상(qa · prod)별로 승인할 PR 번호를 고른다 → bash scripts/review.sh approve <qa|prod> pr:<PR 번호> --head <전체 SHA> --merge (값은 review.sh brief 카드)"
  exit 0
fi

if [ "$CMD" = show ]; then
  [ "${#NUMS[@]}" -gt 0 ] || die "볼 PR 번호를 적으세요"
  sfail=0
  local_ok=1; git fetch --quiet origin prod 2>/dev/null || local_ok=0   # qa PR 의 이슈 변경 기준 (#473)
  for n in "${NUMS[@]}"; do
    gh_ pr view "$n" --json number,title,author,createdAt,baseRefName,headRefName,url,body,mergeable,reviewDecision,additions,deletions,files,headRefOid --jq "$JQ_REP"'
      "PR #\(.number) · \(.title)",
      "대상: \(.headRefName) → \(.baseRefName) · 작성 \(.author.login) · \(.createdAt[0:10]) · 머지 \(.mergeable) · 리뷰 \(if (.reviewDecision // "") == "" then "아직" else .reviewDecision end) · +\(.additions) -\(.deletions)",
      "PR: \(.url)",
      "검사: \(nr | [scan("(?:혼입 검사|보안 검사|빌드 확인): [^\n]*")] | join(" / "))",
      "정한 것: \(part("스스로 정한 것") | if . == "" then "⚠ 비어 있음" else . end)",
      "지움 · 합침: \(part("지우거나 합친 것") | if . == "" then "⚠ 비어 있음" else . end)",
      "HEAD: \(.headRefOid)",
      "@@files",
      (.files[] | "  \(.path)  +\(.additions) -\(.deletions)")' > "$TMP/pr.txt" || { echo "PR #$n: 읽지 못함" >&2; sfail=1; continue; }
    head="$(sed -n '2s/^대상: \([^ ]*\) .*/\1/p' "$TMP/pr.txt")"; title="$(sed -n '1s/^PR #[0-9]* · //p' "$TMP/pr.txt")"
    iss="$(printf '%s' "$head" | sed -nE 's#^(issue|hotfix|conflict)/([0-9]+)-.*#\2#p')"
    [ -n "$iss" ] || iss="$(printf '%s' "$title" | grep -oE '#[0-9]+' | head -1 | tr -d '#')"
    # qa 이슈 PR — 파일 · +/− · 변경 내용을 brief 와 같은 기준으로 (own_summary)
    own=1
    if [ "$(sed -n '2s/^대상: [^ ]* → \([^ ]*\) .*/\1/p' "$TMP/pr.txt")" = qa ]; then
      sha="$(sed -n '/^@@files$/q; s/^HEAD: //p' "$TMP/pr.txt" | tail -1)"
      own_summary "$n" "$sha" "$head"; own=$?
    fi
    if [ "$own" = 0 ]; then
      sum="$(awk '{a+=$1; d+=$2} END{printf "+%d -%d", a, d}' "$TMP/own-stat")"
      { sed '/^@@files$/,$d' "$TMP/pr.txt" | sed "2s/ · +[0-9]* -[0-9]*\$/ · $sum/"
        echo "@@files"
        awk -F'\t' '{printf "  %s  +%d -%d\n", $3, $1, $2}' "$TMP/own-stat"; } > "$TMP/pr.own" && mv "$TMP/pr.own" "$TMP/pr.txt"
    fi
    echo "=================================================================="
    sed '/^@@files$/,$d' "$TMP/pr.txt"
    [ "$own" != 2 ] || echo "❔ 파일 요약 확인 못 함(GitHub 값) — 파일 · +/− · 변경 내용에 다른 이슈 변경이 섞였을 수 있음"
    if [ -n "$iss" ]; then
      echo; echo "--- 이슈 #$iss"
      gh_ issue view "$iss" --json title,url,body --jq '"제목: \(.title)\n주소: \(.url)\n\n\(.body // "(본문 없음)")"' 2>/dev/null || echo "(이슈를 읽지 못함)"
    fi
    echo; echo "--- 바뀐 파일"
    sed '1,/^@@files$/d' "$TMP/pr.txt"
    echo; echo "--- 변경 내용 (앞 ${SHOW_LINES:-120}줄)"
    if [ "$own" = 0 ] && [ "$OWN_STACKED" = 1 ]; then cat "$TMP/own-diff" 2>/dev/null; elif [ "$own" = 0 ]; then git -c core.quotePath=false diff "origin/prod...$sha" 2>/dev/null; else gh_ pr diff "$n" 2>/dev/null; fi \
      | grep -vE '^(index |diff --git )' | head -n "${SHOW_LINES:-120}"
    echo
  done
  exit "$sfail"
fi

# ---- brief — 브리핑 표 · 선택 창을 고정 형식으로 만든다 (AI 가 다시 쓰지 않는다 · 지침 3.10) ----
if [ "$CMD" = brief ]; then
  export LC_ALL=C.UTF-8   # 한글을 글자 단위로 자르기
  # 속도(#62): GitHub 조회를 PR 마다 하지 않고 모아서 한 번에 — 열린 PR 전부(GraphQL 1번) · 연결 이슈 전부(1번) ·
  # 새 API 확인용 diff 는 동시에. 최신 QAS 태그는 로컬에 있으면 fetch 생략. 출력(표 · 선택 창)은 그대로.
  REPO="$(gh_repo)" || die "origin 주소를 읽지 못했습니다"
  # 적은 번호가 PR 번호면 오래 조회한 뒤 빈 표만 나온다 — 먼저 보고 알린다 (#1364 · 이슈 · PR 은 번호를 나눠 써서 PR 로 읽히면 이슈가 아님 · 읽지 못하면 지금처럼 그대로)
  if [ "${#NUMS[@]}" -gt 0 ]; then
    left=()
    for x in "${NUMS[@]}"; do
      ph=""; [[ "$x" == pr:* ]] || ph="$(gh_ api "repos/$REPO/pulls/$x" --jq '"PR " + .head.ref' 2>/dev/null | tr -d '\r')" || ph=""
      if [[ "$ph" == "PR "* ]]; then
        hint=""; [[ "${ph#PR }" =~ ^(issue|hotfix|conflict)/([0-9]+)- ]] && hint=" (이 PR 의 이슈: ${BASH_REMATCH[2]})"
        echo "#$x 은 PR 번호입니다 — 이슈 번호를 넣으세요$hint · PR 번호로 보려면 pr:$x" >&2
      else left+=("$x"); fi
    done
    [ "${#left[@]}" -gt 0 ] || exit 0
    NUMS=("${left[@]}")
  fi
  local_ok=1; git fetch --quiet origin prod 2>/dev/null || local_ok=0   # prod 충돌 확인용 (#282) · qa 요약 기준 (#459) — 실패하면 카드에 「확인 못 함」
  qa_ok=1; [[ " ${TGTS[*]} " != *" qa "* ]] || git fetch --quiet origin qa 2>/dev/null || qa_ok=0   # qa PR 끼리의 순서 충돌 확인용 (#436)
  git ls-remote --tags --refs origin 'refs/tags/QAS-*' > "$TMP/qtags" 2>/dev/null &
  qpid=$!
  gq='query($o:String!,$r:String!){repository(owner:$o,name:$r){'
  for t in "${TGTS[@]}"; do
    gq="$gq b_$t: pullRequests(baseRefName:\"$t\", states:OPEN, first:100){nodes{number title url createdAt headRefName headRefOid mergeable isDraft additions deletions author{login} body labels(first:50){nodes{name}} comments(last:100){nodes{body}} reviews(last:100){nodes{body}} commits(first:250){nodes{commit{messageHeadline}}} files(first:100){nodes{path}}}}"
  done
  gq="$gq}}"
  gh_ api graphql -f query="$gq" -F o="${REPO%%/*}" -F r="${REPO#*/}" --jq "$JQ_REP"'
    .data.repository | to_entries[] | (.key | ltrimstr("b_")) as $t | .value.nodes[] |
      "@@@@PR \($t) \(.number)",
      "title=\(.title)", "author=\(.author.login // "ghost")", "date=\(.createdAt[5:10] | sub("-"; "/"))", "head=\(.headRefName)",
      "sha=\(.headRefOid)", "mg=\(.mergeable)", "draft=\(.isDraft)", "add=\(.additions)", "del=\(.deletions)", "url=\(.url)",
      "demo=\([.labels.nodes[].name] | index("시연용") != null)",
      "mix=\(nr | [scan("혼입 검사: [^\n]*")] | first // "")",
      "sec=\(nr | [scan("보안 검사: [^\n]*")] | first // "")",
      "build=\(nr | [scan("빌드 확인: [^\n]*")] | first // "")",
      "core=\(nr | [scan("핵심 규칙: [^\n]*")] | first // "")",
      "tests=\(nr | [scan("스크립트 시험: [^\n]*")] | join(" ¦ "))",
      "devv=\(nr | [scan("dev 판 시험[(]dev [^\n]*|dev 판 시험 확인 못 함 [(][^\n]*")] | first // "")",
"braw=\(rtext | if (contains("<!-- 묶음 -->") or contains("<!-- /묶음 -->")) then @base64 else "" end)",
      "decided=\(part("스스로 정한 것"))",
      "removed=\(part("지우거나 합친 것"))",
      "hold=\([.comments.nodes[]?, .reviews.nodes[]? | .body | select(startswith("릴리스 담당 보류")) | gsub("\n"; " ")] | last // "")",
      "commits=\([.commits.nodes[].commit.messageHeadline | select(startswith("Merge ") | not) | sub("^#[0-9]+ "; "")] | join(" ¦ "))",
      (.files.nodes[] | "file=\(.path)")' > "$TMP/prs.txt" || die "PR 목록을 읽지 못했습니다"
  # PR 마다 파일 하나 (pr-<번호>.kv) · 대상별 번호 목록 (nums-<대상>)
  awk -v d="$TMP" '/^@@@@PR /{f=d "/pr-" $3 ".kv"; print $3 >> (d "/nums-" $2); printf "" > f; next} {print >> f}' "$TMP/prs.txt"
  # qa PR 의 파일 · +/− 는 이슈 변경 기준 (own_summary) · 확인 못 하면 SUMFAIL → 카드 「확인」
  declare -A SUMFAIL=() MOVEBASE=()
  for n in $(cat "$TMP/nums-qa" 2>/dev/null); do
    f="$TMP/pr-$n.kv"
    h="$(grep -m1 '^head=' "$f" | cut -d= -f2-)"; s="$(grep -m1 '^sha=' "$f" | cut -d= -f2-)"
    own_summary "$n" "$s" "$h"; case $? in 1) continue ;; 2) SUMFAIL[$n]=1; continue ;; esac
    { if [ "$OWN_STACKED" = 1 ]; then grep -vE '^(add|del|file|commits)=' "$f"; printf 'commits=%s\n' "$(sed 's/^#[0-9]* //' "$TMP/own-commits" | awk '{ printf "%s%s", (NR > 1 ? " ¦ " : ""), $0 }')"
      else grep -vE '^(add|del|file)=' "$f"; fi
      awk '{a+=$1; d+=$2} END{printf "add=%d\ndel=%d\n", a, d}' "$TMP/own-stat"
      sed 's/^/file=/' "$TMP/own-files"; } > "$f.own" && mv "$f.own" "$f"
    if [ "$OWN_STACKED" = 1 ]; then cp "$TMP/own-diff" "$TMP/diff-$n" 2>/dev/null || true   # 이어 쌓은 이슈 — 새 API 주소도 이 이슈의 커밋 것만
    else git diff "origin/prod...$s" > "$TMP/diff-$n" 2>/dev/null || true; fi   # 새 API 확인도 같은 기준
    [ "$OWN_STACKED" != 1 ] || [ -z "$OWN_BASE" ] || MOVEBASE[$n]="$OWN_BASE"
  done
  # 연결 이슈 번호 · 새 API 확인이 필요한 PR (BE 운영 코드) — 한 번 훑기
  ISSN=(); BEPR=()
  for f in "$TMP"/pr-*.kv; do
    [ -e "$f" ] || continue
    n="${f##*/pr-}"; n="${n%.kv}"; h="" tl="" be=0
    while IFS= read -r l; do
      case "$l" in head=*) [ -n "$h" ] || h="${l#head=}" ;; title=*) [ -n "$tl" ] || tl="${l#title=}" ;; file=backend/src/main/*) be=1 ;; esac
    done < "$f"
    i=""; [[ "$h" =~ ^(issue|hotfix|conflict)/([0-9]+)- ]] && i="${BASH_REMATCH[2]}"
    [ -n "$i" ] || { [[ "$tl" =~ \#([0-9]+) ]] && i="${BASH_REMATCH[1]}"; }
    [ -z "$i" ] || ISSN+=("$i")
    [ "$be" = 0 ] || BEPR+=("$n")
  done
  # 새 API 확인용 diff — 동시에
  for n in "${BEPR[@]+"${BEPR[@]}"}"; do [ -e "$TMP/diff-$n" ] || grep -qx "$n" "$TMP/nums-prod" 2>/dev/null || gh_ pr diff "$n" > "$TMP/diff-$n" 2>/dev/null & done   # prod 카드는 아래에서 git 으로 만든다(#1456)
  # 연결 이슈 — 한 번에 (실패하면 그 이슈만 하나씩)
  if [ "${#ISSN[@]}" -gt 0 ]; then
    iq='query($o:String!,$r:String!){repository(owner:$o,name:$r){'
    for i in $(printf '%s\n' "${ISSN[@]}" | sort -un); do iq="$iq i$i: issueOrPullRequest(number:$i){... on Issue{number title body comments(last:50){nodes{id createdAt author{login} body}}}}"; done
    iq="$iq}}"
    gh_ api graphql -f query="$iq" -F o="${REPO%%/*}" -F r="${REPO#*/}" --jq '
      .data.repository | to_entries[] | select(.value.number != null) | .value |
        "@@@@ISS \(.number)", "ititle=\(.title)", "@@", (.body // ""), "@@COMMENTS@@", (.comments.nodes[]? | [.id, .createdAt, (.author.login // "ghost"), (.body | @base64)] | @tsv)' > "$TMP/iss-all.txt" 2>/dev/null || true
    # 본문은 iss-<번호>.txt · 댓글(#727 · 새 댓글 알림)은 isc-<번호>.txt — 같은 묶음 조회에 얹은 것이라 호출은 늘지 않는다
    awk -v d="$TMP" '/^@@@@ISS /{f=d "/iss-" $2 ".txt"; c=d "/isc-" $2 ".txt"; printf "" > f; printf "" > c; o=f; next} /^@@COMMENTS@@$/{o=c; next} {print >> o}' "$TMP/iss-all.txt"
    for i in $(printf '%s\n' "${ISSN[@]}" | sort -un); do
      [ -e "$TMP/iss-$i.txt" ] || gh_ issue view "$i" --json title,body --jq '"ititle=\(.title)", "@@", (.body // "")' > "$TMP/iss-$i.txt" 2>/dev/null || true
    done
  fi
  wait "$qpid" 2>/dev/null || true
  LASTQ="$(sed 's#.*refs/tags/##' "$TMP/qtags" | grep -E '^QAS-[0-9]{8}-[0-9]{2}$' | sort | tail -1)"
  if [ -n "$LASTQ" ] && ! git rev-parse --verify --quiet "refs/tags/$LASTQ" >/dev/null; then
    git fetch --quiet origin "refs/tags/$LASTQ:refs/tags/$LASTQ" 2>/dev/null || true
  fi
  wait
  # DB · 스키마 변경 판정 패턴 (#637) — origin/prod 판 scripts/db-patterns.conf (브랜치가 패턴을 바꿔 자기 DB 변경을 숨기지 못하게) · 규칙이 없으면 DBP_N=0
  DBP_PATH=() DBP_CONT_P=() DBP_CONT_C=(); DBP_N=0
  if conf="$(git show origin/prod:scripts/db-patterns.conf 2>/dev/null)"; then
    while IFS= read -r l; do
      l="${l%$'\r'}"
      case "$l" in
        "경로 "*) DBP_PATH+=("${l#경로 }"); DBP_N=$((DBP_N+1)) ;;
        "내용 "*" :: "*) DBP_CONT_P+=("$(x="${l#내용 }"; printf '%s' "${x%% :: *}")"); DBP_CONT_C+=("$(x="${l#내용 }"; printf '%s' "${x#* :: }")"); DBP_N=$((DBP_N+1)) ;;
      esac
    done <<<"$conf"
  fi
  # 충돌 임시 PR (#496) — 같은 이슈의 conflict/<번호>-qa PR 도 temp_pair_ok 를 통과하면 qa 쪽이 된다 (TEMPP[qa PR]=1)
  # AI 도구 변경 짝 (#327 · 지침 3.10) — 같은 이슈 브랜치의 qa PR · prod PR 이 하나씩 열려 있고 두 PR 의 파일이 모두 AI 도구 파일이면 카드 한 장(qa + prod)으로 묶는다.
  # PAIRQ[qa PR]=prod PR · PAIRP[prod PR]=qa PR. 한쪽 대상만 보는 브리핑 · 일반 이슈는 비어 있어 아래 동작이 그대로다.
  declare -A PAIRQ=() PAIRP=() TEMPP=()
  tg=" ${TGTS[*]} "
  if [[ "$tg" == *" qa "* && "$tg" == *" prod "* ]]; then
    qhead() { grep -m1 '^head=' "$TMP/pr-$1.kv" | cut -d= -f2-; }
    qsha_() { grep -m1 '^sha=' "$TMP/pr-$1.kv" | cut -d= -f2-; }
    for nq in $(sort -n "$TMP/nums-qa" 2>/dev/null); do
      hq="$(qhead "$nq")"; tmpq=0
      if [[ "$hq" =~ ^conflict/([0-9]+)-qa$ ]]; then pi="${BASH_REMATCH[1]}"; tmpq=1
      elif [[ "$hq" =~ ^issue/([0-9]+)- ]]; then pi="${BASH_REMATCH[1]}"
        # 임시 PR 이 열려 있으면 원 PR 로는 짝짓지 않는다 — 원 PR 은 카드에서 빠지므로 prod PR 까지 안 보이게 된다 (#496)
        c=0; for x in $(cat "$TMP/nums-qa"); do [ "$(qhead "$x")" != "conflict/$pi-qa" ] || c=1; done
        [ "$c" = 0 ] || continue
      else continue; fi
      cand="" ncand=0
      for np in $(sort -n "$TMP/nums-prod" 2>/dev/null); do
        hp="$(qhead "$np")"
        if [ "$tmpq" = 1 ]; then [[ "$hp" == "issue/$pi-"* ]] || continue; else [ "$hp" = "$hq" ] || continue; fi
        cand="$np"; ncand=$((ncand+1))
      done
      [ "$ncand" = 1 ] || continue
      hp="$(qhead "$cand")"
      # 같은 이슈의 qa PR 은 이 PR 하나 (임시 PR 이면 원 PR 만 더 있을 수 있음 — 임시 PR 머지로 함께 머지)
      other=0; for x in $(cat "$TMP/nums-qa"); do
        [ "$x" != "$nq" ] || continue; hx="$(qhead "$x")"
        if [ "$tmpq" = 1 ]; then [[ "$hx" =~ ^(issue|hotfix|conflict)/$pi- ]] && [ "$hx" != "$hp" ] && other=1
        else [ "$hx" != "$hq" ] || other=1; fi
      done
      [ "$other" = 0 ] || continue
      [ "$(grep -c '^file=' "$TMP/pr-$cand.kv")" -lt 100 ] || continue   # 파일 목록이 잘렸으면 묶지 않음
      grep '^file=' "$TMP/pr-$cand.kv" | sed 's/^file=//' | tool_only_files || continue
      if [ "$tmpq" = 1 ]; then
        ts="$(qsha_ "$nq")"; is="$(qsha_ "$cand")"
        fetch_pr_commit "$nq" "$ts"; fetch_pr_commit "$cand" "$is"
        git fetch --quiet origin qa 2>/dev/null || continue
        temp_pair_ok "$ts" "$is" || continue
        # 임시 PR 의 GitHub 파일 · +/− 에는 다른 이슈 변경이 섞일 수 있어 이슈 변경(prod PR) 값을 쓴다
        { grep -vE '^(add|del|file)=' "$TMP/pr-$nq.kv"; grep -E '^(add|del|file)=' "$TMP/pr-$cand.kv"; } > "$TMP/pr.pair" && mv "$TMP/pr.pair" "$TMP/pr-$nq.kv"
        TEMPP[$nq]=1
      else
        [ "$(grep -c '^file=' "$TMP/pr-$nq.kv")" -lt 100 ] || continue
        grep '^file=' "$TMP/pr-$nq.kv" | sed 's/^file=//' | tool_only_files || continue
      fi
      PAIRQ[$nq]="$cand"; PAIRP[$cand]="$nq"
    done
  fi
  cell() { printf '%s' "$1" | tr '\n\t' '  ' | sed 's/|/\\|/g'; }                     # 표 칸 (| 이스케이프)
  cut1() { local s; s="$(printf '%s' "$1" | tr '\n\t' '  ' | sed 's/  */ /g; s/^ //; s/ $//')"
           [ "${#s}" -le "$2" ] && printf '%s' "$s" || printf '%s…' "${s:0:$2}"; }
  wrapc() {  # wrapc <너비> <텍스트> — 카드용 줄바꿈 (이어지는 줄은 10칸 들여쓰기)
    local w="$1" t; t="$(printf '%s' "$2" | tr '\n\t' '  ' | sed 's/  */ /g; s/^ //; s/ $//')"; local out="" line=""
    local -a ws; read -ra ws <<<"$t"   # 글을 낱말로 나눔 — 따옴표 없는 $t 는 docs/** 같은 글을 파일 목록으로 풀어 버린다 (#790)
    for word in "${ws[@]}"; do
      if [ -z "$line" ]; then line="$word"; elif [ $(( ${#line} + 1 + ${#word} )) -le "$w" ]; then line="$line $word"
      else out="$out${out:+$'\n'          }$line"; line="$word"; fi
    done
    printf '%s' "$out${out:+${line:+$'\n'          }}$line"
  }
  first1() { printf '%s' "$1" | tr '\n' ' ' | sed -E 's/([.。]|다\.)( |$).*/\1/'; }
  jesc() { local s="$1"; s="${s//\\/\\\\}"; s="${s//\"/\\\"}"; s="${s//$'\t'/ }"; s="${s//$'\r'/}"; s="${s//$'\n'/\\n}"; printf '%s' "$s"; }
  # 위 함수와 같은 결과를 변수로 (속도 · #62). 지역 변수는 __ 로 시작(부른 쪽 변수 이름과 겹치면 값이 사라짐).
  sq_v() { local __q="${2//[$'\n\t']/ }"; while [[ "$__q" == *"  "* ]]; do __q="${__q//  / }"; done
           __q="${__q# }"; __q="${__q% }"; printf -v "$1" '%s' "$__q"; }                      # tr '\n\t' '  ' | sed 's/  */ /g; s/^ //; s/ $//'
  cell_v() { local __e="${2//[$'\n\t']/ }" __bar='\|'; __e="${__e//|/$__bar}"; printf -v "$1" '%s' "$__e"; }
  cut1_v() { local __c; sq_v __c "$2"; if [ "${#__c}" -le "$3" ]; then printf -v "$1" '%s' "$__c"; else printf -v "$1" '%s…' "${__c:0:$3}"; fi; }
  wrapc_v() { local __w="$2" __t __o="" __l=""; sq_v __t "$3"
    local -a __ws; read -ra __ws <<<"$__t"   # 글을 낱말로 나눔 — 따옴표 없는 $__t 는 docs/** 같은 글을 파일 목록으로 풀어 버린다 (#790)
    for word in "${__ws[@]}"; do
      if [ -z "$__l" ]; then __l="$word"; elif [ $(( ${#__l} + 1 + ${#word} )) -le "$__w" ]; then __l="$__l $word"
      else __o="$__o${__o:+$'\n'          }$__l"; __l="$word"; fi
    done
    printf -v "$1" '%s' "$__o${__o:+${__l:+$'\n'          }}$__l"; }
  first1_v() { local __f="${2//$'\n'/ }" __o="" __r; __r="$__f"   # 처음으로 뒤가 공백 · 끝인 [.。] 까지
    local __p1 __p2 __p __d
    while :; do
      __p1="${__r%%.*}"; __p2="${__r%%。*}"
      [ "$__p1" != "$__r" ] || [ "$__p2" != "$__r" ] || break
      if [ "${#__p1}" -le "${#__p2}" ]; then __p="$__p1" __d="."; else __p="$__p2" __d="。"; fi
      __o="$__o$__p$__d"; __r="${__r:$(( ${#__p} + 1 ))}"
      if [ -z "$__r" ] || [ "${__r:0:1}" = " " ]; then printf -v "$1" '%s' "$__o"; return; fi
    done
    printf -v "$1" '%s' "$__f"; }
  # 카드 배경 다듬기 (#376) — 표는 머리 · 구분 줄을 빼고 행의 마지막 칸(내용)만 · 번호 · 글머리 표시는 뗀다
  bgadd_v() {   # bgadd_v <변수> <줄> <표 줄=1>
    local __c="$2" __bs='\|' __m=$'\001' __mk='^[[:space:]]*([0-9]+[.)]|[-*+])[[:space:]]+(.*)$'
    if [ "$3" = 1 ]; then
      __c="${__c//"$__bs"/$__m}"; __c="${__c%"${__c##*[![:space:]]}"}"; __c="${__c%|}"; __c="${__c##*|}"
      __c="${__c#"${__c%%[![:space:]]*}"}"; __c="${__c%"${__c##*[![:space:]]}"}"; __c="${__c//$__m/|}"
    fi
    [[ "$__c" =~ $__mk ]] && __c="${BASH_REMATCH[2]}"
    [[ "$__c" =~ ^[[:space:]]*$ ]] || printf -v "$1" '%s' "${!1}${!1:+$'\n'}$__c"; }
  bgl_v() {   # bgl_v <변수> <줄바꿈으로 이은 본문 줄>
    local __o="" __l __h="" __st=0 __tab='^[[:space:]]*\|' __sep='^[[:space:]]*\|[-:|[:space:]]*-[-:|[:space:]]*$'
    while IFS= read -r __l; do
      if [[ "$__l" =~ $__tab ]]; then
        case "$__st" in
          0) __h="$__l"; __st=1; continue ;;                                  # 첫 줄 — 다음이 구분 줄이면 머리
          1) __st=2; if [[ "$__l" =~ $__sep ]]; then __h=""; continue; fi
             bgadd_v __o "$__h" 1; __h="" ;;
        esac
        bgadd_v __o "$__l" 1
      else
        [ -z "$__h" ] || bgadd_v __o "$__h" 1
        __h=""; __st=0
        bgadd_v __o "$__l" 0
      fi
    done <<<"$2"
    [ -z "$__h" ] || bgadd_v __o "$__h" 1
    printf -v "$1" '%s' "$__o"; }
  jesc_v() { local __j="$2"; __j="${__j//\\/\\\\}"; __j="${__j//\"/\\\"}"; __j="${__j//$'\t'/ }"; __j="${__j//$'\r'/}"; __j="${__j//$'\n'/\\n}"; printf -v "$1" '%s' "$__j"; }
  # 카드의 스크립트 시험 줄 요약 (#387) — ¦ 로 이은 PR 본문 줄을 한 줄로. 새 실패가 있는 묶음만 뒤에 따로. 형식이 아닌 줄이 있으면 1
  tsum_v() {
    local __r="$2" __l __n=0 __p=0 __f=0 __k=0 __c="" __bad=""
    while [ -n "$__r" ]; do
      if [[ "$__r" == *" ¦ "* ]]; then __l="${__r%%" ¦ "*}"; __r="${__r#*" ¦ "}"; else __l="$__r"; __r=""; fi
      __l="${__l%$'\r'}"
      [[ "$__l" =~ $TOOL_TESTS_RE ]] || return 1
      __n=$((__n+1)); __p=$((__p+BASH_REMATCH[3])); __f=$((__f+BASH_REMATCH[4])); __k=$((__k+BASH_REMATCH[5])); __c="${__c:-${BASH_REMATCH[6]}}"
      [ "${BASH_REMATCH[5]}" = 0 ] || __bad="$__bad${__bad:+, }${BASH_REMATCH[2]} ${BASH_REMATCH[5]}"
    done
    [ "$__n" -gt 0 ] || return 1
    __l="스크립트 시험 ${__n}묶음 · 통과 $__p · 새 실패 $__k"
    [ "$__f" = 0 ] || __l="$__l · 실패 $__f"
    printf -v "$1" '%s' "$__l (기준 prod $__c)${__bad:+ — 새 실패 묶음: $__bad}"
  }
  : > "$TMP/md"; : > "$TMP/dlg"; : > "$TMP/dlg-schema"; cnt_all=0; cnt_fail=0; cnt_warn=0; cnt_demo=0; summary_t=""
  for t in "${TGTS[@]}"; do
    nums="$(sort -n "$TMP/nums-$t" 2>/dev/null)"
    # 같은 이슈 · 대상에 conflict/ PR 이 열려 있으면 원 PR 은 뺀다 — conflict PR 머지로 함께 머지된다 (#92)
    declare -A CONF=() ORIG=() SHA=() DEMO=(); keep=""
    for n in $nums; do
      h="" s="" d=""
      while IFS= read -r l; do case "$l" in head=*) h="${h:-${l#head=}}" ;; sha=*) s="${s:-${l#sha=}}" ;; demo=*) d="${d:-${l#demo=}}" ;; esac; done < "$TMP/pr-$n.kv"
      SHA[$n]="$s"; DEMO[$n]="$d"
      [[ "$h" =~ ^conflict/([0-9]+)- ]] && CONF[${BASH_REMATCH[1]}]="$n"
    done
    for n in $nums; do
      h=""; while IFS= read -r l; do case "$l" in head=*) h="${l#head=}"; break ;; esac; done < "$TMP/pr-$n.kv"
      if [[ "$h" =~ ^issue/([0-9]+)- ]] && [ -n "${CONF[${BASH_REMATCH[1]}]:-}" ]; then ORIG[${BASH_REMATCH[1]}]="$n"; continue; fi
      [ "$t" != prod ] || [ -z "${PAIRP[$n]:-}" ] || continue   # AI 도구 변경 — prod PR 은 qa 카드(qa + prod 한 장)에 합쳐 나온다 (#327)
      if [ "${#NUMS[@]}" -gt 0 ]; then   # 번호를 적으면 그 PR 만 (이슈 번호 · pr:<PR 번호>)
        tl=""; while IFS= read -r l; do case "$l" in title=*) tl="${l#title=}"; break ;; esac; done < "$TMP/pr-$n.kv"
        i=""; [[ "$h" =~ ^(issue|hotfix|conflict)/([0-9]+)- ]] && i="${BASH_REMATCH[2]}"
        [ -n "$i" ] || { [[ "$tl" =~ \#([0-9]+) ]] && i="${BASH_REMATCH[1]}"; }
        hit=0; for x in "${NUMS[@]}"; do [ "$x" = "pr:$n" ] || [ "$x" = "$i" ] || [ "$x" = "pr:${PAIRQ[$n]:-x}" ] && hit=1; done
        [ "$hit" = 1 ] || continue
      fi
      keep="$keep${keep:+$'
'}$n"
    done
    nums="$keep"
    # 함께 열린 PR 끼리 차례 머지 충돌 (시연용 제외 · prod · qa) — 커밋이 없으면 가져온다
    for n in $nums; do git cat-file -e "${SHA[$n]}^{commit}" 2>/dev/null || git fetch --quiet origin "refs/pull/$n/head" 2>/dev/null; done
    n_t="$(printf '%s\n' "$nums" | grep -c '[0-9]')"
    # 쌓은 이슈의 qa 카드 (#1205) — 앞 장이 qa 에 없어 기다리는 PR 을 미리 가려 앞 장 뒤에 놓는다(앞 장 → 뒤 장 순서 · 번호가 거꾸로여도).
    # WAITPRE[PR]=qa 에 아직 없는 선행 이슈들 · PRED[PR]=그 가운데 이번 카드에 있는 앞 장 PR · WDEPTH=차례(앞 장보다 항상 큼) · COMP=선행으로 이어진 줄(한 묶음) · WROOT=묶음의 맨 앞 PR
    # WOP = 카드 의견(앞 장 🔴 이 뒤 장에 전해지게 — 위상 순서로 계산) · PROFISS = 이번 카드의 PR · PRALL = 번호를 주기 전의 열린 qa PR 전부(거른 앞 장도 찾으려고)
    declare -A WAITPRE=() WROOT=() WDEPTH=() WOP=() WKEY=() PROFISS=() PRALL=() PRED=() COMP=() CYC=() REPD=() REPN=()
    if [ "$t" = qa ] && [ "$n_t" -gt 0 ]; then
      kvh() { local l; while IFS= read -r l; do case "$l" in head=*) printf '%s' "${l#head=}"; return ;; esac; done < "$TMP/pr-$1.kv"; }
      for n in $(sort -n "$TMP/nums-$t" 2>/dev/null); do [ -s "$TMP/pr-$n.kv" ] || continue; h="$(kvh "$n")"; [[ "$h" =~ ^(issue|conflict)/([0-9]+)- ]] && PRALL[${BASH_REMATCH[2]}]="$n"; done
      for n in $nums; do h="$(kvh "$n")"; [[ "$h" =~ ^(issue|conflict)/([0-9]+)- ]] && PROFISS[${BASH_REMATCH[2]}]="$n"; done
      for n in $nums; do
        h="$(kvh "$n")"; [[ "$h" =~ ^issue/([0-9]+)- ]] || continue; wi="${BASH_REMATCH[1]}"
        stack_foreign "origin/$h" origin/prod "$wi" || continue   # 읽지 못함(2)이면 건너뛰고 아래 카드 줄이 「❔ 확인 못 함」으로 보임(#1236)
        wp="$(stack_call stack_pending "$h" "$wi" qa 2>/dev/null)"; wrc=$?
        [ "$wrc" != 1 ] || WAITPRE[$n]="$(printf '%s' "$wp" | tr '\n' ' ' | sed 's/ $//')"
      done
      for n in $nums; do for wi in ${WAITPRE[$n]:-}; do m="${PROFISS[$wi]:-}"; { [ -n "$m" ] && [ "$m" != "$n" ]; } && PRED[$n]="${PRED[$n]:-} $m"; done; done
      order=""; left="$nums"; guard=0
      while [ -n "$left" ] && [ "$guard" -le "$n_t" ]; do   # 위상 순서 — 앞 장이 모두 놓인 PR 부터
        guard=$((guard+1)); nleft=""
        for n in $left; do
          blocked=0; wd=0
          for m in ${PRED[$n]:-}; do
            [ -n "${WDEPTH[$m]:-}" ] || { blocked=1; break; }
            [ "${WDEPTH[$m]}" -lt "$wd" ] || wd=$((WDEPTH[$m]+1))
          done
          if [ "$blocked" = 1 ]; then nleft="$nleft${nleft:+$'\n'}$n"; continue; fi
          WDEPTH[$n]="$wd"; order="$order${order:+$'\n'}$n"
        done
        left="$nleft"
      done
      for n in $left; do CYC[$n]=1; WDEPTH[$n]=0; done   # 서로 기다리는 고리(와 그 뒤 장)는 멈추지 않고 번호순으로 그냥 둠
      for n in $order; do COMP[$n]="$n"; done
      ch=1; while [ "$ch" = 1 ]; do   # 선행으로 이어진 줄은 한 묶음 — 묶음 번호 = 가장 작은 PR 번호
        ch=0
        for n in $order; do for m in ${PRED[$n]:-}; do
          a="${COMP[$n]}"; b="${COMP[$m]:-}"; { [ -n "$b" ] && [ "$a" != "$b" ]; } || continue
          lo="$a"; [ "$b" -ge "$a" ] || lo="$b"; COMP[$n]="$lo"; COMP[$m]="$lo"; ch=1
        done; done
      done
      for n in $order; do   # 묶음의 맨 앞 = 차례가 가장 작은 PR(같으면 번호가 작은 것)
        c="${COMP[$n]}"
        if [ -z "${REPN[$c]:-}" ] || [ "${WDEPTH[$n]}" -lt "${REPD[$c]}" ] || { [ "${WDEPTH[$n]}" = "${REPD[$c]}" ] && [ "$n" -lt "${REPN[$c]}" ]; }; then REPD[$c]="${WDEPTH[$n]}"; REPN[$c]="$n"; fi
      done
      for n in $order; do WROOT[$n]="${REPN[${COMP[$n]}]}"; done
      for n in $left; do COMP[$n]="$n"; WROOT[$n]="$n"; order="$order${order:+$'\n'}$n"; done
      # 묶음끼리는 묶음 번호순 · 묶음 안은 위상 순서 — 쌓지 않은 PR 은 자기 자신이 묶음이라 지금처럼 PR 번호순
      nums="$(for n in $order; do printf '%s %s %s\n' "${COMP[$n]}" "${WDEPTH[$n]}" "$n"; done | sort -k1,1n -k2,2n -k3,3n | cut -d' ' -f3)"
    fi
    summary_t="$summary_t${summary_t:+ · }$t ${n_t}건"
    if [ "$t" = qa ]; then { echo "### 🟡 qa · 검수 반영 (${n_t}건)"; echo; } >> "$TMP/md"
    else { echo "### 🔴 prod · 운영 범위 지정 (${n_t}건${LASTQ:+, 최신 검수 \`$LASTQ\`})"; echo; } >> "$TMP/md"; fi
    if [ "$n_t" = 0 ]; then { echo "(열린 PR 없음)"; echo; } >> "$TMP/md"; continue; fi
    ico="$([ "$t" = qa ] && echo 🟡 || echo 🔴)"; qs=""; nq=0
    for n in $nums; do
      cnt_all=$((cnt_all+1))
      [ -s "$TMP/pr-$n.kv" ] || { echo "PR #$n: 읽지 못함" >&2; continue; }
      title="" author="" date="" head="" sha="" mg="" draft="" add="" del="" url="" demo="" mix="" sec="" build="" core="" tests="" devv="" hold="" commits="" files="" decided="" removed="" bundle="" braw=""
      while IFS= read -r l; do
        case "$l" in
          title=*) title="${title:-${l#title=}}" ;; author=*) author="${author:-${l#author=}}" ;; date=*) date="${date:-${l#date=}}" ;;
          head=*) head="${head:-${l#head=}}" ;; sha=*) sha="${sha:-${l#sha=}}" ;; mg=*) mg="${mg:-${l#mg=}}" ;;
          draft=*) draft="${draft:-${l#draft=}}" ;; add=*) add="${add:-${l#add=}}" ;; del=*) del="${del:-${l#del=}}" ;;
          url=*) url="${url:-${l#url=}}" ;; demo=*) demo="${demo:-${l#demo=}}" ;; mix=*) mix="${mix:-${l#mix=}}" ;;
          sec=*) sec="${sec:-${l#sec=}}" ;; build=*) build="${build:-${l#build=}}" ;; core=*) core="${core:-${l#core=}}" ;; tests=*) tests="${tests:-${l#tests=}}" ;; devv=*) devv="${devv:-${l#devv=}}" ;; hold=*) hold="${hold:-${l#hold=}}" ;;
          braw=*) braw="${braw:-${l#braw=}}" ;; decided=*) decided="${decided:-${l#decided=}}" ;; removed=*) removed="${removed:-${l#removed=}}" ;;
          commits=*) commits="${commits:-${l#commits=}}" ;; file=*) files="$files${files:+$'\n'}${l#file=}" ;;
        esac
      done < "$TMP/pr-$n.kv"
      # GitHub 의 파일 목록은 앞 100개까지다(#1456 · 묶음 PR 은 수백 개) — 100개가 찼으면 git 으로 전체 목록을 다시 읽어 요약 · 판정에 쓰고, 못 읽으면 아래에서 🟡 로 알린다
      filecut=0
      if [ "$t" = prod ] && [ "$(grep -c . <<< "$files")" -ge 100 ]; then   # prod 카드에서만 — qa 카드의 파일은 이슈 변경 기준(own_summary) 그대로
        fetch_pr_commit "$n" "$sha"
        if fmb="$(git merge-base "origin/$t" "$sha" 2>/dev/null)" && fall="$(git diff --name-only "$fmb" "$sha" 2>/dev/null)" && [ -n "$fall" ]; then files="$fall"; else filecut=1; fi
      fi
      nfile=0 f_doc=0 f_fe=0 f_be=0 f_test=0 f_cfg=0 f_lib=0 f_yml=0 f_scr=0
      while IFS= read -r f; do
        [ -n "$f" ] || continue; nfile=$((nfile+1))
        [[ "$f" =~ ^(docs/|README|.*\.md$) ]] && f_doc=1
        [[ "$f" == frontend/* ]] && f_fe=1
        [[ "$f" == backend/src/main/* ]] && f_be=1
        [[ "$f" == backend/src/test/* ]] && f_test=1
        [[ "$f" == scripts/* ]] && f_scr=1
        [[ "$f" =~ ^(scripts/|\.github/|AGENTS\.md|.*\.gradle$|.*package(-lock)?\.json$|.*application.*\.ya?ml$) ]] && f_cfg=1
        if [[ "$f" =~ (^|/)package\.json$ ]]; then scripts_only "$n" "$sha" "$f" || f_lib=1
        elif [[ "$f" =~ (^|/)build\.gradle$|(^|/)package-lock\.json$ ]]; then f_lib=1; fi
        [[ "$f" =~ application.*\.ya?ml$ ]] && f_yml=1
      done <<<"$files"
      iss=""; [[ "$head" =~ ^(issue|hotfix|conflict)/([0-9]+)- ]] && iss="${BASH_REMATCH[2]}"
      [ -n "$iss" ] || { [[ "$title" =~ \#([0-9]+) ]] && iss="${BASH_REMATCH[1]}"; }
      ititle="" bg=""
      if [ -n "$iss" ] && [ -e "$TMP/iss-$iss.txt" ]; then
        # = sed -n 's/^ititle=//p' | head -1 · 본문(@@ 다음)의 「## 배경」 절에서 빈 줄 뺀 것 · 없으면 빈 줄 · # 줄 뺀 본문의 앞 2줄 (다듬은 뒤 · bgl_v)
        inb=0 inbg=0 donebg=0 bgf=""
        while IFS= read -r l || [ -n "$l" ]; do
          if [ "$inb" = 0 ]; then
            [ -n "$ititle" ] || [[ "$l" != ititle=* ]] || ititle="${l#ititle=}"
            [ "$l" = "@@" ] && inb=1; continue
          fi
          if [ "$donebg" = 0 ]; then
            if [ "$inbg" = 0 ]; then [[ "$l" =~ ^##\ *배경 ]] && inbg=1
            elif [[ "$l" == "## "* ]]; then donebg=1
            elif ! [[ "$l" =~ ^[[:space:]]*$ ]]; then bg="$bg${bg:+$'\n'}$l"; fi
          fi
          if ! [[ "$l" =~ ^[[:space:]]*$ ]] && [[ "$l" != "#"* ]]; then bgf="$bgf${bgf:+$'\n'}$l"; fi
        done < "$TMP/iss-$iss.txt"
        bgl_v bg "$bg"
        if [ -z "$bg" ]; then   # 「## 배경」 이 없으면 다듬은 본문의 앞 2줄
          bgl_v bgf "$bgf"; bg="${bgf%%$'\n'*}"
          [[ "$bgf" != *$'\n'* ]] || { bgf="${bgf#*$'\n'}"; bg="$bg"$'\n'"${bgf%%$'\n'*}"; }
        fi
      fi
      # 영향 아이콘
      area=""
      [ "$f_doc" = 1 ] && area="$area📄 문서 "
      [ "$f_fe" = 1 ] && area="$area🖥 FE "
      [ "$f_be" = 1 ] && area="$area⚙ BE "
      [ "$f_test" = 1 ] && area="$area🧪 테스트 "
      [ "$f_cfg" = 1 ] && area="$area🔧 스크립트·설정 "
      sum="${area}· 파일 ${nfile}개 +${add} −${del}"
      # 검사
      ck=""; bad=0; warn=0
      case "$mix" in *생략*) ck="➖ 혼입 생략" ;; *통과*) ck="✅ 혼입" ;; *실패*) ck="❌ 혼입"; bad=1 ;; *) ck="❔ 혼입"; warn=1 ;; esac
      case "$sec" in *생략*) ck="$ck ➖ 보안 생략" ;; *실패\ 0건*확인\ 0건*|*통과*확인\ 0건*) ck="$ck ✅ 보안" ;; *실패\ [1-9]*|*보안\ 검사:\ 실패*) ck="$ck ❌ 보안"; bad=1 ;;
        *확인\ [1-9]*) ck="$ck ⚠ 보안"; warn=1 ;; *통과*) ck="$ck ✅ 보안" ;; *) ck="$ck ❔ 보안"; warn=1 ;; esac
      case "$build" in "빌드 확인: 승인 때 확인"*) ck="$ck ⏳ 빌드 승인 때 확인" ;; *성공*) ck="$ck ✅ 빌드" ;; *생략*) ck="$ck ➖ 빌드 생략" ;; *실패*) ck="$ck ❌ 빌드"; bad=1 ;; esac
      # 확인할 점 (규칙으로만)
      chk=""
      add_chk() { chk="$chk${chk:+ / }$1"; card_gate "${iss:-}" "$1"; }
      [ -z "${SUMFAIL[$n]:-}" ] || { add_chk "❔ 파일 요약 확인 못 함(GitHub 값)"; warn=1; }
      [ "$demo" = true ] && add_chk "시연용 PR — 승인 · 머지하지 않음"
      [ -n "$hold" ] && { add_chk "⏸ 보류 중: $(printf '%s' "$hold" | sed 's/^릴리스 담당 보류 ([^)]*)//; s/^ — 사유: //; s/ — 자기 PR.*$//')"; warn=1; }
      [ "$draft" = true ] && { add_chk "❌ draft"; bad=1; }
      # 임시 PR 의 머지 커밋이 충돌 없던 파일을 바꿈 (#436 · check-mix ⑤-4 의 「확인」)
      re='새 내용 ([0-9]+)\(🟡 확인: (.*)\) · ⑥'
      if [[ "$mix" =~ $re ]]; then ck="${ck/✅ 혼입/⚠ 혼입}"; add_chk "⚠ 머지 커밋이 충돌 없던 파일을 바꿈 ${BASH_REMATCH[1]}건: ${BASH_REMATCH[2]} — 직접 확인"; warn=1; fi
      re2='선행 머지 ([0-9]+)\(🟡 확인: ([^)]*)\)'
      if [[ "$mix" =~ $re2 ]]; then add_chk "⚠ 선행을 받은 머지 커밋이 자동 머지와 다르게 만든 파일 ${BASH_REMATCH[1]}건: ${BASH_REMATCH[2]} — 직접 확인"; warn=1; fi
      case "$mg" in CONFLICTING) if [ "$t" = qa ] && [ -n "${WAITPRE[$n]:-}" ]; then add_chk "ℹ 충돌 여부는 앞 장 #${WAITPRE[$n]// / #} 이 qa 에 든 뒤 다시 확인 (지금 표시는 앞 장이 빠진 qa 와 견준 것)"
        elif [ "$t" = prod ]; then add_chk "❌ 충돌 — 이슈 브랜치에 origin/prod 머지로 (3.15-5)"; bad=1
        else add_chk "❌ 충돌 — conflict/ 임시 브랜치로"; bad=1; fi ;; UNKNOWN) add_chk "머지 가능 여부 계산 중(GitHub) — 머지할 때 다시 확인" ;; esac
      case "$sec" in *확인\ [1-9]*) add_chk "⚠ 보안 「확인」 항목 — PR 본문의 판단 확인" ;; esac
      # 앞 이슈에서 본 「확인」(#1284 · pr.sh 가 이어 쌓은 이슈의 보안 줄에 따로 적음) — 그 앞 이슈가 이 대상에 이미 있을 때만 색을 바꾸지 않는다(아래 이어 쌓기 판정 뒤 · stk_in)
      sec_prior=0 stk_in=0; re3='앞 이슈에서 본 것 ([0-9]+)건'
      if [[ "$sec" =~ $re3 ]]; then sec_prior="${BASH_REMATCH[1]}"; fi
      [[ "$head" =~ ^conflict/ ]] && [ -n "$iss" ] && [ -n "${ORIG[$iss]:-}" ] && add_chk "원 PR #${ORIG[$iss]} 은 이 PR 머지로 함께 머지됨"
      if [ "$demo" != true ]; then
        later="3.15-5 순서로 다시"
        if [ "$t" = qa ]; then
          later="conflict-merge.sh 로 임시 브랜치에서 (3.15)"
          [[ "$head" != conflict/* ]] || later="conflict-merge.sh ${iss:-<번호>} qa --remake 로 다시 (3.15-3)"
        fi
        if [ "$t" = qa ] && [ "$qa_ok" = 0 ]; then
          [ "$n_t" -le 1 ] || { add_chk "❔ qa PR 끼리 순서 충돌 확인 못 함 (origin/qa 조회 실패)"; warn=1; }
        else
          for m in $nums; do
            [ "$m" != "$n" ] && [ "${DEMO[$m]}" != true ] || continue
            git_after_conflict "origin/$t" "${SHA[$m]}" "$sha"; arc=$?
            case "$arc" in
              0) add_chk "⚠ PR #$m 이 먼저 머지되면 충돌 — 머지 순서 확인 · 나중 것은 $later"; warn=1 ;;
              1) ;;
              *) # 판단 못 함(#1404) — 「충돌 없음」으로 읽지 않는다. 다만 먼저 것(#m)이 지금 대상과 충돌해 견줄 수 없는 때(모의 머지 종료 1)는 그 PR 카드가 ❌ 충돌로 막고 있으므로 전처럼 줄을 달지 않는다.
                 git merge-tree --write-tree "origin/$t" "${SHA[$m]}" >/dev/null 2>&1; [ $? = 1 ] || { add_chk "❔ PR #$m 과의 순서 충돌 확인 못 함 (모의 머지를 만들지 못함) — 머지 순서 직접 확인"; warn=1; } ;;
            esac
          done
        fi
      fi
      # prod 충돌 (#282) — 지금 origin/prod 와 모의 머지. prod PR = 보류 권장 · qa PR = prod 로 갈 때의 예고(qa 승인은 막지 않음)
      # 짝인 임시 PR 은 qa 내용이 들어 있어 건너뜀 — prod 충돌은 아래 prod PR 로 본다 (#496)
      if [ "$demo" != true ] && [ -z "${TEMPP[$n]:-}" ]; then
        git cat-file -e "$sha^{commit}" 2>/dev/null || git fetch --quiet origin "refs/pull/$n/head" 2>/dev/null || true
        git_prod_conflict "$sha"; pc=$?
        if [ "$pc" = 0 ] || { [ "$mg" = CONFLICTING ] && [ "$t" = prod ] && [ "$pc" = 1 ]; }; then
          if [ "$t" = prod ]; then add_chk "⚠ prod 충돌 — origin/prod 와 충돌: 이슈 브랜치에 origin/prod 를 머지해 푼 뒤 다시 (3.15-5)"; bad=1
          else add_chk "⚠ prod 충돌 예상 — qa 승인은 가능 · prod 로 갈 때 3.15-5 순서로"; warn=1; fi
        elif [ "$pc" = 2 ]; then add_chk "❔ prod 충돌 확인 못 함 (커밋 · origin/prod 조회 실패)"; warn=1; fi
      fi
      [ "$f_lib" = 1 ] && { add_chk "⚠ 라이브러리 변경"; warn=1; }
      [ "$f_yml" = 1 ] && { add_chk "⚠ 설정 변경"; warn=1; }
      # DB · 스키마 변경 (#637) — 패턴은 scripts/db-patterns.conf · 설정이 없으면 판정하지 않고 알림
      if [ "$DBP_N" = 0 ]; then add_chk "DB 변경 판정 안 함(설정 없음)"
      else
        dbf=""
        while IFS= read -r f; do
          [ -n "$f" ] || continue; hit=0
          for re in "${DBP_PATH[@]+"${DBP_PATH[@]}"}"; do [[ "$f" =~ $re ]] && { hit=2; break; }; done   # 2 = 경로 패턴 — 옮기기만 했어도 빼지 않음
          if [ "$hit" = 0 ]; then
            for i in "${!DBP_CONT_P[@]}"; do
              [[ "$f" =~ ${DBP_CONT_P[$i]} ]] || continue
              git cat-file -e "$sha^{commit}" 2>/dev/null || git fetch --quiet origin "refs/pull/$n/head" 2>/dev/null || true
              fc="$(git show "$sha:$f" 2>/dev/null)"; grep -qE -- "${DBP_CONT_C[$i]}" <<<"$fc" && { hit=1; break; }   # 변수에 받은 뒤 판정 — | grep -q 는 pipefail 에서 SIGPIPE 로 거짓(#1245)
            done
          fi
          # 내용 패턴에만 걸린 파일을 같은 소스 뿌리 안에서 내용 그대로 옮기기만 했으면 DB 변경이 아니다(#1284) — 경로 패턴에 걸렸거나 판정하지 못하면 그대로 뜬다
          if [ "$hit" = 1 ] && moved_only "$n" "$sha" && grep -qxF -- "$f" "$TMP/moved-$n"; then hit=0; fi
          [ "$hit" = 0 ] || dbf="$dbf${dbf:+, }$f"
        done <<<"$files"
        [ -z "$dbf" ] || { add_chk "⚠ DB 변경: $dbf — 스키마 · 데이터 영향 확인"; warn=1; }
      fi
      # 새 댓글 (#727) — 시작 때 기록한 기준 뒤에 사람이 단 댓글이 있으면 한 줄. 알리기만 하고 판정(🟡 확인 후)은 바꾸지 않는다
      if [ -n "$iss" ] && [ -s "$TMP/isc-$iss.txt" ] && cl="$(issue_seen_line "$iss" 1)" && [ -n "$cl" ]; then
        read -r csid csd <<<"$cl"
        cn="$(comments_new "$CMT_MARK"$'\n'"$(cat "$TMP/isc-$iss.txt")" "$csid" "$csd" "$ME" 1 | grep -c .)" || true   # 「댓글 확인」 뒤 · 카드를 만든 사람의 댓글은 뺌(#1245)
        [ "${cn:-0}" -eq 0 ] || add_chk "🟡 새 댓글 ${cn}건 — 승인 전에 확인 (gh issue view $iss --comments)"
      elif [ -n "$iss" ] && [ -e "$TMP/iss-$iss.txt" ] && [ ! -e "$TMP/isc-$iss.txt" ] && [ -n "$(issue_seen_line "$iss" 1)" ]; then
        add_chk "❔ 새 댓글 확인 못 함 — 댓글 조회 실패 (gh issue view $iss --comments)"; warn=1   # 조회 실패를 「새 댓글 없음」으로 읽지 않음(#1245)
      fi
      [ "$filecut" = 0 ] || { add_chk "🟡 바뀐 파일이 100개를 넘는데 전체 목록을 읽지 못해 앞 100개만 봄 — 요약 · 판정에서 빠진 파일이 있을 수 있음 (PR 의 Files changed 확인)"; warn=1; }
      # 묶음 PR (#1456 · pr.sh --bundle) — prod PR 본문에 「함께 들어가는 이슈」 절이 있으면 쌓였든 아니든 지금 커밋으로 다시 센 목록(bundle_now)과 견준다(승인 재확인과 같은 함수).
      # 같으면 고를 수 있고 목록을 보인다 · 다르거나 절이 깨졌으면(둘 이상 · 끝 표시 없음 · 번호 없음) ❌ · 커밋을 못 읽으면 ❔. qa 카드는 이 절을 읽지 않는다
      bst=3; bundle=""
      if [ "$t" = prod ] && [ -n "$braw" ]; then
        bdoc="$(bundle_parse "$(printf '%s' "$braw" | base64 -d 2>/dev/null)")"; bst=$?
        if [ "$bst" = 0 ]; then
          fetch_pr_commit "$n" "$sha"
          if bnow="$(bundle_now "$sha" "$iss" 2>&1)"; then
            bdoc="$(tr '\n' ' ' <<< "$bdoc")"; bdoc="${bdoc% }"; bnow="$(tr '\n' ' ' <<< "$bnow")"; bnow="${bnow% }"
            if [ "$bdoc" = "$bnow" ]; then
              bundle="$bnow"
              add_chk "ℹ 묶음 — 이 한 장에 앞 이슈 $(wc -w <<< "$bnow" | tr -d ' ')건이 함께 들어감: #${bnow// / #}"; add_chk "ℹ 이 카드를 고르면 위 이슈가 모두 prod 에 들어감(운영 범위) — 제목은 PR 본문 「함께 들어가는 이슈」"
            else add_chk "❌ 묶음 목록이 다름 — 본문 #${bdoc// / #} · 지금 $([ -n "$bnow" ] && printf '#%s' "${bnow// / #}" || printf 없음) (pr.sh … prod --bundle 을 다시 실행)"; bad=1; fi
          else add_chk "❌ 묶음 — 품은 이슈를 커밋으로 세지 못함${bnow:+ · $bnow} (승인 막힘)"; bad=1; fi
        else add_chk "❌ 묶음 절이 깨짐 — 시작 · 끝 표시가 하나씩이 아니거나 번호가 없음 (pr.sh … prod --bundle 을 다시 실행 · 승인 막힘)"; bad=1; fi
      fi
      # 선행 이슈 (#637) — 이슈 본문 「선행: #n」 이 이 대상(origin/<대상>)에 아직 없으면 알림 (막지 않음)
      if [ -n "$iss" ] && [ -e "$TMP/iss-$iss.txt" ]; then
        pre="$(sed -n '/^@@$/,$p' "$TMP/iss-$iss.txt" | pre_numbers | grep -vx "$iss" | paste -sd' ' -)"
        for m in $pre; do
          if ! git rev-parse --verify --quiet "origin/$t" >/dev/null; then add_chk "❔ 선행 #$m 반영 확인 못 함 (origin/$t 없음)"; warn=1
          elif [ -z "$(git log --no-merges -1 --format=%h -E --grep="^#$m( |\$)" "origin/$t" 2>/dev/null)" ]; then
            case " ${WAITPRE[$n]:-} $bundle " in *" $m "*) ;; *) add_chk "⚠ 선행 #$m 이 $t 에 아직 없음 — 먼저 반영돼야 하는지 확인"; warn=1 ;; esac   # 쌓아서 기다리는 카드는 아래 ℹ 줄이 대신함(#1205)
          fi
        done
        # 이어 쌓은 이슈(#1141) — 선행 이슈 커밋이 대상에 없으면 승인 · 머지가 막힌다(approve 재확인과 같은 판정 · origin/prod 판 gh-lib.sh)
        # 판정은 이 PR 의 커밋($sha)으로 — brief 는 origin/prod · qa 만 받아 이 PC 에 이슈 브랜치 ref 가 없을 수 있다(없으면 「읽지 못함」으로 오인 · #1236)
        sfr=1; if [ "${head#issue/}" != "$head" ]; then fetch_pr_commit "$n" "$sha"; sfr=0; stack_foreign "$sha" origin/prod "$iss" || sfr=$?; fi
        if [ "$sfr" = 2 ]; then add_chk "❔ 이어 쌓기 확인 못 함 — 커밋 목록을 읽지 못함 (승인 막힘)"; warn=1
        elif [ "$sfr" = 0 ]; then
          sp="$(stack_call stack_pending "$head" "$iss" "$t" 2>/dev/null)"; spr=$?
          case "$spr" in
            0) add_chk "ℹ 앞 이슈 위에 이어 쌓음 — 선행 이슈 커밋은 $t 에 이미 있음" ;;
            4) ;;
            1) if [ "$t" = qa ] && [ -n "${WAITPRE[$n]:-}" ]; then   # 앞 장만 기다리는 qa 카드(#1205) — 고를 수 있다 · 머지는 approve 가 앞 장이 qa 에 든 뒤에만(승인 직전 재확인은 그대로)
                 add_chk "ℹ 앞 장 #${WAITPRE[$n]// / #} 다음에 들어감 — 앞 장이 qa 에 든 뒤에만 승인 · 머지됨(그 전에는 멈춤)"
                 add_chk "ℹ 충돌이 나면 임시 PR 이 같은 승인으로 들어감 — 충돌 없던 파일을 손대면 다시 카드"
                 for wi in ${WAITPRE[$n]}; do
                   if [ -n "${PROFISS[$wi]:-}" ]; then
                     case "${WOP[${PROFISS[$wi]}]:-}" in 🔴*) add_chk "⏸ 앞 장 #$wi 보류 — 함께 멈춤"; bad=1 ;; esac
                   elif [ -n "${PRALL[$wi]:-}" ]; then add_chk "ℹ 앞 장 #$wi 은 이번 카드에 없음(열린 qa PR #${PRALL[$wi]}) — 카드를 고른 범위에 넣지 않았음"   # 번호를 주어 거른 것 — 이 이유만으로 🟡 이 되지 않음
                   else add_chk "⚠ 앞 장 #$wi 은 qa 에 없고 열린 qa PR 도 없음 — 그 장을 먼저 올려야 이 장이 머지됨"; warn=1; fi
                 done
               elif [ "$bst" != 3 ]; then :   # 묶음 PR — 위에서 목록을 견줘 ℹ 또는 ❌ 를 이미 적음
               else add_chk "❌ 이어 쌓음 — 선행 #$(printf '%s' "$sp" | tr '\n' ' ')의 커밋이 $t 에 아직 없음 (승인 · 머지 막힘 — 그 이슈를 먼저)"; bad=1; fi ;;
            *) add_chk "❔ 이어 쌓기 선행 확인 못 함 (승인 막힘)"; warn=1 ;;
          esac
        fi
      fi
      if [ "$sec_prior" -gt 0 ] 2>/dev/null; then
        # 앞 이슈가 이 대상에 있는지 — 이 이슈 브랜치의 커밋으로 본다. 충돌 임시 PR(conflict/<번호>-qa)은 qa 를 머지한 것이라 원 PR 의 브랜치 · 커밋으로.
        # prod 뒤에 다른 이슈 커밋이 없음(앞 이슈가 prod 까지 듦 · 1) 또는 있어도 모두 대상에 있음(stack_pending 0)이면 있음. 읽지 못하면(2 · 원 PR 없음) 없음으로 — 노란색 그대로
        ph="$head" ps="$sha"
        if [[ "$head" =~ ^conflict/ ]]; then
          ph="" ps=""
          if [ -n "${ORIG[$iss]:-}" ]; then ph="$(grep -m1 '^head=' "$TMP/pr-${ORIG[$iss]}.kv" 2>/dev/null | cut -d= -f2-)"; ps="$(grep -m1 '^sha=' "$TMP/pr-${ORIG[$iss]}.kv" 2>/dev/null | cut -d= -f2-)"
          elif [ -n "$iss" ]; then
            # 원 qa PR 이 없음(올리기 전에 충돌이면 만들지 않는다 · #1491) — 이슈 브랜치가 하나이고 임시 브랜치의 이슈 쪽 부모를 품을 때만 그 브랜치로
            git fetch --quiet origin "+refs/heads/issue/$iss-*:refs/remotes/origin/issue/$iss-*" 2>/dev/null || true
            ib="$(git for-each-ref --format='%(refname:short)' "refs/remotes/origin/issue/$iss-*" 2>/dev/null)"
            fetch_pr_commit "$n" "$sha"
            if [ -n "$ib" ] && [[ "$ib" != *$'\n'* ]] && git merge-base --is-ancestor "$sha^1" "$ib" 2>/dev/null; then ph="${ib#origin/}"; ps="$(git rev-parse --verify --quiet "$ib")" || ps=""; fi
          fi
        fi
        if [ -n "$iss" ] && [ -n "$ps" ] && [ "${ph#issue/}" != "$ph" ]; then
          fetch_pr_commit "${ORIG[$iss]:-$n}" "$ps"; sfr=0; stack_foreign "$ps" origin/prod "$iss" || sfr=$?
          case "$sfr" in 1) stk_in=1 ;; 0) stack_call stack_pending "$ph" "$iss" "$t" >/dev/null 2>&1 && stk_in=1 ;; esac
        fi
        if [ "$stk_in" = 1 ]; then add_chk "ℹ 보안 「확인」 가운데 앞 이슈에서 본 것 ${sec_prior}건 — 앞 이슈가 $t 에 이미 있음(그 카드에서 본 것)"
        else ck="${ck/✅ 보안/⚠ 보안}"; add_chk "⚠ 보안 「확인」 가운데 앞 이슈에서 본 것 ${sec_prior}건 — 앞 이슈가 $t 에 아직 없거나 확인 못 함 · 앞 장과 함께 확인"; warn=1; fi
      fi
      if [ "$f_be" = 1 ]; then
        apiok=1
        if [ "$t" = prod ]; then   # prod 카드도 qa 처럼 git 으로 만든다(#1456) — gh pr diff 는 큰 PR 에서 실패하고, 실패를 「새 주소 없음」으로 읽으면 안 된다
          fetch_pr_commit "$n" "$sha"
          git -c core.quotePath=false diff "origin/prod...$sha" > "$TMP/diff-$n" 2>/dev/null || { apiok=0; rm -f "$TMP/diff-$n"; }
        fi
        if [ "$apiok" = 0 ]; then add_chk "❔ 새 API 주소 확인 못 함 — 바뀐 내용(diff)을 만들지 못함"; warn=1
        else
          api_new "$n" "$sha"; ep="$API_NEW"
          [ -z "$ep" ] || { add_chk "⚠ 새 API 주소: $ep — 외부 공개해도 되는지"; warn=1; }
          [ "$API_MOVED" = 0 ] || add_chk "ℹ 주소는 그대로 · 자리만 옮김 ${API_MOVED}건"
        fi
      fi
      if [ "$t" = prod ] && [ -n "$LASTQ" ] && [ "${head#issue/}" != "$head" ]; then
        git cat-file -e "$sha^{commit}" 2>/dev/null || git fetch --quiet origin "refs/pull/$n/head" 2>/dev/null
        if ! git cat-file -e "$sha^{commit}" 2>/dev/null; then add_chk "❔ 최신 검수 포함 여부 확인 못 함 (커밋을 가져오지 못함)"; warn=1
        elif ! git merge-base --is-ancestor "$sha" "$LASTQ" 2>/dev/null; then
          # AI 도구 변경이고 qa 를 거쳤으면(임시 PR 을 따로 머지한 뒤 등) QAS 확인 생략 (#496 · 지침 3.4-7) — 시험 줄 조건은 그대로
          git fetch --quiet origin qa 2>/dev/null || true
          if [ "$local_ok" = 1 ] && is_tool_only_ref "$sha" origin/prod && git merge-base --is-ancestor "$sha" origin/qa 2>/dev/null; then
            add_chk "AI 도구 변경 · qa 반영됨 — QAS 포함 확인 생략 (지침 3.4-7)"
            if [ "$f_scr" = 1 ] && ! tool_tests_ok "- ${tests// ¦ /$'\n'- }"; then add_chk "❌ scripts/ 를 바꿨는데 스크립트 시험이 형식 · 새 실패 0 이 아님${TOOL_TESTS_WHY:+ ($TOOL_TESTS_WHY)} — prod 머지 조건(지침 3.18)"; bad=1; fi
          else add_chk "❌ 최신 검수 $LASTQ 에 없음 — 검수 먼저"; bad=1; fi
        fi
      fi
      # 핵심 규칙 (#678) — PR head 로 guide-check.sh core 를 다시 돌려 판정한다. 본문 「핵심 규칙:」 줄은 표시용 — AI 도구 변경인데 줄이 없거나 다시 센 값과 다르면 🔴
      fetch_pr_commit "$n" "$sha"; core_recheck "$sha"
      if [ "$CORE_RC" = 2 ]; then add_chk "❔ 핵심 규칙 점검을 하지 못함 ($CORE_WHY)"; warn=1
      elif [ "$CORE_RC" != 3 ]; then
        if [ "$CORE_RC" = 1 ]; then add_chk "❌ 핵심 규칙 — 없음 $CORE_MISS · 읽는 파일 밖 $CORE_OUTS: $CORE_DETAIL (지침 수정 중 빠지거나 자동으로 안 읽히는 파일로 밀림 · bash scripts/guide-check.sh core --ref $sha)"; bad=1; fi
        # 본문 줄은 표시용(pr.sh 는 prod · qa+prod 일 때만 씀) — 없으면 넘어가고, 있는데 다시 센 값과 다르면 🔴
        if [ -n "$core" ] && ! [[ "$core" =~ ^핵심\ 규칙:\ [0-9]+개\ 중\ 없음\ ${CORE_MISS}\ ·\ 읽는\ 파일\ 밖\ ${CORE_OUTS}\ · ]]; then add_chk "❌ 핵심 규칙: PR 본문 줄이 기계가 다시 센 값(없음 ${CORE_MISS} · 읽는 파일 밖 ${CORE_OUTS})과 다름 — pr.sh 를 다시 실행"; bad=1; fi
        [ "$CORE_CHG" = 0 ] || { add_chk "⚠ 핵심 규칙 목록 변경 ${CORE_CHG}줄 — 지운 · 더한 줄을 보고 일부러 바꾼 것인지 확인: ${CORE_CHGTXT}"; warn=1; }
      fi
      # 기존 시험 지움 · 고침 (#698) — scripts/tests 를 건드린 PR 만 test-change.sh 를 부른다(글만 비교 · 시험을 돌리지 않음). 🟡 확인만 하고 막지 않음
      # 충돌 임시 PR(#1491)은 두 가지로 본다 — ① 이슈 쪽 부모(sha^1)를 prod 부터: 그 이슈가 바꾼 것(앞 판이 대상에 이미 있어도 보임)
      # ② 임시 브랜치를 대상과의 공통 조상(합친 때의 대상)부터: 충돌을 풀며 대상의 시험을 지운 것. 임시 브랜치를 prod 부터 보면 대상에 든 남의 변경까지 세어 쓰지 않는다
      tcsha="$sha"; [[ "$head" != conflict/* ]] || tcsha="$sha^1"
      tcl=""; tcmb="$(git merge-base origin/prod "$tcsha" 2>/dev/null)" || tcmb=""
      if [ -n "$tcmb" ] && ! git diff --quiet "$tcmb" "$tcsha" -- scripts/tests 2>/dev/null; then
        tcl="$(bash "$HERE/test-change.sh" "$tcsha" --base origin/prod 2>/dev/null)" || tcl=""
        [ -z "$tcl" ] || { add_chk "⚠ ${tcl} — 정당한 수정인지 확인 (막지 않음)"; warn=1; }
      fi
      if [[ "$head" == conflict/* ]]; then
        tcmb="$(git merge-base "origin/$t" "$sha" 2>/dev/null)" || tcmb=""
        if [ -n "$tcmb" ] && ! git diff --quiet "$tcmb" "$sha" -- scripts/tests 2>/dev/null; then
          tcm="$(bash "$HERE/test-change.sh" "$sha" --base "origin/$t" 2>/dev/null)" || tcm=""
          [ -z "$tcm" ] || [ "$tcm" = "$tcl" ] || { add_chk "⚠ $t 에 견줘 ${tcm} — 정당한 수정인지 확인 (막지 않음)"; warn=1; }
        fi
      fi
      # dev 판 시험 (#920) — PR 본문의 「dev 판 시험(dev …)」 줄(pr.sh 가 dev 판으로 돌려 씀). 새 실패 · 확인 못 함은 🟡 확인만 하고 막지 않음(앞 이슈 탓일 수 있음)
      if [ -n "$devv" ]; then
        if [[ "$devv" =~ ^dev\ 판\ 시험\(dev\ [0-9a-f]+\):\ 묶음\ [0-9]+\ ·\ 통과\ [0-9]+\ ·\ 새\ 실패\ ([0-9]+)$ ]]; then
          if [ "${BASH_REMATCH[1]}" = 0 ]; then add_chk "✅ $devv"
          else add_chk "🟡 $devv — 앞서 dev 에 머지된 다른 도구 변경 탓일 수 있음 · 확인 후 승인 (막지 않음 · 지침 3.10)"; warn=1; fi
        else add_chk "🟡 ${devv} — dev 판 시험을 확인하지 못함 (막지 않음)"; warn=1; fi
      fi
      # AI 도구 변경 짝 (#327) — qa 카드 한 장에 prod PR 도 묶는다 (prod PR 의 충돌 · 검사 · 시험 결과까지 이 카드의 의견에 반영). 일반 이슈는 PP 가 비어 그대로.
      PP=""; tl="$t"; apline="$t · PR #$n · HEAD $sha"
      if [ "$t" = qa ] && [ -n "${PAIRQ[$n]:-}" ]; then
        PP="${PAIRQ[$n]}"; tl="qa+prod"; ps="" pg="" pd="" pdm="" pmx="" psc="" pt=""
        while IFS= read -r l; do
          case "$l" in sha=*) ps="${ps:-${l#sha=}}" ;; mg=*) pg="${pg:-${l#mg=}}" ;; draft=*) pd="${pd:-${l#draft=}}" ;; demo=*) pdm="${pdm:-${l#demo=}}" ;;
            mix=*) pmx="${pmx:-${l#mix=}}" ;; sec=*) psc="${psc:-${l#sec=}}" ;; tests=*) pt="${pt:-${l#tests=}}" ;;
            decided=*) decided="${decided:-${l#decided=}}" ;; removed=*) removed="${removed:-${l#removed=}}" ;; esac
        done < "$TMP/pr-$PP.kv"
        apline="qa+prod · qa PR #$n · HEAD $sha · prod PR #$PP · HEAD $ps"
        add_chk "qa + prod 한 카드 — prod PR #$PP 도 함께 승인 · 머지 (AI 도구 변경 · QAS · PROD 릴리스 없음 · 지침 3.4-7)"
        [ "$pdm" != true ] || { add_chk "시연용 PR(prod #$PP) — 승인 · 머지하지 않음"; bad=1; }
        [ "$pd" != true ] || { add_chk "❌ prod PR #$PP draft"; bad=1; }
        [ "$pg" != CONFLICTING ] || { add_chk "❌ prod PR #$PP 충돌"; bad=1; }
        case "$pmx$psc" in *실패\ [1-9]*|*혼입\ 검사:\ 실패*|*보안\ 검사:\ 실패*) add_chk "❌ prod PR #$PP 혼입 · 보안 검사 실패"; bad=1 ;; esac
        git cat-file -e "$ps^{commit}" 2>/dev/null || git fetch --quiet origin "refs/pull/$PP/head" 2>/dev/null || true
        git_prod_conflict "$ps"; ppc=$?
        [ "$ppc" != 0 ] || { add_chk "❌ prod 충돌 — prod PR #$PP 가 origin/prod 와 충돌: 이슈 브랜치에 origin/prod 를 머지해 푼 뒤 다시 (3.15-5)"; bad=1; }
        [ "$ppc" != 2 ] || { add_chk "❔ prod PR #$PP 의 prod 충돌 확인 못 함 (커밋 · origin/prod 조회 실패)"; warn=1; }   # 판단 못 함을 「충돌 없음」으로 읽지 않음(#1404)
        if [ "$f_scr" = 1 ]; then
          tsum=""; tsum_v tsum "$pt" || tsum=""
          if [ -n "$pt" ] && tool_tests_ok "- ${pt// ¦ /$'\n'- }"; then add_chk "✅ ${tsum:-$pt}"
          else [ -z "$tsum" ] || add_chk "$tsum"; add_chk "❌ scripts/ 를 바꿨는데 prod PR 본문의 스크립트 시험이 형식 · 새 실패 0 이 아님${TOOL_TESTS_WHY:+ ($TOOL_TESTS_WHY)} — prod 머지 조건(지침 3.18)"; bad=1; fi
        fi
      fi
      if [ "$t" = qa ] && [ "$local_ok" = 1 ]; then
        fetch_pr_commit "$n" "$sha"
        irh=0; is_revert_head "$head" "$sha" || irh=$?
        case "$irh" in 0) add_chk "되돌림 — 승인해도 prod 로 안 감" ;; 2) add_chk "❔ 되돌림인지 확인 못 함 — 커밋 목록을 읽지 못함"; warn=1 ;; esac
      fi
      if [ "$t" = prod ] || [ -n "$PP" ]; then add_chk "🔁 qa · dev 동기화 함께"; fi   # 승인하면 prod 머지 뒤 prod → qa · dev 동기화 PR 까지 머지 (#667)
      [ -n "$chk" ] || chk="없음 — 검사 통과 · 규칙상 확인할 항목 없음"
      # 의견 (규칙)
      if [ "$demo" = true ]; then op="🔴 보류 (시연용)"; cnt_demo=$((cnt_demo+1))
      elif [ "$bad" = 1 ]; then op="🔴 보류"; cnt_fail=$((cnt_fail+1))
      elif [ "$warn" = 1 ]; then op="🟡 확인 후"; cnt_warn=$((cnt_warn+1))
      else op="🟢 승인 권장"; fi
      ttl="#${iss:-?} ${ititle:-$title}"
      [ -n "$commits" ] || commits="머지 커밋만 — 기준 받기 · 충돌 해결 (이슈 변경은 이미 $t 에 있음)"
      cut1_v bgc "${bg:-(이슈 본문 없음)}" 160; cm="${commits:-(PR 본문에 변경 목록 없음)}"; cut1_v chg "${cm// ¦ / · }" 160
      cell_v c_t "${ititle:-$title}"; cell_v c_sum "$sum"; cell_v c_bg "$bgc"; cell_v c_chg "$chg"; cell_v c_chk "$chk"
      # 이슈 세션 보고 두 칸 (#559) — 한 줄씩 · 비어 있으면 ⚠ (「없음」은 빈 것이 아님 · 의견 · 승인은 바꾸지 않음)
      # 충돌 임시 PR 의 칸이 비면 처음 PR 의 칸을 씀 (#1364) — 처음 PR 의 HEAD 가 이 임시 PR 이 품은 이슈 HEAD(첫 부모)와 같을 때만
      if [[ "$head" =~ ^conflict/ ]] && [ -n "$iss" ] && [ -n "${ORIG[$iss]:-}" ] && { [ -z "$decided" ] || [ -z "$removed" ]; }; then
        fetch_pr_commit "$n" "$sha"
        ob="$TMP/pr-${ORIG[$iss]}.kv"
        if [ "$(sed -n '/^sha=/{s/^sha=//p;q}' "$ob" 2>/dev/null)" = "$(git rev-parse --verify --quiet "$sha^1")" ]; then
          ov="$(sed -n '/^decided=./{s/^decided=//p;q}' "$ob")"; [ -n "$decided" ] || [ -z "$ov" ] || decided="(처음 PR #${ORIG[$iss]}) $ov"
          ov="$(sed -n '/^removed=./{s/^removed=//p;q}' "$ob")"; [ -n "$removed" ] || [ -z "$ov" ] || removed="(처음 PR #${ORIG[$iss]}) $ov"
        fi
      fi
      cut1_v dec "${decided:-⚠ 비어 있음}" 120; cut1_v rem "${removed:-⚠ 비어 있음}" 120; cell_v c_dec "$dec"; cell_v c_rem "$rem"
      wrapc_v decw 34 "$dec"; wrapc_v remw 34 "$rem"
      asked="${asked:-} #${iss:-?}"
       links="${iss:+https://github.com/$REPO/issues/$iss · }$url (PR #$n · HEAD $sha)"
      [ -z "$PP" ] || links="$links · prod PR #$PP (HEAD $ps)"
      {
        echo "| $ico 이슈 #${iss:-?} | $c_t | 검사 | 의견 |"
        echo "|:-:|---|---|:-:|"
        echo "| ↳ 요약 | $c_sum | $ck | $op |"
        echo "| ↳ 작업자 | 👤 $author · $date 작성 | | |"
        echo "| ↳ 배경 | $c_bg | | |"
        echo "| ↳ 변경 | $c_chg | | |"
        echo "| ↳ 확인 | $c_chk | | |"
        echo "| ↳ 정한 것 | $c_dec | | |"
        echo "| ↳ 지움 · 합침 | $c_rem | | |"
        echo "| ↳ 링크 | $links | | |"
        echo
      } >> "$TMP/md"
      # 선택 창 카드 (questions 는 승인 선택지에만 미리보기 · #387)
      # 변경: 커밋 앞 4개 · 34자 (= sed 's/ ¦ /\n/g' | head -4 | cut1 34 · 빈 줄 뺌)
      chgc=""; rest="$commits"; k=0
      while [ "$k" -lt 4 ]; do
        k=$((k+1))
        if [[ "$rest" == *" ¦ "* ]]; then l="${rest%%" ¦ "*}"; rest="${rest#*" ¦ "}"; else l="$rest"; rest=""; k=4; fi
        cut1_v l "$l" 34; [ -n "$l" ] && chgc="$chgc${chgc:+$'\n'          }$l"
      done
      [ -n "$chgc" ] || chgc="(없음)"
      # 확인: " / " 로 나눠 34자 줄바꿈
      chkc=""; rest="$chk"
      while [ -n "$rest" ]; do
        if [[ "$rest" == *" / "* ]]; then l="${rest%%" / "*}"; rest="${rest#*" / "}"; else l="$rest"; rest=""; fi
        [ -n "$l" ] && { wrapc_v l 34 "$l"; chkc="$chkc${chkc:+$'\n'          }$l"; }
      done
      first1_v bgl "${bg:-(이슈 본문 없음)}"; wrapc_v bgl 34 "$bgl"
       card="$ico 이슈 #${iss:-?} · ${ititle:-$title}"$'\n\n'"↳ 요약   $sum"$'\n'"↳ 검사   $ck"$'\n'"↳ 의견   $op"$'\n'"↳ 작업자 👤 $author · $date"$'\n'"↳ 배경   $bgl"$'\n'"↳ 변경   $chgc"$'\n'"↳ 확인   $chkc"$'\n'"↳ 정한 것 $decw"$'\n'"↳ 지움·합침 $remw"$'\n'"↳ 링크   ${iss:+https://github.com/$REPO/issues/$iss}"$'\n'"          $url"$'\n'"↳ 승인 대상 $apline"
      card="${card//\`/}"   # 코드 표시(`)는 선택 창에서 간격을 깨므로 뺀다
      jesc_v c "$card"
      case "$op" in "🟢"*) key=1 ;; "🟡"*) key=2 ;; "🔴 보류 (시연용)") key=4 ;; *) key=3 ;; esac
      # 쌓은 줄은 선행 순서가 의견 색보다 먼저(#1205) — 줄의 맨 앞 PR 의 색 · 번호로 묶고 줄 안에서는 차례대로. 쌓지 않은 PR 은 자기 자신이 줄이라 지금과 같은 순서
      WOP[$n]="$op"; WKEY[$n]="$key"; wroot="${WROOT[$n]:-$n}"; wdep="${WDEPTH[$n]:-0}"
      gk="${WKEY[$wroot]:-$key}"
      sp="\"${t}_${iss:-pr$n}\":{\"type\":\"string\",\"title\":\"$(jesc "$tl · #${iss:-?} ${ititle:-$title}")\",\"description\":\"$c\",\"enum\":[\"승인 · 머지\",\"취소\",\"보류\",\"건너뜀\"]},\"${t}_${iss:-pr$n}_reason\":{\"type\":\"string\",\"title\":\"#$n 사유\",\"description\":\"취소 · 보류는 필수 · 승인은 선택\"}"
      printf '%s\t%05d\t%02d\t%05d\t%s\t%s\n' "$gk" "$wroot" "$wdep" "$n" "$sp" "${t}_${iss:-pr$n}" >> "$TMP/s-$t"
      q="{\"question\":\"$(jesc "$ico $tl · 이슈 #${iss:-?} · ${ititle:-$title} (사유는 메모)")\",\"header\":\"$tl · #${iss:-?}\",\"multiSelect\":false,\"options\":[{\"label\":\"✅ 승인 · 머지\",\"description\":\"$(jesc "$op")\",\"preview\":\"$c\"},{\"label\":\"❌ 취소\",\"description\":\"PR 닫기 · 사유는 메모\"},{\"label\":\"⏸ 보류\",\"description\":\"열어 둠 · 사유는 메모\"}]}"
      printf '%s\t%05d\t%02d\t%05d\t%s\n' "$gk" "$wroot" "$wdep" "$n" "$q" >> "$TMP/q-$t"
    done
    if [ -s "$TMP/q-$t" ]; then
      sort -t$'\t' -k1,1n -k2,2n -k3,3n -k4,4n "$TMP/q-$t" | cut -f5- | while IFS= read -r q; do
        qs="$qs${qs:+,}$q"; nq=$((nq+1))
        if [ "$nq" = 4 ]; then echo "{\"questions\":[$qs]}" >> "$TMP/dlg"; qs=""; nq=0; fi
      done
      # while 이 subshell 이라 남은 것은 다시 계산
      tot="$(wc -l < "$TMP/q-$t")"; rest=$(( tot % 4 ))
      [ "$rest" = 0 ] || { qs="$(sort -t$'\t' -k1,1n -k2,2n -k3,3n -k4,4n "$TMP/q-$t" | cut -f5- | tail -n "$rest" | paste -sd, -)"; echo "{\"questions\":[$qs]}" >> "$TMP/dlg"; }
    fi
    if [ -s "$TMP/s-$t" ]; then   # requestedSchema 형식 — 대상 하나 = 창 하나
      props="$(sort -t$'\t' -k1,1n -k2,2n -k3,3n -k4,4n "$TMP/s-$t" | cut -f5 | paste -sd, -)"
      req="$(sort -t$'\t' -k1,1n -k2,2n -k3,3n -k4,4n "$TMP/s-$t" | cut -f6 | sed 's/.*/"&"/' | paste -sd, -)"
      echo "{\"message\":\"$(jesc "$ico $t · ${n_t}건 — 이슈마다 승인 · 머지 / 취소 / 보류 / 건너뜀을 고르고 사유를 적으세요")\",\"requestedSchema\":{\"type\":\"object\",\"properties\":{$props},\"required\":[$req]}}" >> "$TMP/dlg-schema"
    fi
  done
  # 원래 세션 확인 (#559 · 지침 3.10 의 1-1) — stderr 로 · 선택 창에 넣는 출력(stdout)보다 먼저 · 선택 창 내용은 그대로
  if [ "$cnt_all" -gt 0 ]; then
    { echo "[원래 세션 확인 — 선택 창 전 (지침 3.10 의 1-1) · 대상 이슈:$(printf '%s\n' $asked | sort -u | tr '\n' ' ' | sed 's/^/ /; s/ $//')]"
      echo "  □ 이슈 세션 보고의 핵심 결과를 실제 레포에서 직접 다시 돌렸는가 (스크립트면 그 명령 — 이슈 브랜치 판 · 앱이면 해당 화면 · API 면 그 호출)"
      echo "  prod 카드 HEAD 가 직접 확인한 qa 카드 때와 같으면 diff 대조로 대신한다 (1-1)"
      echo "  결과가 다르면 선택 창을 띄우기 전에 사람에게 알리고 권장(보류 등)을 붙인다. 이 안내는 선택 창에 넣지 않는다."
    } >&2
  fi
  if [ "$DIALOG" = 1 ]; then
    echo "[선택 창 — 아래 출력을 고치지 않고 그대로 질문 창에 넣는다 · 말로 묻지 않고 카드를 줄이거나 다듬지 않는다 (AGENTS 11 · 지침 3.10)]" >&2
    case "$DFMT" in schema) cat "$TMP/dlg-schema" 2>/dev/null ;; *) cat "$TMP/dlg" ;; esac
    echo "⏱ 브리핑에 걸린 시간 ${SECONDS}초" >&2   # 선택 창 출력에는 넣지 않는다(#1246)
    exit 0
  fi
  echo "## 📋 PR 브리핑 · $(date '+%Y-%m-%d %H:%M')"
  echo "> $summary_t · 검사 실패·보류 $cnt_fail · 확인 필요 $cnt_warn · 시연용 $cnt_demo · 승인 권장 $((cnt_all-cnt_fail-cnt_warn-cnt_demo))"
  # 참고 한 줄 (#165) — prod 머지 · PROD 태그 없음 (해당 있을 때만 · 릴리스를 권하지 않음)
  case " ${TGTS[*]} " in *" prod "*)
    UT="$(gh_prod_untagged)"
    [ -z "$UT" ] || echo "> ℹ 참고 — prod 머지 · PROD 태그 없음: $UT (운영 범위는 릴리스 담당이 지정 · 지침 3.10)" ;;
  esac
  echo
  cat "$TMP/md"
  echo
  echo "⏱ 브리핑에 걸린 시간 ${SECONDS}초"   # 카드 안이 아니라 끝에 한 줄(#1246)
  exit 0
fi

# ---- approve · reject · hold ----
[ "${#NUMS[@]}" -gt 0 ] || die "이슈 번호를 적으세요 — review.sh $CMD <qa|prod> <이슈 번호…>"
NOW="$(date '+%Y-%m-%d %H:%M')"; WHY="${REASON:+ — 사유: $REASON}"
# prod 머지 뒤 qa · dev 동기화 (#667) — prod 승인에 포함. 방금 머지한 prod 커밋을 qa · dev 에 PR(head=prod)로 머지해 역사가 꼬이지 않게 한다(충돌 임시 PR 줄이기).
# 머지는 「합친 결과 트리 == 대상의 현재 트리」(대상에 새로 들어오는 내용 0)일 때만 · 아니면 PR 을 만들지 않고 보고만 · 충돌 · 판정불가면 PR 을 닫고 보고.
# 동기화가 실패해도 prod 머지는 이미 성공이라 경고만 한다(종료 코드를 바꾸지 않음). 이미 포함돼 있으면 PR 을 만들지 않는다. 브랜치 삭제는 하지 않는다(head 가 prod).
sync_prod() {   # <마지막으로 머지한 prod PR 번호> <이슈 번호 · 여럿이면 쉼표> [<앞서 머지한 prod PR 번호> …] (#1093: 여러 장이면 마지막 머지 커밋 하나로 qa · dev 에 한 번씩)
  local pn="$1" is="$2" msha t rtree ttree url sn mg now i files prev=("${@:3}") ep em isd
  isd="#${is:-?}"; isd="${isd//,/ · #}"
  msha="$(gh_ pr view "$pn" --json mergeCommit --jq '.mergeCommit.oid' 2>/dev/null)" || msha=""
  [[ "$msha" =~ ^[0-9a-f]{40}$ ]] || { echo "⚠ qa · dev 동기화: 머지 커밋을 읽지 못해 건너뜀 — 원래 세션에 보고" >&2; return 0; }
  git fetch --quiet origin prod qa dev 2>/dev/null && git cat-file -e "$msha^{commit}" 2>/dev/null \
    || { echo "⚠ qa · dev 동기화: origin 을 가져오지 못해 건너뜀 — 원래 세션에 보고" >&2; return 0; }
  # 앞서 머지한 장들은 마지막 머지 커밋의 조상이어야 한 번에 포함된다 — 아니면 그 장은 따로 동기화한다 (#1093)
  for ep in ${prev[@]+"${prev[@]}"}; do
    em="$(gh_ pr view "$ep" --json mergeCommit --jq '.mergeCommit.oid' 2>/dev/null)" || em=""
    if [[ "$em" =~ ^[0-9a-f]{40}$ ]] && git cat-file -e "$em^{commit}" 2>/dev/null && git merge-base --is-ancestor "$em" "$msha" 2>/dev/null; then :
    else echo "⚠ 동기화: 앞 장 PR #$ep 의 머지 커밋이 마지막 머지의 조상으로 확인되지 않음 — 그 장은 따로 동기화" >&2; sync_prod "$ep" "$is"; fi
  done
  for t in qa dev; do
    git rev-parse --verify --quiet "origin/$t" >/dev/null || { echo "⚠ 동기화 $t: origin/$t 없음 — 건너뜀" >&2; continue; }
    if git merge-base --is-ancestor "$msha" "origin/$t" 2>/dev/null; then echo "  동기화 $t: 이미 prod 최신을 포함 — PR 만들지 않음"; continue; fi
    if ! rtree="$(git merge-tree --write-tree "origin/$t" "$msha" 2>/dev/null)"; then
      echo "⚠ 동기화 $t: prod 와 합치면 충돌 — PR 만들지 않음 · 원래 세션에 보고" >&2; continue; fi
    ttree="$(git rev-parse "origin/$t^{tree}")"
    if [ "$rtree" != "$ttree" ]; then
      files="$(git diff --name-only "$ttree" "$rtree" 2>/dev/null | head -5 | paste -sd, -)"
      echo "⚠ 동기화 $t: $t 의 내용이 바뀜(${files:-?}) — 내용 변경 0 이 아니라 PR 만들지 않음 · 원래 세션에 보고" >&2; continue; fi
    url="$(gh_ pr create --base "$t" --head prod --title "동기화 prod → $t (${isd} prod 머지 뒤)" \
      --body "prod 머지 뒤 동기화 — 내용 변경 0 (합친 결과 == $t 현재 내용) · prod 커밋 $msha
연결 이슈: ${isd//·/,}" 2>/dev/null | tail -1)" || url=""
    sn="${url##*/}"
    [[ "$sn" =~ ^[0-9]+$ ]] || { echo "⚠ 동기화 $t: PR 을 만들지 못함 — 원래 세션에 보고" >&2; continue; }
    mg="" now=""
    for i in 1 2 3 4 5 6 7 8 9 10; do
      IFS=$'\t' read -r mg now <<<"$(gh_ pr view "$sn" --json mergeable,headRefOid --jq '[.mergeable,.headRefOid]|@tsv' 2>/dev/null)"
      [ "$mg" = UNKNOWN ] || [ -z "$mg" ] || break; sleep 2
    done
    if [ "$mg" != MERGEABLE ] || [ "$now" != "$msha" ]; then
      gh_ pr close "$sn" --comment "동기화 중단 — GitHub 판정 ${mg:-?} · head ${now:-?} (머지한 prod $msha 와 다르거나 판정불가)" >/dev/null 2>&1 || true
      echo "⚠ 동기화 $t: PR #$sn 이 머지 가능으로 판정되지 않음(${mg:-?}) 또는 prod 가 그새 바뀜 — 머지하지 않고 PR 닫음 · 원래 세션에 보고" >&2; continue; fi
    gh_ pr merge "$sn" --merge --match-head-commit "$msha" --subject "Merge PR #$sn → $t (동기화)" --body "연결 이슈: ${isd//·/,}" >/dev/null 2>"$TMP/sync.err" \
      || { cat "$TMP/sync.err" >&2; gh_ pr close "$sn" --comment "동기화 머지 실패 — 닫음" >/dev/null 2>&1 || true; echo "⚠ 동기화 $t: PR #$sn 머지 실패 — PR 닫음 · 원래 세션에 보고" >&2; continue; }
    echo "  동기화 $t: prod → $t PR #$sn 머지 완료 (내용 변경 0)"
  done
  return 0
}
issof() { local i; i="$(printf '%s' "$1" | sed -nE 's#^(issue|hotfix|conflict)/([0-9]+)-.*#\2#p')"
          [ -n "$i" ] || i="$(printf '%s' "$2" | grep -oE '#[0-9]+' | head -1 | tr -d '#')"; printf '%s' "$i"; }
fail=0
# 이슈 번호 → 그 대상(qa · prod)의 열린 PR. 사람은 PR 번호를 몰라도 된다
need_t=0; for x in "${NUMS[@]}"; do case "$x" in pr:*) ;; *) need_t=1 ;; esac; done
[ "$need_t" = 0 ] || [ "${#TGTS[@]}" = 1 ] || die "대상을 하나 적으세요 — review.sh $CMD <qa|prod> <이슈 번호…>"
PRS=()
for x in "${NUMS[@]}"; do
  case "$x" in pr:*) PRS+=("${x#pr:}"); continue ;; esac
  hits="$(gh_ pr list --base "${TGTS[0]}" --state open --limit 100 --json number,headRefName \
    --jq ".[] | select(.headRefName | test(\"^(issue|hotfix|conflict)/$x-\")) | \"\(.number) \(.headRefName)\"")"
  [ -n "$hits" ] || { echo "#$x → ${TGTS[0]}: 열린 PR 없음 — 건너뜀" >&2; fail=1; continue; }
  c="$(printf '%s\n' "$hits" | grep ' conflict/')"; [ -z "$c" ] || hits="$c"   # 충돌 해결 PR 이 원래 PR 을 대신한다
  [ "$(printf '%s\n' "$hits" | grep -c .)" = 1 ] || { echo "#$x → ${TGTS[0]}: 열린 PR 이 여럿 — 멈춤, 어느 것인지 확인: $(printf '%s\n' "$hits" | sed 's/^/PR #/' | paste -sd, -)" >&2; fail=1; continue; }
  PRS+=("${hits%% *}")
done
MERGED_PRS=() MERGED_ISS=() UNKNOWN_PRS=(); declare -A MERGE_NOTE=()   # prod 여러 장 (#1093) — 머지된 PR · 이슈 (동기화는 끝에 한 번)
for ((k = 0; k < ${#PRS[@]}; k++)); do
  n="${PRS[k]}"
  iss=""   # 장마다 비움 — 막은 기록(rlog)이 앞 장의 이슈 번호로 남지 않게 (#1093)
  FETCH_DONE="$PRESET_FETCH"; PRESET_FETCH=0   # PR 마다 fetch 를 새로 (앞 장이 머지돼 origin 이 바뀜 · 첫 PR 은 사전 확인 표식이 있으면 이어 씀)
  if [ "$CMD" = approve ] && [ "${#PRS[@]}" -gt 1 ]; then
    EXPECTED_HEAD="${HEADS[k]}"
    if [ "$fail" = 1 ] && [ "$DRY" = 0 ]; then   # 가운데가 실패하면 거기서 멈춤 — 남은 장은 건너뜀
      for ((j = k; j < ${#PRS[@]}; j++)); do echo "PR #${PRS[j]}: 앞 장이 실패해 진행하지 않음 (멈춤)" >&2; done
      break
    fi
  fi
  info="$(gh_ pr view "$n" --json state,baseRefName,author,headRefName,headRefOid,title,labels --jq '[.state,.baseRefName,.author.login,.headRefName,.headRefOid,([.labels[].name] | index("시연용") != null | tostring),.title]|@tsv')" \
    || { echo "PR #$n: 읽지 못함" >&2; fail=1; continue; }
  IFS=$'\t' read -r st base author hr sha demo title <<<"$info"
  iss="$(issof "$hr" "$title")"   # PR 을 읽은 직후 정함 — 아래 어느 막음 기록보다 앞
  if [ "$CMD" = approve ] && { [ "$st" != OPEN ] || [ "$base" != "${TGTS[0]}" ] || [ "$sha" != "$EXPECTED_HEAD" ]; }; then
    rlog "승인 전 확인" "${iss:-}" 막음 "브리핑의 PR 상태 · 대상 · HEAD 와 다름"
    echo "PR #$n: 브리핑의 PR 상태·대상 브랜치·HEAD와 다릅니다 — 승인하지 않음 (다시 브리핑)" >&2; fail=1; continue
  fi
  [ "$st" = OPEN ] || { echo "PR #$n: 열려 있지 않음($st) — 건너뜀" >&2; fail=1; continue; }
  case "$base" in qa|prod) ;; *) echo "PR #$n: 대상이 $base — 승인 대상(qa · prod)이 아님, 건너뜀" >&2; fail=1; continue ;; esac
  # 시연용 PR 은 선택 창에서 승인을 골라도 승인 · 머지하지 않는다 (지침 3.10) — 취소 · 보류는 그대로
  if [ "$CMD" = approve ] && [ "$demo" = true ]; then
    echo "#${iss:-?} → $base (PR #$n): 시연용 라벨 PR — 승인 · 머지하지 않음. 정말 반영하려면 사람이 시연용 라벨을 뗀 뒤 다시 브리핑 (지침 3.10)" >&2; fail=1; continue
  fi
  # AI 도구 변경 판정 (#327 · 지침 3.4-7) — 머지 전 PR HEAD 기준(머지 뒤엔 prod 와 차이가 없어짐). 일반 이슈는 TOOLCHG=0 이라 아래 동작이 그대로다
  TOOLCHG=0; REVERT=0
  if [ "$CMD" = approve ]; then
    case "$hr" in issue/*)
      git cat-file -e "$sha^{commit}" 2>/dev/null || git fetch --quiet origin "refs/pull/$n/head" 2>/dev/null || true
      fetch_all || { echo "#${iss:-?} → $base (PR #$n): origin/prod 를 가져오지 못해 확인할 수 없음 — 승인하지 않음" >&2; fail=1; continue; }
      is_tool_only_ref "$sha" origin/prod; trc=$?
      [ "$trc" != 2 ] || { echo "#${iss:-?} → $base (PR #$n): $TOOL_WHY — 승인하지 않음" >&2; fail=1; continue; }
      [ "$trc" != 0 ] || TOOLCHG=1 ;;
    conflict/*-qa)   # 도구 변경의 임시 PR — 「QAS 릴리스」 안내를 내지 않는다 (#496)
      fetch_pr_commit "$n" "$sha"; fetch_all || true
      p1="$(git rev-parse --verify --quiet "$sha^1")" && temp_pair_ok "$sha" "$p1" && is_tool_only_ref "$p1" origin/prod && TOOLCHG=1 ;;
    esac
    if [ "$base" = qa ]; then
      fetch_pr_commit "$n" "$sha"; irh=1; if fetch_all; then irh=0; is_revert_head "$hr" "$sha" || irh=$?; fi
      case "$irh" in 0) REVERT=1 ;; 2) echo "#${iss:-?} → $base (PR #$n): 되돌림인지 확인하지 못함(커밋 목록을 읽지 못함) — 승인하지 않음" >&2; fail=1; continue ;; esac
    fi
  fi
  # scripts/ 를 바꾼 AI 도구 변경은 바꾼 묶음 시험 통과가 prod 머지 조건 (지침 3.18) — PR 본문의 「스크립트 시험: …」 줄
  src=1; if [ "$TOOLCHG" = 1 ] && [ "$base" = prod ]; then tool_scripts_changed_ref "$sha" origin/prod; src=$?; fi
  [ "$src" != 2 ] || { echo "#${iss:-?} → prod (PR #$n): scripts/ 를 바꿨는지 확인하지 못함 — 승인하지 않음" >&2; fail=1; continue; }
  if [ "$src" = 0 ]; then
    pbody="$(gh_ pr view "$n" --json body --jq "$JQ_REP"'nr' 2>/dev/null)" || { echo "#${iss:-?} → prod (PR #$n): PR 본문을 읽지 못함 — 승인하지 않음" >&2; fail=1; continue; }
    if ! tool_tests_ok "$pbody"; then
      rlog "시험 새 실패" "${iss:-}" 막음 "스크립트 시험 줄이 없거나 새 실패 0 이 아님"
      echo "#${iss:-?} → prod (PR #$n): scripts/ 를 바꾼 AI 도구 변경인데 PR 본문에 스크립트 시험 통과 결과가 없거나 실패($TOOL_TESTS_WHY) — 승인 · 머지하지 않음 (지침 3.18 · pr.sh 가 시험을 돌려 쓴 「스크립트 시험:」 줄 · 새 실패 0)" >&2; fail=1; continue
    fi
  fi
  # conflict/ 머지는 브랜치를 지우므로 작업 폴더 확인 (#100) — 체크아웃돼 있으면 승인 전에 멈춤
  # 이슈 → prod 머지는 브랜치 · 작업 폴더를 건드리지 않는다 (#243 · 정리는 3.14) — 미커밋 변경은 경고만
  DEL=(); WTG=0; IB=""
  if [ "$CMD" = approve ] && [ "$MERGE" = 1 ]; then
    case "$hr" in
      conflict/*) DEL=(--delete-branch) ;;
      issue/*) [ "$base" != prod ] || gh_wt_dirty_warn "$hr" || true ;;
    esac
  fi
  if [ "${#DEL[@]}" -gt 0 ]; then
    WTG=1; IB="$(git for-each-ref --format='%(refname:short)' "refs/remotes/origin/issue/${iss:-x}-*" 2>/dev/null | sed 's#^origin/##')"
    [ "$(printf '%s' "$IB" | grep -c .)" = 1 ] || IB=""
    gh_wt_guard "$([ "$DRY" = 1 ] && echo plan || echo check)" "$hr" "$IB" \
      || { echo "#${iss:-?} → $base (PR #$n): 작업 폴더 확인 — 머지하지 않고 멈춤 (위 안내대로 정리 후 다시)" >&2; fail=1; continue; }
  fi
  if [ "$CMD" = approve ] && ! recheck "$n" "$base" "$hr" "$sha"; then
    rlog "승인 전 재확인" "${iss:-}" 막음 "$RECHECK_WHY"
    echo "#${iss:-?} → $base (PR #$n): $RECHECK_WHY — 승인 · 머지하지 않음" >&2; fail=1; continue
  fi
  if [ "$DRY" = 1 ]; then echo "[--dry-run] #${iss:-?} → $base (PR #$n) · $title · $(case "$CMD" in approve) echo "승인$([ "$MERGE" = 1 ] && echo ' · 머지')" ;; reject) echo 취소 ;; hold) echo 보류 ;; esac)$WHY"; continue; fi
  if [ "$CMD" = reject ]; then
    # 리뷰 의견 칸(Request changes)에 사유 → 닫기. 자기 PR 은 GitHub 이 리뷰를 막아 닫기 댓글로
    if [ "$author" != "$ME" ]; then
      gh_ pr review "$n" --request-changes --body "릴리스 담당 취소 ($NOW)$WHY" >/dev/null || echo "주의: PR #$n 리뷰 의견 실패 — 닫기 댓글로 남김" >&2
      gh_ pr close "$n" >/dev/null || { echo "#${iss:-?} → $base (PR #$n): 닫기 실패" >&2; fail=1; continue; }
    else
      gh_ pr close "$n" --comment "릴리스 담당 취소 ($ME · $NOW)$WHY — 자기 PR 이라 리뷰 의견 대신 댓글" >/dev/null || { echo "#${iss:-?} → $base (PR #$n): 닫기 실패" >&2; fail=1; continue; }
    fi
    [ -z "$iss" ] || gh_ issue comment "$iss" --body "#$iss → $base 취소 (PR #$n · $hr) — 릴리스 담당$WHY" >/dev/null || echo "주의: #$iss 댓글 실패" >&2
    echo "#${iss:-?} → $base (PR #$n): 취소 (닫음) → $base$WHY"; continue
  fi
  if [ "$CMD" = hold ]; then
    # 리뷰 의견 칸(Comment 리뷰)에 사유. 자기 PR 은 리뷰를 막으므로 댓글
    if [ "$author" != "$ME" ]; then
      gh_ pr review "$n" --comment --body "릴리스 담당 보류 ($NOW)$WHY" >/dev/null || { echo "#${iss:-?} → $base (PR #$n): 리뷰 의견 실패" >&2; fail=1; continue; }
    else
      gh_ pr comment "$n" --body "릴리스 담당 보류 ($ME · $NOW)$WHY — 자기 PR 이라 리뷰 의견 대신 댓글" >/dev/null || { echo "#${iss:-?} → $base (PR #$n): 댓글 실패" >&2; fail=1; continue; }
    fi
    echo "#${iss:-?} → $base (PR #$n): 보류 (열어 둠) → $base$WHY"; continue
  fi
  if [ "$author" = "$ME" ]; then
    # 같은 PR · 같은 HEAD 의 승인 기록이 이미 있으면 다시 쓰지 않는다 (#943 · 머지 재실행 때 댓글이 쌓이던 것) — 읽기 실패는 없는 것으로 보고 쓴다
    prior="$(gh_ pr view "$n" --json comments --jq '.comments[]|[.author.login,.body]|@tsv' 2>/dev/null | awk -F'\t' -v me="$ME" '$1==me' | grep -F "릴리스 담당 승인 ($ME · " || true)"   # 작성자가 나인 기록만
    if grep -qF "HEAD $EXPECTED_HEAD" <<<"$prior"; then
      echo "#${iss:-?} → $base (PR #$n): 같은 HEAD 의 승인 기록이 이미 있음 → 다시 쓰지 않음"
    else
      echo "#${iss:-?} → $base (PR #$n): 자기 PR 은 GitHub 이 승인을 막음 → 댓글로 승인 기록"
      gh_ pr comment "$n" --body "릴리스 담당 승인 ($ME · $NOW)$WHY — 자기 PR 이라 리뷰 승인 대신 기록 · HEAD $EXPECTED_HEAD" >/dev/null \
        || { echo "#${iss:-?} → $base (PR #$n): 승인 기록 실패" >&2; fail=1; continue; }
    fi
  else
    repo="$(gh_repo)" || die "origin 주소를 읽지 못했습니다"
    if gh_ api "repos/$repo/pulls/$n/reviews" --jq '.[]|[.user.login,.state,.commit_id]|@tsv' 2>/dev/null \
        | awk -F'\t' -v me="$ME" -v h="$EXPECTED_HEAD" '$1==me && $2=="APPROVED" && $3==h {f=1} END {exit !f}'; then
      echo "#${iss:-?} → $base (PR #$n): 같은 HEAD 의 승인이 이미 있음 → 다시 쓰지 않음"
    else
      gh_ api "repos/$repo/pulls/$n/reviews" -f event=APPROVE -f "commit_id=$EXPECTED_HEAD" -f "body=릴리스 담당 승인 ($NOW)$WHY" >/dev/null \
        || { echo "#${iss:-?} → $base (PR #$n): 승인 실패 (권한 확인)" >&2; fail=1; continue; }
      echo "#${iss:-?} → $base (PR #$n): 승인 완료 → $base"
    fi
  fi
  if [ "$MERGE" = 1 ]; then
    # 승인 뒤에 다시 읽는다 — 승인 전 상태로 판단하지 않음 · 확인한 커밋(sha)이 그대로일 때만
    mg="" now=""
    for _ in 1 2 3 4 5 6 7 8 9 10; do
      IFS=$'\t' read -r mg now <<<"$(gh_ pr view "$n" --json mergeable,headRefOid --jq '[.mergeable,.headRefOid]|@tsv')"
      [ "$mg" = UNKNOWN ] || [ -z "$mg" ] || break; sleep 2
    done
    [ "$now" = "$sha" ] || { echo "#${iss:-?} → $base (PR #$n): 승인 뒤 새 커밋이 들어옴 — 머지하지 않음 (다시 브리핑)" >&2; fail=1; continue; }
    [ "$mg" = MERGEABLE ] || { echo "#${iss:-?} → $base (PR #$n): 머지할 수 없는 상태($mg) — 보고하고 멈춤 (충돌이면 $([ "$base" = prod ] && echo '이슈 브랜치에 origin/prod 머지 — 3.15-5' || echo 'conflict/ 임시 브랜치로'))" >&2; fail=1; continue; }
    [ "$WTG" = 0 ] || gh_wt_guard check "$hr" "$IB" \
      || { echo "#${iss:-?} → $base (PR #$n): 작업 폴더 확인 — 머지하지 않고 멈춤 (위 안내대로 정리 후 다시)" >&2; fail=1; continue; }
    if [ "$base" = qa ] && ! stack_build_gate "$n" "$hr" "$sha" "$iss"; then
      [ "$GATE_KIND" = retry ] || rlog "승인 때 빌드 확인" "${iss:-}" 막음 "$GATE_WHY"
      if [ "$GATE_KIND" = retry ]; then echo "#${iss:-?} → $base (PR #$n): $GATE_WHY — 머지하지 않고 멈춤 (본문은 그대로 · 뒤 장도 이 장 뒤에)" >&2
      else echo "#${iss:-?} → $base (PR #$n): $GATE_WHY — 머지하지 않고 멈춤 (이 장과 그 위에 쌓인 뒤 장은 다시 카드로)" >&2; fi
      fail=1; continue
    fi
    gh_merge_msg "$n" "$base" "$iss"
    PRE_IN_BASE=0; git merge-base --is-ancestor "$sha" "origin/$base" 2>/dev/null; [ $? = 1 ] && PRE_IN_BASE=1   # 승인 전에 대상에 없었음 — 머지 응답이 끊겨 API 로 못 읽을 때 git 으로 확인하는 근거 (#1093)
    merge_retry "$n" "$EXPECTED_HEAD"; mrc=$?
    if [ "$mrc" != 0 ]; then
      cat "$TMP/merge.err" >&2
      if [ "$mrc" = 2 ]; then
        echo "#${iss:-?} → $base (PR #$n): 머지 여부 확인 못 함 — PR 상태를 읽지 못했고 git 으로도 확인하지 못함 · GitHub 에서 직접 확인 · 머지됐다면 앞 장의 동기화도 안 됐을 수 있음 — 원래 세션에 보고" >&2; UNKNOWN_PRS+=("$n")
      else
        echo "#${iss:-?} → $base (PR #$n): 머지 실패 — 보고하고 멈춤${MERGE_WHY:+ ($MERGE_WHY)}" >&2; MERGE_NOTE[$n]="$MERGE_WHY"
      fi
      fail=1; continue
    fi
    if [ "$base" = qa ] && [ -n "$GATE_LOCAL_TREE" ] && ! gate_after_merge "$sha"; then   # 여기서 합친 결과로 빌드한 장(#1284) — 실제 머지 결과가 그것과 다르면 빌드 확인이 안 된 것 · 통과 줄을 쓰지 않고 실패로 끝낸다(머지는 이미 됨 · 아래 댓글 · 보드는 그대로)
      GATE_PASSLINE=""; fail=1
      rlog "승인 때 빌드 확인" "${iss:-}" "확인 필요" "머지 뒤 대조: $GATE_AFTER_WHY"
      echo "#${iss:-?} → $base (PR #$n): 머지는 이미 됐음 · 빌드 확인이 안 됨 — $GATE_AFTER_WHY. 다음 할 일: 지금의 qa 로 빌드 확인을 다시(bash scripts/check-build.sh origin/qa $GATE_LOCAL_QA) → 결과를 원래 세션에 보고 · 뒤 장 승인은 그 뒤에 (본문 빌드 줄은 그대로 둠)" >&2
    fi
    if [ "$base" = qa ] && [ -n "$GATE_PASSLINE" ]; then   # 승인 때 돌린 빌드 확인의 통과 줄은 머지가 끝난 뒤에만 본문에 쓴다(머지가 안 됐으면 「승인 때 확인」 줄 그대로) · 쓰지 못해도 머지는 끝났으므로 알림만
      gate_body_line "$n" "$GATE_PASSLINE"; grc=$?
      case "$grc" in 0) ;; 2) echo "알림: PR #$n 본문에 「## 검사 결과」 절이 없어 통과 줄을 쓰지 않음" >&2 ;; *) echo "알림: PR #$n 본문의 빌드 줄을 통과로 바꾸지 못함(머지는 끝남)" >&2 ;; esac
    fi
    [ -z "$iss" ] || gh_ issue comment "$iss" --body "#$iss → $base 머지 (PR #$n · $hr) — 릴리스 담당 승인 ($ME · $NOW)$WHY$([ "$base" = prod ] && echo ' · 다음: 운영 릴리스(release.sh PROD)')" >/dev/null \
      || echo "주의: #$iss 댓글 실패" >&2
    if [ "$base" = prod ] && [ -n "${BUNDLE_WITH:-}" ]; then   # 묶음 PR (#1456) — 품은 이슈마다 한 줄(그 이슈에는 자기 prod PR 이 없으므로)
      for bi in $BUNDLE_WITH; do
        gh_ issue comment "$bi" --body "#$bi → prod 머지 (PR #$n 에 묶여 · 맨 위 이슈 #$iss · $hr) — 릴리스 담당 승인 ($ME · $NOW)$WHY · 다음: 운영 릴리스(release.sh PROD)" >/dev/null \
          || echo "주의: #$bi 댓글 실패" >&2
      done
      echo "#$iss 묶음: 품은 이슈 $(wc -w <<< "$BUNDLE_WITH" | tr -d ' ')건에 머지 댓글"
    fi
    # 보드 Status 칸 → 검수 (#642 · qa 머지 때만 · 「검수」 칸이 없으면 건너뜀 한 줄 · 막지 않음)
    [ "$base" != qa ] || [ -z "$iss" ] || gh_board_move "$iss" "검수" || true
    echo "#${iss:-?} → $base (PR #$n): 머지 완료 → $base$(if [ "${#DEL[@]}" -gt 0 ]; then echo " · 소스 브랜치 $hr $([ "${MERGE_DEL_FAIL:-0}" = 1 ] && echo '삭제 안 됨 — 확인' || echo 삭제)"
      elif [ "$base" = prod ]; then case "$hr" in issue/*) echo " · 이슈 브랜치 · 작업 폴더는 남김 (정리는 배포 완료 처리 — 지침 3.14)" ;; esac; fi)"
    if [ "$base" = prod ]; then   # qa · dev 동기화 (#667) — 실패해도 prod 머지는 성공 · 경고만 · 한 장이면 바로 · 여러 장이면 끝에 한 번 (#1093)
      if [ "${#PRS[@]}" = 1 ]; then sync_prod "$n" "$iss"; else MERGED_PRS+=("$n"); MERGED_ISS+=("${iss:-?}"); fi
    fi
    # 다음 안내 (#292) — 실행하지 않고 보여 주기만 · QAS · PROD 릴리스는 사람이 따로 요청할 때만(지침 0장)
    # 팀 사용(#816): 승인한 계정이 이슈 담당자가 아니거나(담당자를 읽었을 때) 이 PC 에 작업지시서가 없으면 마무리 · 이슈 세션 일은 「담당 개발자 쪽」 — 담당자가 없을 때도 작업지시서 유무로 나눈다(#913) · 이슈를 읽지 못하면 지금 문구 그대로
    DEVSIDE=0; asg=""
    if [ -n "$iss" ] && r="$(gh_repo 2>/dev/null)" && asg="$(gh_ api "repos/$r/issues/$iss" --jq '[.assignees[]?.login] | join(",")' 2>/dev/null)"; then
      if [ -n "$asg" ] && [[ ",$asg," != *",$ME,"* ]]; then DEVSIDE=1
      else
        mw="$(git worktree list --porcelain 2>/dev/null | sed -n '1s/^worktree //p')"
        hb="$(gh_wt_base "$mw" 2>/dev/null)" || hb=""
        [ -z "$hb" ] || [ -f "$hb/handoff-$iss.md" ] || DEVSIDE=1
      fi
    fi
    case "$base" in
      qa) if [ "$REVERT" = 1 ]; then echo "  다음: 되돌림 — prod PR 없음 · 끝 확인 뒤 이슈 닫기(not planned · 지침 3.19): gh issue close ${iss:-<번호>} --reason \"not planned\""
          elif [ "$TOOLCHG" = 1 ]; then echo "  다음: AI 도구 변경 — QAS 릴리스 없음 · prod PR 은 qa+prod 로 함께 올렸으면 이어서 승인(지침 3.4-7)"
          elif [ "$DEVSIDE" = 1 ]; then echo "  다음: 릴리스 담당 쪽: QAS 릴리스는 「검수 릴리스 만들어줘」 요청 시 (release.sh QAS) · 담당 개발자 쪽(담당 ${asg:-미지정}): QAS 에 들어간 뒤 이슈 세션에 prod PR 지시: bash scripts/start.sh next ${iss:-<번호>} prod-pr"
          else echo "  다음: QAS 릴리스는 「검수 릴리스 만들어줘」 요청 시 (release.sh QAS) · QAS 에 들어간 뒤 이슈 세션에 prod PR 지시: bash scripts/start.sh next ${iss:-<번호>} prod-pr"; fi ;;
      prod) if [ "$TOOLCHG" = 1 ] && [ "$DEVSIDE" = 1 ]; then echo "  다음: AI 도구 변경 — PROD 릴리스 없음 · 이 이슈의 마지막 PR 이면(지침 3.14-9) 담당 개발자 쪽(담당 ${asg:-미지정}): 이슈 세션 마무리 지시 bash scripts/start.sh next ${iss:-<번호>} close → 보고를 받고 완료 조건 체크 → 이슈 세션 닫기 · 릴리스 담당 쪽: 그 뒤 완료 처리 bash scripts/issues.sh tool-done ${iss:-<번호>} · 담당 개발자 쪽: 이슈가 닫히면 bash scripts/issues.sh cleanup ${iss:-<번호>} (내 PC 정리)"
          elif [ "$TOOLCHG" = 1 ]; then echo "  다음: AI 도구 변경 — PROD 릴리스 없음 · 이 이슈의 마지막 PR 이면(지침 3.14-9) 이슈 세션 마무리 지시: bash scripts/start.sh next ${iss:-<번호>} close → 보고를 받고 완료 조건 체크 → 이슈 세션 닫기 → 완료 처리 · 정리: bash scripts/issues.sh finish ${iss:-<번호>}"
          elif [ "$DEVSIDE" = 1 ]; then echo "  다음: 릴리스 담당 쪽: PROD 릴리스는 「운영 릴리스 만들어줘」 요청 시 (release.sh PROD ${iss:-<번호>}) · 담당 개발자 쪽(담당 ${asg:-미지정} · 상황판 issues.sh status 에 보임): 이슈 세션 마무리 지시 bash scripts/start.sh next ${iss:-<번호>} close → 보고를 받고 완료 조건 체크 → 이슈 세션 닫기 → 완료 처리(릴리스 담당)가 끝나 이슈가 닫히면 bash scripts/issues.sh cleanup ${iss:-<번호>} (내 PC 정리 · 지침 3.14-9)"
          else echo "  다음: PROD 릴리스는 「운영 릴리스 만들어줘」 요청 시 (release.sh PROD ${iss:-<번호>}) · 이슈 세션 마무리 지시: bash scripts/start.sh next ${iss:-<번호>} close → 보고를 받고 완료 조건 체크 → 이슈 세션 닫기 (작업 폴더 · 브랜치는 배포 완료 처리 때 정리 · 지침 3.14-9)"; fi ;;
    esac
  fi
done
# prod 여러 장 (#1093) — qa · dev 동기화는 머지된 것이 있으면 끝에 한 번(마지막 머지 커밋 기준) · 가운데가 실패했어도 그때까지 머지된 것은 동기화한다
if [ "${#PRS[@]}" -gt 1 ] && [ "$CMD" = approve ] && [ "$DRY" = 0 ] && [ "$MERGE" = 1 ]; then
  if [ "${#MERGED_PRS[@]}" -gt 0 ]; then
    last=$((${#MERGED_PRS[@]} - 1))
    sync_prod "${MERGED_PRS[last]}" "$(IFS=,; echo "${MERGED_ISS[*]}")" ${MERGED_PRS[*]:0:last}
  fi
  for n in "${PRS[@]}"; do
    case " ${MERGED_PRS[*]:-} " in *" $n "*) echo "  결과: PR #$n 머지됨" ;; *) case " ${UNKNOWN_PRS[*]:-} " in *" $n "*) echo "  결과: PR #$n 머지 여부 확인 못 함 — GitHub 에서 직접 확인 · 머지됐다면 앞 장의 동기화도 안 됐을 수 있음 — 원래 세션에 보고" >&2 ;; *) echo "  결과: PR #$n 머지 안 됨${MERGE_NOTE[$n]:+ — ${MERGE_NOTE[$n]}}" >&2 ;; esac ;; esac
  done
fi
exit "$fail"
