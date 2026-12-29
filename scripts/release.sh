#!/usr/bin/env bash
# 릴리스 한 번에 — QAS: 빌드 → (성공하면) 태그 → Release 기록 → 포함 이슈 댓글
#                  PROD: 포함 이슈가 prod 에 머지됐는지 확인 → 빌드 → (성공하면) 태그 → Release 기록 → 이슈 댓글 (닫기는 배포 완료 처리 3.14)
#   빌드가 실패하면 태그를 만들지 않고, 오류가 난 파일을 바꾼 이슈 번호를 보여 준다 (#165).
#                        (prod PR · 머지는 하지 않는다 — 릴리스 담당이 「PR 브리핑해」 → review.sh approve --merge 로 먼저)
# AI 작업 지침(docs/ai-work-guide.md) 3.5 · 3.7 · 6장을 그대로 실행한다.
#
#   bash scripts/release.sh QAS [<번호>] [YYYYMMDD]    번호 없음 = qa 최신 · 번호 = 그 이슈가 qa 에 마지막으로 머지된 시점으로 검수 릴리스
#   bash scripts/release.sh PROD [<번호>] [YYYYMMDD]   번호 없음 = prod 최신 · 번호 = 그 이슈가 prod 에 마지막으로 머지된 시점으로 운영 릴리스
#   --accept <번호>   (PROD 만 · 여러 번 가능) 사람이 확인한 이슈만 prod PR 확인을 넘김 — 동기화에 섞여 prod PR 없이 들어간 이슈용(#853).
#                     검수 확인은 그대로(그 이슈의 범위 안 커밋 전부가 어느 QAS- 태그에든 들어 있어야 함) · 「사람 확인으로 포함: #n」을 남김
#                     묶음 PR(#1456 · pr.sh --bundle)에 든 이슈는 --accept 없이 그 PR 로 확인 — 머지된 prod PR 본문 「함께 들어가는 이슈」 절의 번호 · 「묶음 PR 로 포함: #n」
#   --dry-run   GitHub · git · 빌드를 바꾸지 않음 — 기준 커밋 · 포함 · 자동 포함 · 다음 릴리스로 남음 · 태그 이름만 출력
#   YYYYMMDD    배포일 (기본: 오늘)
#   예) bash scripts/release.sh QAS 20261204
#       bash scripts/release.sh PROD 5 20261221        (#5 가 prod 에 들어간 시점의 소스 · 그 뒤 머지는 「다음 릴리스로 남음」)
#
# 시점 방식(#829): 번호의 이슈 PR(issue/ · hotfix/ · conflict/ <번호>-) 중 그 브랜치에 가장 늦게 머지된 것의 머지 커밋이 기준 커밋이다.
#   그 커밋까지(직전 같은 종류 태그 이후) 들어간 이슈는 「자동 포함」 · 뒤에 들어간 이슈는 「다음 릴리스로 남음」. 번호를 여러 개 주면 가장 늦은 하나로 처리한다.
# 시작 전에 모두 확인하고, 하나라도 안 맞으면 아무것도 바꾸지 않고 멈춘다:
#   그 이슈가 그 브랜치에 머지된 적이 있는지(열린 PR 이 있으면 멈춤) · 기준 커밋이 직전 같은 종류 태그보다 뒤인지 ·
#   (PROD) 포함 이슈의 이슈 브랜치 PR 이 어느 QAS- 태그에든 들어 있었는지.
# 빌드 결과는 원래 레포 폴더의 build/qas · build/prod.
# 반영 · 결과 칸은 비워 둔다 (릴리스 담당).
# Release 는 초안으로 만들고 산출물을 하나씩 올린 뒤(실패하면 3번까지 다시) 크기를 확인하고 공개한다.
#   끝내 실패하면 초안을 남기고 이어서 할 명령을 출력한다. 공개할 때 PROD 는 Latest · QAS 는 Latest 아님.
# 종료 코드: 0 성공 · 1 확인 · 머지 · 태그 · 빌드 실패 (보고하고 멈춤) · 2 인자 · git · GitHub 오류
# 종류: 일하는 명령
set -uo pipefail
# WSL 에서 실행하면 git 로그인 · 경로가 달라 엉뚱한 결과가 난다 → 멈춤 (Git Bash 로 실행)
if [ "$(uname -s)" = Linux ] && grep -qi microsoft /proc/version 2>/dev/null && [ "${ALLOW_WSL:-0}" != 1 ]; then
  printf 'ERROR: %s\n' "WSL 에서 실행됐습니다. Git Bash 의 bash 로 실행하세요 — Git Bash 창에서 실행하거나, PowerShell · cmd 는 PATH 맨 앞에 C:\\Program Files\\Git\\bin 추가(README 「Windows 에서 실행」) 또는 scripts\\sh 사용" >&2; exit 2
fi

die()  { printf 'ERROR: %s\n' "$1" >&2; exit "${2:-2}"; }
usage() { sed -n '2,26p' "$0" | sed 's/^# \{0,1\}//'; }

KIND="" DAY="" DRY=0 NUMS=() ACC=()
while [ $# -gt 0 ]; do
  case "$1" in
    -h|--help) usage; exit 0 ;;
    --dry-run) DRY=1; shift ;;
    --accept) [ $# -ge 2 ] || die "--accept 뒤에 이슈 번호를 적으세요"; n="${2#\#}"; [[ "$n" =~ ^[0-9]+$ ]] || die "--accept 는 이슈 번호(숫자)만: $2"; ACC+=("$n"); shift 2 ;;
    QAS|PROD) [ -z "$KIND" ] || die "종류는 하나만"; KIND="$1"; shift ;;
    [0-9][0-9][0-9][0-9][0-9][0-9][0-9][0-9]) [ -z "$DAY" ] || die "날짜는 하나만"; DAY="$1"; shift ;;
    \#[0-9]*|[0-9]*) n="${1#\#}"; [[ "$n" =~ ^[0-9]+$ ]] || die "이슈 번호는 숫자만: $1"; NUMS+=("$n"); shift ;;
    *) die "알 수 없는 인자: $1 (-h 로 사용법)" ;;
  esac
done
[ -n "$KIND" ] || { usage; die "QAS 또는 PROD 를 적으세요"; }
[ "${#ACC[@]}" -eq 0 ] || [ "$KIND" = PROD ] || die "--accept 는 PROD 에서만 쓸 수 있습니다"
DAY="${DAY:-$(date +%Y%m%d)}"

git rev-parse --show-toplevel >/dev/null 2>&1 || die "git 레포 안에서 실행하세요"
HERE="$(cd "$(dirname "$0")" && pwd)"
MAIN="$(cd "$(dirname "$(git rev-parse --path-format=absolute --git-common-dir)")" && pwd)"
TMP="$(mktemp -d)"
# 임시 폴더 정리 (#102) — 남은 백그라운드 작업을 기다리고, 다른 프로세스가 폴더를 잠깐 잡고 있으면(Windows: Device or resource busy)
# 0.5초 간격으로 다시 지운다. 끝내 못 지우면 주의 한 줄만 낸다. 종료 코드는 바꾸지 않는다.
rm_tmp() { local i; wait 2>/dev/null; for i in 1 2 3 4 5 6; do rm -rf "$TMP" 2>/dev/null; [ -e "$TMP" ] || return 0; sleep 0.5; done; echo "주의: 임시 폴더를 지우지 못함 $TMP" >&2; }
trap rm_tmp EXIT
case "$KIND" in QAS) BR=qa; ENV=qas; PREVWORD="직전 검수" ;; PROD) BR=prod; ENV=prod; PREVWORD="직전 운영" ;; esac

git fetch --quiet --prune origin || die "git fetch 실패 (GitHub 연결 확인)"
lasttag() { git ls-remote --tags --refs origin "refs/tags/$1-*" | sed 's#.*refs/tags/##' | grep -E "^$1-[0-9]{8}-[0-9]{2}$" | sort | tail -1; }
fetchtag() { [ -z "$1" ] || git fetch --quiet origin "refs/tags/$1:refs/tags/$1" 2>/dev/null || git rev-parse --verify --quiet "refs/tags/$1" >/dev/null || die "태그 $1 를 가져오지 못했습니다"; }
issues() { git log --no-merges --format=%s "$@" | grep -oE '^#[0-9]+' | tr -d '#' | sort -nu | tr '\n' ' ' | sed 's/ $//'; }
PREV="$(lasttag "$KIND")"; fetchtag "$PREV"

# 빌드 로그에서 오류가 난 소스 파일을 찾아, 그 파일을 바꾼 이슈 번호(커밋 제목의 #번호)를 보여 준다 (범위: 직전 태그 이후)
blame_issues() {
  local log="$1" range="$2" f files hit
  tr '\\' '/' < "$log" > "$log.n"; log="$log.n"   # Windows 경로(\)를 / 로
  files="$( { grep -oE '(backend|frontend)/src/[^ :()]+\.(java|tsx?|css)' "$log"
              grep -oE '(^|[ /])src/[^ :(]+\.tsx?\(' "$log" | sed -E 's#^[ /]##; s#\($##; s#^#frontend/#'
            } | sort -u)"
  [ -n "$files" ] || { echo "  (로그에서 오류 파일을 찾지 못함 — 빌드 로그를 보고 직접 확인)"; return 0; }
  while IFS= read -r f; do
    hit="$(git log --no-merges --format=%s "$range" -- "$f" 2>/dev/null | grep -oE '^#[0-9]+' | sort -u | tr '\n' ' ')"
    echo "  $f ← ${hit:-(범위 안에서 #번호 커밋 없음)}"
  done <<<"$files"
  return 0
}

# ---- 1. 확인 (아무것도 바꾸기 전) — 기준 커밋(시점) 정하기 (#829) ----
declare -A PRNO=()
NUMMODE=0; [ "${#NUMS[@]}" -gt 0 ] && NUMMODE=1
# shellcheck disable=SC1091
. "$HERE/gh-lib.sh" || die "GitHub 준비 실패"   # 되돌림 판정(issue_reverted_in_prod)은 QAS 에서도 쓴다 (#975)
if [ "$KIND" = PROD ] || [ "$NUMMODE" = 1 ]; then
  gh_auth_check || exit 2
  gh_ pr list --base "$BR" --state all --limit 300 --json number,headRefName,headRefOid,state,mergeCommit \
    --jq '.[] | [(.number|tostring), .headRefName, .headRefOid, .state, (.mergeCommit.oid // "")] | @tsv' > "$TMP/brprs.tsv" || die "$BR PR 목록을 읽지 못했습니다"
fi
# 이슈 n 의 기준 커밋 = 그 이슈 PR(issue · hotfix · conflict) 중 $BR 에 가장 늦게 머지된 것의 머지 커밋 → PT_C · PT_PR
point_of() {
  local n="$1" hits open merged best="" bestpr prn hr hsha st mc
  hits="$(awk -F'\t' -v n="$n" '$2 ~ "^(issue|hotfix|conflict)/" n "-" && $4 != "CLOSED"' "$TMP/brprs.tsv")"
  open="$(printf '%s\n' "$hits" | awk -F'\t' '$4=="OPEN"{print "#"$1}' | tr '\n' ' ')"
  [ -z "$open" ] || die "#$n $BR PR ${open% }이 아직 머지 전입니다 — 릴리스 담당이 「PR 브리핑해」 → 승인 · 머지 먼저 (지침 3.10)" 1
  merged="$(printf '%s\n' "$hits" | awk -F'\t' '$4=="MERGED"')"
  while IFS=$'\t' read -r prn hr hsha st mc; do
    [ -n "$mc" ] || continue
    git merge-base --is-ancestor "$mc" "origin/$BR" 2>/dev/null || continue
    if [ -z "$best" ] || git merge-base --is-ancestor "$best" "$mc"; then best="$mc"; bestpr="$prn"; fi
  done <<<"$merged"
  if [ -z "$best" ] && [ "$BR" = prod ] && [ -z "$hits" ]; then   # 묶음 PR 에 든 이슈 번호를 준 경우(#1456) — 번호로 시점을 잡지 않고 맨 위 번호를 안내만 한다
    bundle_load; local bp bh
    for bp in $(bundle_prs "$n"); do
      bh="$(awk -F'\t' -v p="$bp" '$1 == p && $4 == "MERGED" { print $2 }' "$TMP/brprs.tsv" | head -1)"
      [[ "$bh" =~ ^issue/([0-9]+)- ]] || continue
      die "#$n 은 자기 prod PR 이 없고 묶음 PR #$bp(맨 위 이슈 #${BASH_REMATCH[1]})에 들어갔습니다 — 맨 위 번호로: bash scripts/release.sh PROD ${BASH_REMATCH[1]}" 1
    done
  fi
  [ -n "$best" ] || die "#$n 은 $BR 에 머지된 적이 없습니다 (머지된 PR 이 없거나 그 커밋이 origin/$BR 에 없음) — pr.sh <이슈 브랜치> $n $BR 로 올리고 브리핑 · 승인 · 머지 먼저" 1
  PT_C="$best"; PT_PR="$bestpr"
}
# 묶음 PR (#1456 · pr.sh --bundle) — 머지된 prod PR 본문의 「함께 들어가는 이슈」 절에 있는 이슈는 그 PR 로 확인한다(사람이 카드에서 그 목록을 보고 고른 것).
# 본문의 번호만 믿지 않는다(본문은 머지 뒤에도 고칠 수 있다) — 기준 범위 안 그 이슈의 커밋이 모두 그 PR 이 머지한 HEAD 의 조상일 때만 인정하고, 읽지 못하면 멈춘다. 검수 태그 확인은 그대로
# bundle_load — $TMP/bundles.tsv 「PR 번호<TAB>번호들」(깨진 절은 「BAD」 · 묶음으로 보지 않음) · 본문은 필요할 때 한 번만 읽는다(절 읽기는 gh-lib.sh bundle_parse)
bundle_load() {
  [ ! -e "$TMP/bundles.tsv" ] || return 0
  local pn b64 nums rc
  gh_ pr list --base prod --state merged --limit 300 --json number,body \
    --jq '.[] | select((.body // "") | (contains("<!-- 묶음 -->") or contains("<!-- /묶음 -->"))) | [(.number|tostring), (.body | @base64)] | @tsv' > "$TMP/bundles.raw" \
    || die "prod PR 본문을 읽지 못했습니다 (묶음 PR 확인) — 통과시키지 않음" 1
  : > "$TMP/bundles.tsv"
  while IFS=$'\t' read -r pn b64; do
    [[ "$pn" =~ ^[0-9]+$ ]] || continue
    nums="$(bundle_parse "$(printf '%s' "$b64" | base64 -d 2>/dev/null)")"; rc=$?
    case "$rc" in
      0) printf '%s\t%s\n' "$pn" "$(tr '\n' ' ' <<< "$nums")" >> "$TMP/bundles.tsv" ;;
      3) ;;
      *) printf '%s\tBAD\n' "$pn" >> "$TMP/bundles.tsv"; echo "주의: prod PR #$pn 본문의 「함께 들어가는 이슈」 절이 깨져 있어(표시가 하나씩이 아님 · 번호 없음) 묶음으로 보지 않음" >&2 ;;
    esac
  done < "$TMP/bundles.raw"
}
bundle_prs() { awk -F'\t' -v x="$1" '$2 != "BAD" { n = split($2, a, " "); for (i = 1; i <= n; i++) if (a[i] == x) print $1 }' "$TMP/bundles.tsv" | sort -rn; }   # bundle_prs <번호> → 그 번호를 적은 묶음 PR (큰 것부터)
# cs_in <커밋들> <끝> [strict] — 커밋이 하나 이상이고 모두 <끝> 의 조상이면 0 · 아니면 1 · strict 면 읽지 못할 때 멈춤(아니면 1)
cs_in() {
  local c rc; [ -n "$1" ] || return 1
  for c in $1; do
    git merge-base --is-ancestor "$c" "$2" 2>/dev/null; rc=$?
    [ "$rc" = 0 ] && continue
    [ "$rc" = 1 ] || [ -z "${3:-}" ] || die "커밋 관계를 읽지 못했습니다 (${c:0:8} · ${2:0:8}) — 묶음 PR 확인을 통과시키지 않음" 1
    return 1
  done
}
# bundle_row <번호> <기준 범위 안 그 이슈의 커밋들> → BROW 에 brprs 의 그 PR 줄(없으면 빈 값)
bundle_row() {
  local x="$1" cs="$2" pn r h
  BROW=""; [ -n "$cs" ] || return 0
  bundle_load
  for pn in $(bundle_prs "$x"); do
    r="$(awk -F'\t' -v p="$pn" '$1 == p && $2 ~ "^issue/" && $4 == "MERGED"' "$TMP/brprs.tsv" | head -1)"
    [ -n "$r" ] || continue
    h="$(cut -f3 <<<"$r")"
    [ "$NUMMODE" != 1 ] || cs_in "$h" "$POINT" strict || continue
    cs_in "$cs" "$h" strict || continue
    BROW="$r"; return 0
  done
}
POINT="" POINTN=""
for n in "${NUMS[@]}"; do
  point_of "$n"; PRNO[$n]="$PT_PR"
  if [ -z "$POINT" ] || git merge-base --is-ancestor "$POINT" "$PT_C"; then POINT="$PT_C"; POINTN="$n"
  elif ! git merge-base --is-ancestor "$PT_C" "$POINT"; then die "#$n 과 #$POINTN 의 기준 커밋이 한 줄로 이어지지 않습니다 (origin/$BR 이력 확인)" 1; fi
done
[ "${#NUMS[@]}" -le 1 ] || echo "번호를 여러 개 주셨습니다 — 가장 늦은 #$POINTN 하나로 처리합니다 (나머지 ${NUMS[*]/$POINTN/} 는 그 시점까지에 들어 있거나 자동 포함)"
[ -n "$POINT" ] || POINT="$(git rev-parse "origin/$BR")"
if [ -n "$PREV" ] && git merge-base --is-ancestor "$POINT" "$(git rev-parse "$PREV^{commit}")"; then
  if [ "$NUMMODE" = 1 ]; then die "기준 시점 ${POINT:0:8}(#$POINTN)이 $PREVWORD $PREV 보다 앞이거나 같습니다 — 아무것도 바꾸지 않음 (이미 그 릴리스에 들어 있음)" 1
  else die "$BR 가 $PREVWORD $PREV 이후 바뀌지 않았습니다 — 새 $KIND 를 만들 필요 없음" 1; fi
fi
LIMIT="${PREV:+$PREV..}$POINT"; [ "$KIND" = QAS ] && LIMIT="origin/prod..$POINT"
INC="$(issues "$LIMIT")"
[ -n "$INC" ] || die "$BR 의 기준 시점까지 ${PREVWORD:+$PREVWORD 이후 }새로 들어간 이슈가 없습니다" 1
TOOLRL="" REVL="" ACCL="" ACCNOTE="" BUNL=""
if [ "$KIND" = QAS ]; then
  # 되돌려져 빠짐(#975 · 지침 3.19) — qa 에서 되돌려 prod 와 갈라진 지점(merge-base) 대비 qa 에 그 이슈 내용이 없는 이슈는 대상으로 세지 않음(일부만 되돌림 · 내용 남음 · 되돌림 취소는 그대로 대상) · 지정한 번호는 건너뛰지 않음
  # 기준을 직전 QAS 로 하면 첫 QAS(빈 기준)에서 지운 줄만 있는 이슈가 잘못 빠지고 · 되돌림 취소가 빠짐으로 표시되므로 prod 와의 merge-base 를 쓴다
  # 갈라진 지점이 둘 이상(핫픽스를 prod · qa 에 따로 머지 등)이면 후보 전부에서 되돌려졌을 때만 뺀다
  QMBS=(); while IFS= read -r c; do [ -n "$c" ] && QMBS+=("$c"); done < <(git merge-base --all origin/prod "$POINT" 2>/dev/null)
  qas_reverted() {   # qas_reverted <번호> <범위 끝> — 0 되돌려짐 (후보가 없으면 1 — 거르지 않음)
    local m; [ "${#QMBS[@]}" -gt 0 ] || return 1
    for m in "${QMBS[@]}"; do issue_reverted_in_prod "$1" "$m" "$2" || return 1; done
  }
  NEWINC=""
  for x in $INC; do
    if case " ${NUMS[*]} " in *" $x "*) false ;; *) true ;; esac && qas_reverted "$x" "$POINT"; then REVL="$REVL${REVL:+ }#$x"; continue; fi
    NEWINC="$NEWINC${NEWINC:+ }$x"
  done
  INC="$NEWINC"
  [ -n "$INC" ] || die "${REVL:+되돌려져 빠진 이슈($REVL)만 있고 }포함할 이슈가 없습니다${REVL:+ — qa 에 그 내용이 남아 있지 않음}" 1
fi
if [ "$KIND" = PROD ]; then
  # 검수 포함 확인 — 포함 이슈의 이슈 브랜치 PR 이 어느 QAS- 태그에든 들어 있어야 한다 (최신 QAS 만이 아니라)
  git fetch --quiet origin '+refs/tags/QAS-*:refs/tags/QAS-*' 2>/dev/null || true
  NEWINC=""
  for x in $INC; do
    # 되돌려져 빠짐(#842 · 지침 3.19) — prod 에 커밋은 있으나 직전 운영 대비 내용 변경이 없는 이슈(일부만 되돌림 · 내용 남음은 아래 확인에서 그대로 멈춤) · 지정한 번호는 건너뛰지 않음
    if case " ${NUMS[*]} " in *" $x "*) false ;; *) true ;; esac && issue_reverted_in_prod "$x" "${PREV:-}" "$POINT"; then REVL="$REVL${REVL:+ }#$x"; continue; fi
    # AI 도구 변경(#327 · 지침 3.4-7)은 QAS 없이 prod 에 들어간다 — 검수 포함 확인 제외 · 지정한 번호는 그대로 포함
    if case " ${NUMS[*]} " in *" $x "*) false ;; *) true ;; esac && issue_tool_only_in_prod "$x" "${PREV:-}"; then TOOLRL="$TOOLRL${TOOLRL:+ }#$x"; continue; fi
    NEWINC="$NEWINC${NEWINC:+ }$x"
    # 그 이슈의 머지된 prod PR 중 번호가 가장 큰 것 — 번호를 준 릴리스는 기준 시점($POINT) 안에 든 PR 만 본다(재작업 PR 이 시점 뒤에 있으면 그것으로 「포함」 기록하지 않음 · #913) · 하나도 없으면 옛 방식
    cands="$(awk -F'\t' -v n="$x" '$2 ~ "^(issue|hotfix)/" n "-" && $4=="MERGED"' "$TMP/brprs.tsv" | sort -rn)"; row=""
    while IFS= read -r r; do
      [ -n "$r" ] || continue
      if [ "$NUMMODE" != 1 ] || git merge-base --is-ancestor "$(cut -f3 <<<"$r")" "$POINT" 2>/dev/null; then row="$r"; break; fi
    done <<<"$cands"
    # 묶음 PR (#1456) — 차례: ① 시점 안의 자기 PR(이 범위의 이 이슈 커밋을 다 담은 것) → ② 그 커밋을 담은 묶음 PR → ③ 둘 다 없을 때만 옛 방식(시점 안 자기 PR · 없으면 번호가 가장 큰 자기 PR).
    # 시점 뒤의 재작업 PR 은 ① 이 아니다 — 그것으로 먼저 고르면 그 HEAD 가 앞 커밋을 다 품어 묶음 PR 을 가린다
    xcs="$(git log --no-merges --format='%H %s' "$LIMIT" | awk -v n="#$x" '{ if ($2==n) print $1 }')"
    if [ -z "$row" ] || ! cs_in "$xcs" "$(cut -f3 <<<"$row")"; then
      bundle_row "$x" "$xcs"; [ -z "$BROW" ] || { row="$BROW"; BUNL="$BUNL${BUNL:+ }#$x"; }
    fi
    [ -n "$row" ] || row="$(head -1 <<<"$cands")"
    if case " ${ACC[*]:-} " in *" $x "*) true ;; *) false ;; esac; then
      if [ -n "$row" ]; then ACCNOTE="$ACCNOTE  --accept #$x 는 필요 없음 — prod PR 이 있어 그대로 확인합니다"$'\n'
      else
        # 사람이 확인해 prod PR 확인을 넘긴 이슈 (#853) — 검수 확인은 그대로: 범위 안 커밋 전부가 어느 QAS- 태그에든 들어 있어야 한다
        cs="$(git log --no-merges --format='%H %s' "$LIMIT" | awk -v n="#$x" '{ if ($2==n) print $1 }')"
        [ -n "$cs" ] || die "#$x 의 커밋을 기준 범위에서 찾지 못했습니다 — --accept 를 쓸 수 없음, 보고" 1
        for c in $cs; do
          [ -n "$(git tag --list 'QAS-*' --contains "$c")" ] || die "#$x 커밋 ${c:0:8} 이 어느 QAS- 태그에도 들어 있지 않았습니다 — --accept 로도 넘길 수 없음(검수 없이 prod 에 들어감), 보고" 1
        done
        ACCL="$ACCL${ACCL:+ }#$x"; continue
      fi
    fi
    [ -n "$row" ] || die "#$x prod PR 이 없습니다 — pr.sh <이슈 브랜치> $x prod 로 올리고 브리핑 · 승인 · 머지 먼저 (사람이 확인했고 검수 태그에 들어 있으면 --accept $x 로 넘길 수 있음)" 1
    IFS=$'\t' read -r prn hr hsha _ _ <<<"$row"
    git merge-base --is-ancestor "$hsha" origin/prod 2>/dev/null || die "#$x PR #$prn 커밋이 origin/prod 에 없습니다" 1
    PRNO[$x]="$prn"
    case "$hr" in issue/*)
      if issue_tool_only_in_prod "$x" "${PREV:-}"; then echo "#$x: AI 도구 변경 — 검수 포함 확인 생략 (릴리스 없이 반영)"
      elif [ -z "$(git tag --list 'QAS-*' --contains "$hsha")" ]; then die "#$x PR #$prn ($hr) 이 어느 QAS- 태그에도 들어 있지 않았습니다 — 검수 없이 prod 에 머지됨, 보고" 1; fi ;;
    esac
  done
  INC="$NEWINC"
  for a in "${ACC[@]:-}"; do
    [ -n "$a" ] || continue
    case " $ACCL " in *" #$a "*) continue ;; esac
    case "$ACCNOTE" in *"#$a 는 필요 없음"*) continue ;; esac
    ACCNOTE="$ACCNOTE  --accept #$a 는 필요 없음 — 이번 포함 이슈가 아니거나 확인 대상이 아닙니다"$'\n'
  done
  [ -z "$ACCNOTE" ] || printf '%s' "$ACCNOTE"
  [ -z "$ACCL" ] || echo "사람 확인으로 포함: $ACCL (prod PR 확인을 사람이 넘김 · 검수 태그 포함은 확인함)"
  [ -z "$BUNL" ] || echo "묶음 PR 로 포함: $BUNL (머지된 prod PR 본문의 「함께 들어가는 이슈」에 있고 이 범위의 그 이슈 커밋이 모두 그 PR 에 들어 있음 · 검수 태그 포함은 확인함)"
  [ -z "$TOOLRL" ] || echo "AI 도구 변경 · 릴리스 없이 반영: $TOOLRL (범위 밖으로 보지 않음)"
  [ -z "$REVL" ] || echo "되돌려져 빠짐: $REVL (prod 에 커밋은 있으나 직전 운영 대비 내용 변경 없음 — prod PR · 검수 확인 건너뜀)"
  [ -n "$INC" ] || die "포함할 이슈가 없습니다 (AI 도구 변경만 있음 — 릴리스 없이 반영됨)" 1
fi
if [ "$KIND" = QAS ]; then
  # 표시용 (#476) — 직전 QAS 에 없는 커밋이 있는 이슈 = 이번 신규(재작업 포함) · 나머지 = 이전부터 qa 에만 있음. 포함 · 판정은 그대로 INC
  FRESH="$(issues "origin/prod..$POINT" ${PREV:+"^$PREV"})"
  NEW="" OLD=""
  for x in $INC; do case " $FRESH " in *" $x "*) NEW="$NEW${NEW:+ }$x" ;; *) OLD="$OLD${OLD:+ }$x" ;; esac; done
fi
# 시점 방식 표시 — 자동 포함(번호의 이슈 말고 그 시점까지 들어간 것) · 다음 릴리스로 남음(기준 뒤에 들어간 것)
AUTO="" NEXTL=""
if [ "$NUMMODE" = 1 ]; then
  for x in $INC; do case " ${NUMS[*]} " in *" $x "*) ;; *) AUTO="$AUTO${AUTO:+ }$x" ;; esac; done
  AFTER="$(issues "$POINT..origin/$BR")"
  for x in $AFTER; do
    case " $INC " in *" $x "*) continue ;; esac
    [ "$KIND" = PROD ] && issue_tool_only_in_prod "$x" "${PREV:-}" && continue   # AI 도구 변경은 릴리스 없이 반영됨
    if [ "$KIND" = QAS ]; then qas_reverted "$x" "origin/$BR" && continue   # (#975 · 기준 = prod 와의 merge-base 후보 전부)
    else issue_reverted_in_prod "$x" "${PREV:-}" "origin/$BR" && continue; fi   # 되돌려져 빠짐 — 다음 릴리스로 남지 않음
    NEXTL="$NEXTL${NEXTL:+ }$x"
  done
fi
nums() { [ -n "$*" ] && printf '#%s ' "$@" || echo 없음; }
if [ "$KIND" = QAS ]; then
  echo "[$KIND] 기준 origin/$BR @ ${POINT:0:8}${POINTN:+ (#$POINTN 머지 시점)} · $PREVWORD ${PREV:-없음}"
  echo "  이번 신규: $(nums $NEW)"
  echo "  qa 에만 있음(이전부터): $(nums $OLD)"
  [ -z "$REVL" ] || echo "  되돌려져 빠짐: $REVL (prod 대비 qa 에 내용 없음)"
else
  echo "[$KIND] 기준 origin/$BR @ ${POINT:0:8}${POINTN:+ (#$POINTN 머지 시점)} · $PREVWORD ${PREV:-없음} · 포함: $(nums $INC)"
fi
[ "$NUMMODE" = 0 ] || { echo "  자동 포함: $(nums $AUTO)"; echo "  다음 릴리스로 남음: $(nums $NEXTL)"; }

if [ "$DRY" = 1 ]; then
  if [ "$KIND" = PROD ]; then
    for n in "${NUMS[@]}"; do echo "  #$n → prod 머지됨 (PR #${PRNO[$n]})"; done
    OUT="$(issues origin/prod..origin/qa)"
    LEFT=""; for x in $OUT; do case " $INC " in *" $x "*) ;; *) LEFT="$LEFT #$x" ;; esac; done
    echo "빠짐(qa 에만 있음):${LEFT:- 없음}"
  fi
  echo "[--dry-run] 다음 태그: $(bash "$HERE/next-tag.sh" "$KIND" "$DAY" 2>/dev/null) · 빌드(태그 전) → build/$ENV · 성공하면 태그 · Release 기록 · 이슈 댓글"
  exit 0
fi

# shellcheck disable=SC1091
. "$HERE/gh-lib.sh" || die "GitHub 준비 실패"
gh_auth_check || exit 2
[ "$DRY" = 1 ] || gh_need_perm maintain "$KIND 릴리스(태그 · Release)" || exit 2
note() { gh_ issue comment "$1" --body "$2" >/dev/null || echo "주의: #$1 댓글 실패" >&2; }

# ---- 2. (PROD) 빠짐: qa 에는 있으나 포함에 없는 이슈 ----
LEFT=""
if [ "$KIND" = PROD ]; then
  OUT="$(issues origin/prod..origin/qa)"
  for x in $OUT; do case " $INC " in *" $x "*) ;; *) LEFT="$LEFT #$x" ;; esac; done
fi

# ---- 3. 빌드 (태그 전 · #165) — 깨끗한 전체 빌드가 성공해야 태그를 만든다. 실패하면 태그 없음 ----
COMMIT="$POINT"   # 기준 커밋(시점) 그대로 빌드 · 태그 (#829)
PLAN="$(bash "$HERE/next-tag.sh" "$KIND" "$DAY" 2>/dev/null)" || die "다음 태그 번호를 정하지 못했습니다"
echo "[빌드] 기준 커밋 ${COMMIT:0:8} · origin/$BR (태그 전 · 성공하면 $PLAN) → build/$ENV"
if ! BUILD_ENV="$ENV" BUILD_LABEL="$PLAN" bash "$HERE/build.sh" "$COMMIT" > "$TMP/build.log" 2>&1; then
  tail -30 "$TMP/build.log" >&2
  echo "오류가 난 파일을 바꾼 이슈:" >&2
  blame_issues "$TMP/build.log" "${PREV:+$PREV..}$COMMIT" >&2
  die "빌드 실패 — 태그를 만들지 않았습니다 (고친 뒤 다시 · 위 이슈 확인)" 1
fi

# ---- 4. 태그 (빌드한 커밋 그대로 · 그사이 qa · prod 가 움직였으면 태그하지 않음) ----
declare -A ITEM=()
INCLINE=""
for n in $INC; do
  t="$(gh_ issue view "$n" --json title --jq .title 2>/dev/null)" || t=""
  ITEM[$n]="#$n${t:+ $t}${PRNO[$n]:+ (PR #${PRNO[$n]})}"
  INCLINE="$INCLINE${INCLINE:+, }${ITEM[$n]}"
done
items() { local n out=""; for n in "$@"; do out="$out${out:+, }${ITEM[$n]}"; done; echo "${out:-없음}"; }
printf '%s\n\n포함: %s\n' "$KIND 릴리스 ($DAY)" "$INCLINE" > "$TMP/tagmsg.txt"
bash "$HERE/next-tag.sh" "$KIND" "$DAY" --create --commit "$COMMIT" $([ "$NUMMODE" = 1 ] || echo --tip) -F "$TMP/tagmsg.txt" --push | tee "$TMP/tag.txt"; rc="${PIPESTATUS[0]}"
[ "$rc" = 0 ] || die "태그 생성 · push 실패 (종료 코드 $rc) — 빌드는 끝남" 1
TAG="$(sed -n 's/^태그 생성: \([A-Z]*-[0-9]*-[0-9]*\) .*/\1/p' "$TMP/tag.txt")"
[ -n "$TAG" ] || die "만든 태그 이름을 읽지 못했습니다"
[ "$TAG" = "$PLAN" ] || echo "주의: 태그 번호가 예상($PLAN)과 다릅니다 — build-info 의 ref 는 $PLAN, 태그는 $TAG" >&2
SHA8="$(git rev-parse --short=8 "$TAG^{commit}")"
OUTD="$MAIN/build/$ENV"
grep -q "commit=$(git rev-parse "$TAG^{commit}")" "$OUTD/build-info.txt" 2>/dev/null || die "빌드 결과의 커밋이 태그와 다릅니다 ($OUTD/build-info.txt)" 1
art() { local f="$OUTD/$1" s; s="$(grep -E "[ *]$1\$" "$OUTD/SHA256SUMS.txt" | cut -d' ' -f1)"
        printf '%s · %s KB · sha256 %s' "$1" "$(( $(wc -c < "$f") / 1024 ))" "$s"; }
A1="$(art board-demo-backend.jar)"; A2="$(art board-demo-frontend.tar.gz)"
echo "빌드 성공: $A1"; echo "           $A2"

# ---- 5. Release 기록 (6장 형식) ----
if [ -n "$PREV" ]; then CHG="$(git log --no-merges --format='%s' "$PREV..$TAG" | head -30 | sed 's/^/  - /')"
else CHG="  - (원격 첫 $KIND 태그)"; fi
{
  echo "## $TAG"
  echo "- 기준: $BR @ $SHA8 · $PREVWORD ${PREV:-없음}"
  if [ "$KIND" = QAS ]; then
    echo "- 이번 신규: $(items $NEW)"
    echo "- qa 에만 있음(이전부터): $(items $OLD)"
  else echo "- 포함: $INCLINE"; fi
  if [ "$NUMMODE" = 1 ]; then
    echo "- 기준 시점: #$POINTN 이 $BR 에 마지막으로 머지된 커밋(PR #${PRNO[$POINTN]:-?})"
    echo "- 자동 포함: $(nums $AUTO)"
    echo "- 다음 릴리스로 남음: $(nums $NEXTL)"
  fi
  [ "$KIND" = PROD ] && echo "- 빠짐:${LEFT:- 없음}"
  [ "$KIND" = PROD ] && [ -n "${TOOLRL:-}" ] && echo "- AI 도구 변경 · 릴리스 없이 반영: $TOOLRL"
  [ -n "${REVL:-}" ] && echo "- 되돌려져 빠짐: $REVL"
  [ "$KIND" = PROD ] && [ -n "${ACCL:-}" ] && echo "- 사람 확인으로 포함: $ACCL (prod PR 없음 · 검수 태그 포함은 확인)"
  echo "- 혼입 검사: 통과 · 보안 검사: 통과 · 빌드: 성공"
  echo "- 변경 내역:"; echo "$CHG"
  echo "- 산출물"; echo "  - $A1"; echo "  - $A2"
  echo "- 반영: ______ · 결과 ______   ← 릴리스 담당이 채움"
} > "$TMP/rel.md"
# 큰 산출물(jar)은 업로드가 끊기기 쉽다 → 초안 → 산출물 하나씩(실패하면 다시 시도) → 크기 확인 → 공개
ARTS=(board-demo-backend.jar board-demo-frontend.tar.gz)
[ "$KIND" = PROD ] && LATEST="--latest" || LATEST="--latest=false"
resume() {   # 끝내 실패했을 때 사람이 이어서 할 명령 (원래 레포 폴더에서)
  echo "이어서 할 명령 (원래 레포 폴더에서):" >&2
  local f; for f in "$@"; do echo "  gh release upload $TAG build/$ENV/$f --clobber" >&2; done
  echo "  gh release edit $TAG --draft=false $LATEST" >&2
  echo "  그다음 이슈 $(printf '#%s ' $INC)댓글 (지침 3.5 · 3.7)" >&2
}
gh_ release create "$TAG" --draft --title "$TAG" --notes-file "$TMP/rel.md" --verify-tag >/dev/null \
  || die "Release 초안 생성 실패 — 태그 · 빌드는 끝남" 1
for k in "${!ARTS[@]}"; do
  f="${ARTS[$k]}"; ok=0
  for try in 1 2 3; do
    gh_ release upload "$TAG" "$OUTD/$f" --clobber >/dev/null 2>"$TMP/up.err" && { ok=1; break; }
    echo "  업로드 실패 ($try/3) $f — $(head -1 "$TMP/up.err" | cut -c1-160)" >&2
    [ "$try" = 3 ] || sleep "$(( try * ${UPLOAD_WAIT:-5} ))"
  done
  [ "$ok" = 1 ] || { resume "${ARTS[@]:$k}"; die "산출물 업로드 실패: $f — Release $TAG 는 초안으로 남음 (태그 · 빌드는 끝남)" 1; }
done
for f in "${ARTS[@]}"; do
  want="$(wc -c < "$OUTD/$f" | tr -d ' ')"
  got="$(gh_ release view "$TAG" --json assets --jq ".assets[] | select(.name==\"$f\") | .size")"
  [ "$want" = "$got" ] || { resume "$f"; die "산출물 크기가 다릅니다: $f (로컬 $want · Release ${got:-없음}) — 초안으로 남음" 1; }
done
gh_ release edit "$TAG" --draft=false $LATEST >/dev/null || { resume; die "Release 공개 실패 — 초안으로 남음" 1; }
echo "Release 기록: https://github.com/$(gh_repo)/releases/tag/$TAG"

# ---- 6. 이슈 ----
for n in $INC; do
  if [ "$KIND" = QAS ]; then
    note "$n" "검수 릴리스 $TAG 에 포함 (qa @ $SHA8). 릴리스 담당: 검수 환경 반영"
  else
    note "$n" "prod 반영 완료 — $(case " $ACCL " in *" #$n "*) echo "사람 확인으로 포함(prod PR 없음)" ;; *) echo "PR #${PRNO[$n]:-?}" ;; esac) · 태그 $TAG · Release 기록. 릴리스 담당: 운영 반영 · 확인 (이슈 닫기는 배포 완료 처리)"
  fi
done

echo
echo "완료: $TAG · 다음은 릴리스 담당 — $([ "$KIND" = PROD ] && echo '운영 반영 · 확인' || echo '검수 환경 반영')"
exit 0
